import Foundation

/// The scanner engine and Python that ship inside the downloadable app.
///
/// A signed app must never change on disk, but the engine updates its threat data and
/// itself. So the bundled engine is copied to Application Support and run from there.
/// Builds without a bundled engine (a plain source build) return nil and behave as before.
enum BundledEngine {
    static func installedToolkitPath() -> String? {
        guard let resources = Bundle.main.resourceURL,
              let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
        else { return nil }
        return install(from: resources.appendingPathComponent("Zero-Breach-Toolkit"),
                       into: support.appendingPathComponent("ZeroBreachApp/engine"))
    }

    /// Copies `source` into `root/<commit>` once, and returns that folder's path.
    static func install(from source: URL, into root: URL) -> String? {
        let fm = FileManager.default
        guard let raw = try? String(contentsOf: source.appendingPathComponent("ENGINE_COMMIT"), encoding: .utf8)
        else { return nil }
        let commit = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !commit.isEmpty, commit.allSatisfy({ $0.isASCII && ($0.isLetter || $0.isNumber) }) else { return nil }

        let dest = root.appendingPathComponent(commit)
        if isComplete(dest) { return dest.path }
        // Copy to a temporary name first, so an interrupted copy is never mistaken for a full one.
        let partial = root.appendingPathComponent(".partial-" + UUID().uuidString)
        do {
            try fm.createDirectory(at: root, withIntermediateDirectories: true)
            try fm.copyItem(at: source, to: partial)
            if !fm.fileExists(atPath: dest.path) {
                try fm.moveItem(at: partial, to: dest)
            }
        } catch {
            try? fm.removeItem(at: partial)
        }
        // If the copy failed, the read-only bundled engine can still scan.
        return isComplete(dest) ? dest.path : source.path
    }

    private static func isComplete(_ folder: URL) -> Bool {
        FileManager.default.fileExists(atPath: folder.appendingPathComponent("scan/zero-breach-toolkit.py").path)
    }

    static func pythonPath() -> String? {
        #if arch(arm64)
        let arch = "arm64"
        #else
        let arch = "x86_64"
        #endif
        guard let path = Bundle.main.resourceURL?.appendingPathComponent("Python/\(arch)/bin/python3.12").path,
              FileManager.default.isExecutableFile(atPath: path) else { return nil }
        return path
    }
}
