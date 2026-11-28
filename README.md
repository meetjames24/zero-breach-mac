<p align="center">
  <img src="assets/logo.png" alt="Zero Breach for macOS Logo" width="160" />
</p>

<h1 align="center">Zero Breach for macOS</h1>

<p align="center">
  <strong>Native SwiftUI macOS app for mercenary spyware triage, self-updating threat intelligence, and active exploit defense.</strong>
</p>

<p align="center">
  Built on top of the open-source <a href="https://github.com/interplains/Zero-Breach-Toolkit">Zero Breach Toolkit</a> by archivegenocide.
</p>

<p align="center">
  <img alt="Platform" src="https://img.shields.io/badge/macOS-14.0%2B-0A84FF?style=flat-square&logo=apple" />
  <img alt="Swift" src="https://img.shields.io/badge/SwiftUI-Native-F05138?style=flat-square&logo=swift" />
  <img alt="License" src="https://img.shields.io/badge/License-Apache%202.0-2EA043?style=flat-square" />
  <img alt="Scans" src="https://img.shields.io/badge/Scans-Read--Only%20%26%20Offline-00B4D8?style=flat-square" />
</p>

---

## Overview

**Zero Breach for macOS** turns the command-line [Zero Breach Toolkit](https://github.com/interplains/Zero-Breach-Toolkit) into a fast, native macOS application (`Zero Breach.app`) with full feature parity, a modern dark-mode SwiftUI interface, and built-in **self-updating threat & exploit defense**:

- **100% Read-Only & Offline Scans:** Never modifies source evidence or system settings, and never contacts indicator addresses during scans.
- **Full Toolkit Parity:** Quick, Standard, Full, Browser-only, Targeted File/Folder/USB, and Phone (iPhone Backup, AndroidQF, iOS Filesystem, iOS Sysdiagnose, and Guided Android USB Collection) scans.
- **Self-Updating Threat Intelligence:** Automatically refreshes and SHA-256 verifies **29 threat intelligence feeds (13,131+ IOCs)** from Amnesty International, The Citizen Lab, MVT, and ECHAP (Daily, Weekly, or Manual), plus 1-click upstream Toolkit engine updates.
- **Active Exploit & Zero-Day Defense (CISA KEV):** Tracks the official **CISA Known Exploited Vulnerabilities (KEV)** catalog filtered for **Apple (macOS, iOS, WebKit, Safari)** and major browsers (**Chrome, Firefox**), surfacing active real-world exploits and immediate remediation steps.
- **Local macOS Security Posture Audit:** Offline checks for **Full Disk Access, System Integrity Protection (SIP), Gatekeeper, FileVault, Application Firewall, XProtect definitions, Lockdown Mode**, and pending macOS security updates.

> **Important:** A clean scan result is **never** proof that a device is spyware-free. If you believe you are being actively targeted, contact the [Access Now Digital Security Helpline](https://www.accessnow.org/help/) (free, 24/7) or [Amnesty International Security Lab](https://securitylab.amnesty.org/get-help/) directly.

---

## Screenshots

### Dashboard
Unified view of cached threat indicators, macOS defense score, latest scan status, quick-launch checks, and recent actively exploited Apple & browser CVEs.
![Dashboard](docs/screenshots/01-dashboard.png)

### Run Scan (All Modes + Live Console)
Run Quick, Standard, Full, Browser-Only, Targeted, or Phone/Backup scans (including encrypted iPhone backups and guided Android USB acquisition) with scope preview (`--preview`), live streaming output, and graceful stop/cancel.
![Run Scan](docs/screenshots/02-run-scan.png)

### Findings & Reports
Structured report viewer with color-coded verdicts, mandatory disclosures (`must_relay`), inert evidence-graded findings, coverage gaps (`not_checked`), module breakdowns, scan history, and 1-click export for **Safe Share Summaries** (`--share-json`), full `.json`, and `.txt`.
![Findings & Reports](docs/screenshots/03-findings-reports.png)

### Self-Updating Threat Indicator Feeds
Inspect all 29 cached feeds (NSO Pegasus, Intellexa Predator, Candiru, Paragon Graphite, QuaDream KingSpawn, Operation Triangulation, Stalkerware, and more) with SHA-256 verification, Pinned vs. Upstream Latest updates, and configurable auto-update scheduling.
![Threat Indicator Feeds](docs/screenshots/04-threat-intel-feeds.png)

### Active Exploits & Zero-Day Advisories (CISA KEV)
Live searchable feed of actively exploited Apple (macOS/iOS/WebKit/Safari) and browser (Chrome/Firefox) vulnerabilities from the CISA KEV catalog, showing exact defense and patching actions.
![Active Exploits KEV](docs/screenshots/05-active-exploits-kev.png)

### Mac Defense & Exploit Hardening
Offline audit of macOS security controls with 1-click links to System Settings panes, Apple Software Update checks, and the browser ad-blocking/malvertising test.
![Mac Defense](docs/screenshots/06-mac-defense.png)

### Emergency Helplines & Phone Preparation Guides
Built-in helpline directory, step-by-step iPhone and Android preparation guides (`--phone-guide`), and the full Zero Breach Toolkit contract (`--describe`).
![Guides & Help](docs/screenshots/07-guides-help.png)

---

## Features at a Glance

| Capability | Details |
| :--- | :--- |
| **Computer Scans** | Quick (`--quick`), Standard (`default`), Full (`full`, includes desktop app raw web caches), Browsers Only (`browser`) |
| **Targeted Scans** | Pick any local file, folder, USB drive, download, or browser profile (`--scan-type targeted`) |
| **Phone Forensics** | iPhone local backups (including encrypted backups via private stdin password), AndroidQF collections, iOS extracted filesystems, iOS sysdiagnose archives, and guided Android USB collection |
| **Threat Intel Self-Update** | Auto-updating 29 feeds (`--update` / `--latest`) with SHA-256 pinning + upstream `Zero-Breach-Toolkit` git self-updater |
| **Exploit Awareness** | Official CISA Known Exploited Vulnerabilities (KEV) feed filtered for Apple & browsers |
| **macOS Hardening Audit** | Full Disk Access, SIP, Gatekeeper, FileVault, Firewall, XProtect, Lockdown Mode, Software Update |
| **Privacy-First Reporting** | Exports minimal sharing summaries (`--share-json`) without paths, messages, or IOC values; treats all evidence text as inert data |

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
1. Open **System Settings → Privacy & Security → Full Disk Access** (or click **Open Settings** inside the app's Dashboard banner).
2. Click **+** and add `Zero Breach.app`.
3. Re-run a scan.

---

## Security & Privacy Design

- **Strict separation of offline vs. online operations:** Scans run strictly offline under Zero Breach Toolkit's network guard. Network access occurs only when you explicitly run or schedule Threat Intel updates, Toolkit self-updates, or CISA KEV refreshes.
- **No indicator resolution:** Matched domains, URLs, and file paths are rendered strictly as non-clickable text and are never visited, resolved, or executed.
- **No credential logging:** Encrypted iPhone/Android backup passwords are requested in a native `SecureField` and piped privately to `stdin` — never passed as command-line arguments or written to logs.

---

## License & Attribution

Licensed under the [Apache License 2.0](LICENSE).

Built as a native macOS GUI wrapper around **[Zero Breach Toolkit](https://github.com/interplains/Zero-Breach-Toolkit)** by archivegenocide, incorporating public threat intelligence feeds from Amnesty International, The Citizen Lab, MVT (Mobile Verification Toolkit), ECHAP, and the CISA Known Exploited Vulnerabilities Catalog.
