Scriptname PW_Director Hidden
{Playwright - Magelight Edition: Director Mode events the player does not perceive. In Director Mode the
 player has left the scene, so Playwright's scene events go to the NPCs near the speaker only, never into
 the player's history, memories or diary. The natives are in SNPlaywright.dll and use SkyrimNet's C++ API
 (version 11 or later); without it every event goes out the usual way.}

; True while Director Mode is on (the player is in SkyrimNet's actor blacklist faction).
Bool Function IsOn() Global Native

; Each Try* returns true when SNPlaywright.dll registered the event with SkyrimNet for the NPCs near it
; only, or when nobody but the player was near it. False when Director Mode is off, the text is empty, a
; narration has no NPC to voice it, SkyrimNet is older, or SkyrimNet refused the event: the caller then
; makes its usual SkyrimNetApi call.
Bool Function TryNarration(String content, Actor originator, Actor target) Global Native
Bool Function TryNarrationByUUID(String content, String originatorUuid, String targetUuid) Global Native
Bool Function TryPersistentEvent(String content, Actor originator, Actor target) Global Native

; Drop-in replacements for SkyrimNetApi.DirectNarration, DirectNarrationByUUID and RegisterPersistentEvent.
Function Narration(String content, Actor originator = None, Actor target = None) Global
    If !TryNarration(content, originator, target)
        SkyrimNetApi.DirectNarration(content, originator, target)
    EndIf
EndFunction

Function NarrationByUUID(String content, String originatorUuid, String targetUuid = "") Global
    If !TryNarrationByUUID(content, originatorUuid, targetUuid)
        SkyrimNetApi.DirectNarrationByUUID(content, originatorUuid, targetUuid)
    EndIf
EndFunction

Function PersistentEvent(String content, Actor originator = None, Actor target = None) Global
    If !TryPersistentEvent(content, originator, target)
        SkyrimNetApi.RegisterPersistentEvent(content, originator, target)
    EndIf
EndFunction
