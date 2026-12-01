import Foundation

// MARK: - Input Device Facts & Risk Scoring
//
// Pure logic, no IOKit, so it can be unit-tested without plugging anything in.
// DeviceInventory.swift collects DeviceFacts from the IORegistry; this file turns
// them into a plain-English risk level. Nothing here ever looks at what is typed.

public enum DeviceRole: String, Codable, CaseIterable, Comparable, Sendable {
    case keyboard = "Keyboard"
    case pointer = "Mouse / Pointer"
    case touch = "Touch / Trackpad"
    case gameController = "Game Controller"
    case mediaKeys = "Media Keys"
    case other = "Other"

    public static func < (a: DeviceRole, b: DeviceRole) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }

    /// Maps a HID (usage page, usage) pair to a role.
    public static func from(usagePage: Int, usage: Int) -> DeviceRole {
        switch (usagePage, usage) {
        case (1, 6), (1, 7): return .keyboard          // Generic Desktop: Keyboard, Keypad
        case (1, 1), (1, 2): return .pointer           // Pointer, Mouse
        case (1, 4), (1, 5), (1, 8): return .gameController
        case (13, _): return .touch                    // Digitizer
        case (12, 1): return .mediaKeys                // Consumer Control
        default: return .other
        }
    }
}

/// What a USB device says it can be, from its interface descriptors.
public enum USBInterfaceKind: String, Codable, CaseIterable, Comparable, Sendable {
    case hid = "Input (HID)"
    case storage = "Storage Drive"
    case network = "Network Adapter"
    case serial = "Serial / Programming Port"
    case audio = "Audio"
    case video = "Camera / Video"
    case vendor = "Vendor-Specific"
    case other = "Other"

    public static func < (a: USBInterfaceKind, b: USBInterfaceKind) -> Bool {
        allCases.firstIndex(of: a)! < allCases.firstIndex(of: b)!
    }

    /// Maps a USB bInterfaceClass / bInterfaceSubClass pair to a kind.
    public static func from(interfaceClass: Int, subclass: Int) -> USBInterfaceKind {
        switch (interfaceClass, subclass) {
        case (0x03, _): return .hid
        case (0x08, _): return .storage
        case (0x02, 0x02): return .serial                      // CDC ACM (Arduino/Teensy/Pico style)
        case (0x02, 0x06), (0x02, 0x0C), (0x02, 0x0D): return .network  // CDC ECM / EEM / NCM
        case (0xE0, 0x01): return .network                     // RNDIS (wireless controller class)
        case (0xEF, 0x04): return .network                     // RNDIS (misc class)
        case (0x01, _): return .audio
        case (0x0E, _): return .video
        case (0xFF, _): return .vendor
        default: return .other
        }
    }
}

public struct DeviceFacts: Equatable, Sendable {
    public var name: String
    public var manufacturer: String
    public var vendorID: Int?
    public var productID: Int?
    public var serial: String
    /// Raw IORegistry transport, e.g. "USB", "Bluetooth", "Bluetooth Low Energy", "FIFO", "SPI".
    public var transport: String
    public var builtIn: Bool
    public var roles: Set<DeviceRole>
    /// Empty when the device isn't on USB.
    public var usbInterfaces: Set<USBInterfaceKind>

    public init(name: String, manufacturer: String, vendorID: Int?, productID: Int?, serial: String,
                transport: String, builtIn: Bool, roles: Set<DeviceRole>, usbInterfaces: Set<USBInterfaceKind>) {
        self.name = name
        self.manufacturer = manufacturer
        self.vendorID = vendorID
        self.productID = productID
        self.serial = serial
        self.transport = transport
        self.builtIn = builtIn
        self.roles = roles
        self.usbInterfaces = usbInterfaces
    }

    public var isKeyboard: Bool { roles.contains(.keyboard) }

    public var isUSB: Bool { transport.lowercased() == "usb" || !usbInterfaces.isEmpty }
    public var isBluetooth: Bool { transport.lowercased().contains("bluetooth") }
    public var isVirtual: Bool { transport.lowercased().contains("virtual") }

    public var claimsApple: Bool {
        vendorID == 0x05AC || manufacturer.lowercased().hasPrefix("apple")
    }

    public var transportLabel: String {
        if builtIn { return "Built-in" }
        if isUSB { return "USB" }
        if isBluetooth { return "Bluetooth" }
        if isVirtual { return "Virtual (software)" }
        return transport.isEmpty ? "Unknown" : transport
    }

    /// Stable identity across plug/unplug, used for "first seen" and trust. Deliberately
    /// excludes the port, because people move cables between ports. Can be faked by a
    /// device that copies another's IDs, so trust is a convenience, not proof.
    public var identityKey: String {
        [
            transportLabel,
            vendorID.map { String(format: "%04X", $0) } ?? "-",
            productID.map { String(format: "%04X", $0) } ?? "-",
            serial.isEmpty ? "-" : serial,
            name
        ].joined(separator: "|")
    }

    public var idString: String {
        let v = vendorID.map { String(format: "0x%04X", $0) } ?? "—"
        let p = productID.map { String(format: "0x%04X", $0) } ?? "—"
        return "\(v) / \(p)"
    }
}

public enum DeviceRiskLevel: Int, Comparable, Codable, Sendable {
    case builtIn = 0
    case none = 1
    case low = 2
    case medium = 3
    case high = 4

    public static func < (a: DeviceRiskLevel, b: DeviceRiskLevel) -> Bool { a.rawValue < b.rawValue }

    public var label: String {
        switch self {
        case .builtIn: return "Built In"
        case .none: return "Can't Type"
        case .low: return "Can Type"
        case .medium: return "Check This"
        case .high: return "Unusual — Check Now"
        }
    }
}

public struct DeviceAssessment: Equatable, Sendable {
    public let level: DeviceRiskLevel
    /// Plain-English reasons, most serious first.
    public let reasons: [String]

    public init(level: DeviceRiskLevel, reasons: [String]) {
        self.level = level
        self.reasons = reasons
    }
}

/// What was going on at the moment a device connected (Phase 1 live signals).
public struct ArrivalContext: Equatable, Sendable {
    public var isTrusted: Bool
    public var isFirstEverSeen: Bool
    public var screenLocked: Bool
    /// Wired/USB network interfaces (enX) that appeared since the previous device check.
    public var newNetworkInterfaces: [String]

    public init(isTrusted: Bool = false, isFirstEverSeen: Bool = false,
                screenLocked: Bool = false, newNetworkInterfaces: [String] = []) {
        self.isTrusted = isTrusted
        self.isFirstEverSeen = isFirstEverSeen
        self.screenLocked = screenLocked
        self.newNetworkInterfaces = newNetworkInterfaces
    }
}

public enum DeviceRiskScorer {
    /// Static assessment: what this device is, regardless of when it connected.
    public static func assess(_ d: DeviceFacts) -> DeviceAssessment {
        if d.builtIn {
            return DeviceAssessment(level: .builtIn, reasons: ["Part of your Mac."])
        }

        guard d.isKeyboard else {
            return DeviceAssessment(
                level: .none,
                reasons: ["Doesn't present itself as a keyboard, so it can't type commands."]
            )
        }

        var level: DeviceRiskLevel = .low
        var reasons: [String] = []

        func raise(_ to: DeviceRiskLevel, _ reason: String) {
            if to > level { level = to }
            reasons.append(reason)
        }

        if d.usbInterfaces.contains(.storage) {
            raise(.high, "Acts as a keyboard and a storage drive at the same time. Attack tools such as Bash Bunny and Flipper Zero can do this.")
        }
        if d.usbInterfaces.contains(.network) {
            raise(.high, "Acts as a keyboard and a network adapter at the same time. Attack tools use this to type commands and redirect your internet traffic.")
        }
        if d.usbInterfaces.contains(.serial) {
            raise(.medium, "Also has a programming port. This is typical of hobby boards (Arduino, Teensy, Raspberry Pi Pico) that can be programmed to type commands. Fine if you build electronics; suspicious otherwise.")
        }
        if d.isUSB && d.claimsApple {
            raise(.low, "Says it's made by Apple. Genuine Magic Keyboards do this, but fake devices and cables can copy Apple's ID. Make sure it's yours.")
        }
        if d.name.isEmpty || d.name == DeviceInventory.unnamed {
            raise(.low, "Doesn't give a product name. Common on cheap or homemade boards.")
        }
        if d.isVirtual {
            reasons.append("A software keyboard created by an app (for example Karabiner, remote-desktop or accessibility tools).")
        }

        reasons.append("Can type on this Mac. If you didn't connect a keyboard, unplug it.")
        return DeviceAssessment(level: level, reasons: reasons)
    }

    /// Live assessment when a device has just connected. Returns nil when no alert is
    /// warranted: built-in parts, devices that can't type, and devices the user trusts.
    public static func assessArrival(_ d: DeviceFacts, context: ArrivalContext) -> DeviceAssessment? {
        guard !d.builtIn, d.isKeyboard, !context.isTrusted else { return nil }

        let base = assess(d)
        var level = base.level
        var reasons: [String] = []

        func raise(_ to: DeviceRiskLevel, _ reason: String) {
            if to > level { level = to }
            reasons.append(reason)
        }

        if context.screenLocked {
            raise(.high, "Connected while your screen was locked. People rarely plug in a keyboard they can't use yet.")
        }
        if !context.newNetworkInterfaces.isEmpty {
            raise(.high, "A new wired network connection (\(context.newNetworkInterfaces.joined(separator: ", "))) appeared at the same moment. Attack tools add one to redirect your internet traffic.")
        }
        if context.isFirstEverSeen {
            raise(.medium, "Has never been connected to this Mac before.")
        } else {
            reasons.append("Has connected before, but you haven't marked it as trusted.")
        }

        return DeviceAssessment(level: max(level, .low), reasons: reasons + base.reasons)
    }
}
