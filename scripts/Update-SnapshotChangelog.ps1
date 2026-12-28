<#
.SYNOPSIS
    Builds snapshot-manifest.json and appends a date-stamped delta changelog entry.
.DESCRIPTION
    Compares the newly captured snapshot against a previous snapshot-manifest.json
    (from an earlier run on the same folder or a prior dated snapshot folder) and logs
    Added, Updated/Replaced, and Removed apps, Winget packages, CLI tools, editor/browser
    extensions, Windows tweaks, and local projects into 01-CHANGELOG-AND-UPDATES.txt.
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SnapshotDir,
    [string]$PreviousManifestPath = "",
    [string]$PreviousManifestJson = "",
    [string]$ChangelogPath = "",
    [string]$MasterHistoryPath = "",
    [bool]$IncludeVisuals = $false,
    [bool]$IncludeBookmarks = $false,
    [string]$Notes = ""
)

$ErrorActionPreference = "Continue"

$snapRoot = (Resolve-Path -LiteralPath $SnapshotDir).Path.TrimEnd('\')
$manifestOut = Join-Path $snapRoot "text-snapshots\snapshot-manifest.json"
if (-not $ChangelogPath) {
    $ChangelogPath = Join-Path $snapRoot "01-CHANGELOG-AND-UPDATES.txt"
}

function Save-Utf8NoBom {
    param([string]$Path, [string]$Content)
    $d = Split-Path -Parent $Path
    if ($d -and -not (Test-Path -LiteralPath $d)) { New-Item -ItemType Directory -Path $d -Force | Out-Null }
    [System.IO.File]::WriteAllText($Path, $Content, [System.Text.UTF8Encoding]::new($false))
}

function Get-DictionaryDiff {
    param($OldObj, $NewObj)
    $added = New-Object System.Collections.Generic.List[string]
    $removed = New-Object System.Collections.Generic.List[string]
    $changed = New-Object System.Collections.Generic.List[string]

    $oldMap = @{}
    if ($OldObj) {
        foreach ($p in $OldObj.PSObject.Properties) { $oldMap[$p.Name] = "$($p.Value)" }
    }
    $newMap = @{}
    if ($NewObj) {
        foreach ($p in $NewObj.PSObject.Properties) { $newMap[$p.Name] = "$($p.Value)" }
    }

    foreach ($k in ($newMap.Keys | Sort-Object)) {
        if (-not $oldMap.ContainsKey($k)) {
            $v = $newMap[$k]
            $added.Add($(if ($v) { "$k ($v)" } else { $k }))
        } elseif ($oldMap[$k] -ne $newMap[$k]) {
            $changed.Add("$k ($($oldMap[$k]) -> $($newMap[$k]))")
        }
    }
    foreach ($k in ($oldMap.Keys | Sort-Object)) {
        if (-not $newMap.ContainsKey($k)) {
            $v = $oldMap[$k]
            $removed.Add($(if ($v) { "$k ($v)" } else { $k }))
        }
    }
    return @{ Added = $added; Removed = $removed; Changed = $changed }
}

function Get-ListDiff {
    param([string[]]$OldList, [string[]]$NewList)
    $o = if ($OldList) { @($OldList) } else { @() }
    $n = if ($NewList) { @($NewList) } else { @() }
    return @{
        Added   = @($n | Where-Object { $o -notcontains $_ } | Sort-Object)
        Removed = @($o | Where-Object { $n -notcontains $_ } | Sort-Object)
    }
}

function Format-DiffBlock {
    param([string]$Symbol, [string]$Label, [string[]]$Items, [int]$MaxItems = 25)
    if (-not $Items -or $Items.Count -eq 0) { return @() }
    $out = New-Object System.Collections.Generic.List[string]
    $out.Add("    [$Symbol] $Label ($($Items.Count)):")
    $shown = $Items | Select-Object -First $MaxItems
    foreach ($it in $shown) { $out.Add("        - $it") }
    if ($Items.Count -gt $MaxItems) {
        $out.Add("        ... and $($Items.Count - $MaxItems) more")
    }
    return $out
}

# 1. Load previous manifest if supplied
$prevManifest = $null
if ($PreviousManifestJson) {
    try { $prevManifest = $PreviousManifestJson | ConvertFrom-Json } catch {}
} elseif ($PreviousManifestPath -and (Test-Path -LiteralPath $PreviousManifestPath)) {
    try { $prevManifest = Get-Content -LiteralPath $PreviousManifestPath -Raw -Encoding UTF8 | ConvertFrom-Json } catch {}
}

# 2. Build fresh manifest from current machine + generated snapshot files
$nowStr = Get-Date -Format "yyyy-MM-dd HH:mm:ss zzz"

# Desktop apps from Registry
$regPaths = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
)
$desktopApps = [ordered]@{}
Get-ItemProperty $regPaths -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName } |
    Sort-Object DisplayName -Unique |
    ForEach-Object {
        $n = $_.DisplayName.Trim()
        $v = if ($_.DisplayVersion) { "$($_.DisplayVersion)".Trim() } else { "" }
        if ($n -and -not $desktopApps.Contains($n)) { $desktopApps[$n] = $v }
    }

# Winget IDs
$wingetIds = @()
$wgPath = Join-Path $snapRoot "text-snapshots\02-installed-apps\winget-export.json"
if (Test-Path -LiteralPath $wgPath) {
    try {
        $wgData = Get-Content -LiteralPath $wgPath -Raw -Encoding UTF8 | ConvertFrom-Json
        $tmpIds = New-Object System.Collections.Generic.List[string]
        foreach ($src in $wgData.Sources) {
            foreach ($pkg in $src.Packages) {
                if ($pkg.PackageIdentifier) { $tmpIds.Add($pkg.PackageIdentifier) }
            }
        }
        $wingetIds = @($tmpIds | Sort-Object -Unique)
    } catch {}
}

# CLI tools
$cliTools = [ordered]@{}
$devTxt = Join-Path $snapRoot "text-snapshots\04-dev-and-toolchains\languages-packages-vscode-wsl.txt"
if (Test-Path -LiteralPath $devTxt) {
    $inCli = $false
    foreach ($l in (Get-Content -LiteralPath $devTxt -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        if ($l -eq "DETECTED CLI TOOL PATHS") { $inCli = $true; continue }
        if ($inCli -and $l -match '^=+$') { continue }
        if ($inCli -and $l -match '^[A-Z0-9 ._-]{6,}$' -and $l -notmatch '->') { break }
        if ($inCli -and $l -match '^([A-Za-z0-9_-]+)\s+->\s+(.+)$') {
            $cliTools[$Matches[1].Trim()] = $Matches[2].Trim()
        }
    }
}

# Editor extensions
$editorExts = [ordered]@{}
foreach ($pair in @(
    @{ Key = "vscode"; Paths = @("restorable-configs\vscode-profile\vscode-extensions.txt", "manual-backups\vscode-profile\vscode-extensions.txt") },
    @{ Key = "cursor"; Paths = @("restorable-configs\cursor-profile\cursor-extensions.txt") },
    @{ Key = "windsurf"; Paths = @("restorable-configs\windsurf-profile\windsurf-extensions.txt") }
)) {
    foreach ($rel in $pair.Paths) {
        $fp = Join-Path $snapRoot $rel
        if (Test-Path -LiteralPath $fp) {
            $editorExts[$pair.Key] = @(Get-Content -LiteralPath $fp -Encoding UTF8 -ErrorAction SilentlyContinue | Where-Object { $_ -and $_.Trim() -ne "" } | ForEach-Object { "$($_.Trim())" } | Sort-Object -Unique)
            break
        }
    }
}

# Browser extensions
$browserExts = [ordered]@{}
$brTxt = Join-Path $snapRoot "text-snapshots\05-browsers-and-windows-ui\browsers-extensions-and-path.txt"
if (Test-Path -LiteralPath $brTxt) {
    $curBrowser = ""; $curProfile = ""
    foreach ($l in (Get-Content -LiteralPath $brTxt -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        if ($l -match '^\[([^\]]+)\]\s+->') { $curBrowser = $Matches[1]; $curProfile = ""; continue }
        if ($l -match '^\s+Profile\s+\[?([^:\]]+)\]?') { $curProfile = $Matches[1].Trim(); continue }
        if ($curBrowser -and $l -match '^\s+-\s+(.+?)\s+\[(.*?)\]\s+\((?:ID:\s*)?([^\)]+)\)') {
            $bKey = "$curBrowser [$curProfile] :: $($Matches[3].Trim())"
            $bVal = "$($Matches[1].Trim()) [$($Matches[2].Trim())]"
            if (-not $browserExts.Contains($bKey)) { $browserExts[$bKey] = $bVal }
        }
    }
}

# Windows tweaks
$winTweaks = [ordered]@{}
$twPath = Join-Path $snapRoot "restorable-configs\windows-tweaks\windows-tweaks.json"
if (Test-Path -LiteralPath $twPath) {
    try {
        $twData = Get-Content -LiteralPath $twPath -Raw -Encoding UTF8 | ConvertFrom-Json
        foreach ($item in $twData.registry) {
            $winTweaks[$item.name] = "$($item.value)"
        }
    } catch {}
}

# Projects
$projects = [ordered]@{}
$projTxt = Join-Path $snapRoot "text-snapshots\07-projects-and-config-map\local-projects-and-non-github.txt"
if (Test-Path -LiteralPath $projTxt) {
    $curWs = ""
    foreach ($l in (Get-Content -LiteralPath $projTxt -Encoding UTF8 -ErrorAction SilentlyContinue)) {
        if ($l -match '^WORKSPACE:\s+(.+)$') { $curWs = $Matches[1].Trim(); continue }
        if ($curWs -and $l -match '^\[([^\]]+)\]\s+\(([^\)]+)\)') {
            $pKey = "$curWs :: $($Matches[1].Trim())"
            $projects[$pKey] = $Matches[2].Trim()
        }
    }
}

$newManifest = [ordered]@{
    generatedAt       = $nowStr
    computer          = $env:COMPUTERNAME
    desktopApps       = $desktopApps
    wingetIds         = $wingetIds
    cliTools          = $cliTools
    editorExtensions  = $editorExts
    browserExtensions = $browserExts
    windowsTweaks     = $winTweaks
    projects          = $projects
}

$newManifestJson = $newManifest | ConvertTo-Json -Depth 6
Save-Utf8NoBom -Path $manifestOut -Content $newManifestJson
$newManifestObj = $newManifestJson | ConvertFrom-Json

# 3. Compute changelog entry
$entryLines = New-Object System.Collections.Generic.List[string]
$entryLines.Add("")
$entryLines.Add("[$nowStr] ($env:COMPUTERNAME)")
$entryLines.Add("--------------------------------------------------------------------------------")
$vscCount = if ($editorExts.Contains("vscode")) { $editorExts["vscode"].Count } else { 0 }
$entryLines.Add("  Summary : DesktopApps=$($desktopApps.Count) | Winget=$($wingetIds.Count) | CLITools=$($cliTools.Count) | VSCodeExt=$vscCount | BrowserExt=$($browserExts.Count) | Projects=$($projects.Count)")
$entryLines.Add("  Options : Visuals=$IncludeVisuals | Bookmarks=$IncludeBookmarks")
if ($Notes) {
    $entryLines.Add("  Notes   : $Notes")
}

if ($prevManifest) {
    $prevTime = if ($prevManifest.generatedAt) { $prevManifest.generatedAt } else { "previous run" }
    $entryLines.Add("  Delta since $prevTime :")

    $deltaLines = New-Object System.Collections.Generic.List[string]

    $dApps = Get-DictionaryDiff -OldObj $prevManifest.desktopApps -NewObj $newManifestObj.desktopApps
    (Format-DiffBlock "+" "Added Desktop Apps" $dApps.Added) | ForEach-Object { $deltaLines.Add($_) }
    (Format-DiffBlock "~" "Updated/Replaced Desktop Apps" $dApps.Changed) | ForEach-Object { $deltaLines.Add($_) }
    (Format-DiffBlock "-" "Removed Desktop Apps" $dApps.Removed) | ForEach-Object { $deltaLines.Add($_) }

    $dWg = Get-ListDiff -OldList $prevManifest.wingetIds -NewList $newManifestObj.wingetIds
    (Format-DiffBlock "+" "Added Winget Packages" $dWg.Added) | ForEach-Object { $deltaLines.Add($_) }
    (Format-DiffBlock "-" "Removed Winget Packages" $dWg.Removed) | ForEach-Object { $deltaLines.Add($_) }

    $dCli = Get-DictionaryDiff -OldObj $prevManifest.cliTools -NewObj $newManifestObj.cliTools
    (Format-DiffBlock "+" "Added CLI Tools" $dCli.Added) | ForEach-Object { $deltaLines.Add($_) }
    (Format-DiffBlock "~" "Replaced CLI Tool Paths" $dCli.Changed) | ForEach-Object { $deltaLines.Add($_) }
    (Format-DiffBlock "-" "Removed CLI Tools" $dCli.Removed) | ForEach-Object { $deltaLines.Add($_) }

    foreach ($edKey in @("vscode", "cursor", "windsurf")) {
        $oldEd = if ($prevManifest.editorExtensions -and $prevManifest.editorExtensions.$edKey) { @($prevManifest.editorExtensions.$edKey) } else { @() }
        $newEd = if ($newManifestObj.editorExtensions -and $newManifestObj.editorExtensions.$edKey) { @($newManifestObj.editorExtensions.$edKey) } else { @() }
        if ($oldEd.Count -gt 0 -or $newEd.Count -gt 0) {
            $dEd = Get-ListDiff -OldList $oldEd -NewList $newEd
            (Format-DiffBlock "+" "Added $edKey Extensions" $dEd.Added) | ForEach-Object { $deltaLines.Add($_) }
            (Format-DiffBlock "-" "Removed $edKey Extensions" $dEd.Removed) | ForEach-Object { $deltaLines.Add($_) }
        }
    }

    $dBr = Get-DictionaryDiff -OldObj $prevManifest.browserExtensions -NewObj $newManifestObj.browserExtensions
    (Format-DiffBlock "+" "Added Browser Extensions" $dBr.Added) | ForEach-Object { $deltaLines.Add($_) }
    (Format-DiffBlock "~" "Updated Browser Extensions" $dBr.Changed) | ForEach-Object { $deltaLines.Add($_) }
    (Format-DiffBlock "-" "Removed Browser Extensions" $dBr.Removed) | ForEach-Object { $deltaLines.Add($_) }

    $dTw = Get-DictionaryDiff -OldObj $prevManifest.windowsTweaks -NewObj $newManifestObj.windowsTweaks
    (Format-DiffBlock "~" "Changed Windows Tweaks" $dTw.Changed) | ForEach-Object { $deltaLines.Add($_) }

    $dPr = Get-DictionaryDiff -OldObj $prevManifest.projects -NewObj $newManifestObj.projects
    (Format-DiffBlock "+" "Added Local Projects" $dPr.Added) | ForEach-Object { $deltaLines.Add($_) }
    (Format-DiffBlock "~" "Changed Project Status" $dPr.Changed) | ForEach-Object { $deltaLines.Add($_) }
    (Format-DiffBlock "-" "Removed Local Projects" $dPr.Removed) | ForEach-Object { $deltaLines.Add($_) }

    if ($deltaLines.Count -eq 0) {
        $entryLines.Add("    (No changes detected in apps, packages, CLI tools, extensions, tweaks, or projects.)")
    } else {
        $deltaLines | ForEach-Object { $entryLines.Add($_) }
    }
} else {
    $entryLines.Add("  Baseline : Initial structured manifest recorded (future runs will automatically log Added / Updated / Removed items).")
}

if (-not (Test-Path -LiteralPath $ChangelogPath)) {
    Save-Utf8NoBom -Path $ChangelogPath -Content ("================================================================================`r`nSNAPSHOT CHANGELOG & DELTA HISTORY LOG`r`n================================================================================`r`n")
}
$entryText = ($entryLines -join "`r`n") + "`r`n"
[System.IO.File]::AppendAllText($ChangelogPath, $entryText, [System.Text.UTF8Encoding]::new($false))

if ($MasterHistoryPath) {
    Copy-Item -LiteralPath $ChangelogPath -Destination $MasterHistoryPath -Force -ErrorAction SilentlyContinue
}

Write-Host "Changelog updated: $ChangelogPath"
