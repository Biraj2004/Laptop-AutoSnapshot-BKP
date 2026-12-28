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
        [string]$ExtraSkipRegex = '',
        [string]$ExcludeSectionsRegex = ''
    )
    if (-not (Test-Path -LiteralPath $SourcePath)) { return $false }
    $lines = Get-RedactedLines -Path $SourcePath -SecretRegex $secretPattern -ExtraSkipRegex $ExtraSkipRegex -ExcludeSectionsRegex $ExcludeSectionsRegex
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

Write-Host "[Restorable 2/6] Exporting Sanitized Git Config..."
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

Write-Host "[Restorable 4/6] Exporting Rule-Based & Auto-Discovered App Configs (Secrets Redacted)..."
$appOut = Join-Path $destRoot "app-configs"
$handledAppDirs = New-Object System.Collections.Generic.List[string]
foreach ($edDir in @("$env:APPDATA\Code", "$env:APPDATA\Code - Insiders", "$env:APPDATA\Cursor", "$env:APPDATA\Windsurf")) {
    if (Test-Path -LiteralPath $edDir) { $handledAppDirs.Add($edDir) }
}

$catalogRules = Get-AppConfigCatalog -Config $config
foreach ($rule in $catalogRules) {
    $resolved = Resolve-AppRuleFiles -Rule $rule -Config $config
    foreach ($mr in $resolved.MatchedRoots) { $handledAppDirs.Add($mr) }
    if ($resolved.Files.Count -eq 0) { continue }

    $targetBase = if ($rule.RestorableDir) { Join-Path $destRoot $rule.RestorableDir } else { Join-Path $appOut ($rule.Name -replace '[^A-Za-z0-9_-]+', '-') }
    $extraSkip = if ($rule.ExcludeLineRegex) { $rule.ExcludeLineRegex } else { '' }
    $exclSec = if ($rule.ExcludeSectionsRegex) { $rule.ExcludeSectionsRegex } else { '' }
    foreach ($fItem in $resolved.Files) {
        $dstPath = Join-Path $targetBase $fItem.RelPath
        [void](Copy-SanitizedTextFile -SourcePath $fItem.FullPath -DestPath $dstPath -ExtraSkipRegex $extraSkip -ExcludeSectionsRegex $exclSec)
    }
}

# ShareX (excluding UploadersConfig.json)
$sxDir = "$env:USERPROFILE\Documents\ShareX"
$sxOut = Join-Path $appOut "ShareX"
New-Item -ItemType Directory -Path $sxOut -Force | Out-Null
$sxExported = $false
if (Test-Path -LiteralPath $sxDir) {
    $handledAppDirs.Add($sxDir)
    $pp = Join-Path $sxDir "PersonalPath.cfg"
    $actualSx = $sxDir
    if (Test-Path -LiteralPath $pp) {
        $expanded = [Environment]::ExpandEnvironmentVariables((Get-Content -LiteralPath $pp -Raw -ErrorAction SilentlyContinue).Trim())
        if (Test-Path -LiteralPath $expanded) {
            $actualSx = $expanded
            $handledAppDirs.Add($actualSx)
        }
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

# Auto-discovered apps (Layer 3: any other apps under AppData / .config / extraConfigDirs)
$autoDiscovered = Get-DynamicDiscoveredAppConfigs -Config $config -AlreadyHandledDirs $handledAppDirs
if ($autoDiscovered.Count -gt 0) {
    $autoOut = Join-Path $appOut "_auto-discovered"
    foreach ($app in $autoDiscovered) {
        $safeApp = ($app.AppName -replace '[^A-Za-z0-9._-]+', '-').Trim('-')
        if (-not $safeApp) { $safeApp = "app" }
        foreach ($fItem in $app.Files) {
            $dstPath = Join-Path (Join-Path $autoOut $safeApp) $fItem.RelPath
            [void](Copy-SanitizedTextFile -SourcePath $fItem.FullPath -DestPath $dstPath)
        }
    }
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
