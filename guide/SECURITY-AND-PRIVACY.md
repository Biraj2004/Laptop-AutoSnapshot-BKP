# Security & Privacy Model

This toolkit is designed under a **Zero-Secret Snapshot** philosophy. Whether you inspect the generated files locally, store an encrypted archive in cloud storage, or hand the text inventory to an AI assistant on a new laptop, sensitive credentials are never dumped.

## 1. Never Captured (Strict Exclusions)

- **Passwords & Browser Credentials:** Browser `Login Data`, `Cookies`, `History`, `Web Data`, and `Local State` are never read. Only extension IDs/names from `manifest.json` (and optional `Bookmarks` JSON if explicitly enabled with `-IncludeBookmarks`) are inspected.
- **API Keys, Tokens & `.env` Contents:** `.env`, `.dev.vars`, `.npmrc` tokens, cloud CLI credentials (`~/.aws`, `~/.azure`, `~/.config/gcloud`, `rclone.conf`), and SSH private keys (`id_rsa`, `id_ed25519`, `.ppk`, `.pem`) are **never** copied or printed.
  - Instead, `07-projects-and-config-map/config-and-secrets-paths-only.txt` records **only their file/folder paths** so you have a migration checklist of what to transfer manually via a secure channel or password manager.
- **Software License Keys & Emails:** Registry dumps for apps like IDM explicitly filter out `Serial`, `Email`, `FName`, `LName`, `Reg`, `Key`, `Auth`, `Proxy`, `Cookie`, `Token`.
- **Stream Keys & Uploader Tokens:**
  - OBS Studio captures `basic.ini` and `streamEncoder.json` only — `service.json` (stream keys) is excluded.
  - ShareX captures `ApplicationConfig.json` and `HotkeysConfig.json` only — `UploadersConfig.json` (OAuth/API tokens) is excluded.
  - qBittorrent redacts `Password`, `Auth`, `Cookie`, `RSS`, `WebUI\Username`, `WebUI\Password`, `Proxy\Username`, `Proxy\Password`, `Session`.
- **Environment Variables & Git Remotes:**
  - Environment variable names matching the secret pattern (`key`, `token`, `secret`, `pass`, `pwd`, `auth`, `credential`, `cookie`, `bearer`, `private`, `serial`, `regcode`, `license`) have their values replaced with `[REDACTED]`.
  - Git remote URLs containing embedded HTTPS credentials (`https://user:token@github.com/...`) have credentials stripped (`https://[REDACTED]@github.com/...`).
- **Personal Media & Document Dumps:** Pictures, videos, downloads, personal documents, and full repo source trees are never copied.
- **3-Layer App Engine Guardrails (`Test-IsLikelyTextFile` & `Get-DynamicDiscoveredAppConfigs`):** Auto-discovery skips binary files (null bytes), files larger than `maxConfigFileKB` (`128 KB` default), browser/cache/log directories (`Microsoft`, `Google`, `Cache`, `GPUCache`, `CrashDumps`, `IndexedDB`, etc.), and secret-named files (`secret`, `token`, `auth`, `cred`, `pass`, `key`, `cookie`, `history`, `session`, `login`, `wallet`, `license`, `uploader`, `service.json`, `oauth`, `telemetry`, `state.vscdb`), and passes all text through `Get-RedactedLines`.

## 2. Repository Hygiene (`.gitignore`)

The `.gitignore` file blocks:
- `snapshots/`, `output/`
- `*.zip`, `*.7z`, `*.sha256`, `*.enc`
- `snapshot.local.json`
- Legacy/generated directories (`text-snapshots/`, `visual-screenshots/`, `restorable-configs/`, `manual-backups/`)

Always run `git status` before pushing any changes to your fork to ensure only script/doc changes are staged.

## 3. Open-Source Verification ("Inspect Before You Run")

Every script in this repository is **plain-text PowerShell** with zero compiled binaries, zero obfuscation, zero telemetry, and zero automatic cloud uploads:

- **100% Read-Only on Your Source Laptop:** Running `Invoke-Snapshot.ps1` never deletes, moves, or modifies any of your existing files, installed apps, or Windows settings—it only writes new report and sanitized config copies inside its own `snapshots\` (or `-OutDir`) folder. (Only `Compare-And-Restore.ps1` modifies a *new* PC when explicitly run with a restore `-Mode` and confirmed with `y`.)
- **No hidden network calls:** Only optional `winget` / `scoop` / `choco` list/export commands query your local package manager state. Nothing ever uploads files, analytics, or crash reports.
- **Verify in 30 seconds:** Search the `scripts/` folder for `Invoke-WebRequest`, `Invoke-RestMethod`, `Login Data`, or `Cookies` to confirm none of them exist, and read the generated `.txt`/`.json` output in `snapshots/` before ever zipping or storing it.

## 4. Recommended Cloud Storage Workflow

Even though secrets are redacted, your snapshot still contains your machine's installed app list, local directory names, and Wi-Fi SSID names. Archiving is optional (not zipped by default), and whether you password-protect the archive or keep it unencrypted is completely up to your preference:

1. **Password-protected (recommended for cloud storage):**
   - `.\scripts\New-SnapshotArchive.ps1 -SnapshotDir ".\snapshots\<FOLDER>" -Encrypt` creates an AES-256 encrypted `.7z` (`-mhe=on` encrypts filenames too).
   - Add `-Format Zip` (`-Encrypt -Format Zip`) if you specifically want a password-protected AES-256 `.zip`.
2. **Unencrypted `.zip` (or manual zipping):** Omit `-Encrypt` to create a standard `.zip`, or zip/encrypt the folder manually with VeraCrypt, Cryptomator, 7-Zip, or `age`.
3. Store your encryption passphrase in your password manager (Bitwarden, 1Password, KeePassXC), and verify the `.sha256` checksum after downloading on your new laptop.

## 5. Honest Scope & Disclaimer

- **Blueprints, not full disk clones:** This toolkit backs up inventories, project maps, and sanitized configuration files — **not** your personal photos, videos, downloads, databases, or secret keys. Back up personal files and secrets separately.
- **Pattern-based redaction:** Secret masking uses regular expressions (`secretKeyRegex` in `snapshot.config.example.json`). Always review your generated snapshot if you ever plan to share text files externally.
- **Manual additions:** If you manually copy sensitive files (like `rclone.conf`, `.sxb`, or private archives) into a snapshot folder before archiving, keep that folder private and encrypt the archive before uploading to cloud storage.
- **License:** Provided **"AS IS"** without warranty under the [MIT License](../LICENSE).
