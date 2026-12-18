# Phase 5A — External configuration loader

Baseline: 23d8f51 (Phase 4E.1). No HUD Lua changes.

## Scope

- Configuration file is mods/HarpTimer/config.ini, resolved from the loader module's source path, not the game's working directory.
- Read once at startup; restart the game after editing.
- The only runtime setting applied in Phase 5A is Logging.Verbose. Ctrl+F11 still toggles logging for the current session, without rewriting the file.
- Ctrl+F10 shows the validated settings and their source/path. The other settings are reserved for 5B–5D, and do not yet affect gameplay, HUD or keybinds.
- The existing 1000ms monitor, 250ms HUD update and spoiler protection are unchanged.
- The native API remains read-only. No save modifications.

## Automated tests

Run from repository root if a standalone Lua interpreter is installed:

    lua tests/test_config.lua

14 tests passed against Lua 5.4 in the development environment, including a mocked main.lua startup. UE4SS and Unreal are not available there, so the following in-game tests remain necessary.

## In-game tests

1. Default config: launch with untouched config.ini. Check log for Configuration source: file and correct path. Confirm active timer, HUD, PDA/pause, Ctrl+F10/F11 and countdown logging behave as Phase 4.
2. External config: close game, change only Verbose=true to Verbose=false under [Logging]. Relaunch, load an active harp, and confirm countdown still appears in game with no COUNTDOWN lines until Ctrl+F11 toggles logging on. Ctrl+F10 shows the loaded setting; the runtime Verbose logging diagnostic may differ after toggling.
3. Missing config: close game, temporarily rename config.ini to config.ini.disabled. Relaunch; confirm source defaults, one configuration warning and normal HUD/timer operation. Restore name after exiting.
4. Invalid config: close game, make a temporary copy of config.ini. Edit Verbose=banana, Opacity=2.0, WarningSeconds=30 (leave CriticalSeconds=60), and add UnknownKey=123 in a known section. Relaunch; confirm source file, invalid-value warnings, warning thresholds fallback together to 120/60, HUD and logging unchanged. Ctrl+F10 reports defaults for invalid fields, unknown key omitted. Restore original config after exiting.
5. Spoiler regression: launch a new or undiscovered-harp world; no HUD or in-game notifications.
6. Confirm no actual Lua or UMG errors in the log.

Report results for each case before committing. Do not archive game saves or logs into Git. Restore the shipped config to its original contents for the commit.

## Expected Git changes

- modified mods/HarpTimer/Scripts/main.lua
- new mods/HarpTimer/Scripts/harp_config.lua
- new mods/HarpTimer/config.ini
- new tests/test_config.lua
- new tests/phase-5a-test-plan.md

If rollback is needed, close game, restore main.lua from Git and remove only the four newly added files (after reviewing git status). The existing hud.lua remains unchanged.
