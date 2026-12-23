import Darwin
import Foundation

final class TerminalRaw {
    private var original = termios()
    private var active = false
    private let fd: Int32 = STDIN_FILENO

    var isTTY: Bool {
        isatty(STDIN_FILENO) != 0 && isatty(STDOUT_FILENO) != 0
    }

    func enter() {
        guard isTTY, !active else { return }
        tcgetattr(fd, &original)
        var raw = original
        cfmakeraw(&raw)
        raw.c_lflag &= ~tcflag_t(ICANON | ECHO)
        raw.c_cc.16 = 0 // VMIN
        raw.c_cc.17 = 1 // VTIME: 100 ms
        tcsetattr(fd, TCSAFLUSH, &raw)
        writeAll("\u{001B}[?1049h\u{001B}[?25l\u{001B}]10;#E6E9EE\u{0007}\u{001B}]11;#101216\u{0007}\u{001B}[48;2;16;18;22m\u{001B}[38;2;230;233;238m\u{001B}[2J\u{001B}[H\u{001B}[?7l")
        active = true
    }

    func restore() {
        guard active else { return }
        tcsetattr(fd, TCSAFLUSH, &original)
        writeAll("\u{001B}[0m\u{001B}]110\u{0007}\u{001B}]111\u{0007}\u{001B}[?7h\u{001B}[?1049l\u{001B}[?25h")
        active = false
    }

    func readByte() -> UInt8? {
        var byte: UInt8 = 0
        let n = read(fd, &byte, 1)
        if n == 1 { return byte }
        return nil
    }

    func terminalSize() -> (cols: Int, rows: Int) {
        var size = winsize()
        if ioctl(STDOUT_FILENO, TIOCGWINSZ, &size) == 0, size.ws_col > 0, size.ws_row > 0 {
            return (Int(size.ws_col), Int(size.ws_row))
        }
        return (80, 24)
    }

    func writeAll(_ text: String) {
        let data = Array(text.utf8)
        data.withUnsafeBytes { buffer in
            guard let base = buffer.baseAddress else { return }
            var written = 0
            while written < data.count {
                let n = Darwin.write(STDOUT_FILENO, base.advanced(by: written), data.count - written)
                if n <= 0 { break }
                written += n
            }
        }
    }
}

enum ANSI {
    static func move(_ row: Int, _ col: Int) -> String { "\u{001B}[\(row);\(col)H" }
    static let clearLine = "\u{001B}[2K"
    static let reset = "\u{001B}[0m"
    static let bold = "\u{001B}[1m"
    static func fg(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> String { "\u{001B}[38;2;\(r);\(g);\(b)m" }
    static func bg(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> String { "\u{001B}[48;2;\(r);\(g);\(b)m" }

    static let slate = fg(90, 100, 115)
    static let white = fg(236, 240, 245)
    static let muted = fg(140, 148, 160)
    static let cyan = fg(94, 196, 220)
    static let coral = fg(251, 146, 120)
    static let emerald = fg(52, 211, 153)
    static let amber = fg(251, 191, 36)
    static let violet = fg(167, 139, 250)
}
