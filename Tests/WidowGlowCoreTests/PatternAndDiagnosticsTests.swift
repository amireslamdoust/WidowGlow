import XCTest
@testable import WidowGlowCore

final class PatternAndDiagnosticsTests: XCTestCase {
    func testThirteenSoftwarePatternsExist() {
        XCTAssertEqual(SoftwarePattern.allCases.count, 13)
        XCTAssertEqual(SoftwarePattern.rippleExplosion.displayName, "Ripple Explosion")
        XCTAssertEqual(SoftwarePattern.allCases[1], .reactiveBurst)
        XCTAssertEqual(SoftwarePattern.reactiveBurst.displayName, "Reactive Burst")
    }

    func testRippleExplosionStartsOnBaseColourAndReactsToKeyPress() {
        let engine = PatternEngine(
            configuration: PatternConfiguration(
                pattern: .rippleExplosion,
                baseColor: .red,
                accentColor: .cyan,
                rainbow: false,
                speed: 0.8,
                fpsCap: 30
            )
        )
        let idle = engine.render(at: 10)
        XCTAssertEqual(idle[0, 1], .red)
        XCTAssertEqual(idle[2, 3], .red)
        XCTAssertEqual(idle[0, 0], .red)

        engine.registerKeyPress(row: 2, col: 3, at: 10)
        let later = engine.render(at: 10.02)
        XCTAssertNotEqual(later[2, 3], idle[2, 3])
        let changed = USQWERTYLayout.keys.contains { later[$0.row, $0.col] != .red }
        XCTAssertTrue(changed)
    }

    func testReactiveBurstKeepsBaseColourAndBloomsAroundKeyPress() {
        let engine = PatternEngine(
            configuration: PatternConfiguration(
                pattern: .reactiveBurst,
                baseColor: .red,
                accentColor: .white,
                rainbow: false,
                speed: 0.6,
                fpsCap: 30
            )
        )
        let idle = engine.render(at: 4)
        XCTAssertEqual(idle[0, 1], .red)
        XCTAssertEqual(idle[5, 7], .red)
        XCTAssertTrue(idle.cells.allSatisfy { $0 == .red })

        engine.registerKeyPress(row: 3, col: 4, at: 4)
        let burst = engine.render(at: 4.05)
        XCTAssertNotEqual(burst[3, 4], .red)
        XCTAssertNotEqual(burst[3, 5], .red)
        XCTAssertEqual(burst[0, 1], .red)
        XCTAssertTrue(burst.cells.allSatisfy { $0 != .black })
    }

    func testOverlappingRipplesAffectDistantKeys() {
        let engine = PatternEngine(
            configuration: PatternConfiguration(pattern: .rippleExplosion, baseColor: .red, accentColor: .white, speed: 1)
        )
        engine.registerKeyPress(row: 0, col: 1, at: 1.0)
        engine.registerKeyPress(row: 5, col: 20, at: 1.0)
        let frame = engine.render(at: 1.02)
        XCTAssertNotEqual(frame[0, 1], .red)
        XCTAssertNotEqual(frame[5, 20], .red)
    }

    func testEachPatternRendersPhysicalKeys() {
        for pattern in SoftwarePattern.allCases {
            let engine = PatternEngine(configuration: PatternConfiguration(pattern: pattern, baseColor: .red, accentColor: .cyan))
            engine.registerKeyPress(row: 3, col: 3, at: 0)
            let frame = engine.render(at: 0.2)
            XCTAssertEqual(frame.cells.count, 132, pattern.rawValue)
            let lit = USQWERTYLayout.keys.contains { frame[$0.row, $0.col] != .black }
            XCTAssertTrue(lit, pattern.rawValue)
        }
    }

    func testFullBoardDiagnosticsUsePurePrimaries() {
        XCTAssertEqual(LEDDiagnostics.fullBoard(.red)[2, 2], .red)
        XCTAssertEqual(LEDDiagnostics.fullBoard(.green)[3, 1], .green)
        XCTAssertEqual(LEDDiagnostics.fullBoard(.blue)[5, 7], .blue)
        XCTAssertEqual(LEDDiagnostics.fullBoard(.white)[0, 1], .white)
        XCTAssertEqual(LEDDiagnostics.fullBoard(.off)[0, 0], .black)
        XCTAssertEqual(LEDDiagnostics.fullBoard(.red)[0, 0], .red)
        XCTAssertEqual(LEDDiagnostics.fullBoard(.red)[0, 1], .red)
        XCTAssertEqual(LEDDiagnostics.fullBoard(.red)[4, 1], .red)
    }

    func testSingleKeyIsolationTurnsOtherKeysOff() throws {
        let matrix = try LEDDiagnostics.isolate(named: "W", diagnostic: .green, dimSurroundings: false)
        XCTAssertEqual(matrix[2, 3], .green)
        XCTAssertEqual(matrix[2, 2], .black)
        XCTAssertEqual(matrix[3, 2], .black)
    }

    func testSingleKeyIsolationCanDimSurroundings() throws {
        let matrix = try LEDDiagnostics.isolate(named: "A", diagnostic: .blue, dimSurroundings: true)
        XCTAssertEqual(matrix[3, 2], .blue)
        XCTAssertEqual(matrix[3, 3], RGBColor(r: 8, g: 8, b: 8))
    }

    func testControllerSendsSixRowsThenApplyFrame() throws {
        let mock = MockHIDTransport()
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        try controller.applyMatrix(LEDDiagnostics.fullBoard(.red))
        XCTAssertEqual(mock.sent.count, 7)
        XCTAssertEqual(mock.sent[0].commandID, 0x03)
        XCTAssertEqual(mock.sent[0].transactionID, 0x1F)
        XCTAssertEqual(mock.sent[6].commandID, 0x02)
        XCTAssertEqual(mock.sent[6].argument(2), 0x08)
        XCTAssertEqual(mock.sent[6].transactionID, 0x3F)
    }

    func testControllerBrightnessAndStaticEffectPackets() throws {
        let mock = MockHIDTransport()
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        try controller.setBrightness(percent: 100)
        try controller.applyHardwareEffect(.static, color: .white)
        XCTAssertEqual(mock.sent[0].commandID, 0x04)
        XCTAssertEqual(mock.sent[0].argument(2), 255)
        XCTAssertEqual(mock.sent.last?.argument(2), 0x01)
    }

    func testDisconnectPreservesDesiredHardwareState() throws {
        let mock = MockHIDTransport()
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        try controller.setBrightness(percent: 80)
        try controller.applyHardwareEffect(.static, color: .cyan)
        XCTAssertEqual(controller.desiredLighting, .hardware(effect: .static, color: .cyan, speed: 2))

        mock.failNextSends = 1
        XCTAssertThrowsError(try controller.applyHardwareEffect(.wave, color: .cyan))
        XCTAssertFalse(controller.isConnected)
        XCTAssertEqual(controller.desiredLighting, .hardware(effect: .wave, color: .cyan, speed: 2))
        XCTAssertEqual(controller.brightnessPercent, 80)
    }

    func testReconnectRestoresBrightnessAndHardwareEffect() throws {
        let mock = MockHIDTransport()
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        try controller.setBrightness(percent: 70)
        try controller.applyHardwareEffect(.spectrum, color: .red)
        mock.connected = false
        mock.present = false
        mock.sent.removeAll()

        mock.present = true
        mock.connected = true
        XCTAssertTrue(controller.reconnect())
        XCTAssertTrue(controller.isConnected)
        XCTAssertEqual(controller.desiredLighting, .hardware(effect: .spectrum, color: .red, speed: 2))
        XCTAssertTrue(mock.sent.contains(where: { $0.commandID == 0x04 }))
        XCTAssertEqual(mock.sent.last?.argument(2), 0x03)
    }

    func testReconnectRestartsSoftwarePattern() throws {
        let mock = MockHIDTransport()
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        let configuration = PatternConfiguration(pattern: .reactiveBurst, baseColor: .red, accentColor: .white)
        controller.startPattern(configuration)
        mock.connected = false
        mock.present = false
        mock.present = true
        mock.connected = true
        mock.sent.removeAll()
        XCTAssertTrue(controller.reconnect())
        XCTAssertEqual(controller.desiredLighting, .pattern(configuration))
        XCTAssertFalse(mock.sent.isEmpty)
        controller.stopPattern()
    }

    func testPatternEngineConcurrentRenderAndKeyPresses() {
        let engine = PatternEngine(configuration: PatternConfiguration(pattern: .reactiveBurst))
        DispatchQueue.concurrentPerform(iterations: 8) { worker in
            for step in 0..<400 {
                if worker % 2 == 0 {
                    engine.registerKeyPress(row: step % 6, col: step % 22, at: Double(step) * 0.01)
                    engine.updateConfiguration(PatternConfiguration(pattern: .rippleExplosion, speed: 0.4))
                } else {
                    _ = engine.render(at: Double(step) * 0.01)
                }
            }
        }
    }

    func testQuitLeavesHardwareWaveInsteadOfBlankFrame() throws {
        let mock = MockHIDTransport()
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        controller.startPattern(PatternConfiguration(pattern: .reactiveBurst, baseColor: .red, accentColor: .white))
        Thread.sleep(forTimeInterval: 0.08)
        mock.sent.removeAll()
        controller.prepareForQuit()
        XCTAssertEqual(mock.sent.last?.argument(2), 0x04)
        XCTAssertEqual(mock.sent.last?.argument(3), 0x01)
        XCTAssertEqual(mock.sent.last?.argument(4), 0x28)
        XCTAssertFalse(mock.sent.contains(where: { $0.commandID == 0x03 && $0.argument(5) == 0 && $0.argument(6) == 0 && $0.argument(7) == 0 }))
    }

    func testDisconnectedStatusDoesNotNotifyInALoop() {
        let mock = MockHIDTransport(connected: false)
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        var notifications = 0
        controller.onConnectionChange = { _ in
            notifications += 1
            _ = controller.statusSummary()
        }
        XCTAssertFalse(controller.refresh())
        _ = controller.statusSummary()
        _ = controller.statusSummary()
        XCTAssertEqual(notifications, 1)
        XCTAssertFalse(controller.isConnected)
    }

    func testConnectionNotificationsOnlyOnTransitions() throws {
        let mock = MockHIDTransport()
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        var notifications: [Bool] = []
        controller.onConnectionChange = { notifications.append($0) }
        try controller.setBrightness(percent: 80)
        try controller.applyHardwareEffect(.wave, color: .red)
        try controller.applyHardwareEffect(.spectrum, color: .red)
        XCTAssertEqual(notifications, [true])
        mock.failNextSends = 1
        XCTAssertThrowsError(try controller.applyHardwareEffect(.static, color: .red))
        XCTAssertEqual(notifications, [true, false])
    }

    func testCustomFrameWritesAllRowsBeforeApply() throws {
        let mock = MockHIDTransport()
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        try controller.applyMatrix(LEDDiagnostics.fullBoard(.blue))
        let commands = mock.sent.map(\.commandID)
        XCTAssertEqual(Array(commands.suffix(7)), [0x03, 0x03, 0x03, 0x03, 0x03, 0x03, 0x02])
        XCTAssertEqual(mock.sent.last?.argument(2), 0x08)
    }

    func testStoredWavePacketMatchesOpenRazerBlackWidowV3() {
        let report = RazerCommandFactory.storedWave()
        XCTAssertEqual(report.transactionID, 0x3F)
        XCTAssertEqual(report.dataSize, 0x06)
        XCTAssertEqual(report.commandClass, 0x0F)
        XCTAssertEqual(report.commandID, 0x02)
        XCTAssertEqual(report.argument(0), 0x01)
        XCTAssertEqual(report.argument(1), 0x05)
        XCTAssertEqual(report.argument(2), 0x04)
        XCTAssertEqual(report.argument(3), 0x01)
        XCTAssertEqual(report.argument(4), 0x28)
        XCTAssertEqual(report.argument(5), 0x00)
        XCTAssertTrue(report.isCRCValid)
    }

    func testSettingsMigrationMovesBrokenSavesToWave() {
        let defaults = UserDefaults(suiteName: "WidowGlowTests.Migration.\(UUID().uuidString)")!
        let store = SettingsStore(defaults: defaults)
        let old = LightingSettings(brightnessPercent: 0, hardwareEffect: .spectrum, softwarePatternEnabled: false, presetName: "Default")
        defaults.set(try! JSONEncoder().encode(old), forKey: "WidowGlow.LightingSettings")
        let loaded = store.load()
        XCTAssertEqual(loaded.hardwareEffect, .wave)
        XCTAssertFalse(loaded.softwarePatternEnabled)
        XCTAssertEqual(loaded.brightnessPercent, 100)
    }

    func testOffAndZeroBrightnessAreNotRestored() {
        let defaults = UserDefaults(suiteName: "WidowGlowTests.Off.\(UUID().uuidString)")!
        let store = SettingsStore(defaults: defaults)
        store.save(LightingSettings(brightnessPercent: 0, hardwareEffect: .off, softwarePatternEnabled: false, presetName: "Off"))
        let loaded = store.load()
        XCTAssertEqual(loaded.hardwareEffect, .wave)
        XCTAssertEqual(loaded.brightnessPercent, 100)
        XCTAssertNotEqual(loaded.hardwareEffect, .off)
    }

    func testDefaultSettingsStartOnWave() {
        XCTAssertEqual(LightingSettings().hardwareEffect, .wave)
        XCTAssertFalse(LightingSettings().softwarePatternEnabled)
    }
}
