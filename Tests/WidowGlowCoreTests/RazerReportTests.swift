import XCTest
@testable import WidowGlowCore

final class RazerReportTests: XCTestCase {
    func testReportLengthIsNinetyBytes() {
        XCTAssertEqual(RazerReport.length, 90)
        XCTAssertEqual(RazerReport().bytes.count, 90)
    }

    func testXORCRCCoversBytesTwoThroughEightySeven() {
        var report = RazerReport()
        report.transactionID = 0x3F
        report.dataSize = 0x03
        report.commandClass = 0x0F
        report.commandID = 0x04
        report.setArguments([0x01, 0x05, 0xFF])
        report.finalize()

        var expected: UInt8 = 0
        for index in 2..<88 {
            expected ^= report.bytes[index]
        }
        XCTAssertEqual(report.crc, expected)
        XCTAssertTrue(report.isCRCValid)
        XCTAssertEqual(report.bytes[89], 0)
    }

    func testCRCIgnoresStatusAndTransactionID() {
        var a = RazerCommandFactory.brightness(128)
        var b = a
        b.status = 0x02
        b.transactionID = 0x1F
        XCTAssertEqual(RazerReport.computeCRC(a.bytes), RazerReport.computeCRC(b.bytes))
        a.bytes[10] ^= 0xFF
        XCTAssertNotEqual(RazerReport.computeCRC(a.bytes), RazerReport.computeCRC(b.bytes))
    }
}
