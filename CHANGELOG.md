# Changelog

All notable changes to the **Laptop-AutoSnapshot-BKP** toolkit itself are documented in this file.
*(Per-machine backup deltas are recorded automatically in each snapshot's `01-CHANGELOG-AND-UPDATES.txt`.)*

The format is based on [Keep a Changelog](https://keepachangelog.com/en/1.1.0/), and this project adheres to [Semantic Versioning](https://semver.org/spec/v2.0.0.html).

## [1.2.0] - 2026-12-28

### Added & Improved
- **3-Layer Rule-Based App Config Engine (`scripts/Common-Helpers.ps1`):**
  - **Layer 1 (30+ Built-In App Rules):** Declarative catalog covering Terminals (`Windows Terminal`, `WezTerm`, `Alacritty`, `PowerShell 5.1/7+`, `Starship`, `.wslconfig`), Editors (`VS Code`, `VS Code Insiders`, `Cursor`, `Windsurf`, `Neovim`, `Zed`, `Sublime Text`, `Helix`, `Notepad++`), Productivity (`PowerToys`, `Everything`, `Flow Launcher`, `GlazeWM`, `Komorebi`, `AutoHotkey`, `TranslucentTB`, `FanControl`), Media/Audio/Gaming (`OBS`, `ShareX`, `Greenshot`, `Flameshot`, `Equalizer APO`, `RTSS`, `MSI Afterburner`, `mpv`, `VLC`, `XnViewMP`, `RPCS3`), and Downloads (`qBittorrent`, `IDM`).
  - **Layer 2 (`customAppConfigRules` in `snapshot.local.json`):** Users can add custom app rules (probe dirs, globs, line exclusions, size caps) without editing scripts.
  - **Layer 3 (Safe Bounded Auto-Discovery):** Scans `%APPDATA%`, `%LOCALAPPDATA%`, `~/.config`, and `extraConfigDirs` for small (`<= 128 KB`), plain-text config files of *any* other installed app (excluding caches, binaries, and secret-named files) into `restorable-configs\app-configs\_auto-discovered\`.
- **Expanded Browser Coverage:** Added support for `Chrome Beta`, `LibreWolf`, `Floorp`, and `Zen` alongside `Brave`, `Chrome`, `Edge`, `Vivaldi`, `Opera`, `Opera GX`, and `Firefox`.
- **Shared Section & Line Redaction:** Unified `Get-RedactedLines` with `-ExcludeSectionsRegex` and `Test-IsLikelyTextFile` binary/size guards across both text and restorable exports.

## [1.1.0] - 2026-12-28

### Added & Improved
- **Role-Based Snapshot Presets (`-Role Full | Developer | Creator | Minimal`):** Run via `Invoke-Snapshot.ps1` or set `"role"` in `snapshot.local.json` so users can capture exactly what fits their workflow.
- **Custom CLI Tool List (`extraCliTools`):** Extend CLI path discovery via `snapshot.local.json` with zero script edits.
- **Expanded Restore Modes:** `Compare-And-Restore.ps1` now supports `-Mode Windsurf` and `-Mode All` via a unified `Restore-EditorProfile` helper.
- **Zero-Hardcoding Cleanup:** `Update-Text-Snapshots.ps1` now uses `$env:SystemRoot` dynamically when filtering system services instead of assuming `C:\Windows\System32`.
- **UI/UX Elevation, Contrast & SEO Polish:** Normalized light/dark surface tokens, layered shadows, hover states across links/buttons/cards, favicons/Apple touch/PWA/OG assets, JSON-LD, and role-based Personalizer builder on GitHub Pages.

## [1.0.0] - 2026-12-28

### Added
- `Invoke-Snapshot.ps1`: One-command orchestrator for Windows 10/11 (PowerShell 5.1+ compatible), uncompressed by default.
- `scripts/Update-Text-Snapshots.ps1`: Dynamic 7-module zero-secret inventory covering hardware, Winget/Scoop/Chocolatey/Store apps, all fixed drives, 40+ CLI tools, browser extension manifests, redacted calibrated app configs, and local Git vs. plain-folder workspace audit.
- `scripts/Export-Restorable-Configs.ps1`: Exports sanitized VS Code, Cursor, and Windsurf profiles (+ extension install scripts), Windows Terminal, PowerShell 5.1/7 profiles, Starship, `.wslconfig`, sanitized `.gitconfig`, structured `windows-tweaks.json`, sanitized PowerToys/ShareX/OBS/qBittorrent/RTSS configs, and optional Chromium bookmarks.
- `scripts/Capture-Visual-Snapshots.ps1`: DPI-aware visual screenshot capturer with dynamic taskbar height detection and Windows 10/11 Settings support.
- `scripts/Update-SnapshotChangelog.ps1`: Structured `snapshot-manifest.json` generator and automatic delta changelog (`Added`, `Updated/Replaced`, `Removed`) across runs.
- `scripts/New-SnapshotArchive.ps1`: Optional packaging into unencrypted `.zip`, password-protected AES-256 `.zip`, or AES-256 `.7z` (`-mhe=on`) with `.sha256` checksum.
- `Compare-And-Restore.ps1`: Read-only new-laptop audit (`-Mode Audit`) and selective safe restoration (`Winget`, `VSCode`, `Cursor`, `Tweaks`, `Terminal`) with `-DryRun` and `.bak` backups.
- `docs/`: Zero-build responsive GitHub Pages website with interactive sample explorer, `snapshot.local.json` & command builder, architecture diagram, and FAQs.
- `guide/`: `AI-HANDOFF-GUIDE.md` and `SECURITY-AND-PRIVACY.md`.
