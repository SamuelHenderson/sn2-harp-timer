# Phase 5D — Replenishment and logging

## Behaviour
- A newly observed active harp is logged once per observed active session/world. Changes in the expiration timestamp no longer reset activation/warning state.
- Replenishment uses native end-timestamp increases greater than 0.25 seconds (or a visible remaining-time increase greater than 0.25 seconds while native tuning is true).
- Consecutive extensions are grouped. A summary is emitted after three scheduled polls without another extension and without native tuning, normally about three seconds after winding stops. Diagnostic polls cannot accelerate this debounce. The displayed values are the previous sampled remaining time and highest observed time, not a measurement of exact seconds wound.
- A confirmed expiration/world exit flushes pending summaries. A monitoring error discards the uncertain partial event. Abrupt process exit before a summary may lose the log entry. The summary is best effort, not a record of every physical interaction.
- Warning and critical flags reset independently only when remaining time goes above the respective threshold. Winding while still below the threshold never rearms it. A direct jump to critical retains the earlier behaviour of issuing the critical warning without a separate warning message.
- LogVisibilityChanges suppresses only Visibility: lines. HUD creation/removal, warning/error and lifecycle logging are unchanged. LogReplenishment suppresses only the replenishment summary and its bookkeeping; warning state remains independent.
- Config changes require restart. Native monitoring/UMG remain read-only.

## Automated validation
From repository root, with Lua 5.4:

    lua tests/test_config.lua
    lua tests/test_hud.lua
    lua tests/test_monitor.lua

Expected: 16 configuration, 15 HUD layout/mocked-widget, 27 monitor/hotkey tests. All 58 passed with standalone Lua 5.4; actual game timestamps, tuning semantics and UMG still require in-game validation.

## Manual testing
Close the game before editing the INI. Back up config outside the repository, restore defaults afterward.

A. Default logging and full refill:
- Default Logging: Verbose=false, LogVisibilityChanges=false, LogReplenishment=true.
- Load an established world with active harp, get to harp, open/close PDA and pause. HUD visibility works with no Visibility: lines; no COUNTDOWN lines unless toggled.
- While harp remains active, wind it back up from a partially depleted timer all the way to 10:00. Stop winding, wait at least 3 normal polling seconds (if native tuning remains active, allow extra time).
- Expect a single REPLENISHED summary for uninterrupted winding, no new ACTIVE while already active, HUD remains synced. Ctrl+F10 reports Replenishment pending before/after the summary.

B. Warning rearming (quick test):
- Set WarningSeconds=570, CriticalSeconds=540; restart and fully wind harp above both thresholds.
- Let time cross 09:30 and 09:00. Each warning logs once.
- Starting below 09:00, top up modestly but remain at/below 09:00. No repeated critical warning.
- Replenish into the yellow band (above 09:00 but at/below 09:30). Let timer fall to 09:00. Critical logs again; warning does not.
- Replenish above 09:30 to cyan. Let timer cross both thresholds again. Both warnings should log again.
- Exact partial-refill timing can be tricky with the native winding mechanic; use diagnostics and observed HUD colours. If necessary, use default thresholds 120/60 and wait longer or treat a missed manual case as not tested.

C. Log toggles:
- LogVisibilityChanges=true, LogReplenishment=false. Restart.
- PDA/pause transitions now appear in log, without repeated entries while a menu remains unchanged.
- Refill an active harp. No REPLENISHED lines, but time/bar/colour update and warning rearming still work. Ctrl+F11 still toggles verbose output.

D. Lifecycle:
- Using default thresholds or a suitable save, let harp fully expire and reactivate; see one EXPIRED, HUD hidden, then one new ACTIVE.
- Return to menu and reload established or new world. No stale replenishment state, no duplicate widgets, no new-world HUD spoilers.
- Check actual Lua/UMG errors. Restore default config and rerun all automated tests.

## Patch
main.lua, hud.lua, config.ini, tests/test_hud.lua, tests/test_monitor.lua, tests/phase-5d-test-plan.md.
No changes to harp_config.lua, harp_status.lua, hud_layout.lua, test_config.lua or previous test plans.
