# Installs THUG1NX on an SD card (or into any folder): the NRO you built, the settings and your own game files.
#   install.cmd                                        asks for the card and the game
#   install_switch.ps1 -Target E:\ -Game D:\thug1      no questions
#   install_switch.ps1 -Target E:\ -SkipGame           updates the program only
# -Target: the card's root (or a folder standing in for it). -Game: a folder with default.xbe and data\, or an .iso.
# Saves (hdd\) are never touched, and settings already on the card are kept. The NRO holds code translated from the
# game's executable, so it is not part of this repository: build it first (README.md).
param(
    [string]$Target,
    [string]$Game,
    [string]$Nro,
    [switch]$SkipGame
)
$ErrorActionPreference = 'Stop'
$titleId = [uint32]0x4156002D

function Stop-Install([string]$message) {
    Write-Host "`nNot installed: $message" -ForegroundColor Red
    exit 1
}

function Select-Folder([string]$text) {
    Add-Type -AssemblyName System.Windows.Forms
    $dialog = New-Object System.Windows.Forms.FolderBrowserDialog
    $dialog.Description = $text
    if ($dialog.ShowDialog() -eq [System.Windows.Forms.DialogResult]::OK) { return $dialog.SelectedPath }
    return ''
}

# title ID in the XBE's certificate, 0 when it is not an XBE
function Get-XbeTitleId([string]$path) {
    $stream = [IO.File]::OpenRead($path)
    try {
        $head = New-Object byte[] 4096
        $read = $stream.Read($head, 0, $head.Length)
        if ($read -lt 0x178 -or [Text.Encoding]::ASCII.GetString($head, 0, 4) -ne 'XBEH') { return [uint32]0 }
        $cert = [int64][BitConverter]::ToUInt32($head, 0x118) - [int64][BitConverter]::ToUInt32($head, 0x104)
        if ($cert -lt 0 -or $cert + 12 -gt $read) { return [uint32]0 }
        return [BitConverter]::ToUInt32($head, [int]$cert + 8)
    } finally { $stream.Dispose() }
}

# an Xbox file system: its volume descriptor is 64 KB into the game partition, which starts the image or, in a dump of
# the whole disc, follows the video partition
function Test-XboxImage([string]$path) {
    $stream = [IO.File]::OpenRead($path)
    try {
        $magic = New-Object byte[] 20
        foreach ($start in 0L, 0x18300000L) {
            if ($stream.Length -lt $start + 0x10014) { continue }
            [void]$stream.Seek($start + 0x10000, [IO.SeekOrigin]::Begin)
            [void]$stream.Read($magic, 0, 20)
            if ([Text.Encoding]::ASCII.GetString($magic) -eq 'MICROSOFT*XBOX*MEDIA') { return $true }
        }
        return $false
    } finally { $stream.Dispose() }
}

# the program
$root = Split-Path $PSScriptRoot -Parent
if (-not $Nro) {
    $Nro = @((Join-Path $PSScriptRoot 'thug1nx.nro'), (Join-Path $root 'thug1nx.nro'), (Join-Path $root 'build-switch\thug2.nro')) |
        Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
}
if (-not $Nro -or -not (Test-Path -LiteralPath $Nro -PathType Leaf)) { Stop-Install 'there is no NRO yet. Build it first (README.md, Building).' }
$settings = @((Join-Path $PSScriptRoot 'thug1nx-settings.toml'), (Join-Path $root 'switch\thug1nx-settings.toml')) |
    Where-Object { Test-Path -LiteralPath $_ -PathType Leaf } | Select-Object -First 1
if (-not $settings) { Stop-Install 'thug1nx-settings.toml is missing beside the installer.' }

# the card
if (-not $Target) {
    $cards = @(Get-CimInstance Win32_LogicalDisk | Where-Object {
        $_.DeviceID -ne $env:SystemDrive -and $_.Size -and
        ((Test-Path "$($_.DeviceID)\atmosphere") -or (Test-Path "$($_.DeviceID)\Nintendo")) })
    if ($cards.Count -eq 1) {
        $answer = Read-Host "Switch SD card found at $($cards[0].DeviceID)\ - install there? (y/n)"
        if ($answer -match '^\s*y') { $Target = "$($cards[0].DeviceID)\" }
    }
    if (-not $Target) { $Target = Select-Folder 'Pick the root of the Switch SD card' }
}
if (-not $Target) { Stop-Install 'no SD card was picked.' }
if (-not (Test-Path -LiteralPath $Target -PathType Container)) { Stop-Install "$Target does not exist." }

# the game
$out = Join-Path $Target 'switch\thug1nx'
$gameOut = Join-Path $out 'game'
$gameIsImage = $false
if (-not $SkipGame) {
    if (-not $Game -and (Test-Path -LiteralPath (Join-Path $gameOut 'default.xbe'))) {
        Write-Host 'The game files are already on the card: they stay as they are.'
        $SkipGame = $true
    } elseif (-not $Game) {
        $Game = Select-Folder "Pick the folder with your Tony Hawk's Underground files (default.xbe and data, or an .iso)"
    }
}
$gameBytes = 0
if (-not $SkipGame) {
    if (-not $Game) { Stop-Install 'no game folder was picked.' }
    if (-not (Test-Path -LiteralPath $Game)) { Stop-Install "$Game does not exist." }
    if ((Test-Path -LiteralPath $Game -PathType Container) -and -not (Test-Path -LiteralPath (Join-Path $Game 'default.xbe'))) {
        $images = @(Get-ChildItem -LiteralPath $Game -File | Where-Object { $_.Extension -eq '.iso' })
        if ($images.Count -ne 1) { Stop-Install "$Game has no default.xbe, and $($images.Count) .iso files instead of one." }
        $Game = $images[0].FullName
    }
    if (Test-Path -LiteralPath $Game -PathType Leaf) {
        if (-not (Test-XboxImage $Game)) { Stop-Install "$Game is not an original Xbox disc image." }
        $gameIsImage = $true
        $gameBytes = (Get-Item -LiteralPath $Game).Length
    } else {
        $title = Get-XbeTitleId (Join-Path $Game 'default.xbe')
        if ($title -ne $titleId) {
            Stop-Install ("this default.xbe has title ID {0:X8}; Tony Hawk's Underground (USA) is {1:X8}." -f $title, $titleId)
        }
        if (-not (Test-Path -LiteralPath (Join-Path $Game 'data') -PathType Container)) { Stop-Install "$Game has no data folder." }
        $gameBytes = (Get-ChildItem -LiteralPath (Join-Path $Game 'data') -Recurse -File | Measure-Object Length -Sum).Sum
        $gameBytes += (Get-Item -LiteralPath (Join-Path $Game 'default.xbe')).Length
    }
}

$drive = New-Object IO.DriveInfo ([IO.Path]::GetPathRoot((Resolve-Path -LiteralPath $Target).ProviderPath))
if ($gameIsImage -and $drive.DriveFormat -eq 'FAT32' -and $gameBytes -ge 4GB) {
    Stop-Install 'the image is over 4 GB, too large for a FAT32 card. Use the extracted files instead.'
}
# files already on the card are counted again: an update may ask for more room than it uses
$need = $gameBytes + (Get-Item -LiteralPath $Nro).Length + 64MB
if ($drive.AvailableFreeSpace -lt $need) {
    Stop-Install ('{0:N1} GB are needed, {1:N1} GB are free on {2}' -f ($need / 1GB), ($drive.AvailableFreeSpace / 1GB), $drive.Name)
}

# copy
New-Item -ItemType Directory -Force $gameOut | Out-Null
$nroOut = Join-Path $out 'thug1nx.nro'
if (Test-Path -LiteralPath $nroOut) { Copy-Item -LiteralPath $nroOut (Join-Path $out 'thug1nx.nro.bak') -Force }
Copy-Item -LiteralPath $Nro $nroOut -Force
if ((Get-FileHash -LiteralPath $Nro).Hash -ne (Get-FileHash -LiteralPath $nroOut).Hash) { Stop-Install 'the NRO on the card differs from the one copied. Check the card.' }
$settingsOut = Join-Path $out 'thug1nx-settings.toml'
if (Test-Path -LiteralPath $settingsOut) { Write-Host 'Your settings on the card were kept.' } else { Copy-Item -LiteralPath $settings $settingsOut }
if (-not $SkipGame) {
    Write-Host ('Copying the game ({0:N1} GB)...' -f ($gameBytes / 1GB))
    if ($gameIsImage) {
        Copy-Item -LiteralPath $Game $gameOut -Force
        $copied = Join-Path $gameOut (Split-Path $Game -Leaf)
        if ((Get-Item -LiteralPath $copied).Length -ne $gameBytes) { Stop-Install 'the image was not copied whole.' }
    } else {
        Copy-Item -LiteralPath (Join-Path $Game 'default.xbe') $gameOut -Force
        & "$env:SystemRoot\System32\robocopy.exe" (Join-Path $Game 'data').TrimEnd('\') (Join-Path $gameOut 'data') /E /FFT /R:2 /W:2 /NFL /NDL /NJH /NJS /NP | Out-Null
        if ($LASTEXITCODE -ge 8) { Stop-Install "robocopy could not copy the data folder (code $LASTEXITCODE)." }
    }
}
Write-Host "`nInstalled in $out" -ForegroundColor Green
Write-Host 'On the Switch, hold R while starting any installed game, then pick thug1nx in the homebrew menu.'
exit 0
