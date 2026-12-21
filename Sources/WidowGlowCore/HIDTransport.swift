import Foundation

public protocol HIDTransport: AnyObject {
    var isConnected: Bool { get }
    func refresh() throws
    func send(_ report: RazerReport) throws
    func sendAndReceive(_ report: RazerReport) throws -> RazerReport
    func close()
}

public extension HIDTransport {
    func invalidate() {
        close()
    }
}

public final class MockHIDTransport: HIDTransport {
    public var sent: [RazerReport] = []
    public var connected: Bool
    public var present: Bool
    public var responses: [RazerReport] = []

    public init(connected: Bool = true) {
        self.connected = connected
        self.present = connected
    }

    public var isConnected: Bool { connected && present }

    public var failNextSends = 0

    public func refresh() throws {
        if !present {
            connected = false
            throw WidowGlowError.deviceNotFound
        }
        connected = true
    }

    public func send(_ report: RazerReport) throws {
        if failNextSends > 0 {
            failNextSends -= 1
            connected = false
            present = false
            throw WidowGlowError.reportFailed(-536870160)
        }
        guard connected && present else { throw WidowGlowError.notConnected }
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
