import Foundation

// MARK: - Setup

enum Difficulty: Int, Codable, CaseIterable {
    case beginner, amateur, professional, worldClass, legend

    /// Seconds an AI player needs before reacting to something new.
    var reaction: Double { [0.55, 0.4, 0.28, 0.2, 0.14][rawValue] }
    /// 0...1: how often the AI picks its best option instead of a merely decent one.
    var decisionQuality: Double { [0.35, 0.55, 0.75, 0.88, 0.97][rawValue] }
    /// Multiplier on how eagerly the AI closes down the ball.
    var pressAggression: Double { [0.6, 0.8, 1.0, 1.12, 1.25][rawValue] }
}

enum RefereeProfile: String, Codable, CaseIterable {
    case lenient, balanced, strict

    /// Severity (0...1) above which contact is whistled.
    var foulThreshold: Double {
        switch self {
        case .lenient: return 0.5
        case .balanced: return 0.4
        case .strict: return 0.31
        }
    }

    var yellowThreshold: Double {
        switch self {
        case .lenient: return 0.8
        case .balanced: return 0.7
        case .strict: return 0.6
        }
    }

    var redThreshold: Double {
        switch self {
        case .lenient: return 0.97
        case .balanced: return 0.93
        case .strict: return 0.88
        }
    }
}

enum AssistLevel: String, Codable, CaseIterable {
    case assisted, semi, manual
}

enum AutoSwitch: String, Codable, CaseIterable {
    case always, airBalls, never
}

struct MatchRules: Codable, Hashable {
    /// Real minutes each half lasts.
    var halfMinutes = 6
    var extraTime = false
    var shootout = false
    var injuries = true
    var offside = true
    var neutralBoots = false
    var substitutions = 5
    var substitutionWindows = 3

    var halfSeconds: Double { Double(halfMinutes) * 60 }
}

struct MatchTeamSetup: Codable, Hashable {
    var clubID = -1
    var name = ""
    var shortName = ""
    var kit = Kit()
    var keeperKit = Kit(pattern: .plain, primary: RGB(0x2FBF71), secondary: RGB(0x0A0A0F), shorts: RGB(0x2FBF71), socks: RGB(0x2FBF71))
    var crest = Crest()
    var tactic = Tactic()
    /// Eleven players in formation slot order (slot 0 is the goalkeeper).
    var starters: [Player] = []
    var bench: [Player] = []
}

/// Who a controller plays for. `lockedPlayerID` pins it to one footballer (player career).
struct ControllerSetup: Codable, Hashable {
    var team = 0
    var lockedPlayerID: Int?
    var passAssist: AssistLevel = .assisted
    var shotAssist: AssistLevel = .assisted
    var autoSwitch: AutoSwitch = .always
    var twoButton = false
}

/// A match that does not start at 0-0 in the first minute (daily challenges, resumed matches).
struct MatchScenario: Codable, Hashable {
    var homeGoals = 0
    var awayGoals = 0
    /// Match minute to start from.
    var minute = 0
    var homeSentOff = 0
    var awaySentOff = 0
    var startWithShootout = false
}

struct MatchSetup: Codable, Hashable {
    var home = MatchTeamSetup()
    var away = MatchTeamSetup()
    var rules = MatchRules()
    var difficulty: Difficulty = .professional
    var referee: RefereeProfile = .balanced
    var weather: Weather = .clear
    var timeOfDay: TimeOfDay = .night
    var stadium = Stadium()
    var seed: UInt64 = 1
    var controllers: [ControllerSetup] = []
    var scenario: MatchScenario?
    /// Label of the competition, already resolved by the caller. Empty for a friendly.
    var competition = ""
    /// Goals each side brings from the first leg, when this match is the second leg of a tie.
    var aggregate: AggregateScore?
}

struct AggregateScore: Codable, Hashable {
    var home = 0
    var away = 0
}

// MARK: - Input

/// What one controller is asking for during one simulation step.
struct PadInput: Codable, Hashable {
    var move = Vec2.zero
    var sprint = false
    var modifier = false
    /// Pass with the ball; press the carrier without it.
    var pass = false
    /// Through ball with the ball; slide tackle without it.
    var through = false
    /// Lofted pass or cross with the ball; keeper rush without it.
    var lob = false
    /// Shot with the ball; standing tackle without it.
    var shoot = false
    var switchPlayer = false
    var callPress = false
    var slide = false
    /// Flick of the right stick or a swipe: a skill move in that direction.
    var skill = Vec2.zero

    static let idle = PadInput()
}

// MARK: - Players in a match

enum PlayerAction: String, Codable {
    case none
    case kick           // swinging at the ball
    case tackle         // standing tackle lunge
    case slide          // slide tackle
    case recover        // getting back up or regaining balance
    case stumble        // knocked off stride
    case down           // on the ground after a foul or an injury
    case jump           // going up for a header
    case dive           // goalkeeper dive
    case hold           // goalkeeper with the ball in his hands
    case skill          // skill move in progress
    case shield         // body between ball and opponent
    case celebrate
    case throwIn
}

enum KickKind: String, Codable {
    case pass, through, lob, cross, lowCross, shot, finesse, chip, clearance, header, throwIn, goalKick, penalty, freeKick
}

enum SkillMove: String, Codable, CaseIterable {
    case stepOver, nutmeg, roulette, stop
}

/// A controller's last change of player: by the button (`from`, `to`, `tick`), so that a second press moves on
/// down the list and the man chosen is left alone for a while, and by the game (`autoTick`), so that it does not
/// change its mind twice in a second.
struct SwitchNote: Codable, Hashable {
    var from = -1
    var to = -1
    var tick = -100_000
    var autoTick = -100_000
}

struct KickIntent: Codable, Hashable {
    var kind: KickKind
    /// Unit direction the player is aiming.
    var direction: Vec2
    /// 0...1 from how long the button was held.
    var power: Double
    var targetIndex: Int?
    var targetPoint: Vec2?
    /// Seconds the intent stays valid while the player reaches the ball.
    var patience = 0.8
    /// The passer runs on after the pass (one-two).
    var runOn = false
    /// Height to aim for at the goal line, for shots.
    var height: Double?
    /// Side spin to put on the ball, -1...1.
    var curl = 0.0

    init(kind: KickKind, direction: Vec2, power: Double, targetIndex: Int? = nil, targetPoint: Vec2? = nil) {
        self.kind = kind
        self.direction = direction
        self.power = power
        self.targetIndex = targetIndex
        self.targetPoint = targetPoint
    }
}

enum AIRole: String, Codable {
    case hold, chase, press, mark, cover, support, run, width, carrier, keeper, restart, wall, celebrate, receive
}

struct PlayerMatchStats: Codable, Hashable {
    var goals = 0
    var assists = 0
    var shots = 0
    var shotsOnTarget = 0
    var passes = 0
    var passesCompleted = 0
    var keyPasses = 0
    var tackles = 0
    var tacklesWon = 0
    var interceptions = 0
    var fouls = 0
    var fouled = 0
    var saves = 0
    var turnovers = 0
    var touches = 0
    var distance = 0.0
    var rating = 6.0
    var minutes = 0.0
}

struct MatchPlayer: Codable, Hashable {
    var index: Int
    var team: Int
    var playerID: Int
    var name: String
    var number: Int
    var naturalPosition: Position
    var attributes: Attributes
    var appearance: Appearance
    var foot: Foot
    var boot: Int
    var effects: BootEffects
    var age: Int

    /// Formation slot, or -1 on the bench.
    var slot = -1
    var onPitch = false
    var hasPlayed = false
    var sentOff = false
    var subbedOff = false
    var injured = false
    var yellowCards = 0

    var pos = Vec2.zero
    var vel = Vec2.zero
    var facing = 0.0
    /// Height above the ground while jumping or diving.
    var height = 0.0

    /// Short-term sprint energy, 0...1.
    var energy = 1.0
    /// Match fitness, 0...1. Falls slowly all game and caps how far energy recovers.
    var condition = 1.0

    var action: PlayerAction = .none
    var actionTime = 0.0
    var actionDuration = 0.0
    var actionDirection = Vec2.zero
    var actionHit = false
    var skill: SkillMove?
    var intent: KickIntent?
    var intentAge = 0.0
    var charge = 0.0
    var charging: KickKind?
    var touchCooldown = 0.0
    /// Direction the player wants to take the ball in, scaled by effort (0 = stand on it).
    var carry = Vec2.zero

    // AI
    var role: AIRole = .hold
    var target = Vec2.zero
    /// 0 = walk, 1 = full sprint.
    var effort = 0.5
    var faceTarget: Vec2?
    var markIndex: Int?
    var decisionTimer = 0.0
    var reactionTimer = 0.0
    var runTimer = 0.0

    var stats = PlayerMatchStats()

    var isKeeper: Bool { slot == 0 }
    var isBusy: Bool {
        switch action {
        case .none, .shield, .hold: return false
        default: return true
        }
    }
    var canAct: Bool { onPitch && !isBusy }
}

// MARK: - Team state

enum TeamPhase: String, Codable {
    case buildUp, positional, counter, highPress, midBlock, lowBlock, transition, setPiece
}

struct ShotRecord: Codable, Hashable {
    var team: Int
    var player: Int
    var position: Vec2
    var xg: Double
    var onTarget: Bool
    var goal: Bool
    var minute: Int
}

struct TeamMatchStats: Codable, Hashable {
    var goals = 0
    var shots = 0
    var shotsOnTarget = 0
    var xg = 0.0
    var passes = 0
    var passesCompleted = 0
    var fouls = 0
    var corners = 0
    var offsides = 0
    var yellowCards = 0
    var redCards = 0
    var possessionTicks = 0
    var saves = 0
    var tackles = 0
}

struct TeamState: Codable, Hashable {
    var name: String
    var shortName: String
    var clubID: Int
    var kit: Kit
    var keeperKit: Kit
    var crest: Crest
    var tactic: Tactic
    var phase: TeamPhase = .midBlock
    var phaseTime = 0.0
    var stats = TeamMatchStats()
    var substitutionsMade = 0
    var windowsUsed = 0
    var extraSubstitutionGranted = false
    /// Indices in `MatchState.players` of this team's squad.
    var squad: [Int] = []
    var shootoutGoals = 0
    var shootoutTaken = 0
    var shootoutOrder: [Int] = []
    /// Human request for a second presser.
    var extraPress = 0.0
    var thinkTimer = 0.0
    /// Offside line this team's attackers play against, as the team sees the pitch.
    var offsideLine = 0.0
    /// A locked human player asking for the ball, and how.
    var requestedReceiver: Int?
    var requestKind: KickKind?
    var requestTimer = 0.0
    var keeperRush = 0.0
}

// MARK: - Restarts and phases

enum RestartKind: String, Codable {
    case kickOff, throwIn, goalKick, corner, freeKick, indirectFreeKick, penalty, dropBall
}

struct Restart: Codable, Hashable {
    var kind: RestartKind
    var team: Int
    var spot: Vec2
    var taker: Int
    /// Seconds since the players were set.
    var elapsed = 0.0
    /// Time at which an AI taker plays the ball.
    var aiDelay = 1.6
    /// Aim state for human takers of free kicks and penalties.
    var aim = Vec2.zero
    var aimPhase = 0.0
    var curl = 0.0
    var charge = 0.0
    var stutter = false
    /// Players standing in the defensive wall.
    var wall: [Int] = []
}

enum MatchPhase: String, Codable {
    /// Ball in play.
    case play
    /// Whistle gone, waiting a moment before players are set for the restart.
    case dead
    /// Players set, waiting for the taker.
    case restart
    /// After a goal: celebration, then back to the centre circle.
    case goal
    case halfTime
    /// End of a period that is followed by extra time or a shootout.
    case periodBreak
    case shootout
    case finished
}

enum PeriodKind: Int, Codable {
    case firstHalf = 1, secondHalf, extraFirst, extraSecond, shootout

    var regulationSeconds: Double {
        switch self {
        case .firstHalf, .secondHalf: return 45 * 60
        case .extraFirst, .extraSecond: return 15 * 60
        case .shootout: return 0
        }
    }

    var startMinute: Int {
        switch self {
        case .firstHalf: return 0
        case .secondHalf: return 45
        case .extraFirst: return 90
        case .extraSecond: return 105
        case .shootout: return 120
        }
    }
}

struct PendingCard: Codable, Hashable {
    var player: Int
    var red: Bool
}

struct Advantage: Codable, Hashable {
    var team: Int
    var spot: Vec2
    var remaining: Double
    var foul: FoulRecord
}

struct FoulRecord: Codable, Hashable {
    var by: Int
    var on: Int
    var spot: Vec2
    var severity: Double
    var penalty: Bool
    var deniedGoal: Bool
    var indirect = false
}

struct OffsideWatch: Codable, Hashable {
    /// Players who were in an offside position when the ball was played.
    var players: [Int]
    var team: Int
    /// Positions at the moment of the pass, for the replay line.
    var lineX: Double
    var spotByPlayer: [Vec2]
}

struct PendingSubstitution: Codable, Hashable {
    var team: Int
    var off: Int
    var on: Int
}

enum ShootoutStage: String, Codable {
    case setup, aiming, flight, result
}

struct Shootout: Codable, Hashable {
    var stage: ShootoutStage = .setup
    var kickingTeam = 0
    var round = 0
    var timer = 0.0
    var taker = -1
    var keeper = -1
    var history: [[Bool]] = [[], []]
    var decided = false
    /// Which end the kicks are taken at: +1 or -1.
    var end = 1.0
}

// MARK: - Events

enum WhistleKind: String, Codable {
    case short, long, fullTime
}

enum CardKind: String, Codable {
    case yellow, secondYellow, red
}

enum RatingReason: String, Codable {
    case goal, assist, keyPass, pass, badPass, tackle, interception, lostBall, shotOnTarget, shotOff,
         save, foul, card, positioning, dribble, cleanSheet, conceded, clearance
}

enum MatchEvent: Codable, Hashable {
    case periodStarted(PeriodKind)
    case kick(player: Int, kind: KickKind, speed: Double)
    case bounce(speed: Double)
    case post(speed: Double)
    case net
    case goal(team: Int, scorer: Int, assist: Int?, ownGoal: Bool, minute: Int)
    case shot(player: Int, xg: Double, onTarget: Bool)
    case save(keeper: Int, difficulty: Double, held: Bool)
    case tackle(player: Int, won: Bool, sliding: Bool)
    case collision(a: Int, b: Int, force: Double)
    case foul(by: Int, on: Int, severity: Double)
    case advantage(team: Int)
    case advantageOver
    case card(player: Int, kind: CardKind)
    case offside(player: Int, lineX: Double)
    case restart(kind: RestartKind, team: Int)
    case whistle(WhistleKind)
    case substitution(team: Int, off: Int, on: Int)
    case injury(player: Int)
    case halfTime
    case fullTime
    case possession(team: Int)
    case controlChanged(controller: Int, player: Int)
    case rating(player: Int, delta: Double, reason: RatingReason)
    case skill(player: Int, move: SkillMove)
    case shootoutKick(team: Int, player: Int, scored: Bool)
    case shootoutWon(team: Int)
    case nearMiss(team: Int)
    case added(minutes: Int)
}

// MARK: - Result

struct PlayerMatchLine: Codable, Hashable {
    var playerID: Int
    var team: Int
    var name: String
    var position: Position
    var played: Bool
    var stats: PlayerMatchStats
    var yellowCards: Int
    var sentOff: Bool
    var injured: Bool
    var conditionLeft: Double
}

struct GoalRecord: Codable, Hashable {
    var team: Int
    var scorerID: Int
    var scorerName: String
    var assistID: Int?
    var minute: Int
    var ownGoal: Bool
    var penalty: Bool
}

struct MatchResult: Codable, Hashable {
    var homeGoals = 0
    var awayGoals = 0
    var homeShootout: Int?
    var awayShootout: Int?
    var wentToExtraTime = false
    var goals: [GoalRecord] = []
    var homeStats = TeamMatchStats()
    var awayStats = TeamMatchStats()
    var lines: [PlayerMatchLine] = []
    var shots: [ShotRecord] = []
    var playerOfTheMatchID = -1

    /// 0 home win, 1 away win, nil for a draw (shootouts included).
    var winner: Int? {
        if homeGoals != awayGoals { return homeGoals > awayGoals ? 0 : 1 }
        if let h = homeShootout, let a = awayShootout, h != a { return h > a ? 0 : 1 }
        return nil
    }

    func possession(of team: Int) -> Double {
        let total = homeStats.possessionTicks + awayStats.possessionTicks
        guard total > 0 else { return 0.5 }
        return Double(team == 0 ? homeStats.possessionTicks : awayStats.possessionTicks) / Double(total)
    }
}

// MARK: - State

struct MatchState: Codable, Hashable {
    var setup: MatchSetup
    var random: SeededRandom
    var ball = Ball()
    var players: [MatchPlayer] = []
    var teams: [TeamState] = []

    var phase: MatchPhase = .restart
    var period: PeriodKind = .firstHalf
    /// Seconds of match time elapsed in the current period.
    var clock = 0.0
    /// Added time for the current period, in match seconds. Set once regulation is up.
    var addedTime: Double?
    var stoppage = 0.0
    var tick = 0
    var phaseTimer = 0.0

    /// +1 when the home team attacks towards +x in this period.
    var homeDirection = 1.0

    var restart: Restart?
    var pendingRestart: Restart?
    var advantage: Advantage?
    var pendingCards: [PendingCard] = []
    var offsideWatch: OffsideWatch?

    /// Player who last touched the ball, and the one before from the same sequence.
    var lastTouch: Int?
    var previousTouch: Int?
    /// Player currently in control of the ball, if any.
    var owner: Int?
    var possessionTeam: Int?
    /// Who the last pass was meant for.
    var receiver: Int?
    var passOrigin: Vec2?
    var passer: Int?
    var lastKickKind: KickKind?
    var lastKickWasShot = false
    var shotTeam: Int?
    var shotTimer = 0.0
    var looseTime = 0.0
    /// Seconds since a pass left a boot, until the next touch of any kind. Nil when the last touch was not
    /// a pass, and in matches saved before this was kept.
    var passAge: Double?
    /// What each controller last did about its selection. Optional, as matches saved earlier do not carry it.
    var switchNotes: [Int: SwitchNote]?
    /// Seconds a stoppage has been held while a replaced player walks off. Nil when no change is under way.
    var changeClock: Double?
    var restartImmunity = 0.0
    var lastRestartKind: RestartKind?
    var firstTouchAfterRestart = false

    /// One entry per controller: the index of the player it steers.
    var controlled: [Int] = []
    var inputs: [PadInput] = []
    var previousInputs: [PadInput] = []

    var shots: [ShotRecord] = []
    var goals: [GoalRecord] = []
    var shootout: Shootout?
    var wentToExtraTime = false
    var scorer: Int?
    /// 0...1: how threatening the current move is. Drives the crowd.
    var danger = 0.0
    var kickoffTeam = 0
    var firstKickoffTeam = 0
    var pendingSubstitutions: [PendingSubstitution] = []
    /// The ball as it was when the AI's sampled path was last worked out.
    var pathBall = Ball()

    func direction(of team: Int) -> Double { team == 0 ? homeDirection : -homeDirection }

    var minute: Int {
        let m = period.startMinute + Int(clock / 60)
        return m
    }

    /// Clock as the scoreboard shows it, with added time in a second field.
    var displayClock: (minutes: Int, seconds: Int, added: Int) {
        let limit = period.regulationSeconds
        let shown = min(clock, limit)
        let total = Double(period.startMinute * 60) + shown
        let extra = clock > limit ? Int((clock - limit) / 60) + 1 : 0
        return (Int(total) / 60, Int(total) % 60, extra)
    }

    func score(_ team: Int) -> Int { teams[team].stats.goals }
}
