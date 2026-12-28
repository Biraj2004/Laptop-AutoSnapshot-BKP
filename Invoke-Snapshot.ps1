<#
.SYNOPSIS
    One-command orchestrator to generate a full, dynamic, zero-secret Windows laptop recovery snapshot.
.EXAMPLE
    .\Invoke-Snapshot.ps1
.EXAMPLE
    .\Invoke-Snapshot.ps1 -IncludeVisuals -IncludeBookmarks -Zip
.EXAMPLE
    .\Invoke-Snapshot.ps1 -IncludeVisuals -Encrypt
#>

[CmdletBinding()]
param(
    [string]$OutDir = "",
    [string]$ConfigPath = "",
    [ValidateSet("Full", "Developer", "Creator", "Minimal", "")]
    [string]$Role = "",
    [switch]$IncludeVisuals,
    [switch]$SkipRestorable,
    [switch]$IncludeBookmarks,
    [switch]$Zip,
    [switch]$Encrypt,
    [string]$Notes = ""
)

$ErrorActionPreference = "Stop"

$repoRoot = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
$scriptsDir = Join-Path $repoRoot "scripts"
. (Join-Path $scriptsDir "Common-Helpers.ps1")

$versionFile = Join-Path $repoRoot "VERSION"
$toolkitVersion = if (Test-Path -LiteralPath $versionFile) { (Get-Content -LiteralPath $versionFile -Raw).Trim() } else { "1.0.0" }

$config = Get-SnapshotConfig -RepoRoot $repoRoot -CustomConfigPath $ConfigPath
$effectiveRole = if ($Role) { $Role } elseif ($config.role) { $config.role } else { "Full" }
$caps = Get-RoleCapabilities -Role $effectiveRole

if (-not $OutDir) {
    $dateTag = Get-Date -Format "yyyy-MM-dd"
    $folderName = if ($config.folderNameMode -eq "ComputerOnly") {
        $env:COMPUTERNAME
    } else {
        "$env:COMPUTERNAME-$dateTag"
    }
    $OutDir = Join-Path (Join-Path $repoRoot $config.outputRoot) $folderName
}

New-Item -ItemType Directory -Path $OutDir -Force | Out-Null

# Locate previous manifest + changelog BEFORE overwriting so delta changes are tracked cleanly
$prevManifestJson = ""
$prevManifestInOut = Join-Path $OutDir "text-snapshots\snapshot-manifest.json"
$snapshotsRoot = Join-Path $repoRoot $config.outputRoot
$masterHistoryPath = Join-Path $snapshotsRoot "CHANGELOG-HISTORY.txt"

if (Test-Path -LiteralPath $prevManifestInOut) {
    $prevManifestJson = Get-Content -LiteralPath $prevManifestInOut -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
} elseif (Test-Path -LiteralPath $snapshotsRoot) {
    $resolvedOut = (Resolve-Path -LiteralPath $OutDir).Path.TrimEnd('\')
    $priorDir = Get-ChildItem -LiteralPath $snapshotsRoot -Directory -ErrorAction SilentlyContinue |
        Where-Object {
            $_.FullName.TrimEnd('\') -ne $resolvedOut -and
            $_.Name -like "$env:COMPUTERNAME*" -and
            (Test-Path -LiteralPath (Join-Path $_.FullName "text-snapshots\snapshot-manifest.json"))
        } |
        Sort-Object LastWriteTime -Descending |
        Select-Object -First 1
    if ($priorDir) {
        $prevManifestJson = Get-Content -LiteralPath (Join-Path $priorDir.FullName "text-snapshots\snapshot-manifest.json") -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
        $priorLog = Join-Path $priorDir.FullName "01-CHANGELOG-AND-UPDATES.txt"
        $targetLog = Join-Path $OutDir "01-CHANGELOG-AND-UPDATES.txt"
        if ((Test-Path -LiteralPath $priorLog) -and -not (Test-Path -LiteralPath $targetLog)) {
            Copy-Item -LiteralPath $priorLog -Destination $targetLog -Force -ErrorAction SilentlyContinue
        }
    }
}

Write-Host "============================================================"
Write-Host " Laptop-AutoSnapshot-BKP v$toolkitVersion | Role: $($caps.Role)"
Write-Host " Machine : $env:COMPUTERNAME ($env:USERNAME)"
Write-Host " Output  : $OutDir"
Write-Host "============================================================"

# 1. Text snapshots
$textArgs = @{ OutDir = $OutDir; Role = $caps.Role }
if ($ConfigPath) { $textArgs.ConfigPath = $ConfigPath }
& (Join-Path $scriptsDir "Update-Text-Snapshots.ps1") @textArgs

# 2. Restorable sanitized configs
$runRestorable = (-not $SkipRestorable) -and ($config.includeRestorableConfigs -eq $true) -and ($caps.RestorableConfigs -eq $true)
if ($runRestorable) {
    $restArgs = @{ OutDir = $OutDir }
    if ($ConfigPath) { $restArgs.ConfigPath = $ConfigPath }
    if ($IncludeBookmarks) { $restArgs.IncludeBookmarks = $true }
    & (Join-Path $scriptsDir "Export-Restorable-Configs.ps1") @restArgs
}

# 3. Optional visual screenshots
$runVisuals = $IncludeVisuals.IsPresent -or ($config.includeVisualsByDefault -eq $true)
if ($runVisuals) {
    $visArgs = @{ OutDir = $OutDir }
    if ($ConfigPath) { $visArgs.ConfigPath = $ConfigPath }
    & (Join-Path $scriptsDir "Capture-Visual-Snapshots.ps1") @visArgs
}

# 4. Generate dynamic 00-INDEX-AND-AI-GUIDE.txt and append 01-CHANGELOG-AND-UPDATES.txt
$cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
$os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
$modelDesc = if ($cs) { "$($cs.Manufacturer) $($cs.Model)".Trim() } else { $env:COMPUTERNAME }
$osDesc = if ($os) { "$($os.Caption) (Build $($os.BuildNumber))" } else { "Windows" }
$nowStr = Get-Date -Format "yyyy-MM-dd HH:mm:ss zzz"

$indexContent = @"
================================================================================
LAPTOP RECOVERY SNAPSHOT - MASTER INDEX & AI HANDOFF GUIDE
(Dynamic | Zero Passwords, Keys, Cookies, History, or Media Dumps)
================================================================================

Machine Snapshot
----------------
  Toolkit      : Laptop-AutoSnapshot-BKP v$toolkitVersion
  Role         : $($caps.Role)
  Computer     : $env:COMPUTERNAME
  Model        : $modelDesc
  OS           : $osDesc
  Generated    : $nowStr

Purpose
-------
This snapshot is a structural, config, and optional visual blueprint of your
Windows machine so that on a new device you can:
  1. Run Compare-And-Restore.ps1 to automatically diff missing apps, extensions,
     CLI tools, and Windows tweaks.
  2. Hand this folder to an AI assistant on your new laptop to get a prioritized
     step-by-step setup plan.
  3. Re-apply sanitized app and terminal settings without manual trial-and-error.

Folder Layout
-------------
  00-INDEX-AND-AI-GUIDE.txt
  01-CHANGELOG-AND-UPDATES.txt
  text-snapshots\
    01-system-and-hardware\system-disks-power-startup.txt
    02-installed-apps\desktop-and-store-apps.txt (+ winget/scoop/choco exports)
    03-drives-and-third-party\drives-and-portable-apps.txt & shortcuts-and-fonts.txt
    04-dev-and-toolchains\languages-packages-vscode-wsl.txt
    05-browsers-and-windows-ui\browsers-extensions-and-path.txt
    06-calibrated-app-settings\calibrated-configs-dump.txt
    07-projects-and-config-map\local-projects-and-non-github.txt & config-and-secrets-paths-only.txt
  restorable-configs\
    vscode-profile\ / cursor-profile\ / windsurf-profile\
    windows-terminal\ / powershell-profile\ / starship\ / wsl\ / git\
    windows-tweaks\windows-tweaks.json
    app-configs\ (sanitized PowerToys, ShareX, OBS, qBittorrent, RTSS)
    browser-bookmarks\
  visual-screenshots\ (if captured with -IncludeVisuals)

What Is Intentionally Excluded
------------------------------
  - NO passwords, API keys, .env / .dev.vars contents, SSH private keys,
    browser cookies, browser history, license keys, or personal media dumps.
  - ShareX UploadersConfig.json & browser extension storage (e.g. Tampermonkey
    userscripts) are excluded; export .sxb / Tampermonkey .zip manually before
    encrypting if needed.
  - Secret/dotfile locations are listed as PATHS ONLY in
    07-projects-and-config-map\config-and-secrets-paths-only.txt.

Master AI Prompt (All-In-One: First Setup, 6-Month Refresh & New-Laptop Restore)
---------------------------------------------------------------------------------
  For the complete dynamic, rule-based prompt that discovers custom drives,
  builds snapshot.local.json, checks edge cases, and handles all 3 modes:
  See guide\MASTER-AI-PROMPT.md in the Laptop-AutoSnapshot-BKP repository.

Prompt to Give an AI on Your New Laptop
-----------------------------------------
  "Read 00-INDEX-AND-AI-GUIDE.txt, all files in text-snapshots\, and inspect
   visual-screenshots\ (if present) in this snapshot folder. Compare them against
   my new Windows laptop right now and tell me:
   1) Which installed apps, portable tools, CLI toolchains, and browser
      extensions from my old laptop are missing here, with exact winget/install steps.
   2) Which calibrated settings from 06-calibrated-app-settings\calibrated-configs-dump.txt
      and restorable-configs\ should be applied so my new device feels like my old one.
   3) Which Git repos, plain folders, and secret/config paths from 07-projects-and-config-map\
      need to be cloned or migrated manually."

Prompt to Give an AI Months Later (When Updating This Snapshot on the Same Laptop)
---------------------------------------------------------------------------------
  "Re-run Laptop-AutoSnapshot-BKP on this machine using Invoke-Snapshot.ps1
   (include -IncludeVisuals if I ask for screenshots), compare what changed since
   the previous run in 01-CHANGELOG-AND-UPDATES.txt, check
   07-projects-and-config-map\local-projects-and-non-github.txt for any new
   uncommitted or non-Git folders, and remind me about ShareX .sxb / Tampermonkey
   exports. Do NOT zip unless I ask."
================================================================================
"@
Save-Utf8NoBomText -Path (Join-Path $OutDir "00-INDEX-AND-AI-GUIDE.txt") -Content $indexContent

$changelogArgs = @{
    SnapshotDir      = $OutDir
    IncludeVisuals   = $runVisuals
    IncludeBookmarks = ($IncludeBookmarks.IsPresent -or ($config.includeBrowserBookmarks -eq $true))
}
if ($prevManifestJson) { $changelogArgs.PreviousManifestJson = $prevManifestJson }
if (Test-Path -LiteralPath $snapshotsRoot) { $changelogArgs.MasterHistoryPath = $masterHistoryPath }
if ($Notes) { $changelogArgs.Notes = $Notes }
& (Join-Path $scriptsDir "Update-SnapshotChangelog.ps1") @changelogArgs

# 5. Optional Archive packaging (never zipped by default; user chooses plain zip, encrypted zip, or encrypted 7z)
if ($Encrypt -and $Zip) {
    & (Join-Path $scriptsDir "New-SnapshotArchive.ps1") -SnapshotDir $OutDir -Encrypt -Format Zip
} elseif ($Encrypt) {
    & (Join-Path $scriptsDir "New-SnapshotArchive.ps1") -SnapshotDir $OutDir -Encrypt -Format 7z
} elseif ($Zip) {
    & (Join-Path $scriptsDir "New-SnapshotArchive.ps1") -SnapshotDir $OutDir
}

Write-Host ""
Write-Host "Snapshot complete! Location: $OutDir"
if (-not $Zip -and -not $Encrypt) {
    Write-Host "Tip: Archiving is optional (skipped by default). To package when ready:"
    Write-Host "  - Password-protected .7z (AES-256) : .\scripts\New-SnapshotArchive.ps1 -SnapshotDir `"$OutDir`" -Encrypt"
    Write-Host "  - Password-protected .zip (AES-256): .\scripts\New-SnapshotArchive.ps1 -SnapshotDir `"$OutDir`" -Encrypt -Format Zip"
    Write-Host "  - Standard unencrypted .zip        : .\scripts\New-SnapshotArchive.ps1 -SnapshotDir `"$OutDir`""
}
