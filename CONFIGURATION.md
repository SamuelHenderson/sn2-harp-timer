# Configuration reference

Edit `HarpTimer/config.ini` with Notepad or another UTF-8 text editor. Restart the game to apply changes. The parser accepts case-insensitive section/key names, surrounding whitespace, UTF-8 BOM and Windows CRLF. Whole-line comments begin with `;` or `#`. Inline comments are not supported. Missing/invalid values fall back to defaults; unknown keys are ignored. Invalid threshold or conflicting keybind pairs reset together. The last duplicate entry wins (an invalid last entry restores the default).

## HUD

| Key | Default | Allowed values / effect |
|---|---|---|
| Enabled | true | true/false; disables all HUD polling and construction, not the native monitor |
| Style | Circular | Rectangular or Circular (case-insensitive) |
| Diameter | 160 | integer 120–800, circular HUD diameter |
| PositionX | 40 | integer 0–8192, horizontal top-left offset |
| PositionY | 300 | integer 0–8192, vertical top-left offset |
| Width | 240 | integer 200–1200, rectangular panel width |
| Height | 112 | integer 112–800, rectangular panel height |
| Opacity | 0.80 | number 0–1, background only |
| ShowTitle | true | true/false |
| ShowProgressBar | true | true/false |
| ShowStatus | true | true/false |

Positions/dimensions are UMG canvas units, not necessarily physical pixels. Rectangular layout scales relative to 240×112; text uses the smaller axis scale. Omitted rows compact that panel. Circular layout scales relative to a diameter of 160 (ring thickness 14 at that size). The countdown stays centered and optional labels retain their positions; hiding the progress bar hides the ring but keeps the circular background. Width/Height do not affect Circular, and Diameter does not affect Rectangular. A missing or invalid Style uses Circular, including in older configuration files. Set Style=Rectangular explicitly to retain the original appearance. If circular widget construction fails, the mod logs the reason and falls back to rectangular for the session without rewriting the INI. The timer always appears when enabled and eligible. Positions are not clamped to your viewport: choose values that fit your screen.

## Warnings

| Key | Default | Allowed values / effect |
|---|---|---|
| WarningSeconds | 120 | integer seconds, 1–600 |
| CriticalSeconds | 60 | integer seconds, 1–600 |

CriticalSeconds must be strictly less than WarningSeconds. Critical is red at or below its threshold, warning yellow at or below its threshold otherwise, normal cyan. Each warning rearms once native remaining time rises strictly above its corresponding threshold. Initial observation already in critical emits the critical event without a separate warning.

## Hotkeys

| Key | Default | Allowed values |
|---|---|---|
| Diagnostics | Ctrl+F10 | Ctrl+F1 through Ctrl+F12, except Ctrl+F8 |
| ToggleVerboseLogging | Ctrl+F11 | same; different from Diagnostics |

Unavailable native key enum values fall back to the default pair before registration. Binding errors are logged separately and do not stop monitoring. Other applications, mods or game controls may still conflict. ToggleVerboseLogging changes only the current session.

## Logging

| Key | Default | Effect |
|---|---|---|
| Verbose | false | Per-displayed-second countdown entries |
| LogVisibilityChanges | false | HUD visibility reason changes |
| LogReplenishment | true | Groups native timer extensions into a summary |

Activation/expiration, warning/critical, HUD construction/removal and errors always remain available in the log. Replenishment summaries normally appear after three quiet one-second polls, and give sampled start/peak values, not exact added seconds. A pending summary can be lost on abrupt shutdown or a native read error. The native timer and rearming are independent of logging.

## Examples

Circular HUD:

    [HUD]
    Style=Circular
    Diameter=160

Countdown only:

    [HUD]
    ShowTitle=false
    ShowProgressBar=false
    ShowStatus=false

Larger, relocated rectangular HUD:

    [HUD]
    Style=Rectangular
    PositionX=400
    PositionY=160
    Width=360
    Height=168
    Opacity=0.5

Custom warnings and keys:

    [Warnings]
    WarningSeconds=180
    CriticalSeconds=90

    [Hotkeys]
    Diagnostics=Ctrl+F6
    ToggleVerboseLogging=Ctrl+F7

Monitoring without HUD:

    [HUD]
    Enabled=false

Merge these values into the corresponding existing sections. Delete or rename the configuration file to revert to built-in defaults, or restore a copy of the shipped file.

## Diagnostics

Default Ctrl+F10 prints native values, effective warning times and registered hotkeys, config path and parsed values, and logging status. If the config file is unreadable or larger than 64 KiB, defaults are used. Files containing NUL bytes (e.g. many UTF-16 files) are rejected.
