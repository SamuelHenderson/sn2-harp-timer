# Changelog

## 0.2.0-dev.2 (development)

### Changed

- Circular HUD is now the default for new and existing installations, including
  missing or invalid Style settings. Set Style=Rectangular to retain the
  original appearance. Circular construction failure still falls back to
  Rectangular for the session.
- All other configuration values retain their existing defaults.

## 0.2.0-dev.1 (development)

### Added

- Optional circular countdown HUD with clockwise depletion, configurable diameter
  and independently owned radial widget. Existing rectangular configurations remain
  unchanged by default.
- Circular widget construction fallback to the rectangular HUD for the session.
- Configuration and mock HUD regression coverage. Integrated in-game validation
  is pending.

## 0.1.1

### Fixed

- Adjusted the default HUD vertical position from 100 to 300
  to avoid overlapping the native base power indicator.

## 0.1.0

Initial public release:

- Native active harp countdown, progress, status and severity colors.
- Native HUD/menu visibility and world lifecycle handling.
- External INI file with 16 settings, validation and safe fallbacks.
- Configurable HUD layout, warning thresholds and hotkeys.
- Replenishment aggregation, independent warning rearming and configurable logging.
- Documentation, MIT license and allowlisted reproducible release builder.

### Validation

- All 64 automated tests passed (58 Lua tests and 6 release packaging tests).
- Packaged installation, configuration, gameplay, save/reload, world transitions and uninstallation successfully validated.
- Compatibility validated with both the standard and developer distributions of UE4SS v4.0.0 (Git SHA 30afe5ff).
- Extended gameplay testing completed successfully with the standard UE4SS distribution.

Multiplayer remains unverified.