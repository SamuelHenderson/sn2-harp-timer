# Changelog

## 0.1.0-rc.1

Initial public release candidate:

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