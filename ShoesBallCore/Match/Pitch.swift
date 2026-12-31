import Foundation

/// Pitch geometry in metres. The centre spot is the origin, x runs goal to goal, y touchline to touchline.
enum Pitch {
    static let length = 105.0
    static let width = 68.0
    static let halfLength = 52.5
    static let halfWidth = 34.0

    static let goalHalfWidth = 3.66
    static let goalHeight = 2.44
    static let goalDepth = 2.0
    static let postRadius = 0.06

    static let penaltyAreaDepth = 16.5
    static let penaltyAreaHalfWidth = 20.16
    static let goalAreaDepth = 5.5
    static let goalAreaHalfWidth = 9.16
    static let penaltySpotDistance = 11.0
    static let centreCircleRadius = 9.15
    static let freeKickDistance = 9.15
    static let cornerArcRadius = 1.0

    static let ballRadius = 0.11

    /// Centre of the goal a team attacking in `direction` (+1 or -1) shoots at.
    static func goalCentre(attacking direction: Double) -> Vec2 {
        Vec2(halfLength * direction, 0)
    }

    static func isInside(_ p: Vec2, margin: Double = 0) -> Bool {
        abs(p.x) <= halfLength + margin && abs(p.y) <= halfWidth + margin
    }

    /// True when `p` is inside the penalty area defended by the team whose goal is at `goalSide` (+1 or -1).
    static func isInPenaltyArea(_ p: Vec2, goalSide: Double) -> Bool {
        let fromLine = halfLength - p.x * goalSide
        return fromLine >= 0 && fromLine <= penaltyAreaDepth && abs(p.y) <= penaltyAreaHalfWidth
    }

    static func isInGoalArea(_ p: Vec2, goalSide: Double) -> Bool {
        let fromLine = halfLength - p.x * goalSide
        return fromLine >= 0 && fromLine <= goalAreaDepth && abs(p.y) <= goalAreaHalfWidth
    }

    static func clampInside(_ p: Vec2, margin: Double = 0) -> Vec2 {
        Vec2(clamp(p.x, -halfLength - margin, halfLength + margin),
             clamp(p.y, -halfWidth - margin, halfWidth + margin))
    }
}

enum Weather: String, Codable, CaseIterable {
    case clear, rain, fog, snow

    /// Deceleration of a rolling ball, in m/s².
    var rollingDeceleration: Double {
        switch self {
        case .clear, .fog: return 1.6
        case .rain: return 1.1
        case .snow: return 2.3
        }
    }

    /// How much of its vertical speed the ball keeps when it bounces.
    var restitution: Double {
        switch self {
        case .clear, .fog: return 0.62
        case .rain: return 0.56
        case .snow: return 0.4
        }
    }

    /// Fraction of horizontal speed lost on a bounce.
    var bounceDrag: Double {
        switch self {
        case .clear, .fog: return 0.18
        case .rain: return 0.1
        case .snow: return 0.3
        }
    }

    /// Multiplier on how hard players can push off the ground.
    var footing: Double {
        switch self {
        case .clear, .fog: return 1
        case .rain: return 0.94
        case .snow: return 0.88
        }
    }
}

enum TimeOfDay: String, Codable, CaseIterable {
    case afternoon, sunset, night
}
