import SwiftUI
import AppKit
import GuardCore

@MainActor
enum ScreenshotExporter {
    static func exportAll(to outputDir: String) async {
        let fm = FileManager.default
        try? fm.createDirectory(atPath: outputDir, withIntermediateDirectories: true)

        let runner = ToolkitRunner()
        let defense = DefenseEngine()

        // Populate realistic, privacy-sanitized demo state
        runner.toolkitVersion = "0.1.7"
        runner.toolkitPath = "~/Zero-Breach-Toolkit"
        runner.lastExitCode = 3
        runner.liveLog = """
        Starting Quick Scan...
        Offline mode enforced — no network requests will be made.

        [*] running check: browser
        [*] ~/Library/Application Support/Google/Chrome (2 profile(s))
        [*]   profile: Default
        [*] ~/Library/Application Support/BraveSoftware/Brave-Browser (1 profile(s))
        [*]   profile: Personal (Default)
        [browser]   checked 98,402 browser & desktop app records
        [*] running check: host
        [host]      examined /etc/hosts (3 entries) [CLEAN]
        [*] running check: unix-host
        [unix-host] examined 919 startup, shell & log items [PARTIAL]

        ========================================================================
        VERDICT: no known indicators found IN WHAT COULD BE CHECKED.
        Loaded 12,419 indicators across 29 verified threat feeds.
        ========================================================================
        """

        let sampleReport = ToolkitReport(
            schemaVersion: "1.6",
            tool: ToolInfo(name: "zero-breach-toolkit", version: "0.1.7"),
            timestamp: "2026-11-28T17:15:00",
            completedAt: "2026-11-28T17:16:42+00:00",
            scanState: "partial",
            exitCode: 3,
            doctrineLine: "No known indicators were found in the places that can be checked. This is not a clean bill of health.",
            iocSet: IOCSetInfo(count: 12419, ageDays: 0, stale: false, feeds: nil),
            modules: [
                "browser": ModuleReport(name: "browser", status: "PARTIAL", checked: 98402, skipped: 3, hits: [], notes: [], inapplicableReason: ""),
                "hash": ModuleReport(name: "hash", status: "UNKNOWN", checked: 0, skipped: 0, hits: [], notes: [], inapplicableReason: ""),
                "host": ModuleReport(name: "host", status: "CLEAN", checked: 1, skipped: 0, hits: [], notes: [], inapplicableReason: ""),
                "unix-host": ModuleReport(name: "unix-host", status: "PARTIAL", checked: 919, skipped: 1, hits: [], notes: [], inapplicableReason: "")
            ],
            verdict: VerdictInfo(
                status: "NO_KNOWN_INDICATORS_WITH_GAPS",
                hitsTotal: 0,
                findingsTotal: 0,
                referencesTotal: 0,
                withdrawnTotal: 0,
                gaps: [
                    "browser/safari:profiles: Full Disk Access required to inspect Safari databases.",
                    "hash/file-fingerprints: skipped by --quick. Re-run Standard or Full Scan to fingerprint files."
                ]
            ),
            coverage: CoverageInfo(notChecked: [
                NotCheckedItem(module: "browser", check: "safari:profiles", reason: "macOS privacy protection blocked Safari. Grant Zero Breach.app Full Disk Access in System Settings and scan again."),
                NotCheckedItem(module: "hash", check: "file-fingerprints", reason: "Skipped by --quick mode. Run Standard or Full Scan to fingerprint candidate files on disk."),
                NotCheckedItem(module: "browser", check: "desktop-app web caches", reason: "Raw desktop app caches are skipped in Quick/Standard mode; use Full Scan (--scan-type full) to include them.")
            ]),
            mustRelay: [
                RelayItem(itemId: "known-only", text: "This tool only looks for publicly documented indicators of known spyware. It cannot detect new or unpublished spyware, and the traces this spyware leaves usually expire within weeks."),
                RelayItem(itemId: "not-a-clean-bill", text: "No known indicators were found in the places that can be checked. This is not a clean bill of health."),
                RelayItem(itemId: "gaps", text: "Some checks could not run (listed under not_checked). Nothing was cleared in those places.")
            ],
            nextSteps: [
                NextStepItem(itemId: "close-gaps", text: "Grant Full Disk Access to Zero Breach.app and run a Standard or Full Scan to close remaining coverage gaps.", links: []),
                NextStepItem(itemId: "targeted-concern", text: "If you have a credible reason to believe you are being targeted, seek expert help whatever this result says.", links: ["https://www.accessnow.org/help/", "https://securitylab.amnesty.org/get-help/"])
            ],
            worthALook: [],
            scope: ScopeInfo(scanType: "quick", targets: [], phone: false, hostPlatform: "darwin", cancelled: false)
        )

        let dummyURL = URL(fileURLWithPath: "/tmp/demo_report.json")
        runner.currentReport = sampleReport
        runner.savedReports = [
            SavedReportRecord(id: "1", date: Date(), jsonURL: dummyURL, textURL: nil, shareURL: nil, verdictStatus: "NO_KNOWN_INDICATORS_WITH_GAPS", hitsTotal: 0, gapsCount: 3, scanType: "quick", indicatorCount: 12419),
            SavedReportRecord(id: "2", date: Date().addingTimeInterval(-86400), jsonURL: URL(fileURLWithPath: "/tmp/demo2.json"), textURL: nil, shareURL: nil, verdictStatus: "NO_KNOWN_INDICATORS_WITH_GAPS", hitsTotal: 0, gapsCount: 1, scanType: "standard", indicatorCount: 12419)
        ]
        runner.currentReportRecord = runner.savedReports.first

        // Load real cached feeds & fetch real CISA KEV if empty
        defense.loadCachedFeedManifest()
        if defense.kevItems.isEmpty {
            await defense.fetchCISAKEV()
        }
        defense.macOSVersionString = "macOS 26.5"
        defense.hasFullDiskAccess = true
        defense.pendingSecurityUpdates = "Your Mac is up to date — no pending macOS security updates."
        defense.toolkitUpdate = ToolkitUpdateInfo(
            currentVersion: "0.1.7",
            currentCommit: "a4f92c1",
            latestRemoteCommit: "a4f92c1",
            commitsBehind: 0,
            lastChecked: Date(),
            statusMessage: "Toolkit engine and curated spyware rules are up to date."
        )
        // USB & Keyboard Guard demo state (fictional devices; never reads this Mac)
        let builtIn = DeviceFacts(name: "Apple Internal Keyboard / Trackpad", manufacturer: "Apple", vendorID: nil, productID: nil,
                                  serial: "", transport: "FIFO", builtIn: true,
                                  roles: [.keyboard, .pointer, .touch, .mediaKeys], usbInterfaces: [])
        let rogue = DeviceFacts(name: "USB Keyboard", manufacturer: "", vendorID: 0x1A2B, productID: 0x0001,
                                serial: "", transport: "USB", builtIn: false,
                                roles: [.keyboard], usbInterfaces: [.hid, .storage])
        let magic = DeviceFacts(name: "Magic Keyboard", manufacturer: "Apple Inc.", vendorID: 0x05AC, productID: 0x0320,
                                serial: "F0T3DEM0", transport: "USB", builtIn: false,
                                roles: [.keyboard, .mediaKeys], usbInterfaces: [.hid])
        let mouse = DeviceFacts(name: "Wireless Mouse", manufacturer: "Generic", vendorID: 0x2C3D, productID: 0x0042,
                                serial: "", transport: "Bluetooth Low Energy", builtIn: false,
                                roles: [.pointer], usbInterfaces: [])
        let now = Date()
        var demoDevices = [rogue, magic, mouse, builtIn].map {
            InputDevice(id: $0.identityKey, facts: $0, assessment: DeviceRiskScorer.assess($0), firstSeen: nil)
        }
        demoDevices[0].firstSeen = now.addingTimeInterval(-95)
        demoDevices[1].firstSeen = now.addingTimeInterval(-86400 * 41)
        demoDevices[2].firstSeen = now.addingTimeInterval(-86400 * 12)
        let demoResult = DeviceInventoryResult(devices: demoDevices, pairedBluetoothKeyboards: [], hiddenSystemSensors: 7)
        let rogueArrival = DeviceRiskScorer.assessArrival(rogue, context: ArrivalContext(isFirstEverSeen: true))!
        let magicArrival = DeviceRiskScorer.assessArrival(magic, context: ArrivalContext(isFirstEverSeen: true))!
        let deviceGuard = DeviceGuard(demo: true)
        deviceGuard.loadDemoState(
            result: demoResult,
            trusted: [TrustedDevice(facts: magic, at: now.addingTimeInterval(-86400 * 41))],
            alerts: [
                GuardAlert(date: now.addingTimeInterval(-95), facts: rogue, assessment: rogueArrival),
                GuardAlert(date: now.addingTimeInterval(-86400 * 41), facts: magic, assessment: magicArrival, acknowledged: true)
            ],
            backgroundStatus: .enabled,
            lastRefreshed: now
        )

        defense.postureItems = [
            SecurityPostureItem(id: "fda", title: "Full Disk Access (for Zero Breach)", status: .good, detail: "Granted — Safari history, tabs, cookies, and protected system records can be scanned.", recommendation: "Complete Safari and system record coverage active.", settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"),
            SecurityPostureItem(id: "sip", title: "System Integrity Protection (SIP)", status: .good, detail: "System Integrity Protection status: enabled.", recommendation: "Kernel and system files are protected against tampering.", settingsURL: nil),
            SecurityPostureItem(id: "gatekeeper", title: "Gatekeeper App Verification", status: .good, detail: "assessments enabled", recommendation: "Unsigned or unnotarized apps are blocked by default.", settingsURL: "x-apple.systempreferences:com.apple.preference.security?General"),
            SecurityPostureItem(id: "filevault", title: "FileVault Disk Encryption", status: .good, detail: "FileVault is On.", recommendation: "Startup disk is encrypted at rest.", settingsURL: "x-apple.systempreferences:com.apple.preference.security?FDE"),
            SecurityPostureItem(id: "firewall", title: "macOS Application Firewall", status: .good, detail: "Firewall is enabled. (State = 1)", recommendation: "Incoming network connections are filtered.", settingsURL: "x-apple.systempreferences:com.apple.preference.security?Firewall"),
            SecurityPostureItem(id: "xprotect", title: "Apple XProtect Definitions", status: .good, detail: "Installed version: v5305", recommendation: "Keep 'Install Security Responses and system files' enabled in Software Update.", settingsURL: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension"),
            SecurityPostureItem(id: "lockdown", title: "Apple Lockdown Mode", status: .warning, detail: "Off (standard mode). Recommended if you believe you may be targeted by mercenary spyware.", recommendation: "High-risk users can enable Lockdown Mode in Privacy & Security.", settingsURL: "x-apple.systempreferences:com.apple.preference.security?LockdownMode")
        ] + DevicePosture.items(from: demoResult, isAppleSilicon: true, backgroundStatus: .enabled)

        let shots: [(String, AnyView)] = [
            ("01-dashboard.png", AnyView(ScreenshotShell(selected: .dashboard, runner: runner, defense: defense, deviceGuard: deviceGuard) {
                DashboardView(selection: .constant(.dashboard), scanConfig: .constant(ScanConfiguration()))
            })),
            ("02-run-scan.png", AnyView(ScreenshotShell(selected: .scan, runner: runner, defense: defense, deviceGuard: deviceGuard) {
                ScanView(config: .constant(ScanConfiguration()), selection: .constant(.scan))
            })),
            ("03-findings-reports.png", AnyView(ScreenshotShell(selected: .reports, runner: runner, defense: defense, deviceGuard: deviceGuard) {
                ReportsView()
            })),
            ("04-threat-intel-feeds.png", AnyView(ScreenshotShell(selected: .updates, runner: runner, defense: defense, deviceGuard: deviceGuard) {
                ThreatIntelView(initialTab: 0)
            })),
            ("05-active-exploits-kev.png", AnyView(ScreenshotShell(selected: .updates, runner: runner, defense: defense, deviceGuard: deviceGuard) {
                ThreatIntelView(initialTab: 1)
            })),
            ("06-mac-defense.png", AnyView(ScreenshotShell(selected: .defense, runner: runner, defense: defense, deviceGuard: deviceGuard) {
                MacDefenseView()
            })),
            ("07-guides-help.png", AnyView(ScreenshotShell(selected: .help, runner: runner, defense: defense, deviceGuard: deviceGuard) {
                HelpGuidesView()
            })),
            ("08-usb-keyboard-guard.png", AnyView(ScreenshotShell(selected: .usbGuard, runner: runner, defense: defense, deviceGuard: deviceGuard) {
                GuardView()
            }))
        ]

        for (filename, view) in shots {
            renderView(view, size: CGSize(width: 1180, height: 760), to: (outputDir as NSString).appendingPathComponent(filename))
        }

        // Tall renders used for close-up crops (README + promo).
        renderView(AnyView(ScreenshotShell(selected: .usbGuard, runner: runner, defense: defense, deviceGuard: deviceGuard) {
            GuardView()
        }), size: CGSize(width: 1180, height: 1640), to: (outputDir as NSString).appendingPathComponent("tall-usb-keyboard-guard.png"))
        renderView(AnyView(ScreenshotShell(selected: .defense, runner: runner, defense: defense, deviceGuard: deviceGuard) {
            MacDefenseView()
        }), size: CGSize(width: 1180, height: 1500), to: (outputDir as NSString).appendingPathComponent("tall-mac-defense.png"))
    }

    private static func renderView(_ view: AnyView, size: CGSize, to path: String) {
        let hosting = NSHostingView(rootView: view.frame(width: size.width, height: size.height))
        hosting.frame = NSRect(origin: .zero, size: size)
        hosting.appearance = NSAppearance(named: .darkAqua)

        let window = NSWindow(
            contentRect: NSRect(origin: .zero, size: size),
            styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
            backing: .buffered,
            defer: false
        )
        window.appearance = NSAppearance(named: .darkAqua)
        window.title = "Zero Breach"
        window.contentView = hosting
        window.layoutIfNeeded()
        hosting.layoutSubtreeIfNeeded()

        guard let rep = hosting.bitmapImageRepForCachingDisplay(in: hosting.bounds) else { return }
        hosting.cacheDisplay(in: hosting.bounds, to: rep)
        if let png = rep.representation(using: .png, properties: [:]) {
            try? png.write(to: URL(fileURLWithPath: path))
        }
        window.close()
    }
}

private struct ScreenshotShell<Content: View>: View {
    let selected: SidebarItem
    let runner: ToolkitRunner
    let defense: DefenseEngine
    let deviceGuard: DeviceGuard
    @ViewBuilder let content: () -> Content

    var body: some View {
        HStack(spacing: 0) {
            // Sidebar replica
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 7) {
                    Circle().fill(Color.red.opacity(0.85)).frame(width: 12, height: 12)
                    Circle().fill(Color.yellow.opacity(0.85)).frame(width: 12, height: 12)
                    Circle().fill(Color.green.opacity(0.85)).frame(width: 12, height: 12)
                }
                .padding(.horizontal, 14)
                .padding(.top, 14)
                .padding(.bottom, 10)

                ForEach(SidebarItem.allCases) { item in
                    HStack(spacing: 10) {
                        Image(systemName: item.icon)
                            .foregroundStyle(iconColor(for: item))
                            .frame(width: 20)
                        Text(item.rawValue)
                            .font(.system(size: 13, weight: .medium))
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                    .background(selected == item ? Color.accentColor.opacity(0.22) : Color.clear, in: RoundedRectangle(cornerRadius: 8))
                    .padding(.horizontal, 8)
                }

                Spacer()

                VStack(alignment: .leading, spacing: 6) {
                    Divider()
                    HStack(spacing: 8) {
                        Circle().fill(Color.green).frame(width: 8, height: 8)
                        Text("Ready · Offline Engine")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Text("Zero Breach v\(runner.toolkitVersion) · \(defense.totalCachedIndicators.formatted()) IOCs")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 14)
            }
            .frame(width: 230)
            .background(Color(nsColor: .windowBackgroundColor))

            Divider()

            ZStack {
                AmbientWindowBackground(isScanning: selected == .scan)
                content()
                    .environmentObject(runner)
                    .environmentObject(defense)
                    .environmentObject(deviceGuard)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .preferredColorScheme(.dark)
    }

    private func iconColor(for item: SidebarItem) -> Color {
        switch item {
        case .dashboard: return .blue
        case .scan: return .teal
        case .reports: return .indigo
        case .updates: return .orange
        case .defense: return .green
        case .usbGuard: return .purple
        case .help: return .pink
        }
    }
}
