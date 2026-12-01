import Foundation
import IOKit

// MARK: - Input Device Inventory (read-only)
//
// Reads the IORegistry for every HID device, groups the many HID "services" a single
// physical device exposes into one entry, and, for USB devices, lists every interface
// the device offers (keyboard + storage + network is the classic BadUSB signature).
//
// Read-only: nothing is opened or seized, so no Input Monitoring permission is needed,
// and nothing typed is ever seen.

public struct InputDevice: Identifiable, Equatable, Sendable {
    public let id: String
    public let facts: DeviceFacts
    public let assessment: DeviceAssessment
    public var firstSeen: Date?

    public init(id: String, facts: DeviceFacts, assessment: DeviceAssessment, firstSeen: Date? = nil) {
        self.id = id
        self.facts = facts
        self.assessment = assessment
        self.firstSeen = firstSeen
    }
}

public struct PairedBluetoothDevice: Identifiable, Equatable, Sendable {
    public var id: String { name + (connected ? "#on" : "#off") }
    public let name: String
    public let kind: String
    public let connected: Bool
}

public struct DeviceInventoryResult: Equatable, Sendable {
    public var devices: [InputDevice] = []
    public var pairedBluetoothKeyboards: [PairedBluetoothDevice] = []
    public var hiddenSystemSensors: Int = 0
    public var bluetoothReadFailed = false

    public init(devices: [InputDevice] = [], pairedBluetoothKeyboards: [PairedBluetoothDevice] = [],
                hiddenSystemSensors: Int = 0, bluetoothReadFailed: Bool = false) {
        self.devices = devices
        self.pairedBluetoothKeyboards = pairedBluetoothKeyboards
        self.hiddenSystemSensors = hiddenSystemSensors
        self.bluetoothReadFailed = bluetoothReadFailed
    }

    public var externalKeyboards: [InputDevice] {
        devices.filter { !$0.facts.builtIn && $0.facts.isKeyboard }
    }
    public var devicesNeedingAttention: [InputDevice] {
        devices.filter { $0.assessment.level >= .medium }
    }
}

public enum DeviceInventory {
    public static let unnamed = "Unnamed device"

    /// Blocking: walks the IORegistry and (optionally) runs system_profiler for Bluetooth.
    /// Call off the main thread.
    public static func scan(includeBluetooth: Bool = true) -> DeviceInventoryResult {
        var result = DeviceInventoryResult()
        let (devices, hidden) = readHIDDevices()
        result.devices = devices
        result.hiddenSystemSensors = hidden
        if includeBluetooth {
            if let bt = readPairedBluetoothKeyboards() {
                result.pairedBluetoothKeyboards = bt
            } else {
                result.bluetoothReadFailed = true
            }
        }
        return result
    }

    // MARK: IORegistry

    static func readHIDDevices() -> ([InputDevice], Int) {
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching("IOHIDDevice"), &iterator) == KERN_SUCCESS else {
            return ([], 0)
        }
        defer { IOObjectRelease(iterator) }

        var groups: [String: DeviceFacts] = [:]
        var order: [String] = []

        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            defer { IOObjectRelease(service) }

            let props = properties(of: service)
            let roles = roles(from: props)

            var usbProps: [String: Any] = [:]
            var usbInterfaces: Set<USBInterfaceKind> = []
            var groupKey: String?
            if let usbDevice = usbHostDevice(above: service) {
                defer { IOObjectRelease(usbDevice) }
                usbProps = properties(of: usbDevice)
                usbInterfaces = interfaceKinds(of: usbDevice)
                var entryID: UInt64 = 0
                IORegistryEntryGetRegistryEntryID(usbDevice, &entryID)
                groupKey = "usb:\(entryID)"
            }

            let name = firstString(props, ["Product"]) ?? firstString(usbProps, ["USB Product Name", "kUSBProductString"]) ?? unnamed
            let manufacturer = firstString(props, ["Manufacturer"]) ?? firstString(usbProps, ["USB Vendor Name", "kUSBVendorString"]) ?? ""
            let serial = firstString(props, ["SerialNumber"]) ?? firstString(usbProps, ["USB Serial Number", "kUSBSerialNumberString"]) ?? ""
            let vendorID = (props["VendorID"] as? NSNumber)?.intValue ?? (usbProps["idVendor"] as? NSNumber)?.intValue
            let productID = (props["ProductID"] as? NSNumber)?.intValue ?? (usbProps["idProduct"] as? NSNumber)?.intValue
            let transport = (props["Transport"] as? String) ?? (usbProps.isEmpty ? "" : "USB")
            let builtIn = (props["Built-In"] as? NSNumber)?.boolValue ?? false
            let location = (props["LocationID"] as? NSNumber)?.intValue ?? 0

            let key = groupKey ?? [transport, String(vendorID ?? -1), String(productID ?? -1), serial, String(location), name, String(builtIn)].joined(separator: "|")

            if var existing = groups[key] {
                existing.roles.formUnion(roles)
                existing.usbInterfaces.formUnion(usbInterfaces)
                if existing.name == unnamed && name != unnamed { existing.name = name }
                if existing.manufacturer.isEmpty { existing.manufacturer = manufacturer }
                if existing.serial.isEmpty { existing.serial = serial }
                if existing.vendorID == nil { existing.vendorID = vendorID }
                if existing.productID == nil { existing.productID = productID }
                groups[key] = existing
            } else {
                groups[key] = DeviceFacts(
                    name: name, manufacturer: manufacturer, vendorID: vendorID, productID: productID,
                    serial: serial, transport: transport, builtIn: builtIn,
                    roles: roles, usbInterfaces: usbInterfaces
                )
                order.append(key)
            }
        }

        var devices: [InputDevice] = []
        var hidden = 0
        let standardRoles: Set<DeviceRole> = [.keyboard, .pointer, .touch, .gameController]
        for key in order {
            guard let facts = groups[key] else { continue }
            let isUserFacing = !facts.roles.isDisjoint(with: standardRoles) || (!facts.builtIn && (facts.isUSB || facts.isBluetooth))
            guard isUserFacing else {
                hidden += 1   // motion sensors, lid angle, headset buttons, etc.
                continue
            }
            devices.append(InputDevice(id: key, facts: facts, assessment: DeviceRiskScorer.assess(facts)))
        }
        devices.sort {
            if $0.assessment.level != $1.assessment.level { return $0.assessment.level > $1.assessment.level }
            return $0.facts.name.localizedCaseInsensitiveCompare($1.facts.name) == .orderedAscending
        }
        return (devices, hidden)
    }

    private static func properties(of entry: io_registry_entry_t) -> [String: Any] {
        var unmanaged: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(entry, &unmanaged, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let dict = unmanaged?.takeRetainedValue() as? [String: Any] else {
            return [:]
        }
        return dict
    }

    private static func roles(from props: [String: Any]) -> Set<DeviceRole> {
        var roles: Set<DeviceRole> = []
        if let pairs = props["DeviceUsagePairs"] as? [[String: Any]] {
            for pair in pairs {
                let page = (pair["DeviceUsagePage"] as? NSNumber)?.intValue ?? 0
                let usage = (pair["DeviceUsage"] as? NSNumber)?.intValue ?? 0
                roles.insert(DeviceRole.from(usagePage: page, usage: usage))
            }
        }
        if roles.isEmpty,
           let page = (props["PrimaryUsagePage"] as? NSNumber)?.intValue,
           let usage = (props["PrimaryUsage"] as? NSNumber)?.intValue {
            roles.insert(DeviceRole.from(usagePage: page, usage: usage))
        }
        return roles
    }

    /// Walks up the service plane to the owning IOUSBHostDevice. Caller releases the result.
    private static func usbHostDevice(above service: io_registry_entry_t) -> io_registry_entry_t? {
        var current = service
        IOObjectRetain(current)
        for _ in 0..<16 {
            var parent: io_registry_entry_t = 0
            guard IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent) == KERN_SUCCESS else {
                IOObjectRelease(current)
                return nil
            }
            IOObjectRelease(current)
            current = parent
            if IOObjectConformsTo(current, "IOUSBHostDevice") != 0 {
                return current
            }
        }
        IOObjectRelease(current)
        return nil
    }

    private static func interfaceKinds(of usbDevice: io_registry_entry_t) -> Set<USBInterfaceKind> {
        var kinds: Set<USBInterfaceKind> = []
        var children: io_iterator_t = 0
        guard IORegistryEntryGetChildIterator(usbDevice, kIOServicePlane, &children) == KERN_SUCCESS else { return kinds }
        defer { IOObjectRelease(children) }
        while true {
            let child = IOIteratorNext(children)
            if child == 0 { break }
            defer { IOObjectRelease(child) }
            guard IOObjectConformsTo(child, "IOUSBHostInterface") != 0 else { continue }
            let props = properties(of: child)
            guard let cls = (props["bInterfaceClass"] as? NSNumber)?.intValue else { continue }
            let sub = (props["bInterfaceSubClass"] as? NSNumber)?.intValue ?? 0
            kinds.insert(USBInterfaceKind.from(interfaceClass: cls, subclass: sub))
        }
        return kinds
    }

    private static func firstString(_ props: [String: Any], _ keys: [String]) -> String? {
        for key in keys {
            if let s = props[key] as? String {
                let trimmed = s.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty { return trimmed }
            }
        }
        return nil
    }

    // MARK: Bluetooth (paired, including ones not connected right now)

    /// Returns nil if system_profiler couldn't be read.
    public static func readPairedBluetoothKeyboards() -> [PairedBluetoothDevice]? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/sbin/system_profiler")
        proc.arguments = ["SPBluetoothDataType", "-json"]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        do {
            try proc.run()
        } catch {
            return nil
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        proc.waitUntilExit()
        return parsePairedBluetoothKeyboards(data)
    }

    public static func parsePairedBluetoothKeyboards(_ data: Data) -> [PairedBluetoothDevice]? {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let controllers = root["SPBluetoothDataType"] as? [[String: Any]] else {
            return nil
        }
        var found: [PairedBluetoothDevice] = []
        for controller in controllers {
            for (listKey, connected) in [("device_connected", true), ("device_not_connected", false)] {
                guard let list = controller[listKey] as? [[String: Any]] else { continue }
                for entry in list {
                    for (name, value) in entry {
                        let info = value as? [String: Any] ?? [:]
                        let kind = (info["device_minorType"] as? String) ?? ""
                        if kind.localizedCaseInsensitiveContains("keyboard") {
                            found.append(PairedBluetoothDevice(name: name, kind: kind, connected: connected))
                        }
                    }
                }
            }
        }
        return found.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    public static var isAppleSilicon: Bool {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.size
        return sysctlbyname("hw.optional.arm64", &value, &size, nil, 0) == 0 && value == 1
    }
}
