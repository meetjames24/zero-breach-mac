import Foundation

// MARK: - Shared stores (app + Guard helper)
//
// Plain JSON files in ~/Library/Application Support/ZeroBreachApp, shared by the main
// app and the background Guard helper (same user, no sandbox). They hold device names,
// IDs and alert reasons only. Never anything typed. Nothing here leaves the Mac.

public enum GuardPaths {
    public static let directory: URL = {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        let dir = appSupport.appendingPathComponent("ZeroBreachApp", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    public static var seenDevices: URL { directory.appendingPathComponent("seen_input_devices.json") }
    public static var trustedDevices: URL { directory.appendingPathComponent("trusted_input_devices.json") }
    public static var alerts: URL { directory.appendingPathComponent("guard_alerts.json") }
}

/// Cross-process change signals (DistributedNotificationCenter). Carry no data.
public enum GuardNotifications {
    public static let alertsChanged = Notification.Name("org.zerobreach.guard.alertsChanged")
    public static let trustChanged = Notification.Name("org.zerobreach.guard.trustChanged")
    /// Asks a running Zero Breach window to switch to the USB & Keyboard Guard page.
    public static let showGuardPage = Notification.Name("org.zerobreach.guard.showGuardPage")

    public static func post(_ name: Notification.Name) {
        DistributedNotificationCenter.default().postNotificationName(name, object: nil, userInfo: nil, deliverImmediately: true)
    }
}

enum JSONFile {
    static func load<T: Decodable>(_ type: T.Type, from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(type, from: data)
    }

    static func save<T: Encodable>(_ value: T, to url: URL) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(value) {
            try? data.write(to: url, options: [.atomic])
        }
    }
}

// MARK: First-Seen History

/// Remembers when each device identity was first seen.
public enum DeviceSeenStore {
    public static func load(from url: URL = GuardPaths.seenDevices) -> [String: Date] {
        JSONFile.load([String: Date].self, from: url) ?? [:]
    }

    public static func save(_ seen: [String: Date], to url: URL = GuardPaths.seenDevices) {
        JSONFile.save(seen, to: url)
    }

    /// Records any devices not seen before. Returns the set of identity keys that were new.
    @discardableResult
    public static func record(_ devices: [InputDevice], at date: Date = Date(), url: URL = GuardPaths.seenDevices) -> Set<String> {
        var seen = load(from: url)
        var fresh: Set<String> = []
        for d in devices where !d.facts.builtIn {
            let key = d.facts.identityKey
            if seen[key] == nil {
                seen[key] = date
                fresh.insert(key)
            }
        }
        if !fresh.isEmpty { save(seen, to: url) }
        return fresh
    }
}

// MARK: Trusted Devices

public struct TrustedDevice: Codable, Equatable, Identifiable, Sendable {
    public var id: String { identityKey }
    public let identityKey: String
    public let name: String
    public let transport: String
    public let ids: String
    public let trustedAt: Date

    public init(identityKey: String, name: String, transport: String, ids: String, trustedAt: Date) {
        self.identityKey = identityKey
        self.name = name
        self.transport = transport
        self.ids = ids
        self.trustedAt = trustedAt
    }

    public init(facts: DeviceFacts, at date: Date = Date()) {
        self.init(identityKey: facts.identityKey, name: facts.name, transport: facts.transportLabel,
                  ids: facts.idString, trustedAt: date)
    }
}

public enum TrustStore {
    public static func load(from url: URL = GuardPaths.trustedDevices) -> [TrustedDevice] {
        (JSONFile.load([TrustedDevice].self, from: url) ?? [])
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public static func isTrusted(_ facts: DeviceFacts, url: URL = GuardPaths.trustedDevices) -> Bool {
        load(from: url).contains { $0.identityKey == facts.identityKey }
    }

    public static func trust(_ device: TrustedDevice, url: URL = GuardPaths.trustedDevices) {
        var all = load(from: url).filter { $0.identityKey != device.identityKey }
        all.append(device)
        JSONFile.save(all, to: url)
    }

    public static func untrust(identityKey: String, url: URL = GuardPaths.trustedDevices) {
        JSONFile.save(load(from: url).filter { $0.identityKey != identityKey }, to: url)
    }
}

// MARK: Alert Log

public struct GuardAlert: Codable, Equatable, Identifiable, Sendable {
    public let id: UUID
    public let date: Date
    public let deviceName: String
    public let manufacturer: String
    public let transport: String
    public let ids: String
    public let identityKey: String
    public let level: DeviceRiskLevel
    public let reasons: [String]
    public var acknowledged: Bool

    public init(id: UUID = UUID(), date: Date, facts: DeviceFacts, assessment: DeviceAssessment, acknowledged: Bool = false) {
        self.id = id
        self.date = date
        self.deviceName = facts.name
        self.manufacturer = facts.manufacturer
        self.transport = facts.transportLabel
        self.ids = facts.idString
        self.identityKey = facts.identityKey
        self.level = assessment.level
        self.reasons = assessment.reasons
        self.acknowledged = acknowledged
    }
}

public enum AlertLog {
    public static let maxEntries = 200

    /// Newest first.
    public static func load(from url: URL = GuardPaths.alerts) -> [GuardAlert] {
        (JSONFile.load([GuardAlert].self, from: url) ?? []).sorted { $0.date > $1.date }
    }

    public static func append(_ alert: GuardAlert, url: URL = GuardPaths.alerts) {
        var all = load(from: url)
        all.insert(alert, at: 0)
        JSONFile.save(Array(all.prefix(maxEntries)), to: url)
    }

    public static func acknowledgeAll(url: URL = GuardPaths.alerts) {
        let all = load(from: url).map { a -> GuardAlert in var a = a; a.acknowledged = true; return a }
        JSONFile.save(all, to: url)
    }

    public static func acknowledge(id: UUID, url: URL = GuardPaths.alerts) {
        let all = load(from: url).map { a -> GuardAlert in
            var a = a
            if a.id == id { a.acknowledged = true }
            return a
        }
        JSONFile.save(all, to: url)
    }

    public static func clear(url: URL = GuardPaths.alerts) {
        JSONFile.save([GuardAlert](), to: url)
    }
}
