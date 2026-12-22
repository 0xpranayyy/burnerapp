import CoreHaptics
import UIKit

/// The app's touch vocabulary. One event, one feeling:
/// a tick when something steps, a scrape while a match drags, a flare when it catches.
/// Nothing plays unless a finger or a card caused it.
@MainActor
final class Haptics {
    static let shared = Haptics()

    private var engine: CHHapticEngine?
    private var scraping: CHHapticAdvancedPatternPlayer?
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let firm = UIImpactFeedbackGenerator(style: .rigid)
    private let notify = UINotificationFeedbackGenerator()
    private let isSupported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    func tick() { light.impactOccurred(intensity: 0.7) }
    func press() { firm.impactOccurred() }
    func warn() { notify.notificationOccurred(.warning) }
    func fail() { notify.notificationOccurred(.error) }

    // MARK: Matches

    /// When the flame catches in `ignite()`. Animations that go with it use the same number.
    static let catchTime = 0.25

    /// A whole strike by itself: a scrape that catches, then settles into a glow.
    func ignite() {
        let scrape = (0..<6).map { step in
            transient(at: Double(step) * 0.035, intensity: 0.25 + Float(step) * 0.08, sharpness: 0.9)
        }
        play(scrape + flare(at: Self.catchTime), curves: [fade(from: Self.catchTime + 0.01)])
    }

    /// Only the catch and the glow, for when a finger did the scraping.
    func flare() { play(flare(at: 0), curves: [fade(from: 0.01)]) }

    /// Grit under the match head for as long as it moves. `speed` runs from 0 to 1.
    func scrape(speed: Double) {
        if scraping == nil { startScraping() }
        let level = Float(min(max(speed, 0), 1))
        try? scraping?.sendParameters([
            CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: level, relativeTime: 0),
            CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: level * 0.3, relativeTime: 0),
        ], atTime: CHHapticTimeImmediate)
    }

    func stopScraping() {
        try? scraping?.stop(atTime: CHHapticTimeImmediate)
        scraping = nil
    }

    // MARK: Engine

    private func running() throws -> CHHapticEngine {
        if let engine {
            try engine.start()
            return engine
        }
        let engine = try CHHapticEngine()
        engine.playsHapticsOnly = true
        engine.isAutoShutdownEnabled = true
        // The system can drop the engine, for example during a call. The next haptic then builds a new one.
        engine.resetHandler = { Task { @MainActor in Haptics.shared.forget() } }
        try engine.start()
        self.engine = engine
        return engine
    }

    private func forget() {
        engine = nil
        scraping = nil
    }

    private func startScraping() {
        guard isSupported else { return }
        do {
            let grit = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [.init(parameterID: .hapticIntensity, value: 0.7), .init(parameterID: .hapticSharpness, value: 0.65)],
                relativeTime: 0, duration: 30
            )
            let player = try running().makeAdvancedPlayer(with: CHHapticPattern(events: [grit], parameterCurves: []))
            try player.start(atTime: CHHapticTimeImmediate)
            scraping = player
        } catch {
            forget()
        }
    }

    private func play(_ events: [CHHapticEvent], curves: [CHHapticParameterCurve]) {
        guard isSupported else { return }
        do {
            let pattern = try CHHapticPattern(events: events, parameterCurves: curves)
            try running().makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        } catch {
            forget()
            notify.notificationOccurred(.success)
        }
    }

    private func flare(at time: TimeInterval) -> [CHHapticEvent] {
        [
            transient(at: time, intensity: 1, sharpness: 0.5),
            CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [.init(parameterID: .hapticIntensity, value: 0.55), .init(parameterID: .hapticSharpness, value: 0.1)],
                relativeTime: time + 0.01, duration: 0.5
            ),
        ]
    }

    private func fade(from time: TimeInterval) -> CHHapticParameterCurve {
        CHHapticParameterCurve(
            parameterID: .hapticIntensityControl,
            controlPoints: [.init(relativeTime: time, value: 1), .init(relativeTime: time + 0.5, value: 0)],
            relativeTime: 0
        )
    }

    private func transient(at time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [.init(parameterID: .hapticIntensity, value: intensity), .init(parameterID: .hapticSharpness, value: sharpness)],
            relativeTime: time
        )
    }
}
