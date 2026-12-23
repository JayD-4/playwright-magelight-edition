# Changelog

All credit goes to levchimik, the original author of Playwright. This file lists what the Magelight
Edition changes compared with levchimik's Playwright 0.14.0
(https://github.com/levchimik/sn-playwright).

## 0.14.6

### Director Mode keeps the player out of the scene
- Reported on the SkyrimNet Discord: after scenes run in Director Mode, the diary entries showed the player
  character knew what had happened. Director Mode put the player in SkyrimNet's actor blacklist faction and
  switched off player dialogue, but SkyrimNet's Papyrus `DirectNarration` and `RegisterPersistentEvent` give
  every event the audience "everyone near the originator, plus the player", and SkyrimNet writes memories for
  the player too, so the scene went into the player's event history, memories and, from there, diary. The
  original 0.14.0 hid the player only inside its replacement prompts, which this edition does not ship.
- While Director Mode is on, SkyrimNet's `MemoryFilter` setting `AllowPlayerMemories` is switched off. It is
  switched back on when Director Mode ends, or at the next load if the game quit first, like the other
  Director Mode switches (`directorPm` in `scene_state.json`).
- New `PW_Director.psc`. Narrate, System, Say, Transform, the Sleep and Wake notices and the Group pill's lines go
  through it. In Director Mode, `SNPlaywright.dll` registers them through SkyrimNet's C++ API
  (`PublicRegisterEvent`, API version 11 or later) for an audience of the NPCs near the speaker (SkyrimNet's
  awareness radius, its race blacklist respected), never the player. Without that API, when a narration has no
  NPC to voice it, or for virtual entities, the usual SkyrimNetApi call is made, as before.
- In Director Mode, the Group pill's Narrate direction no longer opens with "The player describes...".
- Known limit: the characters' spoken replies are ordinary SkyrimNet dialogue, which SkyrimNet always lets the
  player hear, so those lines are still in the player's event history.
- Changed: `SNPlaywright.dll`, `PW_Controller.pex`, `PWG_Group.pex` and the new `PW_Director.pex`, with their
  sources. The panel page and the SkyrimNet prompts are the same as in 0.14.5. The layer's
  `settings/Playwright.yaml` carries the new version, so its manifest is now 1.1.3.

## 0.14.5

### Stage directions reach the voice
- A Say line with [square brackets] told the speaker to "never read the bracketed text aloud or repeat it". With
  a voice that takes tone tags (Inworld or ElevenLabs voices using audio tags), the AI took that to mean no tag
  either and left out the voice tag it opens every other line with, so `[he says angrily] I said, do it now!`
  was spoken flat.
- `PW_Controller.DirectionNarration` now says the bracketed part is a stage direction that is never spoken but
  is performed: the tone goes into the speaker's voice, and when lines carry [voice tags] the line opens with
  one that carries the direction (for example [shouts angrily]). Words outside the brackets are still said
  exactly, and with Ad-lib off nothing is added. Tested in game: `[in the happiest voice possible] Hello, nice
  to see you` reached the voice as exactly that, tag included.
- Only `PW_Controller.pex` and its source change. The DLL, the panel page and the SkyrimNet prompts are the
  same as in 0.14.4. The layer's `settings/Playwright.yaml` carries the new version, so its manifest is now 1.1.2.

## 0.14.4

### Ad-lib (exact Say lines by default)
- New **Ad-lib** pill next to Transform on the panel. Off (the default): a Say line with Transform off is
  said exactly as written and nothing more. The narration now ends with "<speaker> says nothing more: no
  lead-in, no follow-on and no extra sentences", and a line with [brackets] gets "says those words and
  nothing more". On: the 0.14.1 to 0.14.3 behaviour, the line first, then a line or two of the speaker's own.
  Asked for on the SkyrimNet Discord: a player voicing an NPC got up to four extra sentences per line.
- The page keeps the choice (localStorage `pwAdlib`) and sends `adlib|0` or `adlib|1` on every click and
  every time the panel opens. `PW_Controller.OnPrismaCommand` sets the new property `NpcSayExtras`
  (default false) and goes no further. Scenario say lines take the same path, so they follow it too.
- The director prompt `0810_director_verbatim_lines` follows it: when the narration says the speaker says
  nothing more, they say the quoted words and stop; otherwise they may wrap the line in a short lead-in and
  follow-on, as before. The SkyrimNet layer's manifest is now 1.1.1.

### Tutorial
- A new Ad-lib step, and the Scenarios step now covers ✨ Write with AI and the length choice.
- Players who finished the tour in an earlier version get a one-time "What's new" card (localStorage
  `pwTourSeen`) that offers a short tour of just the steps added since (Don't show, Not now, Show me).

## 0.14.3

### Scene writer (Scenarios > ✨ Write with AI)
- The player describes a scene and SkyrimNet's AI writes it in game. The page sends the builder prompt
  (the text "Copy builder prompt" copies) with the idea and the nearby cast through the new JS listener
  `pwScenarioWrite`; the DLL passes it to SkyrimNet's C++ API `PublicSendCustomPromptToLLM` (API v8+;
  the Papyrus twin cuts replies at 750 characters) and answers through `pwScenarioWritten`.
- SkyrimNet renders `prompts/playwright_scene_writer.prompt` from this edition's external layer: the cast's
  bios (`render_character_profile`, personality and background), the recent events
  (`components/event_history_compact`) and the request. The DLL turns the panel's hex UUID text into the
  64-bit number those functions need.
- `settings/Playwright.yaml` declares the model slot `playwright_scene_writer` (a row on SkyrimNet's
  AI > LLMs page; without it SkyrimNet would quietly use the dialogue model), starting at 6000 reply
  tokens and a 120 s timeout. The layer's manifest is now 1.1.0.
- Length choice: Short (about 6 beats), Normal (10 to 14), Long (about 25), Very long (about 40). Long and
  Very long are written in parts of about 8 beats, each part with the beats so far, because many models
  end a reply at about 1,000 tokens whatever max_tokens says. The complete beats of a cut-off reply are
  kept and writing carries on from there.
- The finished scene gets a file name of its own (no overwrites) and opens ready to play. Errors, cut-off
  replies and unusable replies are explained, and a reply that cannot be read goes to the paste box.

### Old prompt copies warning
- New `plugin/src/OldPrompts.h`: finds unedited copies of the original 0.14.0 "Full" install's ten prompt
  overrides in SkyrimNet's player layer (`overlay/`) and in `library/` and `external/` layers (SkyrimNet's
  base excepted), by fingerprint (FNV-1a 64 of the text with line endings and trailing spaces evened out)
  or, for `components/event_history`, by its `pw_deaf_start` hook. SkyrimNet 1.4 no longer reads the old
  loose prompts, but its Import Old Content copies them into the player's own layer, where they replace
  SkyrimNet's current prompts and can break memories. The panel names them in a red banner.
- Readme: "Coming from the original Playwright's Full install?" lists the ten prompts to delete.

### Builder prompt
- The action list is compact: per-item equip actions (`CPP_NESTED_ACTION`) and category headers
  (`*SUB_CATEGORY`) are left out, descriptions are cut to about 90 characters, parameters are listed
  without their descriptions, and the list is capped at 80,000 characters. On a large load order the whole
  prompt went from about 463 KB to about 60 KB. This also applies to "Copy builder prompt".

### Licence
- `LICENSE` at the repo root and `LICENSE.txt` in the download: the GNU GPL v3.0 text. SNPlaywright.dll is
  built on CommonLibSSE NG, which requires plugins that link it to be GPL-3.0-or-later. Readme: a licence
  section.

## 0.14.2

### Fixes
- QuickLoot IE works again while the panel is closed. Magelight keeps its engine menu `MagelightOverlay`
  open while any page that takes input is shown, and the panel's page used to stay shown all the time (a
  closed panel only hid its contents). QuickLoot IE, like other mods that pause while a menu is open,
  treated that menu as blocking, so its loot window never appeared.
- The DLL now hides the page whenever the panel is closed and nothing on it needs drawing, and shows it
  again on open (`MagelightHost.h` `Show`, `main.cpp` `SyncViewVisibility`). The page tells the DLL when
  something must stay on screen while closed: Director Mode's red light, or a log kept open
  (`pwCommand("pwhud|1")`, `"pwhud|0"`; handled in the DLL, never sent to Papyrus). While either is
  showing, the page stays up and such mods stay paused.

### Other
- The readme notes levchimik's blessing for this edition, given on the SkyrimNet Discord on
  15 December 2026.

## 0.14.1

### Magelight UI instead of Prisma UI
- SNPlaywright.dll talks to Magelight UI (1.11.0 or newer) through its C++ API (`plugin/src/MagelightHost.h`).
  Prisma UI is no longer needed.
- The panel page lives at `Data/Magelight/Playwright/views/panel/index.html` and registers as the Magelight
  mod "Playwright", with a card in Magelight's mod list.
- The panel pauses the game through Magelight's UI mode, and closes itself cleanly when Magelight takes UI
  mode back (a load screen, Magelight's own toggle key).
- Content hit-testing: clicks outside the panel go through, so the panel never blocks other Magelight pages
  (SkyrimNet's own menu, SeverActions and others).
- The MCM open/close key also closes the panel, whatever it is bound to: any key, any modifier key, or a
  mouse button (in Magelight's UI mode the game's input list carries no keyboard events, so the DLL pushes
  the binding to the page and the page closes on it).
- Esc works in steps: it leaves the text box (or cancels a log edit) first, then closes an open menu
  (the per-character menu, History, Settings, Controls), then closes the panel.
- Navigation keys that Magelight hands only to the page still work, with duplicate key presses filtered.

### Look and help
- New "Nordic gold" look with bigger text and icons on the action buttons. The original look stays
  available: Settings > Look > Classic.
- Wider panel. Cast rows, the As / To line, the pills and the action buttons wrap instead of clipping or
  overlapping, at any text size and resolution (tested up to 1.8x text and 4K).
- First-run tutorial: a welcome card offers a one-minute guided tour of the panel (the cast, As / To,
  [brackets], the actions, Transform and History, the Group pill, the per-character menu, add-on buttons,
  scene switches, Scenarios, log, settings and the player's own open/close key). Replay it from
  Settings > Help > Tutorial. The tour only shows the add-on buttons that are installed.

### Say and scripted lines
- A plain Say line (no brackets) is worded as the speaker's own line: they say it exactly as written and may
  carry on their own thought, but never answer it as if someone else had said it to them.
- Text in [square brackets] is a stage direction: the character acts it out (tone, mood, what they do) and
  never reads it aloud, while the words outside the brackets are still spoken exactly. Works for actors and
  for virtual entities.
- New SkyrimNet add-on `playwright.magelight-edition` with a director's-lines prompt: only the character named
  in a scripted line delivers it, word for word and once; everyone else reacts to it.

### Scenes
- Pacing: a beat now waits for the previous line's speech to actually play before the next one starts
  (longer arm timeout, tail and grace periods).
- A Reload button in the Scenarios list picks up scenario files added while the game is running.
- A scene pauses SkyrimNet's GameMaster agent (`gamemaster.agentEnabled`) instead of its master switch
  (`gamemaster.enabled`), which SkyrimNet only reads at startup: a scene still running when the game quit
  used to leave every NPC silent after the next launch.
- What a scene or Director Mode switches off is noted in
  `Data/SKSE/Plugins/StorageUtilData/Playwright/scene_state.json` (PapyrusUtil) and switched back on at the
  next load if the game quit first.

### Group Director (new, included)
- PWG_GroupDirector.esp (a light plugin) and the PWG_Group script.
- The Group pill (off / followers / nearby): with it on, a Say is spoken as normal and then each follower
  (or everyone nearby) answers it in turn; a Narrate makes each of them react in their own way, one after
  another.
- On the player's own row: Prompt all followers, Prompt everyone nearby, and Followers / Nearby moods
  (angry, happy, sad, flirty, playful, scared).
- On every character: Emote... (70 gestures from vanilla animations, with instrument music when Idle Animations
  WheelMenu SE is installed), Stop emote and quick Mood buttons, through the hidden SkyrimNet action PWG_Emote.

### Optional buttons for other mods (the installer ticks the ones whose mod is active)
- SeverActions: Give gold, Give item, Take item, Pay Debt, Tie up, Stop fighting, Wait here, Follow me,
  Frisk body, Loot body.
- iActions: Have a drink, Have a meal, Stumble & fall.
- SkyrimNet Paired Animations: Hug me, Feed on them (you).
- Bathing in Skyrim - Renewed + its SkyrimNet / SeverActions plugins: Followers: bathe.
- Hours Well Spent: a Spend time button (pass a few hours doing what you typed, with the person in To or As).
- Wintersun + Wintersun SkyrimNet Integration: Summon (bring a god into the scene as a voice, no prayer
  needed) and God says (the god speaks your line in their own voice). Adds a small light plugin,
  PWG_Wintersun.esp.
- Button fragments can now carry a feature marker, `{ "id": "...", "feature": "<name>", "showWhen": "never" }`,
  which switches on footer buttons marked `data-feature="<name>"` instead of adding a menu row.

### Fixes
- The Sleep and Sleep-talk action descriptions no longer show garbled characters in SkyrimNet (the em dashes
  in their text were stored double-encoded).
- The local variable `action` is renamed so the scripts compile with the Creation Kit's own compiler.
- The MCM's Require modifier toggle takes effect immediately (the binding is re-sent at once).

### Removed
- The optional SkyrimNet prompt overrides for the sleep extras (dream-speech shaping, keeping sleepers out of
  conversations, forgetting what was said while asleep). They were copies of an older SkyrimNet's prompts
  and would roll back SkyrimNet 1.4's own. Sleep, Sleep-talk and Wake still work.
- The Prisma UI bridge (`PrismaUI_API.h`) and the old flat-layout packer (`tools/pack-fomod.ps1`, replaced by
  `tools/pack.py`).
