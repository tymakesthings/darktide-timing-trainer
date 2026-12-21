<#
.SYNOPSIS
    Installs or links darktide_timing_trainer into Darktide's mods folder and
    registers it in mods/mod_load_order.txt (idempotent, UTF-8 without BOM).

.PARAMETER DarktidePath
    Path to the Darktide game root (contains binaries\, bundle\, mods\).
    If omitted, common Steam library locations are checked automatically.

.PARAMETER Mode
    "Junction" (default) creates a directory junction so `git pull` updates the
    installed mod immediately without re-running this script.
    "Copy" copies the mod files into mods\darktide_timing_trainer.

.EXAMPLE
    powershell -ExecutionPolicy Bypass -File .\tools\setup_windows.ps1
    powershell -ExecutionPolicy Bypass -File .\tools\setup_windows.ps1 -DarktidePath "D:\SteamLibrary\steamapps\common\Warhammer 40,000 DARKTIDE" -Mode Copy
#>
[CmdletBinding()]
param(
    [string]$DarktidePath,
    [ValidateSet("Junction", "Copy")]
    [string]$Mode = "Junction"
)

$ErrorActionPreference = "Stop"

$ModName = "darktide_timing_trainer"
$RepoRoot = (Resolve-Path (Join-Path $PSScriptRoot "..")).Path
$Utf8NoBom = New-Object System.Text.UTF8Encoding($false)

if (-not $DarktidePath) {
    $candidates = @(
        "C:\Program Files (x86)\Steam\steamapps\common\Warhammer 40,000 DARKTIDE",
        "C:\SteamLibrary\steamapps\common\Warhammer 40,000 DARKTIDE",
        "D:\SteamLibrary\steamapps\common\Warhammer 40,000 DARKTIDE",
        "E:\SteamLibrary\steamapps\common\Warhammer 40,000 DARKTIDE"
    )
    $DarktidePath = $candidates | Where-Object { Test-Path $_ -PathType Container } | Select-Object -First 1
}

if (-not $DarktidePath -or -not (Test-Path $DarktidePath -PathType Container)) {
    throw "Darktide folder not found. Re-run with -DarktidePath '<path to Warhammer 40,000 DARKTIDE>'."
}

$ModsDir = Join-Path $DarktidePath "mods"
if (-not (Test-Path $ModsDir -PathType Container)) {
    throw "Mods folder not found at '$ModsDir'. Install Darktide Mod Loader (DML) and DMF first."
}

$TargetDir = Join-Path $ModsDir $ModName
$LoadOrderPath = Join-Path $ModsDir "mod_load_order.txt"

if ($Mode -eq "Junction") {
    if (Test-Path $TargetDir) {
        $item = Get-Item $TargetDir -Force
        if ($item.Attributes -band [IO.FileAttributes]::ReparsePoint) {
            $existingTarget = ($item.Target | Select-Object -First 1)
            if ($existingTarget -and ((Resolve-Path $existingTarget).Path -ne $RepoRoot)) {
                throw "Junction '$TargetDir' points to '$existingTarget' instead of '$RepoRoot'. Remove it first."
            }
            Write-Host "Junction already exists: $TargetDir -> $RepoRoot"
        } else {
            throw "Target '$TargetDir' already exists and is not a junction. Remove it or re-run with -Mode Copy."
        }
    } else {
        New-Item -ItemType Junction -Path $TargetDir -Target $RepoRoot | Out-Null
        Write-Host "Created junction: $TargetDir -> $RepoRoot"
    }
} else {
    New-Item -ItemType Directory -Path $TargetDir -Force | Out-Null
    foreach ($subdir in @("scripts", "spike")) {
        $destSub = Join-Path $TargetDir $subdir
        if (Test-Path $destSub -PathType Container) {
            Remove-Item -Path $destSub -Recurse -Force
        }
        Copy-Item -Path (Join-Path $RepoRoot $subdir) -Destination $TargetDir -Recurse -Force
    }
    Copy-Item -Path (Join-Path $RepoRoot "darktide_timing_trainer.mod") -Destination $TargetDir -Force
    Write-Host "Copied mod files to: $TargetDir"
}

# Register in mod_load_order.txt without BOM, duplicates, or missing trailing newline.
if (-not (Test-Path $LoadOrderPath -PathType Leaf)) {
    [System.IO.File]::WriteAllText($LoadOrderPath, "$ModName`r`n", $Utf8NoBom)
    Write-Host "Created $LoadOrderPath with $ModName"
} else {
    $raw = [System.IO.File]::ReadAllText($LoadOrderPath)
    $lines = $raw -split "\r?\n" | ForEach-Object { $_.Trim() }
    if ($lines -contains $ModName) {
        Write-Host "$ModName already listed in $LoadOrderPath"
    } else {
        $prefix = if ($raw.Length -gt 0 -and -not $raw.EndsWith("`n")) { "`r`n" } else { "" }
        [System.IO.File]::AppendAllText($LoadOrderPath, "$prefix$ModName`r`n", $Utf8NoBom)
        Write-Host "Added $ModName to $LoadOrderPath"
    }
}

Write-Host ""
Write-Host "Setup complete. Next steps:"
Write-Host "  1. Enable Developer Mode in Darktide Mod Framework (F4 -> Mod Options -> DMF)."
Write-Host "  2. Launch Darktide and enter the Psykhanium (Meat Grinder)."
Write-Host "  3. Run in chat: /dtt spike"
Write-Host "  4. Follow WINDOWS_TESTING.md for SPK-1..4 and W-NEG/W-P1 checks."
