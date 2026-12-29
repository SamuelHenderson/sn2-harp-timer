# Configuration reference

Edit `HarpTimer/config.ini` with Notepad or another UTF-8 text editor. Restart the game to apply changes. The parser accepts case-insensitive section/key names, surrounding whitespace, UTF-8 BOM and Windows CRLF. Whole-line comments begin with `;` or `#`. Inline comments are not supported. Missing/invalid values fall back to defaults; unknown keys are ignored. Invalid threshold or conflicting keybind pairs reset together. The last duplicate entry wins (an invalid last entry restores the default).

## HUD

| Key | Default | Allowed values / effect |
|---|---|---|
| Enabled | true | true/false; disables all HUD polling and construction, not the native monitor |
| PositionX | 40 | integer 0–8192, horizontal top-left offset |
| PositionY | 100 | integer 0–8192, vertical top-left offset |
| Width | 240 | integer 200–1200, full panel width |
| Height | 112 | integer 112–800, full panel height |
| Opacity | 0.80 | number 0–1, background only |
| ShowTitle | true | true/false |
| ShowProgressBar | true | true/false |
| ShowStatus | true | true/false |

Positions/dimensions are UMG canvas units, not necessarily physical pixels. Layout scales relative to 240×112; text uses the smaller axis scale. Omitted rows compact the panel. The timer always appears when enabled and eligible. Positions are not clamped to your viewport: choose values that fit your screen.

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

Countdown only:

    [HUD]
    ShowTitle=false
    ShowProgressBar=false
    ShowStatus=false

Larger, relocated HUD:

    [HUD]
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
