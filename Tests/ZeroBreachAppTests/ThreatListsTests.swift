import XCTest
@testable import ZeroBreachApp

final class ThreatListsTests: XCTestCase {
    func testUpdatesAndScansAgreeOnNewestLists() {
        for newest in [true, false] {
            XCTAssertEqual(ThreatLists.updateArguments(script: "s", newest: newest).contains("--latest"), newest)
            XCTAssertEqual(ThreatLists.scanArguments(newest: newest, builtInOnly: false).contains("--latest"), newest)
        }
        XCTAssertEqual(ThreatLists.scanArguments(newest: true, builtInOnly: true), ["--no-feeds"])
    }

    func testKnownGoodListsAreNotCounted() {
        XCTAssertFalse(ThreatLists.isIndicatorList(["category": "known-good"]))
        XCTAssertTrue(ThreatLists.isIndicatorList(["category": "mercenary"]))
        XCTAssertTrue(ThreatLists.isIndicatorList([:]))
    }

    func testExploitFilterSkipsCiscoIOS() {
        XCTAssertFalse(ThreatLists.isRelevantExploit(vendor: "Cisco", product: "IOS and IOS XE Software"))
        XCTAssertFalse(ThreatLists.isRelevantExploit(vendor: "Google", product: "Android"))
        XCTAssertTrue(ThreatLists.isRelevantExploit(vendor: "Apple", product: "iOS and iPadOS"))
        XCTAssertTrue(ThreatLists.isRelevantExploit(vendor: "Google", product: "Chromium V8"))
        XCTAssertTrue(ThreatLists.isRelevantExploit(vendor: "Mozilla", product: "Firefox and Thunderbird"))
        XCTAssertTrue(ThreatLists.isRelevantExploit(vendor: "WebKitGTK", product: "WebKitGTK"))
    }

    func testVersionComparison() {
        XCTAssertTrue(AppUpdate.isNewer("1.1.10", than: "1.1.9"))
        XCTAssertTrue(AppUpdate.isNewer("2.0.0", than: "1.9.9"))
        for bad in ["1.1.1", "1.1.0", "", "v2.0.0", "2.0", "2.0.0-beta", "2..0", "99999.0.0"] {
            XCTAssertFalse(AppUpdate.isNewer(bad, than: "1.1.1"), bad)
        }
    }
}
