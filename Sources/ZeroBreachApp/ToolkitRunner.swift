import Foundation
import AppKit

@MainActor
final class ToolkitRunner: ObservableObject {
    @Published var isScanning = false
    @Published var isUpdatingFeeds = false
    @Published var currentActivity = ""
    @Published var currentPhase: String = "idle"
    @Published var liveRecordsChecked: Int = 0
    @Published var justCompletedScan = false
    @Published var liveLog: String = ""
    @Published var scanStartTime: Date?
    @Published var elapsedSeconds: Int = 0
    @Published var lastExitCode: Int32?
    @Published var lastError: String?

    @Published var currentReport: ToolkitReport?
    @Published var currentTextReport: String?
    @Published var currentReportRecord: SavedReportRecord?
    @Published var savedReports: [SavedReportRecord] = []

    @Published var toolkitPath: String
    @Published var pythonPath: String
    @Published var toolkitVersion: String = "0.1.7"

    @Published var previewOutput: String = ""
    @Published var describeOutput: String = ""
    @Published var androidGuideText: String = ""
    @Published var iosGuideText: String = ""

    private var activeProcess: Process?
    private var timer: Timer?

    static let reportsDirectory: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("ZeroBreachApp/reports", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    init() {
        self.toolkitPath = ToolkitRunner.detectToolkitPath()
        self.pythonPath = ToolkitRunner.detectPythonPath()
        loadSavedReports()
        Task {
            await loadToolkitVersion()
        }
    }

    static func detectToolkitPath() -> String {
        if let saved = UserDefaults.standard.string(forKey: "toolkitPath"),
           FileManager.default.fileExists(atPath: (saved as NSString).appendingPathComponent("scan/zero-breach-toolkit.py")) {
            return saved
        }
        if let installed = BundledEngine.installedToolkitPath() {
            return installed
        }
        let candidates: [String] = [
            // Workspace sibling to Zero Breach.app
            Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("Zero-Breach-Toolkit").path,
            // Bundled inside Resources
            Bundle.main.resourceURL?.appendingPathComponent("Zero-Breach-Toolkit").path ?? "",
            // Common local paths
            NSHomeDirectory() + "/Zero Breach/Zero-Breach-Toolkit",
            NSHomeDirectory() + "/Downloads/zerobreach/Zero-Breach-Toolkit",
            NSHomeDirectory() + "/Downloads/Zero-Breach-Toolkit",
            NSHomeDirectory() + "/Downloads/Zero-Breach-Toolkit-main"
        ]
        for path in candidates where !path.isEmpty {
            let script = (path as NSString).appendingPathComponent("scan/zero-breach-toolkit.py")
            if FileManager.default.fileExists(atPath: script) {
                return path
            }
        }
        return NSHomeDirectory() + "/Downloads/Zero-Breach-Toolkit"
    }

    static func detectPythonPath() -> String {
        if let bundled = BundledEngine.pythonPath() {
            return bundled
        }
        let candidates = [
            "/opt/homebrew/bin/python3",
            "/usr/local/bin/python3",
            "/usr/bin/python3"
        ]
        for p in candidates where FileManager.default.isExecutableFile(atPath: p) {
            return p
        }
        return "/usr/bin/python3"
    }

    var scriptPath: String {
        (toolkitPath as NSString).appendingPathComponent("scan/zero-breach-toolkit.py")
    }

    var toolkitAvailable: Bool {
        FileManager.default.fileExists(atPath: scriptPath)
    }

    func setToolkitPath(_ newPath: String) {
        toolkitPath = newPath
        UserDefaults.standard.set(newPath, forKey: "toolkitPath")
        Task { await loadToolkitVersion() }
    }

    func loadToolkitVersion() async {
        guard toolkitAvailable else { return }
        let res = await runSimpleCommand(args: [scriptPath, "--version"])
        let out = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
        if !out.isEmpty {
            toolkitVersion = out.replacingOccurrences(of: "Zero Breach Toolkit ", with: "")
        }
    }

    // MARK: - Run Scan

    func startScan(config: ScanConfiguration) {
        guard !isScanning else { return }
        guard toolkitAvailable else {
            lastError = "Zero-Breach-Toolkit script not found at \(scriptPath)."
            return
        }

        // Never scan while lists are being replaced: a half-written list would be skipped.
        guard !isUpdatingFeeds else {
            lastError = "Spyware lists are updating. Try again in a minute."
            return
        }

        let stamp = ISO8601DateFormatter().string(from: Date())
            .replacingOccurrences(of: ":", with: "-")
        let baseName = "scan_\(stamp)"
        let jsonURL = Self.reportsDirectory.appendingPathComponent("\(baseName).json")
        let shareURL = Self.reportsDirectory.appendingPathComponent("\(baseName)_share.json")
        let textURL = Self.reportsDirectory.appendingPathComponent("\(baseName).txt")

        var args = ["-X", "utf8", scriptPath, "--no-menu", "--no-banner",
                    "--json", jsonURL.path,
                    "--share-json", shareURL.path,
                    "--report", textURL.path]

        switch config.mode {
        case .quick:
            args.append("--quick")
        case .standard:
            args.append(contentsOf: ["--scan-type", "default"])
        case .full:
            args.append(contentsOf: ["--scan-type", "full"])
        case .browser:
            args.append(contentsOf: ["--scan-type", "browser"])
        case .targeted:
            guard !config.targets.isEmpty else {
                lastError = "Please select at least one file, folder, or drive to scan."
                return
            }
            args.append(contentsOf: ["--scan-type", "targeted"])
            for target in config.targets {
                args.append(contentsOf: ["--target", target])
            }
        case .phone:
            guard !config.phonePath.isEmpty else {
                lastError = "Please select a phone backup, AndroidQF folder, filesystem, or sysdiagnose path."
                return
            }
            args.append(contentsOf: ["--phone", config.phonePath])
            switch config.phoneInputKind {
            case .autoBackup:
                break
            case .iosFilesystem:
                args.append(contentsOf: ["--ios-input", "filesystem"])
            case .iosSysdiagnose:
                args.append(contentsOf: ["--ios-input", "sysdiagnose"])
            }
            if config.encryptedBackup {
                args.append("--backup-password")
            }
        }

        args.append(contentsOf: ThreatLists.scanArguments(newest: ThreatLists.useNewest, builtInOnly: config.useBuiltInOnly))
        for iocPath in config.customIOCPaths {
            args.append(contentsOf: ["--iocs", iocPath])
        }
        if config.usePatterns {
            args.append("--patterns")
        }
        if config.exportEvidenceBundle, !config.evidenceBundlePath.isEmpty {
            args.append(contentsOf: ["--evidence-bundle", config.evidenceBundlePath])
        }

        isScanning = true
        justCompletedScan = false
        currentPhase = "browser"
        liveRecordsChecked = 0
        lastError = nil
        lastExitCode = nil
        liveLog = "Starting \(config.mode.rawValue)...\nOffline mode enforced — no network requests will be made.\n\n"
        currentActivity = "Initializing \(config.mode.rawValue)..."
        scanStartTime = Date()
        elapsedSeconds = 0

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self, let start = self.scanStartTime else { return }
                self.elapsedSeconds = Int(Date().timeIntervalSince(start))
            }
        }

        let passwordToPass = (config.mode == .phone && config.encryptedBackup) ? config.backupPassword : nil

        let process = Process()
        process.executableURL = URL(fileURLWithPath: pythonPath)
        process.arguments = args
        process.currentDirectoryURL = URL(fileURLWithPath: toolkitPath)

        var env = ProcessInfo.processInfo.environment
        env["PYTHONUNBUFFERED"] = "1"
        env["PYTHONUTF8"] = "1"
        env["PYTHONDONTWRITEBYTECODE"] = "1"
        process.environment = env

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        if let pw = passwordToPass, !pw.isEmpty {
            let inPipe = Pipe()
            process.standardInput = inPipe
            if let data = (pw + "\n").data(using: .utf8) {
                inPipe.fileHandleForWriting.write(data)
            }
            try? inPipe.fileHandleForWriting.close()
        }

        let handleChunk: @Sendable (Data) -> Void = { [weak self] data in
            guard !data.isEmpty, let chunk = String(data: data, encoding: .utf8) else { return }
            Task { @MainActor in
                guard let self else { return }
                self.liveLog.append(chunk)
                if self.liveLog.count > 120_000 {
                    self.liveLog = String(self.liveLog.suffix(90_000))
                }
                let lines = chunk.split(separator: "\n").map(String.init)
                for line in lines {
                    let lower = line.lowercased()
                    if lower.contains("running check: browser") { self.currentPhase = "browser" }
                    else if lower.contains("running check: hash") { self.currentPhase = "hash" }
                    else if lower.contains("running check: host") || lower.contains("running check: unix-host") { self.currentPhase = "host" }
                    else if lower.contains("running check: phone") { self.currentPhase = "phone" }
                    if let range = line.range(of: #"\(([0-9,]+) records checked"#, options: .regularExpression) {
                        let digits = line[range].filter { $0.isNumber }
                        if let n = Int(digits) { self.liveRecordsChecked = max(self.liveRecordsChecked, n) }
                    }
                }
                if let lastMeaningful = lines.last(where: { !$0.trimmingCharacters(in: .whitespaces).isEmpty }) {
                    self.currentActivity = lastMeaningful
                }
            }
        }

        outPipe.fileHandleForReading.readabilityHandler = { fh in
            let data = fh.availableData
            if data.isEmpty {
                fh.readabilityHandler = nil
            } else {
                handleChunk(data)
            }
        }

        errPipe.fileHandleForReading.readabilityHandler = { fh in
            let data = fh.availableData
            if data.isEmpty {
                fh.readabilityHandler = nil
            } else {
                handleChunk(data)
            }
        }

        process.terminationHandler = { [weak self] proc in
            outPipe.fileHandleForReading.readabilityHandler = nil
            errPipe.fileHandleForReading.readabilityHandler = nil
            let code = proc.terminationStatus
            Task { @MainActor in
                guard let self else { return }
                self.timer?.invalidate()
                self.timer = nil
                self.activeProcess = nil
                self.isScanning = false
                self.currentPhase = "done"
                self.lastExitCode = code
                self.currentActivity = "Scan finished (exit code \(code))"

                if FileManager.default.fileExists(atPath: jsonURL.path) {
                    self.loadReport(from: jsonURL, textURL: textURL, shareURL: shareURL)
                    self.loadSavedReports()
                    self.justCompletedScan = true
                } else if code == 1 {
                    self.lastError = "Scan failed with exit code 1. Check the live log for details."
                }
            }
        }

        do {
            try process.run()
            activeProcess = process
        } catch {
            timer?.invalidate()
            timer = nil
            isScanning = false
            lastError = "Failed to launch Python scanner: \(error.localizedDescription)"
        }
    }

    func cancelScan() {
        guard let proc = activeProcess, proc.isRunning else { return }
        currentActivity = "Stopping scan gracefully..."
        proc.interrupt() // SIGINT allows toolkit to write partial report
        DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
            if let p = self?.activeProcess, p.isRunning {
                p.terminate()
            }
        }
    }

    // MARK: - Preview, Describe, Guides, Guided Android Collection

    func runPreview(config: ScanConfiguration) async {
        guard toolkitAvailable else { return }
        var args = ["-X", "utf8", scriptPath, "--preview"]
        switch config.mode {
        case .quick: args.append("--quick")
        case .standard: args.append(contentsOf: ["--scan-type", "default"])
        case .full: args.append(contentsOf: ["--scan-type", "full"])
        case .browser: args.append(contentsOf: ["--scan-type", "browser"])
        case .targeted:
            args.append(contentsOf: ["--scan-type", "targeted"])
            for t in config.targets { args.append(contentsOf: ["--target", t]) }
        case .phone:
            if !config.phonePath.isEmpty {
                args.append(contentsOf: ["--phone", config.phonePath])
                if config.phoneInputKind == .iosFilesystem { args.append(contentsOf: ["--ios-input", "filesystem"]) }
                if config.phoneInputKind == .iosSysdiagnose { args.append(contentsOf: ["--ios-input", "sysdiagnose"]) }
            }
        }
        let res = await runSimpleCommand(args: args)
        previewOutput = res.output
    }

    func loadDescribe() async {
        guard toolkitAvailable, describeOutput.isEmpty else { return }
        let res = await runSimpleCommand(args: ["-X", "utf8", scriptPath, "--describe"])
        describeOutput = res.output
    }

    func loadPhoneGuides() async {
        guard toolkitAvailable else { return }
        if androidGuideText.isEmpty {
            let res = await runSimpleCommand(args: ["-X", "utf8", scriptPath, "--phone-guide", "android"])
            androidGuideText = res.output
        }
        if iosGuideText.isEmpty {
            let res = await runSimpleCommand(args: ["-X", "utf8", scriptPath, "--phone-guide", "ios"])
            iosGuideText = res.output
        }
    }

    func launchGuidedAndroidCollection(destinationFolder: String) {
        let safeDest = destinationFolder.replacingOccurrences(of: "'", with: "'\\''")
        let safePy = pythonPath.replacingOccurrences(of: "'", with: "'\\''")
        let safeScript = scriptPath.replacingOccurrences(of: "'", with: "'\\''")
        let cmd = "'\(safePy)' -X utf8 '\(safeScript)' --collect-android '\(safeDest)'"
        let appleScript = """
        tell application "Terminal"
            activate
            do script "\(cmd.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\""))"
        end tell
        """
        var error: NSDictionary?
        if let script = NSAppleScript(source: appleScript) {
            script.executeAndReturnError(&error)
        }
    }

    // MARK: - Reports Management

    func loadReport(from jsonURL: URL, textURL: URL? = nil, shareURL: URL? = nil) {
        do {
            let data = try Data(contentsOf: jsonURL)
            let decoded = try JSONDecoder().decode(ToolkitReport.self, from: data)
            currentReport = decoded
            if let tURL = textURL, FileManager.default.fileExists(atPath: tURL.path) {
                currentTextReport = try? String(contentsOf: tURL, encoding: .utf8)
            } else {
                let candidateText = jsonURL.deletingPathExtension().appendingPathExtension("txt")
                currentTextReport = try? String(contentsOf: candidateText, encoding: .utf8)
            }
            let effectiveShare = shareURL ?? jsonURL.deletingPathExtension().appendingPathComponent("").deletingLastPathComponent()
                .appendingPathComponent(jsonURL.deletingPathExtension().lastPathComponent + "_share.json")
            let record = SavedReportRecord(
                id: jsonURL.lastPathComponent,
                date: (try? jsonURL.resourceValues(forKeys: [.creationDateKey]).creationDate) ?? Date(),
                jsonURL: jsonURL,
                textURL: FileManager.default.fileExists(atPath: (textURL ?? jsonURL.deletingPathExtension().appendingPathExtension("txt")).path) ? (textURL ?? jsonURL.deletingPathExtension().appendingPathExtension("txt")) : nil,
                shareURL: FileManager.default.fileExists(atPath: effectiveShare.path) ? effectiveShare : nil,
                verdictStatus: decoded.verdict?.status ?? "UNKNOWN",
                hitsTotal: decoded.verdict?.hitsTotal ?? 0,
                gapsCount: decoded.verdict?.gaps?.count ?? 0,
                scanType: decoded.scope?.scanType ?? "default",
                indicatorCount: decoded.iocSet?.count ?? 0
            )
            currentReportRecord = record
        } catch {
            lastError = "Could not parse report JSON: \(error.localizedDescription)"
        }
    }

    func loadSavedReports() {
        var found: [SavedReportRecord] = []
        let dirs = [
            Self.reportsDirectory,
            Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("reports")
        ]

        var seenPaths = Set<String>()
        for dir in dirs {
            guard let files = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: [.contentModificationDateKey], options: [.skipsHiddenFiles]) else { continue }
            for file in files where file.pathExtension == "json" && !file.lastPathComponent.contains("share") {
                if seenPaths.contains(file.path) { continue }
                seenPaths.insert(file.path)
                guard let data = try? Data(contentsOf: file),
                      let decoded = try? JSONDecoder().decode(ToolkitReport.self, from: data) else { continue }
                let modDate = (try? file.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? Date()
                let base = file.deletingPathExtension().lastPathComponent
                let txtCandidate = dir.appendingPathComponent("\(base).txt")
                let shareCandidate1 = dir.appendingPathComponent("\(base)_share.json")
                let shareCandidate2 = dir.appendingPathComponent(base.replacingOccurrences(of: "report", with: "report-share") + ".json")
                let shareURL = FileManager.default.fileExists(atPath: shareCandidate1.path) ? shareCandidate1
                    : (FileManager.default.fileExists(atPath: shareCandidate2.path) ? shareCandidate2 : nil)

                found.append(SavedReportRecord(
                    id: file.path,
                    date: modDate,
                    jsonURL: file,
                    textURL: FileManager.default.fileExists(atPath: txtCandidate.path) ? txtCandidate : nil,
                    shareURL: shareURL,
                    verdictStatus: decoded.verdict?.status ?? "UNKNOWN",
                    hitsTotal: decoded.verdict?.hitsTotal ?? 0,
                    gapsCount: decoded.verdict?.gaps?.count ?? 0,
                    scanType: decoded.scope?.scanType ?? "default",
                    indicatorCount: decoded.iocSet?.count ?? 0
                ))
            }
        }

        savedReports = found.sorted { $0.date > $1.date }
        if currentReport == nil, let first = savedReports.first {
            loadReport(from: first.jsonURL, textURL: first.textURL, shareURL: first.shareURL)
        }
    }

    func exportFile(sourceURL: URL, suggestedName: String) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = suggestedName
        panel.canCreateDirectories = true
        if panel.runModal() == .OK, let dest = panel.url {
            do {
                if FileManager.default.fileExists(atPath: dest.path) {
                    try FileManager.default.removeItem(at: dest)
                }
                try FileManager.default.copyItem(at: sourceURL, to: dest)
            } catch {
                lastError = "Export failed: \(error.localizedDescription)"
            }
        }
    }

    // MARK: - Helper

    func runSimpleCommand(executable: String? = nil, args: [String], cwd: String? = nil, timeout: TimeInterval? = nil) async -> (code: Int32, output: String) {
        let exec = executable ?? pythonPath
        let workDir = cwd ?? toolkitPath
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: exec)
                proc.arguments = args
                // Never let Python write cache files into the signed app bundle.
                proc.environment = ProcessInfo.processInfo.environment
                    .merging(["PYTHONDONTWRITEBYTECODE": "1"]) { _, new in new }
                if FileManager.default.fileExists(atPath: workDir) {
                    proc.currentDirectoryURL = URL(fileURLWithPath: workDir)
                }
                let pipe = Pipe()
                proc.standardOutput = pipe
                proc.standardError = pipe
                do {
                    try proc.run()
                    if let timeout {
                        DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                            if proc.isRunning { proc.terminate() }
                        }
                    }
                    let data = pipe.fileHandleForReading.readDataToEndOfFile()
                    proc.waitUntilExit()
                    let out = String(data: data, encoding: .utf8) ?? ""
                    continuation.resume(returning: (proc.terminationStatus, out))
                } catch {
                    continuation.resume(returning: (-1, error.localizedDescription))
                }
            }
        }
    }
}
