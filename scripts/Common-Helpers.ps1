<#
.SYNOPSIS
    Shared helper functions & rule-based app discovery engine for Laptop-AutoSnapshot-BKP (PowerShell 5.1+ compatible).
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
        autoDiscoverAppConfigs    = $true
        maxConfigFileKB           = 128
        extraProjectRoots         = @()
        extraPortableAppDirs      = @()
        extraVisualFolders        = @()
        extraConfigDirs           = @()
        extraCliTools             = @()
        customAppConfigRules      = @()
        excludeAppConfigNames     = @("Microsoft", "Google", "BraveSoftware", "Mozilla", "Opera Software", "Packages", "Temp", "CrashDumps", "D3DSCache", "SquirrelTemp", "ElevatedDiagnostics")
        excludeFolderNames        = @("node_modules", ".git", "$RECYCLE.BIN", "System Volume Information", "Windows", "Recovery", "PerfLogs")
        secretKeyRegex            = "(?i)(key|token|secret|pass|pwd|auth|credential|cookie|apikey|api_key|bearer|private|serial|regcode|license)"
    }

    $candidates = @()
    if ($RepoRoot) {
        $candidates += (Join-Path $RepoRoot "snapshot.config.example.json")
        $candidates += (Join-Path $RepoRoot "snapshot.local.json")
    }
    if ($CustomConfigPath -and (Test-Path -LiteralPath $CustomConfigPath)) {
        $candidates += $CustomConfigPath
    }

    foreach ($cfgPath in $candidates) {
        if (-not (Test-Path -LiteralPath $cfgPath)) { continue }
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

function Test-IsLikelyTextFile {
    param([string]$Path, [int]$MaxFileKB = 128)
    if (-not (Test-Path -LiteralPath $Path)) { return $false }
    try {
        $fi = Get-Item -LiteralPath $Path -ErrorAction Stop
        if ($fi.Length -eq 0 -or $fi.Length -gt ($MaxFileKB * 1024)) { return $false }
        $sampleLen = [Math]::Min(1024, [int]$fi.Length)
        $fs = [System.IO.File]::OpenRead($Path)
        try {
            $buf = New-Object byte[] $sampleLen
            [void]$fs.Read($buf, 0, $sampleLen)
            foreach ($b in $buf) {
                if ($b -eq 0) { return $false }
            }
        } finally {
            $fs.Dispose()
        }
        return $true
    } catch {
        return $false
    }
}

function Get-RedactedLines {
    param(
        [string]$Path,
        [string]$SecretRegex = '(?i)(key|token|secret|pass|pwd|auth|credential|cookie|apikey|api_key|bearer|private|serial|regcode|license)',
        [string]$ExtraSkipRegex = '',
        [string]$ExcludeSectionsRegex = ''
    )
    if (-not (Test-Path -LiteralPath $Path)) { return @() }
    $lines = Get-Content -LiteralPath $Path -Encoding UTF8 -ErrorAction SilentlyContinue
    $out = New-Object System.Collections.Generic.List[string]
    $skipSection = $false
    foreach ($line in $lines) {
        if ($ExcludeSectionsRegex -and $line -match '^\[(.+)\]$') {
            $skipSection = ($Matches[1] -match $ExcludeSectionsRegex)
        }
        if ($skipSection) { continue }
        if ($ExtraSkipRegex -and $line -match $ExtraSkipRegex) { continue }
        $cleanLine = $line -replace '(https?://)[^/@\s]+@', '$1[REDACTED]@'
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
            if ($d.DeviceID) { $drives += ($d.DeviceID.TrimEnd('\') + "\") }
        }
    } catch {
        $vols = Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveType -eq 'Fixed' -and $_.DriveLetter } | Sort-Object DriveLetter
        foreach ($v in $vols) { $drives += "$($v.DriveLetter):\" }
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
            "$env:USERPROFILE\Projects", "$env:USERPROFILE\Repos", "$env:USERPROFILE\Repositories",
            "$env:USERPROFILE\GitHub", "$env:USERPROFILE\src", "$env:USERPROFILE\dev",
            "$env:USERPROFILE\code", "$env:USERPROFILE\workspace", "$env:USERPROFILE\workspaces",
            "$env:USERPROFILE\source\repos", "$env:USERPROFILE\Documents\GitHub",
            "$env:USERPROFILE\Documents\Projects", "$env:USERPROFILE\PycharmProjects",
            "$env:USERPROFILE\IdeaProjects", "$env:USERPROFILE\AndroidStudioProjects",
            "$env:USERPROFILE\WebstormProjects"
        )
        foreach ($ud in $userDirs) {
            if (Test-Path -LiteralPath $ud) { $candidates.Add($ud) }
        }

        $sysDrive = if ($env:SystemDrive) { $env:SystemDrive.TrimEnd('\') + "\" } else { "C:\" }
        foreach ($drv in (Get-DynamicFixedDrives)) {
            foreach ($cs in @("Projects", "Repos", "GitHub", "Dev", "Code", "Workspaces", "src")) {
                $p = Join-Path $drv $cs
                if (Test-Path -LiteralPath $p) { $candidates.Add($p) }
            }
            if ($drv -ne $sysDrive) {
                Get-ChildItem -LiteralPath $drv -Directory -ErrorAction SilentlyContinue | Where-Object {
                    $_.Name -match '(?i)(github|repo|project|workspace|code|dev)'
                } | ForEach-Object { $candidates.Add($_.FullName) }
            }
        }
    }

    $seen = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    $unique = New-Object System.Collections.Generic.List[string]
    foreach ($c in $candidates) {
        try {
            $resolved = (Resolve-Path -LiteralPath $c -ErrorAction Stop).Path.TrimEnd('\')
            if ($seen.Add($resolved)) { $unique.Add($resolved) }
        } catch {}
    }
    return $unique
}

function Get-AppConfigCatalog {
    param([PSCustomObject]$Config)

    # Declarative catalog of common Windows app families (zero secrets, bounded file sizes)
    $rules = @(
        # Terminals & Shells
        @{ Name = "Windows Terminal"; Category = "Terminals"; RestorableDir = "windows-terminal"; ProbeDirs = @("$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState", "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState", "$env:LOCALAPPDATA\Microsoft\Windows Terminal"); IncludeFiles = @("settings.json"); SingleMatch = $true; MaxKB = 256 },
        @{ Name = "Windows PowerShell 5.1"; Category = "Terminals"; RestorableDir = "powershell-profile\ps5"; ProbeDirs = @("$env:USERPROFILE\Documents\WindowsPowerShell"); IncludeFiles = @("Microsoft.PowerShell_profile.ps1", "profile.ps1"); MaxKB = 128 },
        @{ Name = "PowerShell 7+"; Category = "Terminals"; RestorableDir = "powershell-profile\ps7"; ProbeDirs = @("$env:USERPROFILE\Documents\PowerShell"); IncludeFiles = @("Microsoft.PowerShell_profile.ps1", "profile.ps1"); MaxKB = 128 },
        @{ Name = "Starship Prompt"; Category = "Terminals"; RestorableDir = "starship"; ProbeDirs = @("$env:USERPROFILE\.config"); IncludeFiles = @("starship.toml"); MaxKB = 64 },
        @{ Name = "WezTerm"; Category = "Terminals"; RestorableDir = "app-configs\WezTerm"; ProbeDirs = @("$env:USERPROFILE\.config\wezterm", "$env:USERPROFILE"); IncludeFiles = @("wezterm.lua", ".wezterm.lua"); MaxKB = 128 },
        @{ Name = "Alacritty"; Category = "Terminals"; RestorableDir = "app-configs\Alacritty"; ProbeDirs = @("$env:APPDATA\alacritty"); IncludeFiles = @("alacritty.toml", "alacritty.yml"); MaxKB = 128 },
        @{ Name = "WSL Global Config"; Category = "Terminals"; RestorableDir = "wsl"; ProbeDirs = @("$env:USERPROFILE"); IncludeFiles = @(".wslconfig"); MaxKB = 64 },

        # Editors & IDEs
        @{ Name = "Neovim"; Category = "Editors"; RestorableDir = "app-configs\Neovim"; ProbeDirs = @("$env:LOCALAPPDATA\nvim"); IncludeGlobs = @("*.lua", "*.vim", "*.json"); ExcludePathsRegex = '(?i)(lazy-lock|plugin|undo|swap|shada)'; MaxKB = 128 },
        @{ Name = "Zed"; Category = "Editors"; RestorableDir = "app-configs\Zed"; ProbeDirs = @("$env:APPDATA\Zed"); IncludeFiles = @("settings.json", "keymap.json"); MaxKB = 128 },
        @{ Name = "Sublime Text"; Category = "Editors"; RestorableDir = "app-configs\SublimeText"; ProbeDirs = @("$env:APPDATA\Sublime Text\Packages\User", "$env:APPDATA\Sublime Text 3\Packages\User"); IncludeFiles = @("Preferences.sublime-settings", "Default (Windows).sublime-keymap"); MaxKB = 128 },
        @{ Name = "Helix Editor"; Category = "Editors"; RestorableDir = "app-configs\Helix"; ProbeDirs = @("$env:APPDATA\helix"); IncludeFiles = @("config.toml", "languages.toml"); MaxKB = 128 },
        @{ Name = "Notepad++"; Category = "Editors"; RestorableDir = "app-configs\NotepadPP"; ProbeDirs = @("$env:APPDATA\Notepad++"); IncludeFiles = @("config.xml", "shortcuts.xml"); ExcludeLineRegex = '(?i)(FindHistory|History|Session|File\s+filename=)'; MaxKB = 256 },

        # Productivity, Launchers & Window Managers
        @{ Name = "Microsoft PowerToys"; Category = "Productivity"; RestorableDir = "app-configs\PowerToys"; ProbeDirs = @("$env:LOCALAPPDATA\Microsoft\PowerToys"); IncludeFiles = @("settings.json", "AlwaysOnTop\settings.json", "ColorPicker\settings.json", "CropAndLock\settings.json", "FancyZones\settings.json", "FancyZones\applied-layouts.json", "Keyboard Manager\settings.json", "Keyboard Manager\default.json", "PowerToys Run\settings.json", "TextExtractor\settings.json", "PastePlain\settings.json", "AdvancedPaste\settings.json"); MaxKB = 256 },
        @{ Name = "Everything Search"; Category = "Productivity"; RestorableDir = "app-configs\Everything"; ProbeDirs = @("$env:APPDATA\Everything"); IncludeFiles = @("Everything.ini"); ExcludeLineRegex = '(?i)(search_history|run_history|last_search)'; MaxKB = 256 },
        @{ Name = "Flow Launcher"; Category = "Productivity"; RestorableDir = "app-configs\FlowLauncher"; ProbeDirs = @("$env:APPDATA\FlowLauncher\Settings"); IncludeFiles = @("Settings.json"); MaxKB = 128 },
        @{ Name = "GlazeWM"; Category = "Productivity"; RestorableDir = "app-configs\GlazeWM"; ProbeDirs = @("$env:USERPROFILE\.glzr\glazewm"); IncludeFiles = @("config.yaml", "config.yml"); MaxKB = 128 },
        @{ Name = "Komorebi"; Category = "Productivity"; RestorableDir = "app-configs\Komorebi"; ProbeDirs = @("$env:USERPROFILE"); IncludeFiles = @("komorebi.json", "komorebi.bar.json", "whkdrc", ".config\whkdrc"); MaxKB = 128 },
        @{ Name = "AutoHotkey Scripts"; Category = "Productivity"; RestorableDir = "app-configs\AutoHotkey"; ProbeDirs = @("$env:USERPROFILE\Documents\AutoHotkey"); IncludeGlobs = @("*.ahk"); MaxKB = 128 },
        @{ Name = "TranslucentTB"; Category = "Productivity"; RestorableDir = "app-configs\TranslucentTB"; ProbeDirs = @("$env:LOCALAPPDATA\Packages\28017CharlesMilette.TranslucentTB_v826wp6bftszj\RoamingState", "$env:APPDATA\TranslucentTB"); IncludeFiles = @("settings.json"); MaxKB = 64 },
        @{ Name = "FanControl"; Category = "Hardware"; RestorableDir = "app-configs\FanControl"; ProbeDirs = @("$env:ProgramFiles\FanControl\Configurations", "$env:APPDATA\FanControl"); IncludeGlobs = @("*.json"); MaxKB = 128 },

        # Capture, Audio, Media & Performance
        @{ Name = "OBS Studio"; Category = "Media"; RestorableDir = "app-configs\OBS-Profiles"; ProbeDirs = @("$env:APPDATA\obs-studio\basic\profiles"); SubdirGlob = @("basic.ini", "streamEncoder.json"); ExcludeFilesRegex = '(?i)(service\.json|streamkey)'; MaxKB = 128 },
        @{ Name = "Greenshot"; Category = "Media"; RestorableDir = "app-configs\Greenshot"; ProbeDirs = @("$env:APPDATA\Greenshot"); IncludeFiles = @("Greenshot.ini"); ExcludeLineRegex = '(?i)(token|secret|key|pass|oauth|imgur)'; MaxKB = 128 },
        @{ Name = "Flameshot"; Category = "Media"; RestorableDir = "app-configs\Flameshot"; ProbeDirs = @("$env:APPDATA\flameshot"); IncludeFiles = @("flameshot.ini"); MaxKB = 64 },
        @{ Name = "Equalizer APO"; Category = "Audio"; RestorableDir = "app-configs\EqualizerAPO"; ProbeDirs = @("$env:ProgramFiles\EqualizerAPO\config"); IncludeGlobs = @("*.txt"); MaxKB = 128 },
        @{ Name = "RivaTuner Statistics Server (RTSS)"; Category = "Performance"; RestorableDir = "app-configs\RTSS-Profiles"; ProbeDirs = @("${env:ProgramFiles(x86)}\RivaTuner Statistics Server\Profiles"); IncludeGlobs = @("*"); MaxKB = 128 },
        @{ Name = "MSI Afterburner"; Category = "Performance"; RestorableDir = "app-configs\MSIAfterburner"; ProbeDirs = @("${env:ProgramFiles(x86)}\MSI Afterburner\Profiles"); IncludeGlobs = @("*.cfg"); MaxKB = 128 },
        @{ Name = "mpv Player"; Category = "Media"; RestorableDir = "app-configs\mpv"; ProbeDirs = @("$env:APPDATA\mpv"); IncludeFiles = @("mpv.conf", "input.conf"); MaxKB = 128 },
        @{ Name = "VLC Media Player"; Category = "Media"; RestorableDir = "app-configs\VLC"; ProbeDirs = @("$env:APPDATA\vlc"); IncludeFiles = @("vlcrc"); ExcludeLineRegex = '(?i)(recently-played|mru|recent)'; MaxKB = 256 },
        @{ Name = "XnViewMP"; Category = "Media"; RestorableDir = "app-configs\XnViewMP"; ProbeDirs = @("$env:APPDATA\XnViewMP"); IncludeFiles = @("xnview.ini"); ExcludeSectionsRegex = '(?i)^(History|Recent|OpenWith|Cache)'; ExcludeLineRegex = '(?i)(Recent|LastDir|History)'; MaxKB = 256 },

        # Downloads & Emulation
        @{ Name = "qBittorrent"; Category = "Downloads"; RestorableDir = "app-configs\qBittorrent"; ProbeDirs = @("$env:APPDATA\qBittorrent"); IncludeFiles = @("qBittorrent.ini", "categories.json"); ExcludeLineRegex = '(?i)(Password|Auth|Cookie|RSS|WebUI\\Username|WebUI\\Password|Proxy\\Username|Proxy\\Password|Session)'; MaxKB = 256 },
        @{ Name = "RPCS3 Emulator"; Category = "Gaming"; RestorableDir = "app-configs\RPCS3"; ProbeDirs = @("$env:ProgramFiles\RPCS3\config", "$env:APPDATA\rpcs3"); IncludeFiles = @("config.yml"); MaxKB = 128 }
    )

    # Append any user-defined rules from snapshot.local.json
    if ($Config -and $Config.customAppConfigRules) {
        foreach ($cr in $Config.customAppConfigRules) {
            if ($cr.Name -and $cr.ProbeDirs) {
                $rules += @{
                    Name              = $cr.Name
                    Category          = if ($cr.Category) { $cr.Category } else { "Custom" }
                    RestorableDir     = if ($cr.RestorableDir) { $cr.RestorableDir } else { "app-configs\" + ($cr.Name -replace '[^A-Za-z0-9_-]+', '-') }
                    ProbeDirs         = @($cr.ProbeDirs | ForEach-Object { [Environment]::ExpandEnvironmentVariables($_) })
                    IncludeFiles      = if ($cr.IncludeFiles) { @($cr.IncludeFiles) } else { @() }
                    IncludeGlobs      = if ($cr.IncludeGlobs) { @($cr.IncludeGlobs) } else { @("*.json", "*.ini", "*.toml", "*.yml", "*.yaml", "*.conf") }
                    ExcludeLineRegex  = if ($cr.ExcludeLineRegex) { $cr.ExcludeLineRegex } else { "" }
                    MaxKB             = if ($cr.MaxKB) { [int]$cr.MaxKB } else { 128 }
                }
            }
        }
    }

    return $rules
}

function Resolve-AppRuleFiles {
    param(
        [hashtable]$Rule,
        [PSCustomObject]$Config
    )

    $maxKB = if ($Rule.MaxKB) { [int]$Rule.MaxKB } elseif ($Config.maxConfigFileKB) { [int]$Config.maxConfigFileKB } else { 128 }
    $foundFiles = New-Object System.Collections.Generic.List[object]
    $matchedRoots = New-Object System.Collections.Generic.List[string]

    foreach ($rawDir in $Rule.ProbeDirs) {
        if (-not $rawDir) { continue }
        $dir = [Environment]::ExpandEnvironmentVariables($rawDir)
        if (-not (Test-Path -LiteralPath $dir)) { continue }
        $matchedRoots.Add($dir)

        if ($Rule.SubdirGlob) {
            Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
                $subName = $_.Name
                foreach ($rel in $Rule.SubdirGlob) {
                    $fp = Join-Path $_.FullName $rel
                    if (Test-IsLikelyTextFile -Path $fp -MaxFileKB $maxKB) {
                        $foundFiles.Add(@{ FullPath = $fp; RelPath = "$subName\$rel" })
                    }
                }
            }
            continue
        }

        if ($Rule.IncludeFiles -and $Rule.IncludeFiles.Count -gt 0) {
            foreach ($rel in $Rule.IncludeFiles) {
                $fp = Join-Path $dir $rel
                if (Test-IsLikelyTextFile -Path $fp -MaxFileKB $maxKB) {
                    $foundFiles.Add(@{ FullPath = $fp; RelPath = $rel })
                }
            }
            if ($Rule.SingleMatch -and $foundFiles.Count -gt 0) { break }
        } elseif ($Rule.IncludeGlobs -and $Rule.IncludeGlobs.Count -gt 0) {
            foreach ($glob in $Rule.IncludeGlobs) {
                Get-ChildItem -LiteralPath $dir -Filter $glob -File -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
                    if ($Rule.ExcludeFilesRegex -and $_.Name -match $Rule.ExcludeFilesRegex) { return }
                    if ($_.Name -match '(?i)(secret|token|auth|cred|pass|key|cookie|history|session|login|wallet|license|uploader|service\.json|oauth|cache)') { return }
                    if (Test-IsLikelyTextFile -Path $_.FullName -MaxFileKB $maxKB) {
                        $foundFiles.Add(@{ FullPath = $_.FullName; RelPath = $_.Name })
                    }
                }
            }
        }
    }

    return @{ MatchedRoots = ($matchedRoots | Select-Object -Unique); Files = $foundFiles }
}

function Get-DynamicDiscoveredAppConfigs {
    param(
        [PSCustomObject]$Config,
        [string[]]$AlreadyHandledDirs = @()
    )

    $results = New-Object System.Collections.Generic.List[object]
    if ($Config -and ($Config.autoDiscoverAppConfigs -eq $false)) { return $results }

    $maxKB = if ($Config -and $Config.maxConfigFileKB) { [int]$Config.maxConfigFileKB } else { 128 }
    $handledSet = New-Object 'System.Collections.Generic.HashSet[string]' ([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($hd in $AlreadyHandledDirs) {
        if ($hd) {
            try { [void]$handledSet.Add((Resolve-Path -LiteralPath $hd -ErrorAction Stop).Path.TrimEnd('\')) } catch { [void]$handledSet.Add($hd.TrimEnd('\')) }
        }
    }

    $skipDirs = if ($Config -and $Config.excludeAppConfigNames) { @($Config.excludeAppConfigNames) } else { @() }
    $allowedConfigNames = '^(settings|config|preferences|keybindings|hotkeys|shortcuts|layout|layouts|user|options|profile)\.(json|ini|toml|ya?ml|conf|cfg)$|^[^\.]+\.conf$'
    $blockedFileRegex = '(?i)(secret|token|auth|cred|pass|pwd|key|cookie|history|session|login|wallet|license|uploader|service\.json|oauth|cache|telemetry|state\.vscdb|lock|recent|backup)'

    $scanRoots = New-Object System.Collections.Generic.List[object]
    foreach ($r in @(
        @{ Base = "$env:APPDATA"; Label = "AppData\Roaming" },
        @{ Base = "$env:LOCALAPPDATA"; Label = "AppData\Local" },
        @{ Base = "$env:USERPROFILE\.config"; Label = ".config" }
    )) {
        if (Test-Path -LiteralPath $r.Base) { $scanRoots.Add($r) }
    }
    if ($Config -and $Config.extraConfigDirs) {
        foreach ($ec in $Config.extraConfigDirs) {
            if ($ec) {
                $exp = [Environment]::ExpandEnvironmentVariables($ec)
                if (Test-Path -LiteralPath $exp) {
                    $scanRoots.Add(@{ Base = $exp; Label = "Custom"; Direct = $true })
                }
            }
        }
    }

    $discoveredCount = 0
    foreach ($root in $scanRoots) {
        if ($discoveredCount -ge 40) { break }

        if ($root.Direct) {
            $appDirs = @(Get-Item -LiteralPath $root.Base -ErrorAction SilentlyContinue)
        } else {
            $appDirs = @(Get-ChildItem -LiteralPath $root.Base -Directory -ErrorAction SilentlyContinue | Sort-Object Name)
        }

        foreach ($appDir in $appDirs) {
            if ($discoveredCount -ge 40) { break }
            if ($skipDirs -contains $appDir.Name) { continue }
            if ($appDir.Name -match '(?i)(cache|temp|logs|crash|nvidia|amd|intel|squirrel|electron|cef|updater)') { continue }

            $fullAppDir = $appDir.FullName.TrimEnd('\')
            $alreadyCovered = $false
            foreach ($h in $handledSet) {
                if ($fullAppDir -eq $h -or $fullAppDir.StartsWith("$h\", [System.StringComparison]::OrdinalIgnoreCase) -or $h.StartsWith("$fullAppDir\", [System.StringComparison]::OrdinalIgnoreCase)) {
                    $alreadyCovered = $true
                    break
                }
            }
            if ($alreadyCovered) { continue }

            $matchedFiles = New-Object System.Collections.Generic.List[object]
            Get-ChildItem -LiteralPath $fullAppDir -Depth 1 -File -ErrorAction SilentlyContinue | Sort-Object FullName | ForEach-Object {
                if ($matchedFiles.Count -ge 5) { return }
                if ($_.Directory.Name -match '(?i)(cache|gpucache|code cache|logs|blob_storage|indexeddb|local storage|temp|crash)') { return }
                if ($_.Name -match $blockedFileRegex) { return }
                if ($root.Direct -or ($_.Name -match $allowedConfigNames)) {
                    if (Test-IsLikelyTextFile -Path $_.FullName -MaxFileKB $maxKB) {
                        $rel = $_.FullName.Substring($fullAppDir.Length).TrimStart('\')
                        $matchedFiles.Add(@{ FullPath = $_.FullName; RelPath = $rel })
                    }
                }
            }

            if ($matchedFiles.Count -gt 0) {
                $discoveredCount++
                $results.Add(@{
                    AppName     = $appDir.Name
                    SourceLabel = $root.Label
                    RootPath    = $fullAppDir
                    Files       = $matchedFiles
                })
            }
        }
    }

    return $results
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
