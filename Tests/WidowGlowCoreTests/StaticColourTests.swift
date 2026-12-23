import XCTest
@testable import WidowGlowCore
@testable import widowglow_cli

final class StaticColourTests: XCTestCase {
    func testPickingColourWhileWaveIsActiveSwitchesToStatic() {
        var settings = LightingSettings()
        XCTAssertEqual(settings.hardwareEffect, .wave)
        settings.selectStaticColor(.blue)
        XCTAssertEqual(settings.hardwareEffect, .static)
        XCTAssertFalse(settings.softwarePatternEnabled)
        XCTAssertEqual(settings.staticColor, .blue)
        XCTAssertNil(settings.matchingPresetName)
    }

    func testPickingColourWhilePatternIsActiveSwitchesToStatic() {
        var settings = LightingSettings()
        settings.selectSoftwarePattern(.rippleExplosion)
        XCTAssertTrue(settings.softwarePatternEnabled)
        settings.selectStaticColor(.green)
        XCTAssertFalse(settings.softwarePatternEnabled)
        XCTAssertEqual(settings.hardwareEffect, .static)
        XCTAssertEqual(settings.staticColor, .green)
        XCTAssertEqual(settings.matchingPresetName, nil)
    }

    func testStaticRedPresetMatchesOnlyThatColour() {
        var settings = LightingSettings()
        settings.selectStaticColor(.red)
        XCTAssertEqual(settings.matchingPresetName, "Static Red")
        settings.selectHardwareEffect(.wave)
        XCTAssertEqual(settings.matchingPresetName, "Wave")
    }

    func testOutOfRangeColourComponentsAreClamped() {
        XCTAssertEqual(RGBColor(red: 1.4, green: -0.2, blue: 0.5), RGBColor(r: 255, g: 0, b: 128))
        XCTAssertEqual(RGBColor(red: .nan, green: .infinity, blue: -.infinity), RGBColor(r: 0, g: 0, b: 0))
        XCTAssertEqual(RGBColor.channel(2), 255)
        XCTAssertEqual(RGBColor.channel(-1), 0)
    }

    func testRapidSuccessiveColoursEndOnTheLastOne() throws {
        let mock = MockHIDTransport()
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        let finished = expectation(description: "last colour applied")
        finished.expectedFulfillmentCount = 1
        var applied: [WidowGlowCore.RGBColor] = []
        let coordinator = LightingApplyCoordinator(
            apply: { settings, sendBrightness in
                if sendBrightness {
                    try controller.setBrightness(percent: settings.brightnessPercent)
                }
                try controller.applyHardwareEffect(settings.hardwareEffect, color: settings.staticColor)
                applied.append(settings.staticColor)
            },
            completion: { outcome in
                if outcome.settings.staticColor == .white {
                    finished.fulfill()
                }
            }
        )

        var settings = LightingSettings()
        for colour in [WidowGlowCore.RGBColor.red, .green, .blue, .white] {
            settings.selectStaticColor(colour)
            coordinator.submit(settings)
        }
        wait(for: [finished], timeout: 2)
        coordinator.waitUntilIdle()
        XCTAssertEqual(applied.last, WidowGlowCore.RGBColor.white)
        XCTAssertEqual(controller.desiredLighting, .hardware(effect: .static, color: .white, speed: 2))
        let staticReports = mock.sent.filter { $0.commandID == 0x02 && $0.argument(2) == 0x01 }
        XCTAssertEqual(staticReports.last?.argument(6), 255)
        XCTAssertEqual(staticReports.last?.argument(7), 255)
        XCTAssertEqual(staticReports.last?.argument(8), 255)
    }

    func testReconnectRestoresStaticColour() throws {
        let mock = MockHIDTransport()
        let controller = KeyboardController(transport: mock, enableDeviceMonitoring: false)
        var settings = LightingSettings()
        settings.selectStaticColor(RGBColor(r: 0x12, g: 0x34, b: 0x56))
        try controller.setBrightness(percent: 80)
        try controller.applyHardwareEffect(.static, color: settings.staticColor)
        mock.connected = false
        mock.present = false
        mock.sent.removeAll()
        mock.present = true
        mock.connected = true
        XCTAssertTrue(controller.reconnect())
        XCTAssertEqual(controller.desiredLighting, .hardware(effect: .static, color: settings.staticColor, speed: 2))
        let restored = mock.sent.last { $0.commandID == 0x02 && $0.argument(2) == 0x01 }
        XCTAssertEqual(restored?.argument(6), 0x12)
        XCTAssertEqual(restored?.argument(7), 0x34)
        XCTAssertEqual(restored?.argument(8), 0x56)
        XCTAssertTrue(mock.sent.contains(where: { $0.commandID == 0x04 }))
    }

    func testTUILightingColourKeySelectsStaticAndPatternsKeepBase() {
        var lighting = LightingSettings()
        lighting.pattern.baseColor = .red
        lighting.staticColor = .red
        TUIColourControl.applyBaseKey(tab: 0, settings: &lighting)
        XCTAssertEqual(lighting.hardwareEffect, .static)
        XCTAssertFalse(lighting.softwarePatternEnabled)
        XCTAssertNotEqual(lighting.staticColor, .red)
        XCTAssertEqual(lighting.pattern.baseColor, .red)

        var pattern = LightingSettings()
        pattern.selectSoftwarePattern(.matrixRain)
        pattern.pattern.baseColor = .blue
        pattern.staticColor = .red
        TUIColourControl.applyBaseKey(tab: 1, settings: &pattern)
        XCTAssertTrue(pattern.softwarePatternEnabled)
        XCTAssertEqual(pattern.pattern.pattern, .matrixRain)
        XCTAssertNotEqual(pattern.pattern.baseColor, .blue)
        XCTAssertEqual(pattern.staticColor, .red)
    }

    func testTUILightingTabShowsStaticColour() {
        var settings = LightingSettings()
        settings.selectStaticColor(.cyan)
        var preview = KeyboardMatrix()
        preview.fill(.cyan)
        for (width, height) in [(80, 24), (120, 35), (200, 50)] {
            let snapshot = TUISnapshot(
                width: width,
                height: height,
                connected: true,
                brightness: 100,
                tab: 0,
                selection: 1,
                settings: settings,
                preview: preview,
                message: "Static · #00FFFF"
            )
            let text = TUIRenderer.lines(for: snapshot).map(stripANSI).joined(separator: "\n")
            XCTAssertTrue(text.contains("Static"), "\(width)")
            XCTAssertTrue(text.contains("#00FFFF"), "\(width)")
            XCTAssertTrue(text.contains("key b") || text.contains("b colour") || text.contains("b static"), text)
            XCTAssertTrue(text.contains("ON"), "\(width)")
            for line in TUIRenderer.lines(for: snapshot) {
                XCTAssertLessThanOrEqual(TUIRenderer.visibleWidth(line), width)
            }
        }
    }

    private func stripANSI(_ text: String) -> String {
        var result = ""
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
            result.append(text[index])
            index = text.index(after: index)
        }
        return result
    }
}
