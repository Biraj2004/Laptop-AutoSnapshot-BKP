# AI System Architecture & Execution Spec (`Laptop-AutoSnapshot-BKP` v1.2.0)

> **Purpose:** Gives any AI assistant (or developer) the exact rules, pipeline, and edge-case behaviors of `Laptop-AutoSnapshot-BKP`, ensuring consistent, zero-secret, local-only results on any Windows 10/11 device.

---

## 1. Non-Negotiable Rules

1. **100% Local & Read-Only on Source Device:**
   - Running `Invoke-Snapshot.ps1` never deletes, moves, or modifies any existing file, app, or Windows setting on the user's machine. Everything is written only inside the target snapshot directory (`snapshots\<COMPUTERNAME>-<Date>\` or `-OutDir`).
   - Nothing is ever uploaded automatically; no telemetry or analytics exist.
2. **Never Zip by Default:**
   - Leave the snapshot folder uncompressed by default so the user can review it or add their own manual files before deciding whether to zip or encrypt (`-Zip`, `-Encrypt`, or `-Zip -Encrypt`).
3. **Zero-Secret Guarantees:**
   - Never capture passwords, API keys, `.env`/`.dev.vars` contents, SSH private keys, browser `Login Data`/`Cookies`/`History`, OBS `service.json`, ShareX `UploadersConfig.json`, or IDM serials/emails.
   - Redact secret-like keys using `secretKeyRegex`, strip inline URL credentials (`https://user:token@`), and log secret/dotfile paths only (`config-and-secrets-paths-only.txt`).
4. **Public Repo Hygiene:**
   - `.gitignore` must exclude `snapshots/`, `output/`, `*.zip`, `*.7z`, `*.sha256`, `*.sxb`, `*.bak`, `snapshot.local.json`, and generated snapshot subfolders.
5. **Clean UTF-8 & Continuous Delta History:**
   - `Save-Utf8NoBomText` strips `\0` null bytes (from tools like `wsl --list --verbose`).
   - `Update-SnapshotChangelog.ps1` reads prior `snapshot-manifest.json` before overwriting, carries forward `01-CHANGELOG-AND-UPDATES.txt`, and logs exact `[+]` Added, `[~]` Updated/Replaced, and `[-]` Removed entries.

---

## 2. What Is Provided by Default vs. User Extras

- **Provided by Default (Automated, `-Role Full`):**
  - Full 7-module system/app/drive/CLI/browser/calibrated-config/project inventory (`text-snapshots\`)
  - 3-Layer Rule-Based App Engine (`Get-AppConfigCatalog` 30+ app families + `customAppConfigRules` + `Get-DynamicDiscoveredAppConfigs` safe `<= 128 KB` text discovery into `_auto-discovered\`)
  - 11 browser engines (`Brave`, `Chrome`, `Chrome Beta`, `Edge`, `Vivaldi`, `Opera`, `Opera GX`, `Firefox`, `LibreWolf`, `Floorp`, `Zen`)
  - Optional role presets (`-Role Full | Developer | Creator | Minimal`) to scope modules cleanly
  - Structured `snapshot-manifest.json` + date-time delta changelog (`01-CHANGELOG-AND-UPDATES.txt`)
  - Sanitized restorable configs (`restorable-configs\`): VS Code/Cursor/Windsurf profiles + extension scripts, Windows Terminal, PowerShell `ps5`/`ps7`, Starship, `.wslconfig`, sanitized `.gitconfig`, `windows-tweaks.json`, and 3-layer app configs
  - Optional DPI-aware screenshots (`-IncludeVisuals`) & Chromium bookmarks JSON (`-IncludeBookmarks`)
  - New-laptop audit & selective restore (`Compare-And-Restore.ps1` with `-Mode Audit | Winget | VSCode | Cursor | Windsurf | Tweaks | Terminal | All`)
- **Up to the User (Optional Extras):**
  - Adding custom folders via gitignored `snapshot.local.json`
  - Manually exporting Tampermonkey userscripts `.zip`, ShareX `.sxb`, or separate backups of personal installers, vaults, `.ssh` keys, or `rclone.conf` before encrypting
  - Choosing whether and how to archive/encrypt for cloud storage

---

## 3. Pipeline Execution Order

1. `Invoke-Snapshot.ps1` loads `snapshot.config.example.json` merged with optional `snapshot.local.json`, locates any prior `snapshot-manifest.json` + `01-CHANGELOG-AND-UPDATES.txt`.
2. `scripts\Update-Text-Snapshots.ps1` captures modules `[1/7]`–`[7/7]`.
3. `scripts\Export-Restorable-Configs.ps1` writes clean `restorable-configs\` (unless `-SkipRestorable`).
4. `scripts\Capture-Visual-Snapshots.ps1` captures `visual-screenshots\` (only if `-IncludeVisuals` or `includeVisualsByDefault: true`).
5. `Invoke-Snapshot.ps1` writes `00-INDEX-AND-AI-GUIDE.txt` and runs `scripts\Update-SnapshotChangelog.ps1` (updating `01-CHANGELOG-AND-UPDATES.txt` + `snapshots\CHANGELOG-HISTORY.txt`).
6. `scripts\New-SnapshotArchive.ps1` runs only if `-Zip` or `-Encrypt` is explicitly passed.
