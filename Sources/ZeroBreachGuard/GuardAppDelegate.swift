import AppKit
import GuardCore

@MainActor
final class GuardAppDelegate: NSObject, NSApplicationDelegate {
    private let watcher = DeviceWatcher()
    private var statusItem: NSStatusItem!
    private let panels = AlertPanelController()
    private var watchingSince = Date()

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.button?.toolTip = "Zero Breach Guard"

        watcher.onArrivals = { [weak self] arrivals in
            MainActor.assumeIsolated { self?.handle(arrivals) }
        }
        watcher.start()
        watchingSince = Date()

        DistributedNotificationCenter.default().addObserver(
            self, selector: #selector(alertsChanged), name: GuardNotifications.alertsChanged, object: nil
        )
        refreshStatus()

        if CommandLine.arguments.contains("--simulate-arrival") {
            simulateArrival()
        }
    }

    // MARK: Arrivals

    private func handle(_ arrivals: [DeviceArrival]) {
        for arrival in arrivals {
            AlertLog.append(GuardAlert(date: arrival.date, facts: arrival.device.facts, assessment: arrival.assessment))
            panels.show(arrival: arrival, onOpenApp: { [weak self] in self?.openMainApp() })
        }
        GuardNotifications.post(GuardNotifications.alertsChanged)
        refreshStatus()
    }

    /// Debug aid: shows the alert panel for a made-up high-risk device. Not logged.
    private func simulateArrival() {
        let facts = DeviceFacts(name: "Test Device (simulated)", manufacturer: "", vendorID: 0x1234, productID: 0x5678,
                                serial: "", transport: "USB", builtIn: false,
                                roles: [.keyboard], usbInterfaces: [.hid, .storage])
        let context = ArrivalContext(isFirstEverSeen: true)
        guard let assessment = DeviceRiskScorer.assessArrival(facts, context: context) else { return }
        let device = InputDevice(id: "simulated", facts: facts, assessment: DeviceRiskScorer.assess(facts))
        panels.show(arrival: DeviceArrival(date: Date(), device: device, context: context, assessment: assessment),
                    onOpenApp: { [weak self] in self?.openMainApp() },
                    isSimulation: true)
    }

    @objc private func alertsChanged() {
        refreshStatus()
    }

    // MARK: Menu bar

    private func refreshStatus() {
        let alerts = AlertLog.load()
        let unread = alerts.filter { !$0.acknowledged }
        let symbol = unread.isEmpty ? "lock.shield" : "exclamationmark.shield.fill"
        let image = NSImage(systemSymbolName: symbol, accessibilityDescription: "Zero Breach Guard")
        image?.isTemplate = unread.isEmpty
        statusItem.button?.image = image
        statusItem.button?.contentTintColor = unread.isEmpty ? nil : .systemRed

        let menu = NSMenu()
        let header = NSMenuItem(title: "Zero Breach Guard is watching for new keyboards", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        let since = NSMenuItem(title: "Since \(watchingSince.formatted(date: .abbreviated, time: .shortened))", action: nil, keyEquivalent: "")
        since.isEnabled = false
        menu.addItem(since)
        menu.addItem(.separator())

        if let last = alerts.first {
            let title = unread.isEmpty
                ? "Last alert: \(last.deviceName), \(last.date.formatted(date: .abbreviated, time: .shortened))"
                : "\(unread.count) unread alert\(unread.count == 1 ? "" : "s"), latest: \(last.deviceName)"
            let item = NSMenuItem(title: title, action: #selector(openMainAppAction), keyEquivalent: "")
            item.target = self
            menu.addItem(item)
        } else {
            let item = NSMenuItem(title: "No alerts yet", action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }

        menu.addItem(.separator())
        let open = NSMenuItem(title: "Open Zero Breach…", action: #selector(openMainAppAction), keyEquivalent: "")
        open.target = self
        menu.addItem(open)
        let quit = NSMenuItem(title: "Stop Guard Until Next Login", action: #selector(quit), keyEquivalent: "")
        quit.target = self
        menu.addItem(quit)
        statusItem.menu = menu
    }

    @objc private func openMainAppAction() { openMainApp() }

    private func openMainApp() {
        // Guard lives at Zero Breach.app/Contents/Library/LoginItems/Zero Breach Guard.app
        let candidate = Bundle.main.bundleURL
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let appURL: URL? = candidate.pathExtension == "app"
            ? candidate
            : NSWorkspace.shared.urlForApplication(withBundleIdentifier: mainAppBundleID)
        guard let appURL else { return }
        let config = NSWorkspace.OpenConfiguration()
        config.arguments = ["--open-guard"]
        config.activates = true
        NSWorkspace.shared.openApplication(at: appURL, configuration: config) { _, _ in
            // If Zero Breach was already running it ignores launch arguments, so also ask it directly.
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                GuardNotifications.post(GuardNotifications.showGuardPage)
            }
        }
    }

    @objc private func quit() {
        watcher.stop()
        NSApp.terminate(nil)
    }
}
