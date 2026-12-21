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
        XCTAssertEqual(mock.sent[1].argument(2), 0x01)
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
        XCTAssertEqual(mock.sent.first?.commandID, 0x04)
        XCTAssertEqual(mock.sent.first?.argument(2), UInt8((70.0 / 100.0 * 255.0).rounded()))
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

    func testQuitLeavesStaticBaseColourInsteadOfBlankFrame() throws {
        let mock = MockHIDTransport()
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        controller.startPattern(PatternConfiguration(pattern: .reactiveBurst, baseColor: .red, accentColor: .white))
        Thread.sleep(forTimeInterval: 0.08)
        mock.sent.removeAll()
        controller.prepareForQuit()
        XCTAssertEqual(mock.sent.last?.argument(2), 0x01)
        XCTAssertEqual(mock.sent.last?.argument(6), 255)
        XCTAssertEqual(mock.sent.last?.argument(7), 0)
        XCTAssertEqual(mock.sent.last?.argument(8), 0)
        XCTAssertFalse(mock.sent.contains(where: { $0.commandID == 0x03 && $0.argument(5) == 0 && $0.argument(6) == 0 && $0.argument(7) == 0 && $0.argument(2) == 0 }))
    }
}
