# Phase 5B — Configurable HUD

## Scope

- All nine HUD settings now applied at startup; Logging.Verbose remains applied.
- HUD settings are forwarded from main.lua to hud.lua. hud_layout.lua computes pure Lua geometry.
- Defaults reproduce the Phase 4 widget rectangles, font sizes, colors and background alpha.
- Width and Height are the full layout dimensions in Unreal canvas units, not necessarily physical pixels. Elements scale along each axis; fonts scale by the smaller ratio.
- Hidden title, progress bar and status are not constructed. They reduce total panel height by 20, 14 and 28 base units, respectively, scaled by Height/112. Countdown is always shown when enabled.
- Enabled=false bypasses HUD polling and construction. The independent native monitor and diagnostic hotkeys remain active.
- Opacity affects the background only, not text or the progress bar.
- Coordinates are top-left offsets. Choose dimensions/positions that fit your viewport; no automatic viewport clamping.
- Config changes require a game restart. No new native UE APIs. Warning thresholds, hotkeys, visibility logging and replenishment logging are still pending later phases.

## Automated validation

From repository root:

    lua tests/test_config.lua
    lua tests/test_hud.lua

Expected: 16 configuration tests and 13 HUD layout/mocked-widget tests. Both passed in standalone Lua 5.4 in the development environment. This does not verify rendering in Unreal.

## Manual validation

Always close the game before editing config.ini. Back up the original config outside the repo, then use the following variations independently (restore original between cases). Use an active harp with a few minutes left. Ctrl+F10 confirms the configuration and native countdown.

1. Default settings: original layout, color, font sizes, background, native timer, and PDA/pause behavior remain unchanged. No duplicate HUD.
2. Move and resize: PositionX=400, PositionY=160, Width=360, Height=168. Verify all components move and enlarge without clipping. Check normal/warning/critical colors and progress.
3. Background opacity: Opacity=0.25; background is less opaque but text and bar retain their original opacity. Optional boundary Opacity=0 for no background.
4. Each optional row: independently set ShowTitle=false, ShowProgressBar=false, ShowStatus=false. Ensure only selected row is missing, panel compacts, timer updates, and no UMG errors.
5. Countdown only: set all three Show* settings false. Countdown remains legible, panel compacts, color changes work and expiration hides the entire widget.
6. Disabled: Enabled=false. No widget creation log, no HUD polling. Ctrl+F10 still shows native active countdown. Ctrl+F11 can enable countdown logging. Restore Enabled=true and restart, HUD returns.
7. Spoiler and lifecycle: with custom settings enabled, test undiscovered/new world (no HUD construction), established active world, PDA/pause, expiration/reactivation, and return to menu then reload. No duplicate widgets or stale state.
8. Check UE4SS log for actual Lua/UMG/cleanup errors. Restore the default config after tests and rerun both automated suites.

## Files in the patch

- mods/HarpTimer/Scripts/main.lua (modified)
- mods/HarpTimer/Scripts/hud.lua (modified)
- mods/HarpTimer/Scripts/hud_layout.lua (new)
- mods/HarpTimer/config.ini (comment updates only)
- tests/test_config.lua (stronger mock checks that HUD settings are actually forwarded)
- tests/test_hud.lua (new)
- tests/phase-5b-test-plan.md (new)

harp_config.lua unchanged. Original Phase 5A test plan unchanged.
