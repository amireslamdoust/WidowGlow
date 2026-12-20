import Foundation
import CoreGraphics
import ApplicationServices

public final class KeyMonitor: @unchecked Sendable {
    public typealias Handler = (UInt16) -> Void

    private var tap: CFMachPort?
    private var source: CFRunLoopSource?
    private var handler: Handler?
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

    public func start(handler: @escaping Handler) {
        stop()
        self.handler = handler
        permissionGranted = Self.hasListenPermission()
        guard permissionGranted else {
            isRunning = false
            return
        }

        let mask = (1 << CGEventType.keyDown.rawValue)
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
            if type == .keyDown {
                let keyCode = UInt16(event.getIntegerValueField(.keyboardEventKeycode))
                monitor.handler?(keyCode)
            }
            return Unmanaged.passUnretained(event)
        }

        let userInfo = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .listenOnly,
            eventsOfInterest: CGEventMask(mask),
            callback: callback,
            userInfo: userInfo
        ) else {
            permissionGranted = false
            isRunning = false
            return
        }

        self.tap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        self.source = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
        isRunning = true
        permissionGranted = true
    }

    public func stop() {
        if let tap {
            CGEvent.tapEnable(tap: tap, enable: false)
        }
        if let source {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        tap = nil
        source = nil
        handler = nil
        isRunning = false
    }
}
