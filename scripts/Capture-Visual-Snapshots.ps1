<#
.SYNOPSIS
    Dynamic, DPI-aware visual screenshot capturer for any Windows 10/11 PC.
.DESCRIPTION
    Minimizes user windows temporarily, captures clean PNG screenshots of:
      - Desktop, Taskbar close-up (auto-detected height), Start Menu
      - This PC + all fixed drives dynamically (C:\, D:\, E:\, ...)
      - Program Files, Program Files (x86), discovered project roots, and custom config folders
      - Programs & Features (appwiz.cpl) and Windows Settings pages (Win 10 & Win 11 compatible)
    Then restores all user windows cleanly.
#>

[CmdletBinding()]
param(
    [string]$OutDir = "",
    [string]$ConfigPath = ""
)

$ErrorActionPreference = "Continue"

$scriptRoot = if ($PSScriptRoot) { $PSScriptRoot } else { Split-Path -Parent $MyInvocation.MyCommand.Path }
. (Join-Path $scriptRoot "Common-Helpers.ps1")

$repoRoot = Get-RepoRoot -ScriptDir $scriptRoot
$config = Get-SnapshotConfig -RepoRoot $repoRoot -CustomConfigPath $ConfigPath

if (-not $OutDir) {
    $OutDir = Join-Path (Join-Path $repoRoot $config.outputRoot) ("$env:COMPUTERNAME-" + (Get-Date -Format "yyyy-MM-dd"))
}

$visDir = Join-Path $OutDir "visual-screenshots"
foreach ($sf in @("01-desktop-and-taskbar", "02-drives-and-folders", "03-installed-apps-and-settings")) {
    New-Item -ItemType Directory -Path (Join-Path $visDir $sf) -Force | Out-Null
}

Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

Add-Type @"
using System;
using System.Runtime.InteropServices;

public static class Win32Snap {
    [DllImport("user32.dll")]
    public static extern bool SetProcessDPIAware();

    [DllImport("user32.dll")]
    public static extern bool ShowWindow(IntPtr hWnd, int nCmdShow);

    [DllImport("user32.dll")]
    public static extern bool SetForegroundWindow(IntPtr hWnd);

    [DllImport("user32.dll")]
    public static extern IntPtr GetForegroundWindow();

    [DllImport("user32.dll")]
    public static extern bool PostMessage(IntPtr hWnd, uint Msg, IntPtr wParam, IntPtr lParam);
}
"@

[void][Win32Snap]::SetProcessDPIAware()

function Save-ScreenPng {
    param(
        [string]$Subfolder,
        [string]$FileName,
        [int]$CropBottomHeight = 0
    )
    $bounds = [System.Windows.Forms.Screen]::PrimaryScreen.Bounds
    $x = $bounds.X
    $y = $bounds.Y
    $w = $bounds.Width
    $h = $bounds.Height
    if ($CropBottomHeight -gt 0 -and $CropBottomHeight -lt $h) {
        $y = $bounds.Y + ($h - $CropBottomHeight)
        $h = $CropBottomHeight
    }
    $bmp = New-Object System.Drawing.Bitmap($w, $h)
    $gfx = [System.Drawing.Graphics]::FromImage($bmp)
    $gfx.CopyFromScreen($x, $y, 0, 0, (New-Object System.Drawing.Size($w, $h)))
    $dest = Join-Path (Join-Path $visDir $Subfolder) $FileName
    $bmp.Save($dest, [System.Drawing.Imaging.ImageFormat]::Png)
    $gfx.Dispose()
    $bmp.Dispose()
    Write-Host "  Saved $Subfolder\$FileName (${w}x${h})"
}

function Maximize-Foreground {
    $hwnd = [Win32Snap]::GetForegroundWindow()
    if ($hwnd -ne [IntPtr]::Zero) {
        [void][Win32Snap]::ShowWindow($hwnd, 3) # SW_MAXIMIZE
        [void][Win32Snap]::SetForegroundWindow($hwnd)
    }
    return $hwnd
}

$shell = New-Object -ComObject Shell.Application
$existingExplorerHwnds = @($shell.Windows() | ForEach-Object { $_.HWND })

# Dynamically detect taskbar height (add small margin, fallback to 96px if auto-hidden)
$scr = [System.Windows.Forms.Screen]::PrimaryScreen
$detectedTaskbarH = $scr.Bounds.Height - $scr.WorkingArea.Height
if ($detectedTaskbarH -lt 40 -or $detectedTaskbarH -gt 220) {
    $taskbarCrop = 96
} else {
    $taskbarCrop = [Math]::Min($scr.Bounds.Height - 1, $detectedTaskbarH + 24)
}

try {
    Write-Host "[1/3] Capturing Desktop, Taskbar & Start Menu..."
    $shell.MinimizeAll()
    Start-Sleep -Milliseconds 1500
    Save-ScreenPng "01-desktop-and-taskbar" "01-desktop-full.png"
    Save-ScreenPng "01-desktop-and-taskbar" "02-taskbar-closeup.png" -CropBottomHeight $taskbarCrop

    [System.Windows.Forms.SendKeys]::SendWait("^{ESC}")
    Start-Sleep -Milliseconds 1200
    Save-ScreenPng "01-desktop-and-taskbar" "03-start-menu.png"
    [System.Windows.Forms.SendKeys]::SendWait("{ESC}")
    Start-Sleep -Milliseconds 600

    Write-Host "[2/3] Capturing This PC, Fixed Drives & Key Folders..."
    $explorerTargets = New-Object System.Collections.Generic.List[hashtable]
    $explorerTargets.Add(@{ Arg = "shell:MyComputerFolder"; File = "01-this-pc-drives.png" })

    $idx = 2
    foreach ($drv in (Get-DynamicFixedDrives)) {
        $letter = $drv.Substring(0, 1).ToLower()
        $prefix = "{0:D2}" -f $idx
        $explorerTargets.Add(@{ Arg = $drv; File = "$prefix-drive-$letter.png" })
        $idx++
    }

    foreach ($pf in @("$env:ProgramFiles", "${env:ProgramFiles(x86)}")) {
        if ($pf -and (Test-Path -LiteralPath $pf)) {
            $safeName = ((Split-Path -Leaf $pf) -replace '[^A-Za-z0-9]+', '-').Trim('-').ToLower()
            $prefix = "{0:D2}" -f $idx
            $explorerTargets.Add(@{ Arg = $pf; File = "$prefix-$safeName.png" })
            $idx++
        }
    }

    # Include user-configured visual folders + up to 2 discovered project roots
    $extraFolders = New-Object System.Collections.Generic.List[string]
    if ($config.extraVisualFolders) {
        foreach ($vf in $config.extraVisualFolders) {
            $exp = [Environment]::ExpandEnvironmentVariables($vf)
            if (Test-Path -LiteralPath $exp) { $extraFolders.Add($exp) }
        }
    }
    $projRoots = Get-DiscoveredProjectRoots -Config $config | Select-Object -First 2
    foreach ($pr in $projRoots) {
        if ($extraFolders -notcontains $pr) { $extraFolders.Add($pr) }
    }

    foreach ($ef in $extraFolders) {
        $safeLeaf = ((Split-Path -Leaf $ef) -replace '[^A-Za-z0-9]+', '-').Trim('-').ToLower()
        if (-not $safeLeaf) { $safeLeaf = "folder" }
        $prefix = "{0:D2}" -f $idx
        $explorerTargets.Add(@{ Arg = $ef; File = "$prefix-$safeLeaf.png" })
        $idx++
    }

    foreach ($t in $explorerTargets) {
        $before = @($shell.Windows() | ForEach-Object { $_.HWND })
        Start-Process "explorer.exe" -ArgumentList "`"$($t.Arg)`""
        Start-Sleep -Milliseconds 1800

        $newWin = $shell.Windows() | Where-Object { $before -notcontains $_.HWND } | Select-Object -First 1
        if ($newWin) {
            [void][Win32Snap]::ShowWindow([IntPtr]$newWin.HWND, 3)
            [void][Win32Snap]::SetForegroundWindow([IntPtr]$newWin.HWND)
            Start-Sleep -Milliseconds 700
        } else {
            [void](Maximize-Foreground)
            Start-Sleep -Milliseconds 500
        }

        Save-ScreenPng "02-drives-and-folders" $t.File

        if ($newWin -and ($existingExplorerHwnds -notcontains $newWin.HWND)) {
            try { $newWin.Quit() } catch {}
        }
        Start-Sleep -Milliseconds 350
    }

    Write-Host "[3/3] Capturing Installed Apps & Windows Settings..."
    Start-Process "control.exe" -ArgumentList "appwiz.cpl"
    Start-Sleep -Milliseconds 2200
    $appwizHwnd = Maximize-Foreground
    Start-Sleep -Milliseconds 1000
    Save-ScreenPng "03-installed-apps-and-settings" "01-programs-and-features-p1.png"
    [System.Windows.Forms.SendKeys]::SendWait("{PGDN}")
    Start-Sleep -Milliseconds 700
    Save-ScreenPng "03-installed-apps-and-settings" "02-programs-and-features-p2.png"
    [System.Windows.Forms.SendKeys]::SendWait("{PGDN}")
    Start-Sleep -Milliseconds 700
    Save-ScreenPng "03-installed-apps-and-settings" "03-programs-and-features-p3.png"
    if ($appwizHwnd -ne [IntPtr]::Zero) {
        [void][Win32Snap]::PostMessage($appwizHwnd, 0x0010, [IntPtr]::Zero, [IntPtr]::Zero) # WM_CLOSE
    }
    Start-Sleep -Milliseconds 600

    $osBuild = [int](Get-CimInstance Win32_OperatingSystem -ErrorAction SilentlyContinue).BuildNumber
    $appsUri = if ($osBuild -ge 22000) { "ms-settings:installed-apps" } else { "ms-settings:appsfeatures" }

    $settingsPages = @(
        @{ Uri = $appsUri; File = "04-settings-apps-features.png"; WaitMs = 2800 },
        @{ Uri = "ms-settings:startupapps"; File = "05-settings-startup-apps.png"; WaitMs = 2200 },
        @{ Uri = "ms-settings:about"; File = "06-settings-system-about.png"; WaitMs = 2000 },
        @{ Uri = "ms-settings:display"; File = "07-settings-display-scaling.png"; WaitMs = 2000 },
        @{ Uri = "ms-settings:personalization"; File = "08-settings-personalization.png"; WaitMs = 2000 }
    )
    foreach ($sp in $settingsPages) {
        Start-Process $sp.Uri
        Start-Sleep -Milliseconds $sp.WaitMs
        [void](Maximize-Foreground)
        Start-Sleep -Milliseconds 700
        Save-ScreenPng "03-installed-apps-and-settings" $sp.File
    }
    [System.Windows.Forms.SendKeys]::SendWait("%{F4}")
    Start-Sleep -Milliseconds 500
}
finally {
    Write-Host "Restoring minimized windows..."
    $shell.UndoMinimizeAll()
}

Write-Host "Done! Visual snapshots saved to: $visDir"
