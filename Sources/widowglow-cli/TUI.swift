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
    private let palette: [RGBColor] = [
        .red, .green, .blue, .cyan, .magenta, .yellow, .white, .orange,
        RGBColor(r: 255, g: 64, b: 160), RGBColor(r: 80, g: 160, b: 255)
    ]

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
        if settings.softwarePatternEnabled {
            controller.startPattern(settings.pattern)
        }

        while running {
            updatePreview()
            draw()
            if let byte = terminal.readByte() {
                handle(byte)
            }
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
            var idle = KeyboardMatrix()
            idle.fillPhysicalKeys(settings.softwarePatternEnabled ? settings.pattern.baseColor : settings.staticColor)
            preview = idle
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
                message = "Disconnected · press c to reconnect"
            }
        } catch {
            if settings.softwarePatternEnabled {
                controller.startPattern(settings.pattern)
            }
            message = showErrors ? error.localizedDescription : "Disconnected · press c to reconnect"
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
        if controller.refresh() {
            applyCurrent()
            message = "Connected to BlackWidow V3"
        } else {
            message = "Disconnected · press c to reconnect"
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
                message = "Hardware effect · \(settings.hardwareEffect.displayName)"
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
                message = "Diagnostic · \(diagnostic.displayName)"
            } catch {
                preview = LEDDiagnostics.fullBoard(diagnostic)
                message = controller.isConnected ? error.localizedDescription : "Disconnected · press c to reconnect"
            }
        }
    }

    private func draw() {
        let size = terminal.terminalSize()
        let width = max(40, size.cols)
        let height = max(16, size.rows)
        var lines: [String] = []

        lines.append(contentsOf: headerLines(width: width))
        lines.append(contentsOf: previewLines(width: width))
        lines.append(contentsOf: panelLines(width: width, remaining: max(6, height - lines.count - 1)))
        while lines.count < height - 1 {
            lines.append("")
        }
        if lines.count > height - 1 {
            lines = Array(lines.prefix(height - 1))
        }
        lines.append(footerLine(width: width))

        var frame = ""
        for (index, line) in lines.enumerated() {
            frame += ANSI.move(index + 1, 1) + ANSI.clearLine + clipVisible(line, width: width)
        }
        terminal.writeAll(frame)
    }

    private func headerLines(width: Int) -> [String] {
        let inner = width - 2
        let title = ANSI.bold + ANSI.white + "◆ WidowGlow" + ANSI.reset + ANSI.muted + "  BlackWidow V3" + ANSI.reset
        let badge: String
        if controller.isConnected {
            badge = ANSI.emerald + "● Connected · \(settings.brightnessPercent)%" + ANSI.reset
        } else {
            badge = ANSI.amber + "○ Disconnected" + ANSI.reset
        }
        let titleLine = padBetween(left: " " + title, right: badge + " ", width: inner)
        let tabs = tabPills()
        return [
            boxTop(width: width, title: nil),
            boxRow(titleLine, width: width),
            boxRow(" " + tabs, width: width),
            boxBottom(width: width)
        ]
    }

    private func tabPills() -> String {
        let names = ["1 Lighting", "2 Patterns", "3 Diagnostics"]
        return names.enumerated().map { index, name in
            if index == tab {
                return ANSI.bg(36, 48, 64) + ANSI.cyan + ANSI.bold + " \(name) " + ANSI.reset
            }
            return ANSI.muted + " \(name) " + ANSI.reset
        }.joined(separator: ANSI.slate + "·" + ANSI.reset)
    }

    private func previewLines(width: Int) -> [String] {
        var lines = [boxTop(width: width, title: "Live Keyboard Preview")]
        let inner = width - 4
        let useGap = inner >= 66
        let cell = useGap ? 2 : 1
        let gap = useGap ? 1 : 0
        let keyboardWidth = KeyboardMatrix.cols * cell + (KeyboardMatrix.cols - 1) * gap
        let leftPad = max(0, (inner - keyboardWidth) / 2)

        for row in 0..<KeyboardMatrix.rows {
            var content = String(repeating: " ", count: leftPad)
            for col in 0..<KeyboardMatrix.cols {
                if col > 0 && gap > 0 {
                    content += " "
                }
                if USQWERTYLayout.key(row: row, col: col) == nil {
                    content += String(repeating: " ", count: cell)
                } else {
                    let color = preview[row, col]
                    let glyph = cell == 2 ? "██" : "█"
                    content += ANSI.fg(color.r, color.g, color.b) + glyph + ANSI.reset
                }
            }
            lines.append(boxRow(" " + content, width: width))
        }
        lines.append(boxBottom(width: width))
        return lines
    }

    private func panelLines(width: Int, remaining: Int) -> [String] {
        let titles = ["Lighting", "Patterns", "Diagnostics"]
        var lines = [boxTop(width: width, title: titles[tab])]
        let items = panelItems()
        let reserved = 5
        let visible = max(1, remaining - reserved - 2)
        let start = max(0, min(selection - visible + 1, max(0, items.count - visible)))
        let end = min(items.count, start + visible)

        for index in start..<end {
            let item = items[index]
            let pointer = index == selection ? ANSI.cyan + "❯" + ANSI.reset : " "
            let active = item.active ? ANSI.emerald + " ●" + ANSI.reset : "  "
            let label = index == selection
                ? ANSI.bold + ANSI.white + item.title + ANSI.reset
                : ANSI.white + item.title + ANSI.reset
            let detail = ANSI.muted + "  " + item.detail + ANSI.reset
            lines.append(boxRow(" \(pointer) \(label)\(active)\(detail)", width: width))
        }

        lines.append(boxRow(" " + controlsLine(), width: width))
        lines.append(boxRow(" " + swatchLine(), width: width))
        lines.append(boxRow(" " + ANSI.muted + message + ANSI.reset, width: width))
        lines.append(boxBottom(width: width))
        return lines
    }

    private struct PanelItem {
        var title: String
        var detail: String
        var active: Bool
    }

    private func panelItems() -> [PanelItem] {
        switch tab {
        case 0:
            return HardwareEffect.allCases.filter { $0 != .custom }.map { effect in
                PanelItem(
                    title: effect.displayName,
                    detail: hardwareDetail(effect),
                    active: !settings.softwarePatternEnabled && settings.hardwareEffect == effect
                )
            }
        case 1:
            return SoftwarePattern.allCases.map { pattern in
                PanelItem(
                    title: pattern.displayName,
                    detail: pattern.isReactive ? "Reactive software pattern" : "Animated software pattern",
                    active: settings.softwarePatternEnabled && settings.pattern.pattern == pattern
                )
            }
        default:
            let labels: [(String, String, DiagnosticColor)] = [
                ("Full Red", "Board diagnostic · #FF0000", .red),
                ("Full Green", "Board diagnostic · #00FF00", .green),
                ("Full Blue", "Board diagnostic · #0000FF", .blue),
                ("Full White", "Board diagnostic · #FFFFFF", .white),
                ("Off", "Turn every LED off", .off)
            ]
            return labels.map { PanelItem(title: $0.0, detail: $0.1, active: false) }
        }
    }

    private func hardwareDetail(_ effect: HardwareEffect) -> String {
        switch effect {
        case .off: return "Hardware LEDs off"
        case .static: return "Solid colour from the base swatch"
        case .breathing: return "Hardware breathing effect"
        case .spectrum: return "Hardware spectrum cycle"
        case .wave: return "Hardware wave effect"
        case .reactive: return "Hardware reactive lighting"
        case .starlight: return "Hardware starlight effect"
        case .custom: return "Custom frame"
        }
    }

    private func controlsLine() -> String {
        let brightness = bar(value: Double(settings.brightnessPercent) / 100.0, width: 10)
        let speed = bar(value: settings.pattern.speed, width: 10)
        return ANSI.muted + "Brightness " + ANSI.reset + brightness
            + ANSI.white + " \(settings.brightnessPercent)%" + ANSI.reset
            + ANSI.muted + "   Speed " + ANSI.reset + speed
            + ANSI.white + String(format: " %.2f", settings.pattern.speed) + ANSI.reset
    }

    private func swatchLine() -> String {
        let base = settings.pattern.baseColor
        let accent = settings.pattern.accentColor
        return ANSI.fg(base.r, base.g, base.b) + "██" + ANSI.reset
            + ANSI.muted + " Base \(base.hexString)" + ANSI.reset
            + ANSI.muted + "  ·  " + ANSI.reset
            + ANSI.fg(accent.r, accent.g, accent.b) + "██" + ANSI.reset
            + ANSI.muted + " Accent \(accent.hexString)" + ANSI.reset
            + ANSI.muted + "  ·  Rainbow: " + ANSI.reset
            + (settings.pattern.rainbow ? ANSI.coral + "On" : ANSI.muted + "Off")
            + ANSI.reset
    }

    private func bar(value: Double, width: Int) -> String {
        let filled = Int((max(0, min(1, value)) * Double(width)).rounded())
        let empty = max(0, width - filled)
        return ANSI.cyan + String(repeating: "█", count: filled) + ANSI.reset
            + ANSI.slate + String(repeating: "░", count: empty) + ANSI.reset
    }

    private func footerLine(width: Int) -> String {
        let text: String
        if width >= 120 {
            text = "↑↓ navigate · Enter apply · Tab/1-3 tabs · [ ] brightness · -/+ speed · b/a colors · r rainbow · c reconnect · q quit"
        } else if width >= 100 {
            text = "↑↓ · Enter · Tab/1-3 · [ ] bright · -/+ speed · b/a · r rainbow · c reconnect · q quit"
        } else {
            text = "↑↓ · Enter · Tab · [ ] · -/+ · b/a · r rainbow · c reconnect · q"
        }
        return ANSI.muted + clipVisible(text, width: width) + ANSI.reset
    }

    private func boxTop(width: Int, title: String?) -> String {
        let inner = max(0, width - 2)
        if let title {
            let label = "─ \(title) "
            let remain = max(0, inner - visibleCount(label))
            return ANSI.slate + "╭" + label + String(repeating: "─", count: remain) + "╮" + ANSI.reset
        }
        return ANSI.slate + "╭" + String(repeating: "─", count: inner) + "╮" + ANSI.reset
    }

    private func boxBottom(width: Int) -> String {
        ANSI.slate + "╰" + String(repeating: "─", count: max(0, width - 2)) + "╯" + ANSI.reset
    }

    private func boxRow(_ content: String, width: Int) -> String {
        let inner = max(0, width - 2)
        let clipped = clipVisible(content, width: inner)
        let pad = max(0, inner - visibleCount(clipped))
        return ANSI.slate + "│" + ANSI.reset + clipped + String(repeating: " ", count: pad) + ANSI.slate + "│" + ANSI.reset
    }

    private func padBetween(left: String, right: String, width: Int) -> String {
        let gap = max(1, width - visibleCount(left) - visibleCount(right))
        return left + String(repeating: " ", count: gap) + right
    }

    private func clipVisible(_ text: String, width: Int) -> String {
        var visible = 0
        var result = ""
        var index = text.startIndex
        while index < text.endIndex {
            if text[index] == "\u{001B}" {
                let start = index
                index = text.index(after: index)
                if index < text.endIndex && text[index] == "[" {
                    index = text.index(after: index)
                    while index < text.endIndex {
                        let ch = text[index]
                        index = text.index(after: index)
                        if ch.isLetter { break }
                    }
                }
                result += text[start..<index]
                continue
            }
            if visible >= width { break }
            result.append(text[index])
            visible += 1
            index = text.index(after: index)
        }
        if text.contains("\u{001B}") {
            result += ANSI.reset
        }
        return result
    }

    private func visibleCount(_ text: String) -> Int {
        var visible = 0
        var index = text.startIndex
        while index < text.endIndex {
            if text[index] == "\u{001B}" {
                index = text.index(after: index)
                if index < text.endIndex && text[index] == "[" {
                    index = text.index(after: index)
                    while index < text.endIndex {
                        let ch = text[index]
                        index = text.index(after: index)
                        if ch.isLetter { break }
                    }
                }
                continue
            }
            visible += 1
            index = text.index(after: index)
        }
        return visible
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
