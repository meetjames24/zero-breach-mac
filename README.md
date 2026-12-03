<p align="center">
  <img src="assets/logo.png" alt="Zero Breach for macOS Logo" width="160" />
</p>

<h1 align="center">Zero Breach for macOS</h1>

<p align="center">
  <strong>A calm, native SwiftUI Mac app for offline spyware checks, USB Rubber Ducky &amp; BadUSB alerts, self-updating threat &amp; exploit lists, and clear plain-English reports.</strong>
</p>

<p align="center">
  Built on top of the open-source <a href="https://github.com/interplains/Zero-Breach-Toolkit">Zero Breach Toolkit</a> by archivegenocide.
</p>

<p align="center">
  <img alt="Platform" src="https://img.shields.io/badge/macOS-14.0%2B-0A84FF?style=flat-square&logo=apple" />
  <img alt="Swift" src="https://img.shields.io/badge/SwiftUI-Native-F05138?style=flat-square&logo=swift" />
  <img alt="No AI Required" src="https://img.shields.io/badge/AI%20%2F%20Claude%20CLI-Not%20Required-8B5CF6?style=flat-square" />
  <img alt="Scans" src="https://img.shields.io/badge/Scans-Read--Only%20%26%20Offline-00B4D8?style=flat-square" />
  <img alt="License" src="https://img.shields.io/badge/License-Apache%202.0-2EA043?style=flat-square" />
</p>

---

## Why Zero Breach for macOS?

**Zero Breach for macOS** wraps the command-line [Zero Breach Toolkit](https://github.com/interplains/Zero-Breach-Toolkit) in a modern, approachable native macOS app (`Zero Breach.app`) designed for everyday users and security researchers alike:

- **No AI, No Claude CLI, No API Keys:** 100% standalone native SwiftUI app running locally on your Mac.
- **Simple 3-Step Flow:** Guided Home screen walks you through updating threat lists, running an offline check, and reading your plain-English report.
- **Polished Glass UI & Live Scan Animations:** Layered glass card surfaces with smooth mouseover physics, per-mode colored scan cards, and a live animated aurora window background while scanning is in progress.
- **100% Read-Only & Offline Scans:** Never modifies source evidence or system settings, and never contacts indicator addresses during scans.
- **Self-Updating Threat & Exploit Defense:**
  - Automatically refreshes and SHA-256 verifies **29 spyware indicator feeds (13,131+ IOCs)** from Amnesty International, The Citizen Lab, MVT, and ECHAP (Daily, Weekly, or Manual).
  - Live searchable **CISA Known Exploited Vulnerabilities (KEV)** feed filtered for **Apple (macOS, iOS, WebKit, Safari)** and major browsers (**Chrome, Firefox**).
  - 1-click upstream **Toolkit Self-Updater** for new spyware rules and modules.
- **Clear, Well-Formatted Reports:** Plain-English *"What Was Checked & Found"* breakdown, grouped coverage gaps with 1-click fixes, plus **Print / Open Styled HTML (PDF-ready)**, **Markdown (`.md`)**, **Privacy-Safe Share Summary (`_share.json`)**, `.txt`, and `.json` exports.

> **Important:** A clean scan result is **never** proof that a device is spyware-free. If you believe you are being actively targeted, contact the [Access Now Digital Security Helpline](https://www.accessnow.org/help/) (free, 24/7) or [Amnesty International Security Lab](https://securitylab.amnesty.org/get-help/) directly.

---

## New: USB & Keyboard Guard (Rubber Ducky & BadUSB defense)

A USB Rubber Ducky looks like a flash drive, tells your Mac it's a keyboard, and types a malicious script in about three seconds. Bash Bunny, Flipper Zero, O.MG cables and cheap Digispark/Pico boards all do the same thing. **Zero Breach now shows you everything that can type on your Mac and warns you the moment something new plugs in.**

<p align="center">
  <img src="docs/screenshots/closeups/alert-popup.png" alt="Zero Breach Guard alert: unusual device connected" width="440" />
</p>

- **Live alerts within about a second.** A tiny menu bar helper (*Zero Breach Guard*) starts at login and pops up a warning when a new keyboard-type device connects, even while Zero Breach itself is closed.
- **Spots the attack-tool fingerprints.** One device that's a keyboard *and* a storage drive or network adapter (Bash Bunny, Flipper Zero), a keyboard with a hobby-board programming port (Arduino, Teensy, Pico), a device that plugs in while your screen is locked, or a new wired network connection appearing at the same moment.
- **Can't be talked into trusting itself.** The alert has no "Trust" button, so a fake keyboard can't press Return to approve itself. You trust your own keyboards in the app, with the mouse.
- **Never sees what you type.** It reads device descriptions from macOS only. No keystroke logging, no Input Monitoring permission, nothing leaves your Mac.

![Flagged keyboard next to a trusted Magic Keyboard](docs/screenshots/closeups/flagged-devices.png)

![Unusual device banner and background protection switch](docs/screenshots/closeups/guard-status.png)

![Recent alerts timeline](docs/screenshots/closeups/recent-alerts.png)

> Honest limits: an alert can't stop a device that has already started typing, and devices can fake their name and maker. Blocking unapproved keyboards and catching robot-speed typing are next on the roadmap.

---

## Screenshots

### Home — 3 Easy Steps
Calm guided checklist walking you through updating spyware & exploit lists, running an offline check, and opening your plain-English report — paired with an animated Mac Defense score ring and quick-glance status bar.
![Home](docs/screenshots/01-dashboard.png)

### Check Device — Styled Scan Mode Cards & Animated Scanning Backdrop
Choose between **Quick Scan**, **Standard Scan**, **Full Scan**, **Browsers Only**, **Targeted Files / Folders**, or **Phone / Backup** (iPhone backups, encrypted backups, AndroidQF, iOS filesystems, sysdiagnose, and guided Android USB acquisition). Cards feature distinct color accents, glowing icon badges, and mouseover lift animations; the window background animates with a live aurora & radar sweep while scanning, and technical logs stay neatly tucked away unless expanded.
![Check Device](docs/screenshots/02-run-scan.png)

### Reports — Clear "What Was Checked & Found" Breakdown
Plain-English summary of what was checked and found, 4-metric visual bar, grouped *"Why Some Areas Were Skipped"* cards with a 1-click **Grant Full Disk Access** button, mandatory disclosures, scan history, and 1-click **Print / Open HTML** & **Export Report** menu (HTML, Markdown, Safe Share Summary, `.txt`, `.json`).
![Reports](docs/screenshots/03-findings-reports.png)

### Updates & Exploits — Self-Updating Spyware Feeds
All 29 verified Amnesty, Citizen Lab, MVT, and ECHAP feeds (13,131+ indicators including NSO Pegasus, Intellexa Predator, Candiru, Paragon Graphite, QuaDream KingSpawn, Operation Triangulation, and Stalkerware) with SHA-256 verification, Pinned vs. Upstream Latest updates, and configurable auto-update scheduling.
![Spyware Indicator Feeds](docs/screenshots/04-threat-intel-feeds.png)

### Updates & Exploits — Active Apple & Browser Zero-Days (CISA KEV)
Live searchable catalog of actively exploited real-world vulnerabilities targeting macOS, iOS, WebKit, Safari, Chrome, and Firefox, showing exact defense and patching actions.
![Active Exploits KEV](docs/screenshots/05-active-exploits-kev.png)

### Mac Protection — Local Security Posture & Hardening
Offline audit of **Full Disk Access**, **System Integrity Protection (SIP)**, **Gatekeeper**, **FileVault**, **Application Firewall**, **XProtect definitions**, and **Lockdown Mode**, with 1-click links to System Settings, an Apple Software Update checker, and the browser ad-blocking test.
![Mac Protection](docs/screenshots/06-mac-defense.png)

### USB & Keyboard Guard — Everything That Can Type on Your Mac
Every connected keyboard, mouse and input device with a plain-English risk label, trusted-keyboard list, alert history, paired Bluetooth keyboards and the on/off switch for background alerts.
![USB & Keyboard Guard](docs/screenshots/08-usb-keyboard-guard.png)

### Help & Guides — Helplines, Phone Prep & Toolkit Contract
Built-in emergency helpline directory, step-by-step iPhone and Android preparation guides (`--phone-guide`), and the full Zero Breach Toolkit contract (`--describe`).
![Help & Guides](docs/screenshots/07-guides-help.png)

---

## Feature Matrix

| Capability | Details |
| :--- | :--- |
| **Computer Scans** | Quick (`--quick`), Standard (`default`), Full (`full`, includes desktop app raw web caches), Browsers Only (`browser`) |
| **Targeted Scans** | Pick any local file, folder, USB drive, download, or browser profile (`--scan-type targeted`) |
| **Phone Forensics** | iPhone local backups (including encrypted backups via private stdin password), AndroidQF collections, iOS extracted filesystems, iOS sysdiagnose archives, and guided Android USB collection |
| **Threat Intel Self-Update** | 29 lists refreshed daily while the app is open, following each publisher's newest copy (or only reviewed, SHA-256-pinned copies, your choice) + upstream `Zero-Breach-Toolkit` git self-updater |
| **Exploit Defense** | Official CISA Known Exploited Vulnerabilities (KEV) feed filtered for Apple & major browsers |
| **USB & Keyboard Guard** | Live alerts for new keyboard-type devices (USB Rubber Ducky, Bash Bunny, Flipper Zero, O.MG, Digispark/Pico), composite keyboard + storage/network detection, screen-locked and new-network-adapter signals, trusted keyboards, alert history, paired Bluetooth keyboard audit |
| **macOS Hardening Audit** | Full Disk Access, SIP, Gatekeeper, FileVault, Firewall, XProtect, Lockdown Mode, Software Update |
| **Formatted Reports** | Plain-English in-app breakdown + print/PDF-styled HTML, Markdown (`.md`), Privacy-Safe Share Summary (`_share.json`), `.txt`, and `.json` |

---

## Requirements

- **No AI / No Claude CLI / No API Keys Required:** Runs 100% locally on your Mac as a native SwiftUI app.
- **macOS 14.0 (Sonoma) or later** (Apple Silicon or Intel)
- **Xcode Command Line Tools** (`swift`) only needed if building from source
- **Python 3.9+** (standard library only — no `pip` installs required for core scans)
- **[Zero-Breach-Toolkit](https://github.com/interplains/Zero-Breach-Toolkit)** cloned alongside the app (or pointed to in **Updates & Exploits → Toolkit Self-Update**)

---

## How to Run

Once built, simply **double-click `Zero Breach.app`** (or move it into `/Applications`) like any standard Mac app — no terminal or CLI commands needed.

### Build from Source

```bash
# 1. Clone the Zero Breach Toolkit engine (if you haven't already)
git clone https://github.com/interplains/Zero-Breach-Toolkit.git

# 2. Clone this macOS GUI app alongside it
git clone https://github.com/meetjames24/zero-breach-mac.git

# 3. Build and bundle Zero Breach.app
cd zero-breach-mac
./build_mac_app.sh

# 4. Launch the app
open "../Zero Breach.app"
```

### Granting Full Disk Access (Recommended)
To allow `Zero Breach.app` to inspect Safari history, cookies, tabs, and protected system records without coverage gaps:
1. Open **System Settings → Privacy & Security → Full Disk Access** (or click **Grant Full Disk Access** inside the app).
2. Click **+** and add `Zero Breach.app`.
3. Re-run a check.

---

## Security & Privacy Design

- **Strict separation of offline vs. online operations:** Scans run strictly offline under Zero Breach Toolkit's network guard. Network access occurs only when you explicitly run or schedule Threat Intel updates, Toolkit self-updates, or CISA KEV refreshes.
- **No indicator resolution:** Matched domains, URLs, and file paths are rendered strictly as non-clickable text and are never visited, resolved, or executed.
- **No keystroke access:** USB & Keyboard Guard reads device descriptions from the macOS I/O Registry only. It never opens or monitors a keyboard, needs no Input Monitoring permission, and stores only device names, IDs and alert reasons locally in `~/Library/Application Support/ZeroBreachApp`.
- **No credential logging:** Encrypted iPhone/Android backup passwords are requested in a native `SecureField` and piped privately to `stdin` — never passed as command-line arguments or written to logs.

---

## License & Attribution

Licensed under the [Apache License 2.0](LICENSE). See [NOTICE](NOTICE) for full attribution and non-affiliation details.

`zero-breach-mac` is an **independent community macOS GUI** built around **[Zero Breach Toolkit](https://github.com/interplains/Zero-Breach-Toolkit)** by archivegenocide. It is not officially affiliated with or endorsed by archivegenocide / interplains, Amnesty International, The Citizen Lab, Access Now, MVT, ECHAP, CISA, or Apple Inc.
