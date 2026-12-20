import Foundation

public enum DiagnosticColor: String, CaseIterable, Sendable {
    case red
    case green
    case blue
    case white
    case off

    public var color: RGBColor {
        switch self {
        case .red: return .red
        case .green: return .green
        case .blue: return .blue
        case .white: return .white
        case .off: return .black
        }
    }

    public var displayName: String {
        rawValue.capitalized
    }
}

public enum LEDDiagnostics {
    public static func fullBoard(_ diagnostic: DiagnosticColor) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        if diagnostic == .off {
            matrix.fill(.black)
        } else {
            matrix.fillPhysicalKeys(diagnostic.color)
        }
        return matrix
    }

    public static func isolate(
        key: KeyCap,
        color: RGBColor,
        dimSurroundings: Bool = false
    ) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        if dimSurroundings {
            matrix.fillPhysicalKeys(RGBColor(r: 8, g: 8, b: 8))
        }
        matrix[key.row, key.col] = color
        return matrix
    }

    public static func isolate(
        named name: String,
        diagnostic: DiagnosticColor,
        dimSurroundings: Bool = false
    ) throws -> KeyboardMatrix {
        guard let key = USQWERTYLayout.key(named: name) else {
            throw WidowGlowError.invalidKey(name)
        }
        return isolate(key: key, color: diagnostic.color, dimSurroundings: dimSurroundings)
    }
}
