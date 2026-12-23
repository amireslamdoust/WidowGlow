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
    private let callbackLock = NSLock()
    private var frameHandler: ((KeyboardMatrix) -> Void)?
    private var connectionHandler: ((Bool) -> Void)?

    public var onFrame: ((KeyboardMatrix) -> Void)? {
        get {
            callbackLock.lock()
            defer { callbackLock.unlock() }
            return frameHandler
        }
        set {
            callbackLock.lock()
            frameHandler = newValue
            callbackLock.unlock()
        }
    }

    public var onConnectionChange: ((Bool) -> Void)? {
        get {
            callbackLock.lock()
            defer { callbackLock.unlock() }
            return connectionHandler
        }
        set {
            callbackLock.lock()
            connectionHandler = newValue
            callbackLock.unlock()
        }
    }

    private let queue = DispatchQueue(label: "WidowGlow.controller")
    private let queueKey = DispatchSpecificKey<UInt8>()
    private var patternTimer: DispatchSourceTimer?
    private var reconnectWork: DispatchWorkItem?
    private var patternRunning = false
    private var reconnectAttempt = 0
    private var reconnectScheduled = false
    private let hotplug = USBHotplugMonitor()
    private let enableDeviceMonitoring: Bool
    private let reconnectDelays: [TimeInterval] = [0.25, 0.6, 1.2]
    private var connectedCache = false
    private var lastNotifiedConnection: Bool?
    private var storedWaveSent = false

    private var lastFrameStorage = KeyboardMatrix()
    private var lastErrorStorage: String?
    private var brightnessStorage = 100
    private var desiredStorage: DesiredLighting = .hardware(effect: .wave, color: .red, speed: 2)

    public init(
        transport: HIDTransport = TransportFactory.makeDefault(),
        engine: PatternEngine = PatternEngine(),
        keyMonitor: KeyMonitor = KeyMonitor(),
        enableDeviceMonitoring: Bool = true
    ) {
        self.transport = transport
        self.engine = engine
        self.keyMonitor = keyMonitor
        self.enableDeviceMonitoring = enableDeviceMonitoring
        queue.setSpecific(key: queueKey, value: 1)
        if enableDeviceMonitoring {
            startMonitoring()
        }
    }

    deinit {
        reconnectWork?.cancel()
        patternTimer?.cancel()
        hotplug.stop()
    }

    public var lastFrame: KeyboardMatrix {
        sync { lastFrameStorage }
    }

    public var lastError: String? {
        sync { lastErrorStorage }
    }

    public var brightnessPercent: Int {
        sync { brightnessStorage }
    }

    public var desiredLighting: DesiredLighting {
        sync { desiredStorage }
    }

    public var isConnected: Bool {
        sync { connectedCache }
    }

    public var inputMonitoringGranted: Bool {
        KeyMonitor.hasListenPermission()
    }

    public var keyListenerActive: Bool {
        keyMonitor.isRunning
    }

    @discardableResult
    public func refresh() -> Bool {
        sync { refreshLocked() }
    }

    @discardableResult
    public func reconnect() -> Bool {
        sync {
            transport.close()
            connectedCache = false
            let opened = refreshLocked()
            if opened {
                restoreLightingLocked()
            } else {
                scheduleReconnectLocked()
            }
            return opened
        }
    }

    public func handleWake() {
        queue.async { [weak self] in
            guard let self else { return }
            self.keyMonitor.ensureRunning()
            self.transport.close()
            self.connectedCache = false
            if self.refreshLocked() {
                self.restoreLightingLocked()
            } else {
                self.scheduleReconnectLocked()
            }
        }
    }

    public func handleDetach() {
        queue.async { [weak self] in
            guard let self else { return }
            self.transport.close()
            self.connectedCache = false
            self.lastErrorStorage = "Razer BlackWidow V3 disconnected"
            self.notifyConnectionLocked(false)
            self.scheduleReconnectLocked()
        }
    }

    public func prepareForQuit() {
        sync {
            reconnectWork?.cancel()
            reconnectScheduled = false
            stopPatternLocked()
            let brightness = max(brightnessStorage, 1)
            brightnessStorage = brightness
            if refreshLocked() {
                storePersistentWaveIfNeededLocked()
                try? sendLocked(RazerCommandFactory.brightness(visibleBrightnessByte(brightness)))
                try? sendLocked(RazerCommandFactory.effectWave())
            }
            transport.close()
            connectedCache = false
        }
    }

    public func statusSummary() -> String {
        sync {
            if connectedCache {
                return "Connected: Razer BlackWidow V3 (1532:024E), brightness \(brightnessStorage)%"
            }
            if let lastErrorStorage {
                return "\(lastErrorStorage)\nRazer BlackWidow V3 not connected"
            }
            return "Razer BlackWidow V3 not connected"
        }
    }

    public func probeSummary() -> String {
        USBDeviceProbe.probe().summary
    }

    public func setBrightness(percent: Int) throws {
        try sync {
            let clamped = min(100, max(0, percent))
            brightnessStorage = clamped
            let value = visibleBrightnessByte(max(clamped, clamped == 0 ? 0 : clamped))
            try sendLocked(RazerCommandFactory.brightness(clamped == 0 ? 0 : value))
        }
    }

    public func readBrightness() throws -> UInt8 {
        try sync {
            let response = try transport.sendAndReceive(RazerCommandFactory.getBrightness())
            return response.argument(2)
        }
    }

    public func applyHardwareEffect(_ effect: HardwareEffect, color: RGBColor, speed: UInt8 = 2) throws {
        try sync {
            desiredStorage = .hardware(effect: effect, color: color, speed: speed)
            stopPatternLocked()
            storePersistentWaveIfNeededLocked()
            try sendLocked(effect.report(color: color, speed: speed))
            if effect != .off {
                updatePreviewFrameLocked(previewMatrix(for: effect, color: color))
            }
        }
    }

    public func applyMatrix(_ matrix: KeyboardMatrix) throws {
        try sync {
            desiredStorage = .matrix(matrix)
            try applyMatrixLocked(matrix)
        }
    }

    public func setKey(named name: String, color: RGBColor, exclusive: Bool = false) throws {
        guard let key = USQWERTYLayout.key(named: name) else {
            throw WidowGlowError.invalidKey(name)
        }
        try sync {
            var matrix = exclusive ? KeyboardMatrix() : lastFrameStorage
            matrix[key.row, key.col] = color
            desiredStorage = .matrix(matrix)
            try applyMatrixLocked(matrix)
        }
    }

    public func runDiagnostic(_ diagnostic: DiagnosticColor) throws {
        try sync {
            stopPatternLocked()
            if diagnostic != .off {
                brightnessStorage = 100
                try sendLocked(RazerCommandFactory.brightness(255))
            }
            try applyMatrixLocked(LEDDiagnostics.fullBoard(diagnostic))
        }
    }

    public func runKeyDiagnostic(name: String, diagnostic: DiagnosticColor, dimSurroundings: Bool) throws {
        try sync {
            stopPatternLocked()
            brightnessStorage = 100
            try sendLocked(RazerCommandFactory.brightness(255))
            try applyMatrixLocked(LEDDiagnostics.isolate(named: name, diagnostic: diagnostic, dimSurroundings: dimSurroundings))
        }
    }

    public func startPattern(_ configuration: PatternConfiguration) {
        sync {
            startPatternLocked(configuration)
        }
    }

    public func stopPattern() {
        sync {
            stopPatternLocked()
        }
    }

    public func renderPreview(at time: TimeInterval = Date().timeIntervalSince1970) -> KeyboardMatrix {
        lastFrame
    }

    public func restoreLighting() {
        sync {
            restoreLightingLocked()
        }
    }

    public func storePersistentWaveIfNeeded() {
        sync {
            storePersistentWaveIfNeededLocked()
        }
    }

    private func startPatternLocked(_ configuration: PatternConfiguration) {
        desiredStorage = .pattern(configuration)
        stopPatternLocked()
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
            self?.tickPatternLocked()
        }
        patternTimer = timer
        timer.resume()
        tickPatternLocked()
    }

    private func stopPatternLocked() {
        patternRunning = false
        patternTimer?.cancel()
        patternTimer = nil
        keyMonitor.stop()
    }

    private func tickPatternLocked() {
        guard patternRunning else { return }
        keyMonitor.ensureRunning()
        let frame = engine.render(at: Date().timeIntervalSince1970)
        updatePreviewFrameLocked(frame)
        do {
            if !connectedCache {
                try transport.refresh()
                connectedCache = transport.isConnected
                try restoreBrightnessOnlyLocked()
            }
            try writeCustomFrameLocked(frame)
            lastErrorStorage = nil
            notifyConnectionLocked(true)
        } catch {
            lastErrorStorage = error.localizedDescription
            transport.close()
            connectedCache = false
            notifyConnectionLocked(false)
            scheduleReconnectLocked()
        }
    }

    private func restoreLightingLocked() {
        do {
            storePersistentWaveIfNeededLocked()
            try sendLocked(RazerCommandFactory.brightness(visibleBrightnessByte(max(brightnessStorage, 1))))
            switch desiredStorage {
            case .hardware(let effect, let color, let speed):
                stopPatternLocked()
                try sendLocked(effect.report(color: color, speed: speed))
                if effect != .off {
                    updatePreviewFrameLocked(previewMatrix(for: effect, color: color))
                }
            case .pattern(let configuration):
                startPatternLocked(configuration)
            case .matrix(let matrix):
                try applyMatrixLocked(matrix)
            }
            lastErrorStorage = nil
            notifyConnectionLocked(true)
        } catch {
            lastErrorStorage = error.localizedDescription
            transport.close()
            connectedCache = false
            notifyConnectionLocked(false)
            scheduleReconnectLocked()
        }
    }

    @discardableResult
    private func refreshLocked() -> Bool {
        do {
            if connectedCache && transport.isConnected {
                lastErrorStorage = nil
                notifyConnectionLocked(true)
                return true
            }
            try transport.refresh()
            connectedCache = transport.isConnected
            if connectedCache {
                lastErrorStorage = nil
                notifyConnectionLocked(true)
                return true
            }
            throw WidowGlowError.deviceNotFound
        } catch {
            lastErrorStorage = error.localizedDescription
            connectedCache = false
            notifyConnectionLocked(false)
            return false
        }
    }

    private func sendLocked(_ report: RazerReport) throws {
        do {
            if !connectedCache {
                try transport.refresh()
                connectedCache = transport.isConnected
            }
            try transport.send(report)
            connectedCache = true
            notifyConnectionLocked(true)
        } catch {
            transport.close()
            connectedCache = false
            notifyConnectionLocked(false)
            scheduleReconnectLocked()
            throw error
        }
    }

    private func applyMatrixLocked(_ matrix: KeyboardMatrix) throws {
        updatePreviewFrameLocked(matrix)
        do {
            if !connectedCache {
                try transport.refresh()
                connectedCache = transport.isConnected
            }
            try writeCustomFrameLocked(matrix)
            notifyConnectionLocked(true)
        } catch {
            transport.close()
            connectedCache = false
            notifyConnectionLocked(false)
            scheduleReconnectLocked()
            throw error
        }
    }

    private func writeCustomFrameLocked(_ matrix: KeyboardMatrix) throws {
        let rows = matrix.customRowReports()
        for report in rows {
            try transport.send(report)
        }
        try transport.send(RazerCommandFactory.applyCustomFrame())
    }

    private func restoreBrightnessOnlyLocked() throws {
        try transport.send(RazerCommandFactory.brightness(visibleBrightnessByte(max(brightnessStorage, 1))))
    }

    private func storePersistentWaveIfNeededLocked() {
        guard !storedWaveSent else { return }
        guard connectedCache || refreshLocked() else { return }
        do {
            try transport.send(RazerCommandFactory.brightness(visibleBrightnessByte(max(brightnessStorage, 1)), store: RazerDeviceID.varStore))
            try transport.send(RazerCommandFactory.storedWave())
            storedWaveSent = true
            SettingsStore.shared.persistentWaveStored = true
        } catch {
            lastErrorStorage = error.localizedDescription
        }
    }

    private func startMonitoring() {
        hotplug.onAttach = { [weak self] in
            self?.queue.async {
                self?.reconnectAttempt = 0
                self?.scheduleReconnectLocked()
            }
        }
        hotplug.onDetach = { [weak self] in
            self?.handleDetach()
        }
        hotplug.start()
        queue.async { [weak self] in
            guard let self else { return }
            if !self.refreshLocked() {
                self.scheduleReconnectLocked()
            }
        }
    }

    private func scheduleReconnectLocked() {
        guard enableDeviceMonitoring else { return }
        guard !reconnectScheduled else { return }
        reconnectScheduled = true
        let delay: TimeInterval
        if reconnectAttempt < reconnectDelays.count {
            delay = reconnectDelays[reconnectAttempt]
        } else {
            delay = 1.5
        }
        reconnectAttempt += 1
        let work = DispatchWorkItem { [weak self] in
            guard let self else { return }
            self.reconnectScheduled = false
            if self.connectedCache { return }
            self.transport.close()
            if self.refreshLocked() {
                self.reconnectAttempt = 0
                self.restoreLightingLocked()
            } else {
                self.scheduleReconnectLocked()
            }
        }
        reconnectWork = work
        queue.asyncAfter(deadline: .now() + delay, execute: work)
    }

    private func notifyConnectionLocked(_ connected: Bool) {
        if lastNotifiedConnection == connected { return }
        lastNotifiedConnection = connected
        callbackLock.lock()
        let handler = connectionHandler
        callbackLock.unlock()
        handler?(connected)
    }

    private func updatePreviewFrameLocked(_ frame: KeyboardMatrix) {
        lastFrameStorage = frame
        callbackLock.lock()
        let handler = frameHandler
        callbackLock.unlock()
        handler?(frame)
    }

    private func visibleBrightnessByte(_ percent: Int) -> UInt8 {
        let visible = min(100, max(1, percent))
        return UInt8((Double(visible) / 100.0 * 255.0).rounded())
    }

    private func previewMatrix(for effect: HardwareEffect, color: RGBColor) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        switch effect {
        case .off:
            matrix.fill(.black)
        case .static:
            matrix.fill(color)
        case .wave, .spectrum:
            for row in 0..<KeyboardMatrix.rows {
                for col in 0..<KeyboardMatrix.cols {
                    matrix[row, col] = RGBColor.hsv(h: Double(col) * 16 + Double(row) * 8, s: 1, v: 1)
                }
            }
        default:
            matrix.fill(color == .black ? .red : color)
        }
        return matrix
    }

    private func sync<T>(_ body: () throws -> T) rethrows -> T {
        if DispatchQueue.getSpecific(key: queueKey) != nil {
            return try body()
        }
        return try queue.sync(execute: body)
    }
}
