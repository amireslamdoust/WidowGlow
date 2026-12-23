import Foundation

public struct RGBColor: Equatable, Hashable, Sendable, Codable {
    public var r: UInt8
    public var g: UInt8
    public var b: UInt8

    public init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    public init(red: Double, green: Double, blue: Double) {
        self.r = Self.channel(red)
        self.g = Self.channel(green)
        self.b = Self.channel(blue)
    }

    public static func channel(_ value: Double) -> UInt8 {
        guard value.isFinite else { return 0 }
        let scaled = (value * 255).rounded()
        if scaled <= 0 { return 0 }
        if scaled >= 255 { return 255 }
        return UInt8(scaled)
    }

    public init(hex: String) throws {
        var value = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if value.hasPrefix("#") {
            value.removeFirst()
        }
        guard value.count == 6, let parsed = UInt32(value, radix: 16) else {
            throw WidowGlowError.invalidColor(hex)
        }
        self.r = UInt8((parsed >> 16) & 0xFF)
        self.g = UInt8((parsed >> 8) & 0xFF)
        self.b = UInt8(parsed & 0xFF)
    }

    public var hexString: String {
        String(format: "#%02X%02X%02X", r, g, b)
    }

    public static let black = RGBColor(r: 0, g: 0, b: 0)
    public static let white = RGBColor(r: 255, g: 255, b: 255)
    public static let red = RGBColor(r: 255, g: 0, b: 0)
    public static let green = RGBColor(r: 0, g: 255, b: 0)
    public static let blue = RGBColor(r: 0, g: 0, b: 255)
    public static let cyan = RGBColor(r: 0, g: 255, b: 255)
    public static let magenta = RGBColor(r: 255, g: 0, b: 255)
    public static let yellow = RGBColor(r: 255, g: 255, b: 0)
    public static let orange = RGBColor(r: 255, g: 128, b: 0)

    public func scaled(by factor: Double) -> RGBColor {
        let clamped = max(0, min(1, factor))
        return RGBColor(
            r: UInt8((Double(r) * clamped).rounded()),
            g: UInt8((Double(g) * clamped).rounded()),
            b: UInt8((Double(b) * clamped).rounded())
        )
    }

    public func mixed(with other: RGBColor, amount: Double) -> RGBColor {
        let t = max(0, min(1, amount))
        return RGBColor(
            r: UInt8((Double(r) * (1 - t) + Double(other.r) * t).rounded()),
            g: UInt8((Double(g) * (1 - t) + Double(other.g) * t).rounded()),
            b: UInt8((Double(b) * (1 - t) + Double(other.b) * t).rounded())
        )
    }

    public func adding(_ other: RGBColor) -> RGBColor {
        RGBColor(
            r: UInt8(min(255, Int(r) + Int(other.r))),
            g: UInt8(min(255, Int(g) + Int(other.g))),
            b: UInt8(min(255, Int(b) + Int(other.b)))
        )
    }

    public static func hsv(h: Double, s: Double, v: Double) -> RGBColor {
        let hue = (h.truncatingRemainder(dividingBy: 360) + 360).truncatingRemainder(dividingBy: 360)
        let sat = max(0, min(1, s))
        let val = max(0, min(1, v))
        let c = val * sat
        let x = c * (1 - abs((hue / 60).truncatingRemainder(dividingBy: 2) - 1))
        let m = val - c
        let rgb: (Double, Double, Double)
        switch hue {
        case 0..<60: rgb = (c, x, 0)
        case 60..<120: rgb = (x, c, 0)
        case 120..<180: rgb = (0, c, x)
        case 180..<240: rgb = (0, x, c)
        case 240..<300: rgb = (x, 0, c)
        default: rgb = (c, 0, x)
        }
        return RGBColor(
            r: UInt8(((rgb.0 + m) * 255).rounded()),
            g: UInt8(((rgb.1 + m) * 255).rounded()),
            b: UInt8(((rgb.2 + m) * 255).rounded())
        )
    }
}

public enum WidowGlowError: Error, Equatable, LocalizedError {
    case deviceNotFound
    case deviceOpenFailed(Int32)
    case reportFailed(Int32)
    case invalidColor(String)
    case invalidKey(String)
    case invalidArgument(String)
    case notConnected

    public var errorDescription: String? {
        switch self {
        case .deviceNotFound:
            return "Razer BlackWidow V3 (1532:024E) was not found."
        case .deviceOpenFailed(let code):
            return String(format: "Unable to open the keyboard USB device (IOReturn 0x%08X).", UInt32(bitPattern: code))
        case .reportFailed(let code):
            return String(format: "USB control request failed (IOReturn 0x%08X).", UInt32(bitPattern: code))
        case .invalidColor(let value):
            return "Invalid colour '\(value)'. Use RRGGBB or #RRGGBB."
        case .invalidKey(let value):
            return "Unknown key '\(value)'."
        case .invalidArgument(let value):
            return value
        case .notConnected:
            return "The keyboard is not connected."
        }
    }
}
