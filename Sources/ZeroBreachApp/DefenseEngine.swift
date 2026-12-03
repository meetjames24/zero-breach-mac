import Foundation
import AppKit
import ServiceManagement
import GuardCore

@MainActor
final class DefenseEngine: ObservableObject {
    // Threat Intel Feeds
    @Published var feedEntries: [FeedEntryInfo] = []
    @Published var totalCachedIndicators: Int = 0
    @Published var lastFeedUpdate: Date?
    @Published var isUpdatingFeeds: Bool = false
    @Published var feedUpdateLog: String = ""

    /// Newer app version, if the downloaded app has one waiting.
    @Published var newerAppVersion: String?
    private var lastAppVersionCheck = Date.distantPast
    @Published var useNewestLists: Bool = ThreatLists.useNewest {
        didSet {
            guard useNewestLists != oldValue else { return }
            ThreatLists.useNewest = useNewestLists
            // Re-download so the lists on disk match what scans will now accept.
            Task { await updateThreatFeeds() }
        }
    }

    // Auto-update settings
    @Published var autoUpdateInterval: AutoUpdateInterval {
        didSet {
            UserDefaults.standard.set(autoUpdateInterval.rawValue, forKey: "autoUpdateInterval")
            scheduleAutoUpdateIfNeeded()
        }
    }

    // Toolkit Self-Update
    @Published var toolkitUpdate = ToolkitUpdateInfo()
    @Published var isCheckingToolkitUpdate = false
    @Published var isApplyingToolkitUpdate = false
    @Published var toolkitUpdateLog = ""

    // macOS Security Posture (Offline Audit)
    @Published var postureItems: [SecurityPostureItem] = []
    @Published var isAuditingPosture = false
    @Published var hasFullDiskAccess = false
    @Published var macOSVersionString = ""
    @Published var pendingSecurityUpdates: String = "Not checked yet"
    @Published var isCheckingSoftwareUpdates = false

    // Active Exploits & Vulnerabilities (CISA KEV)
    @Published var kevItems: [CISAKEVItem] = []
    @Published var kevLastUpdated: Date?
    @Published var kevCatalogVersion: String = ""
    @Published var isUpdatingKEV = false
    @Published var kevError: String?

    private var autoUpdateTimer: Timer?
    private weak var runner: ToolkitRunner?

    static let indicatorCacheDir: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Caches/zero-breach-triage/indicators", isDirectory: true)
    }()

    static let kevCacheURL: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("ZeroBreachApp", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir.appendingPathComponent("cisa_kev_apple_browser.json")
    }()

    init() {
        let savedInterval = UserDefaults.standard.string(forKey: "autoUpdateInterval") ?? AutoUpdateInterval.daily.rawValue
        self.autoUpdateInterval = AutoUpdateInterval(rawValue: savedInterval) ?? .daily
        loadCachedFeedManifest()
        loadCachedKEV()
    }

    func attach(runner: ToolkitRunner) {
        self.runner = runner
        Task {
            await auditMacPosture()
            await refreshIfDue()
        }
        scheduleAutoUpdateIfNeeded()
    }

    // MARK: - Auto-Update Scheduling

    private func scheduleAutoUpdateIfNeeded() {
        autoUpdateTimer?.invalidate()
        autoUpdateTimer = nil
        guard autoUpdateInterval.seconds != nil else { return }
        // Check periodically every 30 minutes whether the configured interval has elapsed
        autoUpdateTimer = Timer.scheduledTimer(withTimeInterval: 1800, repeats: true) { [weak self] _ in
            Task { @MainActor in
                await self?.refreshIfDue()
            }
        }
    }

    /// Spyware lists and the exploit list are timed separately, so one failing never delays the other.
    func refreshIfDue() async {
        guard let seconds = autoUpdateInterval.seconds, runner?.isScanning != true else { return }
        let now = Date()
        if now.timeIntervalSince(lastFeedUpdate ?? .distantPast) >= seconds {
            await updateThreatFeeds()
            await checkToolkitSelfUpdate()
        }
        if now.timeIntervalSince(kevLastUpdated ?? .distantPast) >= seconds { await fetchCISAKEV() }
        if now.timeIntervalSince(lastAppVersionCheck) >= max(seconds, 86_400) { await checkAppVersion() }
    }

    func refreshAllThreatIntel() async {
        await updateThreatFeeds()
        await fetchCISAKEV()
        await checkToolkitSelfUpdate()
        await checkAppVersion()
    }

    func checkAppVersion() async {
        guard AppUpdate.isDownloadedBuild, let latest = await AppUpdate.fetchLatest() else { return }
        lastAppVersionCheck = Date()
        newerAppVersion = AppUpdate.isNewer(latest, than: AppUpdate.currentVersion) ? latest : nil
    }

    // MARK: - 1. Threat Indicator Feeds

    func loadCachedFeedManifest() {
        let manifestURL = Self.indicatorCacheDir.appendingPathComponent("manifest.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            feedEntries = []
            totalCachedIndicators = 0
            return
        }

        // manifest.json nests feeds under "sources" (or "entries" in older formats)
        let sourceMap: [String: Any]
        if let sources = raw["sources"] as? [String: Any] {
            sourceMap = sources
        } else if let entries = raw["entries"] as? [String: Any] {
            sourceMap = entries
        } else {
            sourceMap = raw
        }

        var parsed: [FeedEntryInfo] = []
        var total = 0
        var newestDate: Date?
        let iso = ISO8601DateFormatter()

        for (key, value) in sourceMap {
            guard let dict = value as? [String: Any], ThreatLists.isIndicatorList(dict) else { continue }
            let count = (dict["indicators"] as? Int) ?? (dict["count"] as? Int) ?? 0
            let sha = (dict["sha256"] as? String) ?? ""
            let displayName = (dict["name"] as? String).flatMap { $0.isEmpty ? nil : $0 } ?? key
            let cite = (dict["cite"] as? String) ?? ""
            let label = cite.isEmpty ? displayName : "\(displayName) — \(cite)"
            let dl = (dict["checked_utc"] as? String) ?? (dict["fetched_utc"] as? String) ?? (dict["downloaded_at"] as? String) ?? ""
            total += count
            if let d = iso.date(from: dl) {
                if newestDate == nil || d > newestDate! { newestDate = d }
            }
            parsed.append(FeedEntryInfo(id: label, filename: key, sha256: sha, count: count, downloadedAt: dl))
        }

        feedEntries = parsed.sorted { $0.count > $1.count }
        totalCachedIndicators = total
        if let modDate = (try? manifestURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) {
            lastFeedUpdate = newestDate ?? modDate
        }
    }

    func updateThreatFeeds() async {
        guard let runner, runner.toolkitAvailable, !isUpdatingFeeds, !runner.isScanning else { return }
        let useLatest = useNewestLists
        isUpdatingFeeds = true
        runner.isUpdatingFeeds = true
        feedUpdateLog = useLatest
            ? "Downloading the newest spyware lists...\n"
            : "Downloading the spyware lists reviewed for this version...\n"

        let args = ThreatLists.updateArguments(script: runner.scriptPath, newest: useLatest)
        // A stalled network must not hold up scans: give up after five minutes.
        let res = await runner.runSimpleCommand(args: args, timeout: 300)
        feedUpdateLog += res.output
        if res.code == 0 {
            feedUpdateLog += "\nCompleted successfully."
        } else {
            feedUpdateLog += "\nFinished with exit code \(res.code)."
        }
        isUpdatingFeeds = false
        runner.isUpdatingFeeds = false
        loadCachedFeedManifest()
        // The setting was flipped during the download.
        if useNewestLists != useLatest { await updateThreatFeeds() }
    }

    // MARK: - 2. Toolkit Engine & Exploit Rules Self-Update

    func checkToolkitSelfUpdate() async {
        guard let runner, !isCheckingToolkitUpdate else { return }
        isCheckingToolkitUpdate = true
        toolkitUpdate.statusMessage = "Checking upstream repository for new spyware rules & engine updates..."

        let repoPath = runner.toolkitPath
        // The downloadable app carries its engine without git history; new engines come with
        // new app versions. (Calling git here could also pop up Apple's developer-tools installer.)
        guard FileManager.default.fileExists(atPath: (repoPath as NSString).appendingPathComponent(".git")) else {
            let commitFile = (repoPath as NSString).appendingPathComponent("ENGINE_COMMIT")
            toolkitUpdate.currentVersion = runner.toolkitVersion
            toolkitUpdate.currentCommit = String(((try? String(contentsOfFile: commitFile, encoding: .utf8)) ?? "").prefix(7))
            toolkitUpdate.commitsBehind = 0
            toolkitUpdate.statusMessage = "Engine updates come with new versions of Zero Breach. Spyware lists update on their own."
            toolkitUpdate.lastChecked = Date()
            isCheckingToolkitUpdate = false
            return
        }
        let currentCommitRes = await runner.runSimpleCommand(executable: "/usr/bin/git", args: ["rev-parse", "--short", "HEAD"], cwd: repoPath)
        let currentCommit = currentCommitRes.output.trimmingCharacters(in: .whitespacesAndNewlines)

        let fetchRes = await runner.runSimpleCommand(executable: "/usr/bin/git", args: ["fetch", "--quiet", "origin"], cwd: repoPath)
        if fetchRes.code != 0 {
            toolkitUpdate.currentVersion = runner.toolkitVersion
            toolkitUpdate.currentCommit = currentCommit
            toolkitUpdate.statusMessage = "Offline or unable to reach GitHub remote (\(fetchRes.output.trimmingCharacters(in: .whitespacesAndNewlines)))."
            toolkitUpdate.lastChecked = Date()
            isCheckingToolkitUpdate = false
            return
        }

        let remoteCommitRes = await runner.runSimpleCommand(executable: "/usr/bin/git", args: ["rev-parse", "--short", "origin/main"], cwd: repoPath)
        let behindRes = await runner.runSimpleCommand(executable: "/usr/bin/git", args: ["rev-list", "--count", "HEAD..origin/main"], cwd: repoPath)
        let behind = Int(behindRes.output.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0

        toolkitUpdate.currentVersion = runner.toolkitVersion
        toolkitUpdate.currentCommit = currentCommit
        toolkitUpdate.latestRemoteCommit = remoteCommitRes.output.trimmingCharacters(in: .whitespacesAndNewlines)
        toolkitUpdate.commitsBehind = behind
        toolkitUpdate.lastChecked = Date()

        if behind > 0 {
            let logRes = await runner.runSimpleCommand(executable: "/usr/bin/git", args: ["log", "--oneline", "HEAD..origin/main", "-n", "10"], cwd: repoPath)
            toolkitUpdateLog = "New upstream updates available:\n" + logRes.output
            toolkitUpdate.statusMessage = "\(behind) new update(s) available on origin/main."
        } else {
            toolkitUpdate.statusMessage = "Toolkit engine and curated spyware rules are up to date."
        }
        isCheckingToolkitUpdate = false
    }

    func applyToolkitSelfUpdate() async {
        guard let runner, !isApplyingToolkitUpdate else { return }
        isApplyingToolkitUpdate = true
        toolkitUpdateLog = "Pulling latest Zero-Breach-Toolkit engine & curated IOCs...\n"
        let res = await runner.runSimpleCommand(executable: "/usr/bin/git", args: ["pull", "--ff-only", "origin", "main"], cwd: runner.toolkitPath)
        toolkitUpdateLog += res.output
        await runner.loadToolkitVersion()
        isApplyingToolkitUpdate = false
        await checkToolkitSelfUpdate()
    }

    // MARK: - 3. Active Exploits & Vulnerabilities (CISA KEV Catalog)

    func loadCachedKEV() {
        guard let data = try? Data(contentsOf: Self.kevCacheURL),
              let catalog = try? JSONDecoder().decode(CISAKEVCatalog.self, from: data) else { return }
        kevCatalogVersion = catalog.catalogVersion ?? ""
        kevItems = filterRelevantKEV(catalog.vulnerabilities)
        kevLastUpdated = try? Self.kevCacheURL.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate
    }

    func fetchCISAKEV() async {
        guard !isUpdatingKEV else { return }
        isUpdatingKEV = true
        kevError = nil

        let url = URL(string: "https://www.cisa.gov/sites/default/files/feeds/known_exploited_vulnerabilities.json")!
        do {
            var request = URLRequest(url: url)
            request.timeoutInterval = 20
            request.setValue("ZeroBreachMacApp/1.0", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                throw URLError(.badServerResponse)
            }
            let catalog = try JSONDecoder().decode(CISAKEVCatalog.self, from: data)
            try? data.write(to: Self.kevCacheURL, options: .atomic)
            kevCatalogVersion = catalog.catalogVersion ?? ""
            kevItems = filterRelevantKEV(catalog.vulnerabilities)
            kevLastUpdated = Date()
        } catch {
            kevError = "Could not fetch CISA KEV catalog: \(error.localizedDescription)"
        }
        isUpdatingKEV = false
    }

    private func filterRelevantKEV(_ all: [CISAKEVItem]) -> [CISAKEVItem] {
        let relevant = all.filter { item in
            ThreatLists.isRelevantExploit(vendor: item.vendorProject, product: item.product)
        }
        return relevant.sorted { $0.dateAdded > $1.dateAdded }
    }

    // MARK: - 4. Local Offline macOS Security Posture Audit

    func auditMacPosture() async {
        guard !isAuditingPosture else { return }
        isAuditingPosture = true

        let items: [SecurityPostureItem] = await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                var results: [SecurityPostureItem] = []

                // 1. Full Disk Access (check Safari Bookmarks.plist readability)
                let safariBookmarks = NSHomeDirectory() + "/Library/Safari/Bookmarks.plist"
                let fdaGranted = FileManager.default.isReadableFile(atPath: safariBookmarks)
                results.append(SecurityPostureItem(
                    id: "fda",
                    title: "Full Disk Access (for Zero Breach)",
                    status: fdaGranted ? .good : .warning,
                    detail: fdaGranted
                        ? "Granted — Safari history, tabs, cookies, and protected system records can be scanned."
                        : "Not granted — macOS hides Safari databases from this app, leaving coverage gaps.",
                    recommendation: "Add Zero Breach.app in System Settings → Privacy & Security → Full Disk Access.",
                    settingsURL: "x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles"
                ))

                // 2. System Integrity Protection (SIP)
                let sipOut = Self.syncShell("/usr/bin/csrutil", ["status"])
                let sipOn = sipOut.lowercased().contains("enabled")
                results.append(SecurityPostureItem(
                    id: "sip",
                    title: "System Integrity Protection (SIP)",
                    status: sipOn ? .good : .critical,
                    detail: sipOut.trimmingCharacters(in: .whitespacesAndNewlines),
                    recommendation: sipOn ? "Kernel and system files are protected against tampering." : "Reboot into macOS Recovery and run `csrutil enable` immediately.",
                    settingsURL: nil
                ))

                // 3. Gatekeeper
                let gkOut = Self.syncShell("/usr/sbin/spctl", ["--status"])
                let gkOn = gkOut.lowercased().contains("assessments enabled")
                results.append(SecurityPostureItem(
                    id: "gatekeeper",
                    title: "Gatekeeper App Verification",
                    status: gkOn ? .good : .critical,
                    detail: gkOut.trimmingCharacters(in: .whitespacesAndNewlines),
                    recommendation: gkOn ? "Unsigned or unnotarized apps are blocked by default." : "Re-enable Gatekeeper in Privacy & Security settings.",
                    settingsURL: "x-apple.systempreferences:com.apple.preference.security?General"
                ))

                // 4. FileVault Disk Encryption
                let fvOut = Self.syncShell("/usr/bin/fdesetup", ["status"])
                let fvOn = fvOut.lowercased().contains("filevault is on")
                results.append(SecurityPostureItem(
                    id: "filevault",
                    title: "FileVault Disk Encryption",
                    status: fvOn ? .good : .warning,
                    detail: fvOut.trimmingCharacters(in: .whitespacesAndNewlines),
                    recommendation: fvOn ? "Startup disk is encrypted at rest." : "Enable FileVault to protect local data if your Mac is lost or seized.",
                    settingsURL: "x-apple.systempreferences:com.apple.preference.security?FDE"
                ))

                // 5. Application Firewall
                let fwOut = Self.syncShell("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"])
                let fwOn = fwOut.lowercased().contains("enabled")
                results.append(SecurityPostureItem(
                    id: "firewall",
                    title: "macOS Application Firewall",
                    status: fwOn ? .good : .warning,
                    detail: fwOut.trimmingCharacters(in: .whitespacesAndNewlines),
                    recommendation: fwOn ? "Incoming network connections are filtered." : "Turn on Firewall in System Settings → Network → Firewall.",
                    settingsURL: "x-apple.systempreferences:com.apple.preference.security?Firewall"
                ))

                // 6. XProtect Malware Definitions
                let xpPlist = "/Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Info.plist"
                var xpVersion = "Unknown"
                if let dict = NSDictionary(contentsOfFile: xpPlist), let ver = dict["CFBundleShortVersionString"] as? String {
                    xpVersion = "v\(ver)"
                }
                results.append(SecurityPostureItem(
                    id: "xprotect",
                    title: "Apple XProtect Definitions",
                    status: xpVersion == "Unknown" ? .warning : .good,
                    detail: "Installed version: \(xpVersion)",
                    recommendation: "Keep 'Install Security Responses and system files' enabled in Software Update.",
                    settingsURL: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension"
                ))

                // 7. Lockdown Mode
                let ldmOut = Self.syncShell("/usr/bin/defaults", ["read", ".GlobalPreferences", "LDMGlobalEnabled"])
                let ldmOn = ldmOut.trimmingCharacters(in: .whitespacesAndNewlines) == "1"
                results.append(SecurityPostureItem(
                    id: "lockdown",
                    title: "Apple Lockdown Mode",
                    status: ldmOn ? .good : .warning,
                    detail: ldmOn ? "Enabled — extreme zero-click exploit hardening active." : "Off (standard mode). Recommended if you believe you may be targeted by mercenary spyware.",
                    recommendation: "High-risk users can enable Lockdown Mode in Privacy & Security.",
                    settingsURL: "x-apple.systempreferences:com.apple.preference.security?LockdownMode"
                ))

                // 8–10. Keyboard-injection exposure (USB Rubber Ducky & BadUSB, Phase 0)
                results.append(contentsOf: DevicePosture.items(
                    from: DeviceInventory.scan(),
                    isAppleSilicon: DeviceInventory.isAppleSilicon,
                    backgroundStatus: SMAppService.loginItem(identifier: DeviceGuard.helperBundleID).status
                ))

                continuation.resume(returning: results)
            }
        }

        let verOut = await (runner?.runSimpleCommand(executable: "/usr/bin/sw_vers", args: ["-productVersion"]).output ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        macOSVersionString = verOut.isEmpty ? ProcessInfo.processInfo.operatingSystemVersionString : "macOS \(verOut)"
        postureItems = items
        hasFullDiskAccess = items.first(where: { $0.id == "fda" })?.status == .good
        isAuditingPosture = false
    }

    func checkPendingMacOSUpdates() async {
        guard let runner, !isCheckingSoftwareUpdates else { return }
        isCheckingSoftwareUpdates = true
        pendingSecurityUpdates = "Checking Apple Software Update..."
        let res = await runner.runSimpleCommand(executable: "/usr/sbin/softwareupdate", args: ["-l"])
        let out = res.output.trimmingCharacters(in: .whitespacesAndNewlines)
        if out.lowercased().contains("no new software available") {
            pendingSecurityUpdates = "Your Mac is up to date — no pending macOS security updates."
        } else if out.isEmpty {
            pendingSecurityUpdates = "Unable to check updates (check network connection)."
        } else {
            pendingSecurityUpdates = out
        }
        isCheckingSoftwareUpdates = false
    }

    nonisolated private static func syncShell(_ exec: String, _ args: [String]) -> String {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: exec)
        proc.arguments = args
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = pipe
        do {
            try proc.run()
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            proc.waitUntilExit()
            return String(data: data, encoding: .utf8) ?? ""
        } catch {
            return error.localizedDescription
        }
    }

    func openSystemSettings(_ urlString: String) {
        if let url = URL(string: urlString) {
            NSWorkspace.shared.open(url)
        }
    }
}
