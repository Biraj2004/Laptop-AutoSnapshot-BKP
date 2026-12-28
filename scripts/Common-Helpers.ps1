<#
.SYNOPSIS
    Shared helper functions for Laptop-AutoSnapshot-BKP (Windows PowerShell 5.1+ compatible).
#>

function Get-RepoRoot {
    param([string]$ScriptDir)
    $parent = Split-Path -Parent $ScriptDir
    if (Test-Path (Join-Path $parent "Invoke-Snapshot.ps1")) {
        return $parent
    }
    return $ScriptDir
}

function Get-SnapshotConfig {
    param(
        [string]$RepoRoot,
        [string]$CustomConfigPath = ""
    )

    $defaults = [ordered]@{
        role                      = "Full"
        outputRoot                = "snapshots"
        folderNameMode            = "ComputerAndDate"
        includeVisualsByDefault   = $false
        includeRestorableConfigs  = $true
        includeBrowserBookmarks   = $false
        autoDiscoverProjectRoots  = $true
        extraProjectRoots         = @()
        extraPortableAppDirs      = @()
        extraVisualFolders        = @()
        extraConfigDirs           = @()
        extraCliTools             = @()
        excludeFolderNames        = @("node_modules", ".git", "$RECYCLE.BIN", "System Volume Information", "Windows", "Recovery", "PerfLogs")
        secretKeyRegex            = "(?i)(key|token|secret|pass|pwd|auth|credential|cookie|apikey|api_key|bearer|private|serial|regcode|license)"
    }

    $candidates = @()
    if ($RepoRoot) {
        $candidates += (Join-Path $RepoRoot "snapshot.config.example.json")
        $candidates += (Join-Path $RepoRoot "snapshot.local.json")
    }
    if ($CustomConfigPath -and (Test-Path $CustomConfigPath)) {
        $candidates += $CustomConfigPath
    }

    foreach ($cfgPath in $candidates) {
        if (-not (Test-Path $cfgPath)) { continue }
        try {
            $json = Get-Content -LiteralPath $cfgPath -Raw -Encoding UTF8 | ConvertFrom-Json
            foreach ($prop in $json.PSObject.Properties) {
                if ($prop.Name -eq '$schema') { continue }
                if ($defaults.Contains($prop.Name)) {
                    $defaults[$prop.Name] = $prop.Value
                }
            }
        } catch {
            Write-Warning "Failed to parse config '$cfgPath': $($_.Exception.Message)"
        }
    }

    return [PSCustomObject]$defaults
}

function Get-RoleCapabilities {
    param([string]$Role = "Full")

    $norm = if ($Role) { $Role.Trim().ToLower() } else { "full" }
    switch ($norm) {
        "developer" {
            return [PSCustomObject]@{
                Role               = "Developer"
                System             = $true
                Apps               = $true
                DrivesAndShortcuts = $false
                DevToolchains      = $true
                BrowsersAndPath    = $true
                CalibratedSettings = $false
                ProjectsAndPaths   = $true
                RestorableConfigs  = $true
            }
        }
        "creator" {
            return [PSCustomObject]@{
                Role               = "Creator"
                System             = $true
                Apps               = $true
                DrivesAndShortcuts = $true
                DevToolchains      = $false
                BrowsersAndPath    = $true
                CalibratedSettings = $true
                ProjectsAndPaths   = $false
                RestorableConfigs  = $true
            }
        }
        "minimal" {
            return [PSCustomObject]@{
                Role               = "Minimal"
                System             = $true
                Apps               = $true
                DrivesAndShortcuts = $false
                DevToolchains      = $false
                BrowsersAndPath    = $false
                CalibratedSettings = $false
                ProjectsAndPaths   = $true
                RestorableConfigs  = $false
            }
        }
        default {
            return [PSCustomObject]@{
                Role               = "Full"
                System             = $true
                Apps               = $true
                DrivesAndShortcuts = $true
                DevToolchains      = $true
                BrowsersAndPath    = $true
                CalibratedSettings = $true
                ProjectsAndPaths   = $true
                RestorableConfigs  = $true
            }
        }
    }
}

function Write-SectionHeader {
    param([string]$Title)
    return "`r`n================================================================================`r`n$Title`r`n================================================================================`r`n"
}

function Test-CommandExists {
    param([string]$Name)
    return $null -ne (Get-Command $Name -ErrorAction SilentlyContinue)
}

function Invoke-ExternalSafe {
    param(
        [string]$FilePath,
        [string[]]$Arguments,
        [int]$TimeoutMs = 60000
    )
    $tmpOut = [System.IO.Path]::GetTempFileName()
    $tmpErr = [System.IO.Path]::GetTempFileName()
    try {
        $p = Start-Process -FilePath $FilePath -ArgumentList $Arguments -NoNewWindow -PassThru -RedirectStandardOutput $tmpOut -RedirectStandardError $tmpErr
        if (-not $p.WaitForExit($TimeoutMs)) {
            try { $p.Kill() } catch {}
            return @{ TimedOut = $true; ExitCode = -1; Output = "($FilePath timed out after $($TimeoutMs / 1000)s)" }
        }
        $text = Get-Content -LiteralPath $tmpOut -Raw -ErrorAction SilentlyContinue
        if (-not $text) { $text = Get-Content -LiteralPath $tmpErr -Raw -ErrorAction SilentlyContinue }
        return @{ TimedOut = $false; ExitCode = $p.ExitCode; Output = $text }
    } catch {
        return @{ TimedOut = $false; ExitCode = -1; Output = "(Failed to run ${FilePath}: $($_.Exception.Message))" }
    } finally {
        Remove-Item -LiteralPath $tmpOut, $tmpErr -Force -ErrorAction SilentlyContinue
    }
}

function Get-RedactedLines {
    param(
        [string]$Path,
        [string]$SecretRegex = '(?i)(key|token|secret|pass|pwd|auth|credential|cookie|apikey|api_key|bearer|private|serial|regcode|license)',
        [string]$ExtraSkipRegex = ''
    )
    if (-not (Test-Path -LiteralPath $Path)) { return @() }
    $lines = Get-Content -LiteralPath $Path -ErrorAction SilentlyContinue
    $out = New-Object System.Collections.Generic.List[string]
    foreach ($line in $lines) {
        if ($ExtraSkipRegex -and $line -match $ExtraSkipRegex) { continue }
        # Strip inline URL credentials like https://user:token@host
        $cleanLine = $line -replace '(https?://)[^/@\s]+@', '$1[REDACTED]@'
        # Strip Bearer tokens
        $cleanLine = $cleanLine -replace '(?i)(Bearer\s+)[A-Za-z0-9\-._~+/]+=*', '$1[REDACTED]'

        if ($cleanLine -match '^\s*["'']?([^"''=:\s]+)["'']?\s*([:=])\s*(.+)$') {
            $k = $Matches[1]
            if ($k -match $SecretRegex -and $k -notmatch '(?i)^(hotkey|shortcut|keybind|keyboard|monitored|filetypes|primarykey|key_?map|key_?code|key_?repeat|key_?delay|key_?layout|keyframe)') {
                $out.Add("  $k = [REDACTED]")
                continue
            }
        }
        $out.Add($cleanLine)
    }
    return $out
}

function Get-DynamicFixedDrives {
    $drives = @()
    try {
        $disks = Get-CimInstance Win32_LogicalDisk -Filter "DriveType = 3" -ErrorAction Stop | Sort-Object DeviceID
        foreach ($d in $disks) {
            if ($d.DeviceID) {
                $drives += ($d.DeviceID.TrimEnd('\') + "\")
            }
        }
    } catch {
        $vols = Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveType -eq 'Fixed' -and $_.DriveLetter } | Sort-Object DriveLetter
        foreach ($v in $vols) {
            $drives += "$($v.DriveLetter):\"
        }
    }
    if ($drives.Count -eq 0 -and $env:SystemDrive) {
        $drives = @($env:SystemDrive.TrimEnd('\') + "\")
    }
    return $drives | Select-Object -Unique
}

function Get-DiscoveredProjectRoots {
    param([PSCustomObject]$Config)

    $candidates = New-Object System.Collections.Generic.List[string]

    if ($Config -and $Config.extraProjectRoots) {
        foreach ($ep in $Config.extraProjectRoots) {
            if ($ep) {
                $expanded = [Environment]::ExpandEnvironmentVariables($ep)
                if (Test-Path -LiteralPath $expanded) { $candidates.Add($expanded) }
            }
        }
    }

    if (-not $Config -or $Config.autoDiscoverProjectRoots) {
        $userDirs = @(
            "$env:USERPROFILE\Projects",
            "$env:USERPROFILE\Repos",
            "$env:USERPROFILE\Repositories",
            "$env:USERPROFILE\GitHub",
            "$env:USERPROFILE\src",
            "$env:USERPROFILE\dev",
            "$env:USERPROFILE\code",
            "$env:USERPROFILE\workspace",
            "$env:USERPROFILE\workspaces",
            "$env:USERPROFILE\source\repos",
            "$env:USERPROFILE\Documents\GitHub",
            "$env:USERPROFILE\Documents\Projects",
            "$env:USERPROFILE\PycharmProjects",
            "$env:USERPROFILE\IdeaProjects",
            "$env:USERPROFILE\AndroidStudioProjects",
            "$env:USERPROFILE\WebstormProjects"
        )
        foreach ($ud in $userDirs) {
            if (Test-Path -LiteralPath $ud) { $candidates.Add($ud) }
        }

        $sysDrive = if ($env:SystemDrive) { $env:SystemDrive.TrimEnd('\') + "\" } else { "C:\" }
        foreach ($drv in (Get-DynamicFixedDrives)) {
            $commonSub = @("Projects", "Repos", "GitHub", "Dev", "Code", "Workspaces", "src")
            foreach ($cs in $commonSub) {
                $p = Join-Path $drv $cs
                if (Test-Path -LiteralPath $p) { $candidates.Add($p) }
            }
            if ($drv -ne $sysDrive) {
                Get-ChildItem -LiteralPath $drv -Directory -ErrorAction SilentlyContinue | Where-Object {
                    $_.Name -match '(?i)(github|repo|project|workspace|code|dev)'
                } | ForEach-Object {
                    $candidates.Add($_.FullName)
                }
            }
        }
    }

    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $unique = New-Object System.Collections.Generic.List[string]
    foreach ($c in $candidates) {
        try {
            $resolved = (Resolve-Path -LiteralPath $c -ErrorAction Stop).Path.TrimEnd('\')
            if ($seen.Add($resolved)) {
                $unique.Add($resolved)
            }
        } catch {}
    }
    return $unique
}

function Save-Utf8NoBomText {
    param(
        [string]$Path,
        [string]$Content
    )
    $dir = Split-Path -Parent $Path
    if ($dir -and -not (Test-Path -LiteralPath $dir)) {
        New-Item -ItemType Directory -Path $dir -Force | Out-Null
    }
    $clean = if ($null -ne $Content) { $Content -replace "`0", "" } else { "" }
    [System.IO.File]::WriteAllText($Path, $clean, [System.Text.UTF8Encoding]::new($false))
}
