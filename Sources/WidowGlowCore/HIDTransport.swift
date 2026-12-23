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
    private let lock = NSRecursiveLock()
    private var sentStorage: [RazerReport] = []
    private var connectedStorage: Bool
    private var presentStorage: Bool
    private var responsesStorage: [RazerReport] = []
    private var failNextSendsStorage = 0

    public init(connected: Bool = true) {
        self.connectedStorage = connected
        self.presentStorage = connected
    }

    public var sent: [RazerReport] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return sentStorage
        }
        set {
            lock.lock()
            sentStorage = newValue
            lock.unlock()
        }
    }

    public var connected: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return connectedStorage
        }
        set {
            lock.lock()
            connectedStorage = newValue
            lock.unlock()
        }
    }

    public var present: Bool {
        get {
            lock.lock()
            defer { lock.unlock() }
            return presentStorage
        }
        set {
            lock.lock()
            presentStorage = newValue
            lock.unlock()
        }
    }

    public var responses: [RazerReport] {
        get {
            lock.lock()
            defer { lock.unlock() }
            return responsesStorage
        }
        set {
            lock.lock()
            responsesStorage = newValue
            lock.unlock()
        }
    }

    public var failNextSends: Int {
        get {
            lock.lock()
            defer { lock.unlock() }
            return failNextSendsStorage
        }
        set {
            lock.lock()
            failNextSendsStorage = newValue
            lock.unlock()
        }
    }

    public var isConnected: Bool {
        lock.lock()
        defer { lock.unlock() }
        return connectedStorage && presentStorage
    }

    public func refresh() throws {
        lock.lock()
        defer { lock.unlock() }
        if !presentStorage {
            connectedStorage = false
            throw WidowGlowError.deviceNotFound
        }
        connectedStorage = true
    }

    public func send(_ report: RazerReport) throws {
        lock.lock()
        defer { lock.unlock() }
        if failNextSendsStorage > 0 {
            failNextSendsStorage -= 1
            connectedStorage = false
            presentStorage = false
            throw WidowGlowError.reportFailed(-536870160)
        }
        guard connectedStorage && presentStorage else { throw WidowGlowError.notConnected }
        sentStorage.append(report)
    }

    public func sendAndReceive(_ report: RazerReport) throws -> RazerReport {
        try send(report)
        lock.lock()
        defer { lock.unlock() }
        if !responsesStorage.isEmpty {
            return responsesStorage.removeFirst()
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
        lock.lock()
        connectedStorage = false
        lock.unlock()
    }
}
