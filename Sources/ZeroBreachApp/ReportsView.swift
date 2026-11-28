import SwiftUI

struct ReportsView: View {
    @EnvironmentObject var runner: ToolkitRunner
    @State private var showRawText = false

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
                }
                .padding(12)

                Divider()

                if runner.savedReports.isEmpty {
                    VStack(spacing: 8) {
                        Image(systemName: "doc.text.magnifyingglass")
                            .font(.largeTitle)
                            .foregroundStyle(.secondary)
                        Text("No reports yet")
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(runner.savedReports) { record in
                        Button {
                            runner.loadReport(from: record.jsonURL, textURL: record.textURL, shareURL: record.shareURL)
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                HStack {
                                    Circle()
                                        .fill(record.hitsTotal > 0 ? Color.red : (record.gapsCount > 0 ? Color.orange : Color.green))
                                        .frame(width: 8, height: 8)
                                    Text(record.hitsTotal > 0 ? "\(record.hitsTotal) Match(es)" : "No Matches")
                                        .font(.subheadline.bold())
                                    Spacer()
                                    Text(record.scanType)
                                        .font(.caption2)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(.quaternary, in: Capsule())
                                }
                                Text(record.date.formatted(date: .abbreviated, time: .shortened))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                Text("\(record.indicatorCount.formatted()) IOCs · \(record.gapsCount) gap(s)")
                                    .font(.caption2)
                                    .foregroundStyle(.tertiary)
                            }
                            .padding(.vertical, 4)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .listRowBackground(
                            runner.currentReportRecord?.jsonURL == record.jsonURL
                                ? Color.accentColor.opacity(0.15)
                                : Color.clear
                        )
                    }
                    .listStyle(.inset)
                }
            }
            .frame(minWidth: 220, idealWidth: 250, maxWidth: 300)

            // Right: Report Details
            if let report = runner.currentReport {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        // Export Toolbar
                        HStack {
                            Toggle("Raw Text View", isOn: $showRawText)
                                .toggleStyle(.switch)
                            Spacer()
                            if let rec = runner.currentReportRecord {
                                if let shareURL = rec.shareURL {
                                    Button {
                                        runner.exportFile(sourceURL: shareURL, suggestedName: "zero-breach-share-summary.json")
                                    } label: {
                                        Label("Export Safe Share Summary", systemImage: "square.and.arrow.up")
                                    }
                                    .buttonStyle(.borderedProminent)
                                    .tint(.teal)
                                }
                                if let txtURL = rec.textURL {
                                    Button("Export .txt") {
                                        runner.exportFile(sourceURL: txtURL, suggestedName: "zero-breach-report.txt")
                                    }
                                    .buttonStyle(.bordered)
                                }
                                Button("Export .json") {
                                    runner.exportFile(sourceURL: rec.jsonURL, suggestedName: "zero-breach-report.json")
                                }
                                .buttonStyle(.bordered)
                            }
                        }

                        if showRawText, let txt = runner.currentTextReport {
                            Text(txt)
                                .font(.system(size: 12, design: .monospaced))
                                .textSelection(.enabled)
                                .padding(14)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                        } else {
                            structuredReportView(report)
                        }
                    }
                    .padding(22)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "shield.slash")
                        .font(.system(size: 40))
                        .foregroundStyle(.secondary)
                    Text("Select a scan report from the list or run a new scan.")
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .navigationTitle("Findings & Reports")
    }

    @ViewBuilder
    private func structuredReportView(_ report: ToolkitReport) -> some View {
        let hits = allHits(from: report)
        let verdictStatus = report.verdict?.status ?? "UNKNOWN"
        let hasHits = (report.verdict?.hitsTotal ?? hits.count) > 0
        let bannerColor: Color = hasHits ? .red : ((report.exitCode ?? 3) == 0 ? .green : .orange)

        // 1. Verdict Banner
        HStack(spacing: 14) {
            Image(systemName: hasHits ? "exclamationmark.octagon.fill" : ((report.exitCode ?? 3) == 0 ? "checkmark.shield.fill" : "exclamationmark.shield.fill"))
                .font(.system(size: 34))
                .foregroundStyle(bannerColor)
            VStack(alignment: .leading, spacing: 4) {
                Text(verdictStatus.replacingOccurrences(of: "_", with: " "))
                    .font(.title3.bold())
                Text(report.doctrineLine ?? "No known indicators were found in the places checked. This is not a clean bill of health.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 14) {
                    Text("Exit Code: \(report.exitCode ?? -1)")
                    Text("Indicators Loaded: \((report.iocSet?.count ?? 0).formatted())")
                    Text("Hits: \(report.verdict?.hitsTotal ?? 0)")
                    Text("Gaps: \(report.verdict?.gaps?.count ?? 0)")
                }
                .font(.caption.monospaced())
                .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(16)
        .background(bannerColor.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(bannerColor.opacity(0.35), lineWidth: 1))

        // 2. Mandatory Disclosures (must_relay)
        if let relay = report.mustRelay, !relay.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Important Limitations & Disclosures", systemImage: "info.circle.fill")
                    .font(.headline)
                ForEach(relay) { item in
                    HStack(alignment: .top, spacing: 8) {
                        Text("•").bold()
                        Text(item.text)
                            .font(.subheadline)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }

        // 3. Findings (strictly inert data, never clickable links)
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
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.red.opacity(0.2), in: Capsule())
                                .foregroundStyle(.red)
                        }
                        if let fam = hit.family, !fam.isEmpty {
                            Text("Family: \(fam)  |  Source: \(hit.source ?? "unknown")")
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        if let loc = hit.location, !loc.isEmpty {
                            Text("Location: \(loc)")
                                .font(.caption.monospaced())
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                        if let detail = hit.detail, !detail.isEmpty {
                            Text(detail)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(10)
                    .background(Color.red.opacity(0.06), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }

        // 4. Module Breakdown
        if let modules = report.modules, !modules.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                Text("Check Modules")
                    .font(.headline)
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                    ForEach(modules.keys.sorted(), id: \.self) { key in
                        if let mod = modules[key] {
                            VStack(alignment: .leading, spacing: 6) {
                                HStack {
                                    Text(key.uppercased())
                                        .font(.caption.bold())
                                    Spacer()
                                    Text(mod.status ?? "UNKNOWN")
                                        .font(.caption2.bold())
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(moduleColor(mod.status).opacity(0.18), in: Capsule())
                                        .foregroundStyle(moduleColor(mod.status))
                                }
                                Text("Examined: \((mod.checked ?? 0).formatted())  ·  Skipped: \(mod.skipped ?? 0)  ·  Hits: \(mod.hits?.count ?? 0)")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            .padding(12)
                            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }
            }
        }

        // 5. Coverage Gaps (not_checked)
        if let gaps = report.coverage?.notChecked, !gaps.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Checks That Could Not Run (\(gaps.count) Gaps)", systemImage: "eye.slash.fill")
                    .font(.headline)
                    .foregroundStyle(.orange)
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
                    .background(Color.orange.opacity(0.08), in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(14)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }

        // 6. Next Steps
        if let steps = report.nextSteps, !steps.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Label("Recommended Next Steps", systemImage: "list.bullet.clipboard.fill")
                    .font(.headline)
                ForEach(steps) { step in
                    VStack(alignment: .leading, spacing: 4) {
                        Text("• \(step.text)")
                            .font(.subheadline)
                        if let links = step.links, !links.isEmpty {
                            HStack(spacing: 12) {
                                ForEach(links, id: \.self) { link in
                                    if let url = URL(string: link) {
                                        Link(link, destination: url)
                                            .font(.caption)
                                    }
                                }
                            }
                            .padding(.leading, 12)
                        }
                    }
                }
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
        }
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
