# AGENTS.md

Guidance for coding agents working in this repository.

## What this is

aZeroToolBox is a retail World of Warcraft addon in Lua that bundles small tools as modules. It replaces the separate addons AddonProfil, StealthVignette and CopyNameRealm.

There is no build system, package manager, or test suite. The WoW client loads the files listed in the `.toc`.

## Layout

- `Core.lua` - loaded first: saved settings per module (`ns.DB`), on/off state (`ns.IsOn`), chat output (`ns.Print`) and `/ztb` (opens the settings page, `/ztb help` lists commands).
- `Modules/Profiles.lua` - addon profiles: button in Blizzard's AddOns list, save/load, import/export. `/ap`. Always on.
- `Modules/ProfileEditor.lua` - window to edit a saved profile: not installed, not in profile and included addons. `/ztb edit`. Changes save at once.
- `Modules/StealthVignette.lua` - darkens the screen edges while stealthed. `/js`. Module key `stealth`.
- `Modules/CopyName.lua` - right-click "Copy Name-Realm". Based on Copy Name-Realm by Mellordo (MIT). Module key `copy`.
- `Options.lua` - loaded last: settings page in Esc > Options > AddOns, built with Blizzard's `Settings` API.
- `Media/Logo.tga` - the logo in game (64x64, 32-bit TGA), used by the `.toc` and `ns.LOGO`. Must ship with the addon. `logo.png` is the large version for the README.
- `LICENSE-CopyNameRealm.txt` - must ship with the addon.

## Conventions

- The addon folder, `.toc` and visible name are `aZeroToolBox`. Internal names (`ZeroToolBoxDB`, frame names) and the GitHub repo (`zerotoolbox`) do not have the `a`.
- Strings are simple and English-only. No localization files.
- Share code through the addon namespace (`local ADDON_NAME, ns = ...`), not globals.
- All settings live in `ZeroToolBoxDB.<module>`, read through `ns.DB` and only after `ADDON_LOADED`.
- New module that can be switched off: add its key to `MODULES` in `Core.lua`, check `ns.IsOn`, and set `ns.OnToggle.<key>` if it must refresh. Add its checkbox in `Options.lua`.
- Keep Blizzard's default AddOns view untouched. Profiles only adds its button.
- In Profiles, `Default` means the addon state captured when the UI loaded.
- Keep the profile export prefix `AddonProfil:1:`, so old export strings still import.
- Player names and menu positions can be secret values (for example in arenas): check `issecretvalue` before using them.

## Verifying changes

1. Ensure `aZeroToolBox.toc` lists existing files.
2. Check the syntax with `luac -p` on every Lua file.
3. For real verification, copy the addon to `Interface/AddOns/aZeroToolBox` and use `/ap`, `/js test`, `/ztb` and a player's right-click menu in game.
