ScriptName PWG_Wintersun extends Quest
{Playwright - Group Director, Wintersun module. Powers the panel's Summon and God says buttons and keeps
 the panel's list of summoned gods current. Needs Wintersun - Faiths of Skyrim and Wintersun SkyrimNet
 Integration (WSN_SkyrimNet_Integration.esp).

 Commands (PW_PrismaCommand ids):
   pwg_summon   "|<text>" -> the Wintersun god named in the text (whole or part of the name, any case) is
                switched on as a SkyrimNet virtual NPC, with Wintersun's voice effect, so it shows under
                Playwright's Virtual entities; the same name again, or "dismiss <name>", switches it off;
                "dismiss" = all of them
   pwg_gods     the panel asks for the summoned gods each time it opens
   pwg_godsay   "|<veToken>|<godName>|<toName>|<text>" -> a narration from the god that names it as the
                next speaker and carries the line; SkyrimNet's LLM picker still chooses who answers a
                virtual entity's narration, so it can pick someone else}

Event OnInit()
    Register()
EndEvent

; ModEvent registrations are refreshed on a slow loop so they survive any save/load edge case.
Function Register()
    RegisterForModEvent("PW_PrismaCommand", "OnWintersunCommand")
    RegisterForSingleUpdate(30.0)
EndFunction

Event OnUpdate()
    Register()
EndEvent

Event OnWintersunCommand(string eventName, string strArg, float numArg, Form akSender)
    string cmd = PipeField(strArg, 0)
    if cmd == "pwg_summon"
        SummonDeity(PipeRest(strArg, 1))
        SendGods()
    elseif cmd == "pwg_gods"
        SendGods()
    elseif cmd == "pwg_godsay"
        GodSay(PipeField(strArg, 1), PipeField(strArg, 2), PipeField(strArg, 3), PipeRest(strArg, 4))
    endif
EndEvent

; ============================== Wintersun gods ==============================

; Wintersun SkyrimNet Integration registers every god as a virtual NPC ("wsn_deity_<worshipID>",
; conversation mode private) but keeps them all disabled outside a prayer or a shrine communion,
; and Playwright only lists enabled ones. Summon enables the named god (no prayer needed) until it
; is dismissed. A god Wintersun itself is holding for a prayer/communion is never switched off here.

string SummonKey = "PWG.SummonedDeities"

Function SummonDeity(string text)
    WSN_SkyrimNet_QuestScript wq = Game.GetFormFromFile(0x800, "WSN_SkyrimNet_Integration.esp") as WSN_SkyrimNet_QuestScript
    if !wq
        Debug.Notification("Playwright: Wintersun SkyrimNet Integration is not loaded")
        return
    endif
    wsn_trackerquest_quest tracker = wq.GetTracker()
    if !tracker
        Debug.Notification("Playwright: Wintersun's god list is not ready yet")
        return
    endif
    string[] names = tracker.WSN_DeityName
    if names.Length == 0
        Debug.Notification("Playwright: Wintersun's god list is not ready yet")
        return
    endif
    if text == "dismiss" || text == "dismiss all" || text == "dismiss everyone"
        int n = StorageUtil.IntListCount(None, SummonKey)
        while n > 0
            n -= 1
            DismissDeity(wq, StorageUtil.IntListGet(None, SummonKey, n))
        endwhile
        StorageUtil.IntListClear(None, SummonKey)
        Debug.Notification("Playwright: every summoned god has gone")
        return
    endif
    bool dismissOnly = false
    string want = text
    if StringUtil.GetLength(text) > 8 && StringUtil.Substring(text, 0, 8) == "dismiss "
        dismissOnly = true
        want = StringUtil.Substring(text, 8, 0)
    endif
    int id = FindDeity(names, want)
    if id < 0
        Debug.Notification("Playwright: no Wintersun god called '" + want + "'")
        return
    endif
    string godName = names[id]
    string npc = "wsn_deity_" + id
    bool listed = StorageUtil.IntListFind(None, SummonKey, id) >= 0
    bool enabled = !(skyrimnetapi.GetVirtualNPCUUID(npc) == "")
    if listed && !enabled
        StorageUtil.IntListRemove(None, SummonKey, id, true)   ; switched off elsewhere (prayer end, a reload)
        listed = false
    endif
    if listed || dismissOnly
        if !listed
            Debug.Notification("Playwright: " + godName + " was not summoned")
            return
        endif
        DismissDeity(wq, id)
        StorageUtil.IntListRemove(None, SummonKey, id, true)
        Debug.Notification("Playwright: " + godName + " has gone")
        return
    endif
    skyrimnetapi.EnableVirtualNPC(npc)
    skyrimnetapi.UpdateVirtualNPC(npc, "", "", "public", "")   ; Wintersun registers gods "private" (prayer: only the player hears them)
    wq.ApplyVoiceEffect(id, npc)
    StorageUtil.IntListAdd(None, SummonKey, id, false)
    Debug.Notification("Playwright: " + godName + " is listening (Virtual entities)")
EndFunction

; Playwright lists only the VirtualEntities config, never runtime-registered gods, so the window is
; told about the summoned ones itself: "gods|<uuid>~<name>;..." through Playwright's PW_PrismaStat
; relay (window.pwBeatStat). Apostrophes go as "^" so the relay's JS string stays intact.
Function SendGods()
    string out = "gods|"
    WSN_SkyrimNet_QuestScript wq = Game.GetFormFromFile(0x800, "WSN_SkyrimNet_Integration.esp") as WSN_SkyrimNet_QuestScript
    wsn_trackerquest_quest tracker = None
    if wq
        tracker = wq.GetTracker()
    endif
    if tracker
        string[] names = tracker.WSN_DeityName
        int n = StorageUtil.IntListCount(None, SummonKey)
        while n > 0
            n -= 1
            int id = StorageUtil.IntListGet(None, SummonKey, n)
            string uuid = skyrimnetapi.GetVirtualNPCUUID("wsn_deity_" + id)
            if uuid == ""
                StorageUtil.IntListRemove(None, SummonKey, id, true)   ; switched off elsewhere
            elseif id >= 0 && id < names.Length
                skyrimnetapi.UpdateVirtualNPC("wsn_deity_" + id, "", "", "public", "")   ; summoned gods are heard by everyone
                out += uuid + "~" + NoApostrophe(names[id]) + ";"
            endif
        endwhile
    endif
    SendModEvent("PW_PrismaStat", out, 0.0)
EndFunction

; SkyrimNet never lets a virtual entity's own narration make it speak: a narration from a virtual
; originator goes to its LLM picker, which chooses among everyone nearby (the god included). This
; names the god (by its SkyrimNet name and its real one) as the only next speaker and gives no target,
; so nothing else pulls the picker away. Not guaranteed: the picker has the final say.
Function GodSay(string veTok, string godName, string toName, string text)
    if text == ""
        return
    endif
    if !(StringUtil.GetLength(veTok) > 3 && StringUtil.Substring(veTok, 0, 3) == "ve:")
        Debug.Notification("Playwright: put a summoned god in As first")
        return
    endif
    string uuid = StringUtil.Substring(veTok, 3, 0)
    string sysName = skyrimnetapi.GetEntityDisplayNameByUUID(uuid)
    if godName == ""
        godName = sysName
    endif
    string who = godName
    if !(sysName == "") && !(sysName == godName)
        who = sysName + " (" + godName + ")"
    endif
    if toName == "none"
        toName = ""
    endif
    int yk = StringUtil.Find(toName, " (you)", 0)
    if yk > 0
        toName = StringUtil.Substring(toName, 0, yk)
    endif
    ; Worded as the player telling the god to speak (to <toName>): SkyrimNet's picker reads this narration
    ; as the player's line and picks a virtual NPC only when the line names it and is plainly for it, and
    ; "asks X to tell Y" is its own pair type. "To Lydia" up front made it pick Lydia once she was talking.
    string listener = "everyone here"
    string toWhom = ""
    if !(toName == "")
        listener = toName
        toWhom = " to " + toName
    endif
    string content = who + ", it is your turn: speak now, out loud" + toWhom + ". " + godName + ", tell " + listener + " this, verbatim: \"" + text + "\". This is " + godName + "'s own line: " + godName + " is the one saying it" + toWhom + ", and nobody said it to " + godName + ". Any words outside the [square brackets] are " + godName + "'s own words, spoken exactly as written. Anything inside the brackets describes how " + godName + " says it and the mood of the moment, not words to speak: act it out in character and never read the bracketed text aloud. If there are no words outside the brackets, " + godName + " says fitting words of their own for that direction."
    skyrimnetapi.DirectNarrationByUUID(content, uuid, "")
EndFunction

string Function NoApostrophe(string s)
    int k = StringUtil.Find(s, "'", 0)
    while k >= 0
        s = StringUtil.Substring(s, 0, k) + "^" + StringUtil.Substring(s, k + 1, 0)
        k = StringUtil.Find(s, "'", 0)
    endwhile
    return s
EndFunction

Function DismissDeity(WSN_SkyrimNet_QuestScript wq, int id)
    skyrimnetapi.UpdateVirtualNPC("wsn_deity_" + id, "", "", "private", "")   ; back to Wintersun's own mode
    if id == wq.ActiveDeityWorshipID && (wq.bPrayerActive || wq.bShrineCommunionActive)
        return
    endif
    skyrimnetapi.DisableVirtualNPC("wsn_deity_" + id)
EndFunction

; Exact name first (Papyrus == ignores case), then the first name containing the text ("dagon").
int Function FindDeity(string[] names, string want)
    int wl = StringUtil.GetLength(want)
    if wl == 0
        return -1
    endif
    int i = 0
    while i < names.Length
        if !(names[i] == "") && names[i] == want
            return i
        endif
        i += 1
    endwhile
    i = 0
    while i < names.Length
        string nm = names[i]
        int last = StringUtil.GetLength(nm) - wl
        int j = 0
        while j <= last
            if StringUtil.Substring(nm, j, wl) == want
                return i
            endif
            j += 1
        endwhile
        i += 1
    endwhile
    return -1
EndFunction

; ============================== helpers ==============================

string Function PipeRest(string data, int index)
    int pos = 0
    int field = 0
    int len = StringUtil.GetLength(data)
    while field < index && pos < len
        int p = StringUtil.Find(data, "|", pos)
        if p < 0
            return ""
        endif
        pos = p + 1
        field += 1
    endwhile
    return StringUtil.Substring(data, pos, 0)
EndFunction

string Function PipeField(string data, int index)
    int pos = 0
    int field = 0
    int len = StringUtil.GetLength(data)
    while field < index && pos < len
        int p = StringUtil.Find(data, "|", pos)
        if p < 0
            return ""
        endif
        pos = p + 1
        field += 1
    endwhile
    int nextP = StringUtil.Find(data, "|", pos)
    if nextP < 0
        return StringUtil.Substring(data, pos, 0)
    endif
    return StringUtil.Substring(data, pos, nextP - pos)
EndFunction
