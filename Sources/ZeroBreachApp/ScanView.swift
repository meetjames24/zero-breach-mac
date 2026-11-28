import SwiftUI
import AppKit

struct ScanView: View {
    @EnvironmentObject var runner: ToolkitRunner
    @Binding var config: ScanConfiguration
    @Binding var selection: SidebarItem

    @State private var showAdvanced = false
    @State private var showTechnicalLog = false
    @State private var showPreviewSheet = false
    @State private var pulse = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Run Spyware Triage Scan")
                            .font(.title2.bold())
                        Text("Pick a scan below, close your web browsers if possible, and click Start. Everything stays 100% offline & read-only.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Preview Scope") {
                        Task {
                            await runner.runPreview(config: config)
                            showPreviewSheet = true
                        }
                    }
                    .buttonStyle(.bordered)
                    .disabled(runner.isScanning)
                }

                // Animated Scan-Complete Callout Banner
                if runner.justCompletedScan, let report = runner.currentReport, !runner.isScanning {
                    let summary = ReportFormatter.plainEnglishSummary(for: report)
                    let hits = report.verdict?.hitsTotal ?? 0
                    HStack(spacing: 14) {
                        Image(systemName: hits > 0 ? "exclamationmark.triangle.fill" : "checkmark.seal.fill")
                            .font(.title)
                            .foregroundStyle(hits > 0 ? .red : .green)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Scan Complete — \(summary.headline)")
                                .font(.headline)
                            Text("Examined \(ReportFormatter.totalRecordsExamined(in: report).formatted()) records against \((report.iocSet?.count ?? 0).formatted()) indicators.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button {
                            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                                selection = .reports
                            }
                        } label: {
                            Label("View Formatted Report", systemImage: "arrow.right.circle.fill")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(hits > 0 ? .red : .teal)
                    }
                    .padding(14)
                    .background((hits > 0 ? Color.red : Color.green).opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke((hits > 0 ? Color.red : Color.green).opacity(0.35), lineWidth: 1))
                    .transition(.move(edge: .top).combined(with: .opacity))
                }

                // Animated Live Radar & Phase Progress Card (while scanning)
                if runner.isScanning {
                    liveScanProgressCard
                        .transition(.scale(scale: 0.96).combined(with: .opacity))
                }

                // Mode Picker Grid
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(ScanMode.allCases) { mode in
                        Button {
                            withAnimation(.spring(response: 0.3, dampingFraction: 0.78)) {
                                config.mode = mode
                            }
                        } label: {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Image(systemName: mode.icon)
                                        .font(.title3)
                                        .foregroundStyle(config.mode == mode ? .white : .teal)
                                    Spacer()
                                    if config.mode == mode {
                                        Image(systemName: "checkmark.circle.fill")
                                            .foregroundStyle(.white)
                                    }
                                }
                                Text(mode.rawValue)
                                    .font(.subheadline.bold())
                                    .foregroundStyle(config.mode == mode ? .white : .primary)
                                Text(mode.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(config.mode == mode ? .white.opacity(0.88) : .secondary)
                                    .lineLimit(2)
                                    .multilineTextAlignment(.leading)
                            }
                            .padding(12)
                            .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
                            .background(
                                config.mode == mode
                                    ? AnyShapeStyle(LinearGradient(colors: [.blue, .teal], startPoint: .topLeading, endPoint: .bottomTrailing))
                                    : AnyShapeStyle(.regularMaterial),
                                in: RoundedRectangle(cornerRadius: 12)
                            )
                        }
                        .buttonStyle(.plain)
                        .disabled(runner.isScanning)
                    }
                }

                // Mode-specific configuration
                if config.mode == .targeted {
                    targetedSection
                        .transition(.opacity.combined(with: .move(edge: .top)))
                } else if config.mode == .phone {
                    phoneSection
                        .transition(.opacity.combined(with: .move(edge: .top)))
                }

                // Advanced options disclosure
                DisclosureGroup("Advanced Options (Custom STIX2/IOCs, YARA-X Patterns, Evidence ZIP)", isExpanded: $showAdvanced) {
                    VStack(alignment: .leading, spacing: 12) {
                        Toggle("Use built-in indicator set only (--no-feeds)", isOn: $config.useBuiltInOnly)
                        Toggle("Run experimental Candiru YARA-X file-pattern check (--patterns)", isOn: $config.usePatterns)

                        HStack {
                            Text("Custom IOC files (.txt / .stix2 / .json):")
                                .font(.subheadline)
                            Spacer()
                            Button("Add IOC File...") {
                                pickFiles(allowDirs: false, multiple: true) { urls in
                                    for u in urls where !config.customIOCPaths.contains(u.path) {
                                        config.customIOCPaths.append(u.path)
                                    }
                                }
                            }
                        }
                        if !config.customIOCPaths.isEmpty {
                            ForEach(config.customIOCPaths, id: \.self) { path in
                                HStack {
                                    Text(path).font(.caption.monospaced()).lineLimit(1)
                                    Spacer()
                                    Button {
                                        config.customIOCPaths.removeAll { $0 == path }
                                    } label: {
                                        Image(systemName: "xmark.circle.fill").foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                        }

                        Toggle("Also export private unencrypted Evidence ZIP (--evidence-bundle)", isOn: $config.exportEvidenceBundle)
                        if config.exportEvidenceBundle {
                            HStack {
                                TextField("Destination .zip path", text: $config.evidenceBundlePath)
                                    .textFieldStyle(.roundedBorder)
                                Button("Choose...") {
                                    let panel = NSSavePanel()
                                    panel.nameFieldStringValue = "zero-breach-evidence.zip"
                                    if panel.runModal() == .OK, let u = panel.url {
                                        config.evidenceBundlePath = u.path
                                    }
                                }
                            }
                        }
                    }
                    .padding(.top, 8)
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))

                // Action Bar
                HStack(spacing: 14) {
                    if runner.isScanning {
                        Button(role: .destructive) {
                            runner.cancelScan()
                        } label: {
                            Label("Stop Scan", systemImage: "stop.circle.fill")
                                .frame(minWidth: 130)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                    } else {
                        Button {
                            withAnimation(.spring(response: 0.4, dampingFraction: 0.8)) {
                                runner.startScan(config: config)
                            }
                        } label: {
                            Label("Start \(config.mode.rawValue)", systemImage: "play.fill")
                                .font(.headline)
                                .padding(.horizontal, 14)
                                .padding(.vertical, 5)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.teal)
                        .disabled(!runner.toolkitAvailable)

                        if runner.currentReport != nil {
                            Button {
                                selection = .reports
                            } label: {
                                Label("Open Latest Report", systemImage: "doc.text.magnifyingglass")
                            }
                            .buttonStyle(.bordered)
                        }
                    }
                    Spacer()
                }

                if let err = runner.lastError {
                    Label(err, systemImage: "exclamationmark.triangle.fill")
                        .font(.subheadline)
                        .foregroundStyle(.red)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Color.red.opacity(0.1), in: RoundedRectangle(cornerRadius: 8))
                }

                // Optional Collapsible Technical Log (hidden by default for simplicity)
                DisclosureGroup(isExpanded: $showTechnicalLog) {
                    ScrollViewReader { proxy in
                        ScrollView {
                            Text(runner.liveLog.isEmpty ? "Scanner output will appear here once started..." : runner.liveLog)
                                .font(.system(size: 11.5, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                                .padding(12)
                                .id("logBottom")
                        }
                        .frame(minHeight: 180, maxHeight: 280)
                        .background(Color.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(Color.green.opacity(0.92))
                        .onChange(of: runner.liveLog) { _, _ in
                            proxy.scrollTo("logBottom", anchor: .bottom)
                        }
                    }
                    .padding(.top, 8)
                } label: {
                    HStack {
                        Label("Technical Scanner Log", systemImage: "terminal")
                            .font(.subheadline.weight(.medium))
                        Spacer()
                        if let code = runner.lastExitCode {
                            Text("Exit Code \(code)")
                                .font(.caption.monospaced().bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(exitBadgeColor(code).opacity(0.2), in: Capsule())
                                .foregroundStyle(exitBadgeColor(code))
                        }
                    }
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
            .padding(24)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: runner.isScanning)
            .animation(.spring(response: 0.35, dampingFraction: 0.85), value: runner.justCompletedScan)
        }
        .navigationTitle("Run Scan")
        .sheet(isPresented: $showPreviewSheet) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Scan Scope Preview (--preview)")
                        .font(.headline)
                    Spacer()
                    Button("Done") { showPreviewSheet = false }
                        .buttonStyle(.borderedProminent)
                }
                ScrollView {
                    Text(runner.previewOutput)
                        .font(.system(size: 12, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                .padding(10)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 8))
            }
            .padding(20)
            .frame(minWidth: 560, minHeight: 420)
        }
    }

    private var liveScanProgressCard: some View {
        HStack(spacing: 18) {
            ZStack {
                Circle()
                    .stroke(Color.teal.opacity(0.35), lineWidth: 2)
                    .frame(width: 58, height: 58)
                    .scaleEffect(pulse ? 1.35 : 0.9)
                    .opacity(pulse ? 0.0 : 0.85)
                    .animation(.easeOut(duration: 1.5).repeatForever(autoreverses: false), value: pulse)
                Circle()
                    .fill(Color.teal.opacity(0.18))
                    .frame(width: 48, height: 48)
                Image(systemName: "shield.lefthalf.filled")
                    .font(.title2)
                    .foregroundStyle(.teal)
            }
            .onAppear { pulse = true }
            .onDisappear { pulse = false }

            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    Text("Scanning Offline...")
                        .font(.headline)
                    Spacer()
                    Text("Elapsed \(formatDuration(runner.elapsedSeconds))")
                        .font(.caption.monospacedDigit().bold())
                        .foregroundStyle(.teal)
                }

                // Phase Stepper Pills
                HStack(spacing: 8) {
                    phasePill("1. Browsers", active: runner.currentPhase == "browser")
                    phasePill("2. File Hashes", active: runner.currentPhase == "hash")
                    phasePill("3. Host & Startup", active: runner.currentPhase == "host")
                    if runner.liveRecordsChecked > 0 {
                        Spacer()
                        Text("\(runner.liveRecordsChecked.formatted()) records checked")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                Text(runner.currentActivity)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(16)
        .background(Color.teal.opacity(0.1), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.teal.opacity(0.3), lineWidth: 1))
    }

    private func phasePill(_ label: String, active: Bool) -> some View {
        Text(label)
            .font(.caption2.bold())
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(active ? Color.teal : Color.primary.opacity(0.08), in: Capsule())
            .foregroundStyle(active ? .white : .secondary)
    }

    private var targetedSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("Selected Files, Folders, or Drives")
                    .font(.headline)
                Spacer()
                Button("Add Files / Folders...") {
                    pickFiles(allowDirs: true, multiple: true) { urls in
                        for u in urls where !config.targets.contains(u.path) {
                            config.targets.append(u.path)
                        }
                    }
                }
                .buttonStyle(.bordered)
            }
            if config.targets.isEmpty {
                Text("No targets selected yet. Add a USB drive, Downloads folder, attachment, or browser profile.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            } else {
                ForEach(config.targets, id: \.self) { t in
                    HStack {
                        Image(systemName: "folder.fill").foregroundStyle(.teal)
                        Text(t).font(.caption.monospaced()).lineLimit(1)
                        Spacer()
                        Button {
                            config.targets.removeAll { $0 == t }
                        } label: {
                            Image(systemName: "trash").foregroundStyle(.red)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(6)
                    .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 6))
                }
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private var phoneSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Phone Evidence Source")
                .font(.headline)

            Picker("Input Format", selection: $config.phoneInputKind) {
                ForEach(PhoneInputKind.allCases) { kind in
                    Text(kind.rawValue).tag(kind)
                }
            }
            .pickerStyle(.segmented)

            HStack {
                TextField("Path to iPhone backup folder, AndroidQF folder, or sysdiagnose", text: $config.phonePath)
                    .textFieldStyle(.roundedBorder)
                Button("Browse...") {
                    let allowFiles = (config.phoneInputKind == .iosSysdiagnose)
                    pickFiles(allowDirs: true, allowFiles: allowFiles, multiple: false) { urls in
                        if let first = urls.first {
                            config.phonePath = first.path
                        }
                    }
                }
                .buttonStyle(.bordered)
            }

            if config.phoneInputKind == .autoBackup {
                Toggle("Backup is password-protected (encrypted)", isOn: $config.encryptedBackup)
                if config.encryptedBackup {
                    SecureField("Enter backup password (passed privately via stdin, never logged)", text: $config.backupPassword)
                        .textFieldStyle(.roundedBorder)
                }
            }

            Divider()

            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Collect Directly from an Android Phone via USB (AndroidQF)")
                        .font(.subheadline.weight(.medium))
                    Text("Opens a guided Terminal session with owner consent to download & run the official verified AndroidQF collector.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button("Guided Android USB Collect") {
                    let dest = NSHomeDirectory() + "/Desktop/zero-breach-android-collection"
                    runner.launchGuidedAndroidCollection(destinationFolder: dest)
                }
                .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func pickFiles(allowDirs: Bool, allowFiles: Bool = true, multiple: Bool, onPick: ([URL]) -> Void) {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = allowDirs
        panel.canChooseFiles = allowFiles
        panel.allowsMultipleSelection = multiple
        if panel.runModal() == .OK {
            onPick(panel.urls)
        }
    }

    private func formatDuration(_ secs: Int) -> String {
        let m = secs / 60
        let s = secs % 60
        return String(format: "%02d:%02d", m, s)
    }

    private func exitBadgeColor(_ code: Int32) -> Color {
        switch code {
        case 0: return .green
        case 2: return .red
        case 3: return .orange
        default: return .secondary
        }
    }
}
