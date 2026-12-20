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
    private var message = "Arrows move, Enter applies, Q quits."
    private var lastPreviewTick = Date.timeIntervalSinceReferenceDate

    init(controller: KeyboardController) {
        self.controller = controller
        self.settings = SettingsStore.shared.load()
    }

    func run() {
        guard terminal.isTTY else {
            fputs("widowglow-cli tui requires an interactive terminal.\n", stderr)
            return
        }

        TUISignal.terminal = terminal
        signal(SIGINT, tuiSignalHandler)
        signal(SIGTERM, tuiSignalHandler)

        terminal.enter()
        defer {
            controller.stopPattern()
            terminal.restore()
        }

        _ = controller.refresh()
        applyCurrent(showErrors: false)
        startLocalPreviewIfNeeded()

        while running {
            updatePreview()
            draw()
            if let byte = terminal.readByte() {
                handle(byte)
            }
        }
    }

    private func startLocalPreviewIfNeeded() {
        if settings.softwarePatternEnabled {
            controller.startPattern(settings.pattern)
        }
    }

    private func updatePreview() {
        if settings.softwarePatternEnabled {
            preview = controller.lastFrame.cells.contains(where: { $0 != .black })
                ? controller.lastFrame
                : controller.renderPreview()
        } else if controller.lastFrame.cells.contains(where: { $0 != .black }) {
            preview = controller.lastFrame
        } else {
            preview = controller.renderPreview()
        }
    }

    private func applyCurrent(showErrors: Bool = true) {
        do {
            if controller.isConnected || controller.refresh() {
                try controller.setBrightness(percent: settings.brightnessPercent)
                if settings.softwarePatternEnabled {
                    controller.startPattern(settings.pattern)
                } else {
                    controller.stopPattern()
                    try controller.applyHardwareEffect(settings.hardwareEffect, color: settings.staticColor)
                }
            } else if settings.softwarePatternEnabled {
                controller.startPattern(settings.pattern)
            }
            SettingsStore.shared.save(settings)
            if !controller.isConnected {
                message = "Disconnected (press r to retry)"
            }
        } catch {
            if settings.softwarePatternEnabled {
                controller.startPattern(settings.pattern)
            }
            message = showErrors ? error.localizedDescription : "Disconnected (press r to retry)"
        }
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
            settings.brightnessPercent = max(0, settings.brightnessPercent - 5)
            applyCurrent()
        case UInt8(ascii: "]"):
            settings.brightnessPercent = min(100, settings.brightnessPercent + 5)
            applyCurrent()
        case UInt8(ascii: "r"):
            retryConnection()
        case UInt8(ascii: "R"):
            settings.pattern.rainbow.toggle()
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

    private func retryConnection() {
        if controller.refresh() {
            applyCurrent()
            message = "Connected to Razer BlackWidow V3"
        } else {
            message = "Disconnected (press r to retry)"
        }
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
            applyCurrent()
            if controller.isConnected {
                message = "Hardware effect: \(settings.hardwareEffect.displayName)"
            }
        case 1:
            settings.pattern.pattern = SoftwarePattern.allCases[selection]
            settings.softwarePatternEnabled = true
            applyCurrent()
            if controller.isConnected {
                message = "Pattern: \(settings.pattern.pattern.displayName)"
            }
            if settings.pattern.pattern.isReactive && !controller.inputMonitoringGranted {
                message += "  Tip: grant Input Monitoring for live key reactions."
            }
        default:
            let diagnostics: [DiagnosticColor] = [.red, .green, .blue, .white, .off]
            let diagnostic = diagnostics[selection]
            do {
                settings.softwarePatternEnabled = false
                controller.stopPattern()
                try controller.runDiagnostic(diagnostic)
                preview = controller.lastFrame
                message = "Diagnostic: \(diagnostic.displayName)"
            } catch {
                preview = LEDDiagnostics.fullBoard(diagnostic)
                message = controller.isConnected ? error.localizedDescription : "Disconnected (press r to retry)"
            }
        }
    }

    private func draw() {
        let size = terminal.terminalSize()
        var out = ANSI.clear
        out += ANSI.fg(0, 220, 255) + "WidowGlow TUI" + ANSI.reset
        out += "  BlackWidow V3  "
        if controller.isConnected {
            out += ANSI.fg(80, 220, 120) + "connected" + ANSI.reset
        } else {
            out += ANSI.fg(240, 160, 40) + "Disconnected (press r to retry)" + ANSI.reset
        }
        out += "\n"
        out += tabTitle(0, "Lighting") + "  " + tabTitle(1, "Patterns") + "  " + tabTitle(2, "Diagnostics") + "\n\n"
        out += renderKeyboard(preview, columns: size.cols)
        out += "\nBrightness \(settings.brightnessPercent)%   Speed \(String(format: "%.2f", settings.pattern.speed))   Rainbow \(settings.pattern.rainbow ? "on" : "off")\n"
        out += "Base \(settings.pattern.baseColor.hexString)  Accent \(settings.pattern.accentColor.hexString)\n\n"

        switch tab {
        case 0:
            let effects = HardwareEffect.allCases.filter { $0 != .custom }
            for (index, effect) in effects.enumerated() {
                out += row(index == selection, effect.displayName)
            }
        case 1:
            for (index, pattern) in SoftwarePattern.allCases.enumerated() {
                out += row(index == selection, pattern.displayName)
            }
        default:
            let labels = ["Full Red", "Full Green", "Full Blue", "Full White", "Off"]
            for (index, label) in labels.enumerated() {
                out += row(index == selection, label)
            }
            out += "\nSingle-key isolation: widowglow-cli diag key W red\n"
        }

        out += "\n" + clip(message, width: size.cols) + "\n"
        out += clip("Tab/arrows panels  Enter apply  [ ] brightness  -/= speed  r retry  R rainbow  Q quit", width: size.cols) + "\n"
        fputs(out, stdout)
        fflush(stdout)
    }

    private func tabTitle(_ index: Int, _ title: String) -> String {
        if tab == index {
            return ANSI.bg(0, 90, 140) + ANSI.fg(255, 255, 255) + " \(title) " + ANSI.reset
        }
        return " \(title) "
    }

    private func row(_ selected: Bool, _ title: String) -> String {
        selected ? ANSI.fg(0, 0, 0) + ANSI.bg(0, 220, 255) + "> \(title)" + ANSI.reset + "\n" : "  \(title)\n"
    }

    private func renderKeyboard(_ matrix: KeyboardMatrix, columns: Int) -> String {
        let cellWidth = columns >= 46 ? 2 : 1
        var lines: [String] = []
        for row in 0..<KeyboardMatrix.rows {
            var line = ""
            var used = 0
            for col in 0..<KeyboardMatrix.cols {
                if used + cellWidth > columns {
                    break
                }
                if USQWERTYLayout.key(row: row, col: col) == nil {
                    line += String(repeating: " ", count: cellWidth)
                } else {
                    let color = matrix[row, col]
                    line += ANSI.bg(color.r, color.g, color.b) + String(repeating: " ", count: cellWidth) + ANSI.reset
                }
                used += cellWidth
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n") + "\n"
    }

    private func clip(_ text: String, width: Int) -> String {
        if text.count <= width { return text }
        return String(text.prefix(max(0, width)))
    }
}

enum TUISignal {
    static var terminal: TerminalRaw?

    static func restoreAndExit() {
        terminal?.restore()
        exit(0)
    }
}

private func tuiSignalHandler(_ signal: Int32) {
    TUISignal.restoreAndExit()
}
