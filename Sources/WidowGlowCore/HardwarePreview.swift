import Foundation

public enum HardwarePreview {
    public static func render(
        effect: HardwareEffect,
        color: RGBColor,
        time: TimeInterval,
        dimmed: Bool
    ) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        switch effect {
        case .off:
            matrix.fill(.black)
        case .static:
            fillPhysical(&matrix, color)
        case .breathing:
            let pulse = 0.28 + 0.72 * (0.5 + 0.5 * sin(time * 2.2))
            fillPhysical(&matrix, color.scaled(by: pulse))
        case .spectrum:
            let hue = (time * 40).truncatingRemainder(dividingBy: 360)
            fillPhysical(&matrix, RGBColor.hsv(h: hue, s: 1, v: 1))
        case .wave:
            for key in USQWERTYLayout.keys {
                let hue = (Double(key.col) * 18 + Double(key.row) * 10 + time * 70)
                    .truncatingRemainder(dividingBy: 360)
                matrix[key.row, key.col] = RGBColor.hsv(h: hue, s: 1, v: 1)
            }
        case .reactive:
            fillPhysical(&matrix, color.scaled(by: 0.35))
            if let space = USQWERTYLayout.key(named: "Space") {
                matrix[space.row, space.col] = color
            }
        case .starlight:
            fillPhysical(&matrix, color.scaled(by: 0.18))
            for (index, key) in USQWERTYLayout.keys.enumerated() {
                let twinkle = sin(time * 3 + Double(index) * 1.7)
                if twinkle > 0.72 {
                    matrix[key.row, key.col] = color
                }
            }
        case .custom:
            fillPhysical(&matrix, color)
        }
        if dimmed {
            for key in USQWERTYLayout.keys {
                matrix[key.row, key.col] = matrix[key.row, key.col].scaled(by: 0.55)
            }
        }
        return matrix
    }

    private static func fillPhysical(_ matrix: inout KeyboardMatrix, _ color: RGBColor) {
        for key in USQWERTYLayout.keys {
            matrix[key.row, key.col] = color
        }
    }
}

public struct VisualKey: Equatable, Sendable {
    public var label: String
    public var shortLabel: String
    public var row: Int?
    public var col: Int?
    public var units: Double
    public var tall: Bool
    public var continuation: Bool
    public var ledRow: Int?
    public var ledCol: Int?

    public init(
        label: String,
        shortLabel: String? = nil,
        row: Int?,
        col: Int?,
        units: Double,
        tall: Bool = false,
        continuation: Bool = false,
        ledRow: Int? = nil,
        ledCol: Int? = nil
    ) {
        self.label = label
        self.shortLabel = shortLabel ?? label
        self.row = row
        self.col = col
        self.units = units
        self.tall = tall
        self.continuation = continuation
        self.ledRow = ledRow ?? row
        self.ledCol = ledCol ?? col
    }

    public static func spacer(_ units: Double) -> VisualKey {
        VisualKey(label: "", row: nil, col: nil, units: units)
    }

    public static func key(_ label: String, short: String? = nil, row: Int, col: Int, units: Double = 1, tall: Bool = false) -> VisualKey {
        VisualKey(label: label, shortLabel: short, row: row, col: col, units: units, tall: tall)
    }

    public static func continuation(of label: String, row: Int, col: Int, ledRow: Int, ledCol: Int, units: Double = 1) -> VisualKey {
        VisualKey(
            label: label,
            shortLabel: "",
            row: row,
            col: col,
            units: units,
            continuation: true,
            ledRow: ledRow,
            ledCol: ledCol
        )
    }
}

public enum KeyboardVisualLayout {
    public static let totalUnits = 23.0
    public static let rowCount = 6
    public static let keyGap = 2.0
    public static let minimumUnit = 14.0
    public static let previewPadding = 8.0

    public static func unitWidth(forContentWidth width: Double) -> Double {
        max(minimumUnit, (width - keyGap * 22) / totalUnits)
    }

    public static func previewHeight(forContentWidth width: Double) -> Double {
        let unit = unitWidth(forContentWidth: width)
        return unit * Double(rowCount) + keyGap * Double(rowCount - 1)
    }

    public static func previewHeight(forOuterWidth width: Double) -> Double {
        previewHeight(forContentWidth: max(0, width - previewPadding * 2)) + previewPadding * 2
    }

    public static let rows: [[VisualKey]] = [
        [
            .key("Esc", row: 0, col: 1),
            .spacer(1),
            .key("F1", row: 0, col: 3), .key("F2", row: 0, col: 4), .key("F3", row: 0, col: 5), .key("F4", row: 0, col: 6),
            .spacer(0.5),
            .key("F5", row: 0, col: 7), .key("F6", row: 0, col: 8), .key("F7", row: 0, col: 9), .key("F8", row: 0, col: 10),
            .spacer(0.5),
            .key("F9", row: 0, col: 11), .key("F10", short: "10", row: 0, col: 12), .key("F11", short: "11", row: 0, col: 13), .key("F12", short: "12", row: 0, col: 14),
            .spacer(0.5),
            .key("PrtSc", short: "Prt", row: 0, col: 15), .key("ScrLk", short: "Scr", row: 0, col: 16), .key("Pause", short: "Pau", row: 0, col: 17),
            .spacer(0.5),
            .key("Prev", short: "Prv", row: 0, col: 18), .key("Play", short: "Ply", row: 0, col: 19), .key("Next", short: "Nxt", row: 0, col: 20), .key("Mute", short: "Mut", row: 0, col: 21)
        ],
        [
            .key("`", row: 1, col: 1), .key("1", row: 1, col: 2), .key("2", row: 1, col: 3), .key("3", row: 1, col: 4),
            .key("4", row: 1, col: 5), .key("5", row: 1, col: 6), .key("6", row: 1, col: 7), .key("7", row: 1, col: 8),
            .key("8", row: 1, col: 9), .key("9", row: 1, col: 10), .key("0", row: 1, col: 11), .key("-", row: 1, col: 12),
            .key("=", row: 1, col: 13), .key("Bksp", short: "Bksp", row: 1, col: 14, units: 2),
            .spacer(0.5),
            .key("Ins", short: "In", row: 1, col: 15), .key("Home", short: "Hm", row: 1, col: 16), .key("PgUp", short: "PU", row: 1, col: 17),
            .spacer(0.5),
            .key("Num", short: "Nm", row: 1, col: 18), .key("Num/", short: "/", row: 1, col: 19), .key("Num*", short: "*", row: 1, col: 20), .key("Num-", short: "-", row: 1, col: 21)
        ],
        [
            .key("Tab", row: 2, col: 1, units: 1.5),
            .key("Q", row: 2, col: 2), .key("W", row: 2, col: 3), .key("E", row: 2, col: 4), .key("R", row: 2, col: 5),
            .key("T", row: 2, col: 6), .key("Y", row: 2, col: 7), .key("U", row: 2, col: 8), .key("I", row: 2, col: 9),
            .key("O", row: 2, col: 10), .key("P", row: 2, col: 11), .key("[", row: 2, col: 12), .key("]", row: 2, col: 13),
            .key("\\", row: 2, col: 14, units: 1.5),
            .spacer(0.5),
            .key("Del", short: "Dl", row: 2, col: 15), .key("End", short: "En", row: 2, col: 16), .key("PgDn", short: "PD", row: 2, col: 17),
            .spacer(0.5),
            .key("Num7", short: "7", row: 2, col: 18), .key("Num8", short: "8", row: 2, col: 19), .key("Num9", short: "9", row: 2, col: 20), .key("Num+", short: "+", row: 2, col: 21, tall: true)
        ],
        [
            .key("Caps", row: 3, col: 1, units: 1.75),
            .key("A", row: 3, col: 2), .key("S", row: 3, col: 3), .key("D", row: 3, col: 4), .key("F", row: 3, col: 5),
            .key("G", row: 3, col: 6), .key("H", row: 3, col: 7), .key("J", row: 3, col: 8), .key("K", row: 3, col: 9),
            .key("L", row: 3, col: 10), .key(";", row: 3, col: 11), .key("'", row: 3, col: 12),
            .key("Enter", short: "Ent", row: 3, col: 14, units: 2.25),
            .spacer(0.5),
            .spacer(3),
            .spacer(0.5),
            .key("Num4", short: "4", row: 3, col: 18), .key("Num5", short: "5", row: 3, col: 19), .key("Num6", short: "6", row: 3, col: 20), .continuation(of: "Num+", row: 3, col: 21, ledRow: 2, ledCol: 21)
        ],
        [
            .key("LShift", short: "Shift", row: 4, col: 1, units: 2.25),
            .key("Z", row: 4, col: 3), .key("X", row: 4, col: 4), .key("C", row: 4, col: 5), .key("V", row: 4, col: 6),
            .key("B", row: 4, col: 7), .key("N", row: 4, col: 8), .key("M", row: 4, col: 9), .key(",", row: 4, col: 10),
            .key(".", row: 4, col: 11), .key("/", row: 4, col: 12),
            .key("RShift", short: "Shift", row: 4, col: 14, units: 2.75),
            .spacer(0.5),
            .spacer(1), .key("Up", row: 4, col: 16), .spacer(1),
            .spacer(0.5),
            .key("Num1", short: "1", row: 4, col: 18), .key("Num2", short: "2", row: 4, col: 19), .key("Num3", short: "3", row: 4, col: 20), .key("NumEnt", short: "En", row: 4, col: 21, tall: true)
        ],
        [
            .key("LCtrl", short: "Ctrl", row: 5, col: 1, units: 1.5),
            .key("LCmd", short: "Cmd", row: 5, col: 2, units: 1.25),
            .key("LAlt", short: "Alt", row: 5, col: 3, units: 1.25),
            .key("Space", row: 5, col: 7, units: 6.25),
            .key("RAlt", short: "Alt", row: 5, col: 11, units: 1.25),
            .key("Fn", row: 5, col: 12),
            .key("Menu", short: "Mn", row: 5, col: 13),
            .key("RCtrl", short: "Ctrl", row: 5, col: 14, units: 1.5),
            .spacer(0.5),
            .key("Left", short: "Lt", row: 5, col: 15), .key("Down", short: "Dn", row: 5, col: 16), .key("Right", short: "Rt", row: 5, col: 17),
            .spacer(0.5),
            .key("Num0", short: "0", row: 5, col: 19, units: 2), .key("Num.", short: ".", row: 5, col: 20), .continuation(of: "NumEnt", row: 5, col: 21, ledRow: 4, ledCol: 21)
        ]
    ]
}
