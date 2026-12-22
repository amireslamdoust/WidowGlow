import Foundation

public enum HardwareEffect: String, CaseIterable, Sendable, Codable {
    case off
    case `static`
    case breathing
    case spectrum
    case wave
    case reactive
    case starlight
    case custom

    public var displayName: String {
        switch self {
        case .off: return "Off"
        case .static: return "Static"
        case .breathing: return "Breathing"
        case .spectrum: return "Spectrum"
        case .wave: return "Wave"
        case .reactive: return "Reactive"
        case .starlight: return "Starlight"
        case .custom: return "Custom Frame"
        }
    }

    public var summary: String {
        switch self {
        case .off: return "Turns the backlight off for this session only."
        case .static: return "Lights every key in the static colour."
        case .breathing: return "The static colour slowly brightens and dims."
        case .spectrum: return "Every key cycles through the rainbow together."
        case .wave: return "A rainbow band travels across the keyboard."
        case .reactive: return "A pressed key flashes in the static colour, then fades."
        case .starlight: return "Random keys twinkle in the static colour."
        case .custom: return "Shows a custom per-key frame."
        }
    }

    public func report(color: RGBColor, speed: UInt8 = 0x02, store: UInt8 = RazerDeviceID.noStore) -> RazerReport {
        switch self {
        case .off:
            return RazerCommandFactory.effectNone(store: store)
        case .static:
            return RazerCommandFactory.effectStatic(color, store: store)
        case .breathing:
            return RazerCommandFactory.effectBreathing(color: color, store: store)
        case .spectrum:
            return RazerCommandFactory.effectSpectrum(store: store)
        case .wave:
            return RazerCommandFactory.effectWave(store: store)
        case .reactive:
            return RazerCommandFactory.effectReactive(speed: speed, color: color, store: store)
        case .starlight:
            return RazerCommandFactory.effectStarlight(speed: min(speed, 3), color: color, store: store)
        case .custom:
            return RazerCommandFactory.applyCustomFrame()
        }
    }
}

public enum SoftwarePattern: String, CaseIterable, Sendable, Codable {
    case rippleExplosion
    case reactiveBurst
    case crosshairLaser
    case fireworkSparks
    case keyTrail
    case typingHeatmap
    case matrixRain
    case fireEmbers
    case auroraPlasma
    case cyberpunkPulse
    case radarSweep
    case raindrops
    case knightRider

    public var displayName: String {
        switch self {
        case .rippleExplosion: return "Ripple Explosion"
        case .reactiveBurst: return "Reactive Burst"
        case .crosshairLaser: return "Crosshair Laser"
        case .fireworkSparks: return "Firework Sparks"
        case .keyTrail: return "Key Trail / Afterglow"
        case .typingHeatmap: return "Typing Heatmap"
        case .matrixRain: return "Matrix Rain"
        case .fireEmbers: return "Fire & Embers"
        case .auroraPlasma: return "Aurora / Plasma"
        case .cyberpunkPulse: return "Cyberpunk Neon Pulse"
        case .radarSweep: return "Radar Sweep"
        case .raindrops: return "Raindrops / Starburst"
        case .knightRider: return "Knight Rider Scanner"
        }
    }

    public var isReactive: Bool {
        switch self {
        case .rippleExplosion, .reactiveBurst, .crosshairLaser, .fireworkSparks, .keyTrail, .typingHeatmap:
            return true
        default:
            return false
        }
    }

    public var summary: String {
        switch self {
        case .rippleExplosion: return "A ring of accent colour races out from each key you press."
        case .reactiveBurst: return "The pressed key and its neighbours bloom, then fade to the base."
        case .crosshairLaser: return "A fading cross lights the row and column of the key you press."
        case .fireworkSparks: return "A key press throws sparks outward. Sparks also appear on their own."
        case .keyTrail: return "Recently pressed keys stay lit, then fade back to the base."
        case .typingHeatmap: return "Keys you press often glow hotter; unused keys stay dim."
        case .matrixRain: return "Accent-coloured streaks fall down each column."
        case .fireEmbers: return "A flickering fire rises from the bottom row."
        case .auroraPlasma: return "Soft colour bands drift across the keys."
        case .cyberpunkPulse: return "Neon bands slide sideways and pulse."
        case .radarSweep: return "A bright sweep rotates around the centre of the board."
        case .raindrops: return "Expanding rings appear at random keys and where you type."
        case .knightRider: return "A bright scanner slides left and right across every row."
        }
    }
}

public struct PatternConfiguration: Equatable, Sendable, Codable {
    public var pattern: SoftwarePattern
    public var baseColor: RGBColor
    public var accentColor: RGBColor
    public var rainbow: Bool
    public var speed: Double
    public var fpsCap: Int

    public init(
        pattern: SoftwarePattern = .rippleExplosion,
        baseColor: RGBColor = .red,
        accentColor: RGBColor = .cyan,
        rainbow: Bool = false,
        speed: Double = 0.55,
        fpsCap: Int = 30
    ) {
        self.pattern = pattern
        self.baseColor = baseColor
        self.accentColor = accentColor
        self.rainbow = rainbow
        self.speed = min(1, max(0.05, speed))
        self.fpsCap = min(60, max(8, fpsCap))
    }
}

public struct KeyPressEvent: Equatable, Sendable {
    public var row: Int
    public var col: Int
    public var timestamp: TimeInterval

    public init(row: Int, col: Int, timestamp: TimeInterval) {
        self.row = row
        self.col = col
        self.timestamp = timestamp
    }
}
