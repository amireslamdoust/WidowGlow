import Foundation

public enum RazerDeviceID {
    public static let vendorID: UInt16 = 0x1532
    public static let productID: UInt16 = 0x024E
    public static let reportLength = 90
    public static let interfaceIndex: UInt16 = 0x03
    public static let interPacketDelayMicroseconds: UInt32 = 600
    public static let matrixRows = 6
    public static let matrixCols = 22
    public static let effectTransactionID: UInt8 = 0x3F
    public static let customRowTransactionID: UInt8 = 0x1F
    public static let backlightLED: UInt8 = 0x05
    public static let varStore: UInt8 = 0x01
    public static let noStore: UInt8 = 0x00
    public static let waveDirectionRight: UInt8 = 0x01
    public static let waveSpeed: UInt8 = 0x28
}

public struct RazerReport: Equatable, Sendable {
    public static let length = RazerDeviceID.reportLength

    public var bytes: [UInt8]

    public init() {
        bytes = Array(repeating: 0, count: Self.length)
    }

    public init(bytes: [UInt8]) throws {
        guard bytes.count == Self.length else {
            throw WidowGlowError.invalidArgument("Razer report must be \(Self.length) bytes.")
        }
        self.bytes = bytes
    }

    public var status: UInt8 {
        get { bytes[0] }
        set { bytes[0] = newValue }
    }

    public var transactionID: UInt8 {
        get { bytes[1] }
        set { bytes[1] = newValue }
    }

    public var remainingPackets: UInt16 {
        get { (UInt16(bytes[2]) << 8) | UInt16(bytes[3]) }
        set {
            bytes[2] = UInt8((newValue >> 8) & 0xFF)
            bytes[3] = UInt8(newValue & 0xFF)
        }
    }

    public var protocolType: UInt8 {
        get { bytes[4] }
        set { bytes[4] = newValue }
    }

    public var dataSize: UInt8 {
        get { bytes[5] }
        set { bytes[5] = newValue }
    }

    public var commandClass: UInt8 {
        get { bytes[6] }
        set { bytes[6] = newValue }
    }

    public var commandID: UInt8 {
        get { bytes[7] }
        set { bytes[7] = newValue }
    }

    public var crc: UInt8 {
        get { bytes[88] }
        set { bytes[88] = newValue }
    }

    public func argument(_ index: Int) -> UInt8 {
        bytes[8 + index]
    }

    public mutating func setArgument(_ index: Int, _ value: UInt8) {
        bytes[8 + index] = value
    }

    public mutating func setArguments(_ values: [UInt8], startingAt index: Int = 0) {
        for (offset, value) in values.enumerated() {
            bytes[8 + index + offset] = value
        }
    }

    /// XOR of bytes 2...87 inclusive, stored at byte 88.
    public static func computeCRC(_ bytes: [UInt8]) -> UInt8 {
        var crc: UInt8 = 0
        for index in 2..<88 {
            crc ^= bytes[index]
        }
        return crc
    }

    public mutating func finalize() {
        crc = Self.computeCRC(bytes)
        bytes[89] = 0
    }

    public var isCRCValid: Bool {
        crc == Self.computeCRC(bytes)
    }

    public static func make(
        transactionID: UInt8,
        dataSize: UInt8,
        commandClass: UInt8,
        commandID: UInt8,
        arguments: [UInt8]
    ) -> RazerReport {
        var report = RazerReport()
        report.status = 0x00
        report.transactionID = transactionID
        report.remainingPackets = 0
        report.protocolType = 0x00
        report.dataSize = dataSize
        report.commandClass = commandClass
        report.commandID = commandID
        report.setArguments(arguments)
        report.finalize()
        return report
    }
}

public enum RazerCommandFactory {
    public static func brightness(_ value: UInt8, store: UInt8 = RazerDeviceID.varStore) -> RazerReport {
        RazerReport.make(
            transactionID: RazerDeviceID.effectTransactionID,
            dataSize: 0x03,
            commandClass: 0x0F,
            commandID: 0x04,
            arguments: [store, RazerDeviceID.backlightLED, value]
        )
    }

    public static func getBrightness() -> RazerReport {
        RazerReport.make(
            transactionID: RazerDeviceID.effectTransactionID,
            dataSize: 0x03,
            commandClass: 0x0F,
            commandID: 0x84,
            arguments: [RazerDeviceID.varStore, RazerDeviceID.backlightLED]
        )
    }

    public static func firmwareVersion() -> RazerReport {
        RazerReport.make(
            transactionID: 0xFF,
            dataSize: 0x02,
            commandClass: 0x00,
            commandID: 0x81,
            arguments: []
        )
    }

    public static func effectNone(store: UInt8 = RazerDeviceID.noStore) -> RazerReport {
        effectBase(size: 0x06, effect: 0x00, extra: [], store: store)
    }

    public static func effectStatic(_ color: RGBColor, store: UInt8 = RazerDeviceID.noStore) -> RazerReport {
        effectBase(size: 0x09, effect: 0x01, extra: [0x00, 0x00, 0x01, color.r, color.g, color.b], store: store)
    }

    public static func effectBreathing(color: RGBColor?, store: UInt8 = RazerDeviceID.noStore) -> RazerReport {
        if let color {
            return effectBase(size: 0x09, effect: 0x02, extra: [0x01, 0x00, 0x01, color.r, color.g, color.b], store: store)
        }
        return effectBase(size: 0x06, effect: 0x02, extra: [], store: store)
    }

    public static func effectSpectrum(store: UInt8 = RazerDeviceID.noStore) -> RazerReport {
        effectBase(size: 0x06, effect: 0x03, extra: [], store: store)
    }

    /// OpenRazer BlackWidow V3 Wave: VARSTORE/NOSTORE, backlight, effect 0x04, direction, speed 0x28.
    public static func effectWave(
        direction: UInt8 = RazerDeviceID.waveDirectionRight,
        store: UInt8 = RazerDeviceID.noStore
    ) -> RazerReport {
        let dir = min(max(direction, 0x00), 0x02)
        return effectBase(size: 0x06, effect: 0x04, extra: [dir, RazerDeviceID.waveSpeed, 0x00], store: store)
    }

    public static func storedWave() -> RazerReport {
        effectWave(direction: RazerDeviceID.waveDirectionRight, store: RazerDeviceID.varStore)
    }

    public static func effectReactive(speed: UInt8, color: RGBColor, store: UInt8 = RazerDeviceID.noStore) -> RazerReport {
        let clamped = max(1, min(4, speed))
        return effectBase(size: 0x09, effect: 0x05, extra: [0x00, clamped, 0x01, color.r, color.g, color.b], store: store)
    }

    public static func effectStarlight(speed: UInt8, color: RGBColor?, store: UInt8 = RazerDeviceID.noStore) -> RazerReport {
        let clamped = max(1, min(3, speed))
        if let color {
            return effectBase(size: 0x09, effect: 0x07, extra: [0x00, clamped, 0x01, color.r, color.g, color.b], store: store)
        }
        return effectBase(size: 0x06, effect: 0x07, extra: [0x00, clamped, 0x00], store: store)
    }

    public static func applyCustomFrame() -> RazerReport {
        RazerReport.make(
            transactionID: RazerDeviceID.effectTransactionID,
            dataSize: 0x0C,
            commandClass: 0x0F,
            commandID: 0x02,
            arguments: [0x00, 0x00, 0x08]
        )
    }

    public static func customRow(row: UInt8, rgb: [UInt8]) -> RazerReport {
        precondition(rgb.count == RazerDeviceID.matrixCols * 3)
        var arguments = [UInt8](repeating: 0, count: 5 + rgb.count)
        arguments[0] = 0x00
        arguments[1] = 0x00
        arguments[2] = row
        arguments[3] = 0x00
        arguments[4] = UInt8(RazerDeviceID.matrixCols - 1)
        for (index, value) in rgb.enumerated() {
            arguments[5 + index] = value
        }
        return RazerReport.make(
            transactionID: RazerDeviceID.customRowTransactionID,
            dataSize: 0x47,
            commandClass: 0x0F,
            commandID: 0x03,
            arguments: arguments
        )
    }

    private static func effectBase(size: UInt8, effect: UInt8, extra: [UInt8], store: UInt8) -> RazerReport {
        var arguments: [UInt8] = [store, RazerDeviceID.backlightLED, effect]
        arguments.append(contentsOf: extra)
        return RazerReport.make(
            transactionID: RazerDeviceID.effectTransactionID,
            dataSize: size,
            commandClass: 0x0F,
            commandID: 0x02,
            arguments: arguments
        )
    }
}
