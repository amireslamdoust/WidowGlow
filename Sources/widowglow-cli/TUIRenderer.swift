import Foundation
import WidowGlowCore

public struct TUISnapshot: Equatable {
    public var width: Int
    public var height: Int
    public var connected: Bool
    public var brightness: Int
    public var tab: Int
    public var selection: Int
    public var settings: LightingSettings
    public var preview: KeyboardMatrix
    public var message: String
    public var sessionOff: Bool

    public init(
        width: Int,
        height: Int,
        connected: Bool,
        brightness: Int,
        tab: Int,
        selection: Int,
        settings: LightingSettings,
        preview: KeyboardMatrix,
        message: String,
        sessionOff: Bool = false
    ) {
        self.width = width
        self.height = height
        self.connected = connected
        self.brightness = brightness
        self.tab = tab
        self.selection = selection
        self.settings = settings
        self.preview = preview
        self.message = message
        self.sessionOff = sessionOff
    }
}

public enum TUIRenderer {
    public static func lines(for snapshot: TUISnapshot) -> [String] {
        let width = max(20, snapshot.width)
        let height = max(8, snapshot.height)
        var lines: [String] = []
        lines.append(contentsOf: headerLines(snapshot: snapshot, width: width))
        if height >= 16 {
            lines.append(contentsOf: previewLines(
                snapshot: snapshot,
                width: width,
                compact: width < 100,
                tall: height >= 32
            ))
        }
        let remaining = max(3, height - lines.count - 1)
        lines.append(contentsOf: panelLines(snapshot: snapshot, width: width, remaining: remaining))
        while lines.count < height - 1 {
            lines.append(String(repeating: " ", count: width))
        }
        if lines.count > height - 1 {
            lines = Array(lines.prefix(height - 1))
        }
        lines.append(clipVisible(footer(width: width), width: width))
        return lines.map { clipVisible($0, width: width) }
    }

    public static func frame(for snapshot: TUISnapshot, previous: [String]?) -> String {
        let lines = lines(for: snapshot)
        var output = ""
        for (index, line) in lines.enumerated() {
            if let previous, index < previous.count, previous[index] == line {
                continue
            }
            output += ANSI.move(index + 1, 1) + ANSI.clearLine + line
        }
        return output
    }

    public static func visibleWidth(_ text: String) -> Int {
        visibleCount(text)
    }

    private static func headerLines(snapshot: TUISnapshot, width: Int) -> [String] {
        let title = ANSI.bold + ANSI.white + "WidowGlow" + ANSI.reset + ANSI.muted + "  BlackWidow V3" + ANSI.reset
        let badge: String
        if snapshot.connected {
            badge = ANSI.emerald + (snapshot.width >= 70 ? "Connected  \(snapshot.brightness)%" : "On") + ANSI.reset
        } else {
            badge = ANSI.amber + (snapshot.width >= 70 ? "Disconnected" : "Offln") + ANSI.reset
        }
        let titleLine = padBetween(left: title, right: badge, width: width)
        return [
            clipVisible(titleLine, width: width),
            clipVisible(tabPills(tab: snapshot.tab), width: width)
        ]
    }

    private static func tabPills(tab: Int) -> String {
        let names = ["1 Lighting", "2 Patterns", "3 Diagnostics"]
        return names.enumerated().map { index, name in
            if index == tab {
                return ANSI.cyan + ANSI.bold + "[\(name)]" + ANSI.reset
            }
            return ANSI.muted + " \(name) " + ANSI.reset
        }.joined(separator: " ")
    }

    private static func previewLines(snapshot: TUISnapshot, width: Int, compact: Bool, tall: Bool) -> [String] {
        var lines = [clipVisible(ANSI.muted + "Keyboard" + ANSI.reset, width: width)]
        let rows = keyboardRows(
            preview: snapshot.preview,
            width: width,
            compact: compact,
            tall: tall,
            sessionOff: snapshot.sessionOff
        )
        lines.append(contentsOf: rows)
        return lines
    }

    private static func keyboardRows(preview: KeyboardMatrix, width: Int, compact: Bool, tall: Bool, sessionOff: Bool) -> [String] {
        let layout: [[(label: String, short: String, row: Int, col: Int, units: Int)]] = [
            [("Esc", "Es", 0, 1, 1), ("F1", "F1", 0, 3, 1), ("F2", "F2", 0, 4, 1), ("F3", "F3", 0, 5, 1), ("F4", "F4", 0, 6, 1), ("F5", "F5", 0, 7, 1), ("F6", "F6", 0, 8, 1), ("F7", "F7", 0, 9, 1), ("F8", "F8", 0, 10, 1), ("F9", "F9", 0, 11, 1), ("F10", "10", 0, 12, 1), ("F11", "11", 0, 13, 1), ("F12", "12", 0, 14, 1), ("Prt", "Pr", 0, 15, 1), ("Scr", "Sc", 0, 16, 1), ("Pse", "Pa", 0, 17, 1)],
            [("`", "`", 1, 1, 1), ("1", "1", 1, 2, 1), ("2", "2", 1, 3, 1), ("3", "3", 1, 4, 1), ("4", "4", 1, 5, 1), ("5", "5", 1, 6, 1), ("6", "6", 1, 7, 1), ("7", "7", 1, 8, 1), ("8", "8", 1, 9, 1), ("9", "9", 1, 10, 1), ("0", "0", 1, 11, 1), ("-", "-", 1, 12, 1), ("=", "=", 1, 13, 1), ("Bksp", "Bk", 1, 14, 2), ("Ins", "In", 1, 15, 1), ("Home", "Hm", 1, 16, 1), ("PgUp", "PU", 1, 17, 1)],
            [("Tab", "Tb", 2, 1, 2), ("Q", "Q", 2, 2, 1), ("W", "W", 2, 3, 1), ("E", "E", 2, 4, 1), ("R", "R", 2, 5, 1), ("T", "T", 2, 6, 1), ("Y", "Y", 2, 7, 1), ("U", "U", 2, 8, 1), ("I", "I", 2, 9, 1), ("O", "O", 2, 10, 1), ("P", "P", 2, 11, 1), ("[", "[", 2, 12, 1), ("]", "]", 2, 13, 1), ("\\", "\\", 2, 14, 1), ("Del", "Dl", 2, 15, 1), ("End", "En", 2, 16, 1), ("PgDn", "PD", 2, 17, 1)],
            [("Caps", "Cp", 3, 1, 2), ("A", "A", 3, 2, 1), ("S", "S", 3, 3, 1), ("D", "D", 3, 4, 1), ("F", "F", 3, 5, 1), ("G", "G", 3, 6, 1), ("H", "H", 3, 7, 1), ("J", "J", 3, 8, 1), ("K", "K", 3, 9, 1), ("L", "L", 3, 10, 1), (";", ";", 3, 11, 1), ("'", "'", 3, 12, 1), ("Enter", "En", 3, 14, 2)],
            [("Shift", "Sh", 4, 1, 2), ("Z", "Z", 4, 3, 1), ("X", "X", 4, 4, 1), ("C", "C", 4, 5, 1), ("V", "V", 4, 6, 1), ("B", "B", 4, 7, 1), ("N", "N", 4, 8, 1), ("M", "M", 4, 9, 1), (",", ",", 4, 10, 1), (".", ".", 4, 11, 1), ("/", "/", 4, 12, 1), ("Shift", "Sh", 4, 14, 2), ("Up", "Up", 4, 16, 1)],
            [("Ctrl", "Ct", 5, 1, 1), ("Opt", "Op", 5, 2, 1), ("Cmd", "Cm", 5, 3, 1), ("Space", "Space", 5, 7, 6), ("Cmd", "Cm", 5, 11, 1), ("Fn", "Fn", 5, 12, 1), ("Left", "Lt", 5, 15, 1), ("Down", "Dn", 5, 16, 1), ("Right", "Rt", 5, 17, 1)]
        ]
        let numpad: [[(label: String, short: String, row: Int, col: Int, units: Int)]] = [
            [("Nm", "Nm", 1, 18, 1), ("N/", "N/", 1, 19, 1), ("N*", "N*", 1, 20, 1), ("N-", "N-", 1, 21, 1)],
            [("N7", "N7", 2, 18, 1), ("N8", "N8", 2, 19, 1), ("N9", "N9", 2, 20, 1), ("N+", "N+", 2, 21, 1)],
            [("N4", "N4", 3, 18, 1), ("N5", "N5", 3, 19, 1), ("N6", "N6", 3, 20, 1), ("N+", "N+", 3, 21, 1)],
            [("N1", "N1", 4, 18, 1), ("N2", "N2", 4, 19, 1), ("N3", "N3", 4, 20, 1), ("Nt", "Nt", 4, 21, 1)],
            [("N0", "N0", 5, 18, 2), ("N.", "N.", 5, 20, 1), ("Nt", "Nt", 5, 21, 1)]
        ]

        let unit = compact ? 2 : 3
        let showNumpad = width >= 118
        var lines: [String] = []
        for (index, row) in layout.enumerated() {
            var keys = row
            if showNumpad && index > 0 && index - 1 < numpad.count {
                keys += numpad[index - 1]
            }
            let labelLine = renderKeyRow(keys, preview: preview, unit: unit, compact: compact, sessionOff: sessionOff, width: width)
            if tall {
                lines.append(renderKeyEdge(keys, preview: preview, unit: unit, sessionOff: sessionOff, width: width, top: true))
            }
            lines.append(labelLine)
            if tall {
                lines.append(renderKeyEdge(keys, preview: preview, unit: unit, sessionOff: sessionOff, width: width, top: false))
            }
        }
        return lines
    }

    private static func renderKeyRow(
        _ keys: [(label: String, short: String, row: Int, col: Int, units: Int)],
        preview: KeyboardMatrix,
        unit: Int,
        compact: Bool,
        sessionOff: Bool,
        width: Int
    ) -> String {
        var line = ""
        for key in keys {
            let color = sessionOff ? RGBColor.black : preview[key.row, key.col]
            let cellWidth = max(unit, key.units * unit)
            let label = compact ? key.short : key.label
            let padded = padCenter(fitted(label, width: cellWidth), width: cellWidth)
            let fg = contrastingForeground(color)
            line += ANSI.bg(color.r, color.g, color.b) + fg + padded + ANSI.reset + " "
        }
        return clipVisible(line, width: width)
    }

    private static func renderKeyEdge(
        _ keys: [(label: String, short: String, row: Int, col: Int, units: Int)],
        preview: KeyboardMatrix,
        unit: Int,
        sessionOff: Bool,
        width: Int,
        top: Bool
    ) -> String {
        var line = ""
        for key in keys {
            let color = sessionOff ? RGBColor.black : preview[key.row, key.col]
            let cellWidth = max(unit, key.units * unit)
            let edge = (top ? "┌" : "└") + String(repeating: top ? "─" : "─", count: max(0, cellWidth - 2)) + (top ? "┐" : "┘")
            line += ANSI.fg(color.r, color.g, color.b) + fitted(edge, width: cellWidth) + ANSI.reset + " "
        }
        return clipVisible(line, width: width)
    }

    private static func panelLines(snapshot: TUISnapshot, width: Int, remaining: Int) -> [String] {
        let items = panelItems(snapshot: snapshot)
        var lines: [String] = []
        let titleWidth = min(22, max(12, width / 4))
        let visible = max(1, remaining - 3)
        let start = max(0, min(snapshot.selection - visible + 1, max(0, items.count - visible)))
        let end = min(items.count, start + visible)
        for index in start..<end {
            let item = items[index]
            let pointer = index == snapshot.selection ? ">" : " "
            let mark = item.active ? "*" : " "
            let title = padRight(item.title, width: titleWidth)
            let row = "\(pointer)\(mark) \(title)  \(item.detail)"
            let styled = index == snapshot.selection ? ANSI.bold + ANSI.white + row + ANSI.reset : row
            lines.append(clipVisible(styled, width: width))
        }
        lines.append(clipVisible(controls(snapshot: snapshot), width: width))
        lines.append(clipVisible(ANSI.muted + snapshot.message + ANSI.reset, width: width))
        return lines
    }

    private struct PanelItem {
        var title: String
        var detail: String
        var active: Bool
    }

    private static func panelItems(snapshot: TUISnapshot) -> [PanelItem] {
        switch snapshot.tab {
        case 0:
            return HardwareEffect.allCases.filter { $0 != .custom }.map { effect in
                PanelItem(
                    title: effect.displayName,
                    detail: hardwareDetail(effect),
                    active: (!snapshot.settings.softwarePatternEnabled && snapshot.settings.hardwareEffect == effect)
                        || (effect == .off && snapshot.sessionOff)
                )
            }
        case 1:
            return SoftwarePattern.allCases.map { pattern in
                PanelItem(
                    title: pattern.displayName,
                    detail: pattern.isReactive ? "Reactive software pattern" : "Animated software pattern",
                    active: snapshot.settings.softwarePatternEnabled && snapshot.settings.pattern.pattern == pattern
                )
            }
        default:
            return [
                PanelItem(title: "Full Red", detail: "Board diagnostic  #FF0000", active: false),
                PanelItem(title: "Full Green", detail: "Board diagnostic  #00FF00", active: false),
                PanelItem(title: "Full Blue", detail: "Board diagnostic  #0000FF", active: false),
                PanelItem(title: "Full White", detail: "Board diagnostic  #FFFFFF", active: false),
                PanelItem(title: "Off", detail: "Turn every LED off", active: false)
            ]
        }
    }

    private static func hardwareDetail(_ effect: HardwareEffect) -> String {
        switch effect {
        case .off: return "Hardware LEDs off for this session"
        case .static: return "Solid colour from the base swatch"
        case .breathing: return "Hardware breathing effect"
        case .spectrum: return "Hardware spectrum cycle"
        case .wave: return "Original hardware rainbow wave"
        case .reactive: return "Hardware reactive lighting"
        case .starlight: return "Hardware starlight effect"
        case .custom: return "Custom frame"
        }
    }

    private static func controls(snapshot: TUISnapshot) -> String {
        "Brightness \(snapshot.brightness)%   Speed \(String(format: "%.2f", snapshot.settings.pattern.speed))   Base \(snapshot.settings.pattern.baseColor.hexString)   Accent \(snapshot.settings.pattern.accentColor.hexString)"
    }

    private static func footer(width: Int) -> String {
        if width >= 130 {
            return "Arrows move  Enter apply  Tab/1-3 tabs  [ ] brightness  -/+ speed  b/a colours  r rainbow  c reconnect  q quit"
        }
        if width >= 90 {
            return "Arrows  Enter  Tab  [ ] bright  -/+ speed  c reconnect  q quit"
        }
        return "Enter  Tab  c reconnect  q quit"
    }

    private static func fitted(_ text: String, width: Int) -> String {
        if text.count <= width { return text }
        return String(text.prefix(width))
    }

    private static func padCenter(_ text: String, width: Int) -> String {
        let clipped = fitted(text, width: width)
        let pad = max(0, width - clipped.count)
        let left = pad / 2
        return String(repeating: " ", count: left) + clipped + String(repeating: " ", count: pad - left)
    }

    private static func padRight(_ text: String, width: Int) -> String {
        if text.count >= width { return String(text.prefix(width)) }
        return text + String(repeating: " ", count: width - text.count)
    }

    private static func contrastingForeground(_ color: RGBColor) -> String {
        let luma = Int(color.r) * 3 + Int(color.g) * 4 + Int(color.b)
        return luma > 420 ? ANSI.fg(12, 12, 16) : ANSI.white
    }

    private static func padBetween(left: String, right: String, width: Int) -> String {
        let gap = max(1, width - visibleCount(left) - visibleCount(right))
        return left + String(repeating: " ", count: gap) + right
    }

    static func clipVisible(_ text: String, width: Int) -> String {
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
        if visible < width {
            result += String(repeating: " ", count: width - visible)
        }
        if text.contains("\u{001B}") {
            result += ANSI.reset
        }
        return result
    }

    private static func visibleCount(_ text: String) -> Int {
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
