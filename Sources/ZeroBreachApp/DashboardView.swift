import SwiftUI

struct DashboardView: View {
    @EnvironmentObject var runner: ToolkitRunner
    @EnvironmentObject var defense: DefenseEngine
    @Binding var selection: SidebarItem
    @Binding var scanConfig: ScanConfiguration

    @State private var ringProgress: CGFloat = 0

    var protectedCount: Int {
        defense.postureItems.filter { $0.status == .good }.count
    }

    var totalPosture: Int {
        max(defense.postureItems.count, 1)
    }

    var defenseRatio: CGFloat {
        CGFloat(protectedCount) / CGFloat(totalPosture)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                // Hero Header with Animated Defense Score Ring
                HStack(alignment: .center, spacing: 18) {
                    ZStack {
                        Circle()
                            .stroke(Color.primary.opacity(0.1), lineWidth: 7)
                            .frame(width: 66, height: 66)
                        Circle()
                            .trim(from: 0, to: ringProgress)
                            .stroke(
                                LinearGradient(colors: [.teal, .blue], startPoint: .topLeading, endPoint: .bottomTrailing),
                                style: StrokeStyle(lineWidth: 7, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .frame(width: 66, height: 66)
                            .animation(.spring(response: 0.9, dampingFraction: 0.8), value: ringProgress)
                        Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                            .font(.system(size: 26, weight: .semibold))
                            .foregroundStyle(.teal)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        Text("Zero Breach")
                            .font(.system(size: 26, weight: .bold))
                        Text("Simple, read-only mercenary spyware check & macOS exploit defense")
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
                    .tint(.teal)
                    .disabled(defense.isUpdatingFeeds || defense.isUpdatingKEV)
                }
                .padding(20)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))

                // Clear 4-Step Getting Started Guide
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Label("How to Check Your Device (4 Simple Steps)", systemImage: "checklist")
                            .font(.headline)
                        Spacer()
                        let doneSteps = (defense.totalCachedIndicators > 0 ? 1 : 0)
                            + (defense.hasFullDiskAccess ? 1 : 0)
                            + (!runner.savedReports.isEmpty ? 2 : 0)
                        Text("\(doneSteps) of 4 complete")
                            .font(.caption.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Color.teal.opacity(0.16), in: Capsule())
                            .foregroundStyle(.teal)
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        stepRow(
                            number: 1,
                            title: "Update Threat Lists",
                            detail: defense.totalCachedIndicators > 0
                                ? "\(defense.totalCachedIndicators.formatted()) indicators ready offline."
                                : "Download Amnesty, Citizen Lab & MVT spyware lists.",
                            done: defense.totalCachedIndicators > 0,
                            buttonTitle: defense.totalCachedIndicators > 0 ? "Refresh" : "Update Now"
                        ) {
                            Task { await defense.refreshAllThreatIntel(useLatest: false) }
                        }

                        stepRow(
                            number: 2,
                            title: "Allow Safari Access (Optional)",
                            detail: defense.hasFullDiskAccess
                                ? "Full Disk Access granted — Safari can be checked."
                                : "Grant Full Disk Access so macOS lets this app read Safari.",
                            done: defense.hasFullDiskAccess,
                            buttonTitle: defense.hasFullDiskAccess ? "Verified" : "Open Settings"
                        ) {
                            defense.openSystemSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
                        }

                        stepRow(
                            number: 3,
                            title: "Close Browsers & Run Scan",
                            detail: "Close Chrome, Brave & Safari so files aren't locked, then run a check.",
                            done: !runner.savedReports.isEmpty,
                            buttonTitle: "Start Scan"
                        ) {
                            scanConfig.mode = .quick
                            selection = .scan
                        }

                        stepRow(
                            number: 4,
                            title: "Review & Export Report",
                            detail: runner.savedReports.isEmpty
                                ? "View plain-English results and export a clean HTML or Safe Share report."
                                : "Latest scan ready to view or export as HTML / Safe Share JSON.",
                            done: !runner.savedReports.isEmpty,
                            buttonTitle: "View Report"
                        ) {
                            selection = .reports
                        }
                    }
                }
                .padding(16)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 16))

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

                    statusCard(
                        title: "Mac Defenses",
                        value: "\(protectedCount) / \(totalPosture)",
                        subtitle: defense.kevItems.isEmpty ? "Offline posture audited" : "\(defense.kevItems.count) active Apple/browser KEVs tracked",
                        icon: "lock.shield.fill",
                        color: protectedCount == totalPosture ? .green : .yellow
                    ) {
                        selection = .defense
                    }

                    let latest = runner.savedReports.first
                    statusCard(
                        title: "Latest Scan",
                        value: latest.map { $0.hitsTotal == 0 ? "0 Matches" : "\($0.hitsTotal) Match(es)" } ?? "No Scans Yet",
                        subtitle: latest.map { "\($0.scanType.capitalized) · \($0.date.formatted(date: .abbreviated, time: .shortened))" } ?? "Start your first scan above",
                        icon: latest?.hitsTotal ?? 0 > 0 ? "exclamationmark.triangle.fill" : "checkmark.shield.fill",
                        color: (latest?.hitsTotal ?? 0) > 0 ? .red : .blue
                    ) {
                        selection = .reports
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
        .onAppear {
            ringProgress = defenseRatio
        }
        .onChange(of: protectedCount) { _, _ in
            ringProgress = defenseRatio
        }
    }

    private func stepRow(number: Int, title: String, detail: String, done: Bool, buttonTitle: String, action: @escaping () -> Void) -> some View {
        HStack(alignment: .top, spacing: 12) {
            ZStack {
                Circle()
                    .fill(done ? Color.green.opacity(0.2) : Color.teal.opacity(0.18))
                    .frame(width: 28, height: 28)
                if done {
                    Image(systemName: "checkmark")
                        .font(.caption.bold())
                        .foregroundStyle(.green)
                } else {
                    Text("\(number)")
                        .font(.caption.bold())
                        .foregroundStyle(.teal)
                }
            }
            .animation(.spring(response: 0.4, dampingFraction: 0.7), value: done)

            VStack(alignment: .leading, spacing: 4) {
                Text(title)
                    .font(.subheadline.bold())
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(buttonTitle, action: action)
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                    .padding(.top, 4)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.background.opacity(0.55), in: RoundedRectangle(cornerRadius: 10))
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
}
