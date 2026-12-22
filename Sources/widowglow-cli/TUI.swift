import Darwin
import Foundation
import WidowGlowCore

final class WidowGlowTUI {
    private let controller: KeyboardController
    private let terminal = TerminalRaw()
    private var settings: LightingSettings
    private var tab = 0
    private var selection = 0
    private var running = true
    private var preview = KeyboardMatrix()
    private var message = "Ready"
    private var sessionOff = false
    private var lastLines: [String] = []
    private var lastDraw = Date.distantPast
    private var dirty = true
    private var watchdog: Process?
    private let palette: [RGBColor] = [
        .red, .green, .blue, .cyan, .magenta, .yellow, .white, .orange,
        RGBColor(r: 255, g: 64, b: 160), RGBColor(r: 80, g: 160, b: 255)
    ]

    init(controller: KeyboardController) {
        self.controller = controller
        self.settings = SettingsStore.shared.load()
        if let waveIndex = HardwareEffect.allCases.filter({ $0 != .custom }).firstIndex(of: settings.hardwareEffect) {
            selection = waveIndex
        }
    }

    func run() {
        guard terminal.isTTY else {
            fputs("widowglow-cli tui requires an interactive terminal.\n", stderr)
            return
        }

        TUISignal.terminal = terminal
        signal(SIGINT, tuiStopHandler)
        signal(SIGTERM, tuiStopHandler)
        signal(SIGHUP, tuiStopHandler)
        signal(SIGWINCH, tuiWinchHandler)

        watchdog = ProcessGuard.startWatchdog()
        terminal.enter()
        defer {
            controller.prepareForQuit()
            terminal.restore()
        }

        applyCurrent(showErrors: false)

        while running {
            if TUISignal.stopRequested {
                running = false
                break
            }
            if TUISignal.resized {
                TUISignal.resized = false
                lastLines = []
                dirty = true
                terminal.writeAll("\u{001B}[2J")
            }
            updatePreview()
            drawIfNeeded()
            if let byte = terminal.readByte() {
                handle(byte)
                dirty = true
            }
        }
    }

    private func updatePreview() {
        let frame = controller.lastFrame
        if frame != preview {
            preview = frame
            dirty = true
        } else if !settings.softwarePatternEnabled && !sessionOff {
            let fallback = hardwarePreview()
            if fallback != preview {
                preview = fallback
                dirty = true
            }
        }
    }

    private func hardwarePreview() -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        switch settings.hardwareEffect {
        case .off:
            matrix.fill(.black)
        case .static:
            matrix.fill(settings.staticColor)
        case .wave, .spectrum:
            let time = Date().timeIntervalSince1970
            for row in 0..<KeyboardMatrix.rows {
                for col in 0..<KeyboardMatrix.cols {
                    matrix[row, col] = RGBColor.hsv(h: Double(col) * 16 + time * 40, s: 1, v: 1)
                }
            }
        default:
            matrix.fill(settings.staticColor)
        }
        return matrix
    }

    private func applyCurrent(showErrors: Bool = true) {
        sessionOff = false
        do {
            try controller.setBrightness(percent: max(settings.brightnessPercent, 1))
            if settings.softwarePatternEnabled {
                controller.startPattern(settings.pattern)
            } else {
                controller.stopPattern()
                try controller.applyHardwareEffect(settings.hardwareEffect, color: settings.staticColor)
            }
            SettingsStore.shared.save(settings)
            preview = controller.lastFrame
            if !controller.isConnected {
                message = "Disconnected. Press c to reconnect."
            }
        } catch {
            if settings.softwarePatternEnabled {
                controller.startPattern(settings.pattern)
            }
            preview = controller.lastFrame
            message = showErrors ? error.localizedDescription : "Disconnected. Press c to reconnect."
        }
        dirty = true
    }

    private func handle(_ byte: UInt8) {
        switch byte {
        case UInt8(ascii: "q"), UInt8(ascii: "Q"), 3:
            running = false
        case UInt8(ascii: "\t"):
            tab = (tab + 1) % 3
            selection = 0
        case UInt8(ascii: "1"):
            tab = 0
            selection = 0
        case UInt8(ascii: "2"):
            tab = 1
            selection = 0
        case UInt8(ascii: "3"):
            tab = 2
            selection = 0
        case 0x1B:
            handleEscape()
        case UInt8(ascii: "\r"), UInt8(ascii: "\n"), UInt8(ascii: " "):
            activate()
        case UInt8(ascii: "["):
            settings.brightnessPercent = max(1, settings.brightnessPercent - 5)
            applyCurrent()
        case UInt8(ascii: "]"):
            settings.brightnessPercent = min(100, settings.brightnessPercent + 5)
            applyCurrent()
        case UInt8(ascii: "r"), UInt8(ascii: "R"):
            settings.pattern.rainbow.toggle()
            applyCurrent()
        case UInt8(ascii: "c"), UInt8(ascii: "C"):
            retryConnection()
        case UInt8(ascii: "b"), UInt8(ascii: "B"):
            settings.pattern.baseColor = nextColor(after: settings.pattern.baseColor)
            settings.staticColor = settings.pattern.baseColor
            applyCurrent()
        case UInt8(ascii: "a"), UInt8(ascii: "A"):
            settings.pattern.accentColor = nextColor(after: settings.pattern.accentColor)
            applyCurrent()
        case UInt8(ascii: "-"):
            settings.pattern.speed = max(0.05, settings.pattern.speed - 0.05)
            applyCurrent()
        case UInt8(ascii: "="), UInt8(ascii: "+"):
            settings.pattern.speed = min(1, settings.pattern.speed + 0.05)
            applyCurrent()
        default:
            break
        }
    }

    private func nextColor(after color: RGBColor) -> RGBColor {
        if let index = palette.firstIndex(of: color) {
            return palette[(index + 1) % palette.count]
        }
        return palette[0]
    }

    private func retryConnection() {
        if controller.reconnect() {
            applyCurrent()
            message = "Connected to BlackWidow V3"
        } else {
            message = "Disconnected. Press c to reconnect."
        }
        dirty = true
    }

    private func handleEscape() {
        guard let first = terminal.readByte() else {
            running = false
            return
        }
        if first == UInt8(ascii: "[") || first == UInt8(ascii: "O") {
            guard let code = terminal.readByte() else { return }
            switch code {
            case UInt8(ascii: "A"):
                selection = max(0, selection - 1)
            case UInt8(ascii: "B"):
                selection = min(maxIndex(), selection + 1)
            case UInt8(ascii: "C"):
                tab = (tab + 1) % 3
                selection = 0
            case UInt8(ascii: "D"):
                tab = (tab + 2) % 3
                selection = 0
            default:
                break
            }
        } else {
            running = false
        }
    }

    private func maxIndex() -> Int {
        switch tab {
        case 0: return HardwareEffect.allCases.filter { $0 != .custom }.count - 1
        case 1: return SoftwarePattern.allCases.count - 1
        default: return 4
        }
    }

    private func activate() {
        switch tab {
        case 0:
            let effects = HardwareEffect.allCases.filter { $0 != .custom }
            settings.hardwareEffect = effects[selection]
            settings.softwarePatternEnabled = false
            if settings.hardwareEffect == .off {
                sessionOff = true
                do {
                    try controller.applyHardwareEffect(.off, color: settings.staticColor)
                    preview = KeyboardMatrix()
                    message = "Hardware effect · Off"
                    SettingsStore.shared.save(settings)
                } catch {
                    message = error.localizedDescription
                }
            } else {
                applyCurrent()
                if controller.isConnected {
                    message = "Hardware effect · \(settings.hardwareEffect.displayName)"
                }
            }
        case 1:
            settings.pattern.pattern = SoftwarePattern.allCases[selection]
            settings.softwarePatternEnabled = true
            applyCurrent()
            if controller.isConnected {
                message = "Pattern · \(settings.pattern.pattern.displayName)"
            }
            if settings.pattern.pattern.isReactive && !controller.inputMonitoringGranted {
                message += " · grant Input Monitoring for live key reactions"
            }
        default:
            let diagnostics: [DiagnosticColor] = [.red, .green, .blue, .white, .off]
            let diagnostic = diagnostics[selection]
            do {
                settings.softwarePatternEnabled = false
                controller.stopPattern()
                try controller.runDiagnostic(diagnostic)
                preview = controller.lastFrame
                sessionOff = diagnostic == .off
                message = "Diagnostic · \(diagnostic.displayName)"
            } catch {
                preview = LEDDiagnostics.fullBoard(diagnostic)
                message = controller.isConnected ? error.localizedDescription : "Disconnected. Press c to reconnect."
            }
        }
        dirty = true
    }

    private func drawIfNeeded() {
        let now = Date()
        let animated = settings.softwarePatternEnabled || settings.hardwareEffect == .wave || settings.hardwareEffect == .spectrum
        if !dirty && (!animated || now.timeIntervalSince(lastDraw) < 0.12) {
            return
        }
        if animated && now.timeIntervalSince(lastDraw) < 0.08 && !dirty {
            return
        }
        let size = terminal.terminalSize()
        let snapshot = TUISnapshot(
            width: size.cols,
            height: size.rows,
            connected: controller.isConnected,
            brightness: settings.brightnessPercent,
            tab: tab,
            selection: selection,
            settings: settings,
            preview: preview,
            message: message,
            sessionOff: sessionOff
        )
        let lines = TUIRenderer.lines(for: snapshot)
        let output = TUIRenderer.frame(for: snapshot, previous: lastLines.isEmpty ? nil : lastLines)
        if !output.isEmpty {
            terminal.writeAll(output)
        }
        lastLines = lines
        lastDraw = now
        dirty = false
    }
}

enum TUISignal {
    static var terminal: TerminalRaw?
    static var resized = false
    static var stopRequested = false
}

private func tuiStopHandler(_ signal: Int32) {
    TUISignal.stopRequested = true
}

private func tuiWinchHandler(_ signal: Int32) {
    TUISignal.resized = true
}
