import CoreGraphics
import Foundation

/// How metres on the pitch become points in the scene: a raised side-on view, as from a camera gantry.
/// x runs along the pitch, y goes away from the camera and is squashed, height lifts things straight up.
enum Projection {
    /// Scene points per metre along the pitch.
    static let ppm: CGFloat = 16
    static let tilt: CGFloat = 0.62
    static let rise: CGFloat = 0.84
    /// Players are drawn a little larger than life so they read at match distance.
    static let figureScale: CGFloat = 1.42

    static func point(_ p: Vec2, height: Double = 0) -> CGPoint {
        CGPoint(x: CGFloat(p.x) * ppm, y: (CGFloat(p.y) * tilt + CGFloat(height) * rise) * ppm)
    }

    static func point(_ p: Vec3) -> CGPoint { point(p.xy, height: p.z) }

    /// Drawing order: things further from the camera go behind.
    static func depth(_ y: Double) -> CGFloat { 4000 - CGFloat(y) * 30 }
}

/// Everything the renderer needs to draw one player in one frame. Live play and replays both produce these.
struct RenderPlayer {
    var pos = Vec2.zero
    var facing = 0.0
    var height = 0.0
    var speed = 0.0
    /// Advances with distance covered; drives the stride.
    var stride = 0.0
    var action: PlayerAction = .none
    /// 0...1 through the current action.
    var progress = 0.0
    var actionDirection = Vec2.zero
    var onPitch = false
    var sentOff = false
    /// Sitting in the dugout.
    var seated = false
}

struct RenderFrame {
    var players: [RenderPlayer] = []
    var ball = Vec3(0, 0, Pitch.ballRadius)
    /// Total distance the ball has rolled, for its rotation.
    var ballRoll = 0.0
    var owner: Int?
    /// The team whose bench is on its feet after a goal.
    var rejoicing: Int?

    static func lerp(_ a: RenderFrame, _ b: RenderFrame, _ t: Double) -> RenderFrame {
        guard a.players.count == b.players.count else { return b }
        var out = b
        // A ball that has just been placed somewhere else must not be seen flying there.
        if a.ball.xy.distance(to: b.ball.xy) < 4 {
            out.ball = Vec3(a.ball.x + (b.ball.x - a.ball.x) * t, a.ball.y + (b.ball.y - a.ball.y) * t, a.ball.z + (b.ball.z - a.ball.z) * t)
            out.ballRoll = a.ballRoll + (b.ballRoll - a.ballRoll) * t
        }
        for i in out.players.indices {
            let p = a.players[i], q = b.players[i]
            guard p.onPitch, q.onPitch, p.pos.distance(to: q.pos) < 2 else { continue }
            out.players[i].pos = p.pos + (q.pos - p.pos) * t
            out.players[i].height = p.height + (q.height - p.height) * t
            out.players[i].stride = p.stride + (q.stride - p.stride) * t
            out.players[i].facing = p.facing + angleDelta(p.facing, q.facing) * t
        }
        return out
    }
}
