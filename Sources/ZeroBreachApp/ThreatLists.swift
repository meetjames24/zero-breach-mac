import Foundation

/// Rules for which threat lists the engine uses. Kept free of UI so they can be tested.
enum ThreatLists {
    private static let newestKey = "useNewestLists"

    /// On (default): follow each publisher's current list. Off: only the copies reviewed for this engine.
    /// Updates and scans must agree: a scan without `--latest` refuses any list newer than its reviewed copy.
    static var useNewest: Bool {
        get { UserDefaults.standard.object(forKey: newestKey) as? Bool ?? true }
        set { UserDefaults.standard.set(newValue, forKey: newestKey) }
    }

    static func updateArguments(script: String, newest: Bool) -> [String] {
        ["-X", "utf8", script, "--update", "--no-banner"] + (newest ? ["--latest"] : [])
    }

    static func scanArguments(newest: Bool, builtInOnly: Bool) -> [String] {
        builtInOnly ? ["--no-feeds"] : (newest ? ["--latest"] : [])
    }

    /// Splits the engine's manifest into real indicator lists and the "known-good" lists,
    /// which only prevent false alarms and must not be counted as spyware clues.
    static func isIndicatorList(_ entry: [String: Any]) -> Bool {
        (entry["category"] as? String) != "known-good"
    }

    /// Apple, Safari/WebKit, Chrome and Firefox only. Whole vendor names, so Cisco IOS never matches.
    static func isRelevantExploit(vendor: String, product: String) -> Bool {
        let v = vendor.lowercased(), p = product.lowercased()
        return v == "apple" || p.contains("webkit") || p.contains("safari")
            || (v == "google" && p.contains("chrom"))
            || (v == "mozilla" && p.contains("firefox"))
    }
}

/// Tells owners of the downloaded app that a newer version exists. Source builds never check.
enum AppUpdate {
    static let endpoint = URL(string: "https://meetjames.com/zerobreach/version")!
    static let page = URL(string: "https://meetjames.com/zerobreach")!

    static var currentVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    }

    static var isDownloadedBuild: Bool { BundledEngine.pythonPath() != nil }

    static func parse(_ version: String) -> [Int]? {
        let parts = version.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 3, parts.allSatisfy({ (1...4).contains($0.count) && $0.allSatisfy { $0.isASCII && $0.isNumber } })
        else { return nil }
        return parts.compactMap { Int($0) }
    }

    /// Anything malformed counts as "not newer".
    static func isNewer(_ candidate: String, than current: String) -> Bool {
        guard let a = parse(candidate), let b = parse(current) else { return false }
        return b.lexicographicallyPrecedes(a)
    }

    /// The newest version's number, or nil on any failure. Sends nothing about this Mac.
    static func fetchLatest() async -> String? {
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 15)
        request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
        request.httpShouldHandleCookies = false
        guard let (data, response) = try? await URLSession.shared.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count < 2000,
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let version = object["version"] as? String, parse(version) != nil else { return nil }
        return version
    }
}
