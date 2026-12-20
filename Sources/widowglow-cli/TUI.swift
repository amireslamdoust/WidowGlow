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

    init(controller: KeyboardController) {
        self.controller = controller
        self.settings = SettingsStore.shared.load()
    }

    func run() {
        guard terminal.isTTY else {
            fputs("widowglow-cli tui requires an interactive terminal.\n", stderr)
            return
        }

        signal(SIGINT) { _ in
            TUISignal.restoreAndExit()
        }
        TUISignal.terminal = terminal

        terminal.enter()
        defer { terminal.restore() }

        _ = controller.refresh()
        applyCurrent()

        while running {
            preview = controller.lastFrame.cells.contains(where: { $0 != .black }) || settings.softwarePatternEnabled
                ? (settings.softwarePatternEnabled ? controller.renderPreview() : controller.lastFrame)
                : controller.lastFrame
            if settings.softwarePatternEnabled {
                preview = controller.lastFrame
            }
            draw()
            if let byte = terminal.readByte() {
                handle(byte)
            }
        }
        controller.stopPattern()
    }

    private func applyCurrent() {
        do {
            try controller.setBrightness(percent: settings.brightnessPercent)
            if settings.softwarePatternEnabled {
                controller.startPattern(settings.pattern)
            } else {
                controller.stopPattern()
                try controller.applyHardwareEffect(settings.hardwareEffect, color: settings.staticColor)
            }
            SettingsStore.shared.save(settings)
        } catch {
            message = error.localizedDescription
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
        case UInt8(ascii: "2"):
            tab = 1
        case UInt8(ascii: "3"):
            tab = 2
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
        case UInt8(ascii: "r"), UInt8(ascii: "R"):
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

    private func handleEscape() {
        guard let first = terminal.readByte() else { return }
        if first == UInt8(ascii: "[") {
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
            message = "Hardware effect: \(settings.hardwareEffect.displayName)"
        case 1:
            settings.pattern.pattern = SoftwarePattern.allCases[selection]
            settings.softwarePatternEnabled = true
            applyCurrent()
            message = "Pattern: \(settings.pattern.pattern.displayName)"
        default:
            let diagnostics: [DiagnosticColor] = [.red, .green, .blue, .white, .off]
            let diagnostic = diagnostics[selection]
            do {
                settings.softwarePatternEnabled = false
                controller.stopPattern()
                try controller.runDiagnostic(diagnostic)
                message = "Diagnostic: \(diagnostic.displayName)"
            } catch {
                message = error.localizedDescription
            }
        }
    }

    private func draw() {
        var out = ANSI.clear
        out += ANSI.fg(0, 220, 255) + "WidowGlow TUI" + ANSI.reset
        out += "  BlackWidow V3  "
        out += controller.isConnected ? ANSI.fg(80, 220, 120) + "connected" : ANSI.fg(240, 160, 40) + "offline"
        out += ANSI.reset + "\n"
        out += tabTitle(0, "Lighting") + "  " + tabTitle(1, "Patterns") + "  " + tabTitle(2, "Diagnostics") + "\n\n"
        out += renderKeyboard(preview)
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

        out += "\n" + message + "\n"
        out += "Tab/←→ panels  ↑↓ select  Enter apply  [ ] brightness  -/= speed  R rainbow  Q quit\n"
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

    private func renderKeyboard(_ matrix: KeyboardMatrix) -> String {
        var lines: [String] = []
        for row in 0..<KeyboardMatrix.rows {
            var line = ""
            for col in 0..<KeyboardMatrix.cols {
                if USQWERTYLayout.key(row: row, col: col) == nil {
                    line += "  "
                } else {
                    let color = matrix[row, col]
                    line += ANSI.bg(color.r, color.g, color.b) + "  " + ANSI.reset
                }
            }
            lines.append(line)
        }
        return lines.joined(separator: "\n") + "\n"
    }
}

enum TUISignal {
    static var terminal: TerminalRaw?

    static func restoreAndExit() {
        terminal?.restore()
        exit(0)
    }
}
