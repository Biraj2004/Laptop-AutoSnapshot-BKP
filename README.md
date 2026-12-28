<div align="center">

  <a href="https://biraj2004.github.io/Laptop-AutoSnapshot-BKP/">
    <img src="docs/favicon.svg" alt="Laptop-AutoSnapshot-BKP Icon" width="76" height="76">
  </a>

  <h1>Laptop-AutoSnapshot-BKP</h1>

  <p>
    <strong>Dynamic, zero-secret Windows 10 &amp; 11 laptop recovery blueprint and migration toolkit.</strong><br>
    Inventory installed apps, 40+ CLI tools, browser extensions, calibrated settings across <em>any</em> app, and 6-month delta changelogs — 100% locally, without storing passwords, API keys, cookies, or media dumps.
  </p>

  <p>
    <a href="VERSION"><img src="https://img.shields.io/badge/version-v1.2.0-0b6e5b?style=flat-square" alt="Version v1.2.0"></a>
    <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-16191e?style=flat-square" alt="MIT License"></a>
    <img src="https://img.shields.io/badge/OS-Windows%2010%20%26%2011-3f4654?style=flat-square" alt="Windows 10 and 11">
    <img src="https://img.shields.io/badge/PowerShell-5.1%2B%20%7C%207%2B-3f4654?style=flat-square" alt="PowerShell 5.1+">
    <a href="guide/SECURITY-AND-PRIVACY.md"><img src="https://img.shields.io/badge/privacy-zero--secrets-0b6e5b?style=flat-square" alt="Zero Secrets"></a>
    <a href="https://biraj2004.github.io/Laptop-AutoSnapshot-BKP/"><img src="https://img.shields.io/badge/GitHub%20Pages-Live%20Site-0b6e5b?style=flat-square" alt="GitHub Pages Live"></a>
  </p>

  <p>
    <a href="https://biraj2004.github.io/Laptop-AutoSnapshot-BKP/">Live Website</a> &nbsp;&middot;&nbsp;
    <a href="#architecture">Architecture</a> &nbsp;&middot;&nbsp;
    <a href="#3-layer-rule-based-app-engine">Rule-Based Engine</a> &nbsp;&middot;&nbsp;
    <a href="#quick-start">Quick Start</a> &nbsp;&middot;&nbsp;
    <a href="#complete-scripts--options-reference">CLI Reference</a> &nbsp;&middot;&nbsp;
    <a href="guide/SECURITY-AND-PRIVACY.md">Privacy Model</a> &nbsp;&middot;&nbsp;
    <a href="guide/MASTER-AI-PROMPT.md">Master AI Prompt</a> &nbsp;&middot;&nbsp;
    <a href="guide/AI-HANDOFF-GUIDE.md">AI Handoff Guide</a>
  </p>

</div>

---

## Live Website & Interactive Builder

Explore the responsive showcase website hosted on **GitHub Pages**:
- **Live URL:** https://biraj2004.github.io/Laptop-AutoSnapshot-BKP/
- Includes an **interactive Sample Output Explorer**, a **Role-Based Personalizer & `snapshot.local.json` generator**, a **One-Click Copyable [Master AI Prompt](guide/MASTER-AI-PROMPT.md)**, an **Open-Source Verification guide**, and a **complete CLI & FAQ reference** in [`docs/`](docs/index.html).

---

## Why This Exists

When you switch laptops or recover from a sudden drive failure, reinstalling programs is only half the battle. The hardest part is remembering:
- Every CLI toolchain (`node`, `python`, `uv`, `rust`, `go`, `docker`, `wsl`, etc.) and global package
- Browser extensions across 11 browser profiles (`Brave`, `Chrome`, `Chrome Beta`, `Edge`, `Vivaldi`, `Opera`, `Opera GX`, `Firefox`, `LibreWolf`, `Floorp`, `Zen`)
- Calibrated preferences across *any* app — terminals, editors, window managers, audio tools, capture tools, and Windows UI/mouse/keyboard tweaks
- Which local project folders were **never** pushed to GitHub (plain folders, dirty repos, local `.env` files)

---

## Architecture

<p align="center">
  <img src="docs/assets/architecture-diagram.svg" alt="Laptop-AutoSnapshot-BKP Architecture Flow" width="100%">
</p>

<details>
<summary>View Mermaid Source Diagram</summary>

```mermaid
flowchart LR
    A["Your Current Windows PC (Read-Only)"] --> B["Invoke-Snapshot.ps1 (-Role Full|Developer|Creator|Minimal)"]
    B --> C["text-snapshots/ (7 Reports + snapshot-manifest.json)"]
    B --> D["restorable-configs/ (Sanitized Settings + Install Scripts)"]
    B --> E["visual-screenshots/ (Optional DPI-Aware PNGs)"]
    B --> F["01-CHANGELOG-AND-UPDATES.txt (Auto Delta Log)"]
    C & D & E & F --> G{"Optional Packaging"}
    G -->|"Default"| H["Keep Uncompressed Folder"]
    G -->|"-Zip / -Encrypt"| I["Plain .zip or AES-256 .zip / .7z + .sha256"]
    I --> J["Your Cloud Storage"]
    J --> K["New Laptop: Compare-And-Restore.ps1 + AI Handoff"]
```

</details>

---

## 3-Layer Rule-Based App Engine

People use very different apps. Rather than hardcoding only a handful of programs, [`scripts/Common-Helpers.ps1`](scripts/Common-Helpers.ps1) powers both [`scripts/Update-Text-Snapshots.ps1`](scripts/Update-Text-Snapshots.ps1) and [`scripts/Export-Restorable-Configs.ps1`](scripts/Export-Restorable-Configs.ps1) through a **3-layer rule-based pipeline**:

<p align="center">
  <img src="docs/assets/rule-engine-diagram.svg" alt="3-Layer Rule-Based App Config Engine" width="100%">
</p>

1. **Layer 1 — Built-In Declarative Catalog (30+ App Families):**
   - **Terminals & Shells:** Windows Terminal (+ Preview), PowerShell 5.1 & 7+ (`ps5` / `ps7`), Starship, WezTerm, Alacritty, `.wslconfig`
   - **Editors & IDEs:** VS Code, VS Code Insiders, Cursor, Windsurf, Neovim, Zed, Sublime Text, Helix, Notepad++
   - **Productivity, Launchers & WMs:** Microsoft PowerToys, Everything Search, Flow Launcher, GlazeWM, Komorebi, AutoHotkey, TranslucentTB, FanControl
   - **Capture, Audio, Media & Performance:** ShareX (`PersonalPath.cfg` aware, `UploadersConfig.json` excluded), Greenshot, Flameshot, OBS Studio (`service.json` excluded), Equalizer APO, RTSS, MSI Afterburner, mpv, VLC, XnViewMP, RPCS3
   - **Downloads & Registry:** qBittorrent (auth/RSS redacted), IDM (license/email excluded)
2. **Layer 2 — Custom User Rules (`customAppConfigRules`):**
   - Define your own app rules directly inside `snapshot.local.json` (custom probe directories, file globs, line/section exclusions, max file size) without editing scripts.
3. **Layer 3 — Safe Bounded Auto-Discovery (`_auto-discovered/`):**
   - Automatically scans `%APPDATA%`, `%LOCALAPPDATA%`, `~/.config`, and `extraConfigDirs` for small (`<= 128 KB`), plain-text config files (`settings.json`, `config.toml`, `preferences.json`, `*.conf`, etc.) of **any other app** on your system.
   - **Zero Drawbacks:** Built-in binary checks (`Test-IsLikelyTextFile`), size caps (`maxConfigFileKB`), cache/telemetry folder skips, secret filename blocklists, deduplication against Layers 1 & 2, and line/section redaction (`Get-RedactedLines`) prevent bloat and leaks.

---

## Use Cases

1. **Moving to a New Laptop:** Create a snapshot on your old PC, optionally encrypt and upload it to cloud storage, then run `Compare-And-Restore.ps1 -Mode Audit` on your new laptop to see every missing app, CLI tool, extension, and Windows tweak.
2. **Protection Against Sudden Drive Failure:** Keep a clean blueprint and sanitized configs ready so rebuilding takes minutes instead of days.
3. **Manual Checkups Every 6 Months:** Re-run `.\Invoke-Snapshot.ps1` manually anytime. It automatically compares against your previous `snapshot-manifest.json` and logs what was **Added (`+`)**, **Updated/Replaced (`~`)**, or **Removed (`-`)** in `01-CHANGELOG-AND-UPDATES.txt`.

---

## Quick Start

> **Want an AI assistant to personalize and run everything automatically?**
> Clone the repo and paste the **[Master AI Prompt](guide/MASTER-AI-PROMPT.md)** into your AI coding assistant (Antigravity, Claude Code, Cursor, Copilot, etc.). It dynamically inspects your drives, builds `snapshot.local.json`, discovers custom apps, reminds you about manual exports (ShareX `.sxb`, Tampermonkey `.zip`), and manages 6-month delta refreshes or new-laptop restores safely.

### 1. Clone on Your Current Laptop

```powershell
git clone https://github.com/Biraj2004/Laptop-AutoSnapshot-BKP.git
cd Laptop-AutoSnapshot-BKP
```

### 2. Generate a Snapshot (Uncompressed by Default)

**Standard (`-Role Full`, Text + Restorable Configs + Delta Changelog):**
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Invoke-Snapshot.ps1
```

**Full Visual Snapshot (+ Screenshots + Chromium Bookmarks + Note):**
```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\Invoke-Snapshot.ps1 -IncludeVisuals -IncludeBookmarks -Notes "Baseline backup"
```

*(Tip: Close or minimize private browser/chat windows before running `-IncludeVisuals`.)*

### 3. Personalize by Role & Custom Folders (`snapshot.local.json`, Optional)

Copy [`snapshot.config.example.json`](snapshot.config.example.json) to `snapshot.local.json` (automatically excluded by [`.gitignore`](.gitignore)) or generate one on the [Live Website](https://biraj2004.github.io/Laptop-AutoSnapshot-BKP/#personalize):

```json
{
  "role": "Full",
  "folderNameMode": "ComputerAndDate",
  "includeVisualsByDefault": false,
  "includeBrowserBookmarks": false,
  "extraProjectRoots": ["D:\\MyWorkspaces"],
  "extraPortableAppDirs": ["D:\\PortableApps"],
  "extraVisualFolders": ["D:\\MyWorkspaces"],
  "extraConfigDirs": ["%APPDATA%\\MyCustomApp"],
  "extraCliTools": ["deno", "supabase"],
  "customAppConfigRules": []
}
```

- **Role Presets (`-Role`):**
  - `Full` *(default)* — All 7 modules + `restorable-configs\`
  - `Developer` — Apps, dev toolchains, browsers/PATH, projects/dotfiles, editor/terminal configs
  - `Creator` — Apps, drives/fonts, browsers/PATH, calibrated OBS/ShareX/PowerToys/RTSS/audio configs
  - `Minimal` — Hardware/OS, installed apps, project & secret path map only
- **Persistent vs. Dated Folder Naming:** Set `"folderNameMode": "ComputerOnly"` for a single `snapshots\<YOUR-PC>\` folder, or pass `-OutDir "D:\My-Laptop-Snapshot"`.

### 4. Optional Packaging & Encryption (Your Choice)

`Invoke-Snapshot.ps1` **never zips by default**. Whether to zip and whether to password-protect the archive is completely up to you:

- **Password-protected AES-256 `.7z` (encrypts data + filenames, requires [7-Zip](https://www.7-zip.org/)):**
  ```powershell
  .\Invoke-Snapshot.ps1 -IncludeVisuals -Encrypt
  ```
- **Password-protected AES-256 `.zip` (requires [7-Zip](https://www.7-zip.org/)):**
  ```powershell
  .\Invoke-Snapshot.ps1 -IncludeVisuals -Zip -Encrypt
  ```
- **Standard unencrypted `.zip` (built-in Windows/.NET):**
  ```powershell
  .\Invoke-Snapshot.ps1 -IncludeVisuals -Zip
  ```
- Or package an existing folder later:
  ```powershell
  .\scripts\New-SnapshotArchive.ps1 -SnapshotDir ".\snapshots\<FOLDER>" [-Encrypt] [-Format Zip|7z]
  ```

---

## Generated Snapshot Folder Layout

```text
<SnapshotFolder>/
├── 00-INDEX-AND-AI-GUIDE.txt          # Machine overview + New-Laptop & Re-Snapshot AI prompts
├── 01-CHANGELOG-AND-UPDATES.txt       # Date-time-stamped delta log (Added / Updated / Removed)
├── text-snapshots/
│   ├── snapshot-manifest.json         # Structured manifest used for future delta comparisons
│   ├── 01-system-and-hardware/        # CPU, GPU, RAM, disks, Wi-Fi SSIDs, hosts, printers, startup, services
│   ├── 02-installed-apps/             # Registry apps, Store apps, winget-export.json, scoop/choco exports
│   ├── 03-drives-and-third-party/     # All fixed drives, portable dirs, Desktop/Taskbar/Start shortcuts, fonts
│   ├── 04-dev-and-toolchains/         # 40+ CLI tools, git, node/python/rust/go/java/.net, editors, WSL
│   ├── 05-browsers-and-windows-ui/    # 11 browsers' extension manifests, default browser, PATH, env vars
│   ├── 06-calibrated-app-settings/    # 3-layer rule-engine dump (catalog + custom + safe auto-discovery)
│   └── 07-projects-and-config-map/    # Git vs plain-folder audit + dotfile/secret paths checklist
├── restorable-configs/                # VS Code/Cursor/Windsurf profiles + extension scripts, Terminal,
│                                      # PS profiles, Starship, .wslconfig, sanitized .gitconfig, windows-tweaks.json,
│                                      # app-configs\ (30+ apps + _auto-discovered\), browser-bookmarks\
└── visual-screenshots/                # Optional (-IncludeVisuals): Desktop, Taskbar, Start, Drives, Settings
```

---

## Restoring on a New Laptop

1. Decrypt and extract your snapshot archive on the new laptop.
2. Clone this repo and run a **read-only Audit**:
   ```powershell
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Audit
   ```
3. Preview (`-DryRun`) and apply only what you want:
   ```powershell
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Winget -DryRun
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode VSCode
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Cursor -DryRun
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Windsurf -DryRun
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Tweaks -DryRun
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Terminal -DryRun
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode All -DryRun
   ```
4. **AI-Assisted Migration:** Paste the all-in-one **[Master AI Prompt](guide/MASTER-AI-PROMPT.md)** (or use the shorter task-specific prompts in [`guide/AI-HANDOFF-GUIDE.md`](guide/AI-HANDOFF-GUIDE.md)) for **first-time setup**, **6-month re-snapshot updates**, or **new-laptop restoration**.

---

## Complete Scripts & Options Reference

### 1. [`Invoke-Snapshot.ps1`](Invoke-Snapshot.ps1)

| Flag | Default | What It Does |
| :--- | :--- | :--- |
| `-Role <preset>` | `Full` | Role preset: `Full`, `Developer`, `Creator`, or `Minimal` |
| `-OutDir "<path>"` | `snapshots\<PC>-<Date>` | Save output to a custom folder instead of `snapshots\` |
| `-ConfigPath "<file>"` | `snapshot.local.json` | Load a custom JSON config file |
| `-IncludeVisuals` | Off | Minimize windows briefly and capture DPI-aware PNG screenshots |
| `-SkipRestorable` | Off | Skip exporting `restorable-configs\` |
| `-IncludeBookmarks` | Off | Copy Chromium `Bookmarks` JSON (URLs & folders only) |
| `-Zip` | Off | Package output into an unencrypted `.zip` + `.sha256` |
| `-Encrypt` | Off | Package output into an AES-256 encrypted `.7z` (combine `-Zip -Encrypt` for AES-256 `.zip`) |
| `-Notes "<text>"` | Empty | Add a custom note to this run's `01-CHANGELOG-AND-UPDATES.txt` entry |

### 2. [`Compare-And-Restore.ps1`](Compare-And-Restore.ps1)

| Flag | Default | What It Does |
| :--- | :--- | :--- |
| `-SnapshotDir "<path>"` | *(Required)* | Path to your extracted snapshot folder on the new laptop |
| `-Mode Audit` | `Audit` | Read-only diff of Winget apps, CLI tools, editor extensions, and Windows tweaks |
| `-Mode Winget` | — | Runs `winget import` from `winget-export.json` |
| `-Mode VSCode` / `Cursor` / `Windsurf` | — | Restores editor `settings.json`, `keybindings.json`, `snippets\`, and installs missing extensions |
| `-Mode Tweaks` | — | Applies Theme, Explorer, Mouse, and Keyboard registry tweaks from `windows-tweaks.json` |
| `-Mode Terminal` | — | Restores Windows Terminal `settings.json` (backs up existing file to `.bak` first) |
| `-Mode All` | — | Runs Winget, available editor profiles, Tweaks, and Terminal sequentially with `[y/N]` prompts |
| `-DryRun` | Off | Preview changes without modifying anything |

### 3. Individual Utility Scripts (`scripts\`)
- [`scripts\Common-Helpers.ps1`](scripts/Common-Helpers.ps1): Config loader, role capabilities, 3-layer app config engine, binary/size guards, redaction, and drive/workspace discovery.
- [`scripts\Update-Text-Snapshots.ps1`](scripts/Update-Text-Snapshots.ps1) (`-OutDir`, `-ConfigPath`, `-Role`): Generates the 7 text reports in `text-snapshots\`.
- [`scripts\Export-Restorable-Configs.ps1`](scripts/Export-Restorable-Configs.ps1) (`-OutDir`, `-ConfigPath`, `-IncludeBookmarks`): Exports sanitized editor, git, tweaks, and 3-layer app configs.
- [`scripts\Capture-Visual-Snapshots.ps1`](scripts/Capture-Visual-Snapshots.ps1) (`-OutDir`, `-ConfigPath`): Captures Desktop, Taskbar, Start Menu, drives, `appwiz.cpl`, and Windows Settings PNGs.
- [`scripts\Update-SnapshotChangelog.ps1`](scripts/Update-SnapshotChangelog.ps1) (`-SnapshotDir`, `-Notes`): Builds `snapshot-manifest.json` and logs `+` / `~` / `-` changes.
- [`scripts\New-SnapshotArchive.ps1`](scripts/New-SnapshotArchive.ps1) (`-SnapshotDir`, `-ArchivePath`, `-Format 7z|Zip`, `-Encrypt`, `-Password`): Packages any snapshot folder with `.sha256` checksum.

---

## Documentation Index

| Document | Purpose |
| :--- | :--- |
| [`guide/MASTER-AI-PROMPT.md`](guide/MASTER-AI-PROMPT.md) | **One-shot dynamic, rule-based Master AI Prompt** (Setup, 6-Month Refresh & Restore) |
| [`guide/AI-HANDOFF-GUIDE.md`](guide/AI-HANDOFF-GUIDE.md) | Step-by-step new-laptop AI prompt & 6-month re-snapshot AI prompt |
| [`guide/AI-SYSTEM-ARCHITECTURE.md`](guide/AI-SYSTEM-ARCHITECTURE.md) | Exact technical pipeline & rules for AI assistants and contributors |
| [`guide/SECURITY-AND-PRIVACY.md`](guide/SECURITY-AND-PRIVACY.md) | Strict exclusions, redaction rules, verification command, and disclaimer |
| [`CHANGELOG.md`](CHANGELOG.md) | Toolkit version history (`v1.0.0` -> `v1.2.0`) |
| [`snapshot.config.example.json`](snapshot.config.example.json) | Template for personalizing `snapshot.local.json` |

---

## Default Scope vs. User Extras & Contributions

- **Provided automatically by default:** Read-only system/app/CLI/browser/config/project inventories, 3-layer rule-based app discovery, sanitized restorable configs, optional screenshots & bookmarks, optional plain/AES-256 archiving, new-laptop diff/restore, and multi-month delta changelogs—all running **100% locally**.
- **Up to each user (optional extras):** Custom folders or rules in `snapshot.local.json`, ShareX `.sxb` exports, Tampermonkey `.zip` exports, personal installer archives, or private keys/cloud configs added right before local encryption.
- **Suggestions & PRs Welcome:** Open an issue or pull request anytime to add new app rules, package managers, or workflow ideas.

---

## Open-Source Verification, Security & Disclaimer

- **Open to Inspect — Read-Only, Zero Telemetry, Zero Hidden Uploads:** Every `.ps1` file in this repo is plain-text PowerShell you can read before running. Snapshot creation is **read-only on your source laptop**—it never deletes, moves, or alters any existing files, apps, or settings. Nothing is compiled or obfuscated, nothing phones home, and no passwords, cookies, browser history, stream keys, `.env` contents, or private keys are ever collected.
- **Honest Scope:** This toolkit backs up structural inventories, project maps, and sanitized configuration files — **not** personal photos, videos, downloads, databases, or secret credentials. Back up personal files and secrets separately, and always review output before sharing externally.
- **Ecosystem Tools Referenced:** Built for stock [Windows PowerShell](https://learn.microsoft.com/powershell/), [Microsoft Winget](https://learn.microsoft.com/windows/package-manager/winget/), [7-Zip](https://www.7-zip.org/), [Scoop](https://scoop.sh/), and [Chocolatey](https://chocolatey.org/).
- **License & Warranty:** Released under the [MIT License](LICENSE) **"AS IS"**, without warranty of any kind.
