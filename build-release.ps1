[CmdletBinding()]
param(
    [string]$OutputDir = (Join-Path (Split-Path -Parent $PSScriptRoot) "Releases"),
    [string]$Lua = "lua"
)

$ErrorActionPreference = "Stop"
# Python 3 is used only as a portable, standard-library release builder.
# Run the validated Lua suites and packaging tests before making an archive.
$builder = Join-Path $PSScriptRoot "tools\build_release.py"
& python $builder --lua $Lua --output-dir $OutputDir
if ($LASTEXITCODE -ne 0) {
    throw "Release build failed (exit $LASTEXITCODE)."
}
