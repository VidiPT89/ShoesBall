import CoreHaptics
import Foundation

enum HapticEvent {
    case light
    case kick(power: Double)
    case collision
    case post
    case goal
    case heartbeat
    case selection
}

/// Plays short haptic patterns on devices that have a Taptic Engine. Everywhere else it does nothing.
final class HapticsDirector {
    var enabled = true
    private var engine: CHHapticEngine?

    func prepare() {
        guard engine == nil, CHHapticEngine.capabilitiesForHardware().supportsHaptics else { return }
        do {
            let made = try CHHapticEngine()
            made.isAutoShutdownEnabled = true
            made.resetHandler = { [weak made] in try? made?.start() }
            try made.start()
            engine = made
        } catch {
            engine = nil
        }
    }

    func play(_ event: HapticEvent) {
        guard enabled, let engine else { return }
        func tap(_ intensity: Float, _ sharpness: Float, at time: TimeInterval = 0) -> CHHapticEvent {
            CHHapticEvent(eventType: .hapticTransient, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ], relativeTime: time)
        }
        func rumble(_ intensity: Float, _ sharpness: Float, at time: TimeInterval, for duration: TimeInterval) -> CHHapticEvent {
            CHHapticEvent(eventType: .hapticContinuous, parameters: [
                CHHapticEventParameter(parameterID: .hapticIntensity, value: intensity),
                CHHapticEventParameter(parameterID: .hapticSharpness, value: sharpness),
            ], relativeTime: time, duration: duration)
        }
        let events: [CHHapticEvent]
        switch event {
        case .light: events = [tap(0.4, 0.5)]
        case .selection: events = [tap(0.3, 0.8)]
        case .kick(let power): events = [tap(Float(0.45 + 0.55 * power), 0.6)]
        case .collision: events = [tap(0.8, 0.2), rumble(0.4, 0.1, at: 0.02, for: 0.12)]
        case .post: events = [tap(1, 1), tap(0.5, 0.9, at: 0.08)]
        case .goal: events = [tap(1, 0.6), rumble(0.8, 0.3, at: 0.05, for: 0.6), tap(0.9, 0.7, at: 0.75)]
        case .heartbeat: events = [tap(0.7, 0.2), tap(0.5, 0.2, at: 0.18)]
        }
        do {
            let pattern = try CHHapticPattern(events: events, parameters: [])
            try engine.start()
            try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
        } catch {
            // A haptic that fails to play is not worth interrupting the match for.
        }
    }
}
