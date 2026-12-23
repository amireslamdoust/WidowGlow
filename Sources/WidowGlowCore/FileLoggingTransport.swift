import Foundation

public final class FileLoggingTransport: HIDTransport {
    public private(set) var sent: [RazerReport] = []
    private let url: URL
    private let lock = NSLock()
    public var connected = true

    public init(path: String) {
        self.url = URL(fileURLWithPath: path)
        FileManager.default.createFile(atPath: path, contents: Data(), attributes: nil)
    }

    public var isConnected: Bool { connected }

    public func refresh() throws {
        connected = true
    }

    public func send(_ report: RazerReport) throws {
        lock.lock()
        defer { lock.unlock() }
        sent.append(report)
        let line = report.bytes.map { String(format: "%02X", $0) }.joined() + "\n"
        if let data = line.data(using: .utf8), let handle = try? FileHandle(forWritingTo: url) {
            defer { try? handle.close() }
            handle.seekToEndOfFile()
            handle.write(data)
        }
    }

    public func sendAndReceive(_ report: RazerReport) throws -> RazerReport {
        try send(report)
        var reply = report
        reply.status = 0x02
        if report.commandID == 0x84 {
            reply.setArgument(2, 0xFF)
            reply.finalize()
        }
        return reply
    }

    public func close() {
        connected = false
    }
}

public enum TransportFactory {
    public static func makeDefault() -> HIDTransport {
        let environment = ProcessInfo.processInfo.environment
        if environment["WIDOWGLOW_FAKE_DEVICE"] == "1" {
            let path = environment["WIDOWGLOW_REPORT_LOG"] ?? NSTemporaryDirectory() + "widowglow-reports.log"
            return FileLoggingTransport(path: path)
        }
        return USBDeviceTransport()
    }
}
