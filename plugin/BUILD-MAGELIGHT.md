# Building the Magelight edition of SNPlaywright.dll

BUILD.md (the original project's notes) still applies, with these differences:

- **CommonLibSSE-NG:** build against alandtse/CommonLibVR, `ng` branch, commit `98f770b` (2026-12-08). An
  August 2026 checkout lacks the `commonlibsse-ng.plugin` xmake rule this project uses.
- **pch.h** defines `SKSEAPI` as `__cdecl` when CommonLib does not, which newer CommonLib checkouts need.
- **From Git Bash** (rather than a VS developer prompt), give xmake the platform and architecture
  explicitly, or it picks MinGW:

  ```sh
  xmake f -p windows -a x64 -m release -y
  xmake build
  ```

- **UI host:** `src/MagelightHost.h` replaces the Prisma UI bridge with Magelight UI's C++ API
  (`src/MagelightUI_API.h`, MIT, (c) Severause; licence in `MagelightUI_API.LICENSE.txt`). The panel
  registers as the Magelight mod "Playwright" and needs Magelight UI 1.11.0 or newer.

## Deploy

- `SNPlaywright.dll` + `SNPlaywright.ini` go to `SKSE/Plugins/`.
- The panel page goes to `Magelight/Playwright/views/panel/index.html` (Magelight only loads pages from
  `Data/Magelight/<mod>/views/`).
