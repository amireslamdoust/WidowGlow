import Darwin
import XCTest
@testable import WidowGlowCore
@testable import widowglow_cli

final class TUIAndLifecycleTests: XCTestCase {
    func testTUIFramesNeverExceedTerminalSize() {
        let sizes = [(80, 24), (120, 35), (200, 50), (60, 16)]
        var preview = KeyboardMatrix()
        preview.fill(.blue)
        for (width, height) in sizes {
            for tab in 0..<3 {
                let snapshot = TUISnapshot(
                    width: width,
                    height: height,
                    connected: false,
                    brightness: 100,
                    tab: tab,
                    selection: 4,
                    settings: LightingSettings(),
                    preview: preview,
                    message: "Disconnected. Press c to reconnect."
                )
                let lines = TUIRenderer.lines(for: snapshot)
                XCTAssertEqual(lines.count, height, "\(width)x\(height) tab \(tab)")
                for line in lines {
                    XCTAssertLessThanOrEqual(TUIRenderer.visibleWidth(line), width, line)
                    XCTAssertFalse(line.contains("\n"))
                }
                XCTAssertTrue(lines[0].contains("WidowGlow") || TUIRenderer.visibleWidth(lines[0]) <= width)
                XCTAssertTrue(lines.last?.contains("quit") == true || width < 40)
                XCTAssertTrue(lines.contains(where: { $0.contains("Now playing:") }))
            }
        }
    }

    func testDefaultTUISelectionIsWaveNotOff() {
        let effects = HardwareEffect.allCases.filter { $0 != .custom }
        XCTAssertEqual(effects.first, .off)
        XCTAssertEqual(LightingSettings().hardwareEffect, .wave)
        XCTAssertNotEqual(LightingSettings().hardwareEffect, .off)
        XCTAssertEqual(effects.firstIndex(of: .wave), 4)
    }

    func testSignalAndCrashLeaveWaveAsLastReport() throws {
        try assertWaveAfterStopping(signal: SIGTERM)
        try assertWaveAfterStopping(signal: SIGHUP)
        try assertWaveAfterStopping(signal: SIGKILL)
        try assertWaveAfterCrash()
    }

    private func assertWaveAfterStopping(signal: Int32) throws {
        let log = NSTemporaryDirectory() + "widowglow-\(signal)-\(UUID().uuidString).log"
        let process = try launchPattern(log: log)
        Thread.sleep(forTimeInterval: 0.8)
        kill(process.processIdentifier, signal)
        process.waitUntilExit()
        Thread.sleep(forTimeInterval: 1.2)
        let last = try lastEffect(from: log)
        XCTAssertEqual(last, 0x04, "signal \(signal) last effect \(String(describing: last))")
    }

    private func assertWaveAfterCrash() throws {
        let log = NSTemporaryDirectory() + "widowglow-crash-\(UUID().uuidString).log"
        let process = Process()
        process.executableURL = cliURL()
        process.arguments = ["pattern", "reactiveBurst"]
        process.environment = fakeEnvironment(log: log).merging(["WIDOWGLOW_CRASH_AFTER_START": "1"]) { _, new in new }
        try process.run()
        process.waitUntilExit()
        Thread.sleep(forTimeInterval: 1.2)
        let last = try lastEffect(from: log)
        XCTAssertEqual(last, 0x04)
    }

    private func launchPattern(log: String) throws -> Process {
        let process = Process()
        process.executableURL = cliURL()
        process.arguments = ["pattern", "reactiveBurst"]
        process.environment = fakeEnvironment(log: log)
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        try process.run()
        return process
    }

    private func fakeEnvironment(log: String) -> [String: String] {
        var env = ProcessInfo.processInfo.environment
        env["WIDOWGLOW_FAKE_DEVICE"] = "1"
        env["WIDOWGLOW_REPORT_LOG"] = log
        return env
    }

    private func cliURL() -> URL {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let candidates = [
            root.appendingPathComponent(".build/debug/widowglow-cli"),
            root.appendingPathComponent(".build/arm64-apple-macosx/debug/widowglow-cli")
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) } ?? candidates[0]
    }

    private func lastEffect(from log: String) throws -> UInt8? {
        let text = try String(contentsOfFile: log, encoding: .utf8)
        let lines = text.split(separator: "\n").map(String.init)
        for line in lines.reversed() {
            guard line.count >= 20 else { continue }
            let bytes = stride(from: 0, to: line.count, by: 2).compactMap { index -> UInt8? in
                let start = line.index(line.startIndex, offsetBy: index)
                let end = line.index(start, offsetBy: 2)
                return UInt8(line[start..<end], radix: 16)
            }
            if bytes.count == 90, bytes[6] == 0x0F, bytes[7] == 0x02 {
                return bytes[10]
            }
        }
        return nil
    }
}
