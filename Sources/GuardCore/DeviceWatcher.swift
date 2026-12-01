import Foundation
import IOKit
import CoreGraphics

// MARK: - Live Device Watcher (Phase 1)
//
// IOKit tells us the moment any HID service appears or disappears. One physical device
// registers several HID services over a few hundred milliseconds, so instead of judging
// each service we wait briefly, re-read the whole inventory, and diff it against the
// previous one. Anything new that can type is scored with live context (trusted?
// first time ever? screen locked? new wired network adapter at the same time?).

public struct DeviceArrival: Equatable, Sendable {
    public let date: Date
    public let device: InputDevice
    public let context: ArrivalContext
    public let assessment: DeviceAssessment

    public init(date: Date, device: InputDevice, context: ArrivalContext, assessment: DeviceAssessment) {
        self.date = date
        self.device = device
        self.context = context
        self.assessment = assessment
    }
}

public final class DeviceWatcher {
    /// Called on the main queue with every new device that warrants an alert.
    public var onArrivals: (([DeviceArrival]) -> Void)?
    /// Called on the main queue after every re-check, with the full current inventory.
    public var onInventoryChanged: (([InputDevice]) -> Void)?

    private let queue = DispatchQueue(label: "org.zerobreach.guard.watcher")
    private var notifyPort: IONotificationPortRef?
    private var addedIterator: io_iterator_t = 0
    private var removedIterator: io_iterator_t = 0
    private var pendingCheck: DispatchWorkItem?

    private var connectedKeys: Set<String> = []
    private var networkInterfaces: Set<String> = []

    /// How long to wait after the last IOKit event before re-reading the inventory.
    public var settleDelay: TimeInterval = 0.8

    public init() {}

    deinit { stop() }

    public func start() {
        queue.sync {
            guard notifyPort == nil else { return }
            // Baseline: whatever is already plugged in doesn't alert.
            let (devices, _) = DeviceInventory.readHIDDevices()
            connectedKeys = Set(devices.map { $0.facts.identityKey })
            networkInterfaces = DeviceWatcher.wiredNetworkInterfaces()
            DeviceSeenStore.record(devices)

            guard let port = IONotificationPortCreate(kIOMainPortDefault) else { return }
            notifyPort = port
            IONotificationPortSetDispatchQueue(port, queue)
            let refcon = Unmanaged.passUnretained(self).toOpaque()

            IOServiceAddMatchingNotification(port, kIOFirstMatchNotification, IOServiceMatching("IOHIDDevice"),
                                             DeviceWatcher.ioCallback, refcon, &addedIterator)
            IOServiceAddMatchingNotification(port, kIOTerminatedNotification, IOServiceMatching("IOHIDDevice"),
                                             DeviceWatcher.ioCallback, refcon, &removedIterator)
            // Drain both iterators to arm the notifications (existing devices are the baseline).
            DeviceWatcher.drain(addedIterator)
            DeviceWatcher.drain(removedIterator)
        }
    }

    public func stop() {
        queue.sync {
            pendingCheck?.cancel()
            if addedIterator != 0 { IOObjectRelease(addedIterator); addedIterator = 0 }
            if removedIterator != 0 { IOObjectRelease(removedIterator); removedIterator = 0 }
            if let port = notifyPort { IONotificationPortDestroy(port); notifyPort = nil }
        }
    }

    // MARK: IOKit plumbing

    private static let ioCallback: IOServiceMatchingCallback = { refcon, iterator in
        guard let refcon else { return }
        let watcher = Unmanaged<DeviceWatcher>.fromOpaque(refcon).takeUnretainedValue()
        DeviceWatcher.drain(iterator)
        watcher.scheduleCheck()
    }

    private static func drain(_ iterator: io_iterator_t) {
        while true {
            let service = IOIteratorNext(iterator)
            if service == 0 { break }
            IOObjectRelease(service)
        }
    }

    /// Runs on `queue`.
    private func scheduleCheck() {
        pendingCheck?.cancel()
        let work = DispatchWorkItem { [weak self] in self?.check() }
        pendingCheck = work
        queue.asyncAfter(deadline: .now() + settleDelay, execute: work)
    }

    /// Runs on `queue`.
    private func check() {
        let now = Date()
        let (devices, _) = DeviceInventory.readHIDDevices()
        let currentInterfaces = DeviceWatcher.wiredNetworkInterfaces()
        let newInterfaces = currentInterfaces.subtracting(networkInterfaces).sorted()
        let firstEver = DeviceSeenStore.record(devices, at: now)
        let trusted = Set(TrustStore.load().map(\.identityKey))
        let locked = DeviceWatcher.isScreenLocked()

        let arrivals = DeviceWatcher.arrivals(
            previousKeys: connectedKeys, current: devices, date: now,
            trustedKeys: trusted, firstEverKeys: firstEver,
            screenLocked: locked, newNetworkInterfaces: newInterfaces
        )

        connectedKeys = Set(devices.map { $0.facts.identityKey })
        networkInterfaces = currentInterfaces

        DispatchQueue.main.async { [weak self] in
            self?.onInventoryChanged?(devices)
            if !arrivals.isEmpty { self?.onArrivals?(arrivals) }
        }
    }

    // MARK: Pure diff (unit-tested)

    public static func arrivals(previousKeys: Set<String>, current: [InputDevice], date: Date,
                                trustedKeys: Set<String>, firstEverKeys: Set<String>,
                                screenLocked: Bool, newNetworkInterfaces: [String]) -> [DeviceArrival] {
        current.compactMap { device in
            let key = device.facts.identityKey
            guard !previousKeys.contains(key) else { return nil }
            let context = ArrivalContext(
                isTrusted: trustedKeys.contains(key),
                isFirstEverSeen: firstEverKeys.contains(key),
                screenLocked: screenLocked,
                newNetworkInterfaces: newNetworkInterfaces
            )
            guard let assessment = DeviceRiskScorer.assessArrival(device.facts, context: context) else { return nil }
            return DeviceArrival(date: date, device: device, context: context, assessment: assessment)
        }
    }

    // MARK: Live signals

    /// Wired / USB network interfaces (enX). Ignores VPN tunnels, AirDrop and bridges,
    /// which come and go for unrelated reasons.
    public static func wiredNetworkInterfaces() -> Set<String> {
        var names: Set<String> = []
        var head: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&head) == 0, let first = head else { return names }
        defer { freeifaddrs(head) }
        var cursor: UnsafeMutablePointer<ifaddrs>? = first
        while let entry = cursor {
            let name = String(cString: entry.pointee.ifa_name)
            if name.hasPrefix("en") { names.insert(name) }
            cursor = entry.pointee.ifa_next
        }
        return names
    }

    public static func isScreenLocked() -> Bool {
        guard let session = CGSessionCopyCurrentDictionary() as? [String: Any] else { return false }
        return (session["CGSSessionScreenIsLocked"] as? NSNumber)?.boolValue ?? false
    }
}
