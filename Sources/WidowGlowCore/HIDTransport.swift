import Foundation

public protocol HIDTransport: AnyObject {
    var isConnected: Bool { get }
    func refresh() throws
    func send(_ report: RazerReport) throws
    func sendAndReceive(_ report: RazerReport) throws -> RazerReport
    func close()
}

public final class MockHIDTransport: HIDTransport {
    public private(set) var sent: [RazerReport] = []
    public var connected: Bool
    public var responses: [RazerReport] = []

    public init(connected: Bool = true) {
        self.connected = connected
    }

    public var isConnected: Bool { connected }

    public func refresh() throws {
        if !connected {
            throw WidowGlowError.deviceNotFound
        }
    }

    public func send(_ report: RazerReport) throws {
        guard connected else { throw WidowGlowError.notConnected }
        sent.append(report)
    }

    public func sendAndReceive(_ report: RazerReport) throws -> RazerReport {
        try send(report)
        if !responses.isEmpty {
            return responses.removeFirst()
        }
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
