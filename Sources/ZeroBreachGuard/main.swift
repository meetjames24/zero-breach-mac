import AppKit
import GuardCore

// Zero Breach Guard: background menu bar helper (Phase 1).
// Registered as a login item by the main app (SMAppService). Watches for new keyboards
// and shows an alert panel. Never reads keystrokes.

let mainAppBundleID = "org.zerobreach.macapp"

let app = NSApplication.shared

if let idx = CommandLine.arguments.firstIndex(of: "--render-alert"), idx + 1 < CommandLine.arguments.count {
    MainActor.assumeIsolated { renderSampleAlert(to: CommandLine.arguments[idx + 1]) }
    exit(0)
}

// Only one Guard at a time.
let me = Bundle.main.bundleIdentifier ?? "org.zerobreach.macapp.guard"
if NSRunningApplication.runningApplications(withBundleIdentifier: me)
    .contains(where: { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }) {
    exit(0)
}

MainActor.assumeIsolated {
    let delegate = GuardAppDelegate()
    app.delegate = delegate
    app.setActivationPolicy(.accessory)
    withExtendedLifetime(delegate) {
        app.run()
    }
}
