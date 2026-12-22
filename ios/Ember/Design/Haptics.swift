import CoreHaptics
import UIKit

/// The app's touch vocabulary. Small things tick; approving something feels like striking a match.
@MainActor
final class Haptics {
    static let shared = Haptics()

    private var engine: CHHapticEngine?
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let firm = UIImpactFeedbackGenerator(style: .rigid)
    private let notify = UINotificationFeedbackGenerator()

    func tick() { light.impactOccurred(intensity: 0.7) }
    func press() { firm.impactOccurred() }
    func warn() { notify.notificationOccurred(.warning) }
    func fail() { notify.notificationOccurred(.error) }

    /// A scrape that catches, then settles into a glow.
    func ignite() {
        guard CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return notify.notificationOccurred(.success) }
        do {
            let engine = try engine ?? CHHapticEngine()
            self.engine = engine
            try engine.start()
            let scrape = (0..<6).map { step in
                transient(at: Double(step) * 0.035, intensity: 0.25 + Float(step) * 0.08, sharpness: 0.9)
            }
            let glow = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [.init(parameterID: .hapticIntensity, value: 0.55), .init(parameterID: .hapticSharpness, value: 0.1)],
                relativeTime: 0.26, duration: 0.5
            )
            let fade = CHHapticParameterCurve(
                parameterID: .hapticIntensityControl,
                controlPoints: [.init(relativeTime: 0.26, value: 1), .init(relativeTime: 0.76, value: 0)],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(
                events: scrape + [transient(at: 0.25, intensity: 1, sharpness: 0.5), glow], parameterCurves: [fade]
            )
            try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        } catch {
            engine = nil
            notify.notificationOccurred(.success)
        }
    }

    private func transient(at time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [.init(parameterID: .hapticIntensity, value: intensity), .init(parameterID: .hapticSharpness, value: sharpness)],
            relativeTime: time
        )
    }
}
