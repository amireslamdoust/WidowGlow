import Foundation

public struct KeyboardMatrix: Equatable, Sendable {
    public static let rows = RazerDeviceID.matrixRows
    public static let cols = RazerDeviceID.matrixCols
    public static let cellCount = rows * cols

    public private(set) var cells: [RGBColor]

    public init(fill: RGBColor = .black) {
        cells = Array(repeating: fill, count: Self.cellCount)
    }

    public init(cells: [RGBColor]) {
        if cells.count == Self.cellCount {
            self.cells = cells
        } else {
            self.cells = Array(repeating: .black, count: Self.cellCount)
            for index in 0..<min(cells.count, Self.cellCount) {
                self.cells[index] = cells[index]
            }
        }
    }

    public subscript(row: Int, col: Int) -> RGBColor {
        get {
            guard Self.isValid(row: row, col: col) else { return .black }
            return cells[row * Self.cols + col]
        }
        set {
            guard Self.isValid(row: row, col: col) else { return }
            cells[row * Self.cols + col] = newValue
        }
    }

    public static func isValid(row: Int, col: Int) -> Bool {
        row >= 0 && row < rows && col >= 0 && col < cols
    }

    public mutating func fill(_ color: RGBColor) {
        cells = Array(repeating: color, count: Self.cellCount)
    }

    public mutating func fillPhysicalKeys(_ color: RGBColor) {
        fill(.black)
        for key in USQWERTYLayout.keys {
            self[key.row, key.col] = color
        }
    }

    public func rowRGBBytes(_ row: Int) -> [UInt8] {
        var bytes = [UInt8](repeating: 0, count: Self.cols * 3)
        guard row >= 0 && row < Self.rows else { return bytes }
        for col in 0..<Self.cols {
            let color = self[row, col]
            let offset = col * 3
            bytes[offset] = color.r
            bytes[offset + 1] = color.g
            bytes[offset + 2] = color.b
        }
        return bytes
    }

    public func customRowReports() -> [RazerReport] {
        (0..<Self.rows).map { row in
            RazerCommandFactory.customRow(row: UInt8(row), rgb: rowRGBBytes(row))
        }
    }
}
