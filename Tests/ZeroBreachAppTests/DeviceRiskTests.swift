import XCTest
@testable import ZeroBreachApp
@testable import GuardCore

final class DeviceRiskTests: XCTestCase {

    private func device(
        name: String = "USB Keyboard",
        manufacturer: String = "Generic",
        vendorID: Int? = 0x1234,
        productID: Int? = 0x0001,
        transport: String = "USB",
        builtIn: Bool = false,
        roles: Set<DeviceRole> = [.keyboard],
        usb: Set<USBInterfaceKind> = [.hid]
    ) -> DeviceFacts {
        DeviceFacts(name: name, manufacturer: manufacturer, vendorID: vendorID, productID: productID,
                    serial: "", transport: transport, builtIn: builtIn, roles: roles, usbInterfaces: usb)
    }

    // MARK: Interface & role mapping

    func testInterfaceClassMapping() {
        XCTAssertEqual(USBInterfaceKind.from(interfaceClass: 0x03, subclass: 1), .hid)
        XCTAssertEqual(USBInterfaceKind.from(interfaceClass: 0x08, subclass: 6), .storage)
        XCTAssertEqual(USBInterfaceKind.from(interfaceClass: 0x02, subclass: 0x02), .serial)
        XCTAssertEqual(USBInterfaceKind.from(interfaceClass: 0x02, subclass: 0x06), .network)
        XCTAssertEqual(USBInterfaceKind.from(interfaceClass: 0x02, subclass: 0x0D), .network)
        XCTAssertEqual(USBInterfaceKind.from(interfaceClass: 0xE0, subclass: 0x01), .network)
        XCTAssertEqual(USBInterfaceKind.from(interfaceClass: 0xEF, subclass: 0x04), .network)
        XCTAssertEqual(USBInterfaceKind.from(interfaceClass: 0xEF, subclass: 0x02), .other) // IAD, e.g. webcams
        XCTAssertEqual(USBInterfaceKind.from(interfaceClass: 0x0A, subclass: 0), .other)    // CDC data
    }

    func testRoleMapping() {
        XCTAssertEqual(DeviceRole.from(usagePage: 1, usage: 6), .keyboard)
        XCTAssertEqual(DeviceRole.from(usagePage: 1, usage: 7), .keyboard)
        XCTAssertEqual(DeviceRole.from(usagePage: 1, usage: 2), .pointer)
        XCTAssertEqual(DeviceRole.from(usagePage: 13, usage: 5), .touch)
        XCTAssertEqual(DeviceRole.from(usagePage: 12, usage: 1), .mediaKeys)
        XCTAssertEqual(DeviceRole.from(usagePage: 0xFF00, usage: 3), .other)
    }

    // MARK: Scoring

    func testBuiltInKeyboardIsBuiltIn() {
        let a = DeviceRiskScorer.assess(device(name: "Apple Internal Keyboard / Trackpad", manufacturer: "Apple",
                                               transport: "FIFO", builtIn: true, usb: []))
        XCTAssertEqual(a.level, .builtIn)
    }

    func testPlainExternalKeyboardIsLow() {
        let a = DeviceRiskScorer.assess(device())
        XCTAssertEqual(a.level, .low)
        XCTAssertTrue(a.reasons.last!.contains("Can type"))
    }

    func testMouseCannotType() {
        let a = DeviceRiskScorer.assess(device(name: "USB Mouse", roles: [.pointer]))
        XCTAssertEqual(a.level, .none)
    }

    func testKeyboardPlusStorageIsHigh() {   // Bash Bunny / Flipper style
        let a = DeviceRiskScorer.assess(device(usb: [.hid, .storage]))
        XCTAssertEqual(a.level, .high)
        XCTAssertTrue(a.reasons.first!.contains("storage drive"))
    }

    func testKeyboardPlusNetworkIsHigh() {
        let a = DeviceRiskScorer.assess(device(usb: [.hid, .network]))
        XCTAssertEqual(a.level, .high)
        XCTAssertTrue(a.reasons.first!.contains("network adapter"))
    }

    func testKeyboardPlusSerialIsMedium() {  // Arduino / Teensy / Pico style
        let a = DeviceRiskScorer.assess(device(usb: [.hid, .serial]))
        XCTAssertEqual(a.level, .medium)
    }

    func testStorageWithoutKeyboardIsNotFlagged() {
        let a = DeviceRiskScorer.assess(device(name: "Flash Drive", roles: [.other], usb: [.storage]))
        XCTAssertEqual(a.level, .none)
    }

    func testUSBDeviceClaimingAppleGetsANote() {
        let a = DeviceRiskScorer.assess(device(name: "Magic Keyboard", manufacturer: "Apple Inc.", vendorID: 0x05AC))
        XCTAssertEqual(a.level, .low)
        XCTAssertTrue(a.reasons.contains { $0.contains("made by Apple") })
    }

    func testUnnamedKeyboardGetsANote() {
        let a = DeviceRiskScorer.assess(device(name: DeviceInventory.unnamed))
        XCTAssertTrue(a.reasons.contains { $0.contains("product name") })
    }

    func testBluetoothKeyboardIsLow() {
        let a = DeviceRiskScorer.assess(device(name: "Magic Keyboard", manufacturer: "Apple", vendorID: 0x05AC,
                                               transport: "Bluetooth Low Energy", usb: []))
        XCTAssertEqual(a.level, .low)
        XCTAssertEqual(device(transport: "Bluetooth Low Energy", usb: []).transportLabel, "Bluetooth")
    }

    func testIdentityKeyIgnoresPortButKeepsSerial() {
        var one = device(); one.serial = "A1"
        var two = device(); two.serial = "B2"
        XCTAssertNotEqual(one.identityKey, two.identityKey)
        XCTAssertEqual(one.identityKey, device().with(serial: "A1").identityKey)
    }

    // MARK: Bluetooth parsing

    func testParsesPairedBluetoothKeyboardsOnly() throws {
        let json = """
        {"SPBluetoothDataType":[{
          "device_connected":[{"Magic Keyboard":{"device_minorType":"Keyboard"}},{"AirPods":{"device_minorType":"Headphones"}}],
          "device_not_connected":[{"Old Keyboard":{"device_minorType":"Keyboard"}},{"iPhone":{}}]
        }]}
        """
        let found = try XCTUnwrap(DeviceInventory.parsePairedBluetoothKeyboards(Data(json.utf8)))
        XCTAssertEqual(found.map(\.name), ["Magic Keyboard", "Old Keyboard"])
        XCTAssertEqual(found.map(\.connected), [true, false])
    }

    func testBadBluetoothJSONReturnsNil() {
        XCTAssertNil(DeviceInventory.parsePairedBluetoothKeyboards(Data("nope".utf8)))
    }

    // MARK: Posture items

    func testPostureFlagsUnusualDeviceAsCritical() {
        let facts = device(usb: [.hid, .storage])
        let result = DeviceInventoryResult(devices: [
            InputDevice(id: "x", facts: facts, assessment: DeviceRiskScorer.assess(facts), firstSeen: nil)
        ])
        let items = DevicePosture.items(from: result, isAppleSilicon: true, backgroundStatus: .notRegistered)
        XCTAssertEqual(items.first { $0.id == "input-devices" }?.status, .critical)
        XCTAssertEqual(items.first { $0.id == "accessory-security" }?.status, .unknown)
        XCTAssertEqual(items.first { $0.id == "keyboard-guard" }?.status, .warning)
    }

    func testPostureIsGoodWithOnlyBuiltIn() {
        let facts = device(name: "Apple Internal Keyboard / Trackpad", transport: "FIFO", builtIn: true, usb: [])
        let result = DeviceInventoryResult(devices: [
            InputDevice(id: "b", facts: facts, assessment: DeviceRiskScorer.assess(facts), firstSeen: nil)
        ])
        let items = DevicePosture.items(from: result, isAppleSilicon: false, backgroundStatus: .enabled)
        XCTAssertEqual(items.first { $0.id == "input-devices" }?.status, .good)
        XCTAssertNil(items.first { $0.id == "accessory-security" })
        XCTAssertEqual(items.first { $0.id == "keyboard-guard" }?.status, .good)
    }
}

private extension DeviceFacts {
    func with(serial: String) -> DeviceFacts {
        var copy = self
        copy.serial = serial
        return copy
    }
}
