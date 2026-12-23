import Foundation

public final class LightingApplyCoordinator: @unchecked Sendable {
    public struct Outcome: Sendable {
        public var generation: Int
        public var settings: LightingSettings
        public var errorDescription: String?
    }

    private let queue = DispatchQueue(label: "WidowGlow.lighting-apply")
    private var pending: LightingSettings?
    private var running = false
    private var generation = 0
    private var lastBrightness: Int?
    private let apply: (LightingSettings, Bool) throws -> Void
    private let completion: (Outcome) -> Void

    public init(
        apply: @escaping (LightingSettings, Bool) throws -> Void,
        completion: @escaping (Outcome) -> Void
    ) {
        self.apply = apply
        self.completion = completion
    }

    public func submit(_ settings: LightingSettings, forceBrightness: Bool = false) {
        queue.async {
            self.pending = settings
            self.generation += 1
            if forceBrightness {
                self.lastBrightness = nil
            }
            self.drainLocked()
        }
    }

    public func waitUntilIdle() {
        queue.sync {}
    }

    private func drainLocked() {
        guard !running, let settings = pending else { return }
        pending = nil
        running = true
        let currentGeneration = generation
        let sendBrightness = lastBrightness != settings.brightnessPercent
        var errorDescription: String?
        do {
            try apply(settings, sendBrightness)
            if sendBrightness {
                lastBrightness = settings.brightnessPercent
            }
        } catch {
            errorDescription = error.localizedDescription
        }
        running = false
        completion(Outcome(generation: currentGeneration, settings: settings, errorDescription: errorDescription))
        if pending != nil {
            drainLocked()
        }
    }
}
