import Foundation

// MARK: - Calendar dates

/// A day of the calendar, without a time or a time zone: the daily challenge changes at local midnight
/// and is the same for everyone who reads the same date.
struct DailyDate: Codable, Hashable, Comparable {
    var year: Int
    var month: Int
    var day: Int

    init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = clamp(month, 1, 12)
        self.day = clamp(day, 1, 31)
    }

    init(_ components: DateComponents) {
        self.init(year: components.year ?? 2026, month: components.month ?? 1, day: components.day ?? 1)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(year: c.lenient(.year, or: 2026), month: c.lenient(.month, or: 1), day: c.lenient(.day, or: 1))
    }

    var components: DateComponents { DateComponents(year: year, month: month, day: day) }

    /// Days since 1 January 1970 in the proleptic Gregorian calendar. Consecutive dates differ by one,
    /// across months, years and leap days, with no calendar object involved.
    var dayNumber: Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let dayOfYear = (153 * (month + (month > 2 ? -3 : 9)) + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    static func < (a: DailyDate, b: DailyDate) -> Bool { a.dayNumber < b.dayNumber }
}

// MARK: - Match of the Day

enum DailyScenarioKind: String, Codable, CaseIterable {
    /// A goal down with ten minutes left.
    case trailingLate
    /// Level with twenty minutes left and a man short.
    case holdWithTen
    case shootout
    /// Away from home, a goal up and a man short.
    case protectLeadAway
    /// Goalless with a quarter of an hour left; two goals are needed.
    case twoLateGoals
    case twoGoalComeback
    /// A whole match as a small club against one of the giants.
    case giantKilling
    /// A goal up against a stronger side: win without conceding again.
    case shutOut
    /// Level after ninety minutes, with extra time and penalties ahead.
    case extraTime
    /// The second half against ten men: win by two.
    case winByTwo

    var titleKey: String { "ch.daily.\(rawValue)" }
    var descriptionKey: String { "ch.daily.\(rawValue).body" }
}

enum DailyGoal: Codable, Hashable {
    case win
    case avoidDefeat
    case winShootout
    /// Goals the user's side has to score from the moment the scenario starts.
    case scoreGoals(Int)
    /// Win without letting in another goal.
    case winWithoutConceding
    case winByMargin(Int)

    var text: KeyedText {
        switch self {
        case .win: return KeyedText("ch.goal.win")
        case .avoidDefeat: return KeyedText("ch.goal.avoidDefeat")
        case .winShootout: return KeyedText("ch.goal.winShootout")
        case .scoreGoals(let n): return KeyedText("ch.goal.scoreGoals", [.number(n)])
        case .winWithoutConceding: return KeyedText("ch.goal.winWithoutConceding")
        case .winByMargin(let n): return KeyedText("ch.goal.winByMargin", [.number(n)])
        }
    }

    static let allKeys = ["ch.goal.win", "ch.goal.avoidDefeat", "ch.goal.winShootout", "ch.goal.scoreGoals",
                          "ch.goal.winWithoutConceding", "ch.goal.winByMargin"]
}

/// The scenario of one calendar day. Built from the date alone, so it is the same on every device.
struct DailyChallenge: Codable, Hashable {
    var date: DailyDate
    var kind: DailyScenarioKind
    var home: MatchTeamSetup
    var away: MatchTeamSetup
    var stadium: Stadium
    /// 0 when the user plays the home side, 1 for the away side.
    var userSide: Int
    var scenario: MatchScenario
    var goal: DailyGoal
    var rules: MatchRules
    var weather: Weather
    var timeOfDay: TimeOfDay
    var seed: UInt64

    var userTeam: MatchTeamSetup { userSide == 0 ? home : away }
    var opponent: MatchTeamSetup { userSide == 0 ? away : home }
    var title: KeyedText { KeyedText(kind.titleKey) }
    var description: KeyedText { KeyedText(kind.descriptionKey, [.text(userTeam.name), .text(opponent.name)]) }

    static func seed(for date: DailyDate) -> UInt64 {
        stableHash("match-of-the-day-\(date.year)-\(date.month)-\(date.day)")
    }

    /// Every kind comes round once in each run of as many days as there are kinds, in an order that
    /// changes from run to run.
    static func kind(for date: DailyDate) -> DailyScenarioKind {
        var kinds = DailyScenarioKind.allCases
        let number = date.dayNumber
        let count = kinds.count
        let run = number >= 0 ? number / count : (number - count + 1) / count
        var rng = SeededRandom(seed: stableHash("match-of-the-day-run-\(run)"))
        rng.shuffle(&kinds)
        return kinds[number - run * count]
    }

    static func make(for date: DateComponents, world: World) -> DailyChallenge {
        make(for: DailyDate(date), world: world)
    }

    static func make(for date: DailyDate, world: World) -> DailyChallenge {
        let kind = DailyChallenge.kind(for: date)
        var rng = SeededRandom(seed: seed(for: date))
        let clubs = world.clubs.sorted { $0.id < $1.id }
        let byReputation = clubs.sorted { ($0.reputation, $0.id) < ($1.reputation, $1.id) }

        // The user's club first, then an opponent of the strength the scenario calls for.
        var userSide = rng.chance(0.5) ? 0 : 1
        let mine: Club
        var rivals: [Club]
        switch kind {
        case .giantKilling:
            mine = rng.pick(Array(byReputation.prefix(max(1, clubs.count / 3))))
            rivals = Array(byReputation.suffix(8))
        case .shutOut:
            mine = rng.pick(clubs)
            rivals = clubs.filter { (5...20).contains($0.reputation - mine.reputation) }
        default:
            mine = rng.pick(clubs)
            rivals = clubs.filter { abs($0.reputation - mine.reputation) <= 8 }
        }
        rivals.removeAll { $0.id == mine.id }
        if rivals.isEmpty { rivals = clubs.filter { $0.id != mine.id } }
        let rival = rivals.isEmpty ? mine : rng.pick(rivals)
        if kind == .protectLeadAway { userSide = 1 }

        var rules = MatchRules()
        var goal = DailyGoal.win
        // Written from the user's point of view, then turned round for whichever side he plays.
        var minute = 0, userGoals = 0, rivalGoals = 0, userSentOff = 0, rivalSentOff = 0
        var startWithShootout = false
        switch kind {
        case .trailingLate:
            minute = 80
            userGoals = rng.int(0...1)
            rivalGoals = userGoals + 1
            goal = .avoidDefeat
        case .holdWithTen:
            minute = 70
            userGoals = rng.int(0...1)
            rivalGoals = userGoals
            userSentOff = 1
            goal = .avoidDefeat
        case .shootout:
            minute = 120
            userGoals = rng.int(0...2)
            rivalGoals = userGoals
            startWithShootout = true
            rules.shootout = true
            goal = .winShootout
        case .protectLeadAway:
            minute = 65
            userGoals = 1
            userSentOff = 1
            goal = .win
        case .twoLateGoals:
            minute = 75
            goal = .scoreGoals(2)
        case .twoGoalComeback:
            minute = 55
            rivalGoals = 2
            goal = .avoidDefeat
        case .giantKilling:
            goal = .avoidDefeat
        case .shutOut:
            minute = 60
            userGoals = 1
            goal = .winWithoutConceding
        case .extraTime:
            minute = 90
            userGoals = rng.int(0...1)
            rivalGoals = userGoals
            rules.extraTime = true
            rules.shootout = true
            goal = .win
        case .winByTwo:
            minute = 45
            rivalSentOff = 1
            goal = .winByMargin(2)
        }
        let scenario = MatchScenario(homeGoals: userSide == 0 ? userGoals : rivalGoals,
                                     awayGoals: userSide == 0 ? rivalGoals : userGoals, minute: minute,
                                     homeSentOff: userSide == 0 ? userSentOff : rivalSentOff,
                                     awaySentOff: userSide == 0 ? rivalSentOff : userSentOff,
                                     startWithShootout: startWithShootout)

        let homeClub = userSide == 0 ? mine : rival
        let awayClub = userSide == 0 ? rival : mine
        let teams = world.matchTeams(home: homeClub.id, away: awayClub.id)
        let weather: Weather = rng.chance(0.7) ? .clear : rng.pick([.rain, .fog, .snow])
        return DailyChallenge(date: date, kind: kind, home: teams.home, away: teams.away, stadium: homeClub.stadium,
                              userSide: userSide, scenario: scenario, goal: goal, rules: rules, weather: weather,
                              timeOfDay: rng.pick(TimeOfDay.allCases), seed: rng.nextUInt64())
    }

    /// Whether this result meets the day's goal. The score includes the goals the scenario started with.
    func isWon(_ result: MatchResult) -> Bool {
        let scored = userSide == 0 ? result.homeGoals : result.awayGoals
        let conceded = userSide == 0 ? result.awayGoals : result.homeGoals
        let startScored = userSide == 0 ? scenario.homeGoals : scenario.awayGoals
        let startConceded = userSide == 0 ? scenario.awayGoals : scenario.homeGoals
        switch goal {
        case .win, .winShootout: return result.winner == userSide
        case .avoidDefeat: return scored >= conceded
        case .scoreGoals(let n): return scored - startScored >= n
        case .winWithoutConceding: return conceded == startConceded && scored > conceded
        case .winByMargin(let n): return scored - conceded >= n
        }
    }

    func matchSetup(halfMinutes: Int = 6, difficulty: Difficulty = .professional) -> MatchSetup {
        var setup = MatchSetup()
        setup.home = home
        setup.away = away
        setup.rules = rules
        setup.rules.halfMinutes = halfMinutes
        setup.difficulty = difficulty
        setup.weather = weather
        setup.timeOfDay = timeOfDay
        setup.stadium = stadium
        setup.seed = seed
        setup.scenario = scenario
        setup.controllers = [ControllerSetup(team: userSide)]
        return setup
    }
}

// MARK: - Training centre

enum Medal: Int, Codable, Comparable, CaseIterable {
    case none, bronze, silver, gold

    var key: String { "ch.medal.\(self)" }

    static func < (a: Medal, b: Medal) -> Bool { a.rawValue < b.rawValue }
}

enum DrillKind: String, Codable, CaseIterable {
    case passing, slalom, shooting, freeKicks, crossing, defending, goalkeeper

    /// The playable exercise behind this drill.
    var practice: PracticeKind {
        switch self {
        case .passing: return .passing
        case .slalom: return .slalom
        case .shooting: return .shooting
        case .freeKicks: return .freeKicks
        case .crossing: return .crossing
        case .defending: return .defending
        case .goalkeeper: return .goalkeeping
        }
    }
}

/// One scored exercise of the training centre. The playable side lives with the match engine;
/// this is what it is called, how long it lasts and what each medal takes.
struct Drill: Codable, Hashable, Identifiable {
    var kind: DrillKind
    /// Points for each medal. The score is always "more is better".
    var bronze: Int
    var silver: Int
    var gold: Int
    /// A drill is either against the clock or a fixed number of attempts.
    var durationSeconds: Int?
    var attempts: Int?
    var maxScore: Int

    var id: String { kind.rawValue }
    var nameKey: String { "ch.drill.\(kind.rawValue)" }
    var instructionsKey: String { "ch.drill.\(kind.rawValue).body" }

    func medal(for score: Int) -> Medal {
        if score >= gold { return .gold }
        if score >= silver { return .silver }
        if score >= bronze { return .bronze }
        return .none
    }
}

// MARK: - Tutorial

/// What the player has to do for a tutorial step to count, in terms the match layer can measure.
enum TutorialCondition: Codable, Hashable {
    case moveDistance(metres: Double)
    case sprint(seconds: Double)
    case completePasses(Int)
    case completeThroughBalls(Int)
    case shotsOnTarget(Int)
    case winTackles(Int)
    case switchPlayer(Int)
}

/// What the match layer has counted since the current step began.
struct TutorialProgress: Codable, Hashable {
    var distance = 0.0
    var sprintSeconds = 0.0
    var passesCompleted = 0
    var throughBallsCompleted = 0
    var shotsOnTarget = 0
    var tacklesWon = 0
    var switches = 0
}

extension TutorialCondition {
    func isMet(by progress: TutorialProgress) -> Bool {
        switch self {
        case .moveDistance(let metres): return progress.distance >= metres
        case .sprint(let seconds): return progress.sprintSeconds >= seconds
        case .completePasses(let n): return progress.passesCompleted >= n
        case .completeThroughBalls(let n): return progress.throughBallsCompleted >= n
        case .shotsOnTarget(let n): return progress.shotsOnTarget >= n
        case .winTackles(let n): return progress.tacklesWon >= n
        case .switchPlayer(let n): return progress.switches >= n
        }
    }
}

struct TutorialStep: Codable, Hashable, Identifiable {
    var id: String
    var condition: TutorialCondition

    var titleKey: String { "ch.tutorial.\(id)" }
    var instructionKey: String { "ch.tutorial.\(id).body" }
}

enum Tutorial {
    /// In the order they are taught: each step builds on the one before.
    static let steps: [TutorialStep] = [
        TutorialStep(id: "move", condition: .moveDistance(metres: 40)),
        TutorialStep(id: "sprint", condition: .sprint(seconds: 4)),
        TutorialStep(id: "pass", condition: .completePasses(5)),
        TutorialStep(id: "throughBall", condition: .completeThroughBalls(2)),
        TutorialStep(id: "shoot", condition: .shotsOnTarget(3)),
        TutorialStep(id: "tackle", condition: .winTackles(2)),
        TutorialStep(id: "switchPlayer", condition: .switchPlayer(3)),
    ]

    /// Index of the first step still to be done, or nil when the tutorial is complete.
    static func nextStep(after completed: Set<String>) -> Int? {
        steps.firstIndex { !completed.contains($0.id) }
    }
}

// MARK: - Catalogue

enum Challenges {
    /// Medal marks come from the practice engine, which knows what a casual, a good and an excellent run score.
    static let drills: [Drill] = DrillKind.allCases.map { kind in
        let guide = PracticeEngine.scoreGuide(for: kind.practice)
        let timed = kind == .slalom
        return Drill(kind: kind, bronze: guide.bronze, silver: guide.silver, gold: guide.gold,
                     durationSeconds: timed ? 40 : nil, attempts: timed ? nil : (kind == .passing || kind == .shooting || kind == .goalkeeper ? 10 : 8),
                     maxScore: guide.max)
    }

    static func drill(_ id: String) -> Drill? {
        drills.first { $0.id == id }
    }

    /// For a score out of a hundred that belongs to no catalogued drill.
    static func genericMedal(for score: Int) -> Medal {
        score >= 85 ? .gold : (score >= 65 ? .silver : (score >= 40 ? .bronze : .none))
    }

    /// A penalty shootout on its own between two clubs of the world.
    static func shootoutSetup(home: Int, away: Int, world: World, userSide: Int, seed: UInt64) -> MatchSetup {
        var setup = MatchSetup()
        let teams = world.matchTeams(home: home, away: away)
        setup.home = teams.home
        setup.away = teams.away
        setup.stadium = world.club(home)?.stadium ?? Stadium()
        setup.rules.shootout = true
        setup.rules.injuries = false
        setup.seed = seed
        setup.scenario = MatchScenario(minute: 120, startWithShootout: true)
        setup.controllers = [ControllerSetup(team: clamp(userSide, 0, 1))]
        return setup
    }

    /// Every localisation key the challenges can hand to the interface.
    static var allTextKeys: [String] {
        var keys = DailyScenarioKind.allCases.flatMap { [$0.titleKey, $0.descriptionKey] }
        keys += DailyGoal.allKeys
        keys += Medal.allCases.map(\.key)
        keys += drills.flatMap { [$0.nameKey, $0.instructionsKey] }
        keys += Tutorial.steps.flatMap { [$0.titleKey, $0.instructionKey] }
        return keys
    }
}
