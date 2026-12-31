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

final class HapticsDirector {
    var enabled = true
    func prepare() {}
    func play(_ event: HapticEvent) {}
}
