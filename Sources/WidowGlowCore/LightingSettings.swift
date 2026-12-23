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
        hardwareEffect: HardwareEffect = .wave,
        staticColor: RGBColor = .red,
        pattern: PatternConfiguration = PatternConfiguration(),
        softwarePatternEnabled: Bool = false,
        presetName: String = "Wave"
    ) {
        self.brightnessPercent = min(100, max(0, brightnessPercent))
        self.hardwareEffect = hardwareEffect
        self.staticColor = staticColor
        self.pattern = pattern
        self.softwarePatternEnabled = softwarePatternEnabled
        self.presetName = presetName
    }

    public var brightnessByte: UInt8 {
        UInt8((Double(max(brightnessPercent, 1)) / 100.0 * 255.0).rounded())
    }

    public func sanitizedForLaunch() -> LightingSettings {
        var copy = self
        if copy.brightnessPercent <= 0 {
            copy.brightnessPercent = 100
        }
        if copy.hardwareEffect == .off && !copy.softwarePatternEnabled {
            copy.hardwareEffect = .wave
            copy.presetName = copy.presetName == "Default" ? "Wave" : copy.presetName
        }
        return copy
    }

    public mutating func selectStaticColor(_ color: RGBColor) {
        staticColor = color
        hardwareEffect = .static
        softwarePatternEnabled = false
        presetName = matchingPresetName ?? ""
    }

    public mutating func selectHardwareEffect(_ effect: HardwareEffect) {
        hardwareEffect = effect
        softwarePatternEnabled = false
        presetName = matchingPresetName ?? ""
    }

    public mutating func selectSoftwarePattern(_ pattern: SoftwarePattern) {
        self.pattern.pattern = pattern
        softwarePatternEnabled = true
        presetName = matchingPresetName ?? ""
    }

    public func matches(_ preset: LightingSettings) -> Bool {
        guard softwarePatternEnabled == preset.softwarePatternEnabled else { return false }
        if softwarePatternEnabled {
            return pattern.pattern == preset.pattern.pattern
                && pattern.baseColor == preset.pattern.baseColor
                && pattern.accentColor == preset.pattern.accentColor
                && pattern.rainbow == preset.pattern.rainbow
        }
        guard hardwareEffect == preset.hardwareEffect else { return false }
        if hardwareEffect == .static {
            return staticColor == preset.staticColor
        }
        return true
    }

    public var matchingPresetName: String? {
        Self.presets.first { matches($0) }?.presetName
    }

    public func sanitizedForSave() -> LightingSettings {
        var copy = self
        if copy.hardwareEffect == .off && !copy.softwarePatternEnabled {
            copy.hardwareEffect = .wave
        }
        if copy.brightnessPercent <= 0 {
            copy.brightnessPercent = 100
        }
        return copy
    }

    public static let presets: [LightingSettings] = [
        LightingSettings(brightnessPercent: 100, hardwareEffect: .wave, softwarePatternEnabled: false, presetName: "Wave"),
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
    public static let currentVersion = 2
    private let defaults: UserDefaults
    private let key = "WidowGlow.LightingSettings"
    private let versionKey = "WidowGlow.LightingSettingsVersion"
    private let waveStoredKey = "WidowGlow.PersistentWaveStored"

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    public func load() -> LightingSettings {
        migrateIfNeeded()
        guard let data = defaults.data(forKey: key) else {
            return LightingSettings()
        }
        let decoded = (try? JSONDecoder().decode(LightingSettings.self, from: data)) ?? LightingSettings()
        return decoded.sanitizedForLaunch()
    }

    public func save(_ settings: LightingSettings) {
        let stored = settings.sanitizedForSave()
        if let data = try? JSONEncoder().encode(stored) {
            defaults.set(data, forKey: key)
            defaults.set(Self.currentVersion, forKey: versionKey)
        }
    }

    public var persistentWaveStored: Bool {
        get { defaults.bool(forKey: waveStoredKey) }
        set { defaults.set(newValue, forKey: waveStoredKey) }
    }

    private func migrateIfNeeded() {
        let version = defaults.integer(forKey: versionKey)
        guard version < Self.currentVersion else { return }
        if let data = defaults.data(forKey: key),
           var decoded = try? JSONDecoder().decode(LightingSettings.self, from: data) {
            decoded.hardwareEffect = .wave
            decoded.softwarePatternEnabled = false
            decoded.presetName = "Wave"
            if decoded.brightnessPercent <= 0 {
                decoded.brightnessPercent = 100
            }
            save(decoded)
        } else {
            defaults.set(Self.currentVersion, forKey: versionKey)
        }
    }
}
