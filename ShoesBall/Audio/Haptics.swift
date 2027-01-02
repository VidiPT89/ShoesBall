import CoreHaptics
import Foundation
import GameController

enum HapticEvent {
    case light
    case kick(power: Double)
    case collision
    case post
    case goal
    case heartbeat
    case selection
}

/// Plays short haptic patterns on devices that have a Taptic Engine, and in the hands through a controller that
/// can rumble. Everywhere else it does nothing.
final class HapticsDirector {
    var enabled = true
    private var engine: CHHapticEngine?
    private var padEngine: CHHapticEngine?
    private weak var pad: GCController?

    /// The engine of the controller in use, made again when another one takes over.
    private func controllerEngine() -> CHHapticEngine? {
        let current = InputHub.ignoresControllers ? nil : GCController.current
        if current !== pad {
            pad = current
            padEngine = current?.haptics?.createEngine(withLocality: .default)
            padEngine?.resetHandler = { [weak self] in try? self?.padEngine?.start() }
        }
        return padEngine
    }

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
        guard enabled else { return }
        let engines = [engine, controllerEngine()].compactMap { $0 }
        guard !engines.isEmpty else { return }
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
        for engine in engines {
            do {
                let pattern = try CHHapticPattern(events: events, parameters: [])
                try engine.start()
                try engine.makePlayer(with: pattern).start(atTime: CHHapticTimeImmediate)
            } catch {
                // A haptic that fails to play is not worth interrupting the match for.
            }
        }
    }
}
