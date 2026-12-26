# Build DarkDelve MEGA65: generate data, assemble, and make the disk build\darkdelve_m65.d81.
# Usage:  .\build.ps1          (build)
#         .\build.ps1 -Run     (build and start in the emulator)
#         .\build.ps1 -Level 12 -Run  (to try a level: a new game starts there
#                              with a strong party; build\darkdelve_m65_level.d81)
# A rebuild makes a new disk, without the saved game of the old one.
# 64tass.exe and xmega65.exe are looked for in the PATH; or say where they are with
# -Tass C:\path\64tass.exe and -Emulator C:\path\xmega65.exe
param([switch]$Run, [ValidateRange(0, 12)][int]$Level = 0, [string]$Emulator = 'xmega65.exe', [string]$Tass = '64tass.exe')
$ErrorActionPreference = 'Stop'
$root   = $PSScriptRoot
$asm    = (Get-Command $Tass -ErrorAction SilentlyContinue).Source
if (-not $asm) { throw "64tass not found ($Tass): put it in the PATH or use -Tass C:\path\64tass.exe" }
if ($Run) {
    $found = (Get-Command $Emulator -ErrorAction SilentlyContinue).Source
    if (-not $found) { throw "emulator not found ($Emulator): put it in the PATH or use -Emulator C:\path\xmega65.exe" }
    $Emulator = $found
}
$python = (Get-Command python -ErrorAction SilentlyContinue).Source
if (-not $python -or $python -like '*WindowsApps*') {
    $python = Join-Path $env:LOCALAPPDATA 'Python\bin\python.exe'
}
function Invoke-Tool($name) {
    & $python (Join-Path $root "tools\$name") @args
    if ($LASTEXITCODE) { throw "$name failed" }
}
$gen = Join-Path $root 'gen'
$build = Join-Path $root 'build'
New-Item -ItemType Directory -Force $gen, $build | Out-Null
$env:DD_LEVEL = $Level
try { Invoke-Tool 'build_data.py' $gen } finally { $env:DD_LEVEL = $null }
Invoke-Tool 'build_music.py'
Invoke-Tool 'build_font.py' $gen
Invoke-Tool 'build_splash.py'
Invoke-Tool 'split_geom.py'
Invoke-Tool 'build_art.py'
Invoke-Tool 'build_m65.py'
$name = if ($Level) { 'darkdelve_m65_level' } else { 'darkdelve_m65' }
& $asm -q -C -B -D 'TEST=0' -D "TRYLEVEL=$Level" --vice-labels -l (Join-Path $build "$name.lbl") `
    -L (Join-Path $build "$name.lst") -o (Join-Path $build "$name.prg") (Join-Path $root 'src\main.asm')
if ($LASTEXITCODE) { throw 'assembly failed' }
$disk = Join-Path $build "$name.d81"
$env:DD_PROG = $name
$env:TASS64 = $asm
try { Invoke-Tool 'make_d81.py' $disk } finally { $env:DD_PROG = $null; $env:TASS64 = $null }
if ($Run) { & $Emulator -besure -8 $disk -autoload }
