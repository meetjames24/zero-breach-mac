import SwiftUI
import GuardCore

// MARK: - USB & Keyboard Guard

struct GuardView: View {
    @EnvironmentObject var deviceGuard: DeviceGuard
    @EnvironmentObject var defense: DefenseEngine

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                header
                summaryCard
                backgroundCard
                alertsSection
                devicesSection
                trustedSection
                bluetoothCard
                aboutCard
            }
            .padding(24)
        }
        .navigationTitle("USB & Keyboard Guard")
        .task { await deviceGuard.refresh() }
    }

    // MARK: Header

    private var header: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text("USB & Keyboard Guard")
                    .font(.title2.bold())
                Text("Shows everything that can type on this Mac. Attack tools like the USB Rubber Ducky pretend to be keyboards and type commands in seconds.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            Button {
                Task {
                    await deviceGuard.refresh()
                    await defense.auditMacPosture()
                }
            } label: {
                if deviceGuard.isRefreshing {
                    ProgressView().controlSize(.small)
                } else {
                    Label("Check Again", systemImage: "arrow.clockwise")
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(.purple)
            .disabled(deviceGuard.isRefreshing)
        }
    }

    // MARK: Summary

    private var summaryCard: some View {
        let result = deviceGuard.result
        let attention = result.devicesNeedingAttention
        let external = result.externalKeyboards
        let unread = deviceGuard.unreadAlertCount
        let (icon, color, title, message): (String, Color, String, String) = {
            if let worst = attention.map({ $0.assessment.level }).max() {
                return (
                    worst == .high ? "exclamationmark.octagon.fill" : "exclamationmark.triangle.fill",
                    worst == .high ? .red : .orange,
                    worst == .high ? "Unusual device connected" : "A device needs a look",
                    "If you didn't plug it in, unplug it now and don't type any passwords until you have. Then run a Check Device scan."
                )
            }
            if unread > 0 {
                return ("bell.badge.fill", .orange, "\(unread) new alert\(unread == 1 ? "" : "s")",
                        "A keyboard-type device connected while you weren't looking at this page. Review it below.")
            }
            if external.isEmpty {
                return ("checkmark.shield.fill", .green, "Only your built-in keyboard",
                        "Nothing else can type on this Mac right now.")
            }
            return ("keyboard.fill", .blue,
                    "\(external.count) external keyboard\(external.count == 1 ? "" : "s") connected",
                    "Nothing unusual. Make sure you recognize each one below.")
        }()

        return HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.system(size: 30))
                .foregroundStyle(color)
                .frame(width: 40)
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.headline)
                Text(message).font(.subheadline).foregroundStyle(.secondary)
                if let last = deviceGuard.lastRefreshed {
                    Text("Checked \(last.formatted(date: .omitted, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            Spacer()
        }
        .padding(16)
        .glassCard(accent: color, cornerRadius: 14, tintOpacity: 0.06)
    }

    // MARK: Background protection

    private var backgroundCard: some View {
        let on = deviceGuard.isBackgroundOn
        let pending = deviceGuard.backgroundStatus == .requiresApproval
        return VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: on ? "bell.and.waves.left.and.right.fill" : "bell.slash.fill")
                    .font(.title2)
                    .foregroundStyle(on ? .green : .orange)
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Alert Me When a New Keyboard Connects")
                        .font(.headline)
                    Text(deviceGuard.backgroundStatusText)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let error = deviceGuard.backgroundError {
                        Text(error).font(.caption).foregroundStyle(.red)
                    }
                }
                Spacer()
                Toggle("", isOn: Binding(
                    get: { on || pending },
                    set: { deviceGuard.setBackgroundProtection($0) }
                ))
                .toggleStyle(.switch)
                .labelsHidden()
                .tint(.green)
            }
            if pending {
                Button("Open Login Items Settings") { deviceGuard.openLoginItemsSettings() }
                    .buttonStyle(.bordered)
                    .padding(.leading, 40)
            }
            Text("Runs as a small menu bar helper (a shield icon). It notices new devices within about a second and never sees what you type.")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.leading, 40)
        }
        .padding(16)
        .glassCard(accent: on ? .green : .orange, cornerRadius: 14)
        .onAppear { deviceGuard.refreshBackgroundStatus() }
    }

    // MARK: Alerts

    @ViewBuilder
    private var alertsSection: some View {
        let alerts = deviceGuard.alerts
        if !alerts.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Recent Alerts", systemImage: "bell.fill")
                        .font(.headline)
                    Spacer()
                    if deviceGuard.unreadAlertCount > 0 {
                        Button("Mark All as Reviewed") { deviceGuard.acknowledgeAll() }
                            .buttonStyle(.bordered)
                    }
                    Button("Clear History") { deviceGuard.clearAlerts() }
                        .buttonStyle(.bordered)
                }
                ForEach(alerts.prefix(20)) { alert in
                    AlertRow(alert: alert)
                }
            }
        }
    }

    // MARK: Devices

    private var devicesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("Connected Input Devices", systemImage: "cable.connector")
                    .font(.headline)
                Spacer()
                if deviceGuard.result.hiddenSystemSensors > 0 {
                    Text("\(deviceGuard.result.hiddenSystemSensors) built-in sensors hidden")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
            }
            if deviceGuard.result.devices.isEmpty && !deviceGuard.isRefreshing {
                Text("No input devices found.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(cornerRadius: 12)
            }
            ForEach(deviceGuard.result.devices) { device in
                DeviceRow(device: device)
            }
        }
    }

    // MARK: Trusted

    @ViewBuilder
    private var trustedSection: some View {
        let trusted = deviceGuard.trusted
        if !trusted.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Trusted Keyboards", systemImage: "checkmark.seal.fill")
                    .font(.headline)
                ForEach(trusted) { t in
                    HStack(spacing: 10) {
                        Image(systemName: "keyboard").foregroundStyle(.green).frame(width: 20)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(t.name).font(.subheadline.bold())
                            Text("\(t.transport) · \(t.ids) · trusted \(t.trustedAt.formatted(date: .abbreviated, time: .omitted))")
                                .font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Remove") { deviceGuard.untrust(identityKey: t.identityKey) }
                            .buttonStyle(.bordered)
                    }
                }
                Text("Trusted keyboards connect without an alert. A device can copy another's name and IDs, so only trust keyboards you physically own.")
                    .font(.caption).foregroundStyle(.tertiary)
            }
            .padding(16)
            .glassCard(accent: .green, cornerRadius: 14)
        }
    }

    // MARK: Bluetooth

    private var bluetoothCard: some View {
        let result = deviceGuard.result
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label("Paired Bluetooth Keyboards", systemImage: "wave.3.right")
                    .font(.headline)
                Spacer()
                Button("Open Bluetooth Settings") {
                    defense.openSystemSettings("x-apple.systempreferences:com.apple.BluetoothSettings")
                }
                .buttonStyle(.bordered)
            }
            if result.bluetoothReadFailed {
                Text("Couldn't read the Bluetooth device list.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else if result.pairedBluetoothKeyboards.isEmpty {
                Text("None paired. Wireless keyboards can't type on this Mac unless you pair them.")
                    .font(.subheadline).foregroundStyle(.secondary)
            } else {
                ForEach(result.pairedBluetoothKeyboards) { kb in
                    HStack(spacing: 8) {
                        Circle()
                            .fill(kb.connected ? Color.green : Color.secondary.opacity(0.5))
                            .frame(width: 7, height: 7)
                        Text(kb.name).font(.subheadline)
                        Text(kb.connected ? "Connected" : "Paired, not connected")
                            .font(.caption).foregroundStyle(.tertiary)
                    }
                }
                Text("A paired keyboard can type whenever it's in range. Remove any you don't recognize.")
                    .font(.caption).foregroundStyle(.tertiary)
            }
        }
        .padding(16)
        .glassCard(accent: .blue, cornerRadius: 14)
    }

    // MARK: About

    private var aboutCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label("What this can and can't do yet", systemImage: "info.circle")
                .font(.headline)
            Text("With background protection on, you get an alert within about a second of a new keyboard-type device connecting. It doesn't block the device or stop it typing; an attack tool can still type for a moment before you react. Devices can fake their name and maker, so a normal-looking entry isn't proof a device is safe. It never sees what you type.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(16)
        .glassCard(accent: .purple, cornerRadius: 14)
    }
}

// MARK: - Alert Row

private struct AlertRow: View {
    let alert: GuardAlert
    @State private var expanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: alert.acknowledged ? "bell" : "bell.badge.fill")
                    .foregroundStyle(alert.acknowledged ? Color.secondary : color(alert.level))
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 8) {
                        Text(alert.deviceName).font(.subheadline.bold())
                        Text(alert.level.label)
                            .font(.caption2.bold())
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(color(alert.level).opacity(0.16), in: Capsule())
                            .foregroundStyle(color(alert.level))
                        if !alert.acknowledged {
                            Text("New").font(.caption2.bold()).foregroundStyle(.orange)
                        }
                    }
                    Text("\(alert.date.formatted(date: .abbreviated, time: .standard)) · \(alert.transport)\(alert.manufacturer.isEmpty ? "" : " · " + alert.manufacturer)")
                        .font(.caption).foregroundStyle(.secondary)
                    if let first = alert.reasons.first {
                        Text(first).font(.caption).foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                } label: {
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.borderless)
            }
            if expanded {
                VStack(alignment: .leading, spacing: 3) {
                    ForEach(Array(alert.reasons.dropFirst().enumerated()), id: \.offset) { _, r in
                        Text("• " + r).font(.caption).foregroundStyle(.secondary)
                    }
                    Text("Vendor / Product ID: \(alert.ids)")
                        .font(.system(size: 11, design: .monospaced)).foregroundStyle(.tertiary)
                }
                .padding(.leading, 34)
                .textSelection(.enabled)
            }
        }
        .padding(12)
        .glassCard(accent: color(alert.level), cornerRadius: 12, tintOpacity: alert.acknowledged ? 0 : 0.05)
    }

    private func color(_ level: DeviceRiskLevel) -> Color {
        switch level {
        case .high: return .red
        case .medium: return .orange
        default: return .blue
        }
    }
}

// MARK: - Device Row

private struct DeviceRow: View {
    @EnvironmentObject var deviceGuard: DeviceGuard
    let device: InputDevice
    @State private var expanded = false

    var body: some View {
        let f = device.facts
        let a = device.assessment
        let trusted = deviceGuard.isTrusted(f)
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 12) {
                Image(systemName: icon(for: f))
                    .font(.title2)
                    .foregroundStyle(color(for: a.level))
                    .frame(width: 28)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 8) {
                        Text(f.name).font(.headline)
                        Text(a.level.label)
                            .font(.caption2.bold())
                            .padding(.horizontal, 7)
                            .padding(.vertical, 2)
                            .background(color(for: a.level).opacity(0.16), in: Capsule())
                            .foregroundStyle(color(for: a.level))
                        if trusted {
                            Label("Trusted", systemImage: "checkmark.seal.fill")
                                .font(.caption2.bold())
                                .foregroundStyle(.green)
                        }
                    }
                    Text(subtitle(for: f))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if let firstReason = a.reasons.first, a.level >= .low {
                        Text(firstReason)
                            .font(.caption)
                            .foregroundStyle(a.level >= .medium ? color(for: a.level) : .secondary)
                    }
                }
                Spacer()
                if !f.builtIn && f.isKeyboard {
                    if trusted {
                        Button("Untrust") { deviceGuard.untrust(identityKey: f.identityKey) }
                            .buttonStyle(.bordered)
                    } else {
                        Button("Trust") { deviceGuard.trust(f) }
                            .buttonStyle(.bordered)
                            .help("Stop alerting when this keyboard connects. Only trust keyboards you physically own.")
                    }
                }
                Button {
                    withAnimation(.easeInOut(duration: 0.2)) { expanded.toggle() }
                } label: {
                    Image(systemName: expanded ? "chevron.up" : "chevron.down")
                }
                .buttonStyle(.borderless)
            }

            if expanded {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(Array(a.reasons.dropFirst(a.level >= .low ? 1 : 0).enumerated()), id: \.offset) { _, reason in
                        Text("• " + reason).font(.caption).foregroundStyle(.secondary)
                    }
                    detailLine("Acts as", f.roles.sorted().map(\.rawValue).joined(separator: ", "))
                    if !f.usbInterfaces.isEmpty {
                        detailLine("USB functions", f.usbInterfaces.sorted().map(\.rawValue).joined(separator: ", "))
                    }
                    detailLine("Maker", f.manufacturer.isEmpty ? "Not given" : f.manufacturer)
                    detailLine("Vendor / Product ID", f.idString)
                    detailLine("Serial number", f.serial.isEmpty ? "Not given" : f.serial)
                    if let seen = device.firstSeen {
                        detailLine("First seen by Zero Breach", seen.formatted(date: .abbreviated, time: .shortened))
                    }
                }
                .padding(.leading, 40)
                .textSelection(.enabled)
            }
        }
        .padding(14)
        .glassCard(accent: color(for: a.level), cornerRadius: 12, interactive: true)
    }

    private func detailLine(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text(label + ":").font(.caption.bold()).foregroundStyle(.tertiary)
            Text(value).font(.system(size: 11, design: .monospaced)).foregroundStyle(.secondary)
        }
    }

    private func subtitle(for f: DeviceFacts) -> String {
        var parts = [f.transportLabel]
        if !f.manufacturer.isEmpty { parts.append(f.manufacturer) }
        parts.append(f.roles.sorted().filter { $0 != .other }.map(\.rawValue).joined(separator: " + "))
        return parts.filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func icon(for f: DeviceFacts) -> String {
        if f.builtIn { return "laptopcomputer" }
        if f.isKeyboard { return "keyboard" }
        if f.roles.contains(.pointer) || f.roles.contains(.touch) { return "computermouse" }
        if f.roles.contains(.gameController) { return "gamecontroller" }
        return "cable.connector"
    }

    private func color(for level: DeviceRiskLevel) -> Color {
        switch level {
        case .builtIn: return .green
        case .none: return .secondary
        case .low: return .blue
        case .medium: return .orange
        case .high: return .red
        }
    }
}
