<#
.SYNOPSIS
    Dynamic, zero-secret Windows system, app, dev-toolchain, and config inventory generator.
.DESCRIPTION
    Works on any Windows 10/11 PC without hardcoded drive letters, usernames, or private paths.
    Outputs organized .txt + package export files into <OutDir>\text-snapshots\.
#>

[CmdletBinding()]
param(
    [string]$OutDir = "",
    [string]$ConfigPath = "",
    [ValidateSet("Full", "Developer", "Creator", "Minimal", "")]
    [string]$Role = ""
)

$ErrorActionPreference = "Continue"
$ProgressPreference = "SilentlyContinue"

$scriptRoot = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $scriptRoot "Common-Helpers.ps1")

$repoRoot = Get-RepoRoot -ScriptDir $scriptRoot
$config = Get-SnapshotConfig -RepoRoot $repoRoot -CustomConfigPath $ConfigPath
$effectiveRole = if ($Role) { $Role } elseif ($config.role) { $config.role } else { "Full" }
$caps = Get-RoleCapabilities -Role $effectiveRole
$secretPattern = $config.secretKeyRegex

if (-not $OutDir) {
    $OutDir = Join-Path (Join-Path $repoRoot $config.outputRoot) ("$env:COMPUTERNAME-" + (Get-Date -Format "yyyy-MM-dd"))
}

$textDir = Join-Path $OutDir "text-snapshots"
$subfolders = @(
    "01-system-and-hardware",
    "02-installed-apps",
    "03-drives-and-third-party",
    "04-dev-and-toolchains",
    "05-browsers-and-windows-ui",
    "06-calibrated-app-settings",
    "07-projects-and-config-map"
)
foreach ($sf in $subfolders) {
    New-Item -ItemType Directory -Path (Join-Path $textDir $sf) -Force | Out-Null
}

$timestamp = Get-Date -Format "yyyy-MM-dd HH:mm:ss zzz"

function Save-SnapshotText {
    param([string]$Subfolder, [string]$FileName, [System.Text.StringBuilder]$Builder)
    $path = Join-Path (Join-Path $textDir $Subfolder) $FileName
    Save-Utf8NoBomText -Path $path -Content $Builder.ToString()
    return $path
}

# ==============================================================================
# 1. SYSTEM, HARDWARE, DISKS, POWER & STARTUP
# ==============================================================================
Write-Host "[1/7] Capturing System, Hardware, Disks, Power & Startup..."
$sb1 = [System.Text.StringBuilder]::new()
[void]$sb1.AppendLine("SNAPSHOT 01: SYSTEM, HARDWARE, DISKS, POWER & STARTUP")
[void]$sb1.AppendLine("Generated: $timestamp | Computer: $env:COMPUTERNAME | User: $env:USERNAME")

[void]$sb1.Append((Write-SectionHeader "COMPUTER, OS, CPU, GPU & DISPLAY"))
$cs = Get-CimInstance Win32_ComputerSystem -ErrorAction SilentlyContinue
$os = Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue
$cpu = Get-CimInstance Win32_Processor -ErrorAction SilentlyContinue
$gpus = Get-CimInstance Win32_VideoController -ErrorAction SilentlyContinue
$bios = Get-CimInstance Win32_BIOS -ErrorAction SilentlyContinue

if ($cs) {
    [void]$sb1.AppendLine("Manufacturer : $($cs.Manufacturer)")
    [void]$sb1.AppendLine("Model        : $($cs.Model)")
    [void]$sb1.AppendLine("RAM (GB)     : $([math]::Round($cs.TotalPhysicalMemory / 1GB, 2))")
}
if ($os) {
    [void]$sb1.AppendLine("OS           : $($os.Caption) ($($os.OSArchitecture))")
    [void]$sb1.AppendLine("OS Version   : $($os.Version) Build $($os.BuildNumber)")
    [void]$sb1.AppendLine("OS Installed : $($os.InstallDate)")
}
if ($bios) {
    [void]$sb1.AppendLine("BIOS Version : $($bios.SMBIOSBIOSVersion) ($($bios.ReleaseDate))")
}
foreach ($c in $cpu) {
    [void]$sb1.AppendLine("CPU          : $($c.Name.Trim()) ($($c.NumberOfCores) cores / $($c.NumberOfLogicalProcessors) threads)")
}
foreach ($g in $gpus) {
    [void]$sb1.AppendLine("GPU          : $($g.Name) | Driver: $($g.DriverVersion) | Mode: $($g.CurrentHorizontalResolution)x$($g.CurrentVerticalResolution) @ $($g.CurrentRefreshRate)Hz")
}

[void]$sb1.Append((Write-SectionHeader "PHYSICAL DISKS & VOLUMES"))
[void]$sb1.AppendLine((Get-PhysicalDisk -ErrorAction SilentlyContinue | Select-Object FriendlyName, MediaType, BusType, HealthStatus, @{N='SizeGB';E={[math]::Round($_.Size/1GB,1)}} | Format-Table -AutoSize | Out-String))
[void]$sb1.AppendLine((Get-Volume -ErrorAction SilentlyContinue | Where-Object { $_.DriveLetter -or $_.Size -gt 0 } | Select-Object DriveLetter, FriendlyName, FileSystemType, @{N='FreeGB';E={[math]::Round($_.SizeRemaining/1GB,1)}}, @{N='TotalGB';E={[math]::Round($_.Size/1GB,1)}} | Format-Table -AutoSize | Out-String))
[void]$sb1.AppendLine((Get-Partition -ErrorAction SilentlyContinue | Select-Object DiskNumber, PartitionNumber, DriveLetter, Type, @{N='SizeGB';E={[math]::Round($_.Size/1GB,1)}} | Format-Table -AutoSize | Out-String))

[void]$sb1.Append((Write-SectionHeader "WINDOWS LICENSE STATUS"))
$lic = Get-CimInstance SoftwareLicensingProduct -ErrorAction SilentlyContinue | Where-Object { $_.PartialProductKey -and $_.ApplicationID -eq '55c92734-d682-4d71-983e-d6ec3f16059f' }
foreach ($l in $lic) {
    [void]$sb1.AppendLine("Name: $($l.Name) | Status: $($l.LicenseStatus) (1=Licensed) | PartialKey: $($l.PartialProductKey)")
}

[void]$sb1.Append((Write-SectionHeader "SAVED WI-FI SSID PROFILES (NAMES ONLY - NO PASSWORDS)"))
[void]$sb1.AppendLine((netsh wlan show profiles 2>$null | Out-String))

[void]$sb1.Append((Write-SectionHeader "HOSTS FILE (NON-COMMENT ENTRIES)"))
$hostsPath = "$env:SystemRoot\System32\drivers\etc\hosts"
if (Test-Path -LiteralPath $hostsPath) {
    $hostsLines = Get-Content -LiteralPath $hostsPath -ErrorAction SilentlyContinue | Where-Object { $_ -and $_ -notmatch '^\s*#' }
    if ($hostsLines) { $hostsLines | ForEach-Object { [void]$sb1.AppendLine($_) } }
    else { [void]$sb1.AppendLine("(No custom host entries)") }
}

[void]$sb1.Append((Write-SectionHeader "INSTALLED PRINTERS"))
$printers = Get-Printer -ErrorAction SilentlyContinue | Select-Object Name, DriverName, PortName, Shared
if ($printers) { [void]$sb1.AppendLine(($printers | Format-Table -AutoSize | Out-String)) }
else { [void]$sb1.AppendLine("(No printers or Get-Printer unavailable)") }

[void]$sb1.Append((Write-SectionHeader "ENABLED WINDOWS OPTIONAL FEATURES (NON-DEFAULT / KEY CAPABILITIES)"))
try {
    $winFeatures = Get-WindowsOptionalFeature -Online -ErrorAction Stop | Where-Object {
        $_.State -eq 'Enabled' -and $_.FeatureName -match '(?i)(WSL|VirtualMachine|Hyper-V|Containers|Sandbox|NetFx|Telnet|TFTP|OpenSSH|IIS|SMB)'
    } | Select-Object FeatureName, State | Sort-Object FeatureName
    if ($winFeatures) { [void]$sb1.AppendLine(($winFeatures | Format-Table -AutoSize | Out-String)) }
    else { [void]$sb1.AppendLine("(None matched or requires elevation)") }
} catch {
    [void]$sb1.AppendLine("(Requires Administrator privileges to query Windows Optional Features)")
}

[void]$sb1.Append((Write-SectionHeader "STARTUP COMMANDS"))
[void]$sb1.AppendLine((Get-CimInstance Win32_StartupCommand -ErrorAction SilentlyContinue | Select-Object Name, Location, Command | Format-List | Out-String))

[void]$sb1.Append((Write-SectionHeader "NON-MICROSOFT SCHEDULED TASKS"))
$tasks = Get-ScheduledTask -ErrorAction SilentlyContinue | Where-Object { $_.TaskPath -notlike '\Microsoft\*' } | Select-Object TaskPath, TaskName, State
[void]$sb1.AppendLine(($tasks | Format-Table -AutoSize | Out-String -Width 220))

[void]$sb1.Append((Write-SectionHeader "NON-WINDOWS AUTO-START SERVICES"))
$sysRootRegex = [regex]::Escape(($env:SystemRoot.TrimEnd('\') + "\System32\"))
$svcs = Get-CimInstance Win32_Service -ErrorAction SilentlyContinue | Where-Object {
    $_.PathName -and $_.PathName -notmatch "(?i)$sysRootRegex" -and $_.StartMode -eq 'Auto'
} | Select-Object Name, DisplayName, State, PathName
[void]$sb1.AppendLine(($svcs | Format-List | Out-String))

[void](Save-SnapshotText "01-system-and-hardware" "system-disks-power-startup.txt" $sb1)

# ==============================================================================
# 2. INSTALLED APPS & PACKAGE MANAGERS (WINGET / SCOOP / CHOCO)
# ==============================================================================
if ($caps.Apps) {
Write-Host "[2/7] Capturing Installed Apps & Package Manager Exports..."
$sb2 = [System.Text.StringBuilder]::new()
[void]$sb2.AppendLine("SNAPSHOT 02: INSTALLED APPLICATIONS, STORE PACKAGES & PACKAGE MANAGERS")
[void]$sb2.AppendLine("Generated: $timestamp")

$regPaths = @(
    "HKLM:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKLM:\SOFTWARE\WOW6432Node\Microsoft\Windows\CurrentVersion\Uninstall\*",
    "HKCU:\SOFTWARE\Microsoft\Windows\CurrentVersion\Uninstall\*"
)
$apps = Get-ItemProperty $regPaths -ErrorAction SilentlyContinue |
    Where-Object { $_.DisplayName } |
    Select-Object DisplayName, DisplayVersion, Publisher, InstallDate, InstallLocation |
    Sort-Object DisplayName -Unique

[void]$sb2.Append((Write-SectionHeader "DESKTOP PROGRAMS FROM WINDOWS REGISTRY ($($apps.Count) entries)"))
[void]$sb2.AppendLine(($apps | Format-Table -AutoSize -Wrap | Out-String -Width 240))

[void]$sb2.Append((Write-SectionHeader "PROGRAM FILES & APPDATA\LOCAL\PROGRAMS FOLDERS"))
foreach ($dir in @("$env:ProgramFiles", "${env:ProgramFiles(x86)}", "$env:LOCALAPPDATA\Programs")) {
    if (-not $dir) { continue }
    [void]$sb2.AppendLine("--- $dir ---")
    if (Test-Path -LiteralPath $dir) {
        Get-ChildItem -LiteralPath $dir -Directory -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
            [void]$sb2.AppendLine("  $($_.Name)  (Modified: $($_.LastWriteTime.ToString('yyyy-MM-dd')))")
        }
    }
    [void]$sb2.AppendLine("")
}

[void]$sb2.Append((Write-SectionHeader "MICROSOFT STORE / APPX PACKAGES (NON-FRAMEWORK)"))
$appx = Get-AppxPackage -ErrorAction SilentlyContinue | Where-Object {
    -not $_.IsFramework -and $_.Name -notmatch '^Microsoft\.VCLibs|^Microsoft\.NET\.|^Microsoft\.UI\.Xaml|^Microsoft\.WindowsAppRuntime'
} | Select-Object Name, Version, Publisher | Sort-Object Name
[void]$sb2.AppendLine(($appx | Format-Table -AutoSize | Out-String -Width 220))

$wingetJson = Join-Path (Join-Path $textDir "02-installed-apps") "winget-export.json"
if (Test-CommandExists "winget") {
    [void]$sb2.Append((Write-SectionHeader "WINGET LIST (SOURCE: WINGET)"))
    $wgList = Invoke-ExternalSafe -FilePath "winget.exe" -Arguments @("list", "--disable-interactivity", "--accept-source-agreements", "--source", "winget") -TimeoutMs 60000
    [void]$sb2.AppendLine($wgList.Output)
    [void](Invoke-ExternalSafe -FilePath "winget.exe" -Arguments @("export", "-o", $wingetJson, "--disable-interactivity", "--accept-source-agreements", "--source", "winget") -TimeoutMs 60000)
}

if (Test-CommandExists "scoop") {
    [void]$sb2.Append((Write-SectionHeader "SCOOP PACKAGES"))
    $scoopRes = Invoke-ExternalSafe -FilePath "scoop" -Arguments @("export") -TimeoutMs 30000
    $scoopJson = Join-Path (Join-Path $textDir "02-installed-apps") "scoop-export.json"
    if ($scoopRes.Output -and -not $scoopRes.TimedOut) {
        Save-Utf8NoBomText -Path $scoopJson -Content $scoopRes.Output
        [void]$sb2.AppendLine("Saved scoop export to scoop-export.json")
    }
    $scoopList = Invoke-ExternalSafe -FilePath "scoop" -Arguments @("list") -TimeoutMs 30000
    [void]$sb2.AppendLine($scoopList.Output)
}

if (Test-CommandExists "choco") {
    [void]$sb2.Append((Write-SectionHeader "CHOCOLATEY PACKAGES"))
    $chocoRes = Invoke-ExternalSafe -FilePath "choco.exe" -Arguments @("list") -TimeoutMs 30000
    [void]$sb2.AppendLine($chocoRes.Output)
    if ($chocoRes.Output -and -not $chocoRes.TimedOut) {
        Save-Utf8NoBomText -Path (Join-Path (Join-Path $textDir "02-installed-apps") "choco-packages.txt") -Content $chocoRes.Output
    }
}

[void](Save-SnapshotText "02-installed-apps" "desktop-and-store-apps.txt" $sb2)
} else {
    Write-Host "[2/7] Skipped Apps module (Role=$($caps.Role))."
}

# ==============================================================================
# 3. DYNAMIC DRIVES, PORTABLE APPS, SHORTCUTS & FONTS
# ==============================================================================
if ($caps.DrivesAndShortcuts) {
Write-Host "[3/7] Capturing Drives, Portable Tools, Shortcuts & Fonts..."
$sb3a = [System.Text.StringBuilder]::new()
[void]$sb3a.AppendLine("SNAPSHOT 03A: ALL FIXED DRIVES, PORTABLE APPS & CUSTOM ROOT FOLDERS")
[void]$sb3a.AppendLine("Generated: $timestamp")

$fixedDrives = Get-DynamicFixedDrives
$sysDrive = if ($env:SystemDrive) { $env:SystemDrive.TrimEnd('\') + "\" } else { "C:\" }
$standardSysRootDirs = @('Windows', 'Program Files', 'Program Files (x86)', 'Users', 'ProgramData', 'PerfLogs', '$Recycle.Bin', '$WinREAgent', 'System Volume Information', 'Recovery', 'OneDriveTemp', 'MSOCache', 'Config.Msi', 'Intel', 'AMD', 'NVIDIA')

foreach ($drv in $fixedDrives) {
    [void]$sb3a.Append((Write-SectionHeader "FIXED DRIVE TOP-LEVEL: $drv"))
    Get-ChildItem -LiteralPath $drv -Force -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
        $sizeStr = if ($_.PSIsContainer) { "<DIR>" } else { "{0:N1} MB" -f ($_.Length / 1MB) }
        [void]$sb3a.AppendLine(("{0,-12} {1,-48} {2}" -f $sizeStr, $_.Name, $_.LastWriteTime.ToString("yyyy-MM-dd HH:mm")))
    }

    if ($drv -ne $sysDrive) {
        # Inspect custom top-level directories on secondary drives (1 level deep, ignoring system folders)
        Get-ChildItem -LiteralPath $drv -Directory -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -notin $config.excludeFolderNames -and $_.Name -notmatch '^\$'
        } | Sort-Object Name | ForEach-Object {
            $subCount = @(Get-ChildItem -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue | Select-Object -First 40).Count
            if ($subCount -gt 0 -and $_.Name -match '(?i)(app|tool|soft|portable|program|game|util|sdk|platform)') {
                [void]$sb3a.AppendLine("  --- Contents of $($_.FullName) (top 40 entries) ---")
                Get-ChildItem -LiteralPath $_.FullName -Force -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 40 | ForEach-Object {
                    $sz = if ($_.PSIsContainer) { "<DIR>" } else { "{0:N1} MB" -f ($_.Length / 1MB) }
                    [void]$sb3a.AppendLine(("    {0,-12} {1}" -f $sz, $_.Name))
                }
            }
        }
    } else {
        [void]$sb3a.Append((Write-SectionHeader "CUSTOM NON-STANDARD DIRECTORIES AT $sysDrive"))
        Get-ChildItem -LiteralPath $sysDrive -Directory -Force -ErrorAction SilentlyContinue | Where-Object {
            $_.Name -notin $standardSysRootDirs -and $_.Name -notmatch '^\$'
        } | Sort-Object Name | ForEach-Object {
            [void]$sb3a.AppendLine("  $($_.FullName)  (Modified: $($_.LastWriteTime.ToString('yyyy-MM-dd')))")
        }
    }
}

# Scan user-configured extra portable app dirs + common portable locations
$portableCandidates = New-Object System.Collections.Generic.List[string]
foreach ($d in @("$env:USERPROFILE\Tools", "$env:USERPROFILE\PortableApps", "$env:LOCALAPPDATA\Microsoft\WinGet\Packages")) {
    if (Test-Path -LiteralPath $d) { $portableCandidates.Add($d) }
}
if ($config.extraPortableAppDirs) {
    foreach ($ep in $config.extraPortableAppDirs) {
        $exp = [Environment]::ExpandEnvironmentVariables($ep)
        if (Test-Path -LiteralPath $exp) { $portableCandidates.Add($exp) }
    }
}
foreach ($pdir in ($portableCandidates | Select-Object -Unique)) {
    [void]$sb3a.Append((Write-SectionHeader "PORTABLE / PACKAGE DIR: $pdir"))
    Get-ChildItem -LiteralPath $pdir -Force -ErrorAction SilentlyContinue | Sort-Object Name | Select-Object -First 100 | ForEach-Object {
        $sz = if ($_.PSIsContainer) { "<DIR>" } else { "{0:N1} MB" -f ($_.Length / 1MB) }
        [void]$sb3a.AppendLine(("{0,-12} {1,-55} {2}" -f $sz, $_.Name, $_.LastWriteTime.ToString("yyyy-MM-dd")))
    }
}

[void](Save-SnapshotText "03-drives-and-third-party" "drives-and-portable-apps.txt" $sb3a)

$sb3b = [System.Text.StringBuilder]::new()
[void]$sb3b.AppendLine("SNAPSHOT 03B: DESKTOP, TASKBAR PINNED, START MENU SHORTCUTS & USER FONTS")
[void]$sb3b.AppendLine("Generated: $timestamp")
$wsh = New-Object -ComObject WScript.Shell
$shortcutRoots = @(
    "$env:USERPROFILE\Desktop",
    "$env:PUBLIC\Desktop",
    "$env:APPDATA\Microsoft\Internet Explorer\Quick Launch\User Pinned\TaskBar",
    "$env:APPDATA\Microsoft\Windows\Start Menu\Programs",
    "$env:ProgramData\Microsoft\Windows\Start Menu\Programs"
)
foreach ($root in $shortcutRoots) {
    if (Test-Path -LiteralPath $root) {
        [void]$sb3b.Append((Write-SectionHeader "SHORTCUTS: $root"))
        Get-ChildItem -LiteralPath $root -Recurse -Filter "*.lnk" -ErrorAction SilentlyContinue | Sort-Object FullName | ForEach-Object {
            try {
                $sc = $wsh.CreateShortcut($_.FullName)
                if ($sc.TargetPath) {
                    $rel = $_.FullName.Substring($root.Length).TrimStart('\')
                    [void]$sb3b.AppendLine("  $rel -> $($sc.TargetPath) $($sc.Arguments)")
                }
            } catch {}
        }
    }
}
[void]$sb3b.Append((Write-SectionHeader "USER-INSTALLED FONTS (%LOCALAPPDATA%\Microsoft\Windows\Fonts)"))
$userFonts = "$env:LOCALAPPDATA\Microsoft\Windows\Fonts"
if (Test-Path -LiteralPath $userFonts) {
    Get-ChildItem -LiteralPath $userFonts -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object { [void]$sb3b.AppendLine("  $($_.Name)") }
} else { [void]$sb3b.AppendLine("(None in user fonts folder)") }
[void](Save-SnapshotText "03-drives-and-third-party" "shortcuts-and-fonts.txt" $sb3b)
} else {
    Write-Host "[3/7] Skipped Drives & Shortcuts module (Role=$($caps.Role))."
}

# ==============================================================================
# 4. DEV TOOLCHAINS, PACKAGES, EDITORS & WSL
# ==============================================================================
if ($caps.DevToolchains) {
Write-Host "[4/7] Capturing Dev Toolchains & Global Packages..."
$sb4 = [System.Text.StringBuilder]::new()
[void]$sb4.AppendLine("SNAPSHOT 04: DEVELOPER TOOLCHAINS, GLOBAL PACKAGES, EDITORS & WSL")
[void]$sb4.AppendLine("Generated: $timestamp")

[void]$sb4.Append((Write-SectionHeader "DETECTED CLI TOOL PATHS"))
$tools = @(
    'git','gh','node','npm','pnpm','yarn','bun','nvm','fnm','volta',
    'python','py','pip','pipx','uv','poetry','conda',
    'rustc','cargo','rustup','go','java','javac','mvn','mvnd','gradle','dotnet',
    'docker','podman','kubectl','terraform','wsl',
    'code','cursor','windsurf','ffmpeg','yt-dlp','mpv','rclone','7z',
    'starship','oh-my-posh','xelatex','pdflatex','wrangler','cf'
)
if ($config.extraCliTools) {
    foreach ($ct in $config.extraCliTools) {
        if ($ct -and ($tools -notcontains $ct)) { $tools += $ct }
    }
}
foreach ($t in $tools) {
    $cmd = Get-Command $t -ErrorAction SilentlyContinue
    if ($cmd) { [void]$sb4.AppendLine(("{0,-14} -> {1}" -f $t, $cmd.Source)) }
}

if (Test-CommandExists "git") {
    [void]$sb4.Append((Write-SectionHeader "GIT VERSION & GLOBAL CONFIG (SECRETS REDACTED)"))
    [void]$sb4.AppendLine((git --version 2>$null))
    (git config --global --list 2>$null | Where-Object { $_ -notmatch $secretPattern }) | ForEach-Object { [void]$sb4.AppendLine($_) }
}
if (Test-CommandExists "gh") {
    [void]$sb4.Append((Write-SectionHeader "GITHUB CLI EXTENSIONS"))
    [void]$sb4.AppendLine((gh extension list 2>$null | Out-String))
}
if (Test-CommandExists "node") {
    [void]$sb4.Append((Write-SectionHeader "NODE / NVM / FNM / NPM / PNPM / BUN GLOBAL PACKAGES"))
    [void]$sb4.AppendLine("Node: $(node -v 2>$null)")
    if (Test-CommandExists "nvm") { [void]$sb4.AppendLine((nvm list 2>$null | Out-String)) }
    if (Test-CommandExists "fnm") { [void]$sb4.AppendLine((fnm list 2>$null | Out-String)) }
    if (Test-CommandExists "npm") { [void]$sb4.AppendLine("--- npm global ---"); [void]$sb4.AppendLine((npm list -g --depth=0 2>$null | Out-String)) }
    if (Test-CommandExists "pnpm") { [void]$sb4.AppendLine("--- pnpm global ---"); [void]$sb4.AppendLine((pnpm list -g --depth=0 2>$null | Out-String)) }
    if (Test-CommandExists "bun") { [void]$sb4.AppendLine("--- bun global ---"); [void]$sb4.AppendLine((bun pm ls -g 2>$null | Out-String)) }
}
if (Test-CommandExists "python") {
    [void]$sb4.Append((Write-SectionHeader "PYTHON / PIP / PIPX / UV TOOLS"))
    [void]$sb4.AppendLine("Python: $(python --version 2>&1)")
    if (Test-CommandExists "py") { [void]$sb4.AppendLine((py -0p 2>$null | Out-String)) }
    if (Test-CommandExists "pipx") { [void]$sb4.AppendLine("--- pipx list ---"); [void]$sb4.AppendLine((pipx list --short 2>$null | Out-String)) }
    if (Test-CommandExists "uv") { [void]$sb4.AppendLine("--- uv tool list ---"); [void]$sb4.AppendLine((uv tool list 2>$null | Out-String)) }
    if (Test-CommandExists "pip") { [void]$sb4.AppendLine("--- pip list ---"); [void]$sb4.AppendLine((pip list 2>$null | Out-String)) }
}
if (Test-CommandExists "cargo") {
    [void]$sb4.Append((Write-SectionHeader "RUST TOOLCHAINS & CARGO BINARIES"))
    [void]$sb4.AppendLine((rustc --version 2>$null))
    if (Test-CommandExists "rustup") { [void]$sb4.AppendLine((rustup toolchain list 2>$null | Out-String)) }
    [void]$sb4.AppendLine((cargo install --list 2>$null | Out-String))
}
if (Test-CommandExists "go") {
    [void]$sb4.Append((Write-SectionHeader "GO VERSION & BINARIES"))
    [void]$sb4.AppendLine((go version 2>$null))
    $goPath = go env GOPATH 2>$null
    if ($goPath) {
        $goBin = Join-Path $goPath "bin"
        if (Test-Path -LiteralPath $goBin) { Get-ChildItem -LiteralPath $goBin -ErrorAction SilentlyContinue | ForEach-Object { [void]$sb4.AppendLine("  $($_.Name)") } }
    }
}
if (Test-CommandExists "java") {
    [void]$sb4.Append((Write-SectionHeader "JAVA & MAVEN"))
    [void]$sb4.AppendLine((java -version 2>&1 | Out-String))
    if (Test-CommandExists "mvn") { [void]$sb4.AppendLine((mvn -version 2>$null | Out-String)) }
}
if (Test-CommandExists "dotnet") {
    [void]$sb4.Append((Write-SectionHeader ".NET SDKS & GLOBAL TOOLS"))
    [void]$sb4.AppendLine((dotnet --list-sdks 2>$null | Out-String))
    [void]$sb4.AppendLine((dotnet tool list -g 2>$null | Out-String))
}
foreach ($editorCmd in @("code", "cursor", "windsurf")) {
    if (Test-CommandExists $editorCmd) {
        [void]$sb4.Append((Write-SectionHeader "EDITOR EXTENSIONS: $editorCmd"))
        [void]$sb4.AppendLine((& $editorCmd --list-extensions --show-versions 2>$null | Out-String))
    }
}
$jbDir = "$env:APPDATA\JetBrains"
if (Test-Path -LiteralPath $jbDir) {
    [void]$sb4.Append((Write-SectionHeader "JETBRAINS IDE PROFILES"))
    Get-ChildItem -LiteralPath $jbDir -Directory -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
        [void]$sb4.AppendLine("  $($_.Name)")
    }
}
if (Test-CommandExists "wsl") {
    [void]$sb4.Append((Write-SectionHeader "WSL DISTRIBUTIONS"))
    $wslOut = ((wsl --list --verbose 2>$null | Out-String) -replace "`0", "").Trim()
    [void]$sb4.AppendLine($wslOut)
}
[void](Save-SnapshotText "04-dev-and-toolchains" "languages-packages-vscode-wsl.txt" $sb4)
} else {
    Write-Host "[4/7] Skipped Dev Toolchains module (Role=$($caps.Role))."
}

# ==============================================================================
# 5. BROWSER EXTENSIONS, DEFAULT BROWSER, PATH & ENV VARS
# ==============================================================================
if ($caps.BrowsersAndPath) {
Write-Host "[5/7] Capturing Browser Extensions, PATH & Environment Variables..."
$sb5 = [System.Text.StringBuilder]::new()
[void]$sb5.AppendLine("SNAPSHOT 05: BROWSER EXTENSIONS, DEFAULT APPS, PATH & ENVIRONMENT VARIABLES")
[void]$sb5.AppendLine("Generated: $timestamp")

[void]$sb5.Append((Write-SectionHeader "DEFAULT BROWSER ASSOCIATION"))
foreach ($proto in @("http", "https")) {
    $uc = "HKCU:\Software\Microsoft\Windows\Shell\Associations\UrlAssociations\$proto\UserChoice"
    if (Test-Path $uc) {
        $progId = (Get-ItemProperty $uc -ErrorAction SilentlyContinue).ProgId
        [void]$sb5.AppendLine("  $proto -> $progId")
    }
}

[void]$sb5.Append((Write-SectionHeader "BROWSER EXTENSIONS (READ FROM MANIFESTS - NO HISTORY/COOKIES/PASSWORDS)"))
$browserRoots = @(
    @{ Name = "Brave"; Path = "$env:LOCALAPPDATA\BraveSoftware\Brave-Browser\User Data"; SingleProfile = $false },
    @{ Name = "Chrome"; Path = "$env:LOCALAPPDATA\Google\Chrome\User Data"; SingleProfile = $false },
    @{ Name = "Edge"; Path = "$env:LOCALAPPDATA\Microsoft\Edge\User Data"; SingleProfile = $false },
    @{ Name = "Vivaldi"; Path = "$env:LOCALAPPDATA\Vivaldi\User Data"; SingleProfile = $false },
    @{ Name = "Opera"; Path = "$env:APPDATA\Opera Software\Opera Stable"; SingleProfile = $true },
    @{ Name = "Opera GX"; Path = "$env:APPDATA\Opera Software\Opera GX Stable"; SingleProfile = $true },
    @{ Name = "Firefox"; Path = "$env:APPDATA\Mozilla\Firefox"; SingleProfile = $false }
)
foreach ($b in $browserRoots) {
    if (Test-Path -LiteralPath $b.Path) {
        [void]$sb5.AppendLine("[$($b.Name)] -> $($b.Path)")
        if ($b.Name -eq "Firefox") {
            $profDir = Join-Path $b.Path "Profiles"
            if (Test-Path -LiteralPath $profDir) {
                Get-ChildItem -LiteralPath $profDir -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                    $extJson = Join-Path $_.FullName "extensions.json"
                    if (Test-Path -LiteralPath $extJson) {
                        [void]$sb5.AppendLine("  Profile: $($_.Name)")
                        try {
                            $parsed = Get-Content -LiteralPath $extJson -Raw | ConvertFrom-Json
                            foreach ($addon in $parsed.addons) {
                                if ($addon.type -eq 'extension' -and $addon.location -ne 'app-builtin') {
                                    [void]$sb5.AppendLine("    - $($addon.defaultLocale.name) [$($addon.version)] ($($addon.id)) active=$($addon.active)")
                                }
                            }
                        } catch {}
                    }
                }
            }
        } else {
            $profiles = if ($b.SingleProfile) { @(".") } else {
                @("Default") + (Get-ChildItem -LiteralPath $b.Path -Directory -Filter "Profile *" -ErrorAction SilentlyContinue | Select-Object -ExpandProperty Name)
            }
            foreach ($p in $profiles) {
                $extRoot = if ($p -eq ".") { Join-Path $b.Path "Extensions" } else { Join-Path (Join-Path $b.Path $p) "Extensions" }
                if (Test-Path -LiteralPath $extRoot) {
                    [void]$sb5.AppendLine("  Profile [$p] Extensions:")
                    Get-ChildItem -LiteralPath $extRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                        $extId = $_.Name
                        $verDir = Get-ChildItem -LiteralPath $_.FullName -Directory -ErrorAction SilentlyContinue | Sort-Object Name -Descending | Select-Object -First 1
                        $extName = "(unknown)"
                        $extVer = ""
                        if ($verDir) {
                            $extVer = $verDir.Name
                            $mf = Join-Path $verDir.FullName "manifest.json"
                            if (Test-Path -LiteralPath $mf) {
                                try {
                                    $m = Get-Content -LiteralPath $mf -Raw | ConvertFrom-Json
                                    if ($m.name -and $m.name -notmatch '^__MSG_') { $extName = $m.name }
                                    elseif ($m.action.default_title) { $extName = $m.action.default_title }
                                    elseif ($m.browser_action.default_title) { $extName = $m.browser_action.default_title }
                                    else {
                                        $msgFile = Join-Path $verDir.FullName "_locales\en\messages.json"
                                        if (-not (Test-Path -LiteralPath $msgFile)) { $msgFile = Join-Path $verDir.FullName "_locales\en_US\messages.json" }
                                        if (Test-Path -LiteralPath $msgFile) {
                                            $msgs = Get-Content -LiteralPath $msgFile -Raw | ConvertFrom-Json
                                            $key = ($m.name -replace '^__MSG_|__$', '')
                                            if ($msgs.$key.message) { $extName = $msgs.$key.message }
                                        }
                                    }
                                } catch {}
                            }
                        }
                        [void]$sb5.AppendLine("    - $extName [$extVer] (ID: $extId)")
                    }
                }
            }
        }
        [void]$sb5.AppendLine("")
    }
}

[void]$sb5.Append((Write-SectionHeader "USER & SYSTEM PATH ENTRIES"))
[void]$sb5.AppendLine("--- User PATH ---")
([Environment]::GetEnvironmentVariable("Path", "User") -split ';') | Where-Object { $_ } | ForEach-Object { [void]$sb5.AppendLine("  $_") }
[void]$sb5.AppendLine("--- Machine PATH ---")
([Environment]::GetEnvironmentVariable("Path", "Machine") -split ';') | Where-Object { $_ } | ForEach-Object { [void]$sb5.AppendLine("  $_") }

[void]$sb5.Append((Write-SectionHeader "ENVIRONMENT VARIABLES (SECRETS REDACTED)"))
foreach ($scope in @("User", "Machine")) {
    [void]$sb5.AppendLine("--- $scope ---")
    $vars = [Environment]::GetEnvironmentVariables($scope)
    foreach ($k in ($vars.Keys | Sort-Object)) {
        if ($k -eq "Path") { continue }
        $v = if ($k -match $secretPattern) { "[REDACTED]" } else { $vars[$k] }
        [void]$sb5.AppendLine("  $k = $v")
    }
}
[void](Save-SnapshotText "05-browsers-and-windows-ui" "browsers-extensions-and-path.txt" $sb5)
} else {
    Write-Host "[5/7] Skipped Browsers & PATH module (Role=$($caps.Role))."
}

# ==============================================================================
# 6. CALIBRATED APP & WINDOWS SETTINGS (NON-SECRET)
# ==============================================================================
if ($caps.CalibratedSettings) {
Write-Host "[6/7] Extracting Calibrated App & System Settings (Secrets Excluded)..."
$sb6 = [System.Text.StringBuilder]::new()
[void]$sb6.AppendLine("SNAPSHOT 06: CALIBRATED APP & WINDOWS SETTINGS (NON-SECRET)")
[void]$sb6.AppendLine("Generated: $timestamp")
[void]$sb6.AppendLine("Purpose: Preserves tuned preferences so a new machine behaves and feels like this one.")

# 6.1 Windows UI, Mouse, Keyboard, Explorer, Display DPI, Power Plan
[void]$sb6.Append((Write-SectionHeader "WINDOWS TWEAKS: EXPLORER, THEME, MOUSE, KEYBOARD, DISPLAY"))
foreach ($rk in @(
    @{ Label = "Theme / Personalize"; Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize" },
    @{ Label = "Explorer Advanced"; Path = "HKCU:\Software\Microsoft\Windows\CurrentVersion\Explorer\Advanced" },
    @{ Label = "Mouse Sensitivity & Accel"; Path = "HKCU:\Control Panel\Mouse" },
    @{ Label = "Keyboard Repeat Rate/Delay"; Path = "HKCU:\Control Panel\Keyboard" },
    @{ Label = "Desktop DPI / Metrics"; Path = "HKCU:\Control Panel\Desktop" },
    @{ Label = "Graphics / HwSchMode"; Path = "HKLM:\SYSTEM\CurrentControlSet\Control\GraphicsDrivers" }
)) {
    if (Test-Path $rk.Path) {
        [void]$sb6.AppendLine("--- $($rk.Label) ($($rk.Path)) ---")
        $props = Get-ItemProperty $rk.Path -ErrorAction SilentlyContinue
        $props.PSObject.Properties | Where-Object {
            $_.Name -notmatch '^PS' -and $_.Name -match '^(AppsUseLightTheme|SystemUsesLightTheme|EnableTransparency|ColorPrevalence|Hidden|HideFileExt|ShowSuperHidden|LaunchTo|TaskbarAl|TaskbarDa|TaskbarMn|TaskbarSi|MouseSensitivity|MouseSpeed|MouseThreshold1|MouseThreshold2|KeyboardDelay|KeyboardSpeed|LogPixels|Win8DpiScaling|HwSchMode)$'
        } | ForEach-Object {
            [void]$sb6.AppendLine("  $($_.Name) = $($_.Value)")
        }
    }
}
[void]$sb6.AppendLine("--- Power Plans ---")
[void]$sb6.AppendLine((powercfg /list 2>$null | Out-String))
[void]$sb6.AppendLine("--- Active Power Plan Summary ---")
[void]$sb6.AppendLine((powercfg /q SCHEME_CURRENT 2>$null | Select-String -Pattern 'Power Scheme|Subgroup GUID|Power Setting GUID|Current AC|Current DC' | ForEach-Object { $_.Line } | Out-String))

# 6.2 Windows Terminal
$wtPaths = @(
    "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState\settings.json",
    "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminalPreview_8wekyb3d8bbwe\LocalState\settings.json",
    "$env:LOCALAPPDATA\Microsoft\Windows Terminal\settings.json"
)
foreach ($wtp in $wtPaths) {
    if (Test-Path -LiteralPath $wtp) {
        [void]$sb6.Append((Write-SectionHeader "WINDOWS TERMINAL SETTINGS ($wtp)"))
        (Get-RedactedLines -Path $wtp -SecretRegex $secretPattern) | ForEach-Object { [void]$sb6.AppendLine("  $_") }
    }
}

# 6.3 Starship & WSL Config
foreach ($cfgItem in @(
    @{ Title = "STARSHIP PROMPT CONFIG"; Path = "$env:USERPROFILE\.config\starship.toml" },
    @{ Title = "WSL GLOBAL CONFIG (.wslconfig)"; Path = "$env:USERPROFILE\.wslconfig" }
)) {
    if (Test-Path -LiteralPath $cfgItem.Path) {
        [void]$sb6.Append((Write-SectionHeader $cfgItem.Title))
        (Get-RedactedLines -Path $cfgItem.Path -SecretRegex $secretPattern) | ForEach-Object { [void]$sb6.AppendLine("  $_") }
    }
}

# 6.4 PowerShell Profiles
$psProfiles = @(
    @{ Label = "Windows PowerShell 5.1 Profile"; Path = "$env:USERPROFILE\Documents\WindowsPowerShell\Microsoft.PowerShell_profile.ps1" },
    @{ Label = "PowerShell 7+ Profile"; Path = "$env:USERPROFILE\Documents\PowerShell\Microsoft.PowerShell_profile.ps1" }
)
foreach ($psp in $psProfiles) {
    if (Test-Path -LiteralPath $psp.Path) {
        [void]$sb6.Append((Write-SectionHeader "$($psp.Label) ($($psp.Path))"))
        (Get-RedactedLines -Path $psp.Path -SecretRegex $secretPattern) | ForEach-Object { [void]$sb6.AppendLine("  $_") }
    }
}

# 6.5 RTSS & MSI Afterburner
foreach ($perfDir in @(
    @{ Label = "RIVATUNER STATISTICS SERVER (RTSS) PROFILES"; Path = "${env:ProgramFiles(x86)}\RivaTuner Statistics Server\Profiles" },
    @{ Label = "MSI AFTERBURNER PROFILES"; Path = "${env:ProgramFiles(x86)}\MSI Afterburner\Profiles" }
)) {
    if ($perfDir.Path -and (Test-Path -LiteralPath $perfDir.Path)) {
        [void]$sb6.Append((Write-SectionHeader $perfDir.Label))
        Get-ChildItem -LiteralPath $perfDir.Path -File -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
            [void]$sb6.AppendLine("--- $($_.Name) ---")
            (Get-Content -LiteralPath $_.FullName -ErrorAction SilentlyContinue) | ForEach-Object { [void]$sb6.AppendLine("  $_") }
        }
    }
}

# 6.6 Microsoft PowerToys
$ptRoot = "$env:LOCALAPPDATA\Microsoft\PowerToys"
if (Test-Path -LiteralPath $ptRoot) {
    [void]$sb6.Append((Write-SectionHeader "MICROSOFT POWERTOYS CALIBRATED SETTINGS"))
    $ptFiles = @(
        "settings.json",
        "AlwaysOnTop\settings.json",
        "ColorPicker\settings.json",
        "CropAndLock\settings.json",
        "FancyZones\settings.json",
        "FancyZones\applied-layouts.json",
        "Keyboard Manager\settings.json",
        "Keyboard Manager\default.json",
        "PowerToys Run\settings.json",
        "TextExtractor\settings.json",
        "PastePlain\settings.json",
        "AdvancedPaste\settings.json"
    )
    foreach ($rel in $ptFiles) {
        $fp = Join-Path $ptRoot $rel
        if (Test-Path -LiteralPath $fp) {
            [void]$sb6.AppendLine("--- PowerToys: $rel ---")
            (Get-RedactedLines -Path $fp -SecretRegex $secretPattern) | ForEach-Object { [void]$sb6.AppendLine("  $_") }
        }
    }
}

# 6.7 ShareX (ApplicationConfig + HotkeysConfig only; UploadersConfig excluded!)
$sxDir = "$env:USERPROFILE\Documents\ShareX"
if (Test-Path -LiteralPath $sxDir) {
    [void]$sb6.Append((Write-SectionHeader "SHAREX CALIBRATED SETTINGS (UPLOADERS/SECRETS EXCLUDED)"))
    $pp = Join-Path $sxDir "PersonalPath.cfg"
    $actualSxDir = $sxDir
    if (Test-Path -LiteralPath $pp) {
        $rawPp = (Get-Content -LiteralPath $pp -Raw -ErrorAction SilentlyContinue).Trim()
        [void]$sb6.AppendLine("PersonalPath.cfg -> $rawPp")
        $expanded = [Environment]::ExpandEnvironmentVariables($rawPp)
        if (Test-Path -LiteralPath $expanded) {
            $actualSxDir = $expanded
        } else {
            [void]$sb6.AppendLine("[NOTE] PersonalPath.cfg target does not exist on disk. Export ShareX settings manually (.sxb) from ShareX -> Application settings -> Export/Import.")
        }
    }
    $foundSxConfig = $false
    foreach ($sf in @("ApplicationConfig.json", "HotkeysConfig.json")) {
        $sfPath = Join-Path $actualSxDir $sf
        if (Test-Path -LiteralPath $sfPath) {
            $foundSxConfig = $true
            [void]$sb6.AppendLine("--- ShareX: $sf ---")
            (Get-RedactedLines -Path $sfPath -SecretRegex $secretPattern) | ForEach-Object { [void]$sb6.AppendLine("  $_") }
        }
    }
    if (-not $foundSxConfig) {
        [void]$sb6.AppendLine("(No ApplicationConfig.json or HotkeysConfig.json found at '$actualSxDir'. If using portable ShareX or .sxb backups, save your .sxb export in manual backups before archiving.)")
    }
}

# 6.8 qBittorrent (settings only, auth/RSS/cookies redacted)
$qbDir = "$env:APPDATA\qBittorrent"
if (Test-Path -LiteralPath $qbDir) {
    [void]$sb6.Append((Write-SectionHeader "QBITTORRENT SETTINGS (AUTH/RSS/PASSWORDS REDACTED)"))
    foreach ($qf in @("qBittorrent.ini", "categories.json")) {
        $qfp = Join-Path $qbDir $qf
        if (Test-Path -LiteralPath $qfp) {
            [void]$sb6.AppendLine("--- $qf ---")
            (Get-RedactedLines -Path $qfp -SecretRegex $secretPattern -ExtraSkipRegex '(?i)(Password|Auth|Cookie|RSS|WebUI\\Username|WebUI\\Password|Proxy\\Username|Proxy\\Password|Session)') | ForEach-Object { [void]$sb6.AppendLine("  $_") }
        }
    }
}

# 6.9 OBS Studio (basic.ini & streamEncoder.json ONLY; service.json excluded!)
$obsProfRoot = "$env:APPDATA\obs-studio\basic\profiles"
if (Test-Path -LiteralPath $obsProfRoot) {
    [void]$sb6.Append((Write-SectionHeader "OBS STUDIO PROFILES (STREAM KEYS EXCLUDED)"))
    Get-ChildItem -LiteralPath $obsProfRoot -Directory -ErrorAction SilentlyContinue | ForEach-Object {
        [void]$sb6.AppendLine("=== Profile: $($_.Name) ===")
        foreach ($of in @("basic.ini", "streamEncoder.json")) {
            $ofp = Join-Path $_.FullName $of
            if (Test-Path -LiteralPath $ofp) {
                [void]$sb6.AppendLine("--- $of ---")
                (Get-RedactedLines -Path $ofp -SecretRegex $secretPattern) | ForEach-Object { [void]$sb6.AppendLine("  $_") }
            }
        }
    }
}

# 6.10 IDM Non-License Settings
$idmReg = "HKCU:\Software\DownloadManager"
if (Test-Path $idmReg) {
    [void]$sb6.Append((Write-SectionHeader "INTERNET DOWNLOAD MANAGER (IDM) SETTINGS (LICENSE/EMAIL EXCLUDED)"))
    $props = Get-ItemProperty $idmReg -ErrorAction SilentlyContinue
    $props.PSObject.Properties | Where-Object {
        $_.Name -notmatch '^PS' -and $_.Name -notmatch '(?i)(Serial|Email|FName|LName|Reg|Key|Pass|Auth|Proxy|Cookie|Token|LastCheck|Tip|Update)'
    } | Sort-Object Name | ForEach-Object {
        [void]$sb6.AppendLine("  $($_.Name) = $($_.Value)")
    }
}

# 6.11 Editors (VS Code / Cursor / Windsurf)
foreach ($ed in @(
    @{ Name = "VS CODE"; Dir = "$env:APPDATA\Code\User" },
    @{ Name = "CURSOR"; Dir = "$env:APPDATA\Cursor\User" },
    @{ Name = "WINDSURF"; Dir = "$env:APPDATA\Windsurf\User" }
)) {
    if (Test-Path -LiteralPath $ed.Dir) {
        [void]$sb6.Append((Write-SectionHeader "$($ed.Name) USER SETTINGS & KEYBINDINGS"))
        foreach ($vf in @("settings.json", "keybindings.json")) {
            $vfp = Join-Path $ed.Dir $vf
            if (Test-Path -LiteralPath $vfp) {
                [void]$sb6.AppendLine("--- $vf ---")
                (Get-RedactedLines -Path $vfp -SecretRegex $secretPattern) | ForEach-Object { [void]$sb6.AppendLine("  $_") }
            }
        }
    }
}

# 6.12 Productivity & Audio/Visual Utilities (Everything, Equalizer APO, TranslucentTB, XnViewMP, RPCS3)
$everythingIni = "$env:APPDATA\Everything\Everything.ini"
if (Test-Path -LiteralPath $everythingIni) {
    [void]$sb6.Append((Write-SectionHeader "EVERYTHING SEARCH CONFIG (HISTORY EXCLUDED)"))
    (Get-RedactedLines -Path $everythingIni -SecretRegex $secretPattern -ExtraSkipRegex '(?i)(search_history|run_history|last_search)') | ForEach-Object { [void]$sb6.AppendLine("  $_") }
}

$eqApoCfg = "$env:ProgramFiles\EqualizerAPO\config\config.txt"
if (Test-Path -LiteralPath $eqApoCfg) {
    [void]$sb6.Append((Write-SectionHeader "EQUALIZER APO CONFIG"))
    (Get-Content -LiteralPath $eqApoCfg -ErrorAction SilentlyContinue) | ForEach-Object { [void]$sb6.AppendLine("  $_") }
}

$rpcs3Cfg = "$env:ProgramFiles\RPCS3\config\config.yml"
if (Test-Path -LiteralPath $rpcs3Cfg) {
    [void]$sb6.Append((Write-SectionHeader "RPCS3 GLOBAL CONFIG (config.yml)"))
    (Get-RedactedLines -Path $rpcs3Cfg -SecretRegex $secretPattern) | ForEach-Object { [void]$sb6.AppendLine("  $_") }
}

$xnIni = "$env:APPDATA\XnViewMP\xnview.ini"
if (Test-Path -LiteralPath $xnIni) {
    [void]$sb6.Append((Write-SectionHeader "XNVIEWMP CONFIG (RECENT FILES/HISTORY EXCLUDED)"))
    $lines = Get-Content -LiteralPath $xnIni -ErrorAction SilentlyContinue
    $skipSection = $false
    foreach ($line in $lines) {
        if ($line -match '^\[(.+)\]$') {
            $sec = $Matches[1]
            $skipSection = ($sec -match '(?i)^(History|Recent|OpenWith|Cache)')
        }
        if (-not $skipSection -and $line -notmatch '(?i)(Recent|LastDir|History)') {
            [void]$sb6.AppendLine("  $line")
        }
    }
}

[void](Save-SnapshotText "06-calibrated-app-settings" "calibrated-configs-dump.txt" $sb6)
} else {
    Write-Host "[6/7] Skipped Calibrated Settings module (Role=$($caps.Role))."
}

# ==============================================================================
# 7. PROJECTS STATUS & CONFIG/SECRETS PATHS MAP
# ==============================================================================
if ($caps.ProjectsAndPaths) {
Write-Host "[7/7] Indexing Discovered Projects & Config Paths (Paths Only)..."
$sb7a = [System.Text.StringBuilder]::new()
[void]$sb7a.AppendLine("SNAPSHOT 07A: LOCAL PROJECTS & NON-GIT WORK CHECKLIST")
[void]$sb7a.AppendLine("Generated: $timestamp")
[void]$sb7a.AppendLine("Note: Clean GitHub/Git repos can be re-cloned directly; focus here on PLAIN FOLDERS, DIRTY repos, and local .env/.dev.vars.")

$repoParents = Get-DiscoveredProjectRoots -Config $config
if ($repoParents.Count -eq 0) {
    [void]$sb7a.AppendLine("`r`n(No standard project directories discovered. Add custom paths to 'extraProjectRoots' in snapshot.local.json)")
} else {
    foreach ($parent in $repoParents) {
        [void]$sb7a.Append((Write-SectionHeader "WORKSPACE: $parent"))
        if (Test-Path -LiteralPath (Join-Path $parent ".git")) {
            $branch = (git -C $parent rev-parse --abbrev-ref HEAD 2>$null)
            $remotes = (git -C $parent remote -v 2>$null | ForEach-Object { $_ -replace '(https?://)[^/@\s]+@', '$1[REDACTED]@' }) -join " | "
            $dirty = @(git -C $parent status --porcelain 2>$null)
            $envFiles = Get-ChildItem -LiteralPath $parent -Force -Depth 1 -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\.env|^\.dev\.vars$' } | Select-Object -ExpandProperty Name
            $tag = if ($dirty.Count -gt 0 -or $envFiles) { "ATTENTION" } else { "Git-Synced" }
            [void]$sb7a.AppendLine("[$(Split-Path -Leaf $parent)] ($tag | branch=$branch | dirty=$($dirty.Count))")
            [void]$sb7a.AppendLine("  Remote   : $remotes")
            if ($envFiles) { [void]$sb7a.AppendLine("  LocalEnv : $($envFiles -join ', ') (NOT in git)") }
            continue
        }

        Get-ChildItem -LiteralPath $parent -Directory -ErrorAction SilentlyContinue | Sort-Object Name | ForEach-Object {
            $p = $_.FullName
            if ($_.Name -in $config.excludeFolderNames) { return }
            if (Test-Path -LiteralPath (Join-Path $p ".git")) {
                $branch = (git -C $p rev-parse --abbrev-ref HEAD 2>$null)
                $remotes = (git -C $p remote -v 2>$null | ForEach-Object { $_ -replace '(https?://)[^/@\s]+@', '$1[REDACTED]@' }) -join " | "
                $dirty = @(git -C $p status --porcelain 2>$null)
                $envFiles = Get-ChildItem -LiteralPath $p -Force -Depth 1 -ErrorAction SilentlyContinue | Where-Object { $_.Name -match '^\.env|^\.dev\.vars$' } | Select-Object -ExpandProperty Name
                $tag = if ($dirty.Count -gt 0 -or $envFiles) { "ATTENTION" } else { "Git-Synced" }
                [void]$sb7a.AppendLine("[$($_.Name)] ($tag | branch=$branch | dirty=$($dirty.Count))")
                [void]$sb7a.AppendLine("  Remote   : $remotes")
                if ($envFiles) { [void]$sb7a.AppendLine("  LocalEnv : $($envFiles -join ', ') (NOT in git)") }
            } else {
                [void]$sb7a.AppendLine("[$($_.Name)] (PLAIN FOLDER - NOT ON GIT!) -> $p")
            }
            [void]$sb7a.AppendLine("")
        }
    }
}
[void](Save-SnapshotText "07-projects-and-config-map" "local-projects-and-non-github.txt" $sb7a)

$sb7b = [System.Text.StringBuilder]::new()
[void]$sb7b.AppendLine("SNAPSHOT 07B: CONFIG, DOTFILE & SECRET PATHS CHECKLIST (PATHS ONLY - NO SECRET CONTENTS)")
[void]$sb7b.AppendLine("Generated: $timestamp")
[void]$sb7b.Append((Write-SectionHeader "USER PROFILE DOTFILES & TOOL STATE ($env:USERPROFILE)"))
Get-ChildItem -LiteralPath $env:USERPROFILE -Force -ErrorAction SilentlyContinue | Where-Object {
    $_.Name -match '^\.' -or $_.Name -match '\.(ppk|pem|key|cfg|json|txt|xml|conf|toml)$'
} | Sort-Object Name | ForEach-Object {
    $kind = if ($_.PSIsContainer) { "<DIR>" } else { "{0:N1} KB" -f ($_.Length / 1KB) }
    [void]$sb7b.AppendLine(("{0,-12} {1}" -f $kind, $_.FullName))
}

[void]$sb7b.Append((Write-SectionHeader "KEY APPDATA & TOOL CONFIG PATHS (EXISTENCE CHECK ONLY)"))
$knownCfgPaths = @(
    "$env:APPDATA\Code\User",
    "$env:APPDATA\Cursor\User",
    "$env:APPDATA\Windsurf\User",
    "$env:APPDATA\JetBrains",
    "$env:APPDATA\obsidian",
    "$env:APPDATA\qBittorrent",
    "$env:APPDATA\rclone",
    "$env:APPDATA\Typora",
    "$env:APPDATA\XnViewMP",
    "$env:APPDATA\obs-studio",
    "$env:APPDATA\TinyTeX",
    "$env:APPDATA\Everything",
    "$env:LOCALAPPDATA\Microsoft\PowerToys",
    "$env:LOCALAPPDATA\Packages\Microsoft.WindowsTerminal_8wekyb3d8bbwe\LocalState",
    "$env:LOCALAPPDATA\JDownloader 2",
    "$env:LOCALAPPDATA\Android\Sdk",
    "$env:USERPROFILE\.ssh",
    "$env:USERPROFILE\.aws",
    "$env:USERPROFILE\.kube",
    "$env:USERPROFILE\.gnupg",
    "${env:ProgramFiles(x86)}\RivaTuner Statistics Server\Profiles",
    "$env:ProgramFiles\RPCS3\config"
)
if ($config.extraConfigDirs) {
    foreach ($ec in $config.extraConfigDirs) {
        if ($ec) { $knownCfgPaths += [Environment]::ExpandEnvironmentVariables($ec) }
    }
}
foreach ($cfgPath in ($knownCfgPaths | Select-Object -Unique)) {
    if ($cfgPath -and (Test-Path -LiteralPath $cfgPath)) {
        [void]$sb7b.AppendLine("  [EXISTS] $cfgPath")
    }
}

[void](Save-SnapshotText "07-projects-and-config-map" "config-and-secrets-paths-only.txt" $sb7b)
} else {
    Write-Host "[7/7] Skipped Projects & Config Paths module (Role=$($caps.Role))."
}

Write-Host "Done! Text snapshots generated in: $textDir"
