(function () {
  "use strict";

  // 1. Theme toggle (Light / Dark)
  var themeToggle = document.getElementById("theme-toggle");
  var themeIcon = document.getElementById("theme-icon");
  function updateThemeIcon() {
    if (!themeIcon) return;
    var isDark = document.documentElement.getAttribute("data-theme") === "dark";
    themeIcon.innerHTML = isDark
      ? '<path d="M21 12.79A9 9 0 1 1 11.21 3 7 7 0 0 0 21 12.79z"/>'
      : '<circle cx="12" cy="12" r="4"/><path d="M12 2v2M12 20v2M4.93 4.93l1.41 1.41M17.66 17.66l1.41 1.41M2 12h2M20 12h2M4.93 19.07l1.41-1.41M17.66 6.34l1.41-1.41"/>';
  }
  updateThemeIcon();

  if (themeToggle) {
    themeToggle.addEventListener("click", function () {
      var isDark = document.documentElement.getAttribute("data-theme") === "dark";
      var next = isDark ? "light" : "dark";
      if (next === "dark") {
        document.documentElement.setAttribute("data-theme", "dark");
      } else {
        document.documentElement.removeAttribute("data-theme");
      }
      localStorage.setItem("las-theme", next);
      updateThemeIcon();
    });
  }

  // 2. Background Scroll Lock Manager (iOS-safe: preserves scrollY without layout shift)
  var lockedScrollY = 0;
  var activeOverlay = null;
  var lastFocusedEl = null;
  var backdrop = document.getElementById("overlay-backdrop");
  var quickSheet = document.getElementById("quickstart-sheet");
  var mobileDrawer = document.getElementById("mobile-drawer");
  var menuOpenBtn = document.getElementById("menu-open");

  function lockBodyScroll() {
    if (document.body.classList.contains("scroll-locked")) return;
    lockedScrollY = window.scrollY || window.pageYOffset || 0;
    document.body.style.top = "-" + lockedScrollY + "px";
    document.body.classList.add("scroll-locked");
  }

  function unlockBodyScroll() {
    if (!document.body.classList.contains("scroll-locked")) return;
    document.body.classList.remove("scroll-locked");
    document.body.style.top = "";
    window.scrollTo(0, lockedScrollY);
  }

  function closeActiveOverlay() {
    if (!activeOverlay) return;
    activeOverlay.classList.remove("is-open");
    activeOverlay.setAttribute("aria-hidden", "true");
    if (backdrop) {
      backdrop.classList.remove("is-open");
      backdrop.setAttribute("aria-hidden", "true");
    }
    if (menuOpenBtn) {
      menuOpenBtn.setAttribute("aria-expanded", "false");
    }
    activeOverlay = null;
    unlockBodyScroll();
    if (lastFocusedEl && typeof lastFocusedEl.focus === "function") {
      lastFocusedEl.focus();
    }
  }

  function openOverlay(el, triggerEl) {
    if (activeOverlay && activeOverlay !== el) {
      closeActiveOverlay();
    }
    lastFocusedEl = triggerEl || document.activeElement;
    activeOverlay = el;
    lockBodyScroll();
    if (backdrop) {
      backdrop.classList.add("is-open");
      backdrop.setAttribute("aria-hidden", "false");
    }
    el.classList.add("is-open");
    el.setAttribute("aria-hidden", "false");
    var firstFocusable = el.querySelector("button, a, input, select");
    if (firstFocusable) firstFocusable.focus();
  }

  var openQuickBtn = document.getElementById("open-quickstart");
  var closeQuickBtn = document.getElementById("close-quickstart");
  var jumpPersonalize = document.getElementById("qs-jump-personalize");

  if (openQuickBtn && quickSheet) {
    openQuickBtn.addEventListener("click", function () {
      openOverlay(quickSheet, openQuickBtn);
    });
  }
  if (closeQuickBtn) {
    closeQuickBtn.addEventListener("click", closeActiveOverlay);
  }
  if (jumpPersonalize) {
    jumpPersonalize.addEventListener("click", closeActiveOverlay);
  }
  var closeDrawerBtn = document.getElementById("close-drawer");
  var drawerQuickBtn = document.getElementById("drawer-quickstart");

  if (menuOpenBtn && mobileDrawer) {
    menuOpenBtn.addEventListener("click", function () {
      if (activeOverlay === mobileDrawer) {
        closeActiveOverlay();
      } else {
        menuOpenBtn.setAttribute("aria-expanded", "true");
        openOverlay(mobileDrawer, menuOpenBtn);
      }
    });
  }
  if (closeDrawerBtn) {
    closeDrawerBtn.addEventListener("click", closeActiveOverlay);
  }
  if (drawerQuickBtn && quickSheet) {
    drawerQuickBtn.addEventListener("click", function () {
      openOverlay(quickSheet, menuOpenBtn);
    });
  }
  if (backdrop) {
    backdrop.addEventListener("click", closeActiveOverlay);
  }
  document.addEventListener("keydown", function (e) {
    if (e.key === "Escape" && activeOverlay) {
      closeActiveOverlay();
    }
  });

  // 2b. Fast Smooth Scroll (iOS ease-out curve) with exact top-bar breathing gap & top-bar click-to-top
  var activeScrollRaf = 0;
  var prefersReducedMotion = window.matchMedia && window.matchMedia("(prefers-reduced-motion: reduce)").matches;
  var siteHeader = document.querySelector(".site-header");

  function fastSmoothScrollTo(targetY, durationMs) {
    if (activeScrollRaf) {
      cancelAnimationFrame(activeScrollRaf);
      activeScrollRaf = 0;
    }
    var maxScroll = Math.max(0, document.documentElement.scrollHeight - window.innerHeight);
    var destY = Math.max(0, Math.min(targetY, maxScroll));
    var startY = window.scrollY || window.pageYOffset || 0;
    var diff = destY - startY;

    if (prefersReducedMotion || Math.abs(diff) < 2) {
      window.scrollTo(0, destY);
      return;
    }

    var dur = durationMs || 340;
    var startTime = performance.now();

    function step(now) {
      var elapsed = now - startTime;
      var t = Math.min(1, elapsed / dur);
      // Fast ease-out quartic curve (instant response, crisp settle)
      var eased = 1 - Math.pow(1 - t, 4);
      window.scrollTo(0, startY + diff * eased);
      if (t < 1) {
        activeScrollRaf = requestAnimationFrame(step);
      } else {
        activeScrollRaf = 0;
      }
    }

    activeScrollRaf = requestAnimationFrame(step);
  }

  function scrollToAnchor(hash) {
    if (!hash || hash === "#" || hash === "#top") {
      fastSmoothScrollTo(0, 340);
      return;
    }
    var target = document.getElementById(hash.slice(1));
    if (!target) return;

    var headerH = siteHeader ? siteHeader.getBoundingClientRect().height : 64;
    var headEl = target.querySelector(".section-head") || target;
    var visualGap = 28; // Consistent breathing gap below sticky top bar
    var rect = headEl.getBoundingClientRect();
    var currentY = window.scrollY || window.pageYOffset || 0;
    var destY = currentY + rect.top - headerH - visualGap;
    fastSmoothScrollTo(destY, 340);
  }

  document.querySelectorAll('a[href^="#"]').forEach(function (anchor) {
    anchor.addEventListener("click", function (e) {
      var href = anchor.getAttribute("href");
      if (!href || href === "#") return;
      e.preventDefault();
      if (activeOverlay) {
        closeActiveOverlay();
      }
      if (history && history.replaceState) {
        history.replaceState(null, "", href);
      }
      scrollToAnchor(href);
    });
  });

  if (siteHeader) {
    siteHeader.addEventListener("click", function (e) {
      if (e.target.closest("a, button")) return;
      if (history && history.replaceState) {
        history.replaceState(null, "", "#top");
      }
      fastSmoothScrollTo(0, 320);
    });
  }

  window.addEventListener("hashchange", function () {
    if (window.location.hash) {
      scrollToAnchor(window.location.hash);
    }
  });

  // 3. iOS Segmented Control with Spring Sliding Pill
  var heroPreviews = {
    capture: [
      "$ .\\Invoke-Snapshot.ps1 -IncludeVisuals",
      "============================================================",
      " Laptop-AutoSnapshot-BKP v1.2.0 | Role: Full",
      " Machine : WORKSTATION-01 (alex)",
      " Output  : .\\snapshots\\WORKSTATION-01-2026-12-28",
      "============================================================",
      "[1/7] Capturing System, Hardware, Disks, Power & Startup...",
      "[2/7] Capturing Installed Apps & Winget / Scoop / Choco...",
      "[3/7] Capturing All Fixed Drives, Shortcuts & Fonts...",
      "[4/7] Capturing Dev Toolchains & Editor Extensions...",
      "[5/7] Capturing Browser Extension Manifests & PATH...",
      "[6/7] Extracting Calibrated Settings (Secrets Redacted)...",
      "[7/7] Indexing Git Workspaces & Secret Paths Checklist...",
      "Changelog updated: 01-CHANGELOG-AND-UPDATES.txt",
      "Snapshot complete! (Uncompressed folder by default)"
    ].join("\n"),
    delta: [
      "[2027-06-28 19:10:04 +05:30] (WORKSTATION-01)",
      "------------------------------------------------------------",
      "  Summary : DesktopApps=146 | Winget=94 | CLITools=28 | VSCodeExt=62",
      "  Options : Visuals=True | Bookmarks=True",
      "  Notes   : 6-month manual refresh before travel",
      "  Delta since 2026-12-28 13:55:01 +05:30 :",
      "    [+] Added Desktop Apps (2):",
      "        - Cursor (0.48.0)",
      "        - LocalSend (1.16.1)",
      "    [~] Updated/Replaced Desktop Apps (1):",
      "        - 7-Zip 24.09 (24.08 -> 24.09)",
      "    [+] Added vscode Extensions (2):",
      "        - biomejs.biome",
      "        - eamodio.gitlens",
      "    [~] Changed Windows Tweaks (1):",
      "        - TaskbarAl (1 -> 0)"
    ].join("\n"),
    restore: [
      "$ .\\Compare-And-Restore.ps1 -SnapshotDir D:\\OldBackup -Mode Audit",
      "============================================================",
      " Snapshot Audit (Read-Only Diff vs Current Machine)",
      " Snapshot : D:\\OldBackup",
      " Current  : NEW-LAPTOP (alex)",
      "============================================================",
      "[1/4] Checking Winget Packages...",
      "  Snapshot Winget IDs : 94 | Missing here : 18",
      "    [MISSING] Microsoft.PowerToys",
      "    [MISSING] Obsidian.Obsidian",
      "    [MISSING] VideoLAN.VLC",
      "[2/4] Checking CLI Toolchains...",
      "  Missing CLI tools (3): uv, rustc, ffmpeg",
      "[3/4] Checking Editor Extensions...",
      "  VS Code: 62 in snapshot | 62 missing here",
      "[4/4] Checking Windows UI & Mouse Tweaks...",
      "  [DIFF] HideFileExt: current='1' -> snapshot='0'"
    ].join("\n")
  };

  var heroTerm = document.getElementById("hero-terminal");
  var heroPill = document.getElementById("hero-pill");
  var segBtns = document.querySelectorAll(".segmented .seg-btn");
  var currentHeroKey = "capture";

  function moveSegPill(btn) {
    if (!heroPill || !btn) return;
    var left = btn.offsetLeft - 3;
    heroPill.style.width = btn.offsetWidth + "px";
    heroPill.style.transform = "translate3d(" + left + "px, 0, 0)";
  }

  function renderHeroTab(key) {
    currentHeroKey = key;
    if (heroTerm) {
      heroTerm.textContent = heroPreviews[key] || heroPreviews.capture;
    }
    segBtns.forEach(function (btn) {
      var active = btn.getAttribute("data-preview") === key;
      btn.setAttribute("aria-selected", String(active));
      if (active) moveSegPill(btn);
    });
  }

  segBtns.forEach(function (btn) {
    btn.addEventListener("click", function () {
      renderHeroTab(btn.getAttribute("data-preview"));
    });
  });
  window.addEventListener("resize", function () {
    var activeBtn = document.querySelector('.segmented .seg-btn[aria-selected="true"]');
    if (activeBtn) moveSegPill(activeBtn);
  });
  renderHeroTab("capture");

  // 4. Stable Copy Helper (no layout shift)
  function copyText(text, btn) {
    if (!navigator.clipboard) return;
    navigator.clipboard.writeText(text).then(function () {
      if (!btn) return;
      if (!btn.dataset.origText) {
        btn.dataset.origText = btn.textContent;
        btn.style.minWidth = Math.ceil(btn.getBoundingClientRect().width) + "px";
      }
      if (btn._copyTimer) {
        clearTimeout(btn._copyTimer);
      }
      btn.textContent = "Copied";
      btn._copyTimer = setTimeout(function () {
        btn.textContent = btn.dataset.origText || btn.textContent;
        btn.style.minWidth = "";
        delete btn.dataset.origText;
        btn._copyTimer = null;
      }, 1400);
    });
  }

  var copyHeroBtn = document.getElementById("copy-hero-cmd");
  if (copyHeroBtn) {
    copyHeroBtn.addEventListener("click", function () {
      copyText(heroPreviews[currentHeroKey], copyHeroBtn);
    });
  }

  // 5. Interactive Sample Explorer (100% generic fictional PC)
  var sampleFiles = {
    index: {
      name: "00-INDEX-AND-AI-GUIDE.txt",
      note: "Auto-generated machine overview + New-Laptop & Re-Snapshot prompts",
      content: [
        "================================================================================",
        "LAPTOP RECOVERY SNAPSHOT - MASTER INDEX & AI HANDOFF GUIDE",
        "(Dynamic | Zero Passwords, Keys, Cookies, History, or Media Dumps)",
        "================================================================================",
        "",
        "Machine Snapshot",
        "----------------",
        "  Toolkit      : Laptop-AutoSnapshot-BKP v1.2.0",
        "  Role         : Full",
        "  Computer     : WORKSTATION-01",
        "  Model        : Lenovo ThinkPad X1 Carbon",
        "  OS           : Microsoft Windows 11 Pro (Build 26100)",
        "  Generated    : 2026-12-28 13:55:01 +05:30",
        "",
        "Master AI Prompt (Setup / Refresh / Restore)",
        "--------------------------------------------",
        "  See guide\\MASTER-AI-PROMPT.md for the all-in-one dynamic prompt.",
        "",
        "Prompt to Give an AI on Your New Laptop",
        "-----------------------------------------",
        '  "Read 00-INDEX-AND-AI-GUIDE.txt, all files in text-snapshots\\, and inspect',
        '   visual-screenshots\\ (if present). Compare against my new laptop and list:',
        '   1) Missing apps, CLI tools, and browser extensions with winget commands.',
        '   2) Tuned settings from 06-calibrated-app-settings\\ and restorable-configs\\.',
        '   3) Git repos to clone + plain folders & secret paths to transfer manually."'
      ].join("\n")
    },
    changelog: {
      name: "01-CHANGELOG-AND-UPDATES.txt",
      note: "Continuous date-time-stamped delta history across runs",
      content: [
        "================================================================================",
        "SNAPSHOT CHANGELOG & DELTA HISTORY LOG",
        "================================================================================",
        "",
        "[2026-12-28 13:55:01 +05:30] (WORKSTATION-01)",
        "--------------------------------------------------------------------------------",
        "  Summary : DesktopApps=144 | Winget=92 | CLITools=26 | VSCodeExt=60 | Projects=12",
        "  Options : Visuals=True | Bookmarks=True",
        "  Baseline : Initial structured manifest recorded.",
        "",
        "[2027-06-28 19:10:04 +05:30] (WORKSTATION-01)",
        "--------------------------------------------------------------------------------",
        "  Summary : DesktopApps=146 | Winget=94 | CLITools=28 | VSCodeExt=62 | Projects=14",
        "  Notes   : Mid-year manual refresh",
        "  Delta since 2026-12-28 13:55:01 +05:30 :",
        "    [+] Added Desktop Apps (2):",
        "        - Cursor (0.48.0)",
        "        - LocalSend (1.16.1)",
        "    [~] Updated/Replaced Desktop Apps (1):",
        "        - 7-Zip 24.09 (24.08 -> 24.09)",
        "    [+] Added Local Projects (2):",
        "        - D:\\Projects :: cli-notes-sync (Git-Synced | branch=main | dirty=0)"
      ].join("\n")
    },
    apps: {
      name: "02-installed-apps/desktop-and-store-apps.txt + winget-export.json",
      note: "Registry uninstall entries + Winget / Scoop / Chocolatey exports",
      content: [
        "SNAPSHOT 02: INSTALLED APPLICATIONS, STORE PACKAGES & PACKAGE MANAGERS",
        "",
        "================================================================================",
        "DESKTOP PROGRAMS FROM WINDOWS REGISTRY (144 entries)",
        "================================================================================",
        "DisplayName                DisplayVersion  Publisher",
        "-----------                --------------  ---------",
        "7-Zip 24.09 (x64)          24.09           Igor Pavlov",
        "Git                        2.47.1          The Git Development Community",
        "Microsoft PowerToys        0.87.1          Microsoft Corporation",
        "OBS Studio                 31.0.0          OBS Project",
        "ShareX                     17.0.0          ShareX Team",
        "",
        "================================================================================",
        "PACKAGE EXPORTS GENERATED",
        "================================================================================",
        "  - winget-export.json   (re-installable via Compare-And-Restore.ps1 -Mode Winget)",
        "  - scoop-export.json    (generated automatically if scoop is installed)",
        "  - choco-packages.txt   (generated automatically if choco is installed)"
      ].join("\n")
    },
    dev: {
      name: "04-dev-and-toolchains/languages-packages-vscode-wsl.txt",
      note: "40+ CLI binaries, language packages, editors, and WSL distros",
      content: [
        "================================================================================",
        "DETECTED CLI TOOL PATHS",
        "================================================================================",
        "git            -> C:\\Program Files\\Git\\cmd\\git.exe",
        "gh             -> C:\\Program Files\\GitHub CLI\\gh.exe",
        "node           -> C:\\nvm4w\\nodejs\\node.exe",
        "pnpm           -> C:\\Users\\alex\\AppData\\Local\\pnpm\\pnpm.cmd",
        "python         -> C:\\Users\\alex\\AppData\\Local\\Programs\\Python\\Python313\\python.exe",
        "uv             -> C:\\Users\\alex\\.local\\bin\\uv.exe",
        "rustc          -> C:\\Users\\alex\\.cargo\\bin\\rustc.exe",
        "go             -> C:\\Program Files\\Go\\bin\\go.exe",
        "code           -> C:\\Users\\alex\\AppData\\Local\\Programs\\Microsoft VS Code\\bin\\code.cmd",
        "cursor         -> C:\\Users\\alex\\AppData\\Local\\Programs\\cursor\\resources\\app\\bin\\cursor.cmd",
        "",
        "================================================================================",
        "WSL DISTRIBUTIONS",
        "================================================================================",
        "  NAME            STATE           VERSION",
        "* Ubuntu-24.04    Stopped         2"
      ].join("\n")
    },
    calibrated: {
      name: "06-calibrated-app-settings/calibrated-configs-dump.txt",
      note: "Tuned app & Windows settings with secrets automatically redacted",
      content: [
        "================================================================================",
        "WINDOWS TWEAKS: EXPLORER, THEME, MOUSE, KEYBOARD, DISPLAY",
        "================================================================================",
        "  AppsUseLightTheme = 0",
        "  Hidden = 1",
        "  HideFileExt = 0",
        "  MouseSensitivity = 10",
        "  KeyboardSpeed = 31",
        "",
        "================================================================================",
        "QBITTORRENT SETTINGS (AUTH/RSS/PASSWORDS REDACTED)",
        "================================================================================",
        "  Downloads\\SavePath = D:\\Downloads",
        "  WebUI\\Password_PBKDF2 = [REDACTED]",
        "",
        "================================================================================",
        "OBS STUDIO PROFILES (STREAM KEYS EXCLUDED)",
        "================================================================================",
        "  [Output]",
        "  Mode=Simple",
        "  RecFormat2=mkv"
      ].join("\n")
    },
    projects: {
      name: "07-projects-and-config-map/local-projects-and-non-github.txt",
      note: "Flags plain non-Git folders, dirty repos, local .env, and secret paths",
      content: [
        "================================================================================",
        "WORKSPACE: D:\\Projects",
        "================================================================================",
        "[portfolio-draft] (PLAIN FOLDER - NOT ON GIT!) -> D:\\Projects\\portfolio-draft",
        "",
        "[saas-starter] (ATTENTION | branch=main | dirty=4)",
        "  Remote   : origin https://github.com/example/saas-starter.git",
        "  LocalEnv : .env.local (NOT in git)",
        "",
        "[dotfiles] (Git-Synced | branch=main | dirty=0)",
        "  Remote   : origin https://github.com/example/dotfiles.git",
        "",
        "--------------------------------------------------------------------------------",
        "See config-and-secrets-paths-only.txt for .ssh, .aws, .gnupg, rclone paths only."
      ].join("\n")
    },
    restorable: {
      name: "restorable-configs/",
      note: "Clean, ready-to-apply non-secret configs & extension installers",
      content: [
        "restorable-configs/",
        "├── vscode-profile/",
        "│   ├── settings.json",
        "│   ├── keybindings.json",
        "│   ├── snippets/",
        "│   ├── vscode-extensions.txt",
        "│   └── Install-vscode-Extensions.ps1",
        "├── cursor-profile/           (if Cursor is installed)",
        "├── windows-terminal/         (settings.json)",
        "├── powershell-profile/       (ps5-profile.ps1, ps7-profile.ps1)",
        "├── starship/                 (starship.toml)",
        "├── wsl/                      (.wslconfig)",
        "├── git/                      (gitconfig.sanitized)",
        "├── windows-tweaks/           (windows-tweaks.json)",
        "├── app-configs/",
        "│   ├── PowerToys/, Everything/, GlazeWM/, WezTerm/",
        "│   ├── Neovim/, Zed/, SublimeText/, OBS-Profiles/",
        "│   ├── qBittorrent/, RTSS-Profiles/, mpv/, ShareX/",
        "│   └── _auto-discovered/       (any other safe AppData/.config app)",
        "└── browser-bookmarks/        (optional JSON + Tampermonkey reminder)"
      ].join("\n")
    }
  };

  var treeBtns = document.querySelectorAll(".explorer-nav .tree-btn");
  var viewerName = document.getElementById("viewer-filename");
  var viewerNote = document.getElementById("viewer-note");
  var viewerCode = document.getElementById("viewer-code");

  function renderSampleFile(key) {
    var item = sampleFiles[key] || sampleFiles.index;
    if (viewerName) viewerName.textContent = item.name;
    if (viewerNote) viewerNote.textContent = item.note;
    if (viewerCode) viewerCode.textContent = item.content;
    treeBtns.forEach(function (b) {
      b.setAttribute("aria-selected", String(b.getAttribute("data-file") === key));
    });
  }

  treeBtns.forEach(function (b) {
    b.addEventListener("click", function () {
      renderSampleFile(b.getAttribute("data-file"));
    });
  });
  renderSampleFile("index");

  // 5b. Complete Scripts & Options Reference Tabs
  var optionGroups = {
    invoke: [
      ["-Role <preset>", "Full", "Choose a role preset: Full (all 7 modules), Developer, Creator, or Minimal."],
      ["-OutDir \"<path>\"", "snapshots\\<PC>-<Date>", "Save the snapshot into a specific folder path of your choice."],
      ["-ConfigPath \"<file>\"", "snapshot.local.json", "Load a custom JSON configuration file for project roots or exclusions."],
      ["-IncludeVisuals", "Off", "Briefly minimize windows and capture DPI-aware PNGs of desktop, drives, and Settings."],
      ["-SkipRestorable", "Off", "Skip generating the restorable-configs\\ folder (only write text reports)."],
      ["-IncludeBookmarks", "Off", "Copy Chromium Bookmarks JSON (URLs and folders only; never passwords or history)."],
      ["-Zip", "Off", "Package the snapshot folder into an unencrypted standard .zip plus .sha256 checksum."],
      ["-Encrypt", "Off", "Package into a password-protected AES-256 .7z (combine -Zip -Encrypt for AES-256 .zip; needs 7-Zip)."],
      ["-Notes \"<text>\"", "Empty", "Attach your own short summary line to this run's 01-CHANGELOG-AND-UPDATES.txt entry."]
    ],
    restore: [
      ["-SnapshotDir \"<path>\"", "Required", "Path to the extracted snapshot folder from your old Windows laptop."],
      ["-Mode Audit", "Audit", "Read-only check: lists missing Winget packages, CLI tools, editor extensions, and tweaked settings."],
      ["-Mode Winget", "—", "Installs missing packages from winget-export.json using Microsoft Winget."],
      ["-Mode VSCode / Cursor / Windsurf", "—", "Restores settings.json, keybindings.json, snippets\\ (backs up existing files to .bak) and installs missing extensions."],
      ["-Mode Tweaks", "—", "Applies Theme, Explorer, Mouse, and Keyboard registry values from windows-tweaks.json."],
      ["-Mode Terminal", "—", "Restores Windows Terminal settings.json cleanly with a .bak backup of any existing config."],
      ["-Mode All", "—", "Runs Winget, available editor profiles, Tweaks, and Terminal sequentially with [y/N] confirmation."],
      ["-DryRun", "Off", "Preview exact commands, copies, and registry changes before applying anything."]
    ],
    utils: [
      ["Update-Text-Snapshots.ps1", "-OutDir, -ConfigPath", "Generates the 7 structured text inventories and winget/scoop/choco package exports."],
      ["Export-Restorable-Configs.ps1", "-OutDir, -IncludeBookmarks", "Exports sanitized VS Code/Cursor/Windsurf, Terminal, PowerShell, git, tweaks, and app configs."],
      ["Capture-Visual-Snapshots.ps1", "-OutDir, -ConfigPath", "Captures Desktop, Taskbar, Start Menu, all fixed drives, Program Files, and Win 10/11 Settings PNGs."],
      ["Update-SnapshotChangelog.ps1", "-SnapshotDir, -Notes", "Builds snapshot-manifest.json and appends [+] / [~] / [-] delta entries to 01-CHANGELOG-AND-UPDATES.txt."],
      ["New-SnapshotArchive.ps1", "-Format 7z|Zip, -Encrypt", "Packages any snapshot folder into plain .zip, AES-256 .zip, or AES-256 .7z with .sha256 checksum."]
    ]
  };

  var optPill = document.getElementById("options-pill");
  var optBtns = document.querySelectorAll(".segmented-light .seg-light-btn");
  var optTbody = document.getElementById("options-tbody");
  var optTableWrap = optTbody ? optTbody.closest(".table-wrap") : null;
  var currentOptKey = "invoke";

  function moveOptPill(btn) {
    if (!optPill || !btn) return;
    optPill.style.width = btn.offsetWidth + "px";
    optPill.style.height = btn.offsetHeight + "px";
    optPill.style.transform = "translate3d(" + (btn.offsetLeft - 3) + "px, " + (btn.offsetTop - 3) + "px, 0)";
  }

  function buildOptionRowsHtml(key) {
    var rows = optionGroups[key] || optionGroups.invoke;
    return rows.map(function (r) {
      return '<tr><td><span class="opt-flag">' + r[0].replace(/</g, "&lt;").replace(/>/g, "&gt;") + '</span></td><td><span class="pill pill-safe">' + r[1].replace(/</g, "&lt;").replace(/>/g, "&gt;") + '</span></td><td>' + r[2].replace(/</g, "&lt;").replace(/>/g, "&gt;") + '</td></tr>';
    }).join("");
  }

  function lockOptionsHeight() {
    if (!optTbody || !optTableWrap) return;
    optTableWrap.style.minHeight = "";
    var maxH = 0;
    Object.keys(optionGroups).forEach(function (k) {
      optTbody.innerHTML = buildOptionRowsHtml(k);
      maxH = Math.max(maxH, Math.ceil(optTableWrap.getBoundingClientRect().height));
    });
    optTbody.innerHTML = buildOptionRowsHtml(currentOptKey);
    if (maxH > 0) {
      optTableWrap.style.minHeight = maxH + "px";
    }
  }

  function renderOptionGroup(key) {
    currentOptKey = key;
    if (optTbody) {
      optTbody.innerHTML = buildOptionRowsHtml(key);
    }
    optBtns.forEach(function (b) {
      var active = b.getAttribute("data-opt-tab") === key;
      b.setAttribute("aria-selected", String(active));
      if (active) moveOptPill(b);
    });
  }

  optBtns.forEach(function (b) {
    b.addEventListener("click", function () {
      renderOptionGroup(b.getAttribute("data-opt-tab"));
    });
  });
  window.addEventListener("resize", function () {
    lockOptionsHeight();
    var activeOpt = document.querySelector('.segmented-light .seg-light-btn[aria-selected="true"]');
    if (activeOpt) moveOptPill(activeOpt);
  });
  lockOptionsHeight();
  renderOptionGroup("invoke");

  // 6. Interactive Personalizer (Role + Command + snapshot.local.json)
  var elRole = document.getElementById("opt-role");
  var elFolderMode = document.getElementById("opt-folder-mode");
  var elOutDir = document.getElementById("opt-outdir");
  var elArchive = document.getElementById("opt-archive");
  var elVisuals = document.getElementById("opt-visuals");
  var elBookmarks = document.getElementById("opt-bookmarks");
  var elProjects = document.getElementById("opt-projects");
  var elPortable = document.getElementById("opt-portable");
  var elCli = document.getElementById("opt-cli");
  var elNotes = document.getElementById("opt-notes");
  var elCmdOut = document.getElementById("builder-cmd-out");
  var elJsonOut = document.getElementById("builder-json-out");

  function parseCsvPaths(val) {
    if (!val || !val.trim()) return [];
    return val.split(",").map(function (s) { return s.trim(); }).filter(Boolean);
  }

  function updateBuilder() {
    var cmdParts = ["powershell -NoProfile -ExecutionPolicy Bypass -File .\\Invoke-Snapshot.ps1"];
    var roleVal = elRole ? elRole.value : "Full";
    if (roleVal && roleVal !== "Full") {
      cmdParts.push("-Role " + roleVal);
    }
    var outDirVal = elOutDir ? elOutDir.value.trim() : "";
    if (outDirVal) {
      cmdParts.push('-OutDir "' + outDirVal + '"');
    }
    if (elVisuals && elVisuals.checked) cmdParts.push("-IncludeVisuals");
    if (elBookmarks && elBookmarks.checked) cmdParts.push("-IncludeBookmarks");

    var archVal = elArchive ? elArchive.value : "none";
    if (archVal === "7z-enc") cmdParts.push("-Encrypt");
    else if (archVal === "zip-enc") cmdParts.push("-Zip -Encrypt");
    else if (archVal === "zip") cmdParts.push("-Zip");

    var notesVal = elNotes ? elNotes.value.trim() : "";
    if (notesVal) {
      cmdParts.push('-Notes "' + notesVal.replace(/"/g, "'") + '"');
    }

    if (elCmdOut) {
      elCmdOut.textContent = cmdParts.join(" ");
    }

    var extraProj = parseCsvPaths(elProjects ? elProjects.value : "");
    var extraPort = parseCsvPaths(elPortable ? elPortable.value : "");
    var extraCli = parseCsvPaths(elCli ? elCli.value : "");
    var cfgObj = {
      role: roleVal,
      outputRoot: "snapshots",
      folderNameMode: elFolderMode ? elFolderMode.value : "ComputerAndDate",
      includeVisualsByDefault: Boolean(elVisuals && elVisuals.checked),
      includeRestorableConfigs: roleVal !== "Minimal",
      includeBrowserBookmarks: Boolean(elBookmarks && elBookmarks.checked),
      autoDiscoverProjectRoots: true,
      extraProjectRoots: extraProj,
      extraPortableAppDirs: extraPort,
      extraVisualFolders: extraProj.concat(extraPort),
      extraConfigDirs: [],
      extraCliTools: extraCli
    };

    if (elJsonOut) {
      elJsonOut.textContent = JSON.stringify(cfgObj, null, 2);
    }
  }

  [elRole, elFolderMode, elOutDir, elArchive, elVisuals, elBookmarks, elProjects, elPortable, elCli, elNotes].forEach(function (el) {
    if (el) {
      el.addEventListener("input", updateBuilder);
      el.addEventListener("change", updateBuilder);
    }
  });
  updateBuilder();

  var copyCmdBtn = document.getElementById("copy-builder-cmd");
  if (copyCmdBtn && elCmdOut) {
    copyCmdBtn.addEventListener("click", function () {
      copyText(elCmdOut.textContent, copyCmdBtn);
    });
  }

  var copyJsonBtn = document.getElementById("copy-builder-json");
  if (copyJsonBtn && elJsonOut) {
    copyJsonBtn.addEventListener("click", function () {
      copyText(elJsonOut.textContent, copyJsonBtn);
    });
  }

  var dlJsonBtn = document.getElementById("download-builder-json");
  if (dlJsonBtn && elJsonOut) {
    dlJsonBtn.addEventListener("click", function () {
      var blob = new Blob([elJsonOut.textContent + "\n"], { type: "application/json" });
      var url = URL.createObjectURL(blob);
      var a = document.createElement("a");
      a.href = url;
      a.download = "snapshot.local.json";
      document.body.appendChild(a);
      a.click();
      document.body.removeChild(a);
      URL.revokeObjectURL(url);
    });
  }

  document.querySelectorAll("[data-copy-target]").forEach(function (btn) {
    btn.addEventListener("click", function () {
      var target = document.getElementById(btn.getAttribute("data-copy-target"));
      if (target) copyText(target.textContent, btn);
    });
  });

  // 7. IntersectionObserver subtle scroll reveal (Minimalist CSS motion)
  var revealEls = document.querySelectorAll(".reveal");
  if ("IntersectionObserver" in window && revealEls.length > 0) {
    var io = new IntersectionObserver(function (entries) {
      entries.forEach(function (entry) {
        if (entry.isIntersecting) {
          entry.target.classList.add("is-visible");
          io.unobserve(entry.target);
        }
      });
    }, { threshold: 0.08, rootMargin: "0px 0px -24px 0px" });

    revealEls.forEach(function (el) {
      io.observe(el);
    });
  } else {
    revealEls.forEach(function (el) {
      el.classList.add("is-visible");
    });
  }
})();
