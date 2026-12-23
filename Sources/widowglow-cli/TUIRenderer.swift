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
            if height >= 28 {
                lines.append(blank(width))
            }
            lines.append(sectionTitle("Keyboard", width: width))
            lines.append(contentsOf: keyboardRows(snapshot: snapshot, width: width))
        }
        if height >= 28 {
            lines.append(blank(width))
        }
        let remaining = max(4, height - lines.count - 2)
        lines.append(contentsOf: bodyLines(snapshot: snapshot, width: width, remaining: remaining))
        while lines.count < height - 2 {
            lines.append(blank(width))
        }
        if lines.count > height - 2 {
            lines = Array(lines.prefix(height - 2))
        }
        lines.append(statusLine(snapshot: snapshot, width: width))
        lines.append(footer(width: width))
        return lines.map { paint($0, width: width) }
    }

    public static func frame(for snapshot: TUISnapshot, previous: [String]?) -> String {
        let lines = lines(for: snapshot)
        var output = Theme.base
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
        let title = Theme.title + "WidowGlow" + Theme.muted + "  BlackWidow V3"
        let badge = snapshot.connected
            ? Theme.good + (width >= 70 ? "Connected" : "On")
            : Theme.warn + (width >= 70 ? "Disconnected" : "No keyboard")
        let now = Theme.label + "Now playing: " + Theme.title + nowPlaying(snapshot)
        return [
            padBetween(left: title, right: badge, width: width),
            now,
            tabPills(tab: snapshot.tab)
        ]
    }

    private static func nowPlaying(_ snapshot: TUISnapshot) -> String {
        if snapshot.sessionOff || (!snapshot.settings.softwarePatternEnabled && snapshot.settings.hardwareEffect == .off) {
            return "Off"
        }
        if snapshot.settings.softwarePatternEnabled {
            return snapshot.settings.pattern.pattern.displayName
        }
        return snapshot.settings.hardwareEffect.displayName
    }

    private static func tabPills(tab: Int) -> String {
        let names = ["1 Lighting", "2 Patterns", "3 Diagnostics"]
        return names.enumerated().map { index, name in
            index == tab ? Theme.tabOn + " \(name) " : Theme.muted + " \(name) "
        }.joined(separator: " ")
    }

    private static func keyboardRows(snapshot: TUISnapshot, width: Int) -> [String] {
        let compact = width < 110
        return KeyboardVisualLayout.rows.map { row in
            renderKeyRow(row, preview: snapshot.preview, compact: compact, sessionOff: snapshot.sessionOff, width: width)
        }
    }

    private static func renderKeyRow(
        _ keys: [VisualKey],
        preview: KeyboardMatrix,
        compact: Bool,
        sessionOff: Bool,
        width: Int
    ) -> String {
        let usable = max(20, width)
        var line = Theme.base
        var cursor = 0.0
        var written = 0
        for key in keys {
            let start = Int((cursor / KeyboardVisualLayout.totalUnits * Double(usable)).rounded())
            cursor += key.units
            let end = Int((cursor / KeyboardVisualLayout.totalUnits * Double(usable)).rounded())
            if start > written {
                line += String(repeating: " ", count: start - written)
                written = start
            }
            let cellWidth = max(1, end - start - (key.row == nil ? 0 : 1))
            if let row = key.ledRow ?? key.row, let col = key.ledCol ?? key.col {
                let color = sessionOff ? RGBColor.black : preview[row, col]
                let preferred: String
                if key.continuation {
                    preferred = ""
                } else {
                    preferred = (compact || cellWidth < key.label.count) ? key.shortLabel : key.label
                }
                let label = preferred.count <= cellWidth ? preferred : String(preferred.prefix(cellWidth))
                let padded = padCenter(label, width: cellWidth)
                line += ANSI.bg(color.r, color.g, color.b) + contrastingForeground(color) + padded + Theme.base
                written += cellWidth
                if written < end {
                    line += " "
                    written += 1
                }
            } else {
                let gap = max(0, end - written)
                line += String(repeating: " ", count: gap)
                written += gap
            }
        }
        return line
    }

    private static func bodyLines(snapshot: TUISnapshot, width: Int, remaining: Int) -> [String] {
        let wide = width >= 120
        let listWidth = wide ? width - 47 : width
        let settingsWidth = wide ? 44 : width
        let settings = settingsLines(snapshot: snapshot, width: settingsWidth, compact: !wide && snapshot.height <= 24)
        let listBudget = wide ? remaining : max(3, remaining - settings.count - 1)
        let list = listLines(snapshot: snapshot, width: listWidth, remaining: listBudget)
        if wide {
            let count = max(list.count, settings.count)
            var lines: [String] = []
            for index in 0..<count {
                let leftSource = index < list.count ? list[index] : ""
                let left = padRightVisible(clipVisible(leftSource, width: listWidth), width: listWidth)
                let right = index < settings.count ? settings[index] : ""
                lines.append(left + Theme.muted + " │ " + Theme.base + right)
            }
            return Array(lines.prefix(remaining))
        }
        var lines = Array(list.prefix(listBudget))
        lines.append(blank(width))
        lines.append(contentsOf: settings)
        return Array(lines.prefix(remaining))
    }

    private struct ListRow {
        var heading: String?
        var title: String
        var detail: String
        var active: Bool
        var selectableIndex: Int?
    }

    private static func listLines(snapshot: TUISnapshot, width: Int, remaining: Int) -> [String] {
        let rows = listRows(snapshot: snapshot)
        let title = snapshot.tab == 0 ? "Hardware effects" : (snapshot.tab == 1 ? "Patterns" : "Diagnostics")
        var lines = [sectionTitle(title, width: width)]
        let budget = max(1, remaining - 1)
        let selectedRow = rows.firstIndex { $0.selectableIndex == snapshot.selection } ?? 0
        let activeRow = rows.firstIndex { $0.active }
        var start = max(0, min(selectedRow - budget + 1, max(0, rows.count - budget)))
        if let activeRow {
            if activeRow < start { start = activeRow }
            if activeRow >= start + budget { start = max(0, activeRow - budget + 1) }
        }
        let end = min(rows.count, start + budget)
        if rows.count > budget {
            lines[0] = sectionTitle("\(title)  \(start + 1)-\(end) of \(rows.count)", width: width)
        }
        for row in rows[start..<end] {
            if let heading = row.heading {
                lines.append(Theme.heading + heading)
                continue
            }
            let selected = row.selectableIndex == snapshot.selection
            let marker = row.active ? "ON" : "  "
            let text: String
            if width >= 72 {
                let titleWidth = 22
                let detailWidth = max(0, width - 3 - titleWidth - 2)
                let detail = fitDescription(row.detail, width: detailWidth)
                text = "\(marker) \(padRight(row.title, width: titleWidth))  \(detail)"
            } else {
                text = "\(marker) \(row.title)"
            }
            if selected {
                lines.append(Theme.cursor + padRightVisible(text, width: width))
            } else if row.active {
                lines.append(Theme.on + padRightVisible(text, width: width))
            } else {
                lines.append(Theme.body + text)
            }
        }
        return lines
    }

    private static func listRows(snapshot: TUISnapshot) -> [ListRow] {
        switch snapshot.tab {
        case 0:
            return HardwareEffect.allCases.filter { $0 != .custom }.enumerated().map { index, effect in
                ListRow(
                    heading: nil,
                    title: effect.displayName,
                    detail: effect.summary,
                    active: (!snapshot.settings.softwarePatternEnabled && snapshot.settings.hardwareEffect == effect)
                        || (effect == .off && snapshot.sessionOff),
                    selectableIndex: index
                )
            }
        case 1:
            var rows: [ListRow] = [
                ListRow(heading: "When you press a key", title: "", detail: "", active: false, selectableIndex: nil)
            ]
            var index = 0
            for pattern in SoftwarePattern.allCases where pattern.isReactive {
                rows.append(patternRow(pattern, index: index, snapshot: snapshot))
                index += 1
            }
            rows.append(ListRow(heading: "Runs by itself", title: "", detail: "", active: false, selectableIndex: nil))
            for pattern in SoftwarePattern.allCases where !pattern.isReactive {
                rows.append(patternRow(pattern, index: index, snapshot: snapshot))
                index += 1
            }
            return rows
        default:
            let labels: [(String, String)] = [
                ("Full Red", "Every key pure red to spot weak LEDs."),
                ("Full Green", "Every key pure green to spot weak LEDs."),
                ("Full Blue", "Every key pure blue to spot weak LEDs."),
                ("Full White", "Every key white to spot weak LEDs."),
                ("Off", "Turns every LED off for this check.")
            ]
            return labels.enumerated().map { index, item in
                ListRow(heading: nil, title: item.0, detail: item.1, active: false, selectableIndex: index)
            }
        }
    }

    private static func patternRow(_ pattern: SoftwarePattern, index: Int, snapshot: TUISnapshot) -> ListRow {
        ListRow(
            heading: nil,
            title: pattern.displayName,
            detail: pattern.summary,
            active: snapshot.settings.softwarePatternEnabled && snapshot.settings.pattern.pattern == pattern,
            selectableIndex: index
        )
    }

    public static func patternSelectionOrder() -> [SoftwarePattern] {
        SoftwarePattern.allCases.filter(\.isReactive) + SoftwarePattern.allCases.filter { !$0.isReactive }
    }

    private static func settingsLines(snapshot: TUISnapshot, width: Int, compact: Bool) -> [String] {
        let barWidth = compact ? 6 : max(6, min(10, width - 28))
        let base = snapshot.settings.pattern.baseColor
        let accent = snapshot.settings.pattern.accentColor
        let staticColor = snapshot.settings.staticColor
        let rainbow = snapshot.settings.pattern.rainbow ? "on" : "off"
        let lighting = snapshot.tab == 0
        if compact {
            let colourLine = lighting
                ? Theme.body + "Static " + swatch(staticColor) + " \(staticColor.hexString)   key b   Rainbow \(rainbow)   key r"
                : Theme.body + "Base " + swatch(base) + " \(base.hexString)   key b   Accent " + swatch(accent) + " \(accent.hexString)   key a   Rainbow \(rainbow)   key r"
            return [
                Theme.body + "Brightness " + bar(Double(snapshot.brightness) / 100.0, width: barWidth) + " \(snapshot.brightness)%   keys [ ]   Speed " + bar(snapshot.settings.pattern.speed, width: 4) + String(format: " %.2f   keys - +", snapshot.settings.pattern.speed),
                colourLine
            ]
        }
        if lighting {
            return [
                sectionTitle("Settings", width: width),
                Theme.body + "Brightness " + bar(Double(snapshot.brightness) / 100.0, width: barWidth) + " \(snapshot.brightness)%   keys [ ]",
                Theme.body + "Speed      " + bar(snapshot.settings.pattern.speed, width: barWidth) + String(format: " %.2f   keys - +", snapshot.settings.pattern.speed),
                Theme.body + "Static " + swatch(staticColor) + " \(staticColor.hexString)   key b",
                Theme.body + "Rainbow \(rainbow)   key r"
            ]
        }
        return [
            sectionTitle("Settings", width: width),
            Theme.body + "Brightness " + bar(Double(snapshot.brightness) / 100.0, width: barWidth) + " \(snapshot.brightness)%   keys [ ]",
            Theme.body + "Speed      " + bar(snapshot.settings.pattern.speed, width: barWidth) + String(format: " %.2f   keys - +", snapshot.settings.pattern.speed),
            Theme.body + "Base   " + swatch(base) + " \(base.hexString)   key b",
            Theme.body + "Accent " + swatch(accent) + " \(accent.hexString)   key a",
            Theme.body + "Rainbow \(rainbow)   key r"
        ]
    }

    public static func fitDescription(_ text: String, width: Int) -> String {
        if width <= 0 { return "" }
        if text.count <= width { return text }
        if width == 1 { return "…" }
        let limit = width - 1
        let prefix = String(text.prefix(limit))
        if let space = prefix.lastIndex(of: " ") {
            let word = String(prefix[..<space]).trimmingCharacters(in: .whitespaces)
            if !word.isEmpty { return word + "…" }
        }
        return prefix + "…"
    }

    private static func statusLine(snapshot: TUISnapshot, width: Int) -> String {
        let text = snapshot.message.isEmpty
            ? (snapshot.connected ? "Keyboard connected." : "No keyboard attached. The preview still shows the selected lighting.")
            : snapshot.message
        return Theme.muted + text
    }

    private static func footer(width: Int) -> String {
        if width >= 140 {
            return Theme.help + "Arrows move   Enter apply   Tab or 1-3 tabs   [ ] brightness   - + speed   b static or base   a accent   r rainbow   c reconnect   q quit"
        }
        if width >= 100 {
            return Theme.help + "Arrows  Enter  Tab  [ ] bright  -+ speed  b colour  a accent  c reconnect  q quit"
        }
        if width >= 72 {
            return Theme.help + "Enter apply  Tab tabs  b colour  [ ] bright  c reconnect  q quit"
        }
        return Theme.help + "Enter  Tab  b colour  q quit"
    }

    private static func sectionTitle(_ text: String, width: Int) -> String {
        Theme.heading + text
    }

    private static func blank(_ width: Int) -> String {
        Theme.base + String(repeating: " ", count: width)
    }

    private static func bar(_ value: Double, width: Int) -> String {
        let filled = Int((max(0, min(1, value)) * Double(width)).rounded())
        return Theme.bar + String(repeating: "█", count: filled) + Theme.barEmpty + String(repeating: "░", count: max(0, width - filled)) + Theme.body
    }

    private static func swatch(_ color: RGBColor) -> String {
        ANSI.bg(color.r, color.g, color.b) + "  " + Theme.base
    }

    private static func padCenter(_ text: String, width: Int) -> String {
        let clipped = text.count <= width ? text : String(text.prefix(width))
        let pad = max(0, width - clipped.count)
        let left = pad / 2
        return String(repeating: " ", count: left) + clipped + String(repeating: " ", count: pad - left)
    }

    private static func padRight(_ text: String, width: Int) -> String {
        if text.count >= width { return String(text.prefix(width)) }
        return text + String(repeating: " ", count: width - text.count)
    }

    private static func padRightVisible(_ text: String, width: Int) -> String {
        let visible = visibleCount(text)
        if visible >= width { return text }
        return text + String(repeating: " ", count: width - visible)
    }

    private static func contrastingForeground(_ color: RGBColor) -> String {
        let luma = Int(color.r) * 3 + Int(color.g) * 4 + Int(color.b)
        return luma > 420 ? ANSI.fg(12, 12, 16) : ANSI.fg(245, 247, 250)
    }

    private static func padBetween(left: String, right: String, width: Int) -> String {
        let gap = max(1, width - visibleCount(left) - visibleCount(right))
        return left + String(repeating: " ", count: gap) + right
    }

    private static func paint(_ text: String, width: Int) -> String {
        Theme.base + clipVisible(text, width: width) + Theme.base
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
                } else if index < text.endIndex && text[index] == "]" {
                    while index < text.endIndex {
                        let ch = text[index]
                        index = text.index(after: index)
                        if ch == "\u{0007}" { break }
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

private enum Theme {
    static let base = ANSI.bg(16, 18, 22) + ANSI.fg(230, 233, 238)
    static let title = ANSI.bg(16, 18, 22) + ANSI.fg(245, 247, 250) + ANSI.bold
    static let body = ANSI.bg(16, 18, 22) + ANSI.fg(220, 224, 230)
    static let muted = ANSI.bg(16, 18, 22) + ANSI.fg(156, 164, 176)
    static let heading = ANSI.bg(16, 18, 22) + ANSI.fg(120, 196, 214) + ANSI.bold
    static let good = ANSI.bg(16, 18, 22) + ANSI.fg(92, 214, 146)
    static let warn = ANSI.bg(16, 18, 22) + ANSI.fg(240, 186, 74)
    static let tabOn = ANSI.bg(36, 78, 112) + ANSI.fg(245, 247, 250) + ANSI.bold
    static let cursor = ANSI.bg(42, 74, 112) + ANSI.fg(255, 255, 255) + ANSI.bold
    static let on = ANSI.bg(22, 48, 36) + ANSI.fg(120, 230, 160)
    static let label = ANSI.bg(16, 18, 22) + ANSI.fg(156, 164, 176)
    static let help = ANSI.bg(24, 28, 34) + ANSI.fg(196, 202, 212)
    static let bar = ANSI.fg(94, 196, 220)
    static let barEmpty = ANSI.fg(70, 78, 90)
}
