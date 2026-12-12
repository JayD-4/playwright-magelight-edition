# Playwright - Magelight Edition (0.14.1)

![Playwright](mod/fomod/playwright.jpg)

**All credit goes to levchimik, the original author of Playwright.**

**Playwright** is levchimik's scene-control and NPC-puppeteering toolkit for **SkyrimNet**: direct who is
in a scene, narrate it, and put words, thoughts and sleep into your cast from an on-screen control panel.
Its last release (0.14.0) runs on Prisma UI. This edition moves the panel to **Magelight UI**, fixes what
came up while doing that, and bundles the **Group Director** add-on.

> **Unofficial port.** This is not a release by levchimik. He was asked for permission on 12 December 2026
> ([levchimik/sn-playwright#1](https://github.com/levchimik/sn-playwright/issues/1)). If he objects or asks for
> changes, this edition will be changed or taken down.

**Download:** `Playwright-Magelight-Edition-0.14.1-FOMOD.zip` from the [latest release](https://github.com/JayD-4/playwright-magelight-edition/releases/latest).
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

## What's new in 0.14.1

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
- A first-run tutorial that walks through the panel, including the Group pill and any add-on buttons
  you installed. Turn it on again any time: Settings > Help > Tutorial.

**Say and scripted lines**
- A plain Say line is the speaker's own line: they say it exactly as written and may carry on their own
  thought, but never answer it as if someone else had said it to them.
- Text in **[square brackets]** is a stage direction: the character acts it out (tone, mood, what they
  do) and never reads it aloud. Words outside the brackets are still spoken exactly.
- A small SkyrimNet add-on (prompt) tells every character how to treat these director's lines: only the
  named character delivers the line, word for word, once.

**Scenes**
- Scene pacing waits for the speech to actually play before the next beat.
- A Reload button in the Scenarios list picks up scenario files added while the game is running.
- A scene now pauses SkyrimNet's GameMaster agent instead of its master switch. A scene still running
  when the game quit used to leave NPCs silent after the next launch; whatever a scene or Director Mode
  switched off is now switched back on at the next load.

**Group Director**
- The **Group** pill (off / followers / nearby): with it on, your Say is spoken as normal and then each
  follower (or everyone nearby) answers it in turn; a Narrate makes each of them react in their own way.
- On your own row: Prompt all followers, Prompt everyone nearby, and Followers / Nearby moods.
- On every character: **Emote...** (70 gestures, vanilla animations), Stop emote and quick Mood buttons.

**Optional buttons for mods you have** (the installer ticks the ones whose mod is active)
- SeverActions: give / take items and gold, pay debt, tie up, stop fighting, wait and follow, frisk / loot.
- iActions: have a drink, have a meal, stumble and fall.
- SkyrimNet Paired Animations: hug me, feed on them.
- Bathing in Skyrim - Renewed + its SkyrimNet plugins: Followers: bathe.
- Hours Well Spent: a Spend time button.
- Wintersun + Wintersun SkyrimNet Integration: Summon (bring a god into the scene as a voice) and God says.

**Fixes**
- The Sleep and Sleep-talk action descriptions no longer show garbled characters in SkyrimNet.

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

- **levchimik**: Playwright. Its build script declares GPL-3.0, and this edition stays under the same
  licence. Original source: https://github.com/levchimik/sn-playwright
- **Severause**: Magelight UI. Its C++ API header (MIT) is included in the source folder with its licence.
- **Magelight port, fixes and Group Director:** Claude
- The SkyrimNet team, and the authors of SeverActions, iActions, SkyrimNet Paired Animations, Bathing in
  Skyrim - Renewed and its SkyrimNet plugins, Hours Well Spent, Wintersun and Wintersun SkyrimNet
  Integration, whose actions the optional buttons call. The Emote list follows Idle Animations WheelMenu
  SE (its music plays with the instrument emotes when it is installed; it is not required).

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
