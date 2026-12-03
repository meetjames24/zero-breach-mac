import SwiftUI
import GuardCore

@main
struct ZeroBreachMacApp: App {
    @StateObject private var runner = ToolkitRunner()
    @StateObject private var defense = DefenseEngine()
    @StateObject private var deviceGuard = DeviceGuard()

    init() {
        let args = CommandLine.arguments
        if args.contains("--device-inventory") {
            // Debug aid: print the read-only input-device inventory and exit.
            let result = DeviceInventory.scan()
            for d in result.devices {
                let f = d.facts
                print("[\(d.assessment.level.label)] \(f.name) · \(f.transportLabel) · roles: \(f.roles.sorted().map(\.rawValue).joined(separator: ", ")) · usb: \(f.usbInterfaces.sorted().map(\.rawValue).joined(separator: ", "))")
                for r in d.assessment.reasons { print("    - \(r)") }
            }
            print("Hidden built-in sensors: \(result.hiddenSystemSensors)")
            print("Paired Bluetooth keyboards: \(result.bluetoothReadFailed ? "unreadable" : result.pairedBluetoothKeyboards.map(\.name).joined(separator: ", "))")
            for item in DevicePosture.items(from: result, isAppleSilicon: DeviceInventory.isAppleSilicon, backgroundStatus: .notRegistered) {
                print("Posture [\(item.status.rawValue)] \(item.title): \(item.detail)")
            }
            exit(0)
        }
        if let idx = args.firstIndex(of: "--capture-screenshots"), idx + 1 < args.count {
            let outDir = args[idx + 1]
            let app = NSApplication.shared
            app.setActivationPolicy(.accessory)
            Task { @MainActor in
                await ScreenshotExporter.exportAll(to: outDir)
                exit(0)
            }
            app.run()
        }
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(runner)
                .environmentObject(defense)
                .environmentObject(deviceGuard)
                .frame(minWidth: 980, minHeight: 660)
                .onAppear {
                    defense.attach(runner: runner)
                    Task { await deviceGuard.refresh() }
                }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .commands {
            CommandGroup(replacing: .newItem) {}
        }
    }
}

struct ContentView: View {
    @EnvironmentObject var runner: ToolkitRunner
    @EnvironmentObject var defense: DefenseEngine
    @EnvironmentObject var deviceGuard: DeviceGuard
    @State private var selection: SidebarItem = CommandLine.arguments.contains("--open-guard") ? .usbGuard : .dashboard
    @State private var scanConfig = ScanConfiguration()

    var body: some View {
        NavigationSplitView {
            List(SidebarItem.allCases, selection: $selection) { item in
                HStack(spacing: 10) {
                    Image(systemName: item.icon)
                        .foregroundStyle(iconColor(for: item))
                        .frame(width: 20)
                    Text(item.rawValue)
                        .font(.system(size: 13, weight: .medium))
                    Spacer()
                    badgeView(for: item)
                }
                .padding(.vertical, 4)
                .tag(item)
            }
            .listStyle(.sidebar)
            .navigationSplitViewColumnWidth(min: 210, ideal: 230, max: 270)
            .safeAreaInset(edge: .bottom) {
                VStack(alignment: .leading, spacing: 6) {
                    Divider()
                    HStack(spacing: 8) {
                        Circle()
                            .fill(runner.isScanning ? Color.orange : Color.green)
                            .frame(width: 8, height: 8)
                        Text(runner.isScanning ? "Scanning (Offline)..." : "Ready · Offline Engine")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    if let newer = defense.newerAppVersion {
                        Link(destination: AppUpdate.page) {
                            Label("Version \(newer) is available", systemImage: "arrow.down.circle.fill")
                                .font(.caption.bold())
                        }
                        .help("Already bought it? Your purchase email's download link always has the newest version, free.")
                    }
                    Text("Engine v\(runner.toolkitVersion) · \(defense.totalCachedIndicators.formatted()) IOCs")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
                .padding(.horizontal, 14)
                .padding(.bottom, 12)
            }
        } detail: {
            ZStack {
                AmbientWindowBackground(isScanning: runner.isScanning)
                Group {
                    switch selection {
                    case .dashboard:
                        DashboardView(selection: $selection, scanConfig: $scanConfig)
                    case .scan:
                        ScanView(config: $scanConfig, selection: $selection)
                    case .reports:
                        ReportsView()
                    case .updates:
                        ThreatIntelView()
                    case .defense:
                        MacDefenseView()
                    case .usbGuard:
                        GuardView()
                    case .help:
                        HelpGuidesView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .preferredColorScheme(.dark)
            .onReceive(DistributedNotificationCenter.default().publisher(for: GuardNotifications.showGuardPage)) { _ in
                selection = .usbGuard
                NSApp.activate(ignoringOtherApps: true)
            }
        }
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

    @ViewBuilder
    private func badgeView(for item: SidebarItem) -> some View {
        switch item {
        case .scan:
            if runner.isScanning {
                ProgressView()
                    .controlSize(.small)
                    .scaleEffect(0.7)
            }
        case .updates:
            if defense.toolkitUpdate.updateAvailable || defense.totalCachedIndicators == 0 {
                Text("!")
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.orange, in: Capsule())
            }
        case .defense:
            let issues = defense.postureItems.filter { $0.status == .critical || $0.status == .warning }.count
            if issues > 0 {
                Text("\(issues)")
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.yellow.opacity(0.85), in: Capsule())
            }
        case .usbGuard:
            let flagged = deviceGuard.result.devicesNeedingAttention.count + deviceGuard.unreadAlertCount
            if flagged > 0 {
                Text("\(flagged)")
                    .font(.caption2.bold())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.red.opacity(0.85), in: Capsule())
            }
        case .reports:
            if !runner.savedReports.isEmpty {
                Text("\(runner.savedReports.count)")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        default:
            EmptyView()
        }
    }
}
