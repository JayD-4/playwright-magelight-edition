ScriptName PWG_Group extends Quest
{Playwright - Group Director. Adds group commands to Playwright's per-character menu and powers the
 panel's Group pill. Playwright forwards any menu button that has no "action" as the PW_PrismaCommand
 ModEvent with strArg "id|npcToken|"; this script handles the ids that start with "pwg_" and ignores
 the rest (Playwright's own controller ignores ours in the same way).

 Commands (ids):
   pwg_followers            prompt every follower near the player to speak, one after another
   pwg_nearby               prompt everyone within NearbyRadius of the player (not the player)
   pwg_followers_<mood>     same, with a mood cue (angry, happy, sad, flirt, playful, scared)
   pwg_nearby_<mood>
   pwg_react_<group>        Group pill + Narrate: "|0||<text>" -> the text becomes one scene event, then
                            every member of the group (followers / nearby) is prompted to react
   pwg_heard_<group>        Group pill + Say: "|<speakerToken>|<transform>|<speakerName>|<targetToken>|<text>"
                            -> the line has already been said through Playwright's own Say; once it has
                            been voiced, every member of the group answers it (not the speaker, and not
                            the target, who answers through the Say itself)
   pwg_spendtime            Spend time button (Hours Well Spent module): "|<partnerToken>|<group>|<hours>|<text>"
                            -> Hours Well Spent's SpendTimeTogether with the typed activity; no partner token =
                            the nearest follower (group "followers") or nearest person (group "nearby")
   pwg_hugme                the clicked character hugs the player (Paired Animations module: HugTarget)
   pwg_feed                 the player feeds on the clicked character (Paired Animations module: VampireBiteTarget)
   pwg_bathe                every follower in reach bathes (Bathing module: the bathe action)

 The Summon / God says buttons (pwg_summon, pwg_gods, pwg_godsay) belong to the Wintersun module's own
 script, PWG_Wintersun. Also hosts PerformEmote, the target of the SkyrimNet action PWG_Emote (see the
 emotes section).}

float Property NearbyRadius = 2048.0 Auto        ; ~29 m around the player for the "nearby" group
float Property FollowerReach = 3072.0 Auto       ; followers further than this are skipped (~44 m)
float Property EmoteNarrationCooldown = 6.0 Auto ; min real seconds between emote reaction narrations
float Property StaggerSeconds = 1.5 Auto          ; gap between prompts so replies queue in order
int Property MaxActors = 12 Auto                  ; safety cap per click

Event OnInit()
    Register()
EndEvent

; ModEvent registrations are refreshed on a slow loop so they survive any save/load edge case.
Function Register()
    RegisterForModEvent("PW_PrismaCommand", "OnPWGCommand")
    RegisterForSingleUpdate(30.0)
EndFunction

Event OnUpdate()
    Register()
EndEvent

Event OnPWGCommand(string eventName, string strArg, float numArg, Form akSender)
    string cmd = PipeField(strArg, 0)
    if StringUtil.Find(cmd, "pwg_", 0) != 0
        return
    endif
    if cmd == "pwg_summon" || cmd == "pwg_gods" || cmd == "pwg_godsay"
        return   ; the Wintersun module's PWG_Wintersun handles these
    endif
    if StringUtil.Find(cmd, "pwg_react_", 0) == 0
        string grp = StringUtil.Substring(cmd, 10, 0)
        if grp == "followers" || grp == "nearby"
            ReactGroup(grp == "followers", PipeRest(strArg, 4))
        endif
        return
    endif
    if cmd == "pwg_spendtime"
        SpendTime(ResolveActor(PipeField(strArg, 1)), PipeField(strArg, 2), PipeField(strArg, 3), PipeRest(strArg, 4))
        return
    endif
    if StringUtil.Find(cmd, "pwg_heard_", 0) == 0
        string hgrp = StringUtil.Substring(cmd, 10, 0)
        if hgrp == "followers" || hgrp == "nearby"
            string spTok = PipeField(strArg, 1)
            bool veSpeaker = StringUtil.GetLength(spTok) > 3 && StringUtil.Substring(spTok, 0, 3) == "ve:"   ; a virtual entity (e.g. a summoned god)
            Actor spActor = None
            if !veSpeaker
                spActor = ResolveActor(spTok)
            endif
            HeardGroup(hgrp == "followers", spActor, PipeField(strArg, 3), ResolveActor(PipeField(strArg, 4)), PipeField(strArg, 2) == "1", PipeRest(strArg, 5), veSpeaker)
        endif
        return
    endif
    Actor clicked = ResolveActor(PipeField(strArg, 1))
    if cmd == "pwg_hugme"
        HugPlayer(clicked)
        return
    elseif cmd == "pwg_feed"
        FeedOn(clicked)
        return
    elseif cmd == "pwg_bathe"
        BatheFollowers()
        return
    endif
    string rest = StringUtil.Substring(cmd, 4, 0)
    string group = rest
    string mood = ""
    int us = StringUtil.Find(rest, "_", 0)
    if us >= 0
        group = StringUtil.Substring(rest, 0, us)
        mood = StringUtil.Substring(rest, us + 1, 0)
    endif
    if group == "followers" || group == "nearby"
        PromptGroup(group == "followers", mood)
    endif
EndEvent

; ============================== spend time (Hours Well Spent) ==============================

; Runs Hours Well Spent's own SpendTimeTogether action, so its confirm box, fade, time skip, written
; account and skill practice all apply. Followers within its range are named as "also there".
Function SpendTime(Actor partner, string grp, string hoursText, string activity)
    Actor pl = Game.GetPlayer()
    ; With the Group pill on Followers, a To/As left over from an earlier button is only used when it is one of
    ; the followers; otherwise the nearest follower.
    if partner && partner != pl && grp == "followers"
        Faction followerFaction = Game.GetFormFromFile(0x0005C84E, "Skyrim.esm") as Faction
        if !(partner.IsPlayerTeammate() || (followerFaction && partner.GetFactionRank(followerFaction) >= 0))
            partner = None
        endif
    endif
    if !partner || partner == pl
        partner = NearestOf(grp == "followers")
    endif
    if !partner
        Debug.Notification("Playwright: pick who to spend the time with in To, or turn the Group pill on")
        return
    endif
    if activity == ""
        activity = "some time together"
    endif
    string args = "{\"activity\":\"" + JsonText(activity) + "\""
    if hoursText != ""
        args += ",\"hours\":\"" + hoursText + "\""
    endif
    SkyrimNetApi.ExecuteAction("SpendTimeTogether", partner, args + "}")
EndFunction

; The closest follower (followersOnly) or closest real person near the player.
Actor Function NearestOf(bool followersOnly)
    Actor pl = Game.GetPlayer()
    Actor[] cands = PO3_SKSEFunctions.GetActorsByProcessingLevel(0)
    Faction followerFaction = Game.GetFormFromFile(0x0005C84E, "Skyrim.esm") as Faction
    Keyword npcKw = Game.GetFormFromFile(0x00013794, "Skyrim.esm") as Keyword   ; ActorTypeNPC
    Cell plCell = pl.GetParentCell()
    bool interior = plCell && plCell.IsInterior()
    float radius = NearbyRadius
    if followersOnly
        radius = FollowerReach
    endif
    Actor best = None
    float bestDist = radius + 1.0
    int i = 0
    while i < cands.Length
        Actor a = cands[i]
        if a && a != pl && !a.IsDead() && !a.IsDisabled() && !a.IsInCombat() && a.Is3DLoaded() && IsRealPerson(a, npcKw, interior, plCell)
            float d = a.GetDistance(pl)
            bool isFollower = a.IsPlayerTeammate() || (followerFaction && a.GetFactionRank(followerFaction) >= 0)
            if d < bestDist && (!followersOnly || isFollower)
                best = a
                bestDist = d
            endif
        endif
        i += 1
    endwhile
    return best
EndFunction

; Escapes quotes and backslashes for a JSON string value.
string Function JsonText(string s)
    string out = ""
    int n = StringUtil.GetLength(s)
    int i = 0
    while i < n
        string ch = StringUtil.Substring(s, i, 1)
        if ch == "\"" || ch == "\\"
            out += "\\" + ch
        else
            out += ch
        endif
        i += 1
    endwhile
    return out
EndFunction

; ============================== group bathe ==============================

; Bathing module. Every follower in reach runs the bathe action from Bathing in Skyrim - Renewed's
; SkyrimNet / SeverActions plugin (it walks them to the nearest known water if they are not standing
; at any, then washes).
Function BatheFollowers()
    Actor pl = Game.GetPlayer()
    Actor[] cands = PO3_SKSEFunctions.GetActorsByProcessingLevel(0)
    Faction followerFaction = Game.GetFormFromFile(0x0005C84E, "Skyrim.esm") as Faction
    Keyword npcKw = Game.GetFormFromFile(0x00013794, "Skyrim.esm") as Keyword   ; ActorTypeNPC
    Cell plCell = pl.GetParentCell()
    bool interior = plCell && plCell.IsInterior()
    int sent = 0
    int i = 0
    while i < cands.Length && sent < MaxActors
        Actor a = cands[i]
        if a && a != pl && !a.IsDead() && !a.IsDisabled() && a.Is3DLoaded() && !a.IsInCombat() && a.GetDistance(pl) <= FollowerReach && IsRealPerson(a, npcKw, interior, plCell)
            if a.IsPlayerTeammate() || (followerFaction && a.GetFactionRank(followerFaction) >= 0)
                SkyrimNetApi.ExecuteAction("bathe", a, "{}")
                sent += 1
                Utility.Wait(0.3)
            endif
        endif
        i += 1
    endwhile
    if sent == 0
        Debug.Notification("Playwright: no followers in reach to bathe")
    else
        Debug.Notification("Playwright: sent " + sent + " follower(s) to bathe")
    endif
EndFunction

; ============================== group prompts ==============================

; Group react: register the typed text once as a scene event everyone hears, then prompt each member.
Function ReactGroup(bool followersOnly, string text)
    text = StripBrackets(text)
    if text != ""
        PW_Director.PersistentEvent(text, None, None)
    endif
    PromptGroup(followersOnly, "", text)
EndFunction

; Group heard: the line was just said through Playwright's Say; let it play, then the group answers it.
Function HeardGroup(bool followersOnly, Actor speaker, string speakerName, Actor target, bool transformed, string text, bool virtualSpeaker = false)
    if text == ""
        return
    endif
    if virtualSpeaker && speakerName == ""
        virtualSpeaker = false
    endif
    if !virtualSpeaker   ; a virtual entity has no Actor: keep its window name and skip nobody
        if !speaker
            speaker = Game.GetPlayer()
        endif
        if speakerName == "" || speakerName == "You" || speaker == Game.GetPlayer()   ; the window labels the player "Name (you)"
            speakerName = speaker.GetDisplayName()
        endif
    endif
    string heard = speakerName + " just said: \"" + text + "\""
    if StringUtil.Find(text, "[", 0) >= 0
        ; Playwright plays a bracketed Say as a stage direction the speaker acts out in their own words
        heard = speakerName + " has just acted out this direction from the player, in their own words: \"" + text + "\""
    elseif transformed
        heard = speakerName + " just said words to this effect: \"" + text + "\""
    endif
    WaitForSpeech(20.0)
    PromptGroup(followersOnly, "", text, speaker, heard, target)
EndFunction

string Function StripBrackets(string t)
    int n = StringUtil.GetLength(t)
    while n > 0 && (StringUtil.Substring(t, 0, 1) == "[" || StringUtil.Substring(t, 0, 1) == " ")
        t = StringUtil.Substring(t, 1, 0)
        n = StringUtil.GetLength(t)
    endwhile
    while n > 0 && (StringUtil.Substring(t, n - 1, 1) == "]" || StringUtil.Substring(t, n - 1, 1) == " ")
        t = StringUtil.Substring(t, 0, n - 1)
        n = StringUtil.GetLength(t)
    endwhile
    return t
EndFunction

Function PromptGroup(bool followersOnly, string mood, string reactTo = "", Actor skip = None, string heard = "", Actor skip2 = None)
    Actor pl = Game.GetPlayer()
    Actor[] cands = PO3_SKSEFunctions.GetActorsByProcessingLevel(0)
    Faction followerFaction = Game.GetFormFromFile(0x0005C84E, "Skyrim.esm") as Faction
    Keyword npcKw = Game.GetFormFromFile(0x00013794, "Skyrim.esm") as Keyword   ; ActorTypeNPC
    Cell plCell = pl.GetParentCell()
    bool interior = plCell && plCell.IsInterior()
    float radius = NearbyRadius
    if followersOnly
        radius = FollowerReach
    endif
    string animMood = AnimMood(mood)
    int prompted = 0
    int i = 0
    while i < cands.Length && prompted < MaxActors
        Actor a = cands[i]
        if a && a != pl && a != skip && a != skip2 && !a.IsDead() && !a.IsDisabled() && a.Is3DLoaded() && a.GetDistance(pl) <= radius && IsRealPerson(a, npcKw, interior, plCell)
            bool isFollower = a.IsPlayerTeammate() || (followerFaction && a.GetFactionRank(followerFaction) >= 0)
            if !followersOnly || isFollower
                if heard != ""
                    string hn = a.GetDisplayName()
                    PW_Director.Narration(heard + ". " + hn + " answers it now, out loud and in character: their own reply, reaction or opinion, in their own words. Never repeat or quote what was said.", a, None)
                elseif reactTo != ""
                    ; An empty nudge is dropped as a continuation while others are mid-conversation:
                    ; name the line, then let this reply play out before the next one is asked.
                    ; The text is the player's description of the moment, often "she says X" about someone else:
                    ; say so, or every member speaks it as their own line.
                    string nm = a.GetDisplayName()
                    PW_Director.Narration(SceneLead() + reactTo + "\". This is a stage direction, not a line to speak. If it describes something " + nm + " does or says, " + nm + " acts it out now in their own words. Otherwise " + nm + " reacts to it out loud, in character, with their own opinion, feelings or reply. Never repeat, quote or reword the description, and never retell it as if " + nm + " were the one doing it.", a, None)
                else
                    PromptOne(a, mood, animMood)
                endif
                prompted += 1
                if StaggerSeconds > 0.0
                    Utility.Wait(StaggerSeconds)
                endif
                if reactTo != ""
                    WaitForSpeech(20.0)
                endif
            endif
        endif
        i += 1
    endwhile
    string who = "everyone nearby"
    if followersOnly
        who = "your followers"
    endif
    if prompted == 0
        Debug.Notification("Playwright: no one to prompt (" + who + ")")
    elseif mood != ""
        Debug.Notification("Playwright: prompted " + prompted + " (" + who + ", " + mood + ")")
    else
        Debug.Notification("Playwright: prompted " + prompted + " (" + who + ")")
    endif
EndFunction

Function WaitForSpeech(float maxSeconds)
    {Give the last prompt time to reach the speech queue, then wait for the queue to drain.}
    float waited = 0.0
    while waited < 4.0 && SkyrimNetApi.GetSpeechQueueSize() == 0
        Utility.Wait(0.5)
        waited += 0.5
    endwhile
    while waited < maxSeconds && SkyrimNetApi.GetSpeechQueueSize() > 0
        Utility.Wait(0.5)
        waited += 0.5
    endwhile
EndFunction

Function PromptOne(Actor a, string mood, string animMood)
    if mood == ""
        ; same call Playwright's own "Prompt" button makes: speak now, no persistent event
        SkyrimNetApi.DirectNarration("", a, None)
        return
    endif
    if animMood != ""
        PlayEmote(a, animMood)
    endif
    PW_Director.Narration(a.GetDisplayName() + " speaks up now, " + MoodPhrase(mood) + ".", a, None)
EndFunction

string Function MoodPhrase(string mood)
    if mood == "angry"
        return "visibly angry and not hiding it"
    elseif mood == "happy"
        return "in a bright, happy mood"
    elseif mood == "sad"
        return "sad and subdued"
    elseif mood == "flirt"
        return "in a flirtatious, teasing mood"
    elseif mood == "playful"
        return "playful and joking around"
    elseif mood == "scared"
        return "frightened and on edge"
    endif
    return "feeling " + mood
EndFunction

; mood name -> the emote played with it ("" = none)
string Function AnimMood(string mood)
    if mood == "angry"
        return "Soldier: Provoke"
    elseif mood == "happy"
        return "Greeter: Express Happiness"
    elseif mood == "sad"
        return "Pilgrim: Mourn 1"
    elseif mood == "flirt"
        return "Greeter: Come Here"
    elseif mood == "playful"
        return "Patron: Belly Laugh"
    elseif mood == "scared"
        return "Servant: Scared Gesture"
    endif
    return ""
EndFunction

; ============================== paired actions ==============================

Function HugPlayer(Actor a)
    Actor pl = Game.GetPlayer()
    if !a || a == pl
        return
    endif
    SkyrimNetApi.ExecuteAction("HugTarget", a, "{\"akActor1\":\"" + JsonSafe(a.GetDisplayName()) + "\",\"akActor2\":\"" + JsonSafe(pl.GetDisplayName()) + "\"}")
EndFunction

Function FeedOn(Actor a)
    Actor pl = Game.GetPlayer()
    if !a || a == pl
        return
    endif
    SkyrimNetApi.ExecuteAction("VampireBiteTarget", pl, "{\"akActor1\":\"" + JsonSafe(pl.GetDisplayName()) + "\",\"akActor2\":\"" + JsonSafe(a.GetDisplayName()) + "\"}")
EndFunction

; ============================== emotes ==============================
; SkyrimNet action PWG_Emote (SKSE/Plugins/SkyrimNet/external/playwright-magelight/actions/pwg_emote.yaml)
; calls PerformEmote. It is hidden from the AI (always-false eligibility) and fired only from Playwright:
; the "Emote..." menu button opens its form (a dropdown of the 70 emotes below + Stop), "Stop emote"
; passes "Stop". The emote list follows Idle Animations WheelMenu SE's wheel; these are vanilla idle
; events played on the NPC directly, so that mod is not required. When it is installed, its lute / flute /
; drum music plays with the instrument emotes. A short narration of the gesture lets bystanders react.

float lastEmoteNarration = -100.0
int musicInstance = 0
Actor musicActor = None

Function PerformEmote(Actor akActor, string emote)
    if !akActor || akActor == Game.GetPlayer() || akActor.IsDead()
        return
    endif
    if musicActor == akActor
        StopMusic()
    endif
    if emote == "" || emote == "Stop"
        Debug.SendAnimationEvent(akActor, "IdleForceDefaultState")
        return
    endif
    string row = PlayEmote(akActor, emote)
    if row == ""
        return
    endif
    float now = Utility.GetCurrentRealTime()
    if now < lastEmoteNarration          ; real time restarts from 0 after a game restart
        lastEmoteNarration = -100.0
    endif
    if now - lastEmoteNarration >= EmoteNarrationCooldown
        lastEmoteNarration = now
        SkyrimNetApi.DirectNarration(ReplaceAt(PipeRest(row, 3), akActor.GetDisplayName()), None, None)
    endif
EndFunction

; Plays an emote's animation (and instrument music) on akActor, no narration. Returns its catalogue
; row, or "" if it couldn't play (unknown name, or seated with no seated variant).
string Function PlayEmote(Actor akActor, string emote)
    string row = EmoteRow(emote)
    if row == ""
        Debug.Notification("Playwright: unknown emote '" + emote + "'")
        return ""
    endif
    string ev = PipeField(row, 0)
    string sitEv = PipeField(row, 1)
    string music = PipeField(row, 2)
    bool sitting = akActor.GetSitState() != 0
    if sitting
        if sitEv == ""
            Debug.Notification(akActor.GetDisplayName() + " can't do that while sitting")
            return ""
        endif
        ev = sitEv
    else
        if akActor.IsWeaponDrawn()
            akActor.SheatheWeapon()
            Utility.Wait(1.5)
        endif
        Debug.SendAnimationEvent(akActor, "IdleForceDefaultState")
        Utility.Wait(0.3)
    endif
    ; two-stage emotes hold "enter+loop"
    int plus = StringUtil.Find(ev, "+", 0)
    if plus > 0
        Debug.SendAnimationEvent(akActor, StringUtil.Substring(ev, 0, plus))
        Utility.Wait(2.0)
        Debug.SendAnimationEvent(akActor, StringUtil.Substring(ev, plus + 1, 0))
    else
        Debug.SendAnimationEvent(akActor, ev)
    endif
    if music != ""
        PlayMusic(akActor, music)
    endif
    return row
EndFunction

Function PlayMusic(Actor akActor, string kind)
    StopMusic()
    int id = 0
    if kind == "lute"
        int r = Utility.RandomInt(0, 3)
        if r == 0
            id = 0x00E5DC
        elseif r == 1
            id = 0x00EB43
        elseif r == 2
            id = 0x00EB44
        else
            id = 0x00EB45
        endif
    elseif kind == "flute"
        id = 0x00F615 + Utility.RandomInt(0, 5)
    elseif kind == "drum"
        id = 0x00FB87 + Utility.RandomInt(0, 2)
    endif
    Sound s = Game.GetFormFromFile(id, "IdlePlayWheelMenu.esp") as Sound
    if s
        musicInstance = s.Play(akActor)
        musicActor = akActor
    endif
EndFunction

Function StopMusic()
    if musicInstance != 0
        Sound.StopInstance(musicInstance)
    endif
    musicInstance = 0
    musicActor = None
EndFunction

; "@" in the narration stands for the performer's name
string Function ReplaceAt(string t, string actorName)
    int p = StringUtil.Find(t, "@", 0)
    while p >= 0
        t = StringUtil.Substring(t, 0, p) + actorName + StringUtil.Substring(t, p + 1, 0)
        p = StringUtil.Find(t, "@", p + StringUtil.GetLength(actorName))
    endwhile
    return t
EndFunction

; A group prompt only reaches real, present people: named, humanoid (ActorTypeNPC) and - indoors -
; in the player's own cell. Mods spawn nameless helper actors for scenes/markers; prompting those
; made "people who aren't there" talk.
bool Function IsRealPerson(Actor a, Keyword npcKw, bool interior, Cell plCell)
    if a.GetDisplayName() == ""
        return false
    endif
    if npcKw && !a.HasKeyword(npcKw)
        return false
    endif
    if interior && a.GetParentCell() != plCell
        return false
    endif
    return true
EndFunction

; emote -> "standEvent|sitEvent|music|narration" (event names as Idle Animations WheelMenu SE plays them)
string Function EmoteRow(string k)
    if k == "Greeter: Give"
        return "Idlegive|||@ makes a movement with their hand, puts it in their pocket and then holds it out as if giving something."
    elseif k == "Greeter: Take"
        return "IdleTake|||@ reaches out and takes something, then puts their hand in their pocket."
    elseif k == "Greeter: Bow Down"
        return "IdleSilentBow|||@ makes a welcoming bow."
    elseif k == "Greeter: Welcome Gesture"
        return "IdleCO2Ceremony1Welcome|||@ makes a welcoming gesture with outstretched arms."
    elseif k == "Greeter: Wave Hand"
        return "IdleWave|||@ waves their arm."
    elseif k == "Greeter: Open Arms (shrug)"
        return "IdleDialogueWelcomeHandGesture|||@ spreads their hands and shrugs"
    elseif k == "Greeter: Express Happiness"
        return "IdleCiceroHappy|||@ waves their hands slightly, showing that they are glad to see those around them."
    elseif k == "Greeter: Come Here"
        return "IdleComeThisWay|||@ makes a beckoning gesture with their right hand. They beckon, as if to say, 'Come here.'"
    elseif k == "Greeter: Call Attention"
        return "IdleGetAttention|||@ waves both arms above their head to attract attention"
    elseif k == "Patron: Cheer"
        return "IdleCivilWarCheer|||@ cheers, shaking their fists in approval"
    elseif k == "Patron: Toast"
        return "IdleMQ201ToastStart+IdleMQ201Drink|||@ with their right hand takes out a goblet and raises it up for a toast."
    elseif k == "Patron: Belly Laugh"
        return "IdleLaugh|||@ starts laughing hard, holding their stomach."
    elseif k == "Patron: Eat Bread"
        return "IdleEatingStandingStart|ChairEatingStart||@ takes out half a loaf of bread and bites off a piece"
    elseif k == "Patron: Drink with Mug"
        return "IdleDrink|ChairDrinkingStart||@ takes out a mug and takes a sip."
    elseif k == "Patron: Applaud - Light 1"
        return "IdleApplaud2|||@ makes small claps with their hands"
    elseif k == "Patron: Applaud - Light 2"
        return "IdleApplaud3|||@ respectfully makes small claps with their hands."
    elseif k == "Patron: Applaud - Sarcastic"
        return "IdleApplaudSarcastic|||@ sarcastically applauds, clapping their hands."
    elseif k == "Patron: Applaud - Strong 1"
        return "IdleApplaud4|||@ starts clapping their hands very actively."
    elseif k == "Patron: Applaud - Strong 2"
        return "IdleApplaud5|||@ begins to clap their hands very actively above their head"
    elseif k == "Patron: Dance - Joker 1"
        return "IdleCiceroDance1|||@ starts dancing, waving their arms and tap dancing on their heels"
    elseif k == "Patron: Dance - Joker 2"
        return "IdleCiceroDance2|||@ claps their hands and starts dancing while clapping"
    elseif k == "Patron: Dance - Joker 3"
        return "IdleCiceroDance3|||@ perfoms a short dance on tiptoes"
    elseif k == "Patron: Dance - With Mug"
        return "IdleBarDrinkingStart|||@ starts dancing, holding a mug in their right hand"
    elseif k == "Patron: Play Drum"
        return "IdleDrumStart||drum|@ takes out a drum and starts playing it"
    elseif k == "Patron: Play Flute"
        return "IdlefluteStart||flute|@ takes out a flute and starts playing it."
    elseif k == "Patron: Play Lute"
        return "IdleLuteStart||lute|@ takes out a lute and starts playing it"
    elseif k == "Soldier: Provoke"
        return "IdleCombatShieldStart|||@ hits their chest twice with their right hand in a threatening position. @ is clearly provoking!"
    elseif k == "Soldier: Legion Salute"
        return "IdleSalute|||@ presses their right hand to their heart, making a brief gesture of salute."
    elseif k == "Soldier: Clean Sword"
        return "IdleCleanSword|||@ takes out a sword with their right hand and wipes it with their left hand."
    elseif k == "Soldier: Punch"
        return "IdlePrisonerBeat|||@ strikes with their right fist straight in front of them"
    elseif k == "Soldier: Stretch Body"
        return "IdleCombatStretchingStart|||@ stretches shoulders, moving elbows back."
    elseif k == "Soldier: At Attention"
        return "IdleSnaptoAttention|||@ stands at attention like a soldier."
    elseif k == "Soldier: Blow Horn"
        return "IdleBlowHornImperial|||@ takes out a long horn and starts blowing."
    elseif k == "Soldier: Hands Up"
        return "IdleSurrender|||@ raises hands up, showing that @ surrenders!"
    elseif k == "Soldier: Cower"
        return "IdleCowering|||@ curls up into a ball, covering their head with their hands, as if covering themself."
    elseif k == "Scholar: Teach"
        return "IdleGreyBeardWordTeach|||@ makes a movement with their right hand in front of them, as if explaining something."
    elseif k == "Scholar: Study"
        return "IdleStudy|||@ rubs their chin with the fingers of their left hand, showing that @ is in deep thoughts. @ is thinking."
    elseif k == "Scholar: Read Book"
        return "Idlebook_readtg06|ChairReadingStart||@ takes out a book and starts reading."
    elseif k == "Scholar: Take Notes"
        return "IdleWriteLedgerenter+IdleWriteLedgerwrite|||@ takes out a notepad and a pen and starts writing something down."
    elseif k == "Scholar: Discuss"
        return "IdleDialogueHandOnChinGesture|||@'s gestures show that they are discussing something"
    elseif k == "Scholar: Examine"
        return "IdleExamine|||@ folds their arms across their chest. @ also looks with a searching gaze."
    elseif k == "Scholar: Read Note"
        return "IdleNoteRead|||@ takes a notebook out of their pocket and starts reading."
    elseif k == "Scholar: Agitate"
        return "IdleCiceroAgitated|||@ waves their arms sharply, as if persistently agitating."
    elseif k == "Pilgrim: Look Far"
        return "IdleLookFar|||@ raises their left hand and presses it to their forehead, as if looking into the distance."
    elseif k == "Pilgrim: Pray"
        return "IdlePray|||@ stretches their arms slightly in front of them, palms up, as if praying"
    elseif k == "Pilgrim: Meditate"
        return "IdleGreybeardMeditateEnter|||@ kneels, presses their hands to their waist and lowers their head in prayer or meditation."
    elseif k == "Pilgrim: Perform Ritual"
        return "IdleRitualStart|||@ makes two arm swings and then stands in a pose with arms crossed above head."
    elseif k == "Pilgrim: Point Far 1"
        return "IdlePointfar_01|||@ points their finger in front of them while holding their hand above their head as if pointing upwards."
    elseif k == "Pilgrim: Point Far 2"
        return "IdlePointfar_02|||@ points their finger in front of them."
    elseif k == "Pilgrim: Point Close"
        return "IdlePointClose|||@ points with their hand slightly downwards, as if pointing down but still in front of them."
    elseif k == "Pilgrim: Mourn 1"
        return "IdleGrave_01|||@ stands up straight and crosses their hands at their waist, as if paying tribute to the deceased"
    elseif k == "Pilgrim: Mourn 2"
        return "IdleGrave_02|||@ crosses their arms behind their back, showing respect"
    elseif k == "Pilgrim: Pay Respect"
        return "IdleBracedPain|||@ crosses arms in front of them and then spreads them apart, making a small bow as a sign of respect."
    elseif k == "Servant: Hoe"
        return "IdleHoe|||@ takes out a hoe and begins to cultivate the land"
    elseif k == "Servant: Wipe Brow"
        return "IdleWipeBrow|||@ wipes sweat from their forehead/brows."
    elseif k == "Servant: Sweep Floor"
        return "IdleLooseSweepingStart|||@ takes out a broom and starts sweeping the floor."
    elseif k == "Servant: Feed Chickens"
        return "IdleFeedChicken|||@ takes out a basket and starts throwing something out of it onto the ground"
    elseif k == "Servant: Scared Gesture"
        return "IdleDialogueDefensiveHandGesture|||@ sharply raises their hands in front of themself, slightly frightened"
    elseif k == "Servant: Holding Tray"
        return "IdleMQ201HoldingDrinkTray|||@ takes out a tray with four cups on it"
    elseif k == "Servant: Kneel Search"
        return "IdleKneeling|||@ gets down on one knee and starts touching the ground with right hand, looking at what's below, as if searching for something."
    elseif k == "Servant: Stand Search"
        return "IdleSearchingTable|||@ standing, looking around"
    elseif k == "Servant: Pick Up"
        return "idlepickup_ground|||@ squats down, makes a movement with their left hand, picking something up from the ground and stands up."
    elseif k == "Servant: Crouch Search"
        return "IdleSearchingChest|||@ squats down, looking around."
    elseif k == "Rester: Sit on Ground"
        return "IdleSitCrossLeggedEnter|||@ sits on the ground with their legs crossed."
    elseif k == "Rester: Doze Off"
        return "IdleSleepNod|||@ stands there, showing that @ having a hard time staying awake. @'s eyes are already warming up, and @ is barely fighting sleep."
    elseif k == "Rester: Lay Down"
        return "IdleLayDownEnter|||@ lies down and throws their hands behind their head"
    elseif k == "Rester: Warm Hands - Crouched"
        return "IdleWarmHandsCrouched|||@ sits down and stretches their arms out in front of them. Stretches out their hands as if warming them from the nearest source of heat."
    elseif k == "Rester: Warm Hands - Standing"
        return "IdleWarmHandsStanding|||@ standing, stretches their hands out in front of them, as if warming them"
    elseif k == "Rester: Keep Warm"
        return "IdleWarmarms|||@ warms their hand. Rubs their left hand against their right arm and right hand against left arm. This gesture shows that @ feels cold."
    elseif k == "Rester: Kneel"
        return "IdleKneelingEnter|||@ drops down onto one knee and lowers their head."
    endif
    return ""
EndFunction

; ============================== helpers ==============================

string Function JsonSafe(string s)
    ; names never contain quotes in practice; drop any so the JSON stays valid
    int q = StringUtil.Find(s, "\"", 0)
    while q >= 0
        s = StringUtil.Substring(s, 0, q) + StringUtil.Substring(s, q + 1, 0)
        q = StringUtil.Find(s, "\"", 0)
    endwhile
    return s
EndFunction

Actor Function ResolveActor(string token)
    if token == ""
        return None
    elseif token == "player"
        return Game.GetPlayer()
    elseif StringUtil.GetLength(token) >= 2 && StringUtil.Substring(token, 0, 2) == "0x"
        return Game.GetFormEx(HexToInt(StringUtil.Substring(token, 2, 0))) as Actor
    endif
    return SkyrimNetApi.FindActorByName(token)
EndFunction

int Function HexToInt(string s)
    string digits = "0123456789abcdef"
    int val = 0
    int i = 0
    int n = StringUtil.GetLength(s)
    while i < n
        int d = StringUtil.Find(digits, StringUtil.Substring(s, i, 1), 0)
        if d >= 0
            val = val * 16 + d
        endif
        i += 1
    endwhile
    return val
EndFunction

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

; Magelight edition: how a Group "describe the scene" direction opens. In Director Mode the player has
; left the scene, so the direction is not presented as theirs.
string Function SceneLead()
    if PW_Director.IsOn()
        return "What is happening in the scene: \""
    endif
    return "The player describes what is happening in the scene: \""
EndFunction
