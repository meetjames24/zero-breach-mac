import SwiftUI
import AppKit

// MARK: - Mac Defense & Hardening View

struct MacDefenseView: View {
    @EnvironmentObject var defense: DefenseEngine

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                HStack {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Mac Security Posture & Exploit Hardening")
                            .font(.title2.bold())
                        Text("Local read-only audit of your Mac's built-in defenses against spyware and zero-click exploits.")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button {
                        Task { await defense.auditMacPosture() }
                    } label: {
                        Label("Re-Audit Mac", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .disabled(defense.isAuditingPosture)
                }

                // Posture Checklist
                VStack(spacing: 10) {
                    ForEach(defense.postureItems) { item in
                        HStack(alignment: .top, spacing: 14) {
                            Image(systemName: icon(for: item.status))
                                .font(.title2)
                                .foregroundStyle(color(for: item.status))
                                .frame(width: 28)

                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Text(item.title)
                                        .font(.headline)
                                    Text(item.status.rawValue)
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 7)
                                        .padding(.vertical, 2)
                                        .background(color(for: item.status).opacity(0.16), in: Capsule())
                                        .foregroundStyle(color(for: item.status))
                                }
                                Text(item.detail)
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                                Text(item.recommendation)
                                    .font(.caption)
                                    .foregroundStyle(.tertiary)
                            }
                            Spacer()
                            if let settingsURL = item.settingsURL {
                                Button("Open Settings") {
                                    defense.openSystemSettings(settingsURL)
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                        .padding(14)
                        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                    }
                }

                // macOS Software Update Checker
                VStack(alignment: .leading, spacing: 10) {
                    HStack {
                        Label("macOS Security Updates", systemImage: "gear.badge.checkmark")
                            .font(.headline)
                        Spacer()
                        Button {
                            Task { await defense.checkPendingMacOSUpdates() }
                        } label: {
                            if defense.isCheckingSoftwareUpdates {
                                ProgressView().controlSize(.small)
                            } else {
                                Text("Check Apple Software Update")
                            }
                        }
                        .buttonStyle(.bordered)
                        .disabled(defense.isCheckingSoftwareUpdates)

                        Button("Open Software Update") {
                            defense.openSystemSettings("x-apple.systempreferences:com.apple.Software-Update-Settings.extension")
                        }
                        .buttonStyle(.bordered)
                    }

                    Text(defense.pendingSecurityUpdates)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.secondary)
                        .textSelection(.enabled)
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))

                // Browser Ad-Blocking Test (from Zero Breach menu)
                HStack(spacing: 14) {
                    Image(systemName: "hand.raised.shield.fill")
                        .font(.title2)
                        .foregroundStyle(.blue)
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Browser Ad-Blocking & Malvertising Test")
                            .font(.headline)
                        Text("Commercial spyware like Candiru & AdFection can be delivered through malicious ad networks. Open archivegenocide's browser test page in your own browser to verify ad blocking.")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Open Browser Test") {
                        if let url = URL(string: "https://archivegenocide.com/scan/") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                    .buttonStyle(.bordered)
                }
                .padding(14)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
            .padding(24)
        }
        .navigationTitle("Mac Defense")
    }

    private func icon(for status: PostureStatus) -> String {
        switch status {
        case .good: return "checkmark.shield.fill"
        case .warning: return "exclamationmark.shield.fill"
        case .critical: return "xmark.shield.fill"
        case .unknown: return "questionmark.circle.fill"
        }
    }

    private func color(for status: PostureStatus) -> Color {
        switch status {
        case .good: return .green
        case .warning: return .orange
        case .critical: return .red
        case .unknown: return .secondary
        }
    }
}

// MARK: - Guides & Emergency Help View

struct HelpGuidesView: View {
    @EnvironmentObject var runner: ToolkitRunner
    @State private var selectedTab = 0

    var body: some View {
        VStack(spacing: 0) {
            Picker("", selection: $selectedTab) {
                Text("Emergency Helplines").tag(0)
                Text("iPhone Guide").tag(1)
                Text("Android Guide").tag(2)
                Text("Toolkit Contract (--describe)").tag(3)
            }
            .pickerStyle(.segmented)
            .padding(16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if selectedTab == 0 {
                        helplinesView
                    } else if selectedTab == 1 {
                        guideTextView(title: "How to Prepare an iPhone Backup", text: runner.iosGuideText)
                    } else if selectedTab == 2 {
                        guideTextView(title: "How to Prepare an Android Phone (AndroidQF)", text: runner.androidGuideText)
                    } else {
                        guideTextView(title: "Zero Breach Toolkit Contract & Capabilities (--describe)", text: runner.describeOutput)
                    }
                }
                .padding(22)
            }
        }
        .navigationTitle("Guides & Help")
        .task {
            await runner.loadPhoneGuides()
            await runner.loadDescribe()
        }
    }

    private var helplinesView: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 8) {
                Label("If you think you are being targeted right now, get expert help first.", systemImage: "lifepreserver.fill")
                    .font(.title3.bold())
                    .foregroundStyle(.pink)
                Text("You do not need to finish running this tool before asking for help. Preserve your device and any reports — do not delete, move, or visit any matched indicator.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.pink.opacity(0.1), in: RoundedRectangle(cornerRadius: 12))

            helplineCard(
                name: "Access Now Digital Security Helpline",
                desc: "Free, 24/7 rapid-response digital security support in many languages for journalists, activists, human-rights defenders, and civil society.",
                url: "https://www.accessnow.org/help/"
            )

            helplineCard(
                name: "Amnesty International Security Lab",
                desc: "Forensic spyware investigation and technical support for high-risk civil society members.",
                url: "https://securitylab.amnesty.org/get-help/"
            )

            helplineCard(
                name: "The Citizen Lab",
                desc: "Interdisciplinary research on targeted mercenary spyware, Pegasus, Candiru, and Paragon Graphite.",
                url: "https://citizenlab.ca/"
            )

            helplineCard(
                name: "Coalition Against Stalkerware",
                desc: "Safety guidance and local support services if a consumer phone-monitoring app is suspected.",
                url: "https://stopstalkerware.org/"
            )
        }
    }

    private func helplineCard(name: String, desc: String, url: String) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(name).font(.headline)
                Text(desc).font(.subheadline).foregroundStyle(.secondary)
                Text(url).font(.caption.monospaced()).foregroundStyle(.blue)
            }
            Spacer()
            if let u = URL(string: url) {
                Link("Visit Site", destination: u)
                    .buttonStyle(.bordered)
            }
        }
        .padding(14)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    private func guideTextView(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.title3.bold())
            if text.isEmpty {
                ProgressView("Loading from Zero Breach Toolkit...")
            } else {
                Text(text)
                    .font(.system(size: 12.5, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
            }
        }
    }
}
