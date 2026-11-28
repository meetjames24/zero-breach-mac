import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var runner: ToolkitRunner
    @EnvironmentObject var defense: DefenseEngine
    @Binding var selection: SidebarItem
    @Binding var scanConfig: ScanConfiguration

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Hero Header
                HStack(alignment: .center, spacing: 16) {
                    ZStack {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(LinearGradient(colors: [.blue.opacity(0.85), .teal.opacity(0.85)], startPoint: .topLeading, endPoint: .bottomTrailing))
                            .frame(width: 60, height: 60)
                        Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(.white)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Zero Breach")
                            .font(.system(size: 26, weight: .bold))
                        Text("Local, read-only mercenary spyware triage & macOS exploit defense")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                        HStack(spacing: 12) {
                            Label("Offline Scans", systemImage: "wifi.slash")
                            Label("Read-Only Evidence", systemImage: "lock.doc")
                            Label(defense.macOSVersionString.isEmpty ? "macOS" : defense.macOSVersionString, systemImage: "apple.logo")
                        }
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .padding(.top, 2)
                    }

                    Spacer()

                    Button {
                        Task { await defense.refreshAllThreatIntel(useLatest: false) }
                    } label: {
                        if defense.isUpdatingFeeds || defense.isUpdatingKEV {
                            HStack(spacing: 6) {
                                ProgressView().controlSize(.small)
                                Text("Updating...")
                            }
                        } else {
                            Label("Update All Intel", systemImage: "arrow.triangle.2.circlepath")
                        }
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(defense.isUpdatingFeeds || defense.isUpdatingKEV)
                }
                .padding(20)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))

                // Full Disk Access Callout
                if !defense.hasFullDiskAccess {
                    HStack(spacing: 14) {
                        Image(systemName: "exclamationmark.shield.fill")
                            .font(.title2)
                            .foregroundStyle(.orange)
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Full Disk Access Recommended for Complete Scans")
                                .font(.headline)
                            Text("Without Full Disk Access, macOS hides Safari history, tabs, cookies, and protected records from spyware checks.")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button("Open Settings") {
                            defense.openSystemSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
                        }
                        .buttonStyle(.bordered)
                        Button("Re-check") {
                            Task { await defense.auditMacPosture() }
                        }
                        .buttonStyle(.borderless)
                    }
                    .padding(14)
                    .background(Color.orange.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
                    .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.orange.opacity(0.35), lineWidth: 1))
                }

                // KPI Cards
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 14) {
                    statusCard(
                        title: "Threat Indicators",
                        value: defense.totalCachedIndicators > 0 ? "\(defense.totalCachedIndicators.formatted())" : "Built-in Only",
                        subtitle: defense.lastFeedUpdate.map { "Updated \($0.formatted(.relative(presentation: .named)))" } ?? "Run update to download 29 feeds",
                        icon: "antenna.radiowaves.left.and.right",
                        color: defense.totalCachedIndicators > 0 ? .teal : .orange
                    ) {
                        selection = .updates
                    }

                    let protectedCount = defense.postureItems.filter { $0.status == .good }.count
                    statusCard(
                        title: "Mac Defenses",
                        value: "\(protectedCount) / \(max(defense.postureItems.count, 1))",
                        subtitle: defense.kevItems.isEmpty ? "Offline posture audited" : "\(defense.kevItems.count) active Apple/browser KEVs tracked",
                        icon: "lock.shield.fill",
                        color: protectedCount == defense.postureItems.count ? .green : .yellow
                    ) {
                        selection = .defense
                    }

                    let latest = runner.savedReports.first
                    statusCard(
                        title: "Latest Scan",
                        value: latest.map { $0.hitsTotal == 0 ? "0 Matches" : "\($0.hitsTotal) Match(es)" } ?? "No Scans Yet",
                        subtitle: latest.map { "\($0.scanType.capitalized) · \($0.date.formatted(date: .abbreviated, time: .shortened))" } ?? "Start your first scan below",
                        icon: latest?.hitsTotal ?? 0 > 0 ? "exclamationmark.triangle.fill" : "checkmark.shield.fill",
                        color: (latest?.hitsTotal ?? 0) > 0 ? .red : .blue
                    ) {
                        selection = .reports
                    }
                }

                // Quick Launch Scans
                VStack(alignment: .leading, spacing: 12) {
                    Text("Start a Check")
                        .font(.title3.bold())

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        quickScanButton(mode: .quick, badge: "Fastest")
                        quickScanButton(mode: .standard, badge: "Recommended")
                        quickScanButton(mode: .full, badge: "Deepest")
                        quickScanButton(mode: .phone, badge: "iPhone / Android")
                    }
                }

                // Active Exploits Preview (if loaded)
                if !defense.kevItems.isEmpty {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Label("Recent Actively Exploited Apple & Browser Vulnerabilities (CISA KEV)", systemImage: "flame.fill")
                                .font(.headline)
                                .foregroundStyle(.orange)
                            Spacer()
                            Button("View All \(defense.kevItems.count) →") {
                                selection = .updates
                            }
                            .buttonStyle(.link)
                        }

                        ForEach(defense.kevItems.prefix(3)) { kev in
                            HStack(alignment: .top, spacing: 12) {
                                Text(kev.cveID)
                                    .font(.caption.monospaced().bold())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Color.red.opacity(0.15), in: RoundedRectangle(cornerRadius: 6))
                                    .foregroundStyle(.red)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(kev.vendorProject) \(kev.product) — \(kev.vulnerabilityName)")
                                        .font(.subheadline.weight(.medium))
                                    Text(kev.requiredAction)
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                        .lineLimit(2)
                                }
                                Spacer()
                                Text(kev.dateAdded)
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(10)
                            .background(.background.opacity(0.6), in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    .padding(16)
                    .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(24)
        }
        .navigationTitle("Dashboard")
    }

    private func statusCard(title: String, value: String, subtitle: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Image(systemName: icon)
                        .foregroundStyle(color)
                        .font(.title3)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                Text(value)
                    .font(.title2.bold())
                    .foregroundStyle(.primary)
                Text(title)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                Text(subtitle)
                    .font(.caption2)
                    .foregroundStyle(.tertiary)
                    .lineLimit(1)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
        }
        .buttonStyle(.plain)
    }

    private func quickScanButton(mode: ScanMode, badge: String) -> some View {
        Button {
            scanConfig.mode = mode
            selection = .scan
        } label: {
            HStack(spacing: 14) {
                Image(systemName: mode.icon)
                    .font(.title2)
                    .foregroundStyle(.teal)
                    .frame(width: 34)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(mode.rawValue)
                            .font(.headline)
                            .foregroundStyle(.primary)
                        Text(badge)
                            .font(.caption2.weight(.semibold))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.teal.opacity(0.15), in: Capsule())
                            .foregroundStyle(.teal)
                    }
                    Text(mode.subtitle)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "arrow.right.circle.fill")
                    .foregroundStyle(.secondary)
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
