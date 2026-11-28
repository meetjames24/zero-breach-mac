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

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                // Clean, Calm Hero Card
                HStack(spacing: 20) {
                    ZStack {
                        Circle()
                            .stroke(Color.primary.opacity(0.08), lineWidth: 8)
                            .frame(width: 72, height: 72)
                        Circle()
                            .trim(from: 0, to: ringProgress)
                            .stroke(
                                LinearGradient(colors: [.teal, .blue], startPoint: .topLeading, endPoint: .bottomTrailing),
                                style: StrokeStyle(lineWidth: 8, lineCap: .round)
                            )
                            .rotationEffect(.degrees(-90))
                            .frame(width: 72, height: 72)
                            .animation(.spring(response: 0.9, dampingFraction: 0.8), value: ringProgress)
                        Image(systemName: "shield.lefthalf.filled.badge.checkmark")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundStyle(.teal)
                    }

                    VStack(alignment: .leading, spacing: 5) {
                        Text("Zero Breach")
                            .font(.system(size: 28, weight: .bold))
                        Text("Check your Mac or phone for known spyware — privately and offline.")
                            .font(.body)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button {
                        scanConfig.mode = .quick
                        withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                            selection = .scan
                        }
                    } label: {
                        Label("Start a Check", systemImage: "play.fill")
                            .font(.headline)
                            .padding(.horizontal, 14)
                            .padding(.vertical, 6)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.teal)
                }
                .padding(24)
                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 18))

                // Super Simple 3-Step Vertical Checklist
                VStack(alignment: .leading, spacing: 14) {
                    Text("3 Easy Steps")
                        .font(.title3.bold())

                    simpleStepCard(
                        step: 1,
                        title: "Keep Spyware & Exploit Lists Up to Date",
                        subtitle: defense.totalCachedIndicators > 0
                            ? "\(defense.totalCachedIndicators.formatted()) spyware indicators & \(defense.kevItems.count) active Apple/browser exploits loaded."
                            : "Download the latest spyware lists before scanning offline.",
                        isDone: defense.totalCachedIndicators > 0,
                        actionTitle: defense.isUpdatingFeeds ? "Updating..." : (defense.totalCachedIndicators > 0 ? "Check for Updates" : "Update Now"),
                        disabled: defense.isUpdatingFeeds || defense.isUpdatingKEV
                    ) {
                        Task { await defense.refreshAllThreatIntel(useLatest: false) }
                    }

                    simpleStepCard(
                        step: 2,
                        title: "Run an Offline Check on Your Mac or Phone",
                        subtitle: defense.hasFullDiskAccess
                            ? "Safari access is enabled. Close your web browsers, then run a Quick or Standard check."
                            : "Optional: Grant Full Disk Access in System Settings so Safari can be checked too.",
                        isDone: !runner.savedReports.isEmpty,
                        actionTitle: "Choose a Check",
                        disabled: false
                    ) {
                        selection = .scan
                    }

                    simpleStepCard(
                        step: 3,
                        title: "Read Your Plain-English Report",
                        subtitle: runner.savedReports.first.map {
                            "Latest check: \($0.hitsTotal == 0 ? "0 matches found" : "\($0.hitsTotal) match(es) found") (\($0.date.formatted(date: .abbreviated, time: .shortened)))."
                        } ?? "View your formatted summary and export a printable HTML or privacy-safe report.",
                        isDone: !runner.savedReports.isEmpty,
                        actionTitle: "Open Reports",
                        disabled: runner.savedReports.isEmpty
                    ) {
                        selection = .reports
                    }
                }

                // Compact Status Strip
                HStack(spacing: 14) {
                    miniPill(
                        icon: "antenna.radiowaves.left.and.right",
                        color: .teal,
                        title: "\(defense.totalCachedIndicators.formatted()) Indicators",
                        subtitle: "29 verified lists"
                    ) { selection = .updates }

                    miniPill(
                        icon: "flame.fill",
                        color: .orange,
                        title: "\(defense.kevItems.count) Active Exploits",
                        subtitle: "Apple & browser CVEs"
                    ) { selection = .updates }

                    miniPill(
                        icon: "lock.shield.fill",
                        color: protectedCount == totalPosture ? .green : .yellow,
                        title: "\(protectedCount)/\(totalPosture) Mac Defenses",
                        subtitle: "SIP, Firewall, FileVault..."
                    ) { selection = .defense }
                }
            }
            .padding(28)
        }
        .navigationTitle("Home")
        .onAppear { ringProgress = CGFloat(protectedCount) / CGFloat(totalPosture) }
        .onChange(of: protectedCount) { _, _ in
            ringProgress = CGFloat(protectedCount) / CGFloat(totalPosture)
        }
    }

    private func simpleStepCard(
        step: Int,
        title: String,
        subtitle: String,
        isDone: Bool,
        actionTitle: String,
        disabled: Bool,
        action: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 16) {
            ZStack {
                Circle()
                    .fill(isDone ? Color.green.opacity(0.18) : Color.teal.opacity(0.16))
                    .frame(width: 36, height: 36)
                if isDone {
                    Image(systemName: "checkmark")
                        .font(.subheadline.bold())
                        .foregroundStyle(.green)
                } else {
                    Text("\(step)")
                        .font(.headline.bold())
                        .foregroundStyle(.teal)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.headline)
                Text(subtitle)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer()

            Button(actionTitle, action: action)
                .buttonStyle(.bordered)
                .disabled(disabled)
        }
        .padding(16)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 14))
    }

    private func miniPill(icon: String, color: Color, title: String, subtitle: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.title3)
                    .foregroundStyle(color)
                    .frame(width: 26)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.subheadline.bold()).foregroundStyle(.primary)
                    Text(subtitle).font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
            }
            .padding(14)
            .frame(maxWidth: .infinity)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
