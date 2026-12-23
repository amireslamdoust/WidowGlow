import Foundation

public final class PatternEngine: @unchecked Sendable {
    private var configurationStorage: PatternConfiguration
    private let lock = NSRecursiveLock()

    public var configuration: PatternConfiguration {
        lock.lock()
        defer { lock.unlock() }
        return configurationStorage
    }
    private var events: [KeyPressEvent] = []
    private var heat: [Double]
    private var rainHeads: [Double]
    private var drops: [(row: Double, col: Double, born: TimeInterval)]
    private var sparks: [Spark]
    private var lastAmbientSpawn: TimeInterval = 0
    private var rng: UInt64

    private struct Spark {
        var row: Double
        var col: Double
        var vr: Double
        var vc: Double
        var born: TimeInterval
        var hue: Double
    }

    public init(configuration: PatternConfiguration = PatternConfiguration(), seed: UInt64 = 0xC0FFEE) {
        self.configurationStorage = configuration
        self.heat = Array(repeating: 0, count: KeyboardMatrix.cellCount)
        self.rainHeads = (0..<KeyboardMatrix.cols).map { Double(($0 * 7) % KeyboardMatrix.rows) }
        self.drops = []
        self.sparks = []
        self.rng = seed == 0 ? 0xC0FFEE : seed
    }

    public func updateConfiguration(_ configuration: PatternConfiguration) {
        lock.lock()
        defer { lock.unlock() }
        self.configurationStorage = configuration
    }

    public func registerKeyPress(row: Int, col: Int, at time: TimeInterval) {
        lock.lock()
        defer { lock.unlock() }
        guard KeyboardMatrix.isValid(row: row, col: col) else { return }
        events.append(KeyPressEvent(row: row, col: col, timestamp: time))
        let index = row * KeyboardMatrix.cols + col
        heat[index] = min(1.0, heat[index] + 0.35)
        if configuration.pattern == .fireworkSparks {
            spawnFirework(row: row, col: col, at: time)
        }
        if events.count > 256 {
            events.removeFirst(events.count - 256)
        }
    }

    public func render(at time: TimeInterval) -> KeyboardMatrix {
        lock.lock()
        defer { lock.unlock() }
        prune(before: time)
        decayHeat()
        let frame: KeyboardMatrix
        switch configuration.pattern {
        case .rippleExplosion:
            frame = renderRipple(at: time)
        case .reactiveBurst:
            frame = renderReactiveBurst(at: time)
        case .crosshairLaser:
            frame = renderCrosshair(at: time)
        case .fireworkSparks:
            frame = renderFireworks(at: time)
        case .keyTrail:
            frame = renderTrail(at: time)
        case .typingHeatmap:
            frame = renderHeatmap()
        case .matrixRain:
            frame = renderMatrixRain(at: time)
        case .fireEmbers:
            frame = renderFire(at: time)
        case .auroraPlasma:
            frame = renderPlasma(at: time)
        case .cyberpunkPulse:
            frame = renderCyberpunk(at: time)
        case .radarSweep:
            frame = renderRadar(at: time)
        case .raindrops:
            frame = renderRaindrops(at: time)
        case .knightRider:
            frame = renderKnightRider(at: time)
        }
        return ensureVisibleBase(frame)
    }

    private func ensureVisibleBase(_ matrix: KeyboardMatrix) -> KeyboardMatrix {
        var lit = matrix
        let floor = visibleBaseColor()
        for row in 0..<KeyboardMatrix.rows {
            for col in 0..<KeyboardMatrix.cols {
                let color = lit[row, col]
                if Int(color.r) + Int(color.g) + Int(color.b) < 36 {
                    lit[row, col] = floor
                }
            }
        }
        return lit
    }

    private func visibleBaseColor() -> RGBColor {
        if configuration.baseColor == .black {
            return RGBColor(r: 28, g: 28, b: 28)
        }
        return configuration.baseColor.scaled(by: 0.28)
    }

    private func prune(before time: TimeInterval) {
        events.removeAll { time - $0.timestamp > 4.0 }
        sparks.removeAll { time - $0.born > 1.4 }
        drops.removeAll { time - $0.born > 1.8 }
    }

    private func decayHeat() {
        for index in heat.indices {
            heat[index] *= 0.985
            if heat[index] < 0.01 {
                heat[index] = 0
            }
        }
    }

    private func accent(for index: Int, time: TimeInterval, fallback: RGBColor) -> RGBColor {
        if configuration.rainbow {
            let hue = (Double(index) * 17 + time * 80 * configuration.speed).truncatingRemainder(dividingBy: 360)
            return RGBColor.hsv(h: hue, s: 1, v: 1)
        }
        return fallback
    }

    private func renderRipple(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        matrix.fill(configuration.baseColor)
        let speed = 7.0 + configuration.speed * 18.0
        for event in events {
            let age = time - event.timestamp
            guard age >= 0 else { continue }
            let radius = age * speed
            let fade = max(0, 1.0 - age / 1.8)
            guard fade > 0 else { continue }
            for row in 0..<KeyboardMatrix.rows {
                for col in 0..<KeyboardMatrix.cols {
                    let dr = Double(row - event.row)
                    let dc = Double(col - event.col) * 0.55
                    let distance = (dr * dr + dc * dc).squareRoot()
                    let ring = abs(distance - radius)
                    var intensity = 0.0
                    if ring < 1.35 {
                        intensity = (1.0 - ring / 1.35) * fade
                    } else if distance < radius && distance > radius - 2.4 {
                        intensity = 0.35 * fade * (1.0 - (radius - distance) / 2.4)
                    }
                    if distance < 0.9 {
                        intensity = max(intensity, fade)
                    }
                    if intensity > 0 {
                        let wave = configuration.rainbow
                            ? RGBColor.hsv(h: Double((row * 22 + col) * 17) + time * 80, s: 1, v: 1)
                            : configuration.accentColor.mixed(with: .white, amount: 0.35)
                        matrix[row, col] = matrix[row, col].mixed(with: wave, amount: min(1, intensity))
                    }
                }
            }
        }
        return matrix
    }

    private func renderReactiveBurst(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        matrix.fill(configuration.baseColor)
        let lifetime = 0.55 + (1.0 - configuration.speed) * 0.45
        let maxRadius = 3.2 + configuration.speed * 0.8
        for event in events {
            let age = time - event.timestamp
            guard age >= 0, age < lifetime else { continue }
            let progress = age / lifetime
            let fade = max(0, 1.0 - progress)
            let radius = 0.4 + progress * maxRadius
            for row in 0..<KeyboardMatrix.rows {
                for col in 0..<KeyboardMatrix.cols {
                    let dr = Double(row - event.row)
                    let dc = Double(col - event.col) * 0.55
                    let distance = (dr * dr + dc * dc).squareRoot()
                    guard distance <= radius + 0.85 else { continue }
                    let bloom = max(0, 1.0 - distance / (radius + 0.85))
                    var intensity = bloom * fade
                    if distance < 0.7 {
                        intensity = max(intensity, min(1, 0.55 + fade * 0.45))
                    }
                    let burst = configuration.rainbow
                        ? RGBColor.hsv(h: Double((row * 22 + col) * 19) + age * 140, s: 1, v: 1)
                        : configuration.accentColor.mixed(with: .white, amount: distance < 0.7 ? 0.55 : 0.25)
                    matrix[row, col] = matrix[row, col].mixed(with: burst, amount: min(1, intensity))
                }
            }
        }
        return matrix
    }

    private func renderCrosshair(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
            matrix.fill(configuration.baseColor.scaled(by: 0.18))
        for event in events {
            let age = time - event.timestamp
            let fade = max(0, 1.0 - age / 0.85)
            guard fade > 0 else { continue }
            let color = accent(for: event.row * 22 + event.col, time: time, fallback: configuration.accentColor).scaled(by: fade)
            for col in 0..<KeyboardMatrix.cols {
                matrix[event.row, col] = matrix[event.row, col].adding(color)
            }
            for row in 0..<KeyboardMatrix.rows {
                matrix[row, event.col] = matrix[row, event.col].adding(color)
            }
        }
        return matrix
    }

    private func spawnFirework(row: Int, col: Int, at time: TimeInterval) {
        for i in 0..<10 {
            let angle = Double(i) / 10.0 * Double.pi * 2
            sparks.append(
                Spark(
                    row: Double(row),
                    col: Double(col),
                    vr: sin(angle) * (1.4 + configuration.speed),
                    vc: cos(angle) * (2.2 + configuration.speed * 2),
                    born: time,
                    hue: Double(i) * 36
                )
            )
        }
    }

    private func renderFireworks(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        matrix.fill(configuration.baseColor.scaled(by: 0.12))
        if events.isEmpty && sparks.isEmpty && time - lastAmbientSpawn > 0.9 {
            lastAmbientSpawn = time
            let key = USQWERTYLayout.keys[Int(nextRandom() % UInt64(USQWERTYLayout.keys.count))]
            spawnFirework(row: key.row, col: key.col, at: time)
        }
        for spark in sparks {
            let age = time - spark.born
            let row = Int((spark.row + spark.vr * age).rounded())
            let col = Int((spark.col + spark.vc * age).rounded())
            guard KeyboardMatrix.isValid(row: row, col: col) else { continue }
            let fade = max(0, 1.0 - age / 1.2)
            let color: RGBColor
            if configuration.rainbow {
                color = RGBColor.hsv(h: spark.hue + age * 80, s: 1, v: fade)
            } else {
                color = configuration.accentColor.scaled(by: fade)
            }
            matrix[row, col] = matrix[row, col].adding(color)
        }
        return matrix
    }

    private func renderTrail(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        matrix.fill(configuration.baseColor.scaled(by: 0.15))
        for event in events {
            let age = time - event.timestamp
            let fade = max(0, 1.0 - age / (0.4 + configuration.speed))
            guard fade > 0 else { continue }
            let color = accent(for: event.row * 22 + event.col, time: time, fallback: configuration.accentColor).scaled(by: fade)
            matrix[event.row, event.col] = color
        }
        return matrix
    }

    private func renderHeatmap() -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        for row in 0..<KeyboardMatrix.rows {
            for col in 0..<KeyboardMatrix.cols {
                let value = heat[row * KeyboardMatrix.cols + col]
                let cold = configuration.baseColor.scaled(by: 0.12)
                let hot = configuration.rainbow
                    ? RGBColor.hsv(h: (1 - value) * 240, s: 1, v: 0.3 + value * 0.7)
                    : configuration.accentColor
                matrix[row, col] = cold.mixed(with: hot, amount: value)
            }
        }
        return matrix
    }

    private func renderMatrixRain(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        let speed = 2.0 + configuration.speed * 8.0
        for col in 0..<KeyboardMatrix.cols {
            rainHeads[col] += 0.08 * speed * 0.016 * 60
            if rainHeads[col] > Double(KeyboardMatrix.rows + 4) {
                rainHeads[col] = -Double(nextRandom() % 4)
            }
            let head = rainHeads[col]
            for row in 0..<KeyboardMatrix.rows {
                let dist = head - Double(row)
                if dist >= 0 && dist < 4.5 {
                    let intensity = max(0, 1.0 - dist / 4.5)
                    let color = configuration.rainbow
                        ? RGBColor.hsv(h: Double(col) * 16 + time * 40, s: 1, v: intensity)
                        : configuration.accentColor.scaled(by: intensity)
                    matrix[row, col] = color
                } else {
                    matrix[row, col] = configuration.baseColor.scaled(by: 0.08)
                }
            }
        }
        return matrix
    }

    private func renderFire(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        for row in 0..<KeyboardMatrix.rows {
            for col in 0..<KeyboardMatrix.cols {
                let n = noise(x: Double(col) * 0.37, y: Double(row) * 0.8 - time * (1.5 + configuration.speed * 3))
                let height = 1.0 - Double(row) / Double(KeyboardMatrix.rows - 1)
                let heatValue = max(0, min(1, n * 0.75 + height * 0.55))
                let color: RGBColor
                if configuration.rainbow {
                    color = RGBColor.hsv(h: 20 + heatValue * 40, s: 1, v: heatValue)
                } else {
                    let ember = RGBColor(r: 255, g: UInt8(40 + heatValue * 140), b: UInt8(heatValue * 20))
                    color = configuration.baseColor.scaled(by: 0.2).mixed(with: ember.mixed(with: configuration.accentColor, amount: 0.25), amount: heatValue)
                }
                matrix[row, col] = color
            }
        }
        return matrix
    }

    private func renderPlasma(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        let t = time * (0.6 + configuration.speed * 1.8)
        for row in 0..<KeyboardMatrix.rows {
            for col in 0..<KeyboardMatrix.cols {
                let x = Double(col)
                let y = Double(row)
                let v = sin(x * 0.35 + t) + sin(y * 0.7 - t * 0.8) + sin((x + y) * 0.25 + t * 0.5)
                let n = (v + 3) / 6
                let color: RGBColor
                if configuration.rainbow {
                    color = RGBColor.hsv(h: n * 360, s: 0.85, v: 0.35 + n * 0.65)
                } else {
                    color = configuration.baseColor.mixed(with: configuration.accentColor, amount: n)
                }
                matrix[row, col] = color
            }
        }
        return matrix
    }

    private func renderCyberpunk(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        let pulse = 0.45 + 0.55 * (0.5 + 0.5 * sin(time * (2 + configuration.speed * 6)))
        for row in 0..<KeyboardMatrix.rows {
            for col in 0..<KeyboardMatrix.cols {
                let band = (col + Int(time * (4 + configuration.speed * 10))) % 6
                let neon = band < 2 ? configuration.accentColor : configuration.baseColor
                let color = configuration.rainbow
                    ? RGBColor.hsv(h: Double(col * 14) + time * 50, s: 1, v: pulse)
                    : neon.scaled(by: pulse)
                matrix[row, col] = color
            }
        }
        return matrix
    }

    private func renderRadar(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        matrix.fill(configuration.baseColor.scaled(by: 0.12))
        let angle = time * (0.8 + configuration.speed * 2.4)
        let cx = Double(KeyboardMatrix.cols - 1) / 2
        let cy = Double(KeyboardMatrix.rows - 1) / 2
        for row in 0..<KeyboardMatrix.rows {
            for col in 0..<KeyboardMatrix.cols {
                let dx = Double(col) - cx
                let dy = (Double(row) - cy) * 1.8
                var theta = atan2(dy, dx)
                if theta < 0 { theta += Double.pi * 2 }
                var delta = abs(theta - angle.truncatingRemainder(dividingBy: Double.pi * 2))
                delta = min(delta, Double.pi * 2 - delta)
                if delta < 0.35 {
                    let intensity = 1.0 - delta / 0.35
                    let color = accent(for: row * 22 + col, time: time, fallback: configuration.accentColor).scaled(by: intensity)
                    matrix[row, col] = color
                }
            }
        }
        return matrix
    }

    private func renderRaindrops(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        matrix.fill(configuration.baseColor.scaled(by: 0.16))
        if time - lastAmbientSpawn > max(0.12, 0.45 - configuration.speed * 0.3) {
            lastAmbientSpawn = time
            drops.append((
                row: Double(nextRandom() % UInt64(KeyboardMatrix.rows)),
                col: Double(nextRandom() % UInt64(KeyboardMatrix.cols)),
                born: time
            ))
        }
        for event in events where time - event.timestamp < 0.05 {
            drops.append((row: Double(event.row), col: Double(event.col), born: event.timestamp))
        }
        for drop in drops {
            let age = time - drop.born
            let radius = age * (4 + configuration.speed * 8)
            let fade = max(0, 1 - age / 1.4)
            for row in 0..<KeyboardMatrix.rows {
                for col in 0..<KeyboardMatrix.cols {
                    let dr = Double(row) - drop.row
                    let dc = (Double(col) - drop.col) * 0.55
                    let dist = (dr * dr + dc * dc).squareRoot()
                    if abs(dist - radius) < 0.9 {
                        let color = accent(for: row * 22 + col, time: time, fallback: configuration.accentColor).scaled(by: fade)
                        matrix[row, col] = matrix[row, col].adding(color)
                    }
                }
            }
        }
        return matrix
    }

    private func renderKnightRider(at time: TimeInterval) -> KeyboardMatrix {
        var matrix = KeyboardMatrix()
        matrix.fill(configuration.baseColor.scaled(by: 0.08))
        let span = Double(KeyboardMatrix.cols - 1)
        let cycle = time * (0.6 + configuration.speed * 1.8)
        let triangle = abs(cycle.truncatingRemainder(dividingBy: 2) - 1)
        let head = triangle * span
        for row in 0..<KeyboardMatrix.rows {
            for col in 0..<KeyboardMatrix.cols {
                let dist = abs(Double(col) - head)
                if dist < 3.2 {
                    let intensity = 1.0 - dist / 3.2
                    let color = accent(for: col, time: time, fallback: configuration.accentColor).scaled(by: intensity)
                    matrix[row, col] = color
                }
            }
        }
        return matrix
    }

    private func nextRandom() -> UInt64 {
        rng = rng &* 6364136223846793005 &+ 1
        return rng
    }

    private func noise(x: Double, y: Double) -> Double {
        let n = sin(x * 12.9898 + y * 78.233) * 43758.5453
        return n - floor(n)
    }
}
