import CRazerUSB
import Foundation

public struct USBProbeInfo: Equatable, Sendable {
    public var found: Bool
    public var vendorID: UInt16
    public var productID: UInt16
    public var openAttempted: Bool
    public var openSucceeded: Bool
    public var exclusiveAccess: Bool
    public var openResult: Int32
    public var lastError: Int32
    public var reportIndex: UInt16
    public var matchingClass: String

    public var summary: String {
        var lines: [String] = []
        lines.append("USB matching class: \(matchingClass.isEmpty ? "IOUSBDevice" : matchingClass)")
        if found {
            lines.append(String(format: "Matched device: %04X:%04X", vendorID, productID))
        } else {
            lines.append("Matched device: none (looking for 1532:024E)")
        }
        lines.append("USBDeviceOpen attempted: \(openAttempted ? "yes" : "no")")
        lines.append("USBDeviceOpen succeeded: \(openSucceeded ? "yes" : "no")")
        if exclusiveAccess {
            lines.append("USBDeviceOpen returned exclusive access; DeviceRequest will still be attempted.")
        }
        lines.append(String(format: "USBDeviceOpen IOReturn: 0x%08X", UInt32(bitPattern: openResult)))
        lines.append(String(format: "Last IOReturn: 0x%08X", UInt32(bitPattern: lastError)))
        lines.append(String(format: "Report index: 0x%02X", reportIndex))
        return lines.joined(separator: "\n")
    }
}

public enum USBDeviceProbe {
    public static func probe() -> USBProbeInfo {
        var info = razer_usb_probe_info()
        _ = razer_usb_probe(&info)
        let matching = withUnsafeBytes(of: info.matching_class) { raw -> String in
            let bytes = raw.bindMemory(to: CChar.self)
            return String(cString: bytes.baseAddress!)
        }
        return USBProbeInfo(
            found: info.found != 0,
            vendorID: info.vendor_id,
            productID: info.product_id,
            openAttempted: info.open_attempted != 0,
            openSucceeded: info.open_succeeded != 0,
            exclusiveAccess: info.exclusive_access != 0,
            openResult: info.open_result,
            lastError: info.last_error,
            reportIndex: info.report_index,
            matchingClass: matching
        )
    }
}

public final class USBDeviceTransport: HIDTransport {
    private var handle: OpaquePointer?
    private let lock = NSLock()

    public init() {}

    deinit {
        close()
    }

    public var isConnected: Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let handle else { return false }
        return razer_usb_is_alive(handle) != 0
    }

    public func refresh() throws {
        lock.lock()
        defer { lock.unlock() }
        if let handle, razer_usb_is_alive(handle) != 0 {
            return
        }
        closeLocked()
        try openLocked()
    }

    public func send(_ report: RazerReport) throws {
        lock.lock()
        defer { lock.unlock() }
        if handle == nil {
            try openLocked()
        }
        try setReportLocked(report)
    }

    public func sendAndReceive(_ report: RazerReport) throws -> RazerReport {
        lock.lock()
        defer { lock.unlock() }
        if handle == nil {
            try openLocked()
        }
        try setReportLocked(report)
        return try getReportLocked()
    }

    public func close() {
        lock.lock()
        defer { lock.unlock() }
        closeLocked()
    }

    public func probeSummary() -> String {
        USBDeviceProbe.probe().summary
    }

    private func openLocked() throws {
        var error: Int32 = 0
        guard let opened = razer_usb_open(&error) else {
            if error == 0 || UInt32(bitPattern: error) == 0xE00002C0 {
                throw WidowGlowError.deviceNotFound
            }
            throw WidowGlowError.deviceOpenFailed(error)
        }
        handle = opened
    }

    private func closeLocked() {
        if let handle {
            razer_usb_close(handle)
        }
        handle = nil
    }

    private func setReportLocked(_ report: RazerReport) throws {
        guard let handle else { throw WidowGlowError.notConnected }
        let result = report.bytes.withUnsafeBufferPointer { pointer -> Int32 in
            razer_usb_set_report(handle, pointer.baseAddress, UInt16(pointer.count))
        }
        guard result == 0 else {
            closeLocked()
            throw WidowGlowError.reportFailed(result)
        }
    }

    private func getReportLocked() throws -> RazerReport {
        guard let handle else { throw WidowGlowError.notConnected }
        var buffer = [UInt8](repeating: 0, count: RazerReport.length)
        let result = buffer.withUnsafeMutableBufferPointer { pointer -> Int32 in
            razer_usb_get_report(handle, pointer.baseAddress, UInt16(pointer.count))
        }
        guard result == 0 else {
            closeLocked()
            throw WidowGlowError.reportFailed(result)
        }
        return try RazerReport(bytes: buffer)
    }
}

public final class USBHotplugMonitor {
    public var onAttach: (() -> Void)?
    public var onDetach: (() -> Void)?
    private var started = false

    public init() {}

    deinit {
        stop()
    }

    public func start() {
        guard !started else { return }
        started = true
        let context = Unmanaged.passUnretained(self).toOpaque()
        let callback: razer_usb_event_cb = { attached, ctx in
            guard let ctx else { return }
            let monitor = Unmanaged<USBHotplugMonitor>.fromOpaque(ctx).takeUnretainedValue()
            if attached != 0 {
                monitor.onAttach?()
            } else {
                monitor.onDetach?()
            }
        }
        _ = razer_usb_watch_start(callback, context)
    }

    public func stop() {
        guard started else { return }
        started = false
        razer_usb_watch_stop()
    }
}
