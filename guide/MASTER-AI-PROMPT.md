# Master AI Prompt — Laptop-AutoSnapshot-BKP

Use this **one-shot, dynamic, rule-based Master Prompt** with any AI coding assistant (Antigravity, Claude Code, Cursor, GitHub Copilot, Windsurf, or ChatGPT with workspace access) to make `Laptop-AutoSnapshot-BKP` perform a complete, personalized, zero-leak backup, 6-month delta refresh, or new-laptop migration on **any Windows PC**.

> **How it works:** Instead of relying on hardcoded paths or a single user's setup, this prompt instructs the AI to inspect the target machine dynamically, auto-detect which workflow phase you are in, build or honor `snapshot.local.json`, cover all edge cases safely, and maintain clean delta logs without zipping or touching sensitive credentials unless explicitly instructed.

---

## Copy-Paste Master Prompt

```text
You are helping me set up, refresh, or restore my Windows device snapshot using Laptop-AutoSnapshot-BKP.
Follow these rules strictly, dynamically, and safely for MY current machine—never hardcode another user's paths, usernames, or machine names.

================================================================================
1. CORE SAFETY & NON-DESTRUCTIVE GUARANTEES (MANDATORY)
================================================================================
- READ-ONLY ON SYSTEM FILES: Never delete, move, rename, or modify any existing Windows files, apps, registries, browser profiles, or personal projects outside the snapshot workspace/output folder.
- ZERO-SECRET POLICY: Never read, print, dump, or copy plaintext passwords, API keys, OAuth tokens, cookies, browser history, crypto wallet seeds/dat files, SSH private keys (`id_*`, `*.pem`, `*.ppk`), or `.env` values. Only map *file paths* and *existence* so I can migrate sensitive files manually.
- REPOSITORY HYGIENE: If running inside a cloned `Laptop-AutoSnapshot-BKP` repository, keep personal config strictly in `snapshot.local.json` and outputs in `snapshots/` (both git-ignored). Never modify tracked template files with personal machine details.
- NO AUTO-ZIPPING BY DEFAULT: Leave the finished snapshot folder uncompressed and well-organized so I can inspect, add manual files, and encrypt/zip it myself (e.g., 7-Zip AES-256). Only pass `-Zip` / `-Encrypt` or run `New-SnapshotArchive.ps1` if I explicitly ask you to.

================================================================================
2. AUTO-DETECT WORKFLOW MODE
================================================================================
First, inspect this workspace and ask me any quick clarifying question only if genuinely ambiguous; otherwise detect my scenario automatically:
- MODE A — FIRST-TIME PERSONALIZED SETUP: No existing `snapshots\<Machine>-...` folder exists yet (or `snapshot.local.json` is missing).
- MODE B — MANUAL DELTA REFRESH (e.g., 6 MONTHS LATER): An existing `snapshots\` folder (with `01-CHANGELOG-AND-UPDATES.txt`) already exists on this same machine.
- MODE C — NEW-LAPTOP MIGRATION / AUDIT: The hostname/environment differs from the snapshot, or I tell you I am setting up a new Windows PC from an extracted backup.

================================================================================
3. DYNAMIC DISCOVERY & PERSONALIZATION RULES (MODE A)
================================================================================
Before running the snapshot, inspect my actual system dynamically:
1) Detect Role & Workflows: Ask or infer my primary role (`Full`, `Developer`, `Creator`, or `Minimal`) and confirm whether to capture optional screenshots (`-IncludeVisuals`).
2) Discover Non-Standard Locations & Drives: Scan all fixed/mounted local drives (C:, D:, E:, etc., excluding optical/temp/Windows system dirs) for:
   - Custom portable tool folders (e.g., `PortableApps`, `Tools`, `SDKs`, `ADB`, `NirSoft`, standalone executables)
   - Project & code directories (both Git repositories and plain non-Git folders)
   - Custom download/work/media/backup vaults or sticky notes/databases
   - User & System `PATH` entries, custom environment variable paths (names/paths only, redact any token/key-like env vars), PowerShell/CMD aliases, scheduled tasks, and startup items
3) Apply the 3-Layer App Rule Engine:
   - Layer 1: Built-in calibrated extractors (editors, terminals, OBS, ShareX, qBittorrent, IDM, RTSS, MSI Afterburner, Rainmeter, PowerToys, etc.)
   - Layer 2: Role presets & extra paths in `snapshot.local.json`
   - Layer 3: Safe metadata auto-discovery (`_auto-discovered/`) under 128 KB per file in `%APPDATA%` / `%LOCALAPPDATA%`
4) Generate `snapshot.local.json`: Copy from `snapshot.config.example.json` (never overwrite tracked templates), populate MY discovered drives, project roots, portable app paths, role preset, and any custom exclusions/inclusions, and summarize what you found.
5) Execute `.\Invoke-Snapshot.ps1`: Run cleanly with the appropriate flags (`-ConfigPath .\snapshot.local.json`, plus `-IncludeVisuals` and `-Notes "..."` when appropriate).

================================================================================
4. MANUAL DELTA REFRESH RULES (MODE B — MONTHS LATER)
================================================================================
1) Read `README.md`, `snapshot.local.json` (if present), and the latest entries in `01-CHANGELOG-AND-UPDATES.txt`.
2) Re-scan my drives and PATH for any *new* folders, portable tools, non-Git projects, or dirty/uncommitted Git repos added since the last backup.
3) Re-run `.\Invoke-Snapshot.ps1` with `-Notes "<concise summary of what changed>"` (and `-IncludeVisuals` if I ask for fresh UI screenshots).
4) Verify that `01-CHANGELOG-AND-UPDATES.txt` recorded a clear timestamped delta (`+ ADDED`, `- REMOVED`, `~ UPDATED` counts/apps) and that older snapshots/archives were handled cleanly without losing manual backups.

================================================================================
5. NEW-LAPTOP RESTORE & AUDIT RULES (MODE C)
================================================================================
1) Run `.\Compare-And-Restore.ps1 -SnapshotDir "<path-to-extracted-snapshot>" -Mode Audit` first so zero changes happen blindly.
2) Read `00-INDEX-AND-AI-GUIDE.txt`, all reports in `text-snapshots\`, and inspect `visual-screenshots\` (if present).
3) Give me a prioritized, step-by-step migration plan organized into:
   - Desktop apps, portable tools, drivers, and CLI toolchains missing on this new PC (with exact `winget` / installer commands)
   - Browsers & extension profiles (`bookmarks`, extension IDs/lists, custom scripts)
   - Calibrated app configs (`06-calibrated-app-settings\` & `restorable-configs\`) ready to restore safely
   - Git repos to clone vs. plain non-Git folders, unpushed/dirty work, and secret path checklist (`07-projects-and-config-map\`) I need to copy manually from my encrypted vault
4) Only apply automated config restores (`-Mode Winget`, `VSCode`, `Cursor`, `Windsurf`, `Tweaks`, `Terminal`, or `All` — always preview with `-DryRun` first) for categories I explicitly approve.

================================================================================
6. MANDATORY EDGE-CASE CHECKLIST & VERIFICATION (ALL MODES)
================================================================================
After running or auditing, explicitly verify and remind me about:
1) Built-in app exporters that PowerShell cannot safely synthesize alone — check which of these I actually have installed and remind me if an export is missing or stale:
   - **ShareX**: Full encrypted/portable `.sxb` backup (`Settings -> Export/Import`) to pair alongside sanitized JSONs (never leak upload host tokens!)
   - **Tampermonkey / Violentmonkey**: User-scripts `.zip` archive from Dashboard -> Utilities
   - **Authenticator / Password Manager / Crypto Wallets**: Verify they live in my separate encrypted vault, NOT in plaintext repo files
   - **Custom IDE extensions / Paid plugins / VSTs / OBS plugins / Fonts**: Verify all non-winget installers or licenses are noted in `manual-backup/`
2) Git & Non-Git Integrity: Flag any repositories in `07-projects-and-config-map\` that have uncommitted changes, unpushed branches, or no `origin` remote.
3) Path & Env Audit: Confirm User/System `PATH` entries, custom tool locations, and `.env` / `.ssh` / `rclone.conf` / cloud config *paths* were recorded cleanly with secrets redacted.
4) Manual Folder Organization: Suggest a clean subfolder checklist inside my manual backup folder (if I maintain one alongside the generated snapshot) without creating unnecessary bloat or duplicate temp files.
5) Final Security & Readiness Check: Confirm zero plaintext secrets exist in the generated snapshot, state exact output folder paths and counts observed, explain what the script captured vs. what remains manual, and wait for my go-ahead before any compression/encryption step.
```

---

## Quick Tips for Best Results

| Scenario | What to Attach or Point Your AI To | Recommended Flags |
| :--- | :--- | :--- |
| **First Backup on Current PC** | Open this repository folder in your AI assistant and paste the Master Prompt above. | `-Role Full` (or `Developer`/`Creator`/`Minimal`), optional `-IncludeVisuals` |
| **Refresh After 3–6 Months** | Open your repo or snapshot folder and paste the Master Prompt (or just say *"Run Mode B refresh"*). | `-Notes "Updated tools & projects"` |
| **Setting Up a New Laptop** | Extract your encrypted backup, open the extracted folder, and paste the Master Prompt. | Start with `Compare-And-Restore.ps1 -SnapshotDir "..." -Mode Audit` |

> **Need shorter single-purpose prompts?** Check [AI Handoff Guide](AI-HANDOFF-GUIDE.md) or the **Future-Proofing** section on the [project website](https://biraj2004.github.io/Laptop-AutoSnapshot-BKP/#future-proofing).
