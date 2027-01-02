# Phase 6C — Integrated circular HUD

Baseline: v0.1.1. Development build: 0.2.0-dev.1. The independent Phase 6B probe validated the ring shape, thickness, clockwise depletion and text arrangement.

## Scope — 0.2.0-dev.1

- HUD.Style selects Rectangular or Circular. Rectangular remains the default for compatibility with existing configs; invalid or missing Style uses Rectangular.
- HUD.Diameter controls the circular meter (default 160; integer 120–800). PositionX, PositionY and Opacity apply to both styles. Width and Height apply only to Rectangular.
- The circular HUD uses an independent, non-interactive radial widget. The ring depletes clockwise from 12 o'clock, replenishes when winding, and uses the existing warning/critical colours. Text and ring thickness scale with diameter.
- ShowTitle, ShowProgressBar and ShowStatus apply to both styles. Circular countdown text remains centred; hiding progress hides the ring but retains the circular background.
- If circular widget construction fails, log the reason and fall back to Rectangular for the session without changing config.ini.
- Existing timer monitoring, warning thresholds, replenishment detection, hotkeys, HUD visibility and world lifecycle remain unchanged. Native timer access remains read-only. No save modifications.
- Configuration changes require a game restart.

## Automated validation

From repository root with Lua 5.4 and Python 3:

    lua tests/test_config.lua
    lua tests/test_hud.lua
    lua tests/test_monitor.lua
    python tests/test_release.py

Expected: 17 configuration, 22 HUD layout/mocked-widget, 27 monitor/hotkey and 6 packaging tests. All 72 passed in the development environment. The release builder also successfully generated the 0.2.0-dev.1 package. Mocked tests do not verify actual Unreal rendering or performance.

## Manual validation

Close game before editing config.ini. Back it up outside the repository. Use standard UE4SS v4.0.0, disable HarpRadialProbe and ensure only one HarpTimer copy is enabled. Build with .\build-release.ps1 and install the packaged development build, or use the updated development source (not both). Verify the version and configuration path in UE4SS.log. Restore the original config between independent cases and restore shipped defaults before committing.

1. Default circular layout: set Style=Circular, Diameter=160 and restart. Activate the harp. Confirm the ring and centred text render below the base power indicator without clipping, mirrored text or input capture.
2. Native countdown: compare displayed time with Ctrl+F10 diagnostics. Verify the ring depletes clockwise from 12 o'clock as time decreases.
3. Replenishment and warnings: wind a partially depleted harp and verify the ring refills. Let the timer cross the configured thresholds (02:00 and 01:00 by default); confirm cyan/yellow/red colours and corresponding warning logs.
4. Expiration and reactivation: let the harp reach zero. Confirm HUD removal, then reactivate and verify a single new widget.
5. Native menu visibility: open and close the PDA and pause menu. Confirm the HUD hides and returns when gameplay resumes. Check native HUD visibility where applicable.
6. World lifecycle: save/reload the established world and switch worlds. Confirm no stale or duplicate widgets.
7. Custom layout: change Diameter (including 120 and a larger value), PositionX, PositionY and Opacity. Verify positioning, scaling, background transparency and text legibility.
8. Optional elements: independently set ShowTitle=false, ShowProgressBar=false and ShowStatus=false. Confirm only the selected element is hidden. With ShowProgressBar=false, the circular background and countdown remain but no ring is visible.
9. Rectangular regression: restore Style=Rectangular or use an existing v0.1.1 config without Style/Diameter. Confirm prior positioning, optional rows, live countdown, colours and menu/expiration lifecycle.
10. Configuration fallback: try an invalid Style and Diameter; verify defaults. Set Enabled=false and confirm the HUD stays absent while native monitoring remains available. Restore the original config.
11. Extended gameplay: play for at least 30 minutes; confirm no new input or performance issues, diagnostics and verbose hotkeys work, and no unexpected Lua/UMG/cleanup errors appear in the log. Restore default config and rerun automated tests.

## Validation results — January 2, 2027

Development build: 0.2.0-dev.1. Game build: 0.2.0.2-142521 (previously observed in Phase 6B screenshots). Standard UE4SS v4.0.0.

- PASS: Circular HUD renders below the base power indicator.
- PASS: Countdown matches native remaining duration.
- PASS: Progress ring depletes clockwise.
- PASS: Winding replenishes the ring.
- PASS: Colours change at configured warning thresholds.
- PASS: HUD disappears upon expiration.
- PASS: HUD hides when PDA and pause menu open.
- PASS: HUD returns when gameplay resumes.
- PASS: Save/reload and world transitions work without duplicate widgets.
- PASS: Custom diameter, position and opacity work.
- PASS: Optional title, ring and status settings work.
- PASS: Rectangular style behaves as in v0.1.1.
- PASS: No unexpected Lua or UMG errors.

UE4SS.log confirms packaged startup with the installed config path, circular widget construction, warning at 02:00, critical at 01:00, expiration, HUD removal and world reset. All 13 reported manual checks passed. Extended gameplay, individual fallback/boundary cases and other detailed checks not explicitly reported above remain to be confirmed before release candidate promotion.

## Default style follow-up — 0.2.0-dev.2

Circular is now the default in the shipped configuration, parser and layout fallback. The original Phase 6C results above apply to 0.2.0-dev.1.

From repository root, rerun the four automated suites: expect 17 configuration, 23 HUD layout/mocked-widget, 27 monitor/hotkey and 6 packaging tests. All 73 passed in the development environment; in-game confirmation of the revised defaults is pending.

1. Fresh installation: verify the unmodified shipped config displays Circular.
2. Legacy config: remove Style and Diameter or restore an older 0.1.1 config; verify Circular with retained position, opacity and other applicable preferences.
3. Missing or invalid config: verify Circular with safe defaults (invalid values fall back individually).
4. Explicit Style=Rectangular: verify the original HUD remains selectable. Widget construction failure fallback remains covered by the mocked tests.
5. Restore the shipped config, verify countdown and menu visibility, and check for Lua/UMG errors.

## Patch contents

- mods/HarpTimer/Scripts/harp_config.lua, hud_layout.lua, hud.lua, harp_version.lua (modified)
- mods/HarpTimer/config.ini (new settings)
- tests/test_config.lua, tests/test_hud.lua, tests/test_release.py (modified)
- tools/build_release.py (development version support)
- README.md, CONFIGURATION.md, CHANGELOG.md, ROADMAP.md (updated)
- tests/phase-6c-test-plan.md (new)

main.lua, harp_status.lua, test_monitor.lua and previous test plans remain unchanged.
