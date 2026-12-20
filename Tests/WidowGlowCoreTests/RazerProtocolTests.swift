import XCTest
@testable import WidowGlowCore

final class RazerProtocolTests: XCTestCase {
    func testBrightnessPacketMatchesVerifiedLayout() {
        let report = RazerCommandFactory.brightness(0x80)
        XCTAssertEqual(report.transactionID, 0x3F)
        XCTAssertEqual(report.dataSize, 0x03)
        XCTAssertEqual(report.commandClass, 0x0F)
        XCTAssertEqual(report.commandID, 0x04)
        XCTAssertEqual(report.argument(0), 0x01)
        XCTAssertEqual(report.argument(1), 0x05)
        XCTAssertEqual(report.argument(2), 0x80)
        XCTAssertTrue(report.isCRCValid)
    }

    func testHardwareEffectCommandIDs() {
        let cases: [(HardwareEffect, UInt8)] = [
            (.off, 0x00),
            (.static, 0x01),
            (.breathing, 0x02),
            (.spectrum, 0x03),
            (.wave, 0x04),
            (.reactive, 0x05),
            (.starlight, 0x07),
            (.custom, 0x08)
        ]
        for (effect, code) in cases {
            let report = effect.report(color: .red)
            XCTAssertEqual(report.commandClass, 0x0F, effect.rawValue)
            XCTAssertEqual(report.commandID, 0x02, effect.rawValue)
            XCTAssertEqual(report.transactionID, 0x3F, effect.rawValue)
            XCTAssertEqual(report.argument(2), code, effect.rawValue)
            XCTAssertTrue(report.isCRCValid, effect.rawValue)
        }
    }

    func testStaticEffectIncludesRGB() {
        let report = HardwareEffect.static.report(color: RGBColor(r: 0x11, g: 0x22, b: 0x33))
        XCTAssertEqual(report.dataSize, 0x09)
        XCTAssertEqual(report.argument(6), 0x11)
        XCTAssertEqual(report.argument(7), 0x22)
        XCTAssertEqual(report.argument(8), 0x33)
    }

    func testCustomRowUsesTransaction1FAndSixtySixRGBBytes() {
        var matrix = KeyboardMatrix()
        matrix[0, 0] = .red
        matrix[0, 21] = .blue
        let reports = matrix.customRowReports()
        XCTAssertEqual(reports.count, 6)
        let row0 = reports[0]
        XCTAssertEqual(row0.transactionID, 0x1F)
        XCTAssertEqual(row0.commandClass, 0x0F)
        XCTAssertEqual(row0.commandID, 0x03)
        XCTAssertEqual(row0.dataSize, 0x47)
        XCTAssertEqual(row0.argument(2), 0x00)
        XCTAssertEqual(row0.argument(3), 0x00)
        XCTAssertEqual(row0.argument(4), 21)
        XCTAssertEqual(row0.argument(5), 255)
        XCTAssertEqual(row0.argument(6), 0)
        XCTAssertEqual(row0.argument(7), 0)
        XCTAssertEqual(row0.argument(5 + 21 * 3), 0)
        XCTAssertEqual(row0.argument(5 + 21 * 3 + 2), 255)
        XCTAssertTrue(row0.isCRCValid)
    }

    func testApplyCustomFrameUsesTransaction3F() {
        let report = RazerCommandFactory.applyCustomFrame()
        XCTAssertEqual(report.transactionID, 0x3F)
        XCTAssertEqual(report.dataSize, 0x0C)
        XCTAssertEqual(report.commandClass, 0x0F)
        XCTAssertEqual(report.commandID, 0x02)
        XCTAssertEqual(report.argument(2), 0x08)
        XCTAssertTrue(report.isCRCValid)
    }

    func testDeviceIdentifiers() {
        XCTAssertEqual(RazerDeviceID.vendorID, 0x1532)
        XCTAssertEqual(RazerDeviceID.productID, 0x024E)
        XCTAssertEqual(RazerDeviceID.interPacketDelayMicroseconds, 600)
        XCTAssertEqual(RazerDeviceID.interfaceIndex, 0x03)
    }
}
