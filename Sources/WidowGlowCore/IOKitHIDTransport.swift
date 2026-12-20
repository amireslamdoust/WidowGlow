import Foundation
import IOKit
import IOKit.hid

public final class IOKitHIDTransport: HIDTransport {
    private var manager: IOHIDManager?
    private var device: IOHIDDevice?
    private let lock = NSLock()

    public init() {}

    deinit {
        close()
    }

    public var isConnected: Bool {
        lock.lock()
        defer { lock.unlock() }
        return device != nil
    }

    public func refresh() throws {
        lock.lock()
        defer { lock.unlock() }
        closeLocked()
        try openLocked()
    }

    public func send(_ report: RazerReport) throws {
        lock.lock()
        defer { lock.unlock() }
        if device == nil {
            try openLocked()
        }
        try setReportLocked(report)
        usleep(RazerDeviceID.interPacketDelayMicroseconds)
    }

    public func sendAndReceive(_ report: RazerReport) throws -> RazerReport {
        lock.lock()
        defer { lock.unlock() }
        if device == nil {
            try openLocked()
        }
        try setReportLocked(report)
        usleep(RazerDeviceID.interPacketDelayMicroseconds)
        let response = try getReportLocked()
        usleep(RazerDeviceID.interPacketDelayMicroseconds)
        return response
    }

    public func close() {
        lock.lock()
        defer { lock.unlock() }
        closeLocked()
    }

    private func openLocked() throws {
        let manager = IOHIDManagerCreate(kCFAllocatorDefault, IOOptionBits(kIOHIDOptionsTypeNone))
        let matching: [String: Any] = [
            kIOHIDVendorIDKey as String: Int(RazerDeviceID.vendorID),
            kIOHIDProductIDKey as String: Int(RazerDeviceID.productID)
        ]
        IOHIDManagerSetDeviceMatching(manager, matching as CFDictionary)
        let openResult = IOHIDManagerOpen(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        guard openResult == kIOReturnSuccess else {
            throw WidowGlowError.deviceOpenFailed(openResult)
        }

        guard let deviceSet = IOHIDManagerCopyDevices(manager) as? Set<IOHIDDevice>, !deviceSet.isEmpty else {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            throw WidowGlowError.deviceNotFound
        }

        let ranked = deviceSet.sorted { lhs, rhs in
            score(lhs) > score(rhs)
        }
        guard let chosen = ranked.first, score(chosen) > 0 else {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            throw WidowGlowError.deviceNotFound
        }

        let deviceOpen = IOHIDDeviceOpen(chosen, IOOptionBits(kIOHIDOptionsTypeNone))
        guard deviceOpen == kIOReturnSuccess else {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
            throw WidowGlowError.deviceOpenFailed(deviceOpen)
        }

        self.manager = manager
        self.device = chosen
    }

    private func closeLocked() {
        if let device {
            IOHIDDeviceClose(device, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        if let manager {
            IOHIDManagerClose(manager, IOOptionBits(kIOHIDOptionsTypeNone))
        }
        device = nil
        manager = nil
    }

    private func setReportLocked(_ report: RazerReport) throws {
        guard let device else { throw WidowGlowError.notConnected }
        let bytes = report.bytes
        let result = bytes.withUnsafeBufferPointer { pointer -> IOReturn in
            IOHIDDeviceSetReport(
                device,
                kIOHIDReportTypeFeature,
                0,
                pointer.baseAddress!,
                pointer.count
            )
        }
        if result != kIOReturnSuccess {
            var prefixed = [UInt8](repeating: 0, count: report.bytes.count + 1)
            prefixed[0] = 0
            for (index, value) in report.bytes.enumerated() {
                prefixed[index + 1] = value
            }
            let retry = prefixed.withUnsafeBufferPointer { pointer -> IOReturn in
                IOHIDDeviceSetReport(
                    device,
                    kIOHIDReportTypeFeature,
                    0,
                    pointer.baseAddress!,
                    pointer.count
                )
            }
            guard retry == kIOReturnSuccess else {
                throw WidowGlowError.reportFailed(result)
            }
        }
    }

    private func getReportLocked() throws -> RazerReport {
        guard let device else { throw WidowGlowError.notConnected }
        var buffer = [UInt8](repeating: 0, count: RazerReport.length)
        var length = CFIndex(buffer.count)
        let result = buffer.withUnsafeMutableBufferPointer { pointer -> IOReturn in
            IOHIDDeviceGetReport(
                device,
                kIOHIDReportTypeFeature,
                0,
                pointer.baseAddress!,
                &length
            )
        }
        guard result == kIOReturnSuccess else {
            throw WidowGlowError.reportFailed(result)
        }
        if length == CFIndex(RazerReport.length + 1) {
            buffer = Array(buffer.dropFirst())
        }
        if buffer.count != RazerReport.length {
            buffer = Array(buffer.prefix(RazerReport.length))
            while buffer.count < RazerReport.length {
                buffer.append(0)
            }
        }
        return try RazerReport(bytes: buffer)
    }

    private func score(_ device: IOHIDDevice) -> Int {
        let maxFeature = intProperty(device, kIOHIDMaxFeatureReportSizeKey as String)
        let usagePage = intProperty(device, kIOHIDPrimaryUsagePageKey as String)
        let usage = intProperty(device, kIOHIDPrimaryUsageKey as String)
        var value = 0
        if maxFeature >= RazerReport.length {
            value += 100
        }
        if maxFeature == RazerReport.length {
            value += 20
        }
        if usagePage == 0x01 && (usage == 0x02 || usage == 0x06) {
            value += 10
        }
        if usagePage == 0x0C {
            value += 5
        }
        return value
    }

    private func intProperty(_ device: IOHIDDevice, _ key: String) -> Int {
        if let number = IOHIDDeviceGetProperty(device, key as CFString) as? NSNumber {
            return number.intValue
        }
        return 0
    }
}
