import XCTest
@testable import GuardCore

final class GuardPhase1Tests: XCTestCase {

    private func keyboard(_ name: String = "USB Keyboard", serial: String = "",
                          usb: Set<USBInterfaceKind> = [.hid]) -> DeviceFacts {
        DeviceFacts(name: name, manufacturer: "Generic", vendorID: 0x1234, productID: 0x0001, serial: serial,
                    transport: "USB", builtIn: false, roles: [.keyboard], usbInterfaces: usb)
    }

    private func device(_ facts: DeviceFacts) -> InputDevice {
        InputDevice(id: facts.identityKey, facts: facts, assessment: DeviceRiskScorer.assess(facts))
    }

    private var tempDir: URL!

    override func setUpWithError() throws {
        tempDir = FileManager.default.temporaryDirectory.appendingPathComponent("zb-guard-tests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: tempDir, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        try? FileManager.default.removeItem(at: tempDir)
    }

    // MARK: Arrival scoring

    func testTrustedKeyboardDoesNotAlert() {
        XCTAssertNil(DeviceRiskScorer.assessArrival(keyboard(), context: ArrivalContext(isTrusted: true)))
    }

    func testBuiltInAndNonKeyboardsDoNotAlert() {
        var builtIn = keyboard(); builtIn.builtIn = true
        XCTAssertNil(DeviceRiskScorer.assessArrival(builtIn, context: ArrivalContext()))
        var mouse = keyboard(); mouse.roles = [.pointer]
        XCTAssertNil(DeviceRiskScorer.assessArrival(mouse, context: ArrivalContext(isFirstEverSeen: true)))
    }

    func testKnownButUntrustedKeyboardIsLow() throws {
        let a = try XCTUnwrap(DeviceRiskScorer.assessArrival(keyboard(), context: ArrivalContext()))
        XCTAssertEqual(a.level, .low)
        XCTAssertTrue(a.reasons.contains { $0.contains("haven't marked it as trusted") })
    }

    func testFirstEverKeyboardIsMedium() throws {
        let a = try XCTUnwrap(DeviceRiskScorer.assessArrival(keyboard(), context: ArrivalContext(isFirstEverSeen: true)))
        XCTAssertEqual(a.level, .medium)
    }

    func testScreenLockedArrivalIsHigh() throws {
        let a = try XCTUnwrap(DeviceRiskScorer.assessArrival(keyboard(), context: ArrivalContext(screenLocked: true)))
        XCTAssertEqual(a.level, .high)
        XCTAssertTrue(a.reasons.first!.contains("screen was locked"))
    }

    func testNewNetworkInterfaceIsHigh() throws {
        let a = try XCTUnwrap(DeviceRiskScorer.assessArrival(keyboard(), context: ArrivalContext(newNetworkInterfaces: ["en9"])))
        XCTAssertEqual(a.level, .high)
        XCTAssertTrue(a.reasons.first!.contains("en9"))
    }

    func testStaticHighRiskCarriesThrough() throws {
        let a = try XCTUnwrap(DeviceRiskScorer.assessArrival(keyboard(usb: [.hid, .storage]), context: ArrivalContext()))
        XCTAssertEqual(a.level, .high)
        XCTAssertTrue(a.reasons.contains { $0.contains("storage drive") })
    }

    // MARK: Watcher diff

    func testArrivalsOnlyIncludeNewUntrustedKeyboards() {
        let old = keyboard("Old Keyboard", serial: "1")
        let new = keyboard("New Keyboard", serial: "2")
        let trustedNew = keyboard("Trusted Keyboard", serial: "3")
        var mouse = keyboard("New Mouse", serial: "4"); mouse.roles = [.pointer]

        let arrivals = DeviceWatcher.arrivals(
            previousKeys: [old.identityKey],
            current: [device(old), device(new), device(trustedNew), device(mouse)],
            date: Date(), trustedKeys: [trustedNew.identityKey], firstEverKeys: [new.identityKey],
            screenLocked: false, newNetworkInterfaces: []
        )
        XCTAssertEqual(arrivals.map(\.device.facts.name), ["New Keyboard"])
        XCTAssertEqual(arrivals.first?.assessment.level, .medium)
        XCTAssertTrue(arrivals.first?.context.isFirstEverSeen ?? false)
    }

    func testReplugOfUntrustedKeyboardAlertsAgain() {
        let kb = keyboard()
        // Unplugged: previous set no longer contains it, so plugging back in is an arrival.
        let arrivals = DeviceWatcher.arrivals(previousKeys: [], current: [device(kb)], date: Date(),
                                              trustedKeys: [], firstEverKeys: [], screenLocked: false,
                                              newNetworkInterfaces: [])
        XCTAssertEqual(arrivals.count, 1)
        XCTAssertEqual(arrivals.first?.assessment.level, .low)
    }

    // MARK: Stores

    func testTrustStoreRoundTrip() {
        let url = tempDir.appendingPathComponent("trusted.json")
        let kb = keyboard(serial: "A")
        XCTAssertFalse(TrustStore.isTrusted(kb, url: url))
        TrustStore.trust(TrustedDevice(facts: kb), url: url)
        TrustStore.trust(TrustedDevice(facts: kb), url: url)   // no duplicates
        XCTAssertTrue(TrustStore.isTrusted(kb, url: url))
        XCTAssertEqual(TrustStore.load(from: url).count, 1)
        TrustStore.untrust(identityKey: kb.identityKey, url: url)
        XCTAssertFalse(TrustStore.isTrusted(kb, url: url))
    }

    func testAlertLogNewestFirstAcknowledgeAndCap() {
        let url = tempDir.appendingPathComponent("alerts.json")
        let kb = keyboard()
        let a = DeviceAssessment(level: .medium, reasons: ["x"])
        let older = GuardAlert(date: Date(timeIntervalSince1970: 1_000), facts: kb, assessment: a)
        let newer = GuardAlert(date: Date(timeIntervalSince1970: 2_000), facts: kb, assessment: a)
        AlertLog.append(older, url: url)
        AlertLog.append(newer, url: url)
        XCTAssertEqual(AlertLog.load(from: url).map(\.id), [newer.id, older.id])

        AlertLog.acknowledge(id: older.id, url: url)
        XCTAssertEqual(AlertLog.load(from: url).filter { !$0.acknowledged }.map(\.id), [newer.id])
        AlertLog.acknowledgeAll(url: url)
        XCTAssertTrue(AlertLog.load(from: url).allSatisfy(\.acknowledged))

        for i in 0..<(AlertLog.maxEntries + 10) {
            AlertLog.append(GuardAlert(date: Date(timeIntervalSince1970: Double(3_000 + i)), facts: kb, assessment: a), url: url)
        }
        XCTAssertEqual(AlertLog.load(from: url).count, AlertLog.maxEntries)

        AlertLog.clear(url: url)
        XCTAssertTrue(AlertLog.load(from: url).isEmpty)
    }

    func testSeenStoreReportsOnlyNewDevices() {
        let url = tempDir.appendingPathComponent("seen.json")
        let kb = device(keyboard(serial: "S1"))
        XCTAssertEqual(DeviceSeenStore.record([kb], url: url), [kb.facts.identityKey])
        XCTAssertEqual(DeviceSeenStore.record([kb], url: url), [])
    }

    func testWiredInterfaceListOnlyHasEthernetStyleNames() {
        XCTAssertTrue(DeviceWatcher.wiredNetworkInterfaces().allSatisfy { $0.hasPrefix("en") })
    }
}
