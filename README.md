# Playwright - Magelight Edition (0.14.6)

![Playwright](mod/fomod/playwright.jpg)

**All credit goes to levchimik, the original author of Playwright.**

**Playwright** is levchimik's scene-control and NPC-puppeteering toolkit for **SkyrimNet**: direct who is
in a scene, narrate it, and put words, thoughts and sleep into your cast from an on-screen control panel.
Its last release (0.14.0) runs on Prisma UI. This edition moves the panel to **Magelight UI**, fixes what
came up while doing that, and bundles the **Group Director** add-on.

> **Unofficial port, with the author's blessing.** This is not a release by levchimik. On 15 December 2026 he
> said on the SkyrimNet Discord that Playwright may be posted anywhere, renamed, forked and modified, and that
> his permission isn't required. Thank you, levchimik.

**Download:** `Playwright-Magelight-Edition-0.14.6-FOMOD.zip` from the [latest release](https://github.com/JayD-4/playwright-magelight-edition/releases/latest).
Install it with MO2 or Vortex like any FOMOD.

**Problems or questions?** Open an [issue](https://github.com/JayD-4/playwright-magelight-edition/issues) here.

The full manual for the panel (the As / To model, every action, Scenarios, the button-fragment format)
is the original project's README: https://github.com/levchimik/sn-playwright (a copy is in
[docs/README-playwright-0.14.0.md](docs/README-playwright-0.14.0.md)).

## Requirements

- SKSE64 and Address Library for SKSE Plugins
- SkyUI (for the MCM)
- **Magelight UI 1.11.0 or newer** (Prisma UI is no longer needed for Playwright)
- **SkyrimNet 1.4 or newer** (tested with 1.4.2)
- PapyrusUtil SE
- powerofthree's Papyrus Extender (used by Group Director)

## Installing

1. Remove or disable the original Prisma UI version of Playwright. Do not run both.
2. Install this archive with your mod manager and pick the options you want.
3. SNPlaywright.esp and PWG_GroupDirector.esp (a light plugin) load after SkyrimNet.esp.
4. In game, check the panel key in the MCM (Playwright > Controls). The default is Shift + F11.

The plugin and script names are the same as the original's, so an existing save carries on.

**Coming from the original Playwright's "Full" install?** That option replaced ten of SkyrimNet's prompts
with copies of how they looked in August 2026. SkyrimNet 1.4 no longer reads the folder they were in, but
its **Plugins > Import Old Content** button copies old files into your own SkyrimNet layer, where they
replace SkyrimNet's current prompts and can break memories and dialogue. If you imported, delete your
own copies of these prompts, unless you edited them yourself. They are in
`SKSE/Plugins/SkyrimNet/overlay/prompts/` (with MO2, under the overwrite folder):

- `components/event_history` and `components/context/scene_context`
- `dialogue_response`, `gamemaster_action_selector` and `player_thoughts`
- `submodules/system_head/0010_instructions`, `0100_actor_bios` and `0200_scene_context`
- `target_selectors/dialogue_speaker_selector` and `target_selectors/player_dialogue_target_selector`

This edition needs none of them.

## What's new in 0.14.6

Compared with levchimik's Playwright 0.14.0, the last original release. The full list is in
[CHANGELOG.md](https://github.com/JayD-4/playwright-magelight-edition/blob/master/CHANGELOG.md).

**Magelight UI**
- The panel is a Magelight page. It pauses the game through Magelight's UI mode, has a card in
  Magelight's mod list, and never blocks other Magelight pages (SkyrimNet's own menu, SeverActions and
  so on): clicks outside the panel go through to them.
- The open/close key you set in the MCM also closes the panel, whatever it is: any key, any modifier
  key, or a mouse button.
- **Esc** works in steps: it leaves the text box first, then closes an open menu, then closes the panel.

**Look and help**
- A new "Nordic gold" look with bigger text and icons on the action buttons. The original look is still
  there: Settings > Look > Classic.
- The panel is wider and its rows, pills and buttons wrap instead of clipping, at any text size.
- A first-run tutorial walks you through the panel the first time you open it: the cast, As and To,
  writing lines, the actions, the Group pill, the quick-action menu and any add-on buttons you
  installed. Turn it on again any time: Settings > Help > Tutorial. If you took the tour in an earlier
  version, a one-time "What's new" card offers a quick look at just the new parts (0.14.4).

**Say and scripted lines**
- A plain Say line is the speaker's own line: they say it exactly as written, and never answer it as if
  someone else had said it to them.
- **Ad-lib** (0.14.4), the pill next to Transform, decides whether they add anything of their own. Off
  (the default): they say your line exactly and nothing more, which is what you want when you voice a
  character yourself. On: they say your line first and may add a sentence or two of their own. It works
  for Say with Transform off, Scenario lines included, and the panel remembers your choice.
- Text in **[square brackets]** is a stage direction: the character acts it out and never reads it
  aloud. `[whispering, leaning in] Not here.` makes them whisper "Not here." With a voice that takes
  tone tags (Inworld or ElevenLabs voices using audio tags), the direction reaches the voice itself
  (0.14.5): `[shouts angrily] Get out!` is spoken angrily instead of flat. A line that is only a
  direction, such as `[tells Farkas the plan]`, has them say it in their own words.
- A small SkyrimNet add-on (prompt) tells every character how to treat these director's lines: only the
  named character delivers the line, word for word and only once, and everyone else reacts to it.

**Scenes (Scenarios)**
- Scenarios are ready-made, multi-line scenes you direct from the panel, beat by beat. Each beat now
  waits until the line before it has actually been spoken before the next one starts.
- **✨ Write with AI** (0.14.3): describe a scene in a sentence or two, such as `Lydia tells Farkas what
  happened at the Bannered Mare, but keeps one secret to herself`, and SkyrimNet's AI writes the whole
  scene for you, in game. It knows the people nearby (their SkyrimNet bios) and what has happened lately,
  and the finished scene is saved and opened, ready to play.
  - Pick the length: Short (about 6 beats), Normal (10 to 14), Long (about 25) or Very long (about 40).
    Long scenes are written in parts, so they work even with models that keep their replies short.
  - Pick the AI on SkyrimNet's **AI > LLMs** page, row `playwright_scene_writer`. It starts on your
    dialogue model; a capable model writes better scenes.
- **↻ Reload** in the Scenarios list picks up scenario files you add or change while the game is
  running. Write or fix a scene (or have any AI write one with **📋 Copy builder prompt**), save it into
  `Data/SKSE/Plugins/SNPlaywright/scenarios/`, press Reload and play it straight away, with no restart.
  You can also paste a scene straight in with **Paste JSON**. The builder prompt now lists your actions
  compactly, so it stays small enough to paste even on a large load order (0.14.3).
- A scene now pauses SkyrimNet's GameMaster agent instead of its master switch. A scene still running
  when the game quit used to leave NPCs silent after the next launch; whatever a scene or Director Mode
  switched off is now switched back on at the next load.

**Group Director**
- The **Group** pill under the text box cycles **off > followers > nearby**:
  - **Say** with Group on: your line is spoken as normal, then each of your followers (or everyone
    nearby) answers it, one after another, in their own words.
  - **Narrate** with Group on: describe a moment, such as `[a wolf howls close by]` or
    `[everyone is in high spirits]`, and each of them reacts to it in their own way, one after another.
  - "Followers" means your followers within about 44 m; "nearby" means everyone within about 29 m of
    you (indoors, only people in the same place), up to 12 people per click.
- On your own row's **⋯** menu: **Prompt all followers** and **Prompt everyone nearby** make each of them
  speak up in turn. **Followers:** and **Nearby:** angry, happy, sad, flirty, playful or scared do the
  same in that mood, each with a matching gesture.
- On every character's **⋯** menu: **Emote...** opens a list of 70 gestures (wave, bow, cheer, toast,
  laugh, pray, kneel, sit on the ground, play the lute, flute or drum and more), and the people around
  notice and react. **Stop emote** ends it, and the quick **Mood** buttons (angry, happy, sad, flirty,
  scared) play a fitting gesture in one click. These are vanilla animations; with Idle Animations
  WheelMenu SE installed, the instruments play music too.

**Optional buttons for mods you have** (the installer ticks the ones whose mod is active)
- **SeverActions**: **Give gold** (on your own row), **Give item...** and **Take item...** (pick the item),
  **Pay Debt**, **Tie up...**, **Stop fighting**, **Wait here** and **Follow me** for followers, and
  **Frisk body...** / **Loot body...** to search or loot a corpse.
- **iActions**: **Have a drink**, **Have a meal** and **Stumble & fall**, done right away by that
  character.
- **SkyrimNet Paired Animations**: **Hug me** (they walk over and hug you) and **Feed on them** (you, as
  a vampire, feed on that character).
- **Bathing in Skyrim - Renewed** + its SkyrimNet plugins: **Followers: bathe** on your own row sends
  every follower in reach off to wash, walking to the nearest water first if they are not standing in
  any.
- **Hours Well Spent**: a **Spend time** button. Type what you do and for how long, such as
  `sit by the fire and swap stories for 3 hours` (up to 8), with the person in To or As, or, with the
  Group pill on and nobody picked, the nearest follower or person. The game skips ahead, everyone there
  remembers it, and you practise a fitting skill.
- **Wintersun** + Wintersun SkyrimNet Integration:
  - **Summon**: type a god's name, or part of it (`Akatosh`, `Dagon`), and press Summon. The god joins
    the scene as a voice under Virtual entities, no prayer needed, and can be As or To for Say and
    Think. The same name again, or `dismiss Akatosh`, sends them away; `dismiss` alone sends every
    summoned god away.
  - **God says**: put a summoned god in As, type their line and press God says. The god speaks exactly
    what you wrote, out loud in their own voice, to whoever is in To, and anything in [brackets] is
    acted out. SkyrimNet still picks who answers a god, so now and then someone else may reply. With
    the Group pill on, the group answers afterwards.

**Fixes**
- **Director Mode keeps your character out of the scene** (0.14.6). In Director Mode your character has
  left the scene, but SkyrimNet still counted them as there, so a scene you directed could turn up in your
  character's memories and diary. Now, while Director Mode is on, your character forms no memories
  (SkyrimNet's own switch for player memories, turned back on when Director Mode ends), and Playwright's
  lines (Say, Narrate, System, Transform and the Group pill) reach only the people near the speaker, never
  your character. The characters' spoken replies are still ordinary SkyrimNet dialogue, which SkyrimNet
  always lets your character hear, so a diary written soon after a scene can still mention what they said.
  Keeping Playwright's lines from your character needs SkyrimNet's C++ API version 11 or later (SkyrimNet
  1.4.2 has it); with an older SkyrimNet those lines go out as before.
- **A warning for old prompt copies** (0.14.3). If prompt copies from the original Playwright's "Full"
  install are active in your SkyrimNet (see "Coming from the original Playwright's Full install?" above),
  a red banner at the top of the panel names them, so you can delete them.
- **QuickLoot IE works with the panel closed** (0.14.2). The panel's page now hides while the panel is
  closed, so mods that pause while a menu is open, such as QuickLoot IE, are no longer blocked by it. While
  Director Mode's red light or a log you keep open is on screen, the page stays up and those mods stay
  paused.
- The Sleep and Sleep-talk action descriptions no longer show garbled characters in SkyrimNet.
- The MCM's Require modifier option takes effect straight away.

**Not included:** the original installer's optional SkyrimNet prompt overrides for the sleep extras
(dream-speech shaping, keeping sleepers out of conversations, forgetting what was said while asleep).
They were copies of an older SkyrimNet's prompts and would roll back SkyrimNet 1.4's own. Sleep,
Sleep-talk and Wake still work.

## For button add-on authors

`Data/SKSE/Plugins/SNPlaywright/buttons/README.md` still describes the fragment format. One addition: a
fragment item `{ "id": "...", "feature": "<name>", "showWhen": "never" }` is not a menu button; it
switches on the panel's footer buttons marked `data-feature="<name>"` (this is how the Hours Well Spent
and Wintersun options add theirs).

## Credits and licence

- **levchimik**: Playwright. Its build script declares GPL-3.0, and he has given this edition his blessing.
  Original source: https://github.com/levchimik/sn-playwright
- **Severause**: Magelight UI. Its C++ API header (MIT) is included in the source folder with its licence.
- **Magelight port, fixes and Group Director:** Claude
- The SkyrimNet team, and the authors of SeverActions, iActions, SkyrimNet Paired Animations, Bathing in
  Skyrim - Renewed and its SkyrimNet plugins, Hours Well Spent, Wintersun and Wintersun SkyrimNet
  Integration, whose actions the optional buttons call. The Emote list follows Idle Animations WheelMenu
  SE (its music plays with the instrument emotes when it is installed; it is not required).

**Licence.** SNPlaywright.dll is built on CommonLibSSE NG, which requires every plugin that links it to be
licensed under the GNU GPL v3.0 or later. So the DLL and its C++ source (`source/plugin` in the zip,
`plugin/` on GitHub) are GPL-3.0-or-later, and the full licence text is in `LICENSE.txt`. The Magelight UI
header in the source folder is MIT, as its own licence file says.

## Repository layout

- `CHANGELOG.md`: everything this edition changes compared with Playwright 0.14.0.
- `plugin/`: the C++ source of SNPlaywright.dll (CommonLibSSE-NG + xmake). See `plugin/BUILD.md` and
  `plugin/BUILD-MAGELIGHT.md`. `plugin/view/index.html` is the panel page.
- `mod/`: the installer, laid out the way the FOMOD reads it: `fomod/` (installer config), `core/`,
  `modules/<option>/` and `extras/papyrus-source/` (the Papyrus sources). `mod/examples/` holds the original
  sample scenario, which is not installed.
- `spriggit/`: the source of SNPlaywright.esp, from the original project.
- `tools/pack.py`: checks `mod/` and builds the installer zip into `dist/`, with the C++ source added under
  `source/` (`python tools/pack.py`, or `python tools/pack.py --check` to only check).
- `docs/README-playwright-0.14.0.md`: the original project's README, the full manual for the panel.
