import Foundation
import ServiceManagement
import GuardCore

// MARK: - Observable Guard (drives the USB & Keyboard Guard page)

@MainActor
final class DeviceGuard: ObservableObject {
    static let helperBundleID = "org.zerobreach.macapp.guard"

    @Published private(set) var result = DeviceInventoryResult()
    @Published private(set) var isRefreshing = false
    @Published private(set) var lastRefreshed: Date?
    @Published private(set) var trusted: [TrustedDevice] = []
    @Published private(set) var alerts: [GuardAlert] = []
    @Published private(set) var backgroundStatus: SMAppService.Status = .notRegistered
    @Published private(set) var backgroundError: String?

    private let helper = SMAppService.loginItem(identifier: DeviceGuard.helperBundleID)
    private var observers: [NSObjectProtocol] = []
    /// Screenshot/demo mode: shows fixed sample data and never reads the real Mac or stores.
    private var isDemo = false

    init(demo: Bool = false) {
        isDemo = demo
        guard !demo else { return }
        reloadStores()
        refreshBackgroundStatus()
        let center = DistributedNotificationCenter.default()
        for name in [GuardNotifications.alertsChanged, GuardNotifications.trustChanged] {
            observers.append(center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated {
                    self?.reloadStores()
                    Task { await self?.refresh() }
                }
            })
        }
    }

    var unreadAlertCount: Int { alerts.filter { !$0.acknowledged }.count }
    var isBackgroundOn: Bool { backgroundStatus == .enabled }

    // MARK: Inventory

    func refresh() async {
        guard !isRefreshing, !isDemo else { return }
        isRefreshing = true
        var scanned = await Task.detached(priority: .userInitiated) { DeviceInventory.scan() }.value

        let now = Date()
        DeviceSeenStore.record(scanned.devices, at: now)
        let seen = DeviceSeenStore.load()
        for i in scanned.devices.indices where !scanned.devices[i].facts.builtIn {
            scanned.devices[i].firstSeen = seen[scanned.devices[i].facts.identityKey]
        }

        result = scanned
        lastRefreshed = now
        isRefreshing = false
        refreshBackgroundStatus()
    }

    // MARK: Trust

    func isTrusted(_ facts: DeviceFacts) -> Bool {
        trusted.contains { $0.identityKey == facts.identityKey }
    }

    func trust(_ facts: DeviceFacts) {
        TrustStore.trust(TrustedDevice(facts: facts))
        // Trusting a device also clears its unread alerts.
        for alert in alerts where alert.identityKey == facts.identityKey && !alert.acknowledged {
            AlertLog.acknowledge(id: alert.id)
        }
        reloadStores()
        GuardNotifications.post(GuardNotifications.trustChanged)
        GuardNotifications.post(GuardNotifications.alertsChanged)
    }

    func untrust(identityKey: String) {
        TrustStore.untrust(identityKey: identityKey)
        reloadStores()
        GuardNotifications.post(GuardNotifications.trustChanged)
    }

    // MARK: Alerts

    func acknowledgeAll() {
        AlertLog.acknowledgeAll()
        reloadStores()
        GuardNotifications.post(GuardNotifications.alertsChanged)
    }

    func clearAlerts() {
        AlertLog.clear()
        reloadStores()
        GuardNotifications.post(GuardNotifications.alertsChanged)
    }

    private func reloadStores() {
        trusted = TrustStore.load()
        alerts = AlertLog.load()
    }

    // MARK: Background protection (login item)

    func setBackgroundProtection(_ on: Bool) {
        backgroundError = nil
        do {
            if on {
                try helper.register()
            } else {
                try helper.unregister()
            }
        } catch {
            backgroundError = error.localizedDescription
        }
        refreshBackgroundStatus()
    }

    func refreshBackgroundStatus() {
        guard !isDemo else { return }
        backgroundStatus = helper.status
    }

    /// Fills the model with sample data for README screenshots and promo stills.
    func loadDemoState(result: DeviceInventoryResult, trusted: [TrustedDevice], alerts: [GuardAlert],
                       backgroundStatus: SMAppService.Status, lastRefreshed: Date) {
        isDemo = true
        self.result = result
        self.trusted = trusted
        self.alerts = alerts
        self.backgroundStatus = backgroundStatus
        self.lastRefreshed = lastRefreshed
    }

    static var helperIsBundled: Bool {
        let url = Bundle.main.bundleURL
            .appendingPathComponent("Contents/Library/LoginItems/Zero Breach Guard.app/Contents/MacOS/ZeroBreachGuard")
        return FileManager.default.isExecutableFile(atPath: url.path)
    }

    func openLoginItemsSettings() {
        SMAppService.openSystemSettingsLoginItems()
    }

    var backgroundStatusText: String {
        switch backgroundStatus {
        case .enabled:
            return "On. Zero Breach Guard runs in the menu bar and starts when you log in."
        case .requiresApproval:
            return "Waiting for your approval in System Settings → General → Login Items & Extensions."
        case .notFound:
            // macOS also reports .notFound for a login item that has simply never been
            // turned on, so only call it missing if the helper really isn't in the bundle.
            return Self.helperIsBundled
                ? "Off. New keyboards are only noticed when you open this page."
                : "The Guard helper is missing from this copy of Zero Breach. Rebuild or reinstall the app."
        case .notRegistered:
            return "Off. New keyboards are only noticed when you open this page."
        @unknown default:
            return "Unknown status."
        }
    }
}

// MARK: - Mac Protection posture items

enum DevicePosture {
    static func items(from result: DeviceInventoryResult, isAppleSilicon: Bool,
                      backgroundStatus: SMAppService.Status) -> [SecurityPostureItem] {
        var items: [SecurityPostureItem] = []

        // 1. Keyboard-type devices connected right now
        let external = result.externalKeyboards
        let attention = result.devicesNeedingAttention
        let names = external.map { $0.facts.name }.joined(separator: ", ")
        let worst = attention.map { $0.assessment.level }.max()
        items.append(SecurityPostureItem(
            id: "input-devices",
            title: "Keyboards Connected to This Mac",
            status: attention.isEmpty ? .good : (worst == .high ? .critical : .warning),
            detail: external.isEmpty
                ? "Only your Mac's built-in keyboard is connected. Nothing else can type on this Mac right now."
                : (attention.isEmpty
                    ? "\(external.count) external keyboard\(external.count == 1 ? "" : "s") connected: \(names)."
                    : "\(attention.count) device\(attention.count == 1 ? "" : "s") that can type look\(attention.count == 1 ? "s" : "") unusual: \(attention.map { $0.facts.name }.joined(separator: ", "))."),
            recommendation: "Attack tools like the USB Rubber Ducky pretend to be keyboards. Unplug anything you don't recognize. See USB & Keyboard Guard for details.",
            settingsURL: nil
        ))

        // 2. Background protection
        items.append(SecurityPostureItem(
            id: "keyboard-guard",
            title: "Background Keyboard Protection",
            status: backgroundStatus == .enabled ? .good : .warning,
            detail: backgroundStatus == .enabled
                ? "On. Zero Breach Guard alerts you the moment a new keyboard-type device connects."
                : (backgroundStatus == .requiresApproval
                    ? "Turned on, but waiting for your approval in Login Items settings."
                    : "Off. A fake keyboard could type commands without any warning."),
            recommendation: "Turn it on in USB & Keyboard Guard. It runs in the menu bar and never sees what you type.",
            settingsURL: backgroundStatus == .requiresApproval
                ? "x-apple.systempreferences:com.apple.LoginItems-Settings.extension" : nil
        ))

        // 3. Paired Bluetooth keyboards
        let bt = result.pairedBluetoothKeyboards
        items.append(SecurityPostureItem(
            id: "bt-keyboards",
            title: "Paired Bluetooth Keyboards",
            status: result.bluetoothReadFailed ? .unknown : .good,
            detail: result.bluetoothReadFailed
                ? "Couldn't read the Bluetooth device list."
                : (bt.isEmpty
                    ? "No Bluetooth keyboards are paired with this Mac."
                    : "\(bt.count) paired: " + bt.map { "\($0.name)\($0.connected ? " (connected)" : "")" }.joined(separator: ", ") + "."),
            recommendation: "A paired keyboard can type on this Mac whenever it's in range. Remove any you don't recognize in Bluetooth settings.",
            settingsURL: "x-apple.systempreferences:com.apple.BluetoothSettings"
        ))

        // 4. Accessory connection security (Apple silicon)
        if isAppleSilicon {
            items.append(SecurityPostureItem(
                id: "accessory-security",
                title: "Accessory Connection Security",
                status: .unknown,
                detail: "Apple silicon Macs can ask before a new USB or Thunderbolt accessory connects. macOS doesn't let Zero Breach read this setting, so check it yourself: Privacy & Security → Allow accessories to connect.",
                recommendation: "Choose \"Ask for new accessories\" or stricter. Zero Breach hasn't confirmed that this prompt covers every keyboard-type device, so keep checking USB & Keyboard Guard too.",
                settingsURL: "x-apple.systempreferences:com.apple.preference.security?General"
            ))
        }

        return items
    }
}
