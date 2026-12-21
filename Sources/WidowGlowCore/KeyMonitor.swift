import Foundation
import CoreGraphics
import ApplicationServices

public final class KeyMonitor: @unchecked Sendable {
    public typealias Handler = (UInt16) -> Void

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var handler: Handler?
    private var thread: Thread?
    private var threadRunLoop: CFRunLoop?
    private let ready = DispatchSemaphore(value: 0)
    private let lock = NSLock()
    public private(set) var isRunning = false
    public private(set) var permissionGranted = false

    public init() {}

    deinit {
        stop()
    }

    public static func hasListenPermission() -> Bool {
        CGPreflightListenEventAccess()
    }

    @discardableResult
    public static func requestListenPermission() -> Bool {
        CGRequestListenEventAccess()
    }

    public func ensureRunning() {
        guard let handler else { return }
        if isRunning, let tap, CGEvent.tapIsEnabled(tap: tap) {
            return
        }
        start(handler: handler)
    }

    public func start(handler: @escaping Handler) {
        stop()
        self.handler = handler
        permissionGranted = Self.hasListenPermission()
        guard permissionGranted else {
            isRunning = false
            return
        }

        let worker = Thread { [weak self] in
            self?.runTapLoop()
        }
        worker.name = "WidowGlow.KeyMonitor"
        worker.qualityOfService = .userInteractive
        thread = worker
        worker.start()
        _ = ready.wait(timeout: .now() + 1.0)
    }

    public func stop() {
        lock.lock()
        let loop = threadRunLoop
        let currentTap = tap
        lock.unlock()

        if let currentTap {
            CGEvent.tapEnable(tap: currentTap, enable: false)
        }
        if let loop {
            CFRunLoopStop(loop)
        }
        thread?.cancel()
        thread = nil

        lock.lock()
        tap = nil
        source = nil
        handler = nil
        threadRunLoop = nil
        isRunning = false
        lock.unlock()
    }

    private func runTapLoop() {
        let mask = CGEventMask(1 << CGEventType.keyDown.rawValue)
            | CGEventMask(1 << CGEventType.flagsChanged.rawValue)
        let callback: CGEventTapCallBack = { _, type, event, userInfo in
            guard let userInfo else {
                return Unmanaged.passUnretained(event)
            }
            let monitor = Unmanaged<KeyMonitor>.fromOpaque(userInfo).takeUnretainedValue()
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                if let tap = monitor.tap {
                    CGEvent.tapEnable(tap: tap, enable: true)
                }
                return Unmanaged.passUnretained(event)
            }
            let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
            if type == .keyDown {
                monitor.handler?(keyCode)
            } else if type == .flagsChanged, monitor.isModifierPress(keyCode: keyCode, flags: event.flags) {
                monitor.handler?(keyCode)
            }
            return Unmanaged.passUnretained(event)
        }

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: userInfo
        ) else {
            permissionGranted = false
            isRunning = false
            ready.signal()
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        let loop = CFRunLoopGetCurrent()
        lock.lock()
        self.tap = tap
        self.source = source
        self.threadRunLoop = loop
        self.isRunning = true
        self.permissionGranted = true
        lock.unlock()

        if let source {
            CFRunLoopAddSource(loop, source, .commonModes)
        }
        CGEvent.tapEnable(tap: tap, enable: true)
        ready.signal()
        CFRunLoopRun()

        if let source {
            CFRunLoopRemoveSource(loop, source, .commonModes)
        }
    }

    private func isModifierPress(keyCode: UInt16, flags: CGEventFlags) -> Bool {
        switch keyCode {
        case 0x38, 0x3C:
            return flags.contains(.maskShift)
        case 0x3B, 0x3E:
            return flags.contains(.maskControl)
        case 0x3A, 0x3D:
            return flags.contains(.maskAlternate)
        case 0x37:
            return flags.contains(.maskCommand)
        case 0x39:
            return flags.contains(.maskAlphaShift)
        case 0x3F:
            return flags.contains(.maskSecondaryFn)
        default:
            return true
        }
    }
}
