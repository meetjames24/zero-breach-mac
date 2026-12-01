import Foundation

// MARK: - Navigation

enum SidebarItem: String, CaseIterable, Identifiable {
    case dashboard = "Home"
    case scan = "Check Device"
    case reports = "Reports"
    case updates = "Updates & Exploits"
    case defense = "Mac Protection"
    case usbGuard = "USB & Keyboard Guard"
    case help = "Help & Guides"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .dashboard: return "house.fill"
        case .scan: return "shield.lefthalf.filled"
        case .reports: return "doc.richtext.fill"
        case .updates: return "arrow.triangle.2.circlepath.circle.fill"
        case .defense: return "lock.shield.fill"
        case .usbGuard: return "keyboard.fill"
        case .help: return "lifepreserver.fill"
        }
    }
}

// MARK: - Scan Configuration

enum ScanMode: String, CaseIterable, Identifiable {
    case quick = "Quick Scan"
    case standard = "Standard Scan"
    case full = "Full Scan"
    case browser = "Browsers Only"
    case targeted = "Targeted Files / Folders"
    case phone = "Phone / Backup"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .quick: return "Fastest — checks browsers, startup items & host records; skips heavy file hashing."
        case .standard: return "Recommended — checks browsers, candidate file hashes & host startup (~15 min)."
        case .full: return "Deepest — adds raw desktop app web caches & all file types in usual roots."
        case .browser: return "Checks Chrome, Safari, Brave, Firefox & Chromium desktop app profiles."
        case .targeted: return "Inspect specific files, USB drives, downloads, or folders."
        case .phone: return "Analyze an AndroidQF collection, iPhone backup, filesystem, or sysdiagnose."
        }
    }

    var icon: String {
        switch self {
        case .quick: return "bolt.shield.fill"
        case .standard: return "desktopcomputer"
        case .full: return "externaldrive.badge.checkmark"
        case .browser: return "safari.fill"
        case .targeted: return "folder.badge.questionmark"
        case .phone: return "iphone.gen3"
        }
    }
}

enum PhoneInputKind: String, CaseIterable, Identifiable {
    case autoBackup = "AndroidQF / iPhone Backup"
    case iosFilesystem = "iPhone Filesystem Folder"
    case iosSysdiagnose = "iPhone Sysdiagnose (Folder / TAR)"

    var id: String { rawValue }
}

struct ScanConfiguration {
    var mode: ScanMode = .quick
    var targets: [String] = []
    var phonePath: String = ""
    var phoneInputKind: PhoneInputKind = .autoBackup
    var encryptedBackup: Bool = false
    var backupPassword: String = ""
    var customIOCPaths: [String] = []
    var useBuiltInOnly: Bool = false
    var usePatterns: Bool = false
    var exportEvidenceBundle: Bool = false
    var evidenceBundlePath: String = ""
}

// MARK: - Auto-Update Policy

enum AutoUpdateInterval: String, CaseIterable, Identifiable {
    case manual = "Manual Only"
    case daily = "Daily (Every 24h)"
    case weekly = "Weekly (Every 7d)"

    var id: String { rawValue }

    var seconds: TimeInterval? {
        switch self {
        case .manual: return nil
        case .daily: return 86_400
        case .weekly: return 604_800
        }
    }
}

// MARK: - Toolkit Report JSON Schema (v1.6)

struct ToolkitReport: Codable, Identifiable {
    var id: String { "\(timestamp)-\(completedAt ?? "")" }
    let schemaVersion: String?
    let tool: ToolInfo?
    let timestamp: String
    let completedAt: String?
    let scanState: String?
    let exitCode: Int?
    let doctrineLine: String?
    let iocSet: IOCSetInfo?
    let modules: [String: ModuleReport]?
    let verdict: VerdictInfo?
    let coverage: CoverageInfo?
    let mustRelay: [RelayItem]?
    let nextSteps: [NextStepItem]?
    let worthALook: [LeadItem]?
    let scope: ScopeInfo?

    enum CodingKeys: String, CodingKey {
        case schemaVersion = "schema_version"
        case tool, timestamp, modules, verdict, coverage, scope
        case completedAt = "completed_at"
        case scanState = "scan_state"
        case exitCode = "exit_code"
        case doctrineLine = "doctrine_line"
        case iocSet = "ioc_set"
        case mustRelay = "must_relay"
        case nextSteps = "next_steps"
        case worthALook = "worth_a_look"
    }
}

struct ToolInfo: Codable {
    let name: String?
    let version: String?
}

struct IOCSetInfo: Codable {
    let count: Int?
    let ageDays: Int?
    let stale: Bool?
    let feeds: FeedsSummary?

    enum CodingKeys: String, CodingKey {
        case count, stale, feeds
        case ageDays = "age_days"
    }
}

struct FeedsSummary: Codable {
    let cache: String?
    let downloaded: Bool?
    let loaded: [LoadedFeedInfo]?
    let refused: [RefusedFeed]?
    let missing: [String]?
}

struct LoadedFeedInfo: Codable, Identifiable {
    var id: String { feedId ?? UUID().uuidString }
    let feedId: String?
    let indicators: Int?
    let ageDays: Int?
    let stale: Bool?
    let revision: String?
    let fetchedUtc: String?
    let checkedUtc: String?

    enum CodingKeys: String, CodingKey {
        case indicators, stale, revision
        case feedId = "id"
        case ageDays = "age_days"
        case fetchedUtc = "fetched_utc"
        case checkedUtc = "checked_utc"
    }
}

struct RefusedFeed: Codable, Identifiable {
    var id: String { "\(name ?? "")-\(reason ?? "")" }
    let name: String?
    let reason: String?
}

struct ModuleReport: Codable, Identifiable {
    var id: String { name ?? UUID().uuidString }
    let name: String?
    let status: String?
    let checked: Int?
    let skipped: Int?
    let hits: [FindingHit]?
    let notes: [String]?
    let inapplicableReason: String?

    enum CodingKeys: String, CodingKey {
        case name, status, checked, skipped, hits, notes
        case inapplicableReason = "inapplicable_reason"
    }
}

struct FindingHit: Codable, Identifiable {
    var id: String { "\(indicator ?? "")-\(location ?? "")-\(observed ?? "")-\(artifact ?? "")" }
    let indicator: String?
    let kind: String?
    let grade: String?
    let evidenceGrade: String?
    let location: String?
    let detail: String?
    let observed: String?
    let profile: String?
    let source: String?
    let family: String?
    let artifact: String?
    let withdrawn: Bool?

    var effectiveGrade: String {
        evidenceGrade ?? grade ?? "unknown"
    }

    enum CodingKeys: String, CodingKey {
        case indicator, kind, grade, location, detail, observed, profile, source, family, artifact, withdrawn
        case evidenceGrade = "evidence_grade"
    }
}

struct VerdictInfo: Codable {
    let status: String?
    let hitsTotal: Int?
    let findingsTotal: Int?
    let referencesTotal: Int?
    let withdrawnTotal: Int?
    let gaps: [String]?

    enum CodingKeys: String, CodingKey {
        case status, gaps
        case hitsTotal = "hits_total"
        case findingsTotal = "findings_total"
        case referencesTotal = "references_total"
        case withdrawnTotal = "withdrawn_total"
    }
}

struct CoverageInfo: Codable {
    let notChecked: [NotCheckedItem]?

    enum CodingKeys: String, CodingKey {
        case notChecked = "not_checked"
    }
}

struct NotCheckedItem: Codable, Identifiable {
    var id: String { "\(module ?? "")-\(check ?? "")-\(reason ?? "")" }
    let module: String?
    let check: String?
    let reason: String?
}

struct RelayItem: Codable, Identifiable {
    var id: String { itemId ?? text }
    let itemId: String?
    let text: String

    enum CodingKeys: String, CodingKey {
        case itemId = "id"
        case text
    }
}

struct NextStepItem: Codable, Identifiable {
    var id: String { itemId ?? text }
    let itemId: String?
    let text: String
    let links: [String]?

    enum CodingKeys: String, CodingKey {
        case itemId = "id"
        case text, links
    }
}

struct LeadItem: Codable, Identifiable {
    var id: String { "\(what ?? "")-\(location ?? "")-\(observed ?? "")" }
    let what: String?
    let location: String?
    let observed: String?
}

struct ScopeInfo: Codable {
    let scanType: String?
    let targets: [String]?
    let phone: Bool?
    let hostPlatform: String?
    let cancelled: Bool?

    enum CodingKeys: String, CodingKey {
        case targets, phone, cancelled
        case scanType = "scan_type"
        case hostPlatform = "host_platform"
    }
}

// MARK: - Saved Report Record

struct SavedReportRecord: Identifiable, Hashable {
    let id: String
    let date: Date
    let jsonURL: URL
    let textURL: URL?
    let shareURL: URL?
    let verdictStatus: String
    let hitsTotal: Int
    let gapsCount: Int
    let scanType: String
    let indicatorCount: Int

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: SavedReportRecord, rhs: SavedReportRecord) -> Bool {
        lhs.id == rhs.id
    }
}

// MARK: - Threat Feed Manifest

struct FeedEntryInfo: Identifiable {
    let id: String
    let filename: String
    let sha256: String
    let count: Int
    let downloadedAt: String
}

// MARK: - Security Posture Check

enum PostureStatus: String {
    case good = "Protected"
    case warning = "Needs Attention"
    case critical = "At Risk"
    case unknown = "Unknown"
}

struct SecurityPostureItem: Identifiable {
    let id: String
    let title: String
    let status: PostureStatus
    let detail: String
    let recommendation: String
    let settingsURL: String?
}

// MARK: - CISA Known Exploited Vulnerabilities (KEV)

struct CISAKEVCatalog: Codable {
    let catalogVersion: String?
    let dateReleased: String?
    let count: Int?
    let vulnerabilities: [CISAKEVItem]
}

struct CISAKEVItem: Codable, Identifiable {
    var id: String { cveID }
    let cveID: String
    let vendorProject: String
    let product: String
    let vulnerabilityName: String
    let dateAdded: String
    let shortDescription: String
    let requiredAction: String
    let dueDate: String
    let knownRansomwareCampaignUse: String?
}

// MARK: - Toolkit Update Status

struct ToolkitUpdateInfo {
    var currentVersion: String = "Unknown"
    var currentCommit: String = ""
    var latestRemoteCommit: String = ""
    var commitsBehind: Int = 0
    var latestReleaseTag: String? = nil
    var lastChecked: Date? = nil
    var statusMessage: String = "Not checked yet"
    var updateAvailable: Bool { commitsBehind > 0 }
}
