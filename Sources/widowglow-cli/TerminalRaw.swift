import Darwin
import Foundation

final class TerminalRaw {
    private var original = termios()
    private var active = false
    private let fd: Int32 = STDIN_FILENO

    var isTTY: Bool {
        isatty(fd) == 1 && isatty(STDOUT_FILENO) == 1
    }

    func enter() {
        guard isTTY, !active else { return }
        tcgetattr(fd, &original)
        var raw = original
        cfmakeraw(&raw)
        raw.c_cc.16 = 0 // VMIN
        raw.c_cc.17 = 1 // VTIME 0.1s
        tcsetattr(fd, TCSAFLUSH, &raw)
        fputs("\u{001B}[?1049h\u{001B}[?25l", stdout)
        fflush(stdout)
        active = true
    }

    func restore() {
        guard active else { return }
        tcsetattr(fd, TCSAFLUSH, &original)
        fputs("\u{001B}[0m\u{001B}[?25h\u{001B}[?1049l", stdout)
        fflush(stdout)
        active = false
    }

    func readByte() -> UInt8? {
        var byte: UInt8 = 0
        let n = read(fd, &byte, 1)
        if n == 1 { return byte }
        return nil
    }
}

enum ANSI {
    static func move(_ row: Int, _ col: Int) -> String { "\u{001B}[\(row);\(col)H" }
    static let clear = "\u{001B}[2J\u{001B}[H"
    static let reset = "\u{001B}[0m"
    static func fg(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> String { "\u{001B}[38;2;\(r);\(g);\(b)m" }
    static func bg(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> String { "\u{001B}[48;2;\(r);\(g);\(b)m" }
}
