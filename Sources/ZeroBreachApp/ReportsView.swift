import SwiftUI

struct ReportsView: View {
    @EnvironmentObject var runner: ToolkitRunner
    @EnvironmentObject var defense: DefenseEngine
    @State private var showRawText = false
    @State private var showAllGapDetails = false

    var body: some View {
        HSplitView {
            // Left: Scan History
            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text("Scan History")
                        .font(.headline)
                    Spacer()
                    Button {
                        runner.loadSavedReports()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                    .buttonStyle(.borderless)
                    .help("Refresh saved reports")
                }
                .padding(14)

                Divider()

                if runner.savedReports.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("No reports yet")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    ScrollView {
                        VStack(spacing: 8) {
                            ForEach(runner.savedReports) { record in
                                let isSelected = runner.currentReportRecord?.jsonURL == record.jsonURL
                                Button {
                                    withAnimation(.spring(response: 0.28, dampingFraction: 0.8)) {
                                        runner.loadReport(from: record.jsonURL, textURL: record.textURL, shareURL: record.shareURL)
                                    }
                                } label: {
                                    VStack(alignment: .leading, spacing: 4) {
                                        HStack {
                                            Circle()
                                                .fill(record.hitsTotal > 0 ? Color.red : (record.gapsCount > 0 ? Color.orange : Color.green))
                                                .frame(width: 8, height: 8)
                                            Text(record.hitsTotal > 0 ? "\(record.hitsTotal) Match(es)" : "No Matches")
                                                .font(.subheadline.bold())
                                                .foregroundStyle(.primary)
                                            Spacer()
                                            Text(record.scanType)
                                                .font(.caption2.bold())
                                                .padding(.horizontal, 6)
                                                .padding(.vertical, 2)
                                                .background(Color.white.opacity(0.1), in: Capsule())
                                        }
                                        Text(record.date.formatted(date: .abbreviated, time: .shortened))
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                        Text("\(record.indicatorCount.formatted()) IOCs · \(record.gapsCount) gap(s)")
                                            .font(.caption2)
                                            .foregroundStyle(.tertiary)
                                    }
                                    .padding(10)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .glassCard(
                                        accent: record.hitsTotal > 0 ? .red : .teal,
                                        cornerRadius: 10,
                                        interactive: true,
                                        isSelected: isSelected
                                    )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(10)
                    }
                }
            }
            .frame(minWidth: 230, idealWidth: 255, maxWidth: 300)

            // Right: Report Details
            if let report = runner.currentReport {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Top Export Toolbar
                        HStack(spacing: 10) {
                            Toggle("Raw Text", isOn: $showRawText)
                                .toggleStyle(.switch)

                            Spacer()

                            Button {
                                ReportFormatter.openHTMLInBrowser(report: report)
                            } label: {
                                Label("Print / Open HTML", systemImage: "safari")
                            }
                            .buttonStyle(.bordered)

                            Menu {
                                Button {
                                    let html = ReportFormatter.generateHTML(from: report)
                                    ReportFormatter.saveString(html, suggestedName: "zero-breach-report.html")
                                } label: {
                                    Label("Formatted HTML Report (.html)", systemImage: "doc.richtext")
                                }

                                Button {
                                    let md = ReportFormatter.generateMarkdown(from: report)
                                    ReportFormatter.saveString(md, suggestedName: "zero-breach-report.md")
                                } label: {
                                    Label("Formatted Markdown (.md)", systemImage: "doc.plaintext")
                                }

                                Divider()

                                if let rec = runner.currentReportRecord {
                                    if let shareURL = rec.shareURL {
                                        Button {
                                            runner.exportFile(sourceURL: shareURL, suggestedName: "zero-breach-safe-share.json")
                                        } label: {
                                            Label("Privacy-Safe Share Summary (.json)", systemImage: "hand.raised.shield")
                                        }
                                    }
                                    if let txtURL = rec.textURL {
                                        Button {
                                            runner.exportFile(sourceURL: txtURL, suggestedName: "zero-breach-report.txt")
                                        } label: {
                                            Label("Plain Text Report (.txt)", systemImage: "doc.text")
                                        }
                                    }
                                    Button {
                                        runner.exportFile(sourceURL: rec.jsonURL, suggestedName: "zero-breach-report.json")
                                    } label: {
                                        Label("Full Machine JSON (.json)", systemImage: "curlybraces")
                                    }
                                }
                            } label: {
                                Label("Export Report", systemImage: "square.and.arrow.up")
                            }
                            .menuStyle(.borderedButton)
                            .tint(.teal)
                        }

                        if showRawText, let txt = runner.currentTextReport {
                            Text(txt)
                                .font(.system(size: 12, design: .monospaced))
                                .textSelection(.enabled)
                                .padding(16)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .glassCard(accent: .teal, cornerRadius: 14)
                        } else {
                            structuredReportView(report)
                        }
                    }
                    .padding(24)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "shield.slash")
                        .font(.system(size: 42))
                        .foregroundStyle(.secondary)
                    Text("Select a scan report from the list or run a new check.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Reports")
    }

    @ViewBuilder
    private func structuredReportView(_ report: ToolkitReport) -> some View {
        let hits = allHits(from: report)
        let summary = ReportFormatter.plainEnglishSummary(for: report)
        let examined = ReportFormatter.totalRecordsExamined(in: report)
        let gaps = report.coverage?.notChecked ?? []
        let hasHits = (report.verdict?.hitsTotal ?? hits.count) > 0
        let bannerColor: Color = hasHits ? .red : ((report.exitCode ?? 3) == 0 ? .green : .orange)

        // 1. Plain-English Executive Verdict Banner
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 14) {
                ZStack {
                    Circle()
                        .fill(bannerColor.opacity(0.18))
                        .frame(width: 52, height: 52)
                    Image(systemName: hasHits ? "exclamationmark.octagon.fill" : ((report.exitCode ?? 3) == 0 ? "checkmark.shield.fill" : "exclamationmark.shield.fill"))
                        .font(.system(size: 26))
                        .foregroundStyle(bannerColor)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(summary.headline)
                        .font(.title3.bold())
                    Text(summary.explanation)
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer()
            }

            // 4-Metric Visual Summary Bar
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                metricBox(value: examined.formatted(), label: "Records Checked", color: .cyan)
                metricBox(value: (report.iocSet?.count ?? 0).formatted(), label: "Spyware Indicators", color: .teal)
                metricBox(value: "\(report.verdict?.hitsTotal ?? 0)", label: "Matches Found", color: hasHits ? .red : .green)
                metricBox(value: "\(gaps.count)", label: "Areas Skipped", color: gaps.count > 0 ? .orange : .green)
            }
        }
        .padding(18)
        .glassCard(accent: bannerColor, cornerRadius: 16, tintOpacity: 0.08)

        // 2. Crystal-Clear "What Was Found & Checked" Summary
        VStack(alignment: .leading, spacing: 12) {
            Label("Clear Breakdown: What Was Checked & Found", systemImage: "text.magnifyingglass")
                .font(.headline)

            // Spyware Matches Row
            findingSummaryRow(
                icon: hasHits ? "exclamationmark.triangle.fill" : "checkmark.circle.fill",
                color: hasHits ? .red : .green,
                title: hasHits ? "\(hits.count) Known Spyware Indicator Match(es)" : "0 Known Spyware Traces Found",
                detail: hasHits
                    ? "See the matched items below. Do NOT click, visit, or delete them — export the Privacy-Safe Share Summary for an expert."
                    : "None of the \((report.iocSet?.count ?? 0).formatted()) indicators (Pegasus, Predator, Candiru, Paragon Graphite, Stalkerware, etc.) matched the records inspected."
            )

            // Plain-English Module Rows
            if let modules = report.modules {
                ForEach(modules.keys.sorted(), id: \.self) { key in
                    if let mod = modules[key] {
                        let friendly = friendlyModuleInfo(key: key, mod: mod)
                        findingSummaryRow(
                            icon: friendly.icon,
                            color: moduleColor(mod.status),
                            title: friendly.title,
                            detail: friendly.detail
                        )
                    }
                }
            }
        }
        .padding(16)
        .glassCard(accent: .teal, cornerRadius: 16)

        // 3. Matched Findings (if any — strictly inert data)
        if !hits.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Label("Matched Indicators (\(hits.count)) — Do NOT visit or execute matched items", systemImage: "exclamationmark.triangle.fill")
                    .font(.headline)
                    .foregroundStyle(.red)
                ForEach(hits) { hit in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(hit.indicator ?? "Unknown Indicator")
                                .font(.subheadline.monospaced().bold())
                                .textSelection(.enabled)
                            Spacer()
                            Text(hit.effectiveGrade.uppercased())
                                .font(.caption2.bold())
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Color.red.opacity(0.2), in: Capsule())
                                .foregroundStyle(.red)
                        }
                        if let fam = hit.family, !fam.isEmpty {
                            Text("Spyware Family: \(fam)  ·  Source: \(hit.source ?? "unknown")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let loc = hit.location, !loc.isEmpty {
                            Text("Found in: \(loc)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(12)
                    .glassCard(accent: .red, cornerRadius: 10, tintOpacity: 0.08)
                }
            }
            .padding(16)
            .glassCard(accent: .red, cornerRadius: 16, tintOpacity: 0.05)
        }

        // 4. Grouped, Human-Friendly Coverage Gaps
        if !gaps.isEmpty {
            let grouped = groupGaps(gaps)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Label("Why Some Areas Were Skipped (\(gaps.count) items)", systemImage: "eye.slash.fill")
                        .font(.headline)
                        .foregroundStyle(.orange)
                    Spacer()
                    if gaps.contains(where: { ($0.check ?? "").lowercased().contains("safari") }) {
                        Button("Grant Full Disk Access") {
                            defense.openSystemSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles")
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                }

                ForEach(grouped, id: \.title) { group in
                    HStack(alignment: .top, spacing: 10) {
                        Image(systemName: group.icon)
                            .foregroundStyle(.orange)
                            .frame(width: 20)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(group.title)
                                .font(.subheadline.bold())
                            Text(group.explanation)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                    }
                    .padding(10)
                    .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 10))
                }

                DisclosureGroup("Show all \(gaps.count) technical gap details", isExpanded: $showAllGapDetails) {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(gaps) { gap in
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(gap.module ?? "") / \(gap.check ?? "")")
                                    .font(.caption.monospaced().bold())
                                Text(gap.reason ?? "")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(8)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(.top, 6)
                }
                .font(.caption.weight(.medium))
            }
            .padding(16)
            .glassCard(accent: .orange, cornerRadius: 16, tintOpacity: 0.04)
        }

        // 5. Mandatory Disclosures & Next Steps
        if let relay = report.mustRelay, !relay.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Important Limitations & Disclosures", systemImage: "info.circle.fill")
                    .font(.headline)
                ForEach(relay) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•").bold()
                        Text(item.text)
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassCard(accent: .blue, cornerRadius: 16)
        }
    }

    private func findingSummaryRow(icon: String, color: Color, title: String, detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(color)
                .frame(width: 24)
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.bold())
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
        }
        .padding(10)
        .background(Color.white.opacity(0.035), in: RoundedRectangle(cornerRadius: 10))
    }

    private func friendlyModuleInfo(key: String, mod: ModuleReport) -> (icon: String, title: String, detail: String) {
        let checked = (mod.checked ?? 0).formatted()
        let hits = mod.hits?.count ?? 0
        switch key.lowercased() {
        case "browser":
            return ("safari.fill", "Web Browsers & Desktop Apps (\(checked) records)",
                    hits == 0 ? "Checked Chrome, Brave, Firefox, and Chromium app histories, cookies & storage — 0 spyware matches." : "\(hits) indicator match(es) found in browser records.")
        case "hash":
            return ("doc.badge.gearshape", "File Fingerprints (\(checked) files)",
                    (mod.checked ?? 0) == 0 ? "Skipped in Quick Scan mode. Run a Standard or Full Scan to fingerprint files on disk." : "Fingerprinted \(checked) candidate files — \(hits) match(es).")
        case "host":
            return ("network", "System Network Hosts File (\(checked) file)",
                    hits == 0 ? "Checked /etc/hosts for malicious domain redirections — clean." : "\(hits) match(es) found in hosts file.")
        case "unix-host":
            return ("terminal.fill", "macOS Startup Items, Shell Profiles & Logs (\(checked) items)",
                    hits == 0 ? "Checked LaunchAgents, LaunchDaemons, cron, shell history, and readable logs — 0 spyware matches." : "\(hits) match(es) found in system startup/log records.")
        default:
            return ("checkmark.shield", "\(key.capitalized) (\(checked) items)", "Status: \(mod.status ?? "UNKNOWN") · Hits: \(hits)")
        }
    }

    private struct GapGroup {
        let icon: String
        let title: String
        let explanation: String
    }

    private func groupGaps(_ gaps: [NotCheckedItem]) -> [GapGroup] {
        var result: [GapGroup] = []
        let safariCount = gaps.filter { ($0.check ?? "").lowercased().contains("safari") }.count
        if safariCount > 0 {
            result.append(GapGroup(
                icon: "safari",
                title: "Safari History & Cookies Blocked (\(safariCount) Safari databases)",
                explanation: "macOS protects Safari by default. Click 'Grant Full Disk Access' above and add Zero Breach.app to check Safari."
            ))
        }
        if gaps.contains(where: { ($0.check ?? "").lowercased().contains("file-fingerprints") }) {
            result.append(GapGroup(
                icon: "bolt.shield",
                title: "File Hashing Skipped (Quick Scan)",
                explanation: "Quick Scan skips hashing files on disk to finish fast. Run a Standard or Full Scan for complete file fingerprinting."
            ))
        }
        if gaps.contains(where: { ($0.check ?? "").lowercased().contains("desktop-app web caches") }) {
            result.append(GapGroup(
                icon: "externaldrive",
                title: "Raw Desktop App Web Caches Skipped",
                explanation: "Only searched during a Full Scan (includes ~1.9 GB of raw Slack/Discord/app caches)."
            ))
        }
        let otherCount = gaps.count - safariCount
            - (gaps.contains(where: { ($0.check ?? "").lowercased().contains("file-fingerprints") }) ? 1 : 0)
            - (gaps.contains(where: { ($0.check ?? "").lowercased().contains("desktop-app web caches") }) ? 1 : 0)
        if otherCount > 0 {
            result.append(GapGroup(
                icon: "lock.fill",
                title: "\(otherCount) System or Active Browser Item(s) Unavailable",
                explanation: "Protected root LaunchDaemons or cache files being modified by an open browser. Close browsers before scanning to minimize this."
            ))
        }
        return result
    }

    private func metricBox(value: String, label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value)
                .font(.title3.bold())
                .foregroundStyle(color)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.white.opacity(0.045), in: RoundedRectangle(cornerRadius: 10))
        .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(Color.white.opacity(0.08), lineWidth: 1))
    }

    private func allHits(from report: ToolkitReport) -> [FindingHit] {
        guard let modules = report.modules else { return [] }
        return modules.values.flatMap { $0.hits ?? [] }
    }

    private func moduleColor(_ status: String?) -> Color {
        switch (status ?? "").uppercased() {
        case "CLEAN": return .green
        case "PARTIAL", "UNKNOWN": return .orange
        case "HITS", "FOUND": return .red
        default: return .secondary
        }
    }
}
