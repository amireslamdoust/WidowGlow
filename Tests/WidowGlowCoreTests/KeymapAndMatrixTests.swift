import XCTest
@testable import WidowGlowCore

final class KeymapAndMatrixTests: XCTestCase {
    func testMatrixDimensions() {
        XCTAssertEqual(KeyboardMatrix.rows, 6)
        XCTAssertEqual(KeyboardMatrix.cols, 22)
        XCTAssertEqual(KeyboardMatrix().cells.count, 132)
    }

    func testWASDAndEscapeMapToExpectedCells() {
        XCTAssertEqual(USQWERTYLayout.key(named: "Esc")?.row, 0)
        XCTAssertEqual(USQWERTYLayout.key(named: "Esc")?.col, 1)
        XCTAssertEqual(USQWERTYLayout.key(named: "W")?.row, 2)
        XCTAssertEqual(USQWERTYLayout.key(named: "W")?.col, 3)
        XCTAssertEqual(USQWERTYLayout.key(named: "A")?.row, 3)
        XCTAssertEqual(USQWERTYLayout.key(named: "A")?.col, 2)
        XCTAssertEqual(USQWERTYLayout.key(named: "S")?.col, 3)
        XCTAssertEqual(USQWERTYLayout.key(named: "D")?.col, 4)
        XCTAssertEqual(USQWERTYLayout.key(named: "Space")?.row, 5)
        XCTAssertEqual(USQWERTYLayout.key(named: "Space")?.col, 7)
        XCTAssertEqual(USQWERTYLayout.key(named: "LShift")?.col, 1)
        XCTAssertNil(USQWERTYLayout.key(row: 0, col: 0))
    }

    func testMacKeyCodesRoundTrip() {
        XCTAssertEqual(USQWERTYLayout.key(forKeyCode: 0x0D)?.label, "W")
        XCTAssertEqual(USQWERTYLayout.key(forKeyCode: 0x00)?.label, "A")
        XCTAssertEqual(USQWERTYLayout.key(forKeyCode: 0x31)?.label, "Space")
        XCTAssertEqual(USQWERTYLayout.key(forKeyCode: 0x35)?.label, "Esc")
        XCTAssertEqual(USQWERTYLayout.key(named: "W")?.keyCode, 0x0D)
    }

    func testEveryPhysicalKeyHasUniqueMatrixCell() {
        var seen = Set<Int>()
        for key in USQWERTYLayout.keys {
            XCTAssertTrue(KeyboardMatrix.isValid(row: key.row, col: key.col), key.label)
            XCTAssertFalse(seen.contains(key.frameIndex), "Duplicate cell for \(key.label)")
            seen.insert(key.frameIndex)
            XCTAssertEqual(USQWERTYLayout.key(row: key.row, col: key.col)?.label, key.label)
        }
        XCTAssertGreaterThanOrEqual(USQWERTYLayout.keys.count, 104)
    }

    func testRowEncodingWritesRGBTriples() {
        var matrix = KeyboardMatrix()
        matrix[2, 2] = RGBColor(r: 9, g: 8, b: 7)
        let bytes = matrix.rowRGBBytes(2)
        XCTAssertEqual(bytes.count, 66)
        XCTAssertEqual(bytes[6], 9)
        XCTAssertEqual(bytes[7], 8)
        XCTAssertEqual(bytes[8], 7)
    }

    func testNamedLookupAcceptsAliasesAndCoordinates() {
        XCTAssertEqual(USQWERTYLayout.key(named: "backspace")?.label, "Bksp")
        XCTAssertEqual(USQWERTYLayout.key(named: "2,3")?.label, "W")
        XCTAssertNil(USQWERTYLayout.key(named: "not-a-key"))
    }
}
