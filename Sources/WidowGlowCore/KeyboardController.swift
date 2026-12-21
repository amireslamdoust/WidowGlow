import Foundation

public enum DesiredLighting: Equatable, Sendable {
    case hardware(effect: HardwareEffect, color: RGBColor, speed: UInt8)
    case pattern(PatternConfiguration)
    case matrix(KeyboardMatrix)
}

public final class KeyboardController: @unchecked Sendable {
    public let transport: HIDTransport
    public let engine: PatternEngine
    public let keyMonitor: KeyMonitor
    public private(set) var lastFrame: KeyboardMatrix
    public private(set) var lastError: String?
    public private(set) var brightnessPercent: Int = 100
    public private(set) var desiredLighting: DesiredLighting = .hardware(effect: .spectrum, color: .red, speed: 2)
    public var onFrame: ((KeyboardMatrix) -> Void)?
    public var onConnectionChange: ((Bool) -> Void)?

    private var patternTimer: DispatchSourceTimer?
    private var reconnectWork: DispatchWorkItem?
    private var pollTimer: DispatchSourceTimer?
    private let queue = DispatchQueue(label: "WidowGlow.controller")
    private var patternRunning = false
    private var reconnectAttempt = 0
    private let hotplug = USBHotplugMonitor()
    private let enableDeviceMonitoring: Bool
    private let reconnectDelays: [TimeInterval] = [0.25, 0.6, 1.2]

    public init(
        transport: HIDTransport = USBDeviceTransport(),
        engine: PatternEngine = PatternEngine(),
        keyMonitor: KeyMonitor = KeyMonitor(),
        enableDeviceMonitoring: Bool = true
    ) {
        self.transport = transport
        self.engine = engine
        self.keyMonitor = keyMonitor
        self.enableDeviceMonitoring = enableDeviceMonitoring
        self.lastFrame = KeyboardMatrix()
        if enableDeviceMonitoring {
            startMonitoring()
        }
    }

    deinit {
        pollTimer?.cancel()
        reconnectWork?.cancel()
        hotplug.stop()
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
            transport.close()
            try transport.refresh()
            lastError = nil
            notifyConnection(true)
            return true
        } catch {
            lastError = error.localizedDescription
            notifyConnection(false)
            scheduleReconnect()
            return false
        }
    }

    @discardableResult
    public func reconnect() -> Bool {
        transport.close()
        let opened = refresh()
        if opened {
            restoreLighting()
        }
        return opened
    }

    public func handleWake() {
        keyMonitor.ensureRunning()
        _ = reconnect()
    }

    public func handleDetach() {
        transport.close()
        lastError = "Razer BlackWidow V3 disconnected"
        notifyConnection(false)
        scheduleReconnect()
    }

    public func prepareForQuit() {
        reconnectWork?.cancel()
        pollTimer?.cancel()
        let restoreColor: RGBColor
        switch desiredLighting {
        case .pattern(let configuration):
            restoreColor = configuration.baseColor
        case .hardware(_, let color, _):
            restoreColor = color
        case .matrix:
            restoreColor = lastFrame[0, 1] == .black ? .white : lastFrame[0, 1]
        }
        stopPattern()
        if transport.isConnected || refresh() {
            try? setBrightness(percent: max(brightnessPercent, 1))
            try? transport.send(HardwareEffect.static.report(color: restoreColor, speed: 2))
        }
        transport.close()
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
        desiredLighting = .hardware(effect: effect, color: color, speed: speed)
        stopPattern()
        try send(effect.report(color: color, speed: speed))
    }

    public func applyMatrix(_ matrix: KeyboardMatrix) throws {
        desiredLighting = .matrix(matrix)
        lastFrame = matrix
        onFrame?(matrix)
        do {
            if !transport.isConnected {
                try transport.refresh()
            }
            for report in matrix.customRowReports() {
                try transport.send(report)
            }
            try transport.send(RazerCommandFactory.applyCustomFrame())
            notifyConnection(true)
        } catch {
            transport.close()
            notifyConnection(false)
            scheduleReconnect()
            throw error
        }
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
        desiredLighting = .pattern(configuration)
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

    public func restoreLighting() {
        do {
            try setBrightness(percent: brightnessPercent)
            switch desiredLighting {
            case .hardware(let effect, let color, let speed):
                stopPattern()
                try send(effect.report(color: color, speed: speed))
            case .pattern(let configuration):
                startPattern(configuration)
            case .matrix(let matrix):
                try applyMatrix(matrix)
            }
            lastError = nil
            notifyConnection(true)
        } catch {
            lastError = error.localizedDescription
            transport.close()
            notifyConnection(false)
            scheduleReconnect()
        }
    }

    private func tickPattern() {
        guard patternRunning else { return }
        keyMonitor.ensureRunning()
        let frame = engine.render(at: Date().timeIntervalSince1970)
        lastFrame = frame
        onFrame?(frame)
        do {
            if !transport.isConnected {
                try transport.refresh()
                try restoreBrightnessOnly()
            }
            for report in frame.customRowReports() {
                try transport.send(report)
            }
            try transport.send(RazerCommandFactory.applyCustomFrame())
            lastError = nil
            notifyConnection(true)
        } catch {
            lastError = error.localizedDescription
            transport.close()
            notifyConnection(false)
            scheduleReconnect()
        }
    }

    private func send(_ report: RazerReport) throws {
        do {
            if !transport.isConnected {
                try transport.refresh()
            }
            try transport.send(report)
            notifyConnection(true)
        } catch {
            transport.close()
            notifyConnection(false)
            scheduleReconnect()
            throw error
        }
    }

    private func restoreBrightnessOnly() throws {
        let value = UInt8((Double(brightnessPercent) / 100.0 * 255.0).rounded())
        try transport.send(RazerCommandFactory.brightness(value))
    }

    private func startMonitoring() {
        hotplug.onAttach = { [weak self] in
            self?.queue.async {
                self?.reconnectAttempt = 0
                self?.scheduleReconnect(immediate: false)
            }
        }
        hotplug.onDetach = { [weak self] in
            self?.queue.async {
                self?.handleDetach()
            }
        }
        hotplug.start()

        let timer = DispatchSource.makeTimerSource(queue: queue)
        timer.schedule(deadline: .now() + 1.5, repeating: 1.5)
        timer.setEventHandler { [weak self] in
            guard let self, !self.transport.isConnected else { return }
            if self.reconnect() {
                self.reconnectAttempt = 0
            }
        }
        pollTimer = timer
        timer.resume()
    }

    private func scheduleReconnect(immediate: Bool = false) {
        reconnectWork?.cancel()
        let delay: TimeInterval
        if immediate {
            delay = 0
        } else if reconnectAttempt < reconnectDelays.count {
            delay = reconnectDelays[reconnectAttempt]
        } else {
            delay = 1.5
        }
        reconnectAttempt += 1
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            if self.reconnect() {
                self.reconnectAttempt = 0
            } else {
                self.scheduleReconnect()
            }
        }
        reconnectWork = work
        queue.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func notifyConnection(_ connected: Bool) {
        onConnectionChange?(connected)
    }
}
