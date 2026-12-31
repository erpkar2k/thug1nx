# Builds switch_sd\switch\thug1nx\ beside the repo: thug1nx.nro, the default settings, the licenses and an empty game\
# folder for the player's own files. Nothing of the game goes in: the player copies those.
# package_switch.ps1
$ErrorActionPreference = 'Stop'
$root = Split-Path $PSScriptRoot -Parent
$out = Join-Path $root 'switch_sd\switch\thug1nx'
$nro = Join-Path $root 'build-switch\thug2.nro'  # the CMake target kept its THUG2 name
if (-not (Test-Path $nro)) { throw "No ${nro}: build it first (switch/build.sh)" }
Remove-Item -Recurse -Force (Join-Path $root 'switch_sd') -ErrorAction SilentlyContinue
New-Item -ItemType Directory -Force (Join-Path $out 'game') | Out-Null
Copy-Item $nro (Join-Path $out 'thug1nx.nro')
Copy-Item (Join-Path $root 'switch\thug1nx-settings.toml') $out
Set-Content (Join-Path $out 'game\PUT-THE-GAME-HERE.txt') -Encoding utf8 -Value @'
Copy the files of your own Tony Hawk's Underground disc (original Xbox, title ID 4156002D) here:
default.xbe with all its folders (data\...), or an .iso image of the disc.
'@
foreach ($f in 'LICENSE', 'THIRD_PARTY.txt') {
    $p = Join-Path $root $f
    if (Test-Path $p) { Copy-Item $p $out }
}
Get-ChildItem -Recurse $out | Select-Object FullName, Length
