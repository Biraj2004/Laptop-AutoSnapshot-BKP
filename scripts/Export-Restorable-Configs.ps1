<#
.SYNOPSIS
    Exports clean, sanitized, ready-to-restore configuration files (ZERO secrets).
.DESCRIPTION
    Copies safe user configs (VS Code/Cursor/Windsurf profiles, Windows Terminal,
    PowerShell profile, Starship, .wslconfig, sanitized .gitconfig, PowerToys,
    ShareX non-uploader configs, OBS non-stream-key configs, RTSS profiles,
    and Windows UI/mouse/keyboard tweaks JSON) into <OutDir>\restorable-configs\.
#>

[CmdletBinding()]
param(
    [string]$OutDir = "",
    [string]$ConfigPath = "",
    [switch]$IncludeBookmarks
)

$ErrorActionPreference = "Continue"

$scriptRoot = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $scriptRoot "Common-Helpers.ps1")

$repoRoot = Get-RepoRoot -ScriptDir $scriptRoot
$config = Get-SnapshotConfig -RepoRoot $repoRoot -CustomConfigPath $ConfigPath
$secretPattern = $config.secretKeyRegex

if (-not $OutDir) {
    $OutDir = Join-Path (Join-Path $repoRoot $config.outputRoot) ("$env:COMPUTERNAME-" + (Get-Date -Format "yyyy-MM-dd"))
}

$destRoot = Join-Path $OutDir "restorable-configs"
New-Item -ItemType Directory -Path $destRoot -Force | Out-Null

function Copy-SanitizedTextFile {
    param(
        [string]$SourcePath,
        [string]$DestPath,
        [string]$ExtraSkipRegex = ''
    )
    if (-not (Test-Path -LiteralPath $SourcePath)) { return $false }
    $lines = Get-RedactedLines -Path $SourcePath -SecretRegex $secretPattern -ExtraSkipRegex $ExtraSkipRegex
    Save-Utf8NoBomText -Path $DestPath -Content ($lines -join "`r`n")
    return $true
}

Write-Host "[Restorable 1/6] Exporting Editor Profiles (VS Code / Cursor / Windsurf)..."
$editors = @(
    @{ Name = "vscode"; Cmd = "code"; UserDir = "$env:APPDATA\Code\User" },
    @{ Name = "cursor"; Cmd = "cursor"; UserDir = "$env:APPDATA\Cursor\User" },
    @{ Name = "windsurf"; Cmd = "windsurf"; UserDir = "$env:APPDATA\Windsurf\User" }
)
foreach ($ed in $editors) {
    $hasDir = Test-Path -LiteralPath $ed.UserDir
    $hasCmd = Test-CommandExists $ed.Cmd
    if (-not $hasDir -and -not $hasCmd) { continue }

    $edOut = Join-Path $destRoot "$($ed.Name)-profile"
    New-Item -ItemType Directory -Path $edOut -Force | Out-Null

    foreach ($jf in @("settings.json", "keybindings.json")) {
        $src = Join-Path $ed.UserDir $jf
        if (Test-Path -LiteralPath $src) {
            [void](Copy-SanitizedTextFile -SourcePath $src -DestPath (Join-Path $edOut $jf))
        }
    }
    $snipSrc = Join-Path $ed.UserDir "snippets"
    if (Test-Path -LiteralPath $snipSrc) {
        $snipDest = Join-Path $edOut "snippets"
        New-Item -ItemType Directory -Path $snipDest -Force | Out-Null
        Copy-Item -Path (Join-Path $snipSrc "*") -Destination $snipDest -Recurse -Force -ErrorAction SilentlyContinue
    }
    if ($hasCmd) {
        $exts = & $ed.Cmd --list-extensions 2>$null | Where-Object { $_ -and $_.Trim() -ne "" } | Sort-Object
        if ($exts) {
            Save-Utf8NoBomText -Path (Join-Path $edOut "$($ed.Name)-extensions.txt") -Content ($exts -join "`r`n")
            $installLines = @("# Run on a new laptop after installing $($ed.Name) to restore all $($exts.Count) extensions")
            foreach ($x in $exts) {
                $installLines += "$($ed.Cmd) --install-extension $x"
            }
            Save-Utf8NoBomText -Path (Join-Path $edOut "Install-$($ed.Name)-Extensions.ps1") -Content ($installLines -join "`r`n")
        }
    }
}

Write-Host "[Restorable 2/6] Exporting Windows Terminal, PowerShell, Starship, WSL & Git..."
# Windows Terminal
$wtCandidates = @(
    "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json",
    "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json",
    "$env:LOCALAPPDATA\Microsoft\Windows Terminal\settings.json"
)
foreach ($wt in $wtCandidates) {
    if (Test-Path -LiteralPath $wt) {
        $wtOut = Join-Path $destRoot "windows-terminal"
        New-Item -ItemType Directory -Path $wtOut -Force | Out-Null
        Copy-Item -LiteralPath $wt -Destination (Join-Path $wtOut "settings.json") -Force -ErrorAction SilentlyContinue
        break
    }
}

# PowerShell Profiles
$ps5 = "$env:USERPROFILE\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1"
$ps7 = "$env:USERPROFILE\Documents\PowerShell\Microsoft.PowerShell_profile.ps1"
foreach ($item in @(
    @{ Name = "ps5-profile.ps1"; Path = $ps5 },
    @{ Name = "ps7-profile.ps1"; Path = $ps7 }
)) {
    if (Test-Path -LiteralPath $item.Path) {
        $psOut = Join-Path $destRoot "powershell-profile"
        New-Item -ItemType Directory -Path $psOut -Force | Out-Null
        [void](Copy-SanitizedTextFile -SourcePath $item.Path -DestPath (Join-Path $psOut $item.Name))
    }
}

# Starship & WSL
if (Test-Path -LiteralPath "$env:USERPROFILE\.config\starship.toml") {
    $stOut = Join-Path $destRoot "starship"
    New-Item -ItemType Directory -Path $stOut -Force | Out-Null
    Copy-Item -LiteralPath "$env:USERPROFILE\.config\starship.toml" -Destination (Join-Path $stOut "starship.toml") -Force
}
if (Test-Path -LiteralPath "$env:USERPROFILE\.wslconfig") {
    $wslOut = Join-Path $destRoot "wsl"
    New-Item -ItemType Directory -Path $wslOut -Force | Out-Null
    Copy-Item -LiteralPath "$env:USERPROFILE\.wslconfig" -Destination (Join-Path $wslOut ".wslconfig") -Force
}

# Git config (sanitized)
if (Test-Path -LiteralPath "$env:USERPROFILE\.gitconfig") {
    $gitOut = Join-Path $destRoot "git"
    New-Item -ItemType Directory -Path $gitOut -Force | Out-Null
    [void](Copy-SanitizedTextFile -SourcePath "$env:USERPROFILE\.gitconfig" -DestPath (Join-Path $gitOut "gitconfig.sanitized") -ExtraSkipRegex '(?i)(helper\s*=|credential|signingkey|token|password)')
    if (Test-Path -LiteralPath "$env:USERPROFILE\.gitignore_global") {
        Copy-Item -LiteralPath "$env:USERPROFILE\.gitignore_global" -Destination (Join-Path $gitOut ".gitignore_global") -Force
    }
}

Write-Host "[Restorable 3/6] Exporting Structured Windows Tweaks JSON..."
$tweaksOut = Join-Path $destRoot "windows-tweaks"
New-Item -ItemType Directory -Path $tweaksOut -Force | Out-Null

$tweakSpec = [ordered]@{
    capturedAt = (Get-Date -Format "o")
    computer   = $env:COMPUTERNAME
    registry   = @()
}

$regTargets = @(
    @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize"; Names = @("AppsUseLightTheme", "SystemUsesLightTheme", "EnableTransparency", "ColorPrevalence") },
    @{ Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced"; Names = @("Hidden", "HideFileExt", "ShowSuperHidden", "LaunchTo", "TaskbarAl", "TaskbarDa", "TaskbarMn") },
    @{ Path = "HKCU:\Control Panel\Mouse"; Names = @("MouseSensitivity", "MouseSpeed", "MouseThreshold1", "MouseThreshold2") },
    @{ Path = "HKCU:\Control Panel\Keyboard"; Names = @("KeyboardDelay", "KeyboardSpeed") }
)
foreach ($rt in $regTargets) {
    if (Test-Path $rt.Path) {
        $props = Get-ItemProperty $rt.Path -ErrorAction SilentlyContinue
        foreach ($n in $rt.Names) {
            if ($null -ne $props.$n) {
                $tweakSpec.registry += [ordered]@{
                    path  = $rt.Path
                    name  = $n
                    value = $props.$n
                }
            }
        }
    }
}
Save-Utf8NoBomText -Path (Join-Path $tweaksOut "windows-tweaks.json") -Content ($tweakSpec | ConvertTo-Json -Depth 4)

Write-Host "[Restorable 4/6] Exporting Sanitized App Configs (PowerToys, ShareX, OBS, qBit, RTSS)..."
$appOut = Join-Path $destRoot "app-configs"

# PowerToys
$ptRoot = "$env:LOCALAPPDATA\Microsoft\PowerToys"
if (Test-Path -LiteralPath $ptRoot) {
    $ptOut = Join-Path $appOut "PowerToys"
    foreach ($rel in @("settings.json", "FancyZones\settings.json", "FancyZones\applied-layouts.json", "Keyboard Manager\settings.json", "Keyboard Manager\default.json")) {
        $src = Join-Path $ptRoot $rel
        if (Test-Path -LiteralPath $src) {
            [void](Copy-SanitizedTextFile -SourcePath $src -DestPath (Join-Path $ptOut $rel))
        }
    }
}

# ShareX (excluding UploadersConfig.json)
$sxDir = "$env:USERPROFILE\Documents\ShareX"
$sxOut = Join-Path $appOut "ShareX"
New-Item -ItemType Directory -Path $sxOut -Force | Out-Null
$sxExported = $false
if (Test-Path -LiteralPath $sxDir) {
    $pp = Join-Path $sxDir "PersonalPath.cfg"
    $actualSx = $sxDir
    if (Test-Path -LiteralPath $pp) {
        $expanded = [Environment]::ExpandEnvironmentVariables((Get-Content -LiteralPath $pp -Raw -ErrorAction SilentlyContinue).Trim())
        if (Test-Path -LiteralPath $expanded) { $actualSx = $expanded }
    }
    foreach ($sf in @("ApplicationConfig.json", "HotkeysConfig.json")) {
        $src = Join-Path $actualSx $sf
        if (Test-Path -LiteralPath $src) {
            $sxExported = $true
            [void](Copy-SanitizedTextFile -SourcePath $src -DestPath (Join-Path $sxOut $sf))
        }
    }
}
Save-Utf8NoBomText -Path (Join-Path $sxOut "README-SHAREX.txt") -Content @"
ShareX Backup Reminder
----------------------
Copied ApplicationConfig.json / HotkeysConfig.json automatically: $sxExported
UploadersConfig.json is intentionally excluded because it can contain OAuth/API tokens.

If you use a portable ShareX build or custom PersonalPath.cfg folder:
  1. Open ShareX -> Application settings -> Export/Import.
  2. Export a .sxb settings backup (or uncheck UploadersConfig if sharing).
  3. Drop the .sxb file here before creating your encrypted archive.
"@

# OBS Studio (excluding service.json)
$obsRoot = "$env:APPDATA\obs-studio\basic\profiles"
if (Test-Path -LiteralPath $obsRoot) {
    Get-ChildItem -LiteralPath $obsRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        $profName = $_.Name
        foreach ($of in @("basic.ini", "streamEncoder.json")) {
            $src = Join-Path $_.FullName $of
            if (Test-Path -LiteralPath $src) {
                [void](Copy-SanitizedTextFile -SourcePath $src -DestPath (Join-Path (Join-Path (Join-Path $appOut "OBS-Profiles") $profName) $of))
            }
        }
    }
}

# qBittorrent (sanitized)
$qbDir = "$env:APPDATA\qBittorrent"
if (Test-Path -LiteralPath $qbDir) {
    foreach ($qf in @("qBittorrent.ini", "categories.json")) {
        $src = Join-Path $qbDir $qf
        if (Test-Path -LiteralPath $src) {
            [void](Copy-SanitizedTextFile -SourcePath $src -DestPath (Join-Path (Join-Path $appOut "qBittorrent") $qf) -ExtraSkipRegex '(?i)(Password|Auth|Cookie|RSS|WebUI\\Username|WebUI\\Password|Proxy\\Username|Proxy\\Password|Session)')
        }
    }
}

# RTSS Profiles
$rtssDir = "${env:ProgramFiles(x86)}\RivaTuner Statistics Server\Profiles"
if ($rtssDir -and (Test-Path -LiteralPath $rtssDir)) {
    $rtssOut = Join-Path $appOut "RTSS-Profiles"
    New-Item -ItemType Directory -Path $rtssOut -Force | Out-Null
    Copy-Item -Path (Join-Path $rtssDir "*") -Destination $rtssOut -Force -ErrorAction SilentlyContinue
}

Write-Host "[Restorable 5/6] Preparing Browser Bookmarks Folder..."
$bmOut = Join-Path $destRoot "browser-bookmarks"
New-Item -ItemType Directory -Path $bmOut -Force | Out-Null
$copyBm = $IncludeBookmarks.IsPresent -or ($config.includeBrowserBookmarks -eq $true)
if ($copyBm) {
    $bmSources = @(
        @{ Name = "Brave"; Path = "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data\Default\Bookmarks" },
        @{ Name = "Chrome"; Path = "$env:LOCALAPPDATA\Google\Chrome\User Data\Default\Bookmarks" },
        @{ Name = "Edge"; Path = "$env:LOCALAPPDATA\Microsoft\Edge\User Data\Default\Bookmarks" },
        @{ Name = "Vivaldi"; Path = "$env:LOCALAPPDATA\Vivaldi\User Data\Default\Bookmarks" },
        @{ Name = "OperaGX"; Path = "$env:APPDATA\Opera Software\Opera GX Stable\Bookmarks" }
    )
    foreach ($b in $bmSources) {
        if (Test-Path -LiteralPath $b.Path) {
            Copy-Item -LiteralPath $b.Path -Destination (Join-Path $bmOut "$($b.Name)-Bookmarks.json") -Force -ErrorAction SilentlyContinue
        }
    }
}
Save-Utf8NoBomText -Path (Join-Path $bmOut "README-BOOKMARKS.txt") -Content @"
Browser Bookmarks & Userscripts Reminder
----------------------------------------
1. Bookmarks: If you ran with -IncludeBookmarks (or set includeBrowserBookmarks: true),
   Chromium Bookmarks JSON files (URLs & folders only, zero passwords/cookies)
   are saved here. You can also export HTML bookmarks (Ctrl+Shift+O -> Export).

2. Tampermonkey / Userscripts: Browser extension internal storage is NOT read by
   this toolkit. If you use Tampermonkey or Violentmonkey, open its Dashboard ->
   Utilities -> Export Zip and place it alongside your encrypted backup.
"@

Write-Host "[Restorable 6/6] Restorable configs exported to: $destRoot"
