import Foundation

public struct LightingSettings: Equatable, Sendable, Codable {
    public var brightnessPercent: Int
    public var hardwareEffect: HardwareEffect
    public var staticColor: RGBColor
    public var pattern: PatternConfiguration
    public var softwarePatternEnabled: Bool
    public var presetName: String

    public init(
        brightnessPercent: Int = 100,
        hardwareEffect: HardwareEffect = .spectrum,
        staticColor: RGBColor = .red,
        pattern: PatternConfiguration = PatternConfiguration(),
        softwarePatternEnabled: Bool = false,
        presetName: String = "Default"
    ) {
        self.brightnessPercent = min(100, max(0, brightnessPercent))
        self.hardwareEffect = hardwareEffect
        self.staticColor = staticColor
        self.pattern = pattern
        self.softwarePatternEnabled = softwarePatternEnabled
        self.presetName = presetName
    }

    public var brightnessByte: UInt8 {
        UInt8((Double(brightnessPercent) / 100.0 * 255.0).rounded())
    }

    public static let presets: [LightingSettings] = [
        LightingSettings(brightnessPercent: 100, hardwareEffect: .spectrum, softwarePatternEnabled: false, presetName: "Spectrum"),
        LightingSettings(brightnessPercent: 100, hardwareEffect: .static, staticColor: .red, softwarePatternEnabled: false, presetName: "Static Red"),
        LightingSettings(
            brightnessPercent: 100,
            softwarePatternEnabled: true,
            presetName: "Ripple Red"
        ),
        LightingSettings(
            brightnessPercent: 100,
            pattern: PatternConfiguration(pattern: .reactiveBurst, baseColor: .red, accentColor: .white, rainbow: false, speed: 0.6, fpsCap: 30),
            softwarePatternEnabled: true,
            presetName: "Reactive Burst"
        ),
        LightingSettings(
            brightnessPercent: 90,
            pattern: PatternConfiguration(pattern: .matrixRain, baseColor: .black, accentColor: .green, rainbow: false, speed: 0.6, fpsCap: 30),
            softwarePatternEnabled: true,
            presetName: "Matrix Rain"
        ),
        LightingSettings(
            brightnessPercent: 85,
            pattern: PatternConfiguration(pattern: .cyberpunkPulse, baseColor: RGBColor(r: 255, g: 0, b: 128), accentColor: .cyan, rainbow: false, speed: 0.5, fpsCap: 30),
            softwarePatternEnabled: true,
            presetName: "Neon Pulse"
        )
    ]
}

public final class SettingsStore {
    public static let shared = SettingsStore()
    private let defaults: UserDefaults
    private let key = "WidowGlow.LightingSettings"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> LightingSettings {
        guard let data = defaults.data(forKey: key) else {
            return LightingSettings()
        }
        return (try? JSONDecoder().decode(LightingSettings.self, from: data)) ?? LightingSettings()
    }

    public func save(_ settings: LightingSettings) {
        if let data = try? JSONEncoder().encode(settings) {
            defaults.set(data, forKey: key)
        }
    }
}
