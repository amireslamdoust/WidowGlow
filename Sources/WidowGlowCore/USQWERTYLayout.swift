import Foundation

public struct KeyCap: Equatable, Hashable, Sendable {
    public let row: Int
    public let col: Int
    public let keyCode: UInt16?
    public let label: String
    public let aliases: [String]

    public init(row: Int, col: Int, keyCode: UInt16?, label: String, aliases: [String] = []) {
        self.row = row
        self.col = col
        self.keyCode = keyCode
        self.label = label
        self.aliases = aliases
    }

    public var frameIndex: Int {
        row * KeyboardMatrix.cols + col
    }
}

public enum USQWERTYLayout {
    /// Hardware-validated 6×22 map for the BlackWidow V3 family (US-QWERTY full size).
    /// Escape sits at (0, 0); F1–F12 occupy columns 2...13; media keys occupy row 0 columns 18...21.
    public static let keys: [KeyCap] = [
        KeyCap(row: 0, col: 0, keyCode: 0x35, label: "Esc", aliases: ["escape", "esc"]),
        KeyCap(row: 0, col: 2, keyCode: 0x7A, label: "F1", aliases: ["f1"]),
        KeyCap(row: 0, col: 3, keyCode: 0x78, label: "F2", aliases: ["f2"]),
        KeyCap(row: 0, col: 4, keyCode: 0x63, label: "F3", aliases: ["f3"]),
        KeyCap(row: 0, col: 5, keyCode: 0x76, label: "F4", aliases: ["f4"]),
        KeyCap(row: 0, col: 6, keyCode: 0x60, label: "F5", aliases: ["f5"]),
        KeyCap(row: 0, col: 7, keyCode: 0x61, label: "F6", aliases: ["f6"]),
        KeyCap(row: 0, col: 8, keyCode: 0x62, label: "F7", aliases: ["f7"]),
        KeyCap(row: 0, col: 9, keyCode: 0x64, label: "F8", aliases: ["f8"]),
        KeyCap(row: 0, col: 10, keyCode: 0x65, label: "F9", aliases: ["f9"]),
        KeyCap(row: 0, col: 11, keyCode: 0x6D, label: "F10", aliases: ["f10"]),
        KeyCap(row: 0, col: 12, keyCode: 0x67, label: "F11", aliases: ["f11"]),
        KeyCap(row: 0, col: 13, keyCode: 0x6F, label: "F12", aliases: ["f12"]),
        KeyCap(row: 0, col: 14, keyCode: 0x69, label: "PrtSc", aliases: ["print", "printscreen", "prtsc", "f13"]),
        KeyCap(row: 0, col: 15, keyCode: 0x6B, label: "ScrLk", aliases: ["scroll", "scrolllock", "scrlk", "f14"]),
        KeyCap(row: 0, col: 16, keyCode: 0x71, label: "Pause", aliases: ["pause", "break", "f15"]),
        KeyCap(row: 0, col: 18, keyCode: nil, label: "Prev", aliases: ["media-prev", "previous"]),
        KeyCap(row: 0, col: 19, keyCode: nil, label: "Play", aliases: ["media-play", "play"]),
        KeyCap(row: 0, col: 20, keyCode: nil, label: "Next", aliases: ["media-next", "next"]),
        KeyCap(row: 0, col: 21, keyCode: 0x4A, label: "Mute", aliases: ["media-mute", "mute"]),

        KeyCap(row: 1, col: 0, keyCode: 0x32, label: "`", aliases: ["grave", "tilde", "backtick"]),
        KeyCap(row: 1, col: 1, keyCode: 0x12, label: "1", aliases: ["1"]),
        KeyCap(row: 1, col: 2, keyCode: 0x13, label: "2", aliases: ["2"]),
        KeyCap(row: 1, col: 3, keyCode: 0x14, label: "3", aliases: ["3"]),
        KeyCap(row: 1, col: 4, keyCode: 0x15, label: "4", aliases: ["4"]),
        KeyCap(row: 1, col: 5, keyCode: 0x17, label: "5", aliases: ["5"]),
        KeyCap(row: 1, col: 6, keyCode: 0x16, label: "6", aliases: ["6"]),
        KeyCap(row: 1, col: 7, keyCode: 0x1A, label: "7", aliases: ["7"]),
        KeyCap(row: 1, col: 8, keyCode: 0x1C, label: "8", aliases: ["8"]),
        KeyCap(row: 1, col: 9, keyCode: 0x19, label: "9", aliases: ["9"]),
        KeyCap(row: 1, col: 10, keyCode: 0x1D, label: "0", aliases: ["0"]),
        KeyCap(row: 1, col: 11, keyCode: 0x1B, label: "-", aliases: ["minus", "hyphen"]),
        KeyCap(row: 1, col: 12, keyCode: 0x18, label: "=", aliases: ["equal", "equals"]),
        KeyCap(row: 1, col: 13, keyCode: 0x33, label: "Bksp", aliases: ["backspace", "bksp"]),
        KeyCap(row: 1, col: 14, keyCode: 0x72, label: "Ins", aliases: ["insert", "ins", "help"]),
        KeyCap(row: 1, col: 15, keyCode: 0x73, label: "Home", aliases: ["home"]),
        KeyCap(row: 1, col: 16, keyCode: 0x74, label: "PgUp", aliases: ["pageup", "pgup"]),
        KeyCap(row: 1, col: 17, keyCode: 0x47, label: "Num", aliases: ["numlock", "num", "clear"]),
        KeyCap(row: 1, col: 18, keyCode: 0x4B, label: "Num/", aliases: ["kp/", "numslash", "np/"]),
        KeyCap(row: 1, col: 19, keyCode: 0x43, label: "Num*", aliases: ["kp*", "numstar", "np*"]),
        KeyCap(row: 1, col: 20, keyCode: 0x4E, label: "Num-", aliases: ["kp-", "numminus", "np-"]),

        KeyCap(row: 2, col: 0, keyCode: 0x30, label: "Tab", aliases: ["tab"]),
        KeyCap(row: 2, col: 1, keyCode: 0x0C, label: "Q", aliases: ["q"]),
        KeyCap(row: 2, col: 2, keyCode: 0x0D, label: "W", aliases: ["w"]),
        KeyCap(row: 2, col: 3, keyCode: 0x0E, label: "E", aliases: ["e"]),
        KeyCap(row: 2, col: 4, keyCode: 0x0F, label: "R", aliases: ["r"]),
        KeyCap(row: 2, col: 5, keyCode: 0x11, label: "T", aliases: ["t"]),
        KeyCap(row: 2, col: 6, keyCode: 0x10, label: "Y", aliases: ["y"]),
        KeyCap(row: 2, col: 7, keyCode: 0x20, label: "U", aliases: ["u"]),
        KeyCap(row: 2, col: 8, keyCode: 0x22, label: "I", aliases: ["i"]),
        KeyCap(row: 2, col: 9, keyCode: 0x1F, label: "O", aliases: ["o"]),
        KeyCap(row: 2, col: 10, keyCode: 0x23, label: "P", aliases: ["p"]),
        KeyCap(row: 2, col: 11, keyCode: 0x21, label: "[", aliases: ["lbracket", "["]),
        KeyCap(row: 2, col: 12, keyCode: 0x1E, label: "]", aliases: ["rbracket", "]"]),
        KeyCap(row: 2, col: 13, keyCode: 0x2A, label: "\\", aliases: ["backslash", "\\"]),
        KeyCap(row: 2, col: 14, keyCode: 0x75, label: "Del", aliases: ["delete", "del", "forwarddelete"]),
        KeyCap(row: 2, col: 15, keyCode: 0x77, label: "End", aliases: ["end"]),
        KeyCap(row: 2, col: 16, keyCode: 0x79, label: "PgDn", aliases: ["pagedown", "pgdn"]),
        KeyCap(row: 2, col: 17, keyCode: 0x59, label: "Num7", aliases: ["kp7", "num7", "np7"]),
        KeyCap(row: 2, col: 18, keyCode: 0x5B, label: "Num8", aliases: ["kp8", "num8", "np8"]),
        KeyCap(row: 2, col: 19, keyCode: 0x5C, label: "Num9", aliases: ["kp9", "num9", "np9"]),
        KeyCap(row: 2, col: 20, keyCode: 0x45, label: "Num+", aliases: ["kp+", "numplus", "np+"]),

        KeyCap(row: 3, col: 0, keyCode: 0x39, label: "Caps", aliases: ["caps", "capslock"]),
        KeyCap(row: 3, col: 1, keyCode: 0x00, label: "A", aliases: ["a"]),
        KeyCap(row: 3, col: 2, keyCode: 0x01, label: "S", aliases: ["s"]),
        KeyCap(row: 3, col: 3, keyCode: 0x02, label: "D", aliases: ["d"]),
        KeyCap(row: 3, col: 4, keyCode: 0x03, label: "F", aliases: ["f"]),
        KeyCap(row: 3, col: 5, keyCode: 0x05, label: "G", aliases: ["g"]),
        KeyCap(row: 3, col: 6, keyCode: 0x04, label: "H", aliases: ["h"]),
        KeyCap(row: 3, col: 7, keyCode: 0x26, label: "J", aliases: ["j"]),
        KeyCap(row: 3, col: 8, keyCode: 0x28, label: "K", aliases: ["k"]),
        KeyCap(row: 3, col: 9, keyCode: 0x25, label: "L", aliases: ["l"]),
        KeyCap(row: 3, col: 10, keyCode: 0x29, label: ";", aliases: ["semicolon", ";"]),
        KeyCap(row: 3, col: 11, keyCode: 0x27, label: "'", aliases: ["quote", "apostrophe", "'"]),
        KeyCap(row: 3, col: 13, keyCode: 0x24, label: "Enter", aliases: ["enter", "return"]),
        KeyCap(row: 3, col: 14, keyCode: nil, label: "Logo", aliases: ["logo"]),
        KeyCap(row: 3, col: 17, keyCode: 0x56, label: "Num4", aliases: ["kp4", "num4", "np4"]),
        KeyCap(row: 3, col: 18, keyCode: 0x57, label: "Num5", aliases: ["kp5", "num5", "np5"]),
        KeyCap(row: 3, col: 19, keyCode: 0x58, label: "Num6", aliases: ["kp6", "num6", "np6"]),

        KeyCap(row: 4, col: 0, keyCode: 0x38, label: "LShift", aliases: ["lshift", "shift", "leftshift"]),
        KeyCap(row: 4, col: 2, keyCode: 0x06, label: "Z", aliases: ["z"]),
        KeyCap(row: 4, col: 3, keyCode: 0x07, label: "X", aliases: ["x"]),
        KeyCap(row: 4, col: 4, keyCode: 0x08, label: "C", aliases: ["c"]),
        KeyCap(row: 4, col: 5, keyCode: 0x09, label: "V", aliases: ["v"]),
        KeyCap(row: 4, col: 6, keyCode: 0x0B, label: "B", aliases: ["b"]),
        KeyCap(row: 4, col: 7, keyCode: 0x2D, label: "N", aliases: ["n"]),
        KeyCap(row: 4, col: 8, keyCode: 0x2E, label: "M", aliases: ["m"]),
        KeyCap(row: 4, col: 9, keyCode: 0x2B, label: ",", aliases: ["comma", ","]),
        KeyCap(row: 4, col: 10, keyCode: 0x2F, label: ".", aliases: ["period", "."]),
        KeyCap(row: 4, col: 11, keyCode: 0x2C, label: "/", aliases: ["slash", "/"]),
        KeyCap(row: 4, col: 13, keyCode: 0x3C, label: "RShift", aliases: ["rshift", "rightshift"]),
        KeyCap(row: 4, col: 15, keyCode: 0x7E, label: "Up", aliases: ["up", "uparrow"]),
        KeyCap(row: 4, col: 17, keyCode: 0x53, label: "Num1", aliases: ["kp1", "num1", "np1"]),
        KeyCap(row: 4, col: 18, keyCode: 0x54, label: "Num2", aliases: ["kp2", "num2", "np2"]),
        KeyCap(row: 4, col: 19, keyCode: 0x55, label: "Num3", aliases: ["kp3", "num3", "np3"]),
        KeyCap(row: 4, col: 20, keyCode: 0x4C, label: "NumEnt", aliases: ["kpenter", "numenter", "npenter"]),

        KeyCap(row: 5, col: 0, keyCode: 0x3B, label: "LCtrl", aliases: ["lctrl", "ctrl", "leftcontrol", "control"]),
        KeyCap(row: 5, col: 1, keyCode: 0x37, label: "LCmd", aliases: ["lcmd", "cmd", "win", "leftwindows", "command"]),
        KeyCap(row: 5, col: 2, keyCode: 0x3A, label: "LAlt", aliases: ["lalt", "alt", "option", "leftoption"]),
        KeyCap(row: 5, col: 6, keyCode: 0x31, label: "Space", aliases: ["space", "spacebar"]),
        KeyCap(row: 5, col: 10, keyCode: 0x3D, label: "RAlt", aliases: ["ralt", "rightalt", "rightoption"]),
        KeyCap(row: 5, col: 11, keyCode: 0x3F, label: "Fn", aliases: ["fn", "function"]),
        KeyCap(row: 5, col: 12, keyCode: 0x6E, label: "Menu", aliases: ["menu", "apps", "application"]),
        KeyCap(row: 5, col: 13, keyCode: 0x3E, label: "RCtrl", aliases: ["rctrl", "rightcontrol"]),
        KeyCap(row: 5, col: 14, keyCode: 0x7B, label: "Left", aliases: ["left", "leftarrow"]),
        KeyCap(row: 5, col: 15, keyCode: 0x7D, label: "Down", aliases: ["down", "downarrow"]),
        KeyCap(row: 5, col: 16, keyCode: 0x7C, label: "Right", aliases: ["right", "rightarrow"]),
        KeyCap(row: 5, col: 18, keyCode: 0x52, label: "Num0", aliases: ["kp0", "num0", "np0"]),
        KeyCap(row: 5, col: 19, keyCode: 0x41, label: "Num.", aliases: ["kp.", "numdot", "np."])
    ]

    public static let keyGrid: [[KeyCap?]] = {
        var grid = Array(
            repeating: Array<KeyCap?>(repeating: nil, count: KeyboardMatrix.cols),
            count: KeyboardMatrix.rows
        )
        for key in keys {
            grid[key.row][key.col] = key
        }
        return grid
    }()

    private static let byKeyCode: [UInt16: KeyCap] = {
        var map: [UInt16: KeyCap] = [:]
        for key in keys {
            if let code = key.keyCode {
                map[code] = key
            }
        }
        return map
    }()

    private static let byName: [String: KeyCap] = {
        var map: [String: KeyCap] = [:]
        for key in keys {
            map[normalize(key.label)] = key
            for alias in key.aliases {
                map[normalize(alias)] = key
            }
        }
        return map
    }()

    public static func key(row: Int, col: Int) -> KeyCap? {
        guard KeyboardMatrix.isValid(row: row, col: col) else { return nil }
        return keyGrid[row][col]
    }

    public static func key(forKeyCode keyCode: UInt16) -> KeyCap? {
        byKeyCode[keyCode]
    }

    public static func key(named name: String) -> KeyCap? {
        if name.contains(",") {
            let parts = name.split(separator: ",")
            if parts.count == 2, let row = Int(parts[0]), let col = Int(parts[1]) {
                return key(row: row, col: col)
            }
        }
        return byName[normalize(name)]
    }

    public static func normalize(_ value: String) -> String {
        value.lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
    }
}
