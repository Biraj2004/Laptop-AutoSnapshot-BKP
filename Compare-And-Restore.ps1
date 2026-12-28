<#
.SYNOPSIS
    Compares an extracted snapshot against the current Windows PC and selectively restores safe items.
.DESCRIPTION
    Default mode (-Mode Audit) is 100% read-only: it compares Winget apps, CLI tools,
    VS Code/Cursor extensions, and Windows UI/mouse/keyboard tweaks against your old snapshot.
    Use -Mode Winget, VSCode, Cursor, Tweaks, or Terminal (optionally with -DryRun) to restore.
.EXAMPLE
    .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot"
.EXAMPLE
    .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Tweaks -DryRun
.EXAMPLE
    .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode VSCode
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SnapshotDir,
    [ValidateSet("Audit", "Winget", "VSCode", "Cursor", "Windsurf", "Tweaks", "Terminal", "All")]
    [string]$Mode = "Audit",
    [switch]$DryRun
)

$ErrorActionPreference = "Continue"

if (-not (Test-Path -LiteralPath $SnapshotDir)) {
    throw "Snapshot directory not found: $SnapshotDir"
}

$snapRoot = (Resolve-Path -LiteralPath $SnapshotDir).Path.TrimEnd('\')
$scriptRoot = Split-Path -Parent $MyInvocation.MyCommand.Path
$helpersPath = Join-Path (Join-Path $scriptRoot "scripts") "Common-Helpers.ps1"
if (Test-Path -LiteralPath $helpersPath) {
    . $helpersPath
} else {
    function Test-CommandExists { param([string]$Name) return $null -ne (Get-Command $Name -ErrorAction SilentlyContinue) }
}

function Confirm-Action {
    param([string]$Message)
    $resp = Read-Host "$Message [y/N]"
    return $resp -match '^(?i)y(es)?$'
}

function Get-SnapshotWingetIds {
    $wgJson = Join-Path $snapRoot "text-snapshots\02-installed-apps\winget-export.json"
    if (-not (Test-Path -LiteralPath $wgJson)) { return @() }
    try {
        $data = Get-Content -LiteralPath $wgJson -Raw -Encoding UTF8 | ConvertFrom-Json
        $ids = New-Object System.Collections.Generic.List[string]
        foreach ($src in $data.Sources) {
            foreach ($pkg in $src.Packages) {
                if ($pkg.PackageIdentifier) { $ids.Add($pkg.PackageIdentifier) }
            }
        }
        return $ids | Sort-Object -Unique
    } catch {
        return @()
    }
}

function Get-CurrentWingetIds {
    if (-not (Test-CommandExists "winget")) { return @() }
    $tmp = [System.IO.Path]::GetTempFileName()
    $tmpOut = [System.IO.Path]::GetTempFileName()
    $tmpErr = [System.IO.Path]::GetTempFileName()
    try {
        $p = Start-Process -FilePath "winget.exe" -ArgumentList @("export", "-o", $tmp, "--disable-interactivity", "--accept-source-agreements", "--source", "winget") -NoNewWindow -PassThru -RedirectStandardOutput $tmpOut -RedirectStandardError $tmpErr
        if (-not $p.WaitForExit(60000)) {
            try { $p.Kill() } catch {}
            return @()
        }
        if (Test-Path -LiteralPath $tmp) {
            $data = Get-Content -LiteralPath $tmp -Raw -Encoding UTF8 | ConvertFrom-Json
            $ids = New-Object System.Collections.Generic.List[string]
            foreach ($src in $data.Sources) {
                foreach ($pkg in $src.Packages) {
                    if ($pkg.PackageIdentifier) { $ids.Add($pkg.PackageIdentifier) }
                }
            }
            return $ids | Sort-Object -Unique
        }
    } catch {}
    finally {
        Remove-Item -LiteralPath $tmp, $tmpOut, $tmpErr -Force -ErrorAction SilentlyContinue
    }
    return @()
}

function Invoke-Audit {
    Write-Host "============================================================"
    Write-Host " Snapshot Audit (Read-Only Diff vs Current Machine)"
    Write-Host " Snapshot : $snapRoot"
    Write-Host " Current  : $env:COMPUTERNAME ($env:USERNAME)"
    Write-Host "============================================================"

    # 1. Winget comparison
    Write-Host "`n[1/4] Checking Winget Packages..."
    $oldIds = Get-SnapshotWingetIds
    if ($oldIds.Count -eq 0) {
        Write-Host "  (No winget-export.json entries found in snapshot)"
    } elseif (-not (Test-CommandExists "winget")) {
        Write-Host "  winget is not available on this machine. Snapshot had $($oldIds.Count) winget packages."
    } else {
        $curIds = Get-CurrentWingetIds
        $missingWg = @($oldIds | Where-Object { $curIds -notcontains $_ })
        Write-Host "  Snapshot Winget IDs : $($oldIds.Count) | Missing here : $($missingWg.Count)"
        foreach ($m in $missingWg) {
            Write-Host "    [MISSING] $m"
        }
    }

    # 2. CLI toolchains comparison
    Write-Host "`n[2/4] Checking CLI Toolchains..."
    $devTxt = Join-Path $snapRoot "text-snapshots\04-dev-and-toolchains\languages-packages-vscode-wsl.txt"
    if (Test-Path -LiteralPath $devTxt) {
        $lines = Get-Content -LiteralPath $devTxt -ErrorAction SilentlyContinue
        $inCli = $false
        $missingTools = New-Object System.Collections.Generic.List[string]
        foreach ($l in $lines) {
            if ($l -eq "DETECTED CLI TOOL PATHS") { $inCli = $true; continue }
            if ($inCli -and $l -match '^=+$') { continue }
            if ($inCli -and $l -match '^[A-Z0-9 ._-]{6,}$' -and $l -notmatch '->') { break }
            if ($inCli -and $l -match '^([A-Za-z0-9_-]+)\s+->\s+(.+)$') {
                $toolName = $Matches[1].Trim()
                if (-not (Test-CommandExists $toolName)) {
                    $missingTools.Add($toolName)
                }
            }
        }
        if ($missingTools.Count -eq 0) {
            Write-Host "  All previously detected CLI tools are present on PATH."
        } else {
            Write-Host "  Missing CLI tools ($($missingTools.Count)): $($missingTools -join ', ')"
        }
    }

    # 3. Editor extensions comparison
    Write-Host "`n[3/4] Checking Editor Extensions..."
    foreach ($ed in @(
        @{ Name = "VS Code"; Cmd = "code"; File = "restorable-configs\vscode-profile\vscode-extensions.txt" },
        @{ Name = "Cursor"; Cmd = "cursor"; File = "restorable-configs\cursor-profile\cursor-extensions.txt" },
        @{ Name = "Windsurf"; Cmd = "windsurf"; File = "restorable-configs\windsurf-profile\windsurf-extensions.txt" }
    )) {
        $extFile = Join-Path $snapRoot $ed.File
        if (Test-Path -LiteralPath $extFile) {
            $wanted = @(Get-Content -LiteralPath $extFile | Where-Object { $_ -and $_.Trim() -ne "" })
            if (Test-CommandExists $ed.Cmd) {
                $installed = @(& $ed.Cmd --list-extensions 2>$null)
                $missingExt = @($wanted | Where-Object { $installed -notcontains $_ })
                Write-Host "  $($ed.Name): $($wanted.Count) in snapshot | $($missingExt.Count) missing here"
                foreach ($me in ($missingExt | Select-Object -First 20)) {
                    Write-Host "    [MISSING] $me"
                }
                if ($missingExt.Count -gt 20) {
                    Write-Host "    ... and $($missingExt.Count - 20) more."
                }
            } else {
                Write-Host "  $($ed.Name): CLI '$($ed.Cmd)' not installed yet ($($wanted.Count) extensions recorded)."
            }
        }
    }

    # 4. Windows tweaks diff
    Write-Host "`n[4/4] Checking Windows UI, Explorer, Mouse & Keyboard Tweaks..."
    $twJson = Join-Path $snapRoot "restorable-configs\windows-tweaks\windows-tweaks.json"
    if (Test-Path -LiteralPath $twJson) {
        $tw = Get-Content -LiteralPath $twJson -Raw | ConvertFrom-Json
        $diffs = 0
        foreach ($item in $tw.registry) {
            $curVal = $null
            if (Test-Path $item.path) {
                $props = Get-ItemProperty $item.path -ErrorAction SilentlyContinue
                $curVal = $props.$($item.name)
            }
            if ("$curVal" -ne "$($item.value)") {
                $diffs++
                Write-Host "  [DIFF] $($item.name): current='$curVal' -> snapshot='$($item.value)'"
            }
        }
        if ($diffs -eq 0) {
            Write-Host "  All tracked Windows registry tweaks already match the snapshot!"
        }
    } else {
        Write-Host "  (No windows-tweaks.json found in snapshot)"
    }

    Write-Host "`nNext steps:"
    Write-Host "  - Restore missing Winget apps : .\Compare-And-Restore.ps1 -SnapshotDir `"$snapRoot`" -Mode Winget"
    Write-Host "  - Restore VS Code extensions  : .\Compare-And-Restore.ps1 -SnapshotDir `"$snapRoot`" -Mode VSCode"
    Write-Host "  - Apply Windows tweaks        : .\Compare-And-Restore.ps1 -SnapshotDir `"$snapRoot`" -Mode Tweaks -DryRun"
    Write-Host "  - Restore Windows Terminal    : .\Compare-And-Restore.ps1 -SnapshotDir `"$snapRoot`" -Mode Terminal -DryRun"
}

function Restore-Winget {
    param([bool]$Optional = $false)
    $wgJson = Join-Path $snapRoot "text-snapshots\02-installed-apps\winget-export.json"
    if (-not (Test-Path -LiteralPath $wgJson)) { if ($Optional) { return }; throw "Missing $wgJson" }
    if (-not (Test-CommandExists "winget")) { if ($Optional) { Write-Host "Skipping Winget (winget not installed)."; return }; throw "winget is not installed on this machine." }
    $cmdLine = "winget import -i `"$wgJson`" --ignore-unavailable --accept-package-agreements --accept-source-agreements"
    if ($DryRun) {
        Write-Host "[DRY RUN] Would execute: $cmdLine"
    } elseif (Confirm-Action "Import packages from winget-export.json using winget?") {
        winget import -i $wgJson --ignore-unavailable --accept-package-agreements --accept-source-agreements
    }
}

function Restore-EditorProfile {
    param(
        [string]$Label,
        [string]$ProfileFolder,
        [string]$InstallScriptName,
        [string]$CmdName,
        [string]$TargetUserDir,
        [bool]$Optional = $false
    )
    $profDir = Join-Path $snapRoot "restorable-configs\$ProfileFolder"
    $installPs1 = Join-Path $profDir $InstallScriptName
    if (-not (Test-Path -LiteralPath $profDir)) { if ($Optional) { return }; throw "Missing $profDir" }
    if ($DryRun) {
        Write-Host "[DRY RUN] Would copy $Label settings/keybindings/snippets to $TargetUserDir and run $installPs1"
    } elseif (Confirm-Action "Restore $Label settings & extensions?") {
        New-Item -ItemType Directory -Path $TargetUserDir -Force | Out-Null
        foreach ($f in @("settings.json", "keybindings.json")) {
            $src = Join-Path $profDir $f
            $dst = Join-Path $TargetUserDir $f
            if (Test-Path -LiteralPath $src) {
                if (Test-Path -LiteralPath $dst) { Copy-Item -LiteralPath $dst -Destination "$dst.bak" -Force }
                Copy-Item -LiteralPath $src -Destination $dst -Force
                Write-Host "  Restored $Label $f"
            }
        }
        $snipSrc = Join-Path $profDir "snippets"
        if (Test-Path -LiteralPath $snipSrc) {
            $snipDst = Join-Path $TargetUserDir "snippets"
            New-Item -ItemType Directory -Path $snipDst -Force | Out-Null
            Copy-Item -Path (Join-Path $snipSrc "*") -Destination $snipDst -Recurse -Force
            Write-Host "  Restored $Label snippets"
        }
        if ((Test-Path -LiteralPath $installPs1) -and (Test-CommandExists $CmdName)) {
            & $installPs1
        }
    }
}

function Restore-Tweaks {
    param([bool]$Optional = $false)
    $twJson = Join-Path $snapRoot "restorable-configs\windows-tweaks\windows-tweaks.json"
    if (-not (Test-Path -LiteralPath $twJson)) { if ($Optional) { return }; throw "Missing $twJson" }
    $tw = Get-Content -LiteralPath $twJson -Raw | ConvertFrom-Json
    foreach ($item in $tw.registry) {
        if ($DryRun) {
            Write-Host "[DRY RUN] Set $($item.path)\$($item.name) = $($item.value)"
        }
    }
    if (-not $DryRun -and (Confirm-Action "Apply $($tw.registry.Count) Windows registry tweaks (Explorer, Theme, Mouse, Keyboard)?")) {
        foreach ($item in $tw.registry) {
            if (-not (Test-Path $item.path)) {
                New-Item -Path $item.path -Force | Out-Null
            }
            Set-ItemProperty -Path $item.path -Name $item.name -Value $item.value
            Write-Host "  Applied $($item.name) = $($item.value)"
        }
        Write-Host "Done! Restart Explorer or sign out/in for all UI changes to take effect."
    }
}

function Restore-Terminal {
    param([bool]$Optional = $false)
    $wtSrc = Join-Path $snapRoot "restorable-configs\windows-terminal\settings.json"
    if (-not (Test-Path -LiteralPath $wtSrc)) { if ($Optional) { return }; throw "Missing $wtSrc" }
    $wtDest = "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json"
    if ($DryRun) {
        Write-Host "[DRY RUN] Would copy $wtSrc -> $wtDest (backing up existing file as .bak)"
    } elseif (Confirm-Action "Restore Windows Terminal settings.json?") {
        $destDir = Split-Path -Parent $wtDest
        New-Item -ItemType Directory -Path $destDir -Force | Out-Null
        if (Test-Path -LiteralPath $wtDest) {
            Copy-Item -LiteralPath $wtDest -Destination "$wtDest.bak" -Force
        }
        Copy-Item -LiteralPath $wtSrc -Destination $wtDest -Force
        Write-Host "Restored Windows Terminal settings to: $wtDest"
    }
}

switch ($Mode) {
    "Audit"    { Invoke-Audit }
    "Winget"   { Restore-Winget }
    "VSCode"   { Restore-EditorProfile -Label "VS Code"  -ProfileFolder "vscode-profile"   -InstallScriptName "Install-vscode-Extensions.ps1"   -CmdName "code"     -TargetUserDir "$env:APPDATA\Code\User" }
    "Cursor"   { Restore-EditorProfile -Label "Cursor"   -ProfileFolder "cursor-profile"   -InstallScriptName "Install-cursor-Extensions.ps1"   -CmdName "cursor"   -TargetUserDir "$env:APPDATA\Cursor\User" }
    "Windsurf" { Restore-EditorProfile -Label "Windsurf" -ProfileFolder "windsurf-profile" -InstallScriptName "Install-windsurf-Extensions.ps1" -CmdName "windsurf" -TargetUserDir "$env:APPDATA\Windsurf\User" }
    "Tweaks"   { Restore-Tweaks }
    "Terminal" { Restore-Terminal }
    "All" {
        Restore-Winget -Optional $true
        Restore-EditorProfile -Label "VS Code"  -ProfileFolder "vscode-profile"   -InstallScriptName "Install-vscode-Extensions.ps1"   -CmdName "code"     -TargetUserDir "$env:APPDATA\Code\User"     -Optional $true
        Restore-EditorProfile -Label "Cursor"   -ProfileFolder "cursor-profile"   -InstallScriptName "Install-cursor-Extensions.ps1"   -CmdName "cursor"   -TargetUserDir "$env:APPDATA\Cursor\User"   -Optional $true
        Restore-EditorProfile -Label "Windsurf" -ProfileFolder "windsurf-profile" -InstallScriptName "Install-windsurf-Extensions.ps1" -CmdName "windsurf" -TargetUserDir "$env:APPDATA\Windsurf\User" -Optional $true
        Restore-Tweaks -Optional $true
        Restore-Terminal -Optional $true
    }
}
