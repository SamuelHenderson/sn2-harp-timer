# SN2 Leviathan Harp Timer

A lightweight, configurable HUD for the native Leviathan Harp countdown in Subnautica 2. When active, it displays the remaining time and optional progress/status indicators. It does not change the timer, activate the device, modify saves, or add gameplay advantages beyond displaying native timer information.

## Compatibility

- Validated in single-player on Windows/Steam, Early Access 2.0 (Tar Trek), Hotfix 2, with UE4SS v4.0.0 DEV build SHA 30afe5ff.
- Other game builds, multiplayer, non-Steam platforms, other operating systems and other mod combinations are unverified. Game updates may break native API access.
- Requires a working, game-compatible UE4SS installation. UE4SS is not distributed with this mod.
- No Python, standalone Lua, or LuaRocks needed to play; those are only development tools.

## Features

- Native countdown and progress, synchronized with pause and save/reload.
- Cyan/yellow/red severity with configurable warning and critical thresholds.
- Configurable placement, size, background opacity and individual HUD elements.
- Circular countdown HUD with clockwise depletion by default; the original rectangular style remains available.
- Hides in native PDA and pause menus and respects native HUD visibility.
- No HUD on undiscovered/inactive worlds; cleanup on expiration and world change.
- Replenishment summaries and independent warning rearming.
- Diagnostics and optional verbose logging.

## Install manually

1. Close Subnautica 2. Back up saves and any existing mod configuration before changing your setup.
2. Install the standard (non-DEV) distribution of [UE4SS v4.0.0](https://github.com/UE4SS-RE/RE-UE4SS/releases/tag/v4.0.0) using its installation instructions, then verify the game launches normally. The developer distribution is also supported but is not required to use HarpTimer.
3. In Steam, use Manage > Browse local files. Open the inner `Subnautica2\Binaries\Win64\ue4ss\Mods` folder. The v4 installation uses the `ue4ss` subfolder.
4. Extract the release archive so that the folder structure looks like:

       Win64/
         ue4ss/
           Mods/
             HarpTimer/
               config.ini
               Scripts/
                 main.lua
                 harp_version.lua
                 harp_config.lua
                 harp_status.lua
                 hud.lua
                 hud_layout.lua
               README.md
               CONFIGURATION.md
               CHANGELOG.md
               LICENSE

5. In the existing UE4SS `Mods\mods.txt`, add or update just the line `HarpTimer : 1`. Preserve all other entries. If your installation uses a custom controlling mod list, enable the mod there instead. If a prior HarpTimer folder has an `enabled.txt` marker, remove that marker when using the explicit mod-list method.
6. Launch and check `Win64\ue4ss\UE4SS.log` for `[SN2 Harp Timer] Version` and the configuration source/path. A HUD appears only when an active harp is present during gameplay.

**Developer installations:** Disable or temporarily move the custom development HarpTimer folder out of all configured UE4SS Mods search paths before testing a packaged copy. Do not load two copies with the same mod name.

## Use

- Ctrl+F10: Print diagnostics to UE4SS.log.
- Ctrl+F11: Toggle verbose countdown logging for the current session.
- Edit HarpTimer/config.ini in a text editor (UTF-8), then restart the game. See the [configuration reference](CONFIGURATION.md).
- Circular is the default, including for older configurations without Style. Set `Style=Rectangular` under `[HUD]` to use the original meter; `Diameter=160` controls circular size. Restart the game after editing.
- The HUD is enabled by default. It is normal for it to be invisible while no harp is active.
- The default warning times are two minutes and one minute.

## Update or uninstall

Close the game. Back up your config.ini and copy your preferred settings into the new release's config as needed. Replace only the HarpTimer folder, not UE4SS or other mods. Restart afterward.

To uninstall, close the game, remove the HarpTimer entry from the relevant mods.txt (or set it to 0) and remove the HarpTimer folder. Do not remove unrelated mods or UE4SS if they are still used. The mod does not write save files; no save conversion is necessary.

## Troubleshooting

- No startup line: confirm UE4SS is running, HarpTimer is enabled, the folder structure is correct, and no duplicate development copy exists.
- UE4SS initialization failure: check UE4SS.log to confirm the installed UE4SS version and successful pattern scanning. If the log reports a pattern scan timeout, HarpTimer cannot load until the UE4SS installation is corrected.
- Startup but no HUD: check the native harp is active, HUD.Enabled, PDA/pause/native HUD visibility, and position/size. Restore default config if it is off-screen.
- Unexpected colours: consult effective thresholds in diagnostics; invalid threshold pairs revert to defaults.
- Config ignored: check the logged path, UTF-8 encoding and restart. Only whole-line comments are supported.
- Hotkey conflict: choose a different supported combination and restart. Ctrl+F8 and duplicate mod hotkeys are rejected; other mods/game bindings may conflict.
- Unexpected errors after a game update: disable this mod and collect the game build, UE4SS build and relevant log lines before reporting. Do not share personal paths, unrelated logs or save files unless specifically needed.

## License and credits

MIT license for this mod's source and documentation. UE4SS and Subnautica 2 are separate projects and are not included or licensed by this mod. Unofficial fan-made mod, not affiliated with Unknown Worlds.
