<#
.SYNOPSIS
    Packages a generated snapshot folder into a .zip (plain or AES-256 encrypted) or AES-256 encrypted .7z archive with SHA-256 checksum.
.DESCRIPTION
    Archiving is optional and never forced by default. Whether you password-protect the archive
    (-Encrypt) or keep an unencrypted .zip is completely up to your preference:
      - No -Encrypt           -> Standard unencrypted .zip (built-in .NET ZipFile)
      - -Encrypt              -> AES-256 encrypted .7z with encrypted filenames (-mhe=on) [requires 7-Zip]
      - -Encrypt -Format Zip  -> AES-256 password-protected .zip (-tzip -mem=AES256) [requires 7-Zip]
#>

[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [string]$SnapshotDir,
    [string]$ArchivePath = "",
    [ValidateSet("7z", "Zip")]
    [string]$Format = "7z",
    [switch]$Encrypt,
    [string]$Password = ""
)

$ErrorActionPreference = "Stop"

if (-not (Test-Path -LiteralPath $SnapshotDir)) {
    throw "Snapshot directory not found: $SnapshotDir"
}

$resolvedDir = (Resolve-Path -LiteralPath $SnapshotDir).Path.TrimEnd('\')
$parentDir = Split-Path -Parent $resolvedDir
$leafName = Split-Path -Leaf $resolvedDir

function Find-7ZipExe {
    $cmd = Get-Command "7z.exe" -ErrorAction SilentlyContinue
    if ($cmd) { return $cmd.Source }
    foreach ($p in @("$env:ProgramFiles\7-Zip\7z.exe", "${env:ProgramFiles(x86)}\7-Zip\7z.exe")) {
        if ($p -and (Test-Path -LiteralPath $p)) { return $p }
    }
    return $null
}

if ($Encrypt) {
    $sevenZip = Find-7ZipExe
    if (-not $sevenZip) {
        throw "7-Zip (7z.exe) is required for -Encrypt mode. Install it via: winget install 7zip.7zip"
    }

    $ext = if ($Format -eq "Zip") { "zip" } else { "7z" }
    if (-not $ArchivePath) {
        $ArchivePath = Join-Path $parentDir "$leafName.$ext"
    }

    if (-not $Password) {
        $sec1 = Read-Host -Prompt "Enter encryption passphrase (AES-256)" -AsSecureString
        $sec2 = Read-Host -Prompt "Confirm encryption passphrase" -AsSecureString
        $b1 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec1)
        $b2 = [Runtime.InteropServices.Marshal]::SecureStringToBSTR($sec2)
        try {
            $p1 = [Runtime.InteropServices.Marshal]::PtrToStringAuto($b1)
            $p2 = [Runtime.InteropServices.Marshal]::PtrToStringAuto($b2)
        } finally {
            [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b1)
            [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($b2)
        }
        if ([string]::IsNullOrEmpty($p1) -or $p1 -ne $p2) {
            throw "Passphrases were empty or did not match."
        }
        $Password = $p1
    }

    if (Test-Path -LiteralPath $ArchivePath) {
        Remove-Item -LiteralPath $ArchivePath -Force
    }

    $formatArgs = if ($Format -eq "Zip") {
        "-tzip -mem=AES256 -mx=5"
    } else {
        "-t7z -mhe=on -mx=5"
    }

    Write-Host "Creating AES-256 encrypted .$ext archive: $ArchivePath"
    $escapedPass = $Password -replace '"', '\"'
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $sevenZip
    $psi.Arguments = "a $formatArgs -p`"$escapedPass`" `"$ArchivePath`" `"$resolvedDir\*`""
    $psi.UseShellExecute = $false
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $proc = [System.Diagnostics.Process]::Start($psi)
    $out = $proc.StandardOutput.ReadToEnd()
    $err = $proc.StandardError.ReadToEnd()
    $proc.WaitForExit()
    $Password = $null

    if ($proc.ExitCode -ne 0) {
        throw "7-Zip failed (exit $($proc.ExitCode)): $err $out"
    }
} else {
    if (-not $ArchivePath) {
        $ArchivePath = Join-Path $parentDir "$leafName.zip"
    }
    if (Test-Path -LiteralPath $ArchivePath) {
        Remove-Item -LiteralPath $ArchivePath -Force
    }

    Write-Host "Creating unencrypted ZIP archive: $ArchivePath"
    Add-Type -AssemblyName System.IO.Compression.FileSystem
    [System.IO.Compression.ZipFile]::CreateFromDirectory($resolvedDir, $ArchivePath, [System.IO.Compression.CompressionLevel]::Optimal, $false)
}

$hash = (Get-FileHash -LiteralPath $ArchivePath -Algorithm SHA256).Hash
$shaFile = "$ArchivePath.sha256"
[System.IO.File]::WriteAllText($shaFile, "$hash  $(Split-Path -Leaf $ArchivePath)`r`n", [System.Text.UTF8Encoding]::new($false))

$sizeMB = [math]::Round((Get-Item -LiteralPath $ArchivePath).Length / 1MB, 2)
Write-Host "Archive ready : $ArchivePath ($sizeMB MB)"
Write-Host "SHA-256       : $hash"
Write-Host "Checksum file : $shaFile"
