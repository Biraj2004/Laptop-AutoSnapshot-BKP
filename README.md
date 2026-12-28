# Laptop-AutoSnapshot-BKP (`v1.2.0`)

A **dynamic, zero-secret Windows 10/11 recovery blueprint & migration toolkit**, paired with a responsive **GitHub Pages showcase & config builder** in [`docs/`](docs/index.html).

Create a clean, personalized backup of your Windows laptop's apps, CLI tools, browser extensions, calibrated app settings, and project map — **without storing passwords, API keys, cookies, or media dumps**.

---

## Live Showcase Website (GitHub Pages)

The [`docs/`](docs/index.html) folder contains a static, zero-build website (`index.html`, `styles.css`, `app.js`, `.nojekyll`) that demonstrates how the toolkit works and lets any user generate their own PowerShell command and `snapshot.local.json` file.

**To publish it on GitHub Pages:**
1. Push this repository to GitHub.
2. Open **Settings -> Pages -> Build and deployment**.
3. Set **Source** to **Deploy from a branch**, pick **`main`** and folder **`/docs`**, then click **Save**.

---

## How It Works (Architecture)

```mermaid
flowchart LR
    A["Your Current Windows PC"] --> B["Invoke-Snapshot.ps1"]
    B --> C["text-snapshots/ (7 Inventories + snapshot-manifest.json)"]
    B --> D["restorable-configs/ (Sanitized Settings + Install Scripts)"]
    B --> E["visual-screenshots/ (Optional DPI-Aware PNGs)"]
    B --> F["01-CHANGELOG-AND-UPDATES.txt (Auto Delta Log)"]
    C & D & E & F --> G{"Optional Packaging"}
    G -->|"Default"| H["Keep Uncompressed Folder"]
    G -->|"-Zip / -Encrypt"| I["Plain .zip or AES-256 .zip / .7z + .sha256"]
    I --> J["Your Cloud Storage"]
    J --> K["New Laptop: Compare-And-Restore.ps1 + AI Handoff"]
```

---

## Use Cases

1. **Moving to a New Laptop:** Run a snapshot on your old laptop, optionally encrypt and save it to cloud storage, then run `Compare-And-Restore.ps1 -Mode Audit` on your new laptop to see every missing app, CLI tool, extension, and Windows setting.
2. **Protection Against Sudden Drive Failure:** Keep an up-to-date structural blueprint and calibrated settings backup (PowerToys, OBS, ShareX, qBittorrent, RTSS, Windows Terminal, VS Code/Cursor) so rebuilding from scratch takes minutes instead of days.
3. **Manual Checkups Every 6 Months:** Re-run `.\Invoke-Snapshot.ps1` manually whenever you want. It automatically compares against your previous `snapshot-manifest.json` and logs what was **Added (`+`)**, **Updated/Replaced (`~`)**, or **Removed (`-`)** in `01-CHANGELOG-AND-UPDATES.txt`.

---

## Turning This Generic Repo into Your Personalized Backup

1. **Clone and run with zero setup:**
   ```powershell
   git clone https://github.com/<your-username>/Laptop-AutoSnapshot-BKP.git
   cd Laptop-AutoSnapshot-BKP
   powershell -NoProfile -ExecutionPolicy Bypass -File .\Invoke-Snapshot.ps1
   ```
   By default, your backup is saved inside `snapshots\<YOUR-PC-NAME>-<DATE>\` (automatically named for your device and excluded from Git via `.gitignore`).

2. **Personalize by Role & Custom Folders with `snapshot.local.json` (optional):**
   Copy `snapshot.config.example.json` to `snapshot.local.json` (gitignored so your personal paths stay private) or download one from the [`docs/`](docs/index.html) website:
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
     "extraCliTools": ["deno", "supabase"]
   }
   ```
   - **Role Presets (`-Role`):** `Full` (default — all 7 modules + restorable configs), `Developer` (apps, dev toolchains, browsers/PATH, projects/dotfiles, editor/terminal configs), `Creator` (apps, drives/fonts, browsers/PATH, calibrated OBS/ShareX/PowerToys/RTSS/audio configs), or `Minimal` (hardware/OS, installed apps, project/dotfile map).
   - Want one persistent folder name (`snapshots\<YOUR-PC>\`) instead of dated folders? Set `"folderNameMode": "ComputerOnly"`, or pass `-OutDir "D:\My-Laptop-Snapshot"`.

3. **Add optional manual exports before zipping (if needed):**
   - **ShareX:** `UploadersConfig.json` is never copied for safety. If you use portable ShareX, export a `.sxb` file (`ShareX -> Application settings -> Export/Import`) and place it inside `restorable-configs\app-configs\ShareX\`.
   - **Tampermonkey / Userscripts:** Extension manifests don't contain userscript code. Export your scripts (`Tampermonkey Dashboard -> Utilities -> Export Zip`) and keep the zip alongside your snapshot before encrypting.
   - **Secret / Key Files:** Use `07-projects-and-config-map\config-and-secrets-paths-only.txt` as a checklist for `.ssh`, `.aws`, `.env`, and `rclone.conf`—move those via a password manager or add them only right before encrypting.

---

## Optional Packaging & Encryption (Your Choice)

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
- Or package an existing snapshot folder later:
  ```powershell
  .\scripts\New-SnapshotArchive.ps1 -SnapshotDir ".\snapshots\<FOLDER>" [-Encrypt] [-Format Zip|7z]
  ```

---

## Restoring on a New Laptop

1. Decrypt and extract your snapshot archive on the new laptop.
2. Clone this repo on the new laptop and run a **read-only audit**:
   ```powershell
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Audit
   ```
3. Preview (`-DryRun`) and apply only what you want:
   ```powershell
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Winget -DryRun
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode VSCode
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Cursor -DryRun
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Tweaks -DryRun
   .\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Terminal -DryRun
   ```
4. **AI-Assisted Migration:** See [`guide/AI-HANDOFF-GUIDE.md`](guide/AI-HANDOFF-GUIDE.md) for prompts covering both **new-laptop restoration** and **6-month re-snapshot updates**.

---

## Complete Scripts & Options Reference

### 1. `Invoke-Snapshot.ps1` (Main Backup Script)
Runs text inventory, sanitized config export, optional screenshots, and automatic delta changelog.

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

### 2. `Compare-And-Restore.ps1` (New-Laptop Audit & Restore)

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
- **`scripts\Update-Text-Snapshots.ps1`** (`-OutDir`, `-ConfigPath`): Generates the 7 text reports in `text-snapshots\`.
- **`scripts\Export-Restorable-Configs.ps1`** (`-OutDir`, `-ConfigPath`, `-IncludeBookmarks`): Exports sanitized editor, terminal, PowerShell, git, tweaks, and app configs.
- **`scripts\Capture-Visual-Snapshots.ps1`** (`-OutDir`, `-ConfigPath`): Captures clean Desktop, Taskbar, Start Menu, drives, `appwiz.cpl`, and Windows Settings PNGs.
- **`scripts\Update-SnapshotChangelog.ps1`** (`-SnapshotDir`, `-Notes`): Builds `snapshot-manifest.json` and logs `+` / `~` / `-` changes.
- **`scripts\New-SnapshotArchive.ps1`** (`-SnapshotDir`, `-ArchivePath`, `-Format 7z|Zip`, `-Encrypt`, `-Password`): Packages any snapshot folder with `.sha256` checksum.

---

## Edge Cases Handled

- **Single-drive (`C:\`) vs. multi-drive (`C:\`, `D:\`, `E:\`...) PCs:** All fixed drives are discovered dynamically at runtime.
- **Apps not available in Winget:** Also exports [Scoop](https://scoop.sh/) and [Chocolatey](https://chocolatey.org/) if installed, plus logs all Registry programs and portable directories so nothing is missed.
- **Windows 10 vs. Windows 11:** Visual captures automatically choose `ms-settings:appsfeatures` (Win 10) or `ms-settings:installed-apps` (Win 11), detect DPI scaling, and calculate taskbar height dynamically.
- **WSL UTF-16LE null bytes:** `wsl --list --verbose` outputs null bytes (`\0`) on Windows; `Save-Utf8NoBomText` strips `\0` globally so text files stay clean UTF-8.
- **Stale ShareX `PersonalPath.cfg`:** Detects broken `PersonalPath.cfg` targets without failing and outputs a clear reminder in `calibrated-configs-dump.txt` and `README-SHAREX.txt`.
- **Calibrated Settings for *Any* App (3-Layer Rule-Based Engine):**
  - **Layer 1 (Built-In Catalog — 30+ App Families):** Declarative rules for Terminals (`Windows Terminal`, `WezTerm`, `Alacritty`, `PowerShell 5.1/7+`, `Starship`, `.wslconfig`), Editors (`VS Code`, `VS Code Insiders`, `Cursor`, `Windsurf`, `Neovim`, `Zed`, `Sublime Text`, `Helix`, `Notepad++`), Productivity (`PowerToys`, `Everything`, `Flow Launcher`, `GlazeWM`, `Komorebi`, `AutoHotkey`, `TranslucentTB`, `FanControl`), Media/Audio/Performance (`OBS`, `ShareX`, `Greenshot`, `Flameshot`, `Equalizer APO`, `RTSS`, `MSI Afterburner`, `mpv`, `VLC`, `XnViewMP`, `RPCS3`), and Downloads (`qBittorrent`, `IDM`).
  - **Layer 2 (`customAppConfigRules`):** Define your own app rules in `snapshot.local.json` without editing code.
  - **Layer 3 (Safe Auto-Discovery):** Automatically discovers small (`<= 128 KB`), plain-text config files for *any* other app under `AppData`, `.config`, or `extraConfigDirs` (skipping caches, binaries, and secret filenames) into `restorable-configs\app-configs\_auto-discovered\`.
- **Execution Policy on fresh Windows machines:** Documented `powershell -NoProfile -ExecutionPolicy Bypass -File ...` commands work cleanly on stock Windows PowerShell 5.1.

---

## Default Scope vs. User Extras & Contributions

- **What this repo handles automatically by default:** Complete read-only system/app/CLI/browser/config/project inventories, sanitized restorable editor/terminal/app configs, optional screenshots & bookmarks, optional plain/AES-256 archiving, new-laptop diff/restore, and multi-month delta changelogs—all running **100% locally** with zero secrets leaked.
- **What is up to each user (optional extras):** Any personal extras beyond the default blueprint—such as custom folder overrides in `snapshot.local.json`, ShareX `.sxb` exports, Tampermonkey `.zip` exports, personal installer archives, or private keys/cloud configs added right before local encryption—are completely up to the user.
- **AI Architecture Spec:** See [`guide/AI-SYSTEM-ARCHITECTURE.md`](guide/AI-SYSTEM-ARCHITECTURE.md) for the exact technical specification so any AI or contributor gets identical results.
- **Suggestions & Improvements Welcome:** Issues, ideas, and pull requests to support additional tools, package managers, or edge cases are always welcome.

---

## Open-Source Verification, Security & Disclaimer

- **Open to Inspect — Read-Only, Zero Telemetry, Zero Hidden Uploads:** Every `.ps1` file in this repo is plain-text PowerShell you can read before running. Snapshot creation is **read-only on your source laptop**—it never deletes, moves, or alters any of your existing files, apps, or settings. Nothing is compiled or obfuscated, nothing phones home, and no passwords, cookies, browser history, stream keys, `.env` contents, or private keys are ever collected.
- **Versioning:** Follows [Semantic Versioning](https://semver.org/) (`v1.2.0`, tracked in [`VERSION`](VERSION) and [`CHANGELOG.md`](CHANGELOG.md)).
- **Restore Safety:** `Compare-And-Restore.ps1` defaults to `-Mode Audit` (read-only), supports `-DryRun`, asks `[y/N]` before making changes on a new PC, and backs up existing config files to `.bak` first.
- **Honest Scope:** This toolkit backs up structural inventories, project maps, and sanitized configuration files — **not** personal photos, videos, downloads, databases, or secret credentials. Back up personal files and secrets separately, and always review output before sharing externally.
- **Security & Privacy Details:** See [`guide/SECURITY-AND-PRIVACY.md`](guide/SECURITY-AND-PRIVACY.md). Generated `snapshots/`, `*.zip`, `*.7z`, `*.sxb`, `*.bak`, and `snapshot.local.json` are excluded in `.gitignore`.
- **Ecosystem Tools Referenced:** Built for stock [Windows PowerShell](https://learn.microsoft.com/powershell/), [Microsoft Winget](https://learn.microsoft.com/windows/package-manager/winget/), [7-Zip](https://www.7-zip.org/), [Scoop](https://scoop.sh/), and [Chocolatey](https://chocolatey.org/).
- **License & Warranty:** Released under the [MIT License](LICENSE) **"AS IS"**, without warranty of any kind.
