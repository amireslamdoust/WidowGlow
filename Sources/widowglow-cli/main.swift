import Darwin
import Foundation
import WidowGlowCore

struct CLI {
    let controller = KeyboardController()
    private var watchdog: Process?

    func run(arguments: [String]) {
        var args = arguments
        if !args.isEmpty {
            args.removeFirst()
        }

        if args.isEmpty {
            if isatty(STDIN_FILENO) != 0 && isatty(STDOUT_FILENO) != 0 {
                WidowGlowTUI(controller: controller).run()
            } else {
                print(helpText)
            }
            return
        }

        do {
            try dispatch(args)
        } catch {
            fputs("error: \(error.localizedDescription)\n", stderr)
            exit(1)
        }
    }

    private func dispatch(_ args: [String]) throws {
        switch args[0] {
        case "help", "-h", "--help":
            print(helpText)
        case "status":
            _ = controller.refresh()
            print(controller.statusSummary())
            if controller.isConnected {
                print(controller.probeSummary())
            }
            print("Input Monitoring: \(controller.inputMonitoringGranted ? "granted" : "not granted")")
        case "brightness":
            guard args.count >= 2, let value = Int(args[1]) else {
                throw WidowGlowError.invalidArgument("Usage: widowglow-cli brightness <0-100>")
            }
            try controller.setBrightness(percent: value)
            print("Brightness set to \(min(100, max(0, value)))%")
        case "effect":
            try runEffect(Array(args.dropFirst()))
        case "pattern":
            try runPattern(Array(args.dropFirst()))
        case "key":
            try runKey(Array(args.dropFirst()))
        case "diag":
            try runDiag(Array(args.dropFirst()))
        case "tui":
            WidowGlowTUI(controller: controller).run()
        default:
            throw WidowGlowError.invalidArgument("Unknown command '\(args[0])'. Use widowglow-cli help.")
        }
    }

    private func runEffect(_ args: [String]) throws {
        guard let name = args.first, let effect = parseEffect(name) else {
            throw WidowGlowError.invalidArgument("Usage: widowglow-cli effect <off|static|breathing|spectrum|wave|reactive|starlight> [--color RRGGBB]")
        }
        let color = try parseColor(flag: "--color", in: args) ?? .red
        try controller.applyHardwareEffect(effect, color: color)
        print("Applied hardware effect \(effect.displayName)")
    }

    private func runPattern(_ args: [String]) throws {
        guard let name = args.first, let pattern = parsePattern(name) else {
            throw WidowGlowError.invalidArgument("Usage: widowglow-cli pattern <name> [--base RRGGBB] [--accent RRGGBB] [--rainbow] [--speed 0-1] [--fps N]")
        }
        var config = PatternConfiguration(pattern: pattern)
        if let base = try parseColor(flag: "--base", in: args) { config.baseColor = base }
        if let accent = try parseColor(flag: "--accent", in: args) { config.accentColor = accent }
        if args.contains("--rainbow") { config.rainbow = true }
        if let speed = parseDouble(flag: "--speed", in: args) { config.speed = speed }
        if let fps = parseInt(flag: "--fps", in: args) { config.fpsCap = fps }
        try controller.setBrightness(percent: 100)
        controller.startPattern(config)
        _ = ProcessGuard.startWatchdog()
        print("Running pattern \(pattern.displayName). Press Ctrl+C to stop.")
        if controller.keyListenerActive {
            print("Key listener: active")
        } else {
            print("Input Monitoring not granted")
        }
        signal(SIGINT, SIG_IGN)
        signal(SIGTERM, SIG_IGN)
        signal(SIGHUP, SIG_IGN)
        let interrupt = DispatchSource.makeSignalSource(signal: SIGINT, queue: .main)
        let terminate = DispatchSource.makeSignalSource(signal: SIGTERM, queue: .main)
        let hangup = DispatchSource.makeSignalSource(signal: SIGHUP, queue: .main)
        let stop = { [controller] in
            controller.prepareForQuit()
            exit(0)
        }
        interrupt.setEventHandler(handler: stop)
        terminate.setEventHandler(handler: stop)
        hangup.setEventHandler(handler: stop)
        interrupt.resume()
        terminate.resume()
        hangup.resume()
        withExtendedLifetime([interrupt, terminate, hangup]) {
            RunLoop.main.run()
        }
    }

    private func runKey(_ args: [String]) throws {
        guard args.count >= 2 else {
            throw WidowGlowError.invalidArgument("Usage: widowglow-cli key <name> <RRGGBB>")
        }
        let color = try RGBColor(hex: args[1])
        try controller.setKey(named: args[0], color: color, exclusive: args.contains("--exclusive"))
        print("Set \(args[0]) to \(color.hexString)")
    }

    private func runDiag(_ args: [String]) throws {
        guard let first = args.first else {
            throw WidowGlowError.invalidArgument("Usage: widowglow-cli diag <red|green|blue|white|off|key>")
        }
        if first == "probe" {
            _ = controller.refresh()
            print(controller.probeSummary())
            print(controller.isConnected ? "Connection: open" : "Connection: not open")
            return
        }
        if first == "key" {
            guard args.count >= 2 else {
                throw WidowGlowError.invalidArgument("Usage: widowglow-cli diag key <name> [red|green|blue|white]")
            }
            let diagnostic = parseDiagnostic(args.count >= 3 ? args[2] : "white") ?? .white
            try controller.runKeyDiagnostic(name: args[1], diagnostic: diagnostic, dimSurroundings: args.contains("--dim"))
            print("Isolated \(args[1]) as \(diagnostic.displayName)")
            return
        }
        guard let diagnostic = parseDiagnostic(first) else {
            throw WidowGlowError.invalidArgument("Unknown diagnostic '\(first)'")
        }
        try controller.runDiagnostic(diagnostic)
        print("Board diagnostic \(diagnostic.displayName)")
    }

    private func parseEffect(_ name: String) -> HardwareEffect? {
        HardwareEffect(rawValue: name.lowercased())
    }

    private func parsePattern(_ name: String) -> SoftwarePattern? {
        let normalized = name.lowercased().replacingOccurrences(of: "-", with: "")
        return SoftwarePattern.allCases.first {
            $0.rawValue.lowercased() == normalized
                || $0.displayName.lowercased().replacingOccurrences(of: " ", with: "").replacingOccurrences(of: "/", with: "") == normalized
        }
    }

    private func parseDiagnostic(_ name: String) -> DiagnosticColor? {
        DiagnosticColor(rawValue: name.lowercased())
    }

    private func parseColor(flag: String, in args: [String]) throws -> RGBColor? {
        guard let index = args.firstIndex(of: flag), index + 1 < args.count else { return nil }
        return try RGBColor(hex: args[index + 1])
    }

    private func parseDouble(flag: String, in args: [String]) -> Double? {
        guard let index = args.firstIndex(of: flag), index + 1 < args.count else { return nil }
        return Double(args[index + 1])
    }

    private func parseInt(flag: String, in args: [String]) -> Int? {
        guard let index = args.firstIndex(of: flag), index + 1 < args.count else { return nil }
        return Int(args[index + 1])
    }

    private var helpText: String {
        """
        WidowGlow CLI for the Razer BlackWidow V3 (1532:024E)

        Usage:
          widowglow-cli                     Open the interactive TUI when run in a TTY
          widowglow-cli tui                 Open the interactive TUI
          widowglow-cli status              Show connection and permission status
          widowglow-cli brightness <0-100>  Set backlight brightness
          widowglow-cli effect <name> [--color RRGGBB]
          widowglow-cli pattern <name> [--base RRGGBB] [--accent RRGGBB] [--rainbow] [--speed 0-1] [--fps N]
          widowglow-cli key <name> <RRGGBB> [--exclusive]
          widowglow-cli diag red|green|blue|white|off
          widowglow-cli diag probe
          widowglow-cli diag key <name> [red|green|blue|white] [--dim]

        Hardware effects: off, static, breathing, spectrum, wave, reactive, starlight
        Software patterns: rippleExplosion, reactiveBurst, crosshairLaser, fireworkSparks, keyTrail,
          typingHeatmap, matrixRain, fireEmbers, auroraPlasma, cyberpunkPulse,
          radarSweep, raindrops, knightRider
        """
    }
}

if ProcessInfo.processInfo.environment["WIDOWGLOW_CRASH_AFTER_START"] == "1" {
    let controller = KeyboardController()
    _ = ProcessGuard.startWatchdog()
    controller.startPattern(PatternConfiguration(pattern: .reactiveBurst))
    Thread.sleep(forTimeInterval: 0.4)
    abort()
}

CLI().run(arguments: CommandLine.arguments)
