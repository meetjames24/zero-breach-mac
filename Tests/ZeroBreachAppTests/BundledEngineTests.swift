import XCTest
@testable import ZeroBreachApp

final class BundledEngineTests: XCTestCase {
    private var tmp: URL!

    override func setUpWithError() throws {
        tmp = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: tmp.appendingPathComponent("src/scan"), withIntermediateDirectories: true)
        try "x".write(to: tmp.appendingPathComponent("src/scan/zero-breach-toolkit.py"), atomically: true, encoding: .utf8)
    }

    override func tearDown() { try? FileManager.default.removeItem(at: tmp) }

    func testNoBundledEngineMeansNil() {
        XCTAssertNil(BundledEngine.install(from: tmp.appendingPathComponent("src"), into: tmp.appendingPathComponent("out")))
    }

    func testCopiesOnceAndKeepsUpdates() throws {
        let src = tmp.appendingPathComponent("src"), out = tmp.appendingPathComponent("out")
        try "abc123\n".write(to: src.appendingPathComponent("ENGINE_COMMIT"), atomically: true, encoding: .utf8)
        let path = try XCTUnwrap(BundledEngine.install(from: src, into: out))
        XCTAssertEqual(path, out.appendingPathComponent("abc123").path)
        let script = URL(fileURLWithPath: path).appendingPathComponent("scan/zero-breach-toolkit.py")
        try "updated".write(to: script, atomically: true, encoding: .utf8)
        XCTAssertEqual(BundledEngine.install(from: src, into: out), path)
        XCTAssertEqual(try String(contentsOf: script, encoding: .utf8), "updated")
    }

    func testRejectsUnsafeCommitName() throws {
        let src = tmp.appendingPathComponent("src")
        try "../evil".write(to: src.appendingPathComponent("ENGINE_COMMIT"), atomically: true, encoding: .utf8)
        XCTAssertNil(BundledEngine.install(from: src, into: tmp.appendingPathComponent("out")))
    }
}
