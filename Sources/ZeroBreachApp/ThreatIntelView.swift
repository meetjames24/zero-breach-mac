import SwiftUI
import AppKit

struct ThreatIntelView: View {
    @EnvironmentObject var runner: ToolkitRunner
    @EnvironmentObject var defense: DefenseEngine

    @State var activeTab: Int
    @State private var kevSearch = ""

    init(initialTab: Int = 0) {
        _activeTab = State(initialValue: initialTab)
    }

    var filteredKEV: [CISAKEVItem] {
        if kevSearch.trimmingCharacters(in: .whitespaces).isEmpty {
            return defense.kevItems
        }
        let q = kevSearch.lowercased()
        return defense.kevItems.filter {
            $0.cveID.lowercased().contains(q) ||
            $0.vendorProject.lowercased().contains(q) ||
            $0.product.lowercased().contains(q) ||
            $0.vulnerabilityName.lowercased().contains(q) ||
            $0.shortDescription.lowercased().contains(q)
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Top Controls
            HStack(spacing: 16) {
                Picker("", selection: $activeTab) {
                    Text("Indicator Feeds (\(defense.feedEntries.count))").tag(0)
                    Text("Active Exploits / KEV (\(defense.kevItems.count))").tag(1)
                    Text("Toolkit Self-Update").tag(2)
                }
                .pickerStyle(.segmented)
                .frame(maxWidth: 520)

                Spacer()

                Picker("Auto-Update:", selection: $defense.autoUpdateInterval) {
                    ForEach(AutoUpdateInterval.allCases) { interval in
                        Text(interval.rawValue).tag(interval)
                    }
                }
                .frame(width: 220)
            }
            .padding(16)

            Divider()

            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    if activeTab == 0 {
                        feedsTab
                    } else if activeTab == 1 {
                        kevTab
                    } else {
                        toolkitSelfUpdateTab
                    }
                }
                .padding(22)
            }
        }
        .navigationTitle("Threat Intel & Updates")
    }

    // MARK: - Tab 1: Threat Indicator Feeds

    private var feedsTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Spyware Indicator Feeds (Amnesty, Citizen Lab, MVT, ECHAP)")
                        .font(.title3.bold())
                    Text("\(defense.totalCachedIndicators.formatted()) indicators from \(defense.feedEntries.count) lists, saved on this Mac. Scans use them offline.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    Task { await defense.updateThreatFeeds() }
                } label: {
                    Label("Update Now", systemImage: "arrow.down.circle.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(.teal)
                .disabled(defense.isUpdatingFeeds)
            }

            VStack(alignment: .leading, spacing: 4) {
                Toggle("Use the newest lists", isOn: $defense.useNewestLists)
                    .toggleStyle(.switch)
                    .disabled(defense.isUpdatingFeeds || runner.isScanning)
                Text(defense.useNewestLists
                     ? "New spyware clues arrive as soon as Amnesty, Citizen Lab and others publish them. These lists haven't been reviewed for this version, so a false alarm is slightly more likely."
                     : "Uses only lists reviewed for this version. New spyware clues arrive when you install a new version of Zero Breach.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if defense.isUpdatingFeeds {
                HStack(spacing: 10) {
                    ProgressView().controlSize(.small)
                    Text("Downloading and checking spyware lists. Scans can start when this finishes.")
                        .font(.subheadline)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
            }

            if !defense.feedUpdateLog.isEmpty {
                Text(defense.feedUpdateLog)
                    .font(.system(size: 11, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(.green)
            }

            // Feeds Table
            VStack(alignment: .leading, spacing: 8) {
                Text("Cached Indicator Sources")
                    .font(.headline)

                if defense.feedEntries.isEmpty {
                    Text("No downloaded feeds found yet. Click 'Update Now' to download 13,000+ spyware indicators.")
                        .foregroundStyle(.secondary)
                        .padding(12)
                } else {
                    ForEach(defense.feedEntries) { feed in
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(feed.id)
                                    .font(.subheadline.monospaced().weight(.medium))
                                if !feed.sha256.isEmpty {
                                    Text("SHA-256: \(feed.sha256.prefix(16))…")
                                        .font(.caption2.monospaced())
                                        .foregroundStyle(.tertiary)
                                }
                            }
                            Spacer()
                            if feed.count > 0 {
                                Text("\(feed.count.formatted()) IOCs")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.teal.opacity(0.15), in: Capsule())
                                    .foregroundStyle(.teal)
                            }
                        }
                        .padding(12)
                        .glassCard(accent: .teal, cornerRadius: 10, interactive: true)
                    }
                }
            }
        }
    }

    // MARK: - Tab 2: Active Exploits (CISA KEV)

    private var kevTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Active Real-World Exploits Targeting Apple & Browsers")
                        .font(.title3.bold())
                    Text("Powered by the official CISA Known Exploited Vulnerabilities (KEV) Catalog — tracks actively exploited zero-days & security holes so you know what to patch immediately.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    Task { await defense.fetchCISAKEV() }
                } label: {
                    if defense.isUpdatingKEV {
                        ProgressView().controlSize(.small)
                    } else {
                        Label("Refresh KEV Feed", systemImage: "arrow.clockwise")
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.orange)
                .disabled(defense.isUpdatingKEV)
            }

            if let err = defense.kevError {
                Label(err, systemImage: "exclamationmark.triangle.fill")
                    .foregroundStyle(.red)
                    .font(.caption)
            }

            HStack {
                TextField("Filter by CVE, macOS, iOS, WebKit, Safari, Chrome, Firefox...", text: $kevSearch)
                    .textFieldStyle(.roundedBorder)
                if let updated = defense.kevLastUpdated {
                    Text("Updated \(updated.formatted(date: .abbreviated, time: .shortened))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            if filteredKEV.isEmpty {
                VStack(spacing: 10) {
                    Image(systemName: "flame")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text(defense.kevItems.isEmpty
                         ? "Click 'Refresh KEV Feed' to download the latest actively exploited Apple & browser vulnerabilities."
                         : "No vulnerabilities match '\(kevSearch)'.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity)
                .padding(32)
            } else {
                ForEach(filteredKEV.prefix(60)) { item in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(item.cveID)
                                .font(.subheadline.monospaced().bold())
                                .foregroundStyle(.red)
                                .textSelection(.enabled)
                            Text("\(item.vendorProject) · \(item.product)")
                                .font(.caption.bold())
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(.quaternary, in: Capsule())
                            Spacer()
                            Text("Added: \(item.dateAdded)")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Text(item.vulnerabilityName)
                            .font(.subheadline.weight(.semibold))
                        Text(item.shortDescription)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        HStack(alignment: .top, spacing: 6) {
                            Image(systemName: "checkmark.shield.fill")
                                .foregroundStyle(.green)
                                .font(.caption)
                            Text("Defense Action: \(item.requiredAction)")
                                .font(.caption.weight(.medium))
                        }
                        .padding(.top, 2)
                    }
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .glassCard(accent: .orange, cornerRadius: 12, interactive: true)
                }
            }
        }
    }

    // MARK: - Tab 3: Toolkit Engine Self-Update

    private var toolkitSelfUpdateTab: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Zero Breach Toolkit Self-Updater")
                        .font(.title3.bold())
                    Text("Checks upstream interplains/Zero-Breach-Toolkit for new spyware detection modules, curated mercenary rules, and bug fixes.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button {
                    Task { await defense.checkToolkitSelfUpdate() }
                } label: {
                    Label("Check for Updates", systemImage: "magnifyingglass")
                }
                .buttonStyle(.bordered)
                .disabled(defense.isCheckingToolkitUpdate)

                if defense.toolkitUpdate.updateAvailable {
                    Button {
                        Task { await defense.applyToolkitSelfUpdate() }
                    } label: {
                        Label("Install Update (\(defense.toolkitUpdate.commitsBehind))", systemImage: "arrow.down.to.line")
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .disabled(defense.isApplyingToolkitUpdate)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Toolkit Version:").foregroundStyle(.secondary)
                    Text("v\(runner.toolkitVersion) (\(defense.toolkitUpdate.currentCommit.isEmpty ? "local" : defense.toolkitUpdate.currentCommit))")
                        .font(.body.monospaced())
                }
                HStack {
                    Text("Status:").foregroundStyle(.secondary)
                    Text(defense.toolkitUpdate.statusMessage)
                        .fontWeight(.medium)
                }
                HStack {
                    Text("Local Path:").foregroundStyle(.secondary)
                    Text(runner.toolkitPath)
                        .font(.caption.monospaced())
                        .lineLimit(1)
                    Spacer()
                    Button("Change Folder...") {
                        let panel = NSOpenPanel()
                        panel.canChooseDirectories = true
                        panel.canChooseFiles = false
                        if panel.runModal() == .OK, let u = panel.url {
                            runner.setToolkitPath(u.path)
                        }
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(16)
            .glassCard(accent: .teal, cornerRadius: 14)

            if !defense.toolkitUpdateLog.isEmpty {
                Text(defense.toolkitUpdateLog)
                    .font(.system(size: 11.5, design: .monospaced))
                    .textSelection(.enabled)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color.black.opacity(0.8), in: RoundedRectangle(cornerRadius: 10))
                    .foregroundStyle(.green)
            }
        }
    }
}
