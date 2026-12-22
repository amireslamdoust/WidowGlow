import Foundation

public enum ProcessGuard {
    public static let instanceNames = ["WidowGlow", "widowglow-cli", "WidowGlowApp"]

    public static func otherInstanceRunning(excluding pid: pid_t = getpid()) -> Bool {
        let task = Process()
        task.executableURL = URL(fileURLWithPath: "/bin/ps")
        task.arguments = ["-axo", "pid=,comm="]
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = FileHandle.nullDevice
        do {
            try task.run()
            task.waitUntilExit()
        } catch {
            return false
        }
        let data = pipe.fileHandleForReading.readDataToEndOfFile()
        guard let text = String(data: data, encoding: .utf8) else { return false }
        for line in text.split(separator: "\n") {
            let parts = line.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard parts.count == 2, let other = Int32(parts[0]), other != pid else { continue }
            let name = URL(fileURLWithPath: String(parts[1])).lastPathComponent
            if instanceNames.contains(name) {
                return true
            }
        }
        return false
    }

    public static func watchdogURL() -> URL? {
        let executable = URL(fileURLWithPath: CommandLine.arguments[0]).resolvingSymlinksInPath()
        let directory = executable.deletingLastPathComponent()
        let candidates = [
            directory.appendingPathComponent("widowglow-watchdog"),
            directory.deletingLastPathComponent().appendingPathComponent("MacOS/widowglow-watchdog"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent(".build/debug/widowglow-watchdog"),
            URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
                .appendingPathComponent(".build/release/widowglow-watchdog")
        ]
        return candidates.first { FileManager.default.isExecutableFile(atPath: $0.path) }
    }

    @discardableResult
    public static func startWatchdog() -> Process? {
        guard let url = watchdogURL() else { return nil }
        let process = Process()
        process.executableURL = url
        process.arguments = ["--pid", String(getpid())]
        process.standardOutput = FileHandle.nullDevice
        process.standardError = FileHandle.nullDevice
        do {
            try process.run()
            return process
        } catch {
            return nil
        }
    }
}
