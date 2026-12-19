# Phase 5C — Configurable warning thresholds and hotkeys

## Scope
- Shared pure-Lua harp_status.lua classifies active remaining time using inclusive critical and warning boundaries.
- Both monitor and HUD receive the same effective thresholds. Defaults remain 120/60 seconds.
- Validated Ctrl+F1 through Ctrl+F12 except F8 can be assigned; two actions must use different keys.
- Key names are resolved before registering either action. If a configured key is unavailable in the UE4SS Key table, try default pair before registration. If registration throws or returns false, log it and keep monitoring, without retrying a possibly partially registered callback. The other valid action can still register.
- Startup and Ctrl+diagnostics output show effective thresholds and registered hotkeys. Loaded config values may differ if runtime key resolution falls back.
- Configuration changes require restarting the game. The game or other mods may have overlapping shortcuts; only the known F8 conflict and duplicate mod bindings are excluded.
- No changes to HUD layout, native read-only monitoring, polling, visibility, spoiler logic or existing replenishment/warning rearming semantics. LogVisibilityChanges and LogReplenishment still pending Phase 5D.

## Automated tests
From repo root with Lua 5.4:

    lua tests/test_config.lua
    lua tests/test_hud.lua
    lua tests/test_monitor.lua

Expected 16 configuration, 14 HUD layout/mocked-widget, 12 monitor/hotkey tests.
All 42 passed on standalone Lua 5.4 in the development environment. Native UE4SS registration and UMG rendering still require in-game tests.

## Manual validation
Close game before editing config.ini. Back it up outside the repo. Restore default config between cases and at end.

1. Default config: verify startup logs 120s warning, 60s critical, Ctrl+F10 diagnostics, Ctrl+F11 verbose toggle. HUD and monitoring unchanged.
2. Custom thresholds and keys: set WarningSeconds=570, CriticalSeconds=540, Diagnostics=Ctrl+F6, ToggleVerboseLogging=Ctrl+F7. Restart, fully activate or replenish harp above 570s, stop interacting, observe countdown crossing 09:30 (yellow/warning log) and 09:00 (red/critical log). Native timer must remain unchanged. Press F6/F7 with Ctrl to verify actions, and Ctrl+F10/F11 no longer trigger mod actions. Check log for effective values. This is a quick test configuration; 180/90 is a more typical custom preference.
3. Invalid pair: set WarningSeconds=30, CriticalSeconds=60, Diagnostics=Ctrl+F6, ToggleVerboseLogging=Ctrl+F6. Restart. Configuration warnings appear; effective defaults 120/60 and Ctrl+F10/F11 work.
4. Known feedback hotkey: set Diagnostics=Ctrl+F8, leave ToggleVerboseLogging=Ctrl+F11. Restart. Diagnostics reverts to Ctrl+F10. Do not need to invoke the game's feedback shortcut.
5. Disabled HUD: with valid custom thresholds and hotkeys, set Enabled=false. Monitoring and custom diagnostic/toggle remain functional, no HUD construction. Re-enable after exit.
6. Verify native menu visibility, expiry, reactivation, spoiler protection, and no unexpected Lua/UMG errors with custom settings. Restore original defaults, rerun all automated tests.

## Patch contents
- main.lua, hud.lua, config.ini (modified)
- harp_status.lua (new)
- test_hud.lua (one additional test)
- test_monitor.lua and phase-5c-test-plan.md (new)

harp_config.lua, hud_layout.lua and test_config.lua unchanged.
