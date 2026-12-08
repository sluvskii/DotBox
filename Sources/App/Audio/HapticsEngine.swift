import CoreHaptics
import Foundation
import UIKit

/// CoreHaptics patterns for every tactile moment, with a UIKit feedback
/// fallback for devices (and simulators) without a Taptic Engine.
@MainActor
final class HapticsEngine {

    enum Cue {
        case hover
        case rotate
        case flip
        case snap
        case error
        case victory
    }

    var isEnabled: Bool = true

    private var engine: CHHapticEngine?
    private let supportsHaptics = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    private lazy var lightImpact = UIImpactFeedbackGenerator(style: .light)
    private lazy var mediumImpact = UIImpactFeedbackGenerator(style: .medium)
    private lazy var rigidImpact = UIImpactFeedbackGenerator(style: .rigid)
    private lazy var notification = UINotificationFeedbackGenerator()

    func prepare() {
        guard isEnabled else { return }
        guard supportsHaptics else {
            lightImpact.prepare()
            mediumImpact.prepare()
            rigidImpact.prepare()
            return
        }
        guard engine == nil else { return }
        do {
            let engine = try CHHapticEngine()
            engine.playsHapticsOnly = true
            engine.isAutoShutdownEnabled = true
            engine.stoppedHandler = { [weak self] _ in
                Task { @MainActor in self?.engine = nil }
            }
            engine.resetHandler = { [weak self] in
                Task { @MainActor in
                    try? self?.engine?.start()
                }
            }
            try engine.start()
            self.engine = engine
        } catch {
            engine = nil
        }
    }

    func play(_ cue: Cue) {
        guard isEnabled else { return }
        guard supportsHaptics else {
            playFallback(cue)
            return
        }
        prepare()
        guard let engine else {
            playFallback(cue)
            return
        }
        do {
            let pattern = try makePattern(for: cue)
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: CHHapticTimeImmediate)
        } catch {
            playFallback(cue)
        }
    }

    func stop() {
        engine?.stop(completionHandler: nil)
        engine = nil
    }

    // MARK: - Patterns

    private func makePattern(for cue: Cue) throws -> CHHapticPattern {
        switch cue {
        case .hover:
            return try CHHapticPattern(events: [transient(time: 0, intensity: 0.22, sharpness: 0.45)], parameters: [])

        case .rotate:
            return try CHHapticPattern(events: [transient(time: 0, intensity: 0.45, sharpness: 0.65)], parameters: [])

        case .flip:
            return try CHHapticPattern(
                events: [
                    transient(time: 0, intensity: 0.42, sharpness: 0.40),
                    transient(time: 0.16, intensity: 0.58, sharpness: 0.70),
                ],
                parameters: []
            )

        case .snap:
            return try CHHapticPattern(
                events: [
                    transient(time: 0, intensity: 0.95, sharpness: 0.85),
                    continuous(time: 0.01, duration: 0.07, intensity: 0.35, sharpness: 0.30),
                ],
                parameters: []
            )

        case .error:
            return try CHHapticPattern(
                events: [
                    transient(time: 0, intensity: 0.65, sharpness: 0.18),
                    transient(time: 0.09, intensity: 0.50, sharpness: 0.14),
                ],
                parameters: []
            )

        case .victory:
            var events: [CHHapticEvent] = [
                continuous(time: 0, duration: 0.42, intensity: 0.35, sharpness: 0.25)
            ]
            let beats: [(Double, Float)] = [(0.00, 0.55), (0.12, 0.65), (0.24, 0.75), (0.36, 0.95), (0.56, 0.80)]
            for beat in beats {
                events.append(transient(time: beat.0, intensity: beat.1, sharpness: 0.55))
            }
            return try CHHapticPattern(events: events, parameters: [])
        }
    }

    private func transient(time: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticTransient,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: time
        )
    }

    private func continuous(time: TimeInterval, duration: TimeInterval, intensity: Float, sharpness: Float) -> CHHapticEvent {
        CHHapticEvent(
            eventType: .hapticContinuous,
            parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ],
            relativeTime: time,
            duration: duration
        )
    }

    private func playFallback(_ cue: Cue) {
        switch cue {
        case .hover:
            lightImpact.impactOccurred(intensity: 0.4)
        case .rotate:
            lightImpact.impactOccurred(intensity: 0.7)
        case .flip:
            mediumImpact.impactOccurred(intensity: 0.8)
        case .snap:
            rigidImpact.impactOccurred(intensity: 1.0)
        case .error:
            notification.notificationOccurred(.warning)
        case .victory:
            notification.notificationOccurred(.success)
        }
    }
}
