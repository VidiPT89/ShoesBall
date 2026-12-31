import Foundation

// MARK: - Match context

enum MatchMode: String, Codable, CaseIterable {
    case quickMatch, managerCareer, playerCareer, competition, dailyChallenge, shootout, training
}

/// What the result alone does not say about a match the user has just played.
struct MatchContext: Hashable {
    var mode: MatchMode = .quickMatch
    var difficulty: Difficulty = .professional
    /// When the match was finished; stored with achievements and records.
    var date = Date()
    /// The scenario the match started from, if it did not start at 0-0 in the first minute.
    var scenario: MatchScenario?
    var opponentName = ""
    var isFinal = false
    /// This match won a trophy (a final, or the match that settled a title).
    var trophyWon = false
    /// Goals the user scored straight from a free kick, counted by the match layer from its events.
    var userFreeKickGoals = 0

    init(mode: MatchMode = .quickMatch, difficulty: Difficulty = .professional, date: Date = Date(), scenario: MatchScenario? = nil,
         opponentName: String = "", isFinal: Bool = false, trophyWon: Bool = false, userFreeKickGoals: Int = 0) {
        self.mode = mode
        self.difficulty = difficulty
        self.date = date
        self.scenario = scenario
        self.opponentName = opponentName
        self.isFinal = isFinal
        self.trophyWon = trophyWon
        self.userFreeKickGoals = userFreeKickGoals
    }
}

// MARK: - Stored pieces

/// The marks a pair of boots has picked up.
struct BootUsage: Codable, Hashable {
    var matches = 0
    var goals = 0
    var assists = 0
    var trophies = 0
    /// Season years in which the pair was worn in a player career.
    var seasons: [Int] = []

    var level: Int { BootCatalog.level(forMatches: matches) }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        matches = c.lenient(.matches, or: 0)
        goals = c.lenient(.goals, or: 0)
        assists = c.lenient(.assists, or: 0)
        trophies = c.lenient(.trophies, or: 0)
        seasons = c.lenient(.seasons, or: [])
    }
}

struct AllTimeStats: Codable, Hashable {
    var matches = 0
    var matchesWatched = 0
    var wins = 0
    var draws = 0
    var losses = 0
    var goals = 0
    var goalsAgainst = 0
    var assists = 0
    var cleanSheets = 0
    var hatTricks = 0
    var penaltyGoals = 0
    var freeKickGoals = 0
    var comebacks = 0
    var lateWinners = 0
    var bigWins = 0
    var legendWins = 0
    var tenMenWins = 0
    var extraTimeWins = 0
    var shootoutsPlayed = 0
    var shootoutWins = 0
    var finalsPlayed = 0
    var finalsWon = 0
    var trophies = 0
    var seasonsCompleted = 0
    var playerOfTheMatch = 0
    var yellowCards = 0
    var redCards = 0
    var dailyCompleted = 0
    var currentUnbeatenRun = 0
    var currentWinningRun = 0
    var currentCleanSheetRun = 0
    var playerCareerMatches = 0
    var playerCareerGoals = 0
    /// Matches and wins by `MatchMode` raw value.
    var matchesByMode: [String: Int] = [:]
    var winsByMode: [String: Int] = [:]

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        matches = c.lenient(.matches, or: 0)
        matchesWatched = c.lenient(.matchesWatched, or: 0)
        wins = c.lenient(.wins, or: 0)
        draws = c.lenient(.draws, or: 0)
        losses = c.lenient(.losses, or: 0)
        goals = c.lenient(.goals, or: 0)
        goalsAgainst = c.lenient(.goalsAgainst, or: 0)
        assists = c.lenient(.assists, or: 0)
        cleanSheets = c.lenient(.cleanSheets, or: 0)
        hatTricks = c.lenient(.hatTricks, or: 0)
        penaltyGoals = c.lenient(.penaltyGoals, or: 0)
        freeKickGoals = c.lenient(.freeKickGoals, or: 0)
        comebacks = c.lenient(.comebacks, or: 0)
        lateWinners = c.lenient(.lateWinners, or: 0)
        bigWins = c.lenient(.bigWins, or: 0)
        legendWins = c.lenient(.legendWins, or: 0)
        tenMenWins = c.lenient(.tenMenWins, or: 0)
        extraTimeWins = c.lenient(.extraTimeWins, or: 0)
        shootoutsPlayed = c.lenient(.shootoutsPlayed, or: 0)
        shootoutWins = c.lenient(.shootoutWins, or: 0)
        finalsPlayed = c.lenient(.finalsPlayed, or: 0)
        finalsWon = c.lenient(.finalsWon, or: 0)
        trophies = c.lenient(.trophies, or: 0)
        seasonsCompleted = c.lenient(.seasonsCompleted, or: 0)
        playerOfTheMatch = c.lenient(.playerOfTheMatch, or: 0)
        yellowCards = c.lenient(.yellowCards, or: 0)
        redCards = c.lenient(.redCards, or: 0)
        dailyCompleted = c.lenient(.dailyCompleted, or: 0)
        currentUnbeatenRun = c.lenient(.currentUnbeatenRun, or: 0)
        currentWinningRun = c.lenient(.currentWinningRun, or: 0)
        currentCleanSheetRun = c.lenient(.currentCleanSheetRun, or: 0)
        playerCareerMatches = c.lenient(.playerCareerMatches, or: 0)
        playerCareerGoals = c.lenient(.playerCareerGoals, or: 0)
        matchesByMode = c.lenient(.matchesByMode, or: [:])
        winsByMode = c.lenient(.winsByMode, or: [:])
    }
}

enum RecordKind: String, Codable, CaseIterable {
    case biggestWin, mostGoalsInMatch, mostGoalsByPlayer, mostAssistsInMatch, biggestComeback, highestRating,
         longestUnbeatenRun, longestWinningRun, longestCleanSheetRun, bestDailyStreak

    var key: String { "pf.record.\(rawValue)" }
}

struct ProfileRecord: Codable, Hashable {
    var kind: RecordKind
    /// Goals, matches, days or a winning margin; tenths of a point for `highestRating`.
    var value: Int
    /// The score of the match the record was set in, user's side first, when there is one.
    var score: String
    var opponent: String
    var date: Date?
}

/// Changes made in the club editor. Only the fields that were edited are stored.
struct ClubOverride: Codable, Hashable {
    var name: String?
    var shortName: String?
    var homeKit: Kit?
    var awayKit: Kit?
    var crest: Crest?

    init(name: String? = nil, shortName: String? = nil, homeKit: Kit? = nil, awayKit: Kit? = nil, crest: Crest? = nil) {
        self.name = name
        self.shortName = shortName
        self.homeKit = homeKit
        self.awayKit = awayKit
        self.crest = crest
    }

    var isEmpty: Bool { name == nil && shortName == nil && homeKit == nil && awayKit == nil && crest == nil }
}

struct PlayerOverride: Codable, Hashable {
    var firstName: String?
    var lastName: String?
    var number: Int?
    var appearance: Appearance?

    init(firstName: String? = nil, lastName: String? = nil, number: Int? = nil, appearance: Appearance? = nil) {
        self.firstName = firstName
        self.lastName = lastName
        self.number = number
        self.appearance = appearance
    }

    var isEmpty: Bool { firstName == nil && lastName == nil && number == nil && appearance == nil }
}

struct BootLevelUp: Hashable {
    var bootID: Int
    var level: Int
}

/// What changed in the profile, for the interface to announce.
struct ProfileUpdate: Hashable {
    var newBoots: [Int] = []
    /// Achievement ids.
    var newAchievements: [String] = []
    var bootLevelUps: [BootLevelUp] = []
    var brokenRecords: [RecordKind] = []

    var isEmpty: Bool { newBoots.isEmpty && newAchievements.isEmpty && bootLevelUps.isEmpty && brokenRecords.isEmpty }
}

struct ProfileStatLine: Hashable {
    var key: String
    var value: Int
}

// MARK: - Profile

/// Everything that belongs to the person rather than to one save: the boot collection, all-time numbers,
/// records, achievements, training medals, the daily streak and the edits made in the editor.
struct Profile: Codable {
    static let saveKind = "profile"
    static let saveVersion = 1

    /// Ids of the boots in the locker room, in ascending order.
    var ownedBoots: [Int]
    var bootUsage: [Int: BootUsage]
    /// The pair worn in quick play.
    var equippedBoot: Int
    var stats: AllTimeStats
    /// By `RecordKind` raw value.
    var records: [String: ProfileRecord]
    /// Achievement id to the moment it was earned.
    var unlockedAchievements: [String: Date]
    var clubOverrides: [Int: ClubOverride]
    var playerOverrides: [Int: PlayerOverride]
    /// Best score per drill id.
    var drillBest: [String: Int]
    var tutorialSteps: [String]
    var lastDaily: DailyDate?
    /// Best stars earned in each classic scenario, by kind.
    var scenarioStars: [String: Int] = [:]
    /// The objectives of the current week, once the app has been opened in it.
    var weekly: WeeklyObjectives?
    var weeksCompleted = 0
    var dailyStreak: Int
    var bestDailyStreak: Int

    init() {
        ownedBoots = BootCatalog.all.filter { $0.unlock == .starter }.map(\.id)
        bootUsage = [:]
        equippedBoot = ownedBoots.first ?? 0
        stats = AllTimeStats()
        records = [:]
        unlockedAchievements = [:]
        clubOverrides = [:]
        playerOverrides = [:]
        drillBest = [:]
        tutorialSteps = []
        lastDaily = nil
        dailyStreak = 0
        bestDailyStreak = 0
    }

    init(from decoder: Decoder) throws {
        let fresh = Profile()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let boots = Set(c.lenient(.ownedBoots, or: fresh.ownedBoots)).union(fresh.ownedBoots)
        ownedBoots = boots.filter { BootCatalog.all.indices.contains($0) }.sorted()
        bootUsage = c.lenient(.bootUsage, or: [:])
        let equipped = c.lenient(.equippedBoot, or: fresh.equippedBoot)
        equippedBoot = boots.contains(equipped) ? equipped : fresh.equippedBoot
        stats = c.lenient(.stats, or: AllTimeStats())
        records = c.lenient(.records, or: [:])
        unlockedAchievements = c.lenient(.unlockedAchievements, or: [:])
        clubOverrides = c.lenient(.clubOverrides, or: [:])
        playerOverrides = c.lenient(.playerOverrides, or: [:])
        drillBest = c.lenient(.drillBest, or: [:])
        tutorialSteps = c.lenient(.tutorialSteps, or: [])
        lastDaily = c.lenient(.lastDaily, or: nil)
        scenarioStars = c.lenient(.scenarioStars, or: [:])
        weekly = c.lenient(.weekly, or: nil)
        weeksCompleted = c.lenient(.weeksCompleted, or: 0)
        dailyStreak = c.lenient(.dailyStreak, or: 0)
        bestDailyStreak = c.lenient(.bestDailyStreak, or: 0)
    }

    // MARK: Boots

    func owns(boot id: Int) -> Bool { ownedBoots.contains(id) }

    func usage(of boot: Int) -> BootUsage { bootUsage[boot] ?? BootUsage() }

    func level(of boot: Int) -> Int { usage(of: boot).level }

    @discardableResult
    mutating func equip(boot id: Int) -> Bool {
        guard owns(boot: id) else { return false }
        equippedBoot = id
        return true
    }

    /// How far the feat behind a pair of boots has come. Boots are only ever earned by playing.
    func unlockProgress(_ unlock: BootUnlock) -> (current: Int, target: Int) {
        switch unlock {
        case .starter: return (1, 1)
        case .matches(let n): return (stats.matches, n)
        case .wins(let n): return (stats.wins, n)
        case .goals(let n): return (stats.goals, n)
        case .assists(let n): return (stats.assists, n)
        case .cleanSheets(let n): return (stats.cleanSheets, n)
        case .hatTricks(let n): return (stats.hatTricks, n)
        case .trophies(let n): return (stats.trophies, n)
        case .dailyStreak(let n): return (bestDailyStreak, n)
        case .medals(let n): return (medalCount, n)
        case .shootoutWins(let n): return (stats.shootoutWins, n)
        case .seasons(let n): return (stats.seasonsCompleted, n)
        case .legendWins(let n): return (stats.legendWins, n)
        case .freeKickGoals(let n): return (stats.freeKickGoals, n)
        }
    }

    func isUnlocked(_ unlock: BootUnlock) -> Bool {
        let progress = unlockProgress(unlock)
        return progress.current >= progress.target
    }

    /// The condition of a locked pair as a sentence for the locker room.
    static func unlockText(_ unlock: BootUnlock) -> KeyedText {
        switch unlock {
        case .starter: return KeyedText("pf.unlock.starter")
        case .matches(let n): return KeyedText("pf.unlock.matches", [.number(n)])
        case .wins(let n): return KeyedText("pf.unlock.wins", [.number(n)])
        case .goals(let n): return KeyedText("pf.unlock.goals", [.number(n)])
        case .assists(let n): return KeyedText("pf.unlock.assists", [.number(n)])
        case .cleanSheets(let n): return KeyedText("pf.unlock.cleanSheets", [.number(n)])
        case .hatTricks(let n): return KeyedText("pf.unlock.hatTricks", [.number(n)])
        case .trophies(let n): return KeyedText("pf.unlock.trophies", [.number(n)])
        case .dailyStreak(let n): return KeyedText("pf.unlock.dailyStreak", [.number(n)])
        case .medals(let n): return KeyedText("pf.unlock.medals", [.number(n)])
        case .shootoutWins(let n): return KeyedText("pf.unlock.shootoutWins", [.number(n)])
        case .seasons(let n): return KeyedText("pf.unlock.seasons", [.number(n)])
        case .legendWins(let n): return KeyedText("pf.unlock.legendWins", [.number(n)])
        case .freeKickGoals(let n): return KeyedText("pf.unlock.freeKickGoals", [.number(n)])
        }
    }

    // MARK: Training centre and tutorial

    func bestScore(drill id: String) -> Int? { drillBest[id] }

    func medal(drill id: String) -> Medal {
        guard let best = drillBest[id], let drill = Challenges.drill(id) else { return .none }
        return drill.medal(for: best)
    }

    /// Medals earned across the drills: a silver counts for two, a gold for three.
    var medalCount: Int { Challenges.drills.reduce(0) { $0 + medal(drill: $1.id).rawValue } }
    var goldMedals: Int { Challenges.drills.filter { medal(drill: $0.id) == .gold }.count }

    @discardableResult
    mutating func recordDrill(_ id: String, score: Int, date: Date = Date()) -> ProfileUpdate {
        guard Challenges.drill(id) != nil else { return ProfileUpdate() }
        if score > (drillBest[id] ?? Int.min) { drillBest[id] = score }
        return settle(ProfileUpdate(), date: date)
    }

    var tutorialCompleted: Bool { Tutorial.nextStep(after: Set(tutorialSteps)) == nil }

    @discardableResult
    mutating func completeTutorialStep(_ id: String, date: Date = Date()) -> ProfileUpdate {
        guard Tutorial.steps.contains(where: { $0.id == id }), !tutorialSteps.contains(id) else { return ProfileUpdate() }
        tutorialSteps.append(id)
        return settle(ProfileUpdate(), date: date)
    }

    // MARK: Classic scenarios

    /// Keeps the best stars earned in a classic scenario. Fewer stars than before change nothing.
    @discardableResult
    mutating func completeScenario(_ kind: DailyScenarioKind, stars: Int, date: Date = Date()) -> ProfileUpdate {
        guard stars > (scenarioStars[kind.rawValue] ?? 0) else { return ProfileUpdate() }
        scenarioStars[kind.rawValue] = min(3, stars)
        return settle(ProfileUpdate(), date: date)
    }

    // MARK: Daily streak

    /// The streak as it stands on a given day: a day missed means it is gone.
    func currentDailyStreak(on date: DateComponents) -> Int {
        guard let last = lastDaily else { return 0 }
        let gap = DailyDate(date).dayNumber - last.dayNumber
        return gap == 0 || gap == 1 ? dailyStreak : 0
    }

    func hasCompletedDaily(on date: DateComponents) -> Bool {
        lastDaily == DailyDate(date)
    }

    /// Marks the challenge of that calendar day as beaten. Consecutive days build the streak, a missed day
    /// starts it again, and beating the same day twice counts once.
    @discardableResult
    mutating func completeDaily(date: DateComponents, at moment: Date = Date()) -> ProfileUpdate {
        let day = DailyDate(date)
        if let last = lastDaily {
            let gap = day.dayNumber - last.dayNumber
            // The same day again, or a clock set back: nothing to add.
            guard gap > 0 else { return ProfileUpdate() }
            dailyStreak = gap == 1 ? dailyStreak + 1 : 1
        } else {
            dailyStreak = 1
        }
        lastDaily = day
        stats.dailyCompleted += 1
        var update = ProfileUpdate()
        if dailyStreak > bestDailyStreak {
            bestDailyStreak = dailyStreak
            offer(.bestDailyStreak, value: dailyStreak, score: "", opponent: "", date: moment, to: &update)
        }
        return settle(update, date: moment)
    }

    // MARK: Matches

    /// Updates everything after a match the user took part in and returns what is new.
    /// - Parameters:
    ///   - userTeam: 0 or 1; nil when the match was only watched.
    ///   - userPlayerID: the footballer the user was locked to (player career), so that goals and assists are his own.
    ///   - bootID: the pair the user wore, if the mode has one.
    @discardableResult
    mutating func record(match result: MatchResult, userTeam: Int?, userPlayerID: Int?, bootID: Int?,
                         context: MatchContext) -> ProfileUpdate {
        var update = ProfileUpdate()
        guard let team = userTeam, team == 0 || team == 1 else {
            stats.matchesWatched += 1
            return update
        }
        let scenario = context.scenario
        let won = result.winner == team
        let lost = result.winner == 1 - team
        let wentToKicks = result.homeShootout != nil && result.awayShootout != nil
        if wentToKicks {
            stats.shootoutsPlayed += 1
            if won { stats.shootoutWins += 1 }
        }
        // A shootout on its own is not a match: no goals, no appearances for the boots.
        if scenario?.startWithShootout == true || context.mode == .shootout {
            return settle(update, date: context.date)
        }

        let scored = team == 0 ? result.homeGoals : result.awayGoals
        let conceded = team == 0 ? result.awayGoals : result.homeGoals
        let startScored = (team == 0 ? scenario?.homeGoals : scenario?.awayGoals) ?? 0
        let startConceded = (team == 0 ? scenario?.awayGoals : scenario?.homeGoals) ?? 0
        let scoredInPlay = max(0, scored - startScored)
        let fullMatch = scenario == nil || scenario == MatchScenario()
        let teamStats = team == 0 ? result.homeStats : result.awayStats
        let lines = result.lines.filter { $0.team == team && $0.played }
        let ownLine = userPlayerID.flatMap { id in lines.first { $0.playerID == id } }
        let teamGoals = result.goals.filter { $0.team == team }

        let goals: Int, assists: Int
        if userPlayerID != nil {
            goals = ownLine?.stats.goals ?? 0
            assists = ownLine?.stats.assists ?? 0
        } else {
            goals = scoredInPlay
            assists = teamGoals.filter { $0.assistID != nil && !$0.ownGoal }.count
        }
        let hatTricks = userPlayerID != nil ? (goals >= 3 ? 1 : 0) : lines.filter { $0.stats.goals >= 3 }.count
        let score = "\(scored)-\(conceded)"

        stats.matches += 1
        stats.matchesByMode[context.mode.rawValue, default: 0] += 1
        if won {
            stats.wins += 1
            stats.winsByMode[context.mode.rawValue, default: 0] += 1
        } else if lost {
            stats.losses += 1
        } else {
            stats.draws += 1
        }
        stats.goals += goals
        stats.assists += assists
        stats.goalsAgainst += max(0, conceded - startConceded)
        stats.hatTricks += hatTricks
        stats.penaltyGoals += teamGoals.filter { $0.penalty && !$0.ownGoal && (userPlayerID == nil || $0.scorerID == userPlayerID) }.count
        stats.freeKickGoals += max(0, context.userFreeKickGoals)
        if let ownLine {
            stats.yellowCards += ownLine.yellowCards
            stats.redCards += ownLine.sentOff ? 1 : 0
            if result.playerOfTheMatchID == ownLine.playerID { stats.playerOfTheMatch += 1 }
        } else if userPlayerID == nil {
            stats.yellowCards += teamStats.yellowCards
            stats.redCards += teamStats.redCards
        }
        if context.mode == .playerCareer {
            stats.playerCareerMatches += 1
            stats.playerCareerGoals += goals
        }

        // Runs. A scenario that starts late says nothing about keeping a clean sheet.
        stats.currentUnbeatenRun = lost ? 0 : stats.currentUnbeatenRun + 1
        stats.currentWinningRun = won ? stats.currentWinningRun + 1 : 0
        if fullMatch {
            if conceded == 0 {
                stats.cleanSheets += 1
                stats.currentCleanSheetRun += 1
            } else {
                stats.currentCleanSheetRun = 0
            }
        }

        if won {
            let deficit = Profile.deepestDeficit(result, team: team, scenario: scenario)
            if deficit > 0 {
                stats.comebacks += 1
                offer(.biggestComeback, value: deficit, score: score, opponent: context.opponentName, date: context.date, to: &update)
            }
            if !wentToKicks, scored - conceded == 1, let last = teamGoals.max(by: { $0.minute < $1.minute }), last.minute >= 85,
               !result.goals.contains(where: { $0.team != team && $0.minute > last.minute }) {
                stats.lateWinners += 1
            }
            if scored - conceded >= 3 { stats.bigWins += 1 }
            if context.difficulty == .legend { stats.legendWins += 1 }
            if teamStats.redCards > 0 { stats.tenMenWins += 1 }
            if result.wentToExtraTime { stats.extraTimeWins += 1 }
            if scored > conceded {
                offer(.biggestWin, value: scored - conceded, score: score, opponent: context.opponentName, date: context.date, to: &update)
            }
        }
        if context.isFinal {
            stats.finalsPlayed += 1
            if won { stats.finalsWon += 1 }
        }
        if context.trophyWon { stats.trophies += 1 }

        offer(.mostGoalsInMatch, value: scoredInPlay, score: score, opponent: context.opponentName, date: context.date, to: &update)
        let bestScorer = userPlayerID != nil ? goals : (lines.map(\.stats.goals).max() ?? 0)
        offer(.mostGoalsByPlayer, value: bestScorer, score: score, opponent: context.opponentName, date: context.date, to: &update)
        offer(.mostAssistsInMatch, value: assists, score: score, opponent: context.opponentName, date: context.date, to: &update)
        if let ownLine {
            offer(.highestRating, value: Int((ownLine.stats.rating * 10).rounded()), score: score, opponent: context.opponentName,
                  date: context.date, to: &update)
        }
        offer(.longestUnbeatenRun, value: stats.currentUnbeatenRun, score: "", opponent: "", date: context.date, to: &update)
        offer(.longestWinningRun, value: stats.currentWinningRun, score: "", opponent: "", date: context.date, to: &update)
        offer(.longestCleanSheetRun, value: stats.currentCleanSheetRun, score: "", opponent: "", date: context.date, to: &update)

        if let bootID, BootCatalog.all.indices.contains(bootID) {
            var usage = usage(of: bootID)
            let before = usage.level
            usage.matches += 1
            usage.goals += goals
            usage.assists += assists
            if context.trophyWon { usage.trophies += 1 }
            bootUsage[bootID] = usage
            if usage.level > before { update.bootLevelUps.append(BootLevelUp(bootID: bootID, level: usage.level)) }
        }
        return settle(update, date: context.date)
    }

    /// How far behind the user's side fell at its worst, counting the score the scenario started from.
    static func deepestDeficit(_ result: MatchResult, team: Int, scenario: MatchScenario?) -> Int {
        var mine = (team == 0 ? scenario?.homeGoals : scenario?.awayGoals) ?? 0
        var theirs = (team == 0 ? scenario?.awayGoals : scenario?.homeGoals) ?? 0
        var deepest = max(0, theirs - mine)
        for goal in result.goals.sorted(by: { $0.minute < $1.minute }) {
            if goal.team == team { mine += 1 } else { theirs += 1 }
            deepest = max(deepest, theirs - mine)
        }
        return deepest
    }

    /// A trophy that no single match decided, such as a league title. `bootID` is the pair worn that season.
    @discardableResult
    mutating func recordTrophy(bootID: Int? = nil, date: Date = Date()) -> ProfileUpdate {
        stats.trophies += 1
        if let bootID, BootCatalog.all.indices.contains(bootID) {
            var usage = usage(of: bootID)
            usage.trophies += 1
            bootUsage[bootID] = usage
        }
        return settle(ProfileUpdate(), date: date)
    }

    /// A career season played to its end. In a player career the boots worn keep the year.
    @discardableResult
    mutating func recordSeasonCompleted(bootID: Int? = nil, seasonYear: Int? = nil, date: Date = Date()) -> ProfileUpdate {
        stats.seasonsCompleted += 1
        if let bootID, let seasonYear, BootCatalog.all.indices.contains(bootID) {
            var usage = usage(of: bootID)
            if !usage.seasons.contains(seasonYear) { usage.seasons.append(seasonYear) }
            bootUsage[bootID] = usage
        }
        return settle(ProfileUpdate(), date: date)
    }

    // MARK: Records and achievements

    func record(_ kind: RecordKind) -> ProfileRecord? { records[kind.rawValue] }

    /// Keeps the value when it beats the record that stands.
    private mutating func offer(_ kind: RecordKind, value: Int, score: String, opponent: String, date: Date, to update: inout ProfileUpdate) {
        guard value > 0, value > (records[kind.rawValue]?.value ?? 0) else { return }
        records[kind.rawValue] = ProfileRecord(kind: kind, value: value, score: score, opponent: opponent, date: date)
        if !update.brokenRecords.contains(kind) { update.brokenRecords.append(kind) }
    }

    func value(of metric: ProfileMetric) -> Int {
        switch metric {
        case .matches: return stats.matches
        case .wins: return stats.wins
        case .goals: return stats.goals
        case .assists: return stats.assists
        case .cleanSheets: return stats.cleanSheets
        case .hatTricks: return stats.hatTricks
        case .comebacks: return stats.comebacks
        case .shootoutWins: return stats.shootoutWins
        case .lateWinners: return stats.lateWinners
        case .bigWins: return stats.bigWins
        case .legendWins: return stats.legendWins
        case .tenMenWins: return stats.tenMenWins
        case .extraTimeWins: return stats.extraTimeWins
        case .finalsWon: return stats.finalsWon
        case .trophies: return stats.trophies
        case .seasonsCompleted: return stats.seasonsCompleted
        case .dailyCompleted: return stats.dailyCompleted
        case .bestDailyStreak: return bestDailyStreak
        case .bootsOwned: return ownedBoots.count
        case .bootsAtMaxLevel: return bootUsage.values.filter { $0.level >= BootCatalog.maxLevel }.count
        case .medals: return medalCount
        case .goldMedals: return goldMedals
        case .penaltyGoals: return stats.penaltyGoals
        case .freeKickGoals: return stats.freeKickGoals
        case .tutorialCompleted: return tutorialCompleted ? 1 : 0
        case .playerCareerMatches: return stats.playerCareerMatches
        case .playerCareerGoals: return stats.playerCareerGoals
        case .managerCareerWins: return stats.winsByMode[MatchMode.managerCareer.rawValue] ?? 0
        case .competitionWins: return stats.winsByMode[MatchMode.competition.rawValue] ?? 0
        case .playerOfTheMatch: return stats.playerOfTheMatch
        case .bestUnbeatenRun: return records[RecordKind.longestUnbeatenRun.rawValue]?.value ?? 0
        case .bestWinningRun: return records[RecordKind.longestWinningRun.rawValue]?.value ?? 0
        case .edits: return clubOverrides.count + playerOverrides.count
        }
    }

    /// Every achievement with its progress, in catalogue order.
    var achievements: [Achievement] {
        AchievementCatalog.all.map { definition in
            let unlocked = unlockedAchievements[definition.id]
            let current = unlocked != nil ? definition.target : min(definition.target, value(of: definition.metric))
            return Achievement(id: definition.id, titleKey: definition.titleKey, descriptionKey: definition.descriptionKey,
                               tier: definition.tier, current: current, target: definition.target, unlockedAt: unlocked)
        }
    }

    /// Hands out the boots and achievements whose conditions are now met. Boots first, because a growing
    /// collection is itself an achievement. Nothing is ever given twice or taken back.
    private mutating func settle(_ update: ProfileUpdate, date: Date) -> ProfileUpdate {
        var update = update
        for boot in BootCatalog.all where !ownedBoots.contains(boot.id) && isUnlocked(boot.unlock) {
            ownedBoots.append(boot.id)
            update.newBoots.append(boot.id)
        }
        ownedBoots.sort()
        for definition in AchievementCatalog.all where unlockedAchievements[definition.id] == nil
            && value(of: definition.metric) >= definition.target {
            unlockedAchievements[definition.id] = date
            update.newAchievements.append(definition.id)
        }
        settleWeekly()
        return update
    }

    // MARK: Editor

    /// Stores an edit of a club; an empty override removes it.
    @discardableResult
    mutating func setOverride(_ override: ClubOverride, forClub id: Int, date: Date = Date()) -> ProfileUpdate {
        clubOverrides[id] = override.isEmpty ? nil : override
        return settle(ProfileUpdate(), date: date)
    }

    @discardableResult
    mutating func setOverride(_ override: PlayerOverride, forPlayer id: Int, date: Date = Date()) -> ProfileUpdate {
        playerOverrides[id] = override.isEmpty ? nil : override
        return settle(ProfileUpdate(), date: date)
    }

    /// Lays the user's edits over a world. Clubs and players that no longer exist are skipped.
    func apply(to world: inout World) {
        for (id, edit) in clubOverrides.sorted(by: { $0.key < $1.key }) {
            world.updateClub(id) { club in
                if let name = edit.name, !name.isEmpty { club.name = name }
                if let shortName = edit.shortName, !shortName.isEmpty { club.shortName = shortName }
                if let kit = edit.homeKit { club.homeKit = kit }
                if let kit = edit.awayKit { club.awayKit = kit }
                if let crest = edit.crest { club.crest = crest }
            }
        }
        for (id, edit) in playerOverrides.sorted(by: { $0.key < $1.key }) {
            world.updatePlayer(id) { player in
                if let name = edit.firstName, !name.isEmpty { player.firstName = name }
                if let name = edit.lastName, !name.isEmpty { player.lastName = name }
                if let number = edit.number, (1...99).contains(number) { player.number = number }
                if let appearance = edit.appearance { player.appearance = appearance }
            }
        }
    }

    // MARK: Texts

    /// The all-time numbers worth a line on the statistics screen, in display order.
    var statLines: [ProfileStatLine] {
        [("matches", stats.matches), ("wins", stats.wins), ("draws", stats.draws), ("losses", stats.losses),
         ("goals", stats.goals), ("goalsAgainst", stats.goalsAgainst), ("assists", stats.assists),
         ("cleanSheets", stats.cleanSheets), ("hatTricks", stats.hatTricks), ("penaltyGoals", stats.penaltyGoals),
         ("freeKickGoals", stats.freeKickGoals), ("comebacks", stats.comebacks), ("shootoutWins", stats.shootoutWins),
         ("trophies", stats.trophies), ("seasonsCompleted", stats.seasonsCompleted), ("dailyCompleted", stats.dailyCompleted),
         ("yellowCards", stats.yellowCards), ("redCards", stats.redCards)]
            .map { ProfileStatLine(key: "pf.stat.\($0.0)", value: $0.1) }
    }

    /// Every localisation key the profile can hand to the interface.
    static var allTextKeys: [String] {
        var keys = AchievementCatalog.all.flatMap { [$0.titleKey, $0.descriptionKey] }
        keys += AchievementTier.allCases.map(\.key)
        keys += RecordKind.allCases.map(\.key)
        keys += Profile().statLines.map(\.key)
        keys += ["starter", "matches", "wins", "goals", "assists", "cleanSheets", "hatTricks", "trophies", "dailyStreak",
                 "medals", "shootoutWins", "seasons", "legendWins", "freeKickGoals"].map { "pf.unlock.\($0)" }
        keys += BootFamily.allCases.map { "pf.family.\($0.rawValue)" }
        return keys
    }
}
