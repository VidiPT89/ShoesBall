import Foundation

enum CareerStatus: String, Codable {
    case employed, sacked
}

/// What the season has brought the user's club so far.
struct CareerRecord: Codable, Hashable {
    var played = 0
    var won = 0
    var drawn = 0
    var lost = 0
    var goalsFor = 0
    var goalsAgainst = 0
    /// Minutes given to players of 21 or younger.
    var youthMinutes = 0
    /// Furthest cup round played, -1 before the first.
    var cupRoundReached = -1
    /// Last results, newest last: 1 win, 0 draw, -1 defeat.
    var recent: [Int] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        played = try c.value(.played, 0)
        won = try c.value(.won, 0)
        drawn = try c.value(.drawn, 0)
        lost = try c.value(.lost, 0)
        goalsFor = try c.value(.goalsFor, 0)
        goalsAgainst = try c.value(.goalsAgainst, 0)
        youthMinutes = try c.value(.youthMinutes, 0)
        cupRoundReached = try c.value(.cupRoundReached, -1)
        recent = try c.value(.recent, [])
    }
}

/// One finished season of the manager, for the career history screen.
struct CareerSeason: Codable, Hashable {
    var year = 0
    var clubID = -1
    var clubName = ""
    var division = 0
    var position = 0
    var record = CareerRecord()
    var objectivesMet = 0
    var objectivesTotal = 0
    var confidence = 0
    var trophies: [HonourKind] = []

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        year = try c.value(.year, 0)
        clubID = try c.value(.clubID, -1)
        clubName = try c.value(.clubName, "")
        division = try c.value(.division, 0)
        position = try c.value(.position, 0)
        record = try c.value(.record, CareerRecord())
        objectivesMet = try c.value(.objectivesMet, 0)
        objectivesTotal = try c.value(.objectivesTotal, 0)
        confidence = try c.value(.confidence, 0)
        trophies = try c.value(.trophies, [])
    }
}

/// What a call to `advanceDay` or `advanceToNextMatch` did.
struct CareerAdvance: Hashable {
    enum Stop: Hashable {
        /// The calendar moved and nothing asks for the manager.
        case dayAdvanced
        /// The user's club plays today; see `pendingFixture`.
        case matchDay
        /// The season was closed and the next one is ready.
        case seasonEnded
        /// The manager has no club; an offer has to be accepted first.
        case sacked
    }

    var stop: Stop
    var daysAdvanced = 0
    var pendingFixture: SeasonFixture?
    var summary: SeasonSummary?
}

/// A manager's career: the world, the season under way and everything the manager decides.
/// A value type: the interface keeps one, calls its methods and saves it.
struct ManagerCareer: Codable {
    static let saveKind = "manager"
    static let squadMinimum = 18
    static let squadMaximum = 30
    /// Fewest players a squad may be left with in each line.
    static let lineMinimums: [(line: PitchLine, count: Int)] = [(.goalkeeper, 2), (.defence, 6), (.midfield, 6), (.attack, 4)]

    var managerName: String
    var clubID: Int
    var seed: UInt64
    var world: World
    var season: SeasonState
    /// Every draw of the career comes from here, so the same actions give the same career.
    var random: SeededRandom
    var status: CareerStatus
    var board: Board
    var jobOffers: [JobOffer]
    var inbox: [InboxMessage]
    var nextMessageID: Int
    var plans: [GamePlan]
    var activePlan: Int
    var setPieces: SetPieceTakers
    /// What the manager knows and has promised about each player of the squad, by player id.
    var notes: [Int: PlayerNote]
    var training: TrainingPlan
    var drillsThisWeek: Int
    var market: TransferMarket
    var scouting: Scouting
    /// The youth list. These players are not in the world until promoted.
    var academy: [Player]
    var pendingPress: PressConference?
    var record: CareerRecord
    var seasons: [CareerSeason]
    var lastSummary: SeasonSummary?
    /// When true, the staff renew the contracts the manager let run out, for the players worth keeping.
    var delegateRenewals: Bool

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        managerName = try c.value(.managerName, "")
        clubID = try c.value(.clubID, 0)
        seed = try c.value(.seed, World.defaultSeed)
        world = try c.decode(World.self, forKey: .world)
        season = try c.decodeIfPresent(SeasonState.self, forKey: .season) ?? world.makeSeason()
        random = try c.value(.random, SeededRandom(seed: seed))
        status = try c.value(.status, .employed)
        board = try c.value(.board, Board())
        jobOffers = try c.value(.jobOffers, [])
        inbox = try c.value(.inbox, [])
        nextMessageID = try c.value(.nextMessageID, (inbox.map(\.id).max() ?? 0) + 1)
        plans = try c.value(.plans, [])
        activePlan = try c.value(.activePlan, 0)
        setPieces = try c.value(.setPieces, SetPieceTakers())
        notes = try c.value(.notes, [:])
        training = try c.value(.training, TrainingPlan())
        drillsThisWeek = try c.value(.drillsThisWeek, 0)
        market = try c.value(.market, TransferMarket())
        scouting = try c.value(.scouting, Scouting())
        academy = try c.value(.academy, [])
        pendingPress = try c.decodeIfPresent(PressConference.self, forKey: .pendingPress)
        record = try c.value(.record, CareerRecord())
        seasons = try c.value(.seasons, [])
        lastSummary = try c.decodeIfPresent(SeasonSummary.self, forKey: .lastSummary)
        delegateRenewals = try c.value(.delegateRenewals, true)
        if plans.count < ManagerCareer.planCount { rebuildPlans() }
        if board.objectives.isEmpty { board.objectives = makeObjectives() }
    }

    private init(managerName: String, clubID: Int, seed: UInt64, world: World) {
        self.managerName = managerName
        self.clubID = clubID
        self.seed = seed
        self.world = world
        season = world.makeSeason()
        random = SeededRandom(seed: seed ^ 0x3A9A_6E12_CA2E_E201)
        status = .employed
        board = Board()
        jobOffers = []
        inbox = []
        nextMessageID = 1
        plans = []
        activePlan = 0
        setPieces = SetPieceTakers()
        notes = [:]
        training = TrainingPlan()
        drillsThisWeek = 0
        market = TransferMarket()
        scouting = Scouting()
        academy = []
        pendingPress = nil
        record = CareerRecord()
        seasons = []
        lastSummary = nil
        delegateRenewals = true
    }

    // MARK: Starting

    /// Takes charge of one of the world's clubs. Returns nil when the club does not exist.
    static func start(managerName: String, clubID: Int, seed: UInt64 = World.defaultSeed) -> ManagerCareer? {
        var world = World.generate()
        guard world.club(clubID) != nil else { return nil }
        // The clubs and players are the same in every career; the seed decides how the seasons unfold.
        world.seed = seed
        var career = ManagerCareer(managerName: managerName, clubID: clubID, seed: seed, world: world)
        let scout = career.makeScout()
        career.scouting.scouts = [scout]
        career.settleIntoClub()
        career.post(.board, title: "mc.inbox.welcome.title", body: "mc.inbox.welcome.body", [career.club.name, managerName])
        return career
    }

    /// Founds the user's own club in the place of the weakest side of that league's second division.
    static func startWithNewClub(managerName: String, clubName: String, shortName: String, kit: Kit, awayKit: Kit,
                                 crest: Crest, stadiumName: String, leagueIndex: Int,
                                 seed: UInt64 = World.defaultSeed) -> ManagerCareer? {
        var world = World.generate()
        let division = world.clubs(inLeague: leagueIndex, division: World.divisionsPerLeague - 1)
        guard let weakest = division.min(by: { ($0.reputation, $0.id) < ($1.reputation, $1.id) }) else { return nil }
        world.seed = seed
        var rng = SeededRandom(seed: seed ^ 0xC1B_F0BD)
        let reputations = division.map(\.reputation).sorted()
        // A new club starts with the standing of the middle of the division it joins.
        let reputation = reputations[reputations.count / 2]

        world.removePlayers(Set(world.playerIDs(of: weakest.id)))
        world.updateClub(weakest.id) {
            $0.name = clubName
            $0.shortName = String(shortName.prefix(4)).uppercased()
            $0.nickname = clubName
            $0.homeKit = kit
            $0.awayKit = awayKit
            $0.crest = crest
            $0.stadium.name = stadiumName
            $0.reputation = reputation
            $0.isUserCreated = true
            $0.lineup = []
            $0.bench = []
            let unit = Economy.scale(reputation: reputation)
            $0.transferBudget = unit
            $0.balance = unit * 2
        }
        ManagerCareer.buildSquad(clubID: weakest.id, world: &world, rng: &rng)

        var career = ManagerCareer(managerName: managerName, clubID: weakest.id, seed: seed, world: world)
        let scout = career.makeScout()
        career.scouting.scouts = [scout]
        career.settleIntoClub()
        career.post(.board, title: "mc.inbox.welcome.title", body: "mc.inbox.welcome.body", [clubName, managerName])
        return career
    }

    /// A full squad for a club that has none, built the way the first world was.
    private static func buildSquad(clubID: Int, world: inout World, rng: inout SeededRandom) {
        guard let club = world.club(clubID) else { return }
        var names = NameGenerator(existing: world.players)
        let level = Economy.squadLevel(reputation: club.reputation)
        let positions = WorldGenerator.squadPositions(for: club.tactic.formation)
        var wages = 0
        var prospectsLeft = 5
        for entry in positions {
            let role: SquadRole
            let age: Int
            let target: Double
            if entry.firstChoice {
                role = .starter
                age = clamp(Int((26 + rng.gaussian() * 3).rounded()), 21, 33)
                target = level + rng.gaussian() * 2.4
            } else if prospectsLeft > 0 && entry.position != .gk && rng.chance(0.45) {
                prospectsLeft -= 1
                role = .prospect
                age = rng.int(17...20)
                target = level - 8 - Double(21 - age) * 1.4 + rng.gaussian() * 2.5
            } else {
                role = .rotation
                age = rng.chance(0.5) ? rng.int(20...24) : rng.int(25...33)
                target = level - 5 + rng.gaussian() * 2.4
            }
            let nation = rng.chance(0.65) ? Nations.all[club.league % Nations.count] : Nations.all[rng.int(0...(Nations.count - 1))]
            var player = PlayerFactory.make(id: world.nextPlayerID, name: names.next(nation: nation, rng: &rng), nation: nation,
                                            age: age, position: entry.position, overall: Int(target.rounded()), clubID: clubID,
                                            reputation: club.reputation, seasonYear: world.seasonYear, role: role, rng: &rng)
            let preferred = entry.firstChoice ? (WorldGenerator.classicNumbers(for: entry.position).first ?? 0) : 0
            player.number = world.freeNumber(in: clubID, preferred: entry.position == .gk && entry.firstChoice ? 1 : preferred)
            wages += player.weeklyWage
            world.addPlayer(player)
        }
        world.updateClub(clubID) { $0.wageBudget = max(Economy.wageBudget(reputation: $0.reputation), wages * 108 / 100) }
        world.autoSelectLineup(clubID: clubID)
    }

    /// Everything that depends on the club the manager is at: plans, objectives, notes and the academy.
    mutating func settleIntoClub() {
        if world.club(clubID)?.lineup.count != 11 { world.autoSelectLineup(clubID: clubID) }
        rebuildPlans()
        setPieces = SetPieceTakers()
        board.objectives = makeObjectives()
        notes = [:]
        for p in squad { notes[p.id] = PlayerNote(share: PlayerNote.expectedShare(for: p.role)) }
        academy = []
        runAcademyIntake(announce: false)
        syncClubWithActivePlan()
    }

    // MARK: Reading

    /// The user's club. Empty when the id is wrong, which no method lets happen.
    var club: Club {
        world.club(clubID) ?? Club(id: -1, name: "", shortName: "", nickname: "", city: "", league: 0, division: 0)
    }

    var squad: [Player] { world.players(of: clubID) }

    /// Days since the career's first season started; what cooldowns and deadlines are counted in.
    var today: Int { (season.year - World.firstSeasonYear) * SeasonState.length + season.day }

    var wageBill: Int { squad.reduce(0) { $0 + $1.weeklyWage } }
    var transferBudget: Int { club.transferBudget }
    var wageBudget: Int { club.wageBudget }
    var remainingWageBudget: Int { club.wageBudget - wageBill }

    /// The trophies and promotions of the user's club.
    var museum: [Honour] { world.honours(of: clubID) }

    var isSeasonOver: Bool { season.isOver }

    /// The match the user's club has to play today, if any. Nothing advances until it is recorded.
    var pendingFixture: SeasonFixture? {
        guard status == .employed, !season.isOver else { return nil }
        return season.unplayedFixtures(onDay: season.day).first { $0.fixture.involves(clubID) }
    }

    var nextFixture: SeasonFixture? { season.nextFixture(forClub: clubID) }

    func note(for playerID: Int) -> PlayerNote { notes[playerID] ?? PlayerNote() }

    func canLeaveSquad(_ player: Player) -> Bool {
        ManagerCareer.canSpare(player, from: squad)
    }

    /// True when the squad stays legal and covered in every line without this player.
    static func canSpare(_ player: Player, from squad: [Player]) -> Bool {
        guard squad.count > squadMinimum else { return false }
        let line = player.position.line
        let minimum = lineMinimums.first { $0.line == line }?.count ?? 0
        return squad.filter { $0.position.line == line }.count > minimum
    }

    // MARK: Calendar

    /// Moves one day forward. Stops, changing nothing, on a day the user's club plays.
    @discardableResult
    mutating func advanceDay() -> CareerAdvance {
        if status == .sacked { return CareerAdvance(stop: .sacked) }
        if let fixture = pendingFixture { return CareerAdvance(stop: .matchDay, pendingFixture: fixture) }
        if season.isOver {
            let summary = finishSeason()
            return CareerAdvance(stop: status == .sacked ? .sacked : .seasonEnded, summary: summary)
        }
        closeToday()
        if status == .sacked { return CareerAdvance(stop: .sacked, daysAdvanced: 1) }
        let next = pendingFixture
        return CareerAdvance(stop: next != nil ? .matchDay : .dayAdvanced, daysAdvanced: 1, pendingFixture: next)
    }

    /// Advances until the user's club has a match to play, the season ends or the manager loses the job.
    @discardableResult
    mutating func advanceToNextMatch() -> CareerAdvance {
        var total = 0
        var last = CareerAdvance(stop: .dayAdvanced)
        // A season has 300 days; the limit only guards against a calendar that cannot move.
        for _ in 0...SeasonState.length {
            last = advanceDay()
            total += last.daysAdvanced
            if last.stop != .dayAdvanced || last.daysAdvanced == 0 { break }
        }
        last.daysAdvanced = total
        return last
    }

    /// The day's routines, then every match nobody plays, then the night: recovery, wages and the next day.
    private mutating func closeToday() {
        runDailyRoutines()
        syncClubWithActivePlan()
        SeasonRunner.simulateDay(world: &world, season: &season, userClubs: [clubID])
    }

    private mutating func runDailyRoutines() {
        let day = season.day
        runTrainingDay()
        if day % 7 == 0 {
            runTrainingWeek()
            drillsThisWeek = 0
        }
        runScoutingDay()
        runMarketDay()
        if day % 7 == 3 { runSquadWeek() }
        if day % 7 == 6 { settleLoanWages() }
        if Board.checkpoints.contains(day) { reviewCheckpoint() }
        if day == 210 || day == 265 { warnAboutContracts() }
        preparePressBeforeMatch()
        if board.confidence <= 0 { dismiss() }
    }

    // MARK: The user's match

    /// The pending fixture ready for the match engine, with the user in control of their team.
    func matchSetupForPendingFixture(halfMinutes: Int = 6, difficulty: Difficulty = .professional) -> MatchSetup? {
        guard let item = pendingFixture else { return nil }
        var copy = self
        copy.syncClubWithActivePlan()
        var rules = MatchRules()
        rules.halfMinutes = halfMinutes
        var setup = SeasonRunner.matchSetup(for: item, world: copy.world, season: season, rules: rules)
        setup.difficulty = difficulty
        setup.controllers = [ControllerSetup(team: item.fixture.home == clubID ? 0 : 1)]
        return setup
    }

    /// Plays the pending fixture with the quick model. Nothing is recorded: pass the result to `recordPendingResult`.
    func simulatePendingFixture() -> MatchResult? {
        guard let item = pendingFixture else { return nil }
        var copy = self
        copy.syncClubWithActivePlan()
        return SeasonRunner.simulate(item, world: copy.world, season: season)
    }

    /// True when this score leaves the pending knockout tie level, on the day or over two legs.
    /// The match set-up carries the first leg's score, so the engine plays extra time and penalties
    /// by itself; this is for a result that comes from somewhere else.
    func pendingFixtureNeedsExtraTime(homeGoals: Int, awayGoals: Int) -> Bool {
        guard let item = pendingFixture, let competition = season.competition(item.slot) else { return false }
        return competition.needsExtraTime(item.fixture, homeGoals: homeGoals, awayGoals: awayGoals)
    }

    /// For a result that leaves the tie level and has no shootout: settles it on penalties,
    /// so that a match abandoned at that point can still be recorded.
    func settledOnPenalties(_ result: MatchResult) -> MatchResult {
        guard pendingFixtureNeedsExtraTime(homeGoals: result.homeGoals, awayGoals: result.awayGoals),
              FixtureScore(result).shootoutWinner == nil, let item = pendingFixture else { return result }
        var rng = SeededRandom(seed: SeasonRunner.fixtureSeed(item, season: season) ^ 0x9E4A_17)
        var settled = result
        settled.wentToExtraTime = true
        let homeWins = rng.chance(0.5)
        let loser = rng.int(2...4)
        settled.homeShootout = homeWins ? 5 : loser
        settled.awayShootout = homeWins ? loser : 5
        return settled
    }

    /// Stores the result of the pending fixture, played or simulated, with all that follows from it,
    /// and closes the day. Returns false, changing nothing, when there is no pending fixture or the
    /// competition refuses the result (a knockout tie still level without a shootout).
    @discardableResult
    mutating func recordPendingResult(_ result: MatchResult) -> Bool {
        guard let item = pendingFixture else { return false }
        syncClubWithActivePlan()
        let before = squad
        guard SeasonRunner.record(result, for: item, world: &world, season: &season) else { return false }
        applyAftermath(of: result, item: item, before: before)
        closeToday()
        if board.confidence <= 0 { dismiss() }
        return true
    }

    private mutating func applyAftermath(of result: MatchResult, item: SeasonFixture, before: [Player]) {
        let atHome = item.fixture.home == clubID
        let team = atHome ? 0 : 1
        let opponentID = atHome ? item.fixture.away : item.fixture.home
        let scored = atHome ? result.homeGoals : result.awayGoals
        let conceded = atHome ? result.awayGoals : result.homeGoals
        let outcome: Int
        if let winner = result.winner { outcome = winner == team ? 1 : -1 } else { outcome = 0 }
        let opponent = world.club(opponentID)
        let isRival = club.rivalID == opponentID
        let knockout = item.fixture.tie >= 0

        record.played += 1
        record.goalsFor += scored
        record.goalsAgainst += conceded
        switch outcome {
        case 1: record.won += 1
        case 0: record.drawn += 1
        default: record.lost += 1
        }
        record.recent.append(outcome)
        if record.recent.count > 10 { record.recent.removeFirst(record.recent.count - 10) }
        if case .cup = item.slot { record.cupRoundReached = max(record.cupRoundReached, item.fixture.round) }

        // Minutes are what promises about playing time are measured against.
        var minutes: [Int: Double] = [:]
        for line in result.lines where line.team == team && line.played { minutes[line.playerID] = line.stats.minutes }
        let length = result.wentToExtraTime ? 120.0 : 90.0
        let earlier = Dictionary(uniqueKeysWithValues: before.map { ($0.id, $0) })
        for p in squad {
            var note = notes[p.id] ?? PlayerNote(share: PlayerNote.expectedShare(for: p.role))
            let played = minutes[p.id] ?? 0
            note.minutes += played
            // A player who could not be picked is not counted as left out.
            if played > 0 || earlier[p.id]?.isAvailable == true {
                note.share = note.share * 0.85 + min(1, played / length) * 0.15
            }
            notes[p.id] = note
            if p.age <= 21 { record.youthMinutes += Int(played.rounded()) }
            if let bonus = market.goalBonuses[p.id], bonus > 0 {
                let goals = result.lines.first { $0.playerID == p.id && $0.team == team }?.stats.goals ?? 0
                if goals > 0 { world.updateClub(clubID) { $0.balance -= goals * bonus } }
            }
        }

        var weight = 1.0
        if knockout { weight *= 1.4 }
        if item.slot == .continental { weight *= 1.2 }
        if isRival { weight *= 1.5 }
        changeConfidence(by: confidenceChange(outcome: outcome, margin: scored - conceded, opponentID: opponentID,
                                              atHome: atHome, weight: weight))

        let arguments = [opponent?.name ?? "", String(scored), String(conceded), world.competitionName(item.slot)]
        switch outcome {
        case 1: post(.news, title: "mc.inbox.match.win.title", body: "mc.inbox.match.win.body", arguments)
        case 0: post(.news, title: "mc.inbox.match.draw.title", body: "mc.inbox.match.draw.body", arguments)
        default: post(.news, title: "mc.inbox.match.loss.title", body: "mc.inbox.match.loss.body", arguments)
        }
        if atHome && !item.fixture.neutral {
            post(.news, title: "mc.inbox.gate.title", body: "mc.inbox.gate.body",
                 [CareerText.money(Economy.gateReceipts(for: club)), opponent?.name ?? ""])
        }
        for p in squad {
            guard let old = earlier[p.id] else { continue }
            if p.injuryDays > old.injuryDays && p.injuryDays > 0 {
                post(.medical, title: "mc.inbox.injury.title", body: "mc.inbox.injury.body", [p.fullName, String(p.injuryDays)])
            }
            if p.suspendedMatches > max(0, old.suspendedMatches - 1) {
                post(.news, title: "mc.inbox.ban.title", body: "mc.inbox.ban.body", [p.fullName, String(p.suspendedMatches)])
            }
        }
        if let competition = season.competition(item.slot), competition.championID == clubID, competition.format != .league {
            post(.news, title: "mc.inbox.trophy.title", body: "mc.inbox.trophy.body", [world.competitionName(item.slot)])
            changeConfidence(by: 10)
        }
        preparePressAfterMatch(outcome: outcome, margin: scored - conceded, opponentID: opponentID,
                               isRival: isRival, knockout: knockout, result: result, team: team)
    }
}
