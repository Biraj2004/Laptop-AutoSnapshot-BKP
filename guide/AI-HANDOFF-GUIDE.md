# AI Handoff Guide (Using Your Snapshot on a New Laptop)

One of the biggest superpowers of this toolkit is that its output is structured for **both humans and AI coding assistants** (Antigravity, Claude, ChatGPT, Copilot, Cursor, etc.).

> **Want the full one-shot rule engine?** Use the **[Master AI Prompt](MASTER-AI-PROMPT.md)** — a dynamic, generic, rule-based prompt that auto-detects First-Time Setup, 6-Month Refresh, or New-Laptop Recovery, builds your personalized `snapshot.local.json`, discovers custom drives/folders/tools, and enforces every security & edge-case rule automatically.

## Step 1: Extract Your Encrypted Snapshot on the New Laptop

1. Download your encrypted archive from cloud storage and decrypt/extract it (for example, to `C:\Temp\OldLaptopSnapshot` or `D:\OldLaptopSnapshot`).
2. Clone this repository on your new laptop:
   ```powershell
   git clone https://github.com/<your-username>/Laptop-AutoSnapshot-BKP.git
   cd Laptop-AutoSnapshot-BKP
   ```

## Step 2: Run the Built-In Automated Diff First

Before asking an AI anything, run the local comparison script in **Audit** (read-only) mode:

```powershell
.\Compare-And-Restore.ps1 -SnapshotDir "D:\OldLaptopSnapshot" -Mode Audit
```

This immediately shows:
- Missing `winget` / `scoop` / `chocolatey` packages
- Missing CLI toolchains (`node`, `python`, `rust`, `go`, `git`, `ffmpeg`, etc.)
- Missing VS Code / Cursor / Windsurf extensions
- Differences in Windows UI, mouse, keyboard, and Explorer tweaks

*(You can also run `-Mode All -DryRun` or individual modes like `-Mode VSCode`, `-Mode Cursor`, `-Mode Windsurf`, `-Mode Tweaks`, or `-Mode Terminal`.)*

## Step 3: Paste This Prompt to Your AI Assistant

Replace `<SNAPSHOT_PATH>` with the folder where you extracted your old laptop's snapshot:

> Read `<SNAPSHOT_PATH>\00-INDEX-AND-AI-GUIDE.txt`, all files inside `<SNAPSHOT_PATH>\text-snapshots\`, and inspect `<SNAPSHOT_PATH>\visual-screenshots\` if present.
>
> Compare that snapshot against this new Windows laptop right now and give me a prioritized restoration plan:
> 1. **Missing Apps & Tools:** Which desktop apps (`winget-export.json`, `desktop-and-store-apps.txt`), portable apps, CLI toolchains, and browser extensions from my old laptop are missing here? Give me exact `winget` / install commands.
> 2. **Calibrated Settings & Tweaks:** Which tuned settings in `06-calibrated-app-settings\calibrated-configs-dump.txt` (PowerToys, OBS, ShareX, RTSS, qBittorrent, Windows Terminal, VS Code, Power Plan, Mouse/Keyboard/Explorer tweaks) should be restored so this device feels like my old one?
> 3. **Manual & Git Checklist:** Based on `07-projects-and-config-map\`, remind me which GitHub repos to clone, which non-Git folders or `.env` files need manual transfer, and which secret/config paths (like `.ssh`, `.aws`, `rclone.conf`) I need to migrate securely.

---

## Future-Proofing: Updating Your Snapshot Months Later

When you run `Invoke-Snapshot.ps1` again months later (manually or by asking an AI):

1. It automatically locates your previous `snapshot-manifest.json`, carries forward `01-CHANGELOG-AND-UPDATES.txt`, and appends a **date-time-stamped delta entry** showing every app, Winget package, CLI tool, VS Code/Cursor/browser extension, Windows tweak, and project that was **Added (`+`)**, **Updated/Replaced (`~`)**, or **Removed (`-`)**.
2. A continuous master copy is also kept at `snapshots\CHANGELOG-HISTORY.txt` (gitignored).

### Prompt to Give an AI Months Later (Same Laptop)

> Read `README.md`, `guide/AI-SYSTEM-ARCHITECTURE.md`, `snapshot.local.json` (if present), and the latest entry in `01-CHANGELOG-AND-UPDATES.txt`. Re-run `.\Invoke-Snapshot.ps1` (pass `-Notes "..."` summarizing major changes, and `-IncludeVisuals` if I want fresh screenshots), check `07-projects-and-config-map\local-projects-and-non-github.txt` for any new non-Git or uncommitted repos, remind me to refresh ShareX `.sxb` / Tampermonkey exports if needed, and verify the new delta changelog entry. Do not create a `.zip` unless I ask.
