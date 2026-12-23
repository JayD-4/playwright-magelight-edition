Scriptname PW_Controller extends ReferenceAlias
{Playwright controller (Magelight edition). The control panel (SNPlaywright.dll, shown through
 Magelight UI) is the sole control surface - it forwards button + keyboard actions here as the
 PW_PrismaCommand ModEvent (the event keeps its old name so button add-ons keep working). The only
 registered hotkey is the panel toggle (MCM-rebindable, optionally gated behind a modifier). Action
 functions are public so the MCM Status page and the panel bridge can invoke them directly.}

; --- Rebindable key (DXScanCode). Defaults to F11 (0x57); rebind in the MCM. ---
Int Property PrismaKey        = 87 Auto ; open/close the panel (87 = DXScanCode F11; needs SNPlaywright.dll + Magelight UI). Old name kept for existing saves.

; --- Modifier gate for the panel toggle. ---
Int  Property ModifierKey     = 42 Auto    ; DXScanCode held to arm the panel key (42 = LShift; -1/0 = none)
Bool Property RequireModifier = true Auto  ; if true, the panel key only fires while ModifierKey is held

; --- Options. ---
Bool Property NpcSayVerbatim = true Auto ; NPC Say w/ Transform OFF: false = literal (dialogue text/memory, not voiced), true = verbatim (voiced via narration). Default: verbatim.
Bool Property NpcSayExtras = false Auto ; Magelight edition: the panel's Ad-lib pill (sent as "adlib|0/1"). Verbatim NPC Say: false = the exact line and nothing more (default); true = the line first, then a line or two of the NPC's own.

; --- Sleep-talk murmuring (ambient dream-speech channel; does NOT route through the
;     speaker selector, so no one is ever pulled into a conversation with the sleeper). ---
Bool  Property SleeptalkMurmur = true Auto  ; if true, sleep-talkers occasionally mutter dream fragments aloud
Float Property MurmurInterval  = 30.0 Auto  ; seconds between murmur checks
Float Property MurmurChance    = 0.35 Auto  ; per-check chance each nearby sleep-talker murmurs

Bool _murmurLoop = false   ; true while the murmur OnUpdate loop is scheduled
Bool _pdWasEnabled = true  ; remembers the player's autonomous-thought setting to restore on OFF
Bool _pmOff = false        ; Magelight edition: true while Director Mode has SkyrimNet's player memories switched off

; --- Scenario suppression: while a scene plays, NPC world-event reactions and the GameMaster
;     agent are forced OFF so off-script interjections / autonomous scene-planning don't derail
;     the authored beats. Saved-then-restored via GetConfigBool/PatchConfig (the same proven path
;     ToggleDirector uses for PlayerDialogue) rather than the TriggerToggle* hotkey-sims, which
;     can't read prior state and no-op while the panel holds focus. ---
Bool _scActive   = false   ; true while a scenario run is suppressing
Bool _scReactWas = true    ; saved Events.global.npcReactionsEnabled
Bool _scGmWas    = true     ; saved game.gamemaster.agentEnabled

; Magelight edition: PatchConfig writes SkyrimNet's config files, so a scene (or Director Mode) still on
; when the game quits used to leave its switches saved off. What they switch off is also noted in
; Data\SKSE\Plugins\StorageUtilData\Playwright\scene_state.json (PapyrusUtil) and switched back on at
; the next load if the game quit first - see RestoreAfterQuit.
String Property PW_STATE_FILE = "Playwright/scene_state.json" AutoReadOnly

; ------------------------------------------------------------------ factions
Faction Function GetBlacklistFaction()
    Return Game.GetFormFromFile(0x12DB, "SkyrimNet.esp") as Faction
EndFunction

Faction Function GetAsleepFaction()
    Return Game.GetFormFromFile(0x801, "SNPlaywright.esp") as Faction
EndFunction

Faction Function GetSleeptalkFaction()
    Return Game.GetFormFromFile(0x803, "SNPlaywright.esp") as Faction
EndFunction

; Hold a deep-sleeping actor in place so the game's AI can't get them up or send them
; wandering: SetUnconscious(true) turns the actor's AI fully off. They're unresponsive
; anyway in deep sleep, so the AI-off is exactly what we want; SkyrimNet also treats
; unconscious actors as out cold. (Per KNOWLEDGEBASE, SetUnconscious does NOT ragdoll —
; they stay put, not collapse.) Never the player (freezing the player would strip control);
; the player's "sleep" is just the deaf/state flag.
; CAVEAT: an unconscious actor that isn't essential/protected dies in ONE hit, so only
; deep-sleep NPCs where combat can't reach them.
; NOTE: only DEEP sleep freezes. Sleep-talk gets no hold — rooting via SetDontMove was
; tried and didn't keep the actor in bed (tested in-game), so it was dropped; a sleep-talker
; keeps full AI so the murmur loop can still voice them.
Function FreezeSleeper(Actor t)
    If !t || t == Game.GetPlayer()
        Return
    EndIf
    t.SetUnconscious(true)
EndFunction

; Release the unconscious hold — on wake, or when switching deep sleep -> sleep-talk (which
; must clear it so the actor's AI comes back and they can murmur). Idempotent.
Function UnfreezeSleeper(Actor t)
    If !t || t == Game.GetPlayer()
        Return
    EndIf
    t.SetUnconscious(false)
EndFunction

; ------------------------------------------------------------------ lifecycle
Event OnInit()
    RegisterKeys()
    RegisterDecorators()
    RegisterActions()
    RegisterPrismaEvents()
EndEvent

Event OnPlayerLoadGame()
    RestoreAfterQuit()   ; Magelight edition: undo what an unfinished scene left switched off
    RegisterKeys()
    RegisterDecorators()
    RegisterActions()
    RegisterPrismaEvents()
EndEvent

; The PrismaUI panel lives in SNPlaywright.dll. It enumerates the nearby cast and
; pushes it to the web view itself; we only need to receive the action payloads it
; forwards. The DLL fires "PW_PrismaCommand" as a simple SKSE ModEvent (strArg =
; "action|targetId|text") which this alias handles. Re-register every load -- mod
; event registrations don't survive a reload.
Function RegisterPrismaEvents()
    RegisterForModEvent("PW_PrismaCommand", "OnPrismaCommand")
EndFunction

; SkyrimNet decorators are runtime registrations that don't survive a reload, so
; (re)register them every load. These expose the
; "deaf window" (game-seconds) so event_history.prompt can permanently drop events
; an actor couldn't perceive while asleep.
Function RegisterDecorators()
    SkyrimNetApi.RegisterDecorator("pw_deaf_start", "PW_Controller", "PW_DeafStart")
    SkyrimNetApi.RegisterDecorator("pw_deaf_end", "PW_Controller", "PW_DeafEnd")
EndFunction

; Expose Playwright's sleep mechanic to SkyrimNet as LLM-invocable actions, so an NPC can
; decide to lie down and sleep (or wake) on its own, they show up in the panel's Actions…
; list, and other mods can drive them via ExecuteAction. The heavy lifting stays in the
; instance functions (PrismaSleep/Sleeptalk/Wake) with all their faction / deaf-window /
; freeze / murmur bookkeeping; the global handlers below just reroute to the alias.
; Unregister-then-register so re-registering every load is idempotent (no dupes).
Function RegisterActions()
    SkyrimNetApi.UnregisterAction("pw_deep_sleep")
    SkyrimNetApi.RegisterAction("pw_deep_sleep", \
        "Lie down and fall into a deep, unresponsive sleep. Use ONLY when you are safe, at ease, and genuinely intend to sleep (e.g. exhausted, told to rest, or settling in for the night) - you will be unconscious and unaware until woken.", \
        "PW_Controller", "PW_Sleep_IsEligible", \
        "PW_Controller", "PW_Sleep_Execute", \
        "", "PAPYRUS", 1, "", "", "sleep")

    SkyrimNetApi.UnregisterAction("pw_sleep_talk")
    SkyrimNetApi.RegisterAction("pw_sleep_talk", \
        "Drift into a restless, murmuring sleep - asleep and unaware of your surroundings, but still muttering dream-fragments aloud. Use when dozing off lightly rather than passing out completely.", \
        "PW_Controller", "PW_Sleeptalk_IsEligible", \
        "PW_Controller", "PW_Sleeptalk_Execute", \
        "", "PAPYRUS", 1, "", "", "sleep")

    SkyrimNetApi.UnregisterAction("pw_wake")
    SkyrimNetApi.RegisterAction("pw_wake", \
        "Stir and wake up from sleep. Use when something rouses you or you have rested enough.", \
        "PW_Controller", "PW_Wake_IsEligible", \
        "PW_Controller", "PW_Wake_Execute", \
        "", "PAPYRUS", 1, "", "", "sleep")
EndFunction

; --- Deaf-window tracking (so a woken actor doesn't "remember" what was said while
;     they were asleep). Stored per-actor in game-seconds (GetCurrentGameTime*86400,
;     the same unit as SkyrimNet's event.gameTime). DeafEnd == 0 means "still deaf".
Function BeginDeaf(Actor t)
    StorageUtil.SetFloatValue(t, "PW_DeafStart", Utility.GetCurrentGameTime() * 86400.0)
    StorageUtil.SetFloatValue(t, "PW_DeafEnd", 0.0)
EndFunction

Function EndDeaf(Actor t)
    StorageUtil.SetFloatValue(t, "PW_DeafEnd", Utility.GetCurrentGameTime() * 86400.0)
EndFunction

; Decorator bodies (called by SkyrimNet as pw_deaf_start(uuid) / pw_deaf_end(uuid)).
; Returned as strings; the prompt coerces with float().
String Function PW_DeafStart(Actor a) Global
    Return StorageUtil.GetFloatValue(a, "PW_DeafStart", 0.0) as String
EndFunction

String Function PW_DeafEnd(Actor a) Global
    Return StorageUtil.GetFloatValue(a, "PW_DeafEnd", 0.0) as String
EndFunction

; Only the panel-toggle key is registered now (the radial wheel and the per-action
; hotkeys were retired in v0.7 — the PrismaUI panel covers everything).
Function RegisterKeys()
    UnregisterForAllKeys()
    If PrismaKey > 0
        RegisterForKey(PrismaKey)
    EndIf
    PushKeyConfig()
EndFunction

; Mirror the panel-toggle binding to SNPlaywright.dll. The DLL needs it because, while the panel
; is OPEN, its keyboard capture swallows the toggle key before this script's RegisterForKey sink
; can see it -- so OnKeyDown can't fire to close the panel in normal gameplay (it only reaches us
; over a vanilla dialogue, where the DLL yields the keyboard). With the binding, the DLL closes
; the panel itself. Sent on every load and whenever the key/modifier is rebound (via RegisterKeys).
; Packed as "prismaKey|modifierKey|requireModifier(0/1)".
Function PushKeyConfig()
    String cfg = (PrismaKey as String) + "|" + (ModifierKey as String) + "|"
    If RequireModifier
        cfg += "1"
    Else
        cfg += "0"
    EndIf
    SendModEvent("PW_PrismaKeys", cfg, 0.0)
EndFunction

Event OnKeyDown(Int keyCode)
    ; Optional modifier gate: ignore the panel key unless the
    ; configured modifier is held. The panel toggle must fire even while the panel is
    ; OPEN (which puts the game in menu mode), so there is no menu-mode guard.
    If RequireModifier && ModifierKey > 0 && !Input.IsKeyPressed(ModifierKey)
        Return
    EndIf
    If keyCode == PrismaKey
        TogglePrismaPanel()
    EndIf
EndEvent

; Ask SNPlaywright.dll to open/close the PrismaUI panel. The DLL listens for this
; simple SKSE ModEvent (its C++ ModCallbackEvent sink). No-op if the DLL/Prisma UI
; isn't installed. Lets the panel key live in the MCM like every other binding.
Function TogglePrismaPanel()
    SendModEvent("PW_PrismaToggle", "", 0.0)
EndFunction

; ------------------------------------------------------------------ status
Bool Function IsDirectorOn()
    Faction blf = GetBlacklistFaction()
    Return (blf != None) && Game.GetPlayer().IsInFaction(blf)
EndFunction

; ------------------------------------------------------------------ director
Function ToggleDirector()
    Faction blf = GetBlacklistFaction()
    If !blf
        Debug.Notification("Director Mode: SkyrimNet faction not found")
        Return
    EndIf
    Actor pl = Game.GetPlayer()
    If pl.IsInFaction(blf)
        ; --- Director Mode OFF: rejoin the scene ---
        pl.RemoveFromFaction(blf)
        If _pdWasEnabled
            SkyrimNetApi.PatchConfig("PlayerDialogue", "{\"enabled\": true}")
        EndIf
        If _pmOff
            SkyrimNetApi.PatchConfig("MemoryFilter", "{\"AllowPlayerMemories\": true}")
            _pmOff = false
        EndIf
        JsonUtil.SetIntValue(PW_STATE_FILE, "director", 0)
        JsonUtil.Save(PW_STATE_FILE)
        Debug.Notification("Director Mode: OFF")
        SendModEvent("PW_PrismaDirector", "", 0.0)
    Else
        ; --- Director Mode ON: leave the scene ---
        pl.AddToFaction(blf)
        _pdWasEnabled = SkyrimNetApi.GetConfigBool("PlayerDialogue", "enabled", true)
        SkyrimNetApi.PatchConfig("PlayerDialogue", "{\"enabled\": false}")
        ; Magelight edition: the player has left the scene, so they form no memories of it, and PW_Director
        ; keeps Playwright's own scene events out of their hearing.
        _pmOff = SkyrimNetApi.GetConfigBool("MemoryFilter", "AllowPlayerMemories", true)
        If _pmOff
            SkyrimNetApi.PatchConfig("MemoryFilter", "{\"AllowPlayerMemories\": false}")
        EndIf
        JsonUtil.SetIntValue(PW_STATE_FILE, "director", 1)
        JsonUtil.SetIntValue(PW_STATE_FILE, "directorPd", _pdWasEnabled as Int)
        JsonUtil.SetIntValue(PW_STATE_FILE, "directorPm", _pmOff as Int)
        JsonUtil.Save(PW_STATE_FILE)
        Debug.Notification("Director Mode: ON - you have left the scene")
        SendModEvent("PW_PrismaDirector", "", 1.0)
    EndIf
EndFunction

; ------------------------------------------------------------------ scenario suppression
; Force NPC reactions + GameMaster OFF for the duration of a scenario, saving prior state.
; Guarded by _scActive so a double-start can't overwrite the saved originals with already-off
; values (which would leave them stuck off after the scene). Idempotent.
Function SceneSuppressOn()
    If _scActive
        Return
    EndIf
    _scActive = true
    _scReactWas = SkyrimNetApi.GetConfigBool("Events", "global.npcReactionsEnabled", true)
    If _scReactWas
        SkyrimNetApi.PatchConfig("Events", "{\"global\":{\"npcReactionsEnabled\":false}}")
    EndIf
    ; Magelight edition: pause the GameMaster AGENT (gamemaster.agentEnabled, what SkyrimNet's GameMaster
    ; hotkey toggles), not gamemaster.enabled. SkyrimNet reads that master switch once at startup to decide
    ; whether to run its conversation system at all, so a scene still running when the game quit used to
    ; leave it saved off, and nobody spoke after the next launch.
    _scGmWas = SkyrimNetApi.GetConfigBool("game", "gamemaster.agentEnabled", true)
    If _scGmWas
        SkyrimNetApi.PatchConfig("game", "{\"gamemaster\":{\"agentEnabled\":false}}")
    EndIf
    JsonUtil.SetIntValue(PW_STATE_FILE, "scene", 1)
    JsonUtil.SetIntValue(PW_STATE_FILE, "sceneReact", _scReactWas as Int)
    JsonUtil.SetIntValue(PW_STATE_FILE, "sceneAgent", _scGmWas as Int)
    JsonUtil.Save(PW_STATE_FILE)
    Debug.Notification("Scene: reactions + GameMaster paused")
EndFunction

; Restore whatever SceneSuppressOn turned off. No-op if no scene is active.
Function SceneSuppressOff()
    If !_scActive
        Return
    EndIf
    If _scReactWas
        SkyrimNetApi.PatchConfig("Events", "{\"global\":{\"npcReactionsEnabled\":true}}")
    EndIf
    If _scGmWas
        SkyrimNetApi.PatchConfig("game", "{\"gamemaster\":{\"agentEnabled\":true}}")
    EndIf
    _scActive = false
    JsonUtil.SetIntValue(PW_STATE_FILE, "scene", 0)
    JsonUtil.Save(PW_STATE_FILE)
    Debug.Notification("Scene: reactions + GameMaster restored")
EndFunction

; Magelight edition: undo what a scene / Director Mode switched off when the game quit before it was
; switched back on. Runs at every load; a Director Mode that is genuinely still on in this save is left alone.
Function RestoreAfterQuit()
    Bool restored = false
    If JsonUtil.GetIntValue(PW_STATE_FILE, "scene", 0) == 1
        If JsonUtil.GetIntValue(PW_STATE_FILE, "sceneReact", 0) == 1
            SkyrimNetApi.PatchConfig("Events", "{\"global\":{\"npcReactionsEnabled\":true}}")
        EndIf
        If JsonUtil.GetIntValue(PW_STATE_FILE, "sceneAgent", 0) == 1
            SkyrimNetApi.PatchConfig("game", "{\"gamemaster\":{\"agentEnabled\":true}}")
        EndIf
        JsonUtil.SetIntValue(PW_STATE_FILE, "scene", 0)
        _scActive = false
        restored = true
    EndIf
    If JsonUtil.GetIntValue(PW_STATE_FILE, "director", 0) == 1 && !IsDirectorOn()
        If JsonUtil.GetIntValue(PW_STATE_FILE, "directorPd", 0) == 1
            SkyrimNetApi.PatchConfig("PlayerDialogue", "{\"enabled\": true}")
        EndIf
        If JsonUtil.GetIntValue(PW_STATE_FILE, "directorPm", 0) == 1
            SkyrimNetApi.PatchConfig("MemoryFilter", "{\"AllowPlayerMemories\": true}")
        EndIf
        _pmOff = false
        JsonUtil.SetIntValue(PW_STATE_FILE, "director", 0)
        restored = true
    EndIf
    If restored
        JsonUtil.Save(PW_STATE_FILE)
        Debug.Notification("Playwright: restored settings an unfinished scene left switched off")
    EndIf
EndFunction

; ------------------------------------------------------------------ deep sleep (unconscious)
Function AsleepSelf()
    ToggleAsleepActor(Game.GetPlayer())
EndFunction

; Deep sleep: deaf AND unresponsive — others see them as unconscious, and they are
; hard-excluded from the speaker selector (cannot be picked to talk).
Function ToggleAsleepActor(Actor t)
    Faction slf = GetAsleepFaction()
    Faction stf = GetSleeptalkFaction()
    If !slf
        Debug.Notification("Deep Sleep faction not found")
        Return
    EndIf
    If t.IsInFaction(slf)
        t.RemoveFromFaction(slf)
        EndDeaf(t)
        UnfreezeSleeper(t)
        PW_Director.PersistentEvent(t.GetDisplayName() + " stirs and wakes up.", t, None)
        Debug.Notification(t.GetDisplayName() + " is awake")
    Else
        ; the two sleep modes are mutually exclusive
        Bool wasTalk = stf && t.IsInFaction(stf)
        If wasTalk
            t.RemoveFromFaction(stf)
        EndIf
        t.AddToFaction(slf)
        ; Open the deaf window only when coming from awake — a deep<->talk switch is one
        ; continuous deaf period, so we keep the original start time.
        If !wasTalk
            BeginDeaf(t)
        EndIf
        ; Tell SkyrimNet so nearby NPCs perceive the state change. RegisterPersistentEvent
        ; informs without triggering a dialogue reaction, so it adds no new leak vector.
        PW_Director.PersistentEvent(t.GetDisplayName() + " has fallen into a deep, unresponsive sleep.", t, None)
        Debug.Notification(t.GetDisplayName() + " is in a deep sleep")
        ; Freeze LAST. Deep sleep -> SetUnconscious (AI off so they can't get up).
        FreezeSleeper(t)
    EndIf
EndFunction

; ------------------------------------------------------------------ sleep-talk
Function SleeptalkSelf()
    ToggleSleeptalkActor(Game.GetPlayer())
EndFunction

; Sleep-talk: deaf (perceives nothing) but may still mutter dream-speech via the ambient
; murmur loop (NOT the speaker selector), so others hear murmuring without being routed
; into a conversation with them. Mutually exclusive with deep sleep.
Function ToggleSleeptalkActor(Actor t)
    Faction stf = GetSleeptalkFaction()
    Faction slf = GetAsleepFaction()
    If !stf
        Debug.Notification("Sleep-talk faction not found")
        Return
    EndIf
    If t.IsInFaction(stf)
        t.RemoveFromFaction(stf)
        EndDeaf(t)
        UnfreezeSleeper(t)
        PW_Director.PersistentEvent(t.GetDisplayName() + " stirs and wakes up.", t, None)
        Debug.Notification(t.GetDisplayName() + " is awake")
    Else
        Bool wasDeep = slf && t.IsInFaction(slf)
        If wasDeep
            t.RemoveFromFaction(slf)
        EndIf
        t.AddToFaction(stf)
        ; Continuous deaf period across a deep<->talk switch — only open the window when
        ; coming from awake.
        If !wasDeep
            BeginDeaf(t)
        EndIf
        StartMurmurLoop()
        PW_Director.PersistentEvent(t.GetDisplayName() + " has drifted into a restless sleep, murmuring softly.", t, None)
        Debug.Notification(t.GetDisplayName() + " is now sleep-talking")
        ; Sleep-talk has no hold (so the murmur loop's AI can run). Clear any SetUnconscious
        ; left over from a deep-sleep -> sleep-talk switch.
        UnfreezeSleeper(t)
    EndIf
EndFunction

; ------------------------------------------------------------------ sleep-talk murmur loop
; Ambient channel: every MurmurInterval seconds, each loaded sleep-talker near the player
; has a MurmurChance to utter a dream fragment via DirectNarration. This DELIBERATELY
; bypasses the speaker selector (where sleep-talkers are hard-excluded to stop leaks), so
; they murmur without anyone being routed to converse WITH them. dialogue_response.prompt's
; PW_SleeptalkFaction clause shapes the empty-content response into incoherent sleep-talk.
Function StartMurmurLoop()
    If SleeptalkMurmur && !_murmurLoop
        _murmurLoop = true
        RegisterForSingleUpdate(MurmurClampedInterval())
    EndIf
EndFunction

Float Function MurmurClampedInterval()
    Float iv = MurmurInterval
    If iv < 5.0
        iv = 5.0
    EndIf
    Return iv
EndFunction

Event OnUpdate()
    If !SleeptalkMurmur
        _murmurLoop = false
        Return
    EndIf
    Faction stf = GetSleeptalkFaction()
    Actor pl = Game.GetPlayer()
    Cell c = pl.GetParentCell()
    Bool any = false
    If stf && c
        Int n = c.GetNumRefs(43) ; 43 = kActorCharacter
        Int i = 0
        While i < n
            Actor a = c.GetNthRef(i, 43) as Actor
            If a && a != pl && a.Is3DLoaded() && a.IsInFaction(stf)
                any = true
                If pl.GetDistance(a) < 2000.0 && Utility.RandomFloat(0.0, 1.0) < MurmurChance
                    SkyrimNetApi.DirectNarration("", a, None)
                EndIf
            EndIf
            i += 1
        EndWhile
    EndIf
    ; Keep ticking while a sleep-talker is loaded near the player; otherwise let the loop
    ; sleep until the next time someone is put into sleep-talk (or murmuring is toggled on).
    If any
        RegisterForSingleUpdate(MurmurClampedInterval())
    Else
        _murmurLoop = false
    EndIf
EndEvent

; ------------------------------------------------------------------ nearest actor
; Closest nearby actor to the player (excluding the player), or None if none found. Samples the
; SkyrimNet interaction radius the same way NarrateText does (FindRandomActorFromRef is random,
; so take several and keep the closest). Used to anchor system/narration events when the player
; has no explicit target, so the event surfaces in the local scene and the player perceives it.
Actor Function NearestActor()
    Actor pl = Game.GetPlayer()
    Float radius = SkyrimNetApi.GetConfigFloat("game", "interaction.maxDistance", 1600.0)
    Actor best = None
    Float bestDist = 0.0
    Int tries = 0
    While tries < 12
        Actor cand = Game.FindRandomActorFromRef(pl, radius)
        If cand && cand != pl
            Float dist = pl.GetDistance(cand)
            If !best || dist < bestDist
                best = cand
                bestDist = dist
            EndIf
        EndIf
        tries += 1
    EndWhile
    Return best
EndFunction

; ------------------------------------------------------------------ narrate
; Voice a scene event.
;   - A nearby profiled NPC (the panel pick, or a randomly-sampled one in talk range) ->
;     DirectNarration addressing it as the TARGET: it perceives and may react. The normal case --
;     narration lands on whoever is around.
;   - Player is ALONE (no profiled NPC in range) -> a silent RegisterPersistentEvent so the line is
;     still VISIBLE without forcing a reaction. It only surfaces when originatingActor is set (cf.
;     SystemEvent / SkyrimNet event 39: originator set, target empty), so originate from the nearest
;     sampled actor if there is one, else the player. Target stays empty.
; Search radius = SkyrimNet's live interaction range (interaction.maxDistance: normal vs whisper).
Function NarrateText(String narration, Actor preferred)
    If narration == ""
        Return
    EndIf
    Actor pl = Game.GetPlayer()
    Actor named = preferred                                    ; panel pick, if any
    If named == pl
        named = None                                           ; the player is never the narration target
    EndIf
    Actor fallback = None                                      ; closest sampled actor (originator for the alone case)
    If !named
        Float radius = SkyrimNetApi.GetConfigFloat("game", "interaction.maxDistance", 1600.0)
        Float bestDist = 0.0
        Int tries = 0
        ; Sample the talk range; FindRandomActorFromRef is random, so take several and keep the
        ; closest. The first profiled (named, non-virtual) one becomes the narration target.
        While !named && tries < 12
            Actor cand = Game.FindRandomActorFromRef(pl, radius)
            If cand && cand != pl
                Float dist = pl.GetDistance(cand)
                If !fallback || dist < bestDist
                    fallback = cand
                    bestDist = dist
                EndIf
                String uuid = SkyrimNetApi.GetEntityUUID(cand)
                If uuid != "" && !SkyrimNetApi.IsVirtualEntity(uuid) && SkyrimNetApi.GetEntityDisplayNameByUUID(uuid) != ""
                    named = cand
                EndIf
            EndIf
            tries += 1
        EndWhile
    EndIf
    If named
        ; Named NPC as ORIGINATOR (not target): it perceives and responds, and originatingActor is
        ; set so the event surfaces. Passing it as the TARGET (None originator) leaves the engine to
        ; auto-pick a speaker -- which fails when the target is the only NPC (no one to speak), so
        ; originatingActor stays empty and the narration is invisible (cf. event 49 for Mordred).
        PW_Director.Narration(narration, named, None)
    Else
        ; Alone -> visible, non-reacting persistent event; originatingActor must be set to surface.
        Actor org = fallback
        If !org
            org = pl
        EndIf
        PW_Director.PersistentEvent(narration, org, None)
    EndIf
    Debug.Notification("Narrated")
EndFunction

; System/meta event (panel "System" button): inject a neutral context note that NPCs
; become aware of for context but do NOT react to (RegisterPersistentEvent). A persistent event
; only surfaces when originatingActor is set (cf. SkyrimNet's narration, event 39: originator set,
; target empty). The shipped version passed originator==None and only a targetActor, so it never
; surfaced (our event 31). Put the source actor in the ORIGINATOR slot instead: the panel selection
; if any, else the nearest actor, else the player when truly alone -- target stays empty to mirror
; SkyrimNet exactly. (Persistent events never trigger a reply, so a player originator is safe.)
Function SystemEvent(String content, Actor target)
    If content != ""
        Actor org = target
        If !org
            org = NearestActor()
        EndIf
        If !org
            org = Game.GetPlayer()
        EndIf
        PW_Director.PersistentEvent(content, org, None)
        Debug.Notification("System event sent")
    EndIf
EndFunction

; ------------------------------------------------------------------ say (panel speaker/target)
; Panel Say with the speaker/target pairing. The speaker utters the line; if a distinct
; target is also selected, it's addressed TO them. The PLAYER is the default speaker, so a lone
; selection is the TARGET (you say it to them); pick a 2nd actor to make THAT one the speaker.
;
; PLAYER speaker: Transform ON -> TransformDialogue (LLM rephrases, voiced); Transform OFF ->
;   the literal line as the player's dialogue (text/memory).
; NPC speaker:
;   Transform ON              -> DirectNarration "<Speaker> says to <Target>, rephrased: ..." so
;                                the LLM puts the gist in the NPC's own voice and they speak it.
;   Transform OFF + Verbatim   -> DirectNarration "... verbatim: ..." so the NPC voices the EXACT
;     (NpcSayVerbatim == true)    line aloud.
;   Transform OFF + Literal    -> RegisterDialogue: inject the exact words as dialogue text/memory,
;     (NpcSayVerbatim == false)   NOT voiced (SkyrimNet only TTS's LLM-generated lines).
Function SayPaired(Actor speaker, Actor listener, String line, Bool xform)
    If line == ""
        Return
    EndIf
    Actor pl = Game.GetPlayer()
    Actor talker = speaker
    If !talker
        talker = pl              ; no explicit speaker -> the player is the default speaker
    EndIf
    If listener == talker
        listener = None          ; don't address yourself
    EndIf

    ; ---- Player speaker ----
    If talker == pl
        If xform
            SkyrimNetApi.TransformDialogue(line)   ; LLM rephrases; the player speaks it (voiced)
            Debug.Notification("You say it (rephrased)")
        Else
            ; Transform off: record the exact line to context, then voice it aloud. RegisterDialogue
            ; only logs it (silent); TriggerPlayerTTS sends the literal line straight to TTS (direct,
            ; no LLM), so the player actually pronounces it.
            If listener
                SkyrimNetApi.RegisterDialogueToListener(talker, listener, line)
            Else
                SkyrimNetApi.RegisterDialogue(talker, line)
            EndIf
            SkyrimNetApi.TriggerPlayerTTS(line)
            Debug.Notification("You say it aloud")
        EndIf
        Return
    EndIf

    ; ---- NPC speaker ----
    If xform
        ; Rephrased: narrate it so the LLM delivers the gist in the NPC's own voice (voiced).
        PW_Director.Narration(SayNarration(talker, listener, line, "rephrased"), talker, listener)
        Debug.Notification(talker.GetDisplayName() + " says it (rephrased)")
    ElseIf NpcSayVerbatim
        ; Verbatim mode: narrate it so the NPC voices the EXACT line aloud.
        PW_Director.Narration(SayNarration(talker, listener, line, "verbatim"), talker, listener)
        Debug.Notification(talker.GetDisplayName() + " says it (verbatim)")
    ElseIf listener
        ; Literal mode: inject the exact words as dialogue (text/memory), addressed to the target.
        SkyrimNetApi.RegisterDialogueToListener(talker, listener, line)
        Debug.Notification(talker.GetDisplayName() + " -> " + listener.GetDisplayName())
    Else
        SkyrimNetApi.RegisterDialogue(talker, line)
        Debug.Notification(talker.GetDisplayName() + " says it")
    EndIf
EndFunction

; Stage-direction narration for a voiced NPC line. mode = "verbatim" (deliver the line
; exactly) or "rephrased" (LLM puts it in the NPC's own words). The line is quoted so the
; LLM treats it as the content to deliver, not a scene to paraphrase freely.
; Magelight edition: a line holding [square brackets] is a stage direction (DirectionNarration), and a
; plain verbatim line is worded as the speaker's OWN line (PlainNarration), so the model never treats
; the quote as something said TO the speaker and answers it.
String Function SayNarration(Actor talker, Actor listener, String line, String mode)
    If StringUtil.Find(line, "[") >= 0
        String tn = ""
        If listener
            tn = listener.GetDisplayName()
        EndIf
        Return DirectionNarration(talker.GetDisplayName(), tn, line)
    EndIf
    If mode == "rephrased"
        If listener
            Return talker.GetDisplayName() + " says to " + listener.GetDisplayName() + ", " + mode + ": \"" + line + "\""
        EndIf
        Return talker.GetDisplayName() + " says, " + mode + ": \"" + line + "\""
    EndIf
    String ln = ""
    If listener
        ln = listener.GetDisplayName()
    EndIf
    Return PlainNarration(talker.GetDisplayName(), ln, line)
EndFunction

; Magelight edition: the words outside [square brackets] are spoken exactly, the bracketed part is acted
; out (manner, mood, what the speaker does) and never read aloud. 0.14.5: the tone goes into the line's opening
; voice tag (Inworld/ElevenLabs audio tags) - before, 'never repeat it' made the LLM drop the tag and the voice went flat.
String Function DirectionNarration(String speaker, String target, String text)
    {Text holding [square brackets] is a stage direction from the player, not words to read aloud.}
    String who = speaker + " says"
    String toWhom = ""
    String answer = ""
    If target != ""
        who = speaker + " says to " + target
        toWhom = " to " + target
        answer = " Leave any answer to " + target + "."
    EndIf
    String onlyText = ""
    If !NpcSayExtras   ; the panel's Ad-lib pill off (the default): the spoken words and nothing more
        onlyText = " When there are words outside the brackets, " + speaker + " says those words and nothing more: no lead-in, no follow-on and no extra sentences."
    EndIf
    Return who + ", verbatim: \"" + text + "\". This is " + speaker + "'s own line: " + speaker + " is the one saying it" + toWhom + ". Nobody said it to " + speaker + ", and " + speaker + " does not answer it. Any words outside the [square brackets] are " + speaker + "'s own words, spoken by " + speaker + " exactly as written, as " + speaker + "'s own question or statement" + toWhom + "." + onlyText + answer + " Anything inside the brackets is a stage direction: how " + speaker + " says it, what " + speaker + " does or feels, and the mood and tone of the moment. It is not dialogue, so never speak the bracketed words, but do perform them: carry that tone in " + speaker + "'s voice, and if lines are written with [voice tags], open " + speaker + "'s line with a voice tag that carries this direction (for example [shouts angrily]), just as any other line is tagged. Act out anything " + speaker + " does in character. If there are no words outside the brackets, say " + speaker + "'s own fitting words for that direction."
EndFunction

; Magelight edition: a plain verbatim line (no brackets) is the speaker's own line, said exactly, and never
; answered as if someone else had said it. NpcSayExtras (the panel's Ad-lib pill, off by default):
; off = the line and nothing more; on = the line first, then the speaker may carry on their own thought.
String Function PlainNarration(String speaker, String target, String text)
    String who = speaker + " says"
    String toWhom = ""
    String answer = ""
    If target != ""
        who = speaker + " says to " + target
        toWhom = " to " + target
        answer = " Leave any answer to " + target + "."
    EndIf
    String firstWord = ""
    String moreText = " " + speaker + " says nothing more: no lead-in, no follow-on and no extra sentences."
    If NpcSayExtras
        firstWord = " first"
        moreText = " " + speaker + " may add a line or two afterwards that carries on " + speaker + "'s own thought, in character."
    EndIf
    Return who + ", verbatim: \"" + text + "\". These are " + speaker + "'s own words: " + speaker + " says them" + firstWord + ", exactly as written, as " + speaker + "'s own statement or question" + toWhom + ". Nobody said them to " + speaker + ", and " + speaker + " does not react to them as if someone else had." + moreText + answer
EndFunction

; ------------------------------------------------------------------ JSON helper
; Inline JSON string-escaper. Replaces SeverActions' EscapeJsonString native so Playwright
; no longer depends on SeverActions. Walks the string by ordinal (the engine's string cache
; is case-insensitive, but the escaped characters are all non-letters, so ordinals are
; unambiguous) and escapes what would break a JSON string literal. Thought/name text is
; short, so the per-char loop cost is negligible.
String Function EscapeJson(String s)
    Int len = StringUtil.GetLength(s)
    If len <= 0
        Return ""
    EndIf
    String out = ""
    Int i = 0
    While i < len
        String c = StringUtil.GetNthChar(s, i)
        Int o = StringUtil.AsOrd(c)
        If o == 34          ; "   ->  \"
            out += "\\\""
        ElseIf o == 92      ; \   ->  \\
            out += "\\\\"
        ElseIf o == 10      ; LF  ->  \n
            out += "\\n"
        ElseIf o == 13      ; CR  ->  \r
            out += "\\r"
        ElseIf o == 9       ; TAB ->  \t
            out += "\\t"
        ElseIf o == 8       ; BS  ->  \b
            out += "\\b"
        ElseIf o == 12      ; FF  ->  \f
            out += "\\f"
        ElseIf o >= 32      ; printable -> copy as-is (other control chars < 32 are dropped)
            out += c
        EndIf
        i += 1
    EndWhile
    Return out
EndFunction

; ------------------------------------------------------------------ think (literal NPC thought)
; Inject a literal, persistent, unvoiced thought into an NPC, verbatim (no LLM). The
; npc_thoughts schema requires both `npc_name` and `thoughts`, so we hand the structured
; data to RegisterEvent as a JSON object in the content arg — a bare string only fills
; `thoughts` and logs "Missing required field 'npc_name'". JSON is escaped via EscapeJson
; (inline helper) so quotes/backslashes in the thought are safe. Used by the PrismaUI panel.
Function ThinkTo(Actor t, String thought)
    If t && thought != ""
        String data = "{\"npc_name\":\"" + EscapeJson(t.GetDisplayName()) + "\",\"thoughts\":\"" + EscapeJson(thought) + "\"}"
        SkyrimNetApi.RegisterEvent("npc_thoughts", data, t, None)
        Debug.Notification(t.GetDisplayName() + " thinks it")
    EndIf
EndFunction

; LLM counterpart of ThinkTo (panel Transform-mode ON): hand the gist to SkyrimNet,
; which generates an unvoiced thought in the NPC's own voice and persists it privately
; (GenerateNPCThought). Skips silently for the player or a dead/sleeping actor.
Function ThinkLLM(Actor t, String hint)
    If t && hint != ""
        SkyrimNetApi.GenerateNPCThought(t, hint)
        Debug.Notification(t.GetDisplayName() + " thinks (LLM)")
    EndIf
EndFunction

; Player counterpart of ThinkTo, used when Think has no NPC selected — the parallel to
; Say-to-room (player is the implicit subject). Injects the literal typed text as a
; player_thoughts event, mirroring ThinkTo's JSON-with-required-fields pattern (player_name +
; thoughts; a bare string would fail schema validation like npc_thoughts does). Transform mode
; is ignored here: no SkyrimNet native turns a typed line into an LLM player thought
; (TriggerPlayerThought is autonomous and takes no text), so the player thinks the literal words.
Function ThinkPlayer(String thought, Bool xform)
    Actor pl = Game.GetPlayer()
    If xform
        ; Transform ON: drive the thought with the typed gist. TriggerPlayerThought() is a no-arg native
        ; (can't seed a topic) and SkyrimNet's player_thoughts prompt can't be rendered out-of-band (it
        ; needs engine-bound npc/scene -> decorator cascade). So we stash the gist in a StorageUtil value
        ; and let the NATIVE thought run: Playwright's player_thoughts.prompt override reads PW_MuseGist
        ; into the template's `promptForThoughts` slot, so the thought is about our gist WITH full native
        ; context. Clear it right after so a later autonomous/native thought doesn't reuse a stale topic.
        ; (The render is synchronous within TriggerPlayerThought; the brief wait is belt-and-suspenders.)
        If thought != ""
            StorageUtil.SetStringValue(None, "PW_MuseGist", thought)
            SkyrimNetApi.TriggerPlayerThought()
            Utility.Wait(1.0)
            StorageUtil.SetStringValue(None, "PW_MuseGist", "")
            Debug.Notification("You muse on it...")
        Else
            StorageUtil.SetStringValue(None, "PW_MuseGist", "")  ; no topic -> clear any stale gist
            SkyrimNetApi.TriggerPlayerThought()                  ; stock autonomous thought
            Debug.Notification("You think (LLM)")
        EndIf
    ElseIf thought != ""
        ; Transform OFF: your exact words logged as a player_thoughts event AND voiced aloud via
        ; TriggerPlayerTTS (direct TTS -- no LLM, no extra event; the same voice path as player Say).
        String data = "{\"player_name\":\"" + EscapeJson(pl.GetDisplayName()) + "\",\"thoughts\":\"" + EscapeJson(thought) + "\"}"
        SkyrimNetApi.RegisterEvent("player_thoughts", data, pl, None)
        SkyrimNetApi.TriggerPlayerTTS(thought)
        Debug.Notification("You think it (aloud)")
    EndIf
EndFunction

; ------------------------------------------------------------------ transform (NPC line via LLM)
; Core (used by the PrismaUI panel). Hand the gist of what you want the NPC to say; the LLM
; turns it into a line in THAT NPC's voice and the NPC speaks it (the LLM counterpart of
; Say). Fires from the NPC, not the player: DirectNarration with the NPC as originator.
Function TransformTo(Actor t, String line)
    If t && line != ""
        PW_Director.Narration(line, t, None)
        Debug.Notification(t.GetDisplayName() + " (transformed)")
    EndIf
EndFunction

; ------------------------------------------------------------------ prompt (no text)
; Nudge a character to speak without typing anything:
;   * A specific NPC -> DirectNarration("", npc): an empty-content (ephemeral) direct
;     narration forces THAT originator to respond immediately. This is the same call the
;     sleep-talk murmur loop uses, and it's the documented "trigger immediate response"
;     path. (TriggerContinueNarration() was unreliable here — it hands off to SkyrimNet's
;     speaker selector, which frequently picks no one, so the prompted NPC never spoke.)
;   * The PLAYER -> TriggerPlayerDialogue(): SkyrimNet's autonomous player-dialogue
;     ("auto-roleplay") path.
;   * No specific target -> TriggerContinueNarration(): let the selector continue the scene.
; preferred = the nudge target (the panel's selected speaker/target).
Function PromptActor(Actor preferred)
    If preferred == Game.GetPlayer()
        SkyrimNetApi.TriggerPlayerDialogue()
        Debug.Notification("Nudging you to speak (auto-roleplay)")
    ElseIf preferred
        SkyrimNetApi.DirectNarration("", preferred, None)   ; force THIS npc to respond now
        Debug.Notification("Prompted " + preferred.GetDisplayName() + " to speak")
    Else
        SkyrimNetApi.TriggerContinueNarration()             ; no target -> selector continues the scene
        Debug.Notification("Continuing the scene...")
    EndIf
EndFunction

; ------------------------------------------------------------------ PrismaUI panel
; Action payload from SNPlaywright.dll: "action|targetId|text".
;   targetId: "player", a "0x"-prefixed runtime FormID, or "" (no target).
;   text: free text (may itself contain '|', so it's everything after field 2).
; Actions map onto the shared action cores below.
Function OnPrismaCommand(String eventName, String strArg, Float numArg, Form akSender)
    ; Panel payload: "action|targetId|transform|speakerId|text" (text is everything after
    ; field 4, so it may itself contain '|'). transform == "1" routes the text actions
    ; through the LLM (rephrased / voiced / generated); otherwise the literal/verbatim path
    ; is used. Quick actions (prompt/sleep/...) send only "action|targetId|", so transform,
    ; speaker, and text come back empty — they ignore them.
    ;
    ; Speaker vs target: Say uses the speaker->target pairing (speaker says the line TO the
    ; target). Every other text action ignores the pairing and acts on the "primary" actor
    ; (the speaker if one is set, otherwise the target).
    String pwAction = PipeField(strArg, 0)   ; not "action": that name clashes with the Action type in the CK compiler
    String targetTok = PipeField(strArg, 1)
    Bool xform = (PipeField(strArg, 2) == "1")
    String speakerTok = PipeField(strArg, 3)
    String text = PipeRest(strArg, 4)
    If pwAction == "adlib"   ; Magelight edition: the panel's Ad-lib pill (see NpcSayExtras)
        NpcSayExtras = (PipeField(strArg, 1) == "1")
        Return
    EndIf
    Actor t = ResolveTarget(targetTok)
    Actor sp = ResolveTarget(speakerTok)
    Actor pl = Game.GetPlayer()
    Actor primary = sp
    If !primary
        primary = t
    EndIf
    ; Diagnostic (v0.6): confirms the JS->C++->Papyrus bridge delivered the click.
    Debug.Trace("[Playwright] OnPrismaCommand: " + strArg, 0)

    ; --- Virtual-entity routing: a "ve:" speaker/target isn't an Actor, so the normal Actor path
    ;     can't address it. For the speech/think/prompt actions, hand off to the *ByUUID path. Every
    ;     other action ignores VE tokens (they resolve to None above and simply no-op).
    If (IsVEToken(speakerTok) || IsVEToken(targetTok)) && (pwAction == "say" || pwAction == "narrate" || pwAction == "transform" || pwAction == "think" || pwAction == "prompt")
        HandleVEAction(pwAction, speakerTok, targetTok, xform, text)
        Return
    EndIf

    If pwAction == "director"
        ToggleDirector()
    ElseIf pwAction == "whisper"
        SkyrimNetApi.TriggerToggleWhisperMode()   ; global: swaps interaction.maxDistance (normal <-> whisper)
    ElseIf pwAction == "interrupt"
        SkyrimNetApi.TriggerInterruptDialogue()   ; global: cut off in-progress NPC speech + pending generation queues
    ElseIf pwAction == "continuous"
        SkyrimNetApi.TriggerToggleContinuousMode()  ; global: autonomous-scene mode (needs GameMaster enabled)
    ElseIf pwAction == "prompt"
        PromptActor(primary)
    ElseIf pwAction == "narrate"
        NarrateText(text, primary)      ; a nearby NPC voices/reacts to the scene event (LLM)
    ElseIf pwAction == "system"
        SystemEvent(text, primary)      ; neutral system/context note; no LLM reaction
    ElseIf pwAction == "say"
        SayPaired(sp, t, text, xform)   ; speaker -> target (verbatim or LLM-voiced)
    ElseIf pwAction == "transform"
        If primary && primary != pl
            TransformTo(primary, text)
        EndIf
    ElseIf pwAction == "think"
        If primary && primary != pl
            If xform
                ThinkLLM(primary, text) ; LLM generates the thought from your gist
            Else
                ThinkTo(primary, text)  ; literal verbatim thought
            EndIf
        Else
            ThinkPlayer(text, xform)    ; no NPC selected (or you picked yourself) -> the player thinks it
        EndIf
    ElseIf pwAction == "sleep"
        If t
            PrismaSleep(t)
        EndIf
    ElseIf pwAction == "sleeptalk"
        If t
            PrismaSleeptalk(t)
        EndIf
    ElseIf pwAction == "wake"
        If t
            PrismaWake(t)
        EndIf
    ElseIf pwAction == "execaction"
        ; Action launcher: fire a SkyrimNet registered action ON the originator (field 1).
        ; field 2 = action name; everything after the 3rd '|' = the args JSON (may contain
        ; ',' / ':' but never '|'). ExecuteAction runs irrespective of cooldown/eligibility.
        String actName = PipeField(strArg, 2)
        String argsJson = PipeRest(strArg, 3)
        If argsJson == ""
            argsJson = "{}"
        EndIf
        If t && actName != ""
            SkyrimNetApi.ExecuteAction(actName, t, argsJson)
        EndIf
    ElseIf pwAction == "gamemaster"
        SkyrimNetApi.TriggerToggleGameMaster()           ; global: GameMaster agent on/off (config-backed)
    ElseIf pwAction == "npcreact"
        ; Toggle NPC world-event reactions via the CONFIG -- the key the DLL reads, the SkyrimNet
        ; dashboard writes, and SceneSuppress uses. (TriggerToggleWorldEventReactions flips a live
        ; in-memory flag that is NOT config-backed and has no readable status endpoint, so the
        ; panel pill could never mirror it -- it stayed stuck "on".)
        If SkyrimNetApi.GetConfigBool("Events", "global.npcReactionsEnabled", true)
            SkyrimNetApi.PatchConfig("Events", "{\"global\":{\"npcReactionsEnabled\":false}}")
        Else
            SkyrimNetApi.PatchConfig("Events", "{\"global\":{\"npcReactionsEnabled\":true}}")
        EndIf
    ElseIf pwAction == "continarrate"
        SkyrimNetApi.TriggerContinueNarration()          ; global: let the speaker selector continue the scene
    ElseIf pwAction == "scenestart"
        SceneSuppressOn()      ; scenario run begins -> force reactions + GameMaster off
    ElseIf pwAction == "sceneend"
        SceneSuppressOff()     ; scenario run ends/stops -> restore prior state
    ElseIf pwAction == "beatstat"
        ; Scenario sequencer pacing probe (no actor work): report the live speech state back to
        ; the view so its JS arm->drain loop knows when a spoken beat has started and finished.
        ; The view polls this every ~250ms while a speech beat is in flight. Packed as
        ; "<queueSize>|<msSinceAudioEnded>|<playerTtsFinished 0/1>|<npcDialogueReady 0/1>" on the
        ; PW_PrismaStat ModEvent; SNPlaywright.dll relays it to the view as pwBeatStat. (Trace showed
        ; queueSize is always 0 and playerTtsFinished always false for this TTS path, so msSinceAudio
        ; is the real signal; npcDialogueReady is probed as a possible "currently speaking" marker.)
        Int q = SkyrimNetApi.GetSpeechQueueSize()
        Int ms = SkyrimNetApi.GetTimeSinceLastAudioEnded()
        String stat = (q as String) + "|" + (ms as String) + "|"
        If SkyrimNetApi.IsPlayerTTSFinished()
            stat += "1|"
        Else
            stat += "0|"
        EndIf
        If SkyrimNetApi.IsNPCDialogueReady()
            stat += "1"
        Else
            stat += "0"
        EndIf
        SendModEvent("PW_PrismaStat", stat, 0.0)
    ElseIf pwAction == "musethink"
        ; Autonomous "think to self" (no text): SkyrimNet's LLM invents the thought from
        ; current scene context. NPC -> GenerateNPCThought (skips dead/sleeping silently);
        ; player (or no actor selected) -> TriggerPlayerThought.
        If primary && primary != pl
            SkyrimNetApi.GenerateNPCThought(primary, "")
            Debug.Notification(primary.GetDisplayName() + " is thinking...")
        Else
            SkyrimNetApi.TriggerPlayerThought()
            Debug.Notification("Thinking to yourself...")
        EndIf
    EndIf
EndFunction

; Idempotent sleep-state setters for the panel (the panel has explicit Deep Sleep /
; Sleep-talk / Wake buttons). They lean on the existing toggles so all the deaf-window /
; walk-to-bed / mutual-exclusion logic is shared and there's one source of truth.
Function PrismaSleep(Actor t)
    Faction slf = GetAsleepFaction()
    If slf && !t.IsInFaction(slf)
        ToggleAsleepActor(t)   ; awake/sleep-talk -> deep sleep
    EndIf
EndFunction

Function PrismaSleeptalk(Actor t)
    Faction stf = GetSleeptalkFaction()
    If stf && !t.IsInFaction(stf)
        ToggleSleeptalkActor(t)   ; awake/deep-sleep -> sleep-talk
    EndIf
EndFunction

Function PrismaWake(Actor t)
    Faction slf = GetAsleepFaction()
    Faction stf = GetSleeptalkFaction()
    If slf && t.IsInFaction(slf)
        ToggleAsleepActor(t)      ; wakes
    ElseIf stf && t.IsInFaction(stf)
        ToggleSleeptalkActor(t)   ; wakes
    EndIf
EndFunction

; ------------------------------------------------------------------ SkyrimNet action handlers
; Global entry points SkyrimNet calls for the pw_deep_sleep / pw_sleep_talk / pw_wake actions
; (registered in RegisterActions). Signature is fixed by SkyrimNet: (Actor akActor, contextJson,
; paramsJson). akActor is the originator — the one who sleeps/wakes. We reroute to the controller
; alias instance (quest 0x800, alias 0 — same handle PW_MCM.GetCtrl uses) so all the real
; bookkeeping runs. contextJson/paramsJson are unused (these actions take no params).
PW_Controller Function PW_GetCtrl() Global
    Quest cq = Game.GetFormFromFile(0x800, "SNPlaywright.esp") as Quest
    If cq
        Return cq.GetNthAlias(0) as PW_Controller
    EndIf
    Return None
EndFunction

; Awake = in neither sleep faction. (asleep faction 0x801, sleep-talk 0x803, per Get*Faction.)
Bool Function PW_IsAwake(Actor akActor) Global
    If !akActor
        Return false
    EndIf
    Faction slf = Game.GetFormFromFile(0x801, "SNPlaywright.esp") as Faction
    Faction stf = Game.GetFormFromFile(0x803, "SNPlaywright.esp") as Faction
    Return !(slf && akActor.IsInFaction(slf)) && !(stf && akActor.IsInFaction(stf))
EndFunction

; Plain eligibility: gated only on the actor's current state. Enabling/disabling these actions
; for the LLM is left to SkyrimNet's own per-action toggles (its dashboard), not a Playwright flag.
Bool Function PW_Sleep_IsEligible(Actor akActor, String contextJson, String paramsJson) Global
    Return PW_IsAwake(akActor)   ; can only fall asleep if currently awake
EndFunction

Function PW_Sleep_Execute(Actor akActor, String contextJson, String paramsJson) Global
    PW_Controller c = PW_GetCtrl()
    If c && akActor
        c.PrismaSleep(akActor)
    EndIf
EndFunction

Bool Function PW_Sleeptalk_IsEligible(Actor akActor, String contextJson, String paramsJson) Global
    Return PW_IsAwake(akActor)
EndFunction

Function PW_Sleeptalk_Execute(Actor akActor, String contextJson, String paramsJson) Global
    PW_Controller c = PW_GetCtrl()
    If c && akActor
        c.PrismaSleeptalk(akActor)
    EndIf
EndFunction

Bool Function PW_Wake_IsEligible(Actor akActor, String contextJson, String paramsJson) Global
    Return akActor && !PW_IsAwake(akActor)   ; can only wake if currently asleep/sleep-talking
EndFunction

Function PW_Wake_Execute(Actor akActor, String contextJson, String paramsJson) Global
    PW_Controller c = PW_GetCtrl()
    If c && akActor
        c.PrismaWake(akActor)
    EndIf
EndFunction

; ------------------------------------------------------------------ virtual entities
; A "ve:<displayName>" token addresses a SkyrimNet virtual entity (Narrator, Game Master, a
; registered custom entity) rather than an Actor. Virtual entities have no Actor, so speech / think /
; prompt for them must go through the *ByUUID calls. We resolve the display name to the entity's hex
; UUID by scanning the virtual-UUID range (SkyrimNet assigns these from 0x1000000, contiguous; only a
; handful exist) and matching GetEntityDisplayNameByUUID. The panel only emits ve: tokens for the
; speech/think/prompt actions, so no other path needs to understand them.
Bool Function IsVEToken(String token)
    Return StringUtil.GetLength(token) >= 3 && StringUtil.SubString(token, 0, 3) == "ve:"
EndFunction

; Entity UUID for a panel token. A "ve:" token already carries the virtual entity's REAL 64-bit UUID
; (the view resolves name -> uuid from the live VE list the DLL pushes; virtual NPCs carry hashed
; UUIDs like 6D247B5D915BC6C7, NOT a 0x1000000-range id, so there is nothing to scan here). Otherwise
; resolve the actor and return its UUID; "" if unresolved.
String Function EntityUuid(String token)
    If token == ""
        Return ""
    EndIf
    If IsVEToken(token)
        Return StringUtil.SubString(token, 3)
    EndIf
    Actor a = ResolveTarget(token)
    If a
        Return SkyrimNetApi.GetEntityUUID(a)
    EndIf
    Return ""
EndFunction

; Route say/narrate/transform/think/prompt when a virtual entity is speaker or target, via the
; *ByUUID calls. Mixed actor<->VE pairings work because every side is reduced to a UUID.
Function HandleVEAction(String pwAction, String spTok, String tgTok, Bool xform, String text)
    Actor pl = Game.GetPlayer()
    String spUuid = EntityUuid(spTok)
    String tUuid  = EntityUuid(tgTok)
    String origUuid = spUuid
    If origUuid == ""
        origUuid = SkyrimNetApi.GetEntityUUID(pl)   ; no explicit speaker -> the player performs
    EndIf

    ; Player speaking TO a virtual entity.
    If pwAction == "say" && (spTok == "" || spTok == "player" || spTok == "Player")
        ; We CANNOT register dialogue addressed *to* a VE -- the engine forbids a non-virtual speaker
        ; targeting a VE listener and purges it to an ephemeral "X says to <VE>, verbatim" narration.
        ; But a GENERAL player line (no listener) IS accepted and renders as a normal first-person
        ; "Prisoner: <line>" -- real dialogue, NOT narration -- and it PERSISTS. So register that, voice
        ; it, then force THIS VE to answer: the empty-content nudge pins her as responder (proven), and
        ; because the line is now in context (not purged) she answers the actual request.
        If xform
            SkyrimNetApi.TransformDialogue(text)               ; LLM rephrases; the PC speaks it (also registers)
        Else
            SkyrimNetApi.RegisterDialogueByUUID(origUuid, text); "Prisoner: <line>" -- real dialogue, persists
            SkyrimNetApi.TriggerPlayerTTS(text)                ; the PC actually says it aloud
        EndIf
        If IsVEToken(tgTok) && tUuid != ""
            SkyrimNetApi.DirectNarrationByUUID("", tUuid, "")  ; force THIS VE to answer the line now
        EndIf
        Return
    EndIf

    If pwAction == "prompt"
        SkyrimNetApi.DirectNarrationByUUID("", origUuid, "")   ; nudge the originator to speak now
        Return
    EndIf

    If pwAction == "think"
        ; Literal thought on the primary (speaker else target). LLM-think (GenerateNPCThought) has no
        ; ByUUID variant, so only the verbatim thought is supported for a virtual entity.
        String thinker = spUuid
        If thinker == ""
            thinker = tUuid
        EndIf
        If thinker != "" && text != ""
            String nm = SkyrimNetApi.GetEntityDisplayNameByUUID(thinker)
            String data = "{\"npc_name\":\"" + EscapeJson(nm) + "\",\"thoughts\":\"" + EscapeJson(text) + "\"}"
            SkyrimNetApi.RegisterEventByUUID("npc_thoughts", data, thinker, "")
        EndIf
        Return
    EndIf

    ; say / narrate / transform -> a direct narration from the originator (voiced in its voice).
    String content = text
    If pwAction == "say"
        String spName = SkyrimNetApi.GetEntityDisplayNameByUUID(origUuid)
        String mode = "verbatim"
        If xform
            mode = "rephrased"
        EndIf
        If StringUtil.Find(text, "[") >= 0
            ; Magelight edition: [brackets] = a stage direction (see DirectionNarration)
            String dtName = ""
            If tUuid != ""
                dtName = SkyrimNetApi.GetEntityDisplayNameByUUID(tUuid)
            EndIf
            content = DirectionNarration(spName, dtName, text)
        ElseIf xform
            If tUuid != ""
                content = spName + " says to " + SkyrimNetApi.GetEntityDisplayNameByUUID(tUuid) + ", " + mode + ": \"" + text + "\""
            Else
                content = spName + " says, " + mode + ": \"" + text + "\""
            EndIf
        Else
            ; Magelight edition: a plain line is the speaker's own (see PlainNarration)
            String tgName = ""
            If tUuid != ""
                tgName = SkyrimNetApi.GetEntityDisplayNameByUUID(tUuid)
            EndIf
            content = PlainNarration(spName, tgName, text)
        EndIf
    EndIf
    PW_Director.NarrationByUUID(content, origUuid, tUuid)
EndFunction

; "player" -> the player; "0x...." -> resolve the runtime FormID (SKSE GetFormEx
; handles the full unsigned 32-bit range, incl. ESL FE.. ids); a bare name -> resolve
; by display name among nearby actors (FindActorByName, within 4000u, case-insensitive);
; "" -> None. The name path is what makes scenario files LLM-generateable: a scene JSON
; references "Lydia"/"Nazeem", never a runtime FormID. The panel always sends "0x"/"player",
; so it never hits the name branch.
Actor Function ResolveTarget(String token)
    If token == ""
        Return None
    EndIf
    If token == "player" || token == "Player"
        Return Game.GetPlayer()
    EndIf
    If StringUtil.GetLength(token) >= 2 && StringUtil.SubString(token, 0, 2) == "0x"
        Return Game.GetFormEx(HexToInt(token)) as Actor
    EndIf
    Return SkyrimNetApi.FindActorByName(token)
EndFunction

; Parse a "0x"-prefixed (or bare) hex string to an Int. Two's-complement wrap is
; intentional: FormIDs above 0x7FFFFFFF come back as a negative Int whose bit
; pattern still equals the FormID, which is exactly what GetFormEx wants.
Int Function HexToInt(String s)
    If StringUtil.GetLength(s) >= 2 && StringUtil.SubString(s, 0, 2) == "0x"
        s = StringUtil.SubString(s, 2)
    EndIf
    String lower = "0123456789abcdef"
    String upper = "0123456789ABCDEF"
    Int val = 0
    Int i = 0
    Int n = StringUtil.GetLength(s)
    While i < n
        String ch = StringUtil.SubString(s, i, 1)
        Int d = StringUtil.Find(lower, ch)
        If d < 0
            d = StringUtil.Find(upper, ch)
        EndIf
        If d >= 0
            val = val * 16 + d
        EndIf
        i += 1
    EndWhile
    Return val
EndFunction

; Nth '|'-delimited field (0-indexed); "" if absent.
String Function PipeField(String data, Int index)
    Int pos = 0
    Int field = 0
    Int len = StringUtil.GetLength(data)
    While field < index && pos < len
        Int p = StringUtil.Find(data, "|", pos)
        If p < 0
            Return ""
        EndIf
        pos = p + 1
        field += 1
    EndWhile
    Int nextP = StringUtil.Find(data, "|", pos)
    If nextP < 0
        Return StringUtil.SubString(data, pos)
    EndIf
    Return StringUtil.SubString(data, pos, nextP - pos)
EndFunction

; Everything from the Nth field onward (so trailing text keeps any '|' it contains).
String Function PipeRest(String data, Int index)
    Int pos = 0
    Int field = 0
    Int len = StringUtil.GetLength(data)
    While field < index && pos < len
        Int p = StringUtil.Find(data, "|", pos)
        If p < 0
            Return ""
        EndIf
        pos = p + 1
        field += 1
    EndWhile
    Return StringUtil.SubString(data, pos)
EndFunction
