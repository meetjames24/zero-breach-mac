import SwiftUI
import AppKit

struct ScanView: View {
    @EnvironmentObject var runner: ToolkitRunner
    @Binding var config: ScanConfiguration
    @Binding var selection: SidebarItem

    @State private var showAdvanced = false
    @State private var showPreviewSheet = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                // Header
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Run Spyware Triage Scan")
                            .font(.title2.bold())
                        Text("All checks are strictly read-only and offline. Close web browsers before scanning to avoid locked databases.")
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

                // Mode Picker Grid
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(ScanMode.allCases) { mode in
                        Button {
                            config.mode = mode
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
                                    .foregroundStyle(config.mode == mode ? .white.opacity(0.85) : .secondary)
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
                } else if config.mode == .phone {
                    phoneSection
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

                        ProgressView()
                            .controlSize(.small)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(runner.currentActivity)
                                .font(.subheadline.weight(.medium))
                                .lineLimit(1)
                            Text("Elapsed: \(formatDuration(runner.elapsedSeconds))")
                                .font(.caption.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    } else {
                        Button {
                            runner.startScan(config: config)
                        } label: {
                            Label("Start \(config.mode.rawValue)", systemImage: "play.fill")
                                .font(.headline)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.teal)
                        .disabled(!runner.toolkitAvailable)

                        if runner.lastExitCode != nil, runner.currentReport != nil {
                            Button {
                                selection = .reports
                            } label: {
                                Label("Open Findings & Report", systemImage: "doc.text.magnifyingglass")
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

                // Live Console Output
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Label("Live Scanner Output", systemImage: "terminal.fill")
                            .font(.subheadline.bold())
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

                    ScrollViewReader { proxy in
                        ScrollView {
                            Text(runner.liveLog.isEmpty ? "Scanner output will appear here once started..." : runner.liveLog)
                                .font(.system(size: 11.5, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                                .padding(12)
                                .id("logBottom")
                        }
                        .frame(minHeight: 220, maxHeight: 340)
                        .background(Color.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
                        .foregroundStyle(Color.green.opacity(0.92))
                        .onChange(of: runner.liveLog) { _, _ in
                            proxy.scrollTo("logBottom", anchor: .bottom)
                        }
                    }
                }
            }
            .padding(24)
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
