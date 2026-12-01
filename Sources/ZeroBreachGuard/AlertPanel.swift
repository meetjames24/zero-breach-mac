import AppKit
import SwiftUI
import GuardCore

// Floating alert shown when a new keyboard-type device connects.
//
// Safety: the panel never takes keyboard focus on its own (non-activating), has no
// default button, and offers no "Trust" action. Trusting a device is only possible in
// the main app, so a fake keyboard can't approve itself by pressing Return.

final class GuardAlertPanel: NSPanel {
    override var canBecomeMain: Bool { false }
}

@MainActor
final class AlertPanelController {
    private var open: [NSPanel] = []

    func show(arrival: DeviceArrival, onOpenApp: @escaping () -> Void, isSimulation: Bool = false) {
        let panel = GuardAlertPanel(
            contentRect: NSRect(x: 0, y: 0, width: 440, height: 300),
            styleMask: [.titled, .closable, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        panel.titleVisibility = .hidden
        panel.titlebarAppearsTransparent = true
        panel.isFloatingPanel = true
        panel.becomesKeyOnlyIfNeeded = true
        panel.hidesOnDeactivate = false
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false

        let view = AlertPanelView(
            arrival: arrival,
            isSimulation: isSimulation,
            onOpenApp: { [weak self, weak panel] in
                onOpenApp()
                if let panel { self?.close(panel) }
            },
            onClose: { [weak self, weak panel] in
                if let panel { self?.close(panel) }
            }
        )
        let host = NSHostingView(rootView: view)
        panel.contentView = host
        let size = host.fittingSize
        panel.setContentSize(NSSize(width: 440, height: max(size.height, 200)))

        if let screen = NSScreen.main {
            let visible = screen.visibleFrame
            let offset = CGFloat(open.count) * 24
            panel.setFrameTopLeftPoint(NSPoint(x: visible.maxX - panel.frame.width - 16 - offset,
                                               y: visible.maxY - 16 - offset))
        }
        open.append(panel)
        panel.orderFrontRegardless()
        NSSound(named: "Funk")?.play()
    }

    private func close(_ panel: NSPanel) {
        panel.orderOut(nil)
        open.removeAll { $0 === panel }
    }
}

/// Debug aid: draws the alert for a made-up device into a PNG (`--render-alert <path>`).
@MainActor
func renderSampleAlert(to path: String) {
    let facts = DeviceFacts(name: "USB Keyboard", manufacturer: "", vendorID: 0x1234, productID: 0x5678,
                            serial: "", transport: "USB", builtIn: false,
                            roles: [.keyboard], usbInterfaces: [.hid, .storage])
    let context = ArrivalContext(isFirstEverSeen: true)
    guard let assessment = DeviceRiskScorer.assessArrival(facts, context: context) else { return }
    let device = InputDevice(id: "simulated", facts: facts, assessment: DeviceRiskScorer.assess(facts))
    let view = AlertPanelView(arrival: DeviceArrival(date: Date(), device: device, context: context, assessment: assessment),
                              isSimulation: false, onOpenApp: {}, onClose: {}, initiallyShowSteps: true)
        .background(Color(nsColor: .windowBackgroundColor))
        .environment(\.colorScheme, .dark)
    let renderer = ImageRenderer(content: view)
    renderer.scale = 2
    if let image = renderer.nsImage, let tiff = image.tiffRepresentation,
       let rep = NSBitmapImageRep(data: tiff), let png = rep.representation(using: .png, properties: [:]) {
        try? png.write(to: URL(fileURLWithPath: path))
    }
}

private struct AlertPanelView: View {
    let arrival: DeviceArrival
    let isSimulation: Bool
    let onOpenApp: () -> Void
    let onClose: () -> Void
    @State private var showSteps: Bool

    init(arrival: DeviceArrival, isSimulation: Bool, onOpenApp: @escaping () -> Void,
         onClose: @escaping () -> Void, initiallyShowSteps: Bool = false) {
        self.arrival = arrival
        self.isSimulation = isSimulation
        self.onOpenApp = onOpenApp
        self.onClose = onClose
        _showSteps = State(initialValue: initiallyShowSteps)
    }

    var body: some View {
        let level = arrival.assessment.level
        let f = arrival.device.facts
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: level >= .high ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill")
                    .font(.system(size: 30))
                    .foregroundStyle(color(level))
                VStack(alignment: .leading, spacing: 3) {
                    Text(isSimulation ? "Test alert (simulated)" : title(level))
                        .font(.headline)
                    Text(f.name)
                        .font(.title3.bold())
                    Text([f.transportLabel, f.manufacturer.isEmpty ? nil : f.manufacturer,
                          arrival.date.formatted(date: .omitted, time: .standard)]
                        .compactMap { $0 }.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text(level.label)
                    .font(.caption2.bold())
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(color(level).opacity(0.18), in: Capsule())
                    .foregroundStyle(color(level))
            }

            VStack(alignment: .leading, spacing: 4) {
                ForEach(Array(arrival.assessment.reasons.prefix(4).enumerated()), id: \.offset) { _, reason in
                    Text("• " + reason)
                        .font(.callout)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if showSteps {
                VStack(alignment: .leading, spacing: 4) {
                    Text("If you didn't plug this in:").font(.callout.bold())
                    Text("1. Unplug it now (or turn off Bluetooth if it's wireless).")
                    Text("2. Lock your screen: press Control-Command-Q.")
                    Text("3. Don't type any passwords until it's gone.")
                    Text("4. Open Zero Breach and run a Check Device scan.")
                }
                .font(.callout)
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.red.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
            }

            HStack {
                Button(showSteps ? "Hide Steps" : "I Didn't Plug This In") {
                    withAnimation { showSteps.toggle() }
                }
                Spacer()
                Button("Close", action: onClose)
                Button("Open Zero Breach", action: onOpenApp)
                    .buttonStyle(.borderedProminent)
                    .tint(color(level))
            }
            Text("To stop alerts for a keyboard you own, mark it as trusted in Zero Breach → USB & Keyboard Guard.")
                .font(.caption2)
                .foregroundStyle(.tertiary)
        }
        .padding(18)
        .padding(.top, 6)
        .frame(width: 440)
    }

    private func title(_ level: DeviceRiskLevel) -> String {
        level >= .high ? "Unusual device connected" : "New keyboard connected"
    }

    private func color(_ level: DeviceRiskLevel) -> Color {
        switch level {
        case .high: return .red
        case .medium: return .orange
        default: return .blue
        }
    }
}
