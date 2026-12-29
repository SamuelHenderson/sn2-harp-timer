# Phase 5E — Release candidate validation

## Build

The runtime version is set in mods/HarpTimer/Scripts/harp_version.lua. This candidate uses 0.1.0-rc.1; do not tag 0.1.0 yet. From repository root with Python 3.8+ and Lua 5.4:

    .\build-release.ps1

If local script policy prevents execution, run the equivalent without changing machine policy:

    python .\tools\build_release.py

The package and .sha256 are written to the Releases directory beside the repo. Use -OutputDir (PowerShell) or --output-dir (Python) to choose a different directory. Existing versioned artifacts are never overwritten. The script runs all 58 Lua tests and 6 packaging tests first; any failure prevents packaging. The archive is an explicit allowlist; it excludes UE4SS, mods.txt, enabled.txt, tests, developer tools, logs, dumps and saves. The PowerShell wrapper has not been executed on Windows in the development environment.

## Clean installation (do not modify saves)

1. Close game. Verify a current gameplay backup and preserve your existing UE4SS configuration and mods list.
2. Temporarily move the development HarpTimer folder outside all configured Mods search paths (or remove its custom ModsFolderPaths entry temporarily, preserving the original setting). Keep the Git repository intact. Do not rely on duplicate-name resolution. Ensure no old HarpTimer folder exists in the installed Mods directory; move it aside if present.
3. Verify the ZIP SHA256 using Get-FileHash. Inspect the archive contents. Extract HarpTimer directly under Win64/ue4ss/Mods. Ensure Scripts/main.lua is exactly one level below HarpTimer.
4. Back up the controlling mods.txt. Add/update only HarpTimer : 1. Do not overwrite other lines. If controlling mod list is customized, use that list. 
5. Launch, verify a single startup log at 0.1.0-rc.1 and config source/path under installed Mods (not repo). HUD should be absent at menu.
6. Load your established world. Verify default display, native timer, menu visibility, winding, expiry/reactivation and diagnostics. Test custom config and invalid/missing config fallback with a restart, then restore default.
7. Extended play (30+ minutes) and save/reload; inventory/base/vehicles intact. No actual Lua/UMG errors in filtered log. A normal game save can legitimately change hashes; do not expect a gameplay save hash to stay identical after saving.
8. Close game. Remove HarpTimer entry or set to 0 and remove the installed HarpTimer folder only. Launch and verify normal game/other mods, no HarpTimer startup message. Restore development setup/config afterward if desired.

## Promotion gate

Record results (including exact game build and UE4SS build) before release. Verify MIT copyright name, screenshots, and Nexus listing draft. When approved, set harp_version.lua to 0.1.0 and update changelog to remove RC wording; rerun packaging, confirm archive matches that version, do a brief smoke test of final artifact, then commit and tag. Multiplayer and other game builds are unverified. No public upload or tag is performed by build script.
