import Foundation

enum PracticeKind: String, Codable, CaseIterable {
    case passing, slalom, shooting, freeKicks, crossing, defending, goalkeeping, tutorial
    /// A kickabout in front of goal with no clock and nothing to beat: it only ends when the user leaves.
    case freePlay

    /// The kinds that run to an end and give a score.
    static let scored: [PracticeKind] = allCases.filter { $0 != .freePlay }
}

/// The lessons of the playable tutorial, in the order they are taught.
enum PracticeTutorialStep: String, Codable, CaseIterable {
    case move, sprint, pass, throughBall, shoot, tackle, switchPlayer
}

/// What the tutorial is asking for right now. The screen turns the step into words.
struct PracticePrompt: Hashable {
    var step: PracticeTutorialStep
    /// 0...1 towards completing the step.
    var progress: Double
}

/// Something a drill wants drawn on the pitch.
struct PracticeTarget: Hashable {
    enum Kind: String, Codable {
        /// Circle on the grass the ball has to reach.
        case zone
        /// Circle the user has to play from: leaving it with the ball voids the attempt.
        case area
        /// Two cones `radius` either side of `position`, across `angle`.
        case gate
        /// Rectangle in the goal mouth, `radius` wide and `rise` high either side of its centre.
        case goalZone
        /// Ring under a player (`player`) or on a spot.
        case marker
    }

    var kind: Kind
    /// Centre, in pitch metres.
    var position: Vec2
    /// Half-width on the ground, in metres.
    var radius: Double
    /// Height of the centre above the grass. Zero for everything but goal zones.
    var height = 0.0
    /// Half-height. Zero for everything but goal zones.
    var rise = 0.0
    /// Direction of travel through a gate, in radians.
    var angle = 0.0
    /// What hitting it is worth, when it has a value of its own.
    var points = 0
    /// Match player the target follows, if any.
    var player: Int?
    /// The one to go for now.
    var isActive = true
    var isHit = false
    /// A gate that was run past.
    var isMissed = false

    /// The two cones of a gate.
    var posts: (Vec2, Vec2) {
        let across = Vec2(angle: angle).perpendicular * radius
        return (position + across, position - across)
    }
}

/// Why an attempt ended the way it did. The screen maps each case to a line of feedback.
enum PracticeOutcome: String, Codable, CaseIterable {
    // Passing
    case passReceived, passDeflected, passMissed
    // Slalom
    case gate, gateSkipped, ballLost, courseCompleted
    // Shooting and free kicks
    case goalTopCorner, goalLowCorner, goal, saved, offTarget, blocked
    // Crossing
    case crossGoal, crossOnTarget, crossMet, crossMissed, wrongKick
    // Defending
    case tackleWon, interception, heldUp, forcedOut, forcedWide, foul, shotConceded
    // Goalkeeping
    case caught, parried
    // Shared
    case goalConceded, leftArea, timeOut, stepDone
}

enum PracticeEvent: Hashable {
    /// Something the wrapped match raised: kicks, bounces, saves. Sound and effects react as in a match.
    case match(MatchEvent)
    case attemptStarted(Int)
    case scored(points: Int, at: Vec2, outcome: PracticeOutcome)
    /// Points taken away during a timed run.
    case penalty(points: Int, outcome: PracticeOutcome)
    case missed(PracticeOutcome)
    case stepCompleted(PracticeTutorialStep)
    case finished(score: Int)
}

/// Raw scores a run is measured against. Medals are awarded elsewhere from these.
struct PracticeScoreGuide: Hashable {
    var bronze: Int
    var silver: Int
    var gold: Int
    var max: Int
}

/// Who takes part in a drill, as indices into the match's player list.
struct PracticeCast: Hashable {
    var user = 0
    var homeKeeper = 0
    var mates: [Int] = []
    var awayKeeper = 0
    var rivals: [Int] = []
}

enum PracticeStage: String, Codable {
    /// Waiting for the user (or the scripted shooter) to play the ball.
    case ready
    /// The decisive ball has been played and its outcome is awaited.
    case flight
    /// The result is left on show for a moment before the next attempt.
    case pause
}

/// Scratch values of the attempt in progress. Reset whenever a new one is laid out.
struct PracticeScene {
    /// Where the ball starts.
    var spot = Vec2.zero
    /// Centre of the receiving zone, which may be moving between two points.
    var zone = Vec2.zero
    var zoneA = Vec2.zero
    var zoneB = Vec2.zero
    var zoneSpeed = 0.0
    var zoneForward = true
    /// Seconds into the attempt at which the ball was played.
    var kickTime = 0.0
    /// Ball position before the step being observed.
    var ballBefore = Vec3.zero
    /// Where the ball last crossed a goal line: y across the goal, z above the grass.
    var crossing: Vec2?
    /// The helper has met the cross, or the keeper has got a hand to the shot.
    var touched = false
    var touchTime = 0.0
    /// Fouls the user's side had given away before the attempt.
    var fouls = 0
    var nextGate = 0
    var ballLost = false
    /// Wind-up before a scripted shot.
    var delay = 0.0
    var shotAsked = false
    var side = 1.0
    var travelled = 0.0
    var lastUserPos = Vec2.zero
    /// Team-mate or opponent the step is about.
    var marked: Int?
    /// The tutorial has seen the right button used and is waiting for the ball to arrive.
    var kicked = false
    /// The last kick was the one the step asks for.
    var rightKick = false
}
