import Foundation
import AppKit

enum ReportFormatter {

    static func plainEnglishSummary(for report: ToolkitReport) -> (headline: String, explanation: String) {
        let hits = report.verdict?.hitsTotal ?? 0
        let gaps = report.coverage?.notChecked?.count ?? report.verdict?.gaps?.count ?? 0
        if hits > 0 {
            return (
                "Potential Spyware Indicator Match Found",
                "One or more indicators from known spyware lists matched records on this device. Do not panic, do not visit or delete matched items, and share the privacy-safe summary with a qualified security responder."
            )
        }
        if gaps > 0 {
            return (
                "No Known Spyware Found (Some Areas Were Skipped)",
                "Zero Breach checked \((report.iocSet?.count ?? 0).formatted()) known spyware indicators and found 0 matches in the accessible records. \(gaps) area(s) could not be checked — see the Coverage Gaps section below to close them."
            )
        }
        return (
            "No Known Spyware Indicators Found",
            "Zero Breach checked \((report.iocSet?.count ?? 0).formatted()) known spyware indicators across all enabled modules and found 0 matches. Remember: no automated tool can guarantee a device is 100% spyware-free."
        )
    }

    static func totalRecordsExamined(in report: ToolkitReport) -> Int {
        guard let modules = report.modules else { return 0 }
        return modules.values.reduce(0) { $0 + ($1.checked ?? 0) }
    }

    // MARK: - Formatted Markdown Export

    static func generateMarkdown(from report: ToolkitReport) -> String {
        let summary = plainEnglishSummary(for: report)
        let examined = totalRecordsExamined(in: report)
        let iocs = report.iocSet?.count ?? 0
        let hits = report.verdict?.hitsTotal ?? 0
        let gaps = report.coverage?.notChecked ?? []

        var md = """
        # Zero Breach — Security Triage Report

        **Generated:** \(report.completedAt ?? report.timestamp)  
        **Toolkit Version:** v\(report.tool?.version ?? "0.1.7")  
        **Scan Scope:** \(report.scope?.scanType ?? "default")  
        **Verdict:** `\(report.verdict?.status ?? "UNKNOWN")` (Exit Code \(report.exitCode ?? -1))

        ---

        ## Executive Summary

        **\(summary.headline)**

        \(summary.explanation)

        | Metric | Value |
        | :--- | :--- |
        | Records Examined | \(examined.formatted()) |
        | Threat Indicators Checked | \(iocs.formatted()) |
        | Matches Found | \(hits) |
        | Coverage Gaps | \(gaps.count) |

        """

        if let relay = report.mustRelay, !relay.isEmpty {
            md += "\n## Mandatory Disclosures\n\n"
            for item in relay {
                md += "- \(item.text)\n"
            }
        }

        if let modules = report.modules, !modules.isEmpty {
            md += "\n## Check Modules\n\n| Module | Status | Examined | Skipped | Hits |\n| :--- | :--- | ---: | ---: | ---: |\n"
            for key in modules.keys.sorted() {
                if let m = modules[key] {
                    md += "| `\(key)` | \(m.status ?? "UNKNOWN") | \((m.checked ?? 0).formatted()) | \(m.skipped ?? 0) | \(m.hits?.count ?? 0) |\n"
                }
            }
        }

        let allHits = report.modules?.values.flatMap { $0.hits ?? [] } ?? []
        if !allHits.isEmpty {
            md += "\n## Matched Indicators (Inert Reference — Do NOT Visit)\n\n"
            for h in allHits {
                md += "- **\(h.indicator ?? "unknown")** (`\(h.effectiveGrade.uppercased())`) — Family: \(h.family ?? "unknown"), Source: \(h.source ?? "unknown")\n"
                if let loc = h.location, !loc.isEmpty {
                    md += "  - Location: `\(loc)`\n"
                }
            }
        }

        if !gaps.isEmpty {
            md += "\n## Coverage Gaps (Areas Not Checked)\n\n"
            for g in gaps {
                md += "- **\(g.module ?? "") / \(g.check ?? ""):** \(g.reason ?? "")\n"
            }
        }

        if let steps = report.nextSteps, !steps.isEmpty {
            md += "\n## Recommended Next Steps\n\n"
            for s in steps {
                md += "- \(s.text)\n"
                for link in (s.links ?? []) {
                    md += "  - \(link)\n"
                }
            }
        }

        return md
    }

    // MARK: - Formatted HTML Export (Printable / Shareable)

    static func generateHTML(from report: ToolkitReport) -> String {
        let summary = plainEnglishSummary(for: report)
        let examined = totalRecordsExamined(in: report)
        let iocs = report.iocSet?.count ?? 0
        let hitsCount = report.verdict?.hitsTotal ?? 0
        let gaps = report.coverage?.notChecked ?? []
        let badgeColor = hitsCount > 0 ? "#e5484d" : ((report.exitCode ?? 3) == 0 ? "#30a46c" : "#f76b15")

        func esc(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;")
             .replacingOccurrences(of: "<", with: "&lt;")
             .replacingOccurrences(of: ">", with: "&gt;")
             .replacingOccurrences(of: "\"", with: "&quot;")
        }

        var moduleRows = ""
        if let modules = report.modules {
            for key in modules.keys.sorted() {
                if let m = modules[key] {
                    moduleRows += """
                    <tr>
                      <td><code>\(esc(key))</code></td>
                      <td><span class="pill">\(esc(m.status ?? "UNKNOWN"))</span></td>
                      <td>\((m.checked ?? 0).formatted())</td>
                      <td>\(m.skipped ?? 0)</td>
                      <td>\(m.hits?.count ?? 0)</td>
                    </tr>
                    """
                }
            }
        }

        var relayList = ""
        for item in (report.mustRelay ?? []) {
            relayList += "<li>\(esc(item.text))</li>"
        }

        var gapsList = ""
        for g in gaps {
            gapsList += "<li><strong>\(esc(g.module ?? "")) / \(esc(g.check ?? ""))</strong>: \(esc(g.reason ?? ""))</li>"
        }

        var stepsList = ""
        for s in (report.nextSteps ?? []) {
            stepsList += "<li>\(esc(s.text))</li>"
        }

        return """
        <!doctype html>
        <html lang="en">
        <head>
          <meta charset="utf-8" />
          <meta name="viewport" content="width=device-width, initial-scale=1" />
          <title>Zero Breach Report — \(esc(report.timestamp))</title>
          <style>
            :root { color-scheme: light dark; }
            * { box-sizing: border-box; }
            body { font-family: -apple-system, BlinkMacSystemFont, "SF Pro Display", "SF Pro Text", sans-serif; max-width: 880px; margin: 40px auto; padding: 0 28px 48px; line-height: 1.6; color: #1d1d1f; background: #f5f5f7; }
            @media (prefers-color-scheme: dark) {
              body { color: #f5f5f7; background: #0d1016; }
              .card { background: #161b24 !important; border-color: #262e3d !important; box-shadow: none !important; }
              th, td { border-color: #262e3d !important; }
              .metric { background: rgba(255,255,255,0.04) !important; }
            }
            @media print {
              body { background: #fff !important; color: #000 !important; margin: 0; padding: 12px; }
              .card { break-inside: avoid; box-shadow: none !important; border: 1px solid #d2d2d7 !important; }
            }
            .hero { display: flex; justify-content: space-between; align-items: center; gap: 16px; padding: 24px 26px; border-radius: 18px; background: linear-gradient(135deg, #0c2c66, #0b7a80); color: #fff; margin-bottom: 22px; }
            .badge { display: inline-block; padding: 7px 14px; border-radius: 999px; font-weight: 700; font-size: 12px; letter-spacing: 0.03em; color: #fff; background: \(badgeColor); box-shadow: 0 2px 10px rgba(0,0,0,0.25); }
            .card { background: #fff; border: 1px solid #e5e5ea; border-radius: 16px; padding: 22px 24px; margin-bottom: 18px; box-shadow: 0 2px 12px rgba(0,0,0,0.04); }
            .grid { display: grid; grid-template-columns: repeat(4, 1fr); gap: 12px; margin-top: 16px; }
            .metric { padding: 14px 16px; border-radius: 12px; background: rgba(128,128,128,0.08); }
            .metric .val { font-size: 24px; font-weight: 700; letter-spacing: -0.02em; }
            .metric .lbl { font-size: 12px; opacity: 0.72; margin-top: 2px; }
            table { width: 100%; border-collapse: collapse; margin-top: 8px; }
            th { font-size: 12px; text-transform: uppercase; letter-spacing: 0.04em; opacity: 0.65; }
            th, td { text-align: left; padding: 11px 10px; border-bottom: 1px solid #e5e5ea; font-size: 14px; }
            .pill { padding: 3px 10px; border-radius: 999px; font-size: 11px; font-weight: 700; background: rgba(128,128,128,0.16); }
            code { font-family: ui-monospace, SFMono-Regular, Menlo, monospace; font-size: 13px; }
            ul { padding-left: 20px; margin: 8px 0 0; }
            li { margin-bottom: 8px; }
            .footer { text-align: center; font-size: 12px; opacity: 0.65; margin-top: 28px; }
          </style>
        </head>
        <body>
          <div class="hero">
            <div>
              <h1 style="margin:0;font-size:24px;letter-spacing:-0.02em;">Zero Breach Security Report</h1>
              <div style="opacity:0.85;font-size:13px;margin-top:4px;">Generated \(esc(report.completedAt ?? report.timestamp)) · Toolkit v\(esc(report.tool?.version ?? "0.1.7")) · Scope: \(esc(report.scope?.scanType ?? "default"))</div>
            </div>
            <span class="badge">\(esc((report.verdict?.status ?? "UNKNOWN").replacingOccurrences(of: "_", with: " ")))</span>
          </div>

          <div class="card">
            <h2 style="margin-top:0;">\(esc(summary.headline))</h2>
            <p>\(esc(summary.explanation))</p>
            <div class="grid">
              <div class="metric"><div class="val">\(examined.formatted())</div><div class="lbl">Records Examined</div></div>
              <div class="metric"><div class="val">\(iocs.formatted())</div><div class="lbl">IOCs Checked</div></div>
              <div class="metric"><div class="val">\(hitsCount)</div><div class="lbl">Matches Found</div></div>
              <div class="metric"><div class="val">\(gaps.count)</div><div class="lbl">Coverage Gaps</div></div>
            </div>
          </div>

          <div class="card">
            <h3 style="margin-top:0;">Check Modules</h3>
            <table>
              <thead><tr><th>Module</th><th>Status</th><th>Examined</th><th>Skipped</th><th>Hits</th></tr></thead>
              <tbody>\(moduleRows)</tbody>
            </table>
          </div>

          <div class="card">
            <h3 style="margin-top:0;">Mandatory Disclosures</h3>
            <ul>\(relayList)</ul>
          </div>

          \(gaps.isEmpty ? "" : "<div class=\"card\"><h3 style=\"margin-top:0;\">Coverage Gaps (Not Checked)</h3><ul>\(gapsList)</ul></div>")

          <div class="card">
            <h3 style="margin-top:0;">Recommended Next Steps</h3>
            <ul>\(stepsList)</ul>
          </div>

          <div class="footer">
            Generated locally &amp; offline by Zero Breach for macOS · Built on interplains/Zero-Breach-Toolkit
          </div>
        </body>
        </html>
        """
    }

    @MainActor
    static func saveString(_ content: String, suggestedName: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedName
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let url = panel.url {
            try? content.write(to: url, atomically: true, encoding: .utf8)
        }
    }

    @MainActor
    static func openHTMLInBrowser(report: ToolkitReport) {
        let html = generateHTML(from: report)
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("zero-breach-report-\(UUID().uuidString.prefix(8)).html")
        try? html.write(to: tmp, atomically: true, encoding: .utf8)
        NSWorkspace.shared.open(tmp)
    }
}
