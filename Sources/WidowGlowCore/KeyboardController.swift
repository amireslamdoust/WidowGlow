import Foundation

public final class KeyboardController: @unchecked Sendable {
    public let transport: HIDTransport
    public let engine: PatternEngine
    public let keyMonitor: KeyMonitor
    public private(set) var lastFrame: KeyboardMatrix
    public private(set) var lastError: String?
    public private(set) var brightnessPercent: Int = 100
    public var onFrame: ((KeyboardMatrix) -> Void)?

    private var patternTimer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "WidowGlow.controller")
    private var patternRunning = false

    public init(
        transport: HIDTransport = USBDeviceTransport(),
        engine: PatternEngine = PatternEngine(),
        keyMonitor: KeyMonitor = KeyMonitor()
    ) {
        self.transport = transport
        self.engine = engine
        self.keyMonitor = keyMonitor
        self.lastFrame = KeyboardMatrix()
    }

    public var isConnected: Bool {
        transport.isConnected
    }

    public var inputMonitoringGranted: Bool {
        KeyMonitor.hasListenPermission()
    }

    public var keyListenerActive: Bool {
        keyMonitor.isRunning
    }

    @discardableResult
    public func refresh() -> Bool {
        do {
            try transport.refresh()
            lastError = nil
            return true
        } catch {
            lastError = error.localizedDescription
            return false
        }
    }

    public func statusSummary() -> String {
        if !transport.isConnected {
            _ = refresh()
        }
        if transport.isConnected {
            var brightness = brightnessPercent
            if let value = try? readBrightness() {
                brightness = Int((Double(value) / 255.0 * 100.0).rounded())
            }
            return "Connected: Razer BlackWidow V3 (1532:024E), brightness \(brightness)%"
        }
        let probe = USBDeviceProbe.probe().summary
        if let lastError {
            return "\(lastError)\n\(probe)"
        }
        return "Razer BlackWidow V3 not connected\n\(probe)"
    }

    public func probeSummary() -> String {
        USBDeviceProbe.probe().summary
    }

    public func setBrightness(percent: Int) throws {
        let clamped = min(100, max(0, percent))
        brightnessPercent = clamped
        let value = UInt8((Double(clamped) / 100.0 * 255.0).rounded())
        try send(RazerCommandFactory.brightness(value))
    }

    public func readBrightness() throws -> UInt8 {
        let response = try transport.sendAndReceive(RazerCommandFactory.getBrightness())
        return response.argument(2)
    }

    public func applyHardwareEffect(_ effect: HardwareEffect, color: RGBColor, speed: UInt8 = 2) throws {
        stopPattern()
        try send(effect.report(color: color, speed: speed))
    }

    public func applyMatrix(_ matrix: KeyboardMatrix) throws {
        lastFrame = matrix
        onFrame?(matrix)
        if !transport.isConnected {
            try transport.refresh()
        }
        for report in matrix.customRowReports() {
            try transport.send(report)
        }
        try transport.send(RazerCommandFactory.applyCustomFrame())
    }

    public func setKey(named name: String, color: RGBColor, exclusive: Bool = false) throws {
        guard let key = USQWERTYLayout.key(named: name) else {
            throw WidowGlowError.invalidKey(name)
        }
        var matrix = exclusive ? KeyboardMatrix() : lastFrame
        matrix[key.row, key.col] = color
        try applyMatrix(matrix)
    }

    public func runDiagnostic(_ diagnostic: DiagnosticColor) throws {
        stopPattern()
        try setBrightness(percent: diagnostic == .off ? brightnessPercent : 100)
        try applyMatrix(LEDDiagnostics.fullBoard(diagnostic))
    }

    public func runKeyDiagnostic(name: String, diagnostic: DiagnosticColor, dimSurroundings: Bool) throws {
        stopPattern()
        try setBrightness(percent: 100)
        try applyMatrix(LEDDiagnostics.isolate(named: name, diagnostic: diagnostic, dimSurroundings: dimSurroundings))
    }

    public func startPattern(_ configuration: PatternConfiguration) {
        stopPattern()
        engine.updateConfiguration(configuration)
        patternRunning = true
        keyMonitor.start { [weak self] keyCode in
            guard let self, let key = USQWERTYLayout.key(forKeyCode: keyCode) else { return }
            self.engine.registerKeyPress(row: key.row, col: key.col, at: Date().timeIntervalSince1970)
        }
        if configuration.pattern == .rippleExplosion || configuration.pattern == .reactiveBurst {
            let origin = USQWERTYLayout.key(named: "Space") ?? USQWERTYLayout.keys[0]
            engine.registerKeyPress(row: origin.row, col: origin.col, at: Date().timeIntervalSince1970)
        }
        let interval = 1.0 / Double(configuration.fpsCap)
        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now(), repeating: interval)
        timer.setEventHandler { [weak self] in
            self?.tickPattern()
        }
        patternTimer = timer
        timer.resume()
        queue.async { [weak self] in
            self?.tickPattern()
        }
    }

    public func stopPattern() {
        patternRunning = false
        patternTimer?.cancel()
        patternTimer = nil
        keyMonitor.stop()
    }

    public func renderPreview(at time: TimeInterval = Date().timeIntervalSince1970) -> KeyboardMatrix {
        engine.render(at: time)
    }

    private func tickPattern() {
        guard patternRunning else { return }
        let frame = engine.render(at: Date().timeIntervalSince1970)
        lastFrame = frame
        onFrame?(frame)
        do {
            if !transport.isConnected {
                try transport.refresh()
            }
            for report in frame.customRowReports() {
                try transport.send(report)
            }
            try transport.send(RazerCommandFactory.applyCustomFrame())
            lastError = nil
        } catch {
            lastError = error.localizedDescription
        }
    }

    private func send(_ report: RazerReport) throws {
        if !transport.isConnected {
            try transport.refresh()
        }
        try transport.send(report)
    }
}
