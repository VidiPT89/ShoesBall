import Foundation

/// A career lived as one footballer: from a seventeen-year-old at a modest club to retirement.
/// The footballer is an ordinary player of the world; this type adds what only he has
/// (the coach's trust, experience, the agent's offers, the moments) and moves the calendar.
struct PlayerCareer: Codable {
    static let saveKind = "player-career"
    static let saveVersion = 1
    static let startingAge = 17
    /// Coach confidence from which the footballer starts, and below which he is left out of the squad.
    static let starterConfidence = 65.0
    static let benchConfidence = 35.0
    static let trainingSessionsPerWeek = 3
    static let summerWindow = 0...20
    static let winterWindow = 133...153
    /// Day of the season on which the national coaches name their squads for the tournament.
    static let callUpDay = 250
    static let eventLimit = 120

    var world: World
    var season: SeasonState
    var playerID: Int
    /// Every roll of the career comes from here, so the same choices always lead to the same career.
    var random: SeededRandom
    var archetype: PlayerArchetype
    var startYear: Int

    /// 0...100. Decides whether the footballer starts, sits on the bench or is left out.
    var coachConfidence: Double
    var relationships: PlayerRelationships
    /// Experience waiting to be spent on the skill tree, and everything earned so far.
    var xp: Int
    var totalXP: Int
    var unlockedSkills: [String]
    var traits: [PlayerTrait]
    var feats: CareerFeats

    var pending: PendingMatch?
    var lastReport: PlayerMatchReport?
    var offers: [PlayerCareerOffer]
    var nextOfferID: Int
    /// The last transfer window the agent has already worked, as year * 2 + (0 summer, 1 winter).
    var lastWindowKey: Int

    var moments: [CareerMoment]
    /// How many of `moments` the interface has already shown as cards.
    var shownMoments: Int
    var events: [PlayerCareerEvent]
    /// Finished seasons, oldest first.
    var book: [CareerBookEntry]

    var isCaptain: Bool
    var captaincyOffered: Bool
    var seasonsAtClub: Int
    var calledUp: Bool
    var callUpChecked: Bool
    var seasonCaps: Int

    /// Season year * 100 + week, and the sessions done in it.
    var trainingWeek: Int
    var trainingSessions: Int
    var trainingCounts: [String: Int]

    var injuredDaysRun: Int
    /// Days missed through the injury the footballer has just recovered from; 0 when there is none to mark.
    var returningAfterDays: Int
    var retired: Bool
    /// The manager save the retired footballer's second career was written to, once he has taken the job.
    var managerSlot: Int?

    init(world: World, season: SeasonState, playerID: Int, random: SeededRandom, archetype: PlayerArchetype) {
        self.world = world
        self.season = season
        self.playerID = playerID
        self.random = random
        self.archetype = archetype
        startYear = season.year
        coachConfidence = 42
        relationships = PlayerRelationships()
        xp = 0
        totalXP = 0
        unlockedSkills = []
        traits = []
        feats = CareerFeats()
        pending = nil
        lastReport = nil
        offers = []
        nextOfferID = 1
        lastWindowKey = season.year * 2
        moments = []
        shownMoments = 0
        events = []
        book = []
        isCaptain = false
        captaincyOffered = false
        seasonsAtClub = 0
        calledUp = false
        callUpChecked = false
        seasonCaps = 0
        trainingWeek = -1
        trainingSessions = 0
        trainingCounts = [:]
        injuredDaysRun = 0
        returningAfterDays = 0
        retired = false
    }

    // A save written before a field existed still loads; the field takes its starting value.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let loadedWorld = try c.decodeIfPresent(World.self, forKey: .world) ?? World.generate()
        let loadedSeason = try c.decodeIfPresent(SeasonState.self, forKey: .season) ?? loadedWorld.makeSeason()
        world = loadedWorld
        season = loadedSeason
        playerID = try c.decodeIfPresent(Int.self, forKey: .playerID) ?? -1
        random = try c.decodeIfPresent(SeededRandom.self, forKey: .random) ?? SeededRandom(seed: loadedWorld.seed)
        archetype = c.lenient(.archetype, or: .allRounder)
        startYear = c.lenient(.startYear, or: loadedSeason.year)
        coachConfidence = c.lenient(.coachConfidence, or: 42)
        relationships = c.lenient(.relationships, or: PlayerRelationships())
        let loadedXP = c.lenient(.xp, or: 0)
        xp = loadedXP
        totalXP = c.lenient(.totalXP, or: loadedXP)
        unlockedSkills = c.lenient(.unlockedSkills, or: [])
        traits = c.lenient(.traits, or: [])
        feats = c.lenient(.feats, or: CareerFeats())
        pending = c.lenient(.pending, or: nil)
        lastReport = c.lenient(.lastReport, or: nil)
        let loadedOffers: [PlayerCareerOffer] = c.lenient(.offers, or: [])
        offers = loadedOffers
        nextOfferID = c.lenient(.nextOfferID, or: (loadedOffers.map(\.id).max() ?? 0) + 1)
        lastWindowKey = c.lenient(.lastWindowKey, or: loadedSeason.year * 2)
        let loadedMoments: [CareerMoment] = c.lenient(.moments, or: [])
        moments = loadedMoments
        shownMoments = c.lenient(.shownMoments, or: loadedMoments.count)
        events = c.lenient(.events, or: [])
        managerSlot = c.lenient(.managerSlot, or: nil)
        book = c.lenient(.book, or: [])
        isCaptain = c.lenient(.isCaptain, or: false)
        captaincyOffered = c.lenient(.captaincyOffered, or: false)
        seasonsAtClub = c.lenient(.seasonsAtClub, or: 0)
        calledUp = c.lenient(.calledUp, or: false)
        callUpChecked = c.lenient(.callUpChecked, or: false)
        seasonCaps = c.lenient(.seasonCaps, or: 0)
        trainingWeek = c.lenient(.trainingWeek, or: -1)
        trainingSessions = c.lenient(.trainingSessions, or: 0)
        trainingCounts = c.lenient(.trainingCounts, or: [:])
        injuredDaysRun = c.lenient(.injuredDaysRun, or: 0)
        returningAfterDays = c.lenient(.returningAfterDays, or: 0)
        retired = c.lenient(.retired, or: false)
    }

    // MARK: Reading

    var player: Player? { world.player(playerID) }
    var clubID: Int { player?.clubID ?? -1 }
    var club: Club? { world.club(clubID) }
    var age: Int { player?.age ?? PlayerCareer.startingAge }
    var isOnLoan: Bool { (player?.loanedFromClubID ?? -1) >= 0 }

    var contract: PlayerContract? {
        guard let p = player else { return nil }
        return PlayerContract(clubID: p.clubID, weeklyWage: p.weeklyWage, endYear: p.contractEndYear,
                              yearsLeft: max(0, p.contractEndYear - world.seasonYear), releaseClause: p.releaseClause,
                              parentClubID: p.loanedFromClubID)
    }

    /// Texts for a list of saves.
    var saveSummary: [String: String] {
        ["name": player?.fullName ?? "", "club": club?.name ?? "", "season": String(season.year), "age": String(age)]
    }

    /// Moments the interface has not shown yet. Reading them marks them as shown.
    mutating func takeNewMoments() -> [CareerMoment] {
        let fresh = Array(moments.dropFirst(shownMoments))
        shownMoments = moments.count
        return fresh
    }

    // MARK: Creation

    /// Starts a career in the second division of `league`. Without a trial the footballer joins one of its
    /// most modest clubs; a trial rating (see `trialSetup`) can earn a better one.
    /// `world` defaults to the standard starting world, which is the same on every device.
    static func start(_ creation: PlayerCreation, seed: UInt64, league: Int = 0, trialRating: Double? = nil,
                      world startingWorld: World? = nil) -> PlayerCareer {
        var world = startingWorld ?? World.generate()
        var rng = SeededRandom(seed: seed)
        let tier = trialTier(trialRating)
        let club = startingClub(in: world, league: league, tier: tier, rng: &rng)
        let player = makePlayer(creation, id: world.nextPlayerID, club: club, world: world, tier: tier, rng: &rng)
        let id = world.addPlayer(player)
        let season = world.makeSeason()

        var career = PlayerCareer(world: world, season: season, playerID: id, random: rng.fork(7), archetype: creation.archetype)
        career.coachConfidence = [42.0, 50, 58][tier]
        career.relationships = PlayerRelationships(teammates: 50, fans: 40 + tier * 5, coach: 50 + tier * 4)
        career.log("pc.event.signed", [.text(club.name)])
        return career
    }

    /// 0 no trial or a poor one, 1 a good one, 2 an outstanding one.
    static func trialTier(_ rating: Double?) -> Int {
        guard let rating else { return 0 }
        return rating >= 7.5 ? 2 : (rating >= 6.5 ? 1 : 0)
    }

    private static func secondDivision(of world: World, league: Int) -> [Club] {
        let league = world.leagues.indices.contains(league) ? league : 0
        return world.clubs(inLeague: league, division: World.divisionsPerLeague - 1)
            .sorted { ($0.reputation, $0.id) < ($1.reputation, $1.id) }
    }

    private static func startingClub(in world: World, league: Int, tier: Int, rng: inout SeededRandom) -> Club {
        let clubs = secondDivision(of: world, league: league)
        guard !clubs.isEmpty else { return world.clubs[0] }
        // The division in thirds by reputation: the better the trial, the higher the third.
        let third = max(1, clubs.count / 3)
        let from = min(clubs.count - 1, tier * third)
        let to = min(clubs.count, from + third)
        return clubs[rng.int(from...(to - 1))]
    }

    static func makePlayer(_ creation: PlayerCreation, id: Int, club: Club, world: World, tier: Int,
                           rng: inout SeededRandom) -> Player {
        let nation = world.nation(creation.nationID) ?? world.nations.first
        var p = Player(id: id, firstName: creation.firstName, lastName: creation.lastName, nation: nation?.id ?? 0,
                       age: startingAge, position: creation.position)
        // A step above the academy's usual intake, still well short of the first team.
        let target = Int(Economy.squadLevel(reputation: club.reputation).rounded()) - 9 + tier
        var attributes = PlayerFactory.attributes(position: creation.position, overall: target, age: startingAge, rng: &rng)
        for (key, change) in creation.archetype.adjustments(for: creation.position) {
            attributes[key] = attributes[key] + change
        }
        PlayerFactory.settle(&attributes, position: creation.position, target: target)
        p.attributes = attributes
        p.potential = clamp(82 + rng.int(0...6) + tier * 2, p.overall, 94)
        p.foot = creation.foot
        p.appearance = creation.appearance
        p.appearance.heightCm = clamp(creation.heightCm, 150, 210)
        p.boot = CareerBoots.starter(creation.bootID, position: creation.position)
        p.clubID = club.id
        p.role = .prospect
        p.number = world.freeNumber(in: club.id, preferred: creation.shirtNumber)
        p.weeklyWage = Economy.weeklyWage(overall: p.overall, age: startingAge, reputation: club.reputation)
        p.contractEndYear = world.seasonYear + 3
        p.releaseClause = Economy.releaseClause(value: Economy.marketValue(of: p, seasonYear: world.seasonYear),
                                                reputation: club.reputation)
        return p
    }

    // MARK: Trial

    /// A short playable trial: the second half of a match between the youngsters of the two most modest
    /// clubs of the division, with the new footballer in the home side and the controller locked to him.
    /// Pass the rating he earns (`trialRating(in:setup:)`) to `start`.
    static func trialSetup(_ creation: PlayerCreation, seed: UInt64, league: Int = 0, world startingWorld: World? = nil,
                           halfMinutes: Int = 4, difficulty: Difficulty = .amateur) -> MatchSetup {
        let world = startingWorld ?? World.generate()
        var rng = SeededRandom(seed: seed ^ 0x7121_A100)
        let clubs = secondDivision(of: world, league: league)
        var setup = MatchSetup()
        guard clubs.count >= 2 else { return setup }
        let user = makePlayer(creation, id: world.nextPlayerID, club: clubs[0], world: world, tier: 0, rng: &rng)

        func youngsters(_ club: Club) -> [Player] {
            let squad = world.players(of: club.id).sorted { ($0.age, $0.id) < ($1.age, $1.id) }
            return Array(squad.filter { $0.position == .gk }.prefix(2)) + Array(squad.filter { $0.position != .gk }.prefix(16))
        }
        func team(_ club: Club, awayKit: Bool, with newcomer: Player?) -> MatchTeamSetup {
            var team = world.matchTeam(for: club.id, awayKit: awayKit)
            var squad = youngsters(club)
            let selection: SquadSelection
            if let newcomer {
                selection = PlayerCareer.selection(from: squad, formation: club.tactic.formation, user: newcomer, status: .starter)
                squad.append(newcomer)
            } else {
                selection = SquadPicker.select(from: squad, formation: club.tactic.formation)
            }
            let byID = Dictionary(uniqueKeysWithValues: squad.map { ($0.id, $0) })
            team.starters = selection.lineup.compactMap { byID[$0] }
            team.bench = selection.bench.compactMap { byID[$0] }
            return team
        }
        setup.home = team(clubs[0], awayKit: false, with: user)
        setup.away = team(clubs[1], awayKit: clubs[0].homeKit.clashes(with: clubs[1].homeKit), with: nil)
        setup.stadium = clubs[0].stadium
        setup.rules.halfMinutes = halfMinutes
        setup.rules.injuries = false
        setup.difficulty = difficulty
        setup.timeOfDay = .afternoon
        setup.seed = seed ^ 0x7121_A1
        setup.scenario = MatchScenario(minute: 45)
        setup.controllers = [ControllerSetup(team: 0, lockedPlayerID: user.id)]
        return setup
    }

    /// The rating the locked footballer earned in a trial, or nil when he cannot be found in the result.
    static func trialRating(in result: MatchResult, setup: MatchSetup) -> Double? {
        guard let id = setup.controllers.first?.lockedPlayerID else { return nil }
        return result.lines.first { $0.playerID == id }?.stats.rating
    }

    // MARK: Squad selection

    /// Where the coach puts a footballer he trusts this much. Pure, so that the rule can be shown and tested.
    static func selectionStatus(confidence: Double, fitness: Int, available: Bool) -> SelectionStatus {
        guard available else { return .notInSquad }
        var status: SelectionStatus = confidence >= starterConfidence ? .starter : (confidence >= benchConfidence ? .bench : .notInSquad)
        // Tired legs cost a start first, then the place in the squad.
        if fitness < 50 && status == .starter { status = .bench }
        if fitness < 35 { status = .notInSquad }
        return status
    }

    /// The squad's best eleven and bench with the footballer where the coach wants him.
    static func selection(from squad: [Player], formation: Formation, user: Player, status: SelectionStatus) -> SquadSelection {
        let others = squad.filter { $0.id != user.id }
        var selection = SquadPicker.select(from: others, formation: formation)
        let byID = Dictionary(uniqueKeysWithValues: others.map { ($0.id, $0) })
        // A goalkeeper only ever takes the seat of a goalkeeper, so the bench keeps one.
        func seat(forKeeper keeper: Bool) -> Int? {
            selection.bench.lastIndex { (byID[$0]?.position == .gk) == keeper }
        }
        switch status {
        case .notInSquad:
            break
        case .bench:
            if let i = seat(forKeeper: user.position == .gk) {
                selection.bench[i] = user.id
            } else {
                selection.bench.append(user.id)
            }
        case .starter:
            let slots = formation.slots
            var slot = 0
            if user.position != .gk {
                var best = -Double.infinity
                for i in 1..<min(slots.count, selection.lineup.count) {
                    // His best position first; among equals he replaces the weakest team-mate.
                    let incumbent = Double(byID[selection.lineup[i]]?.overall ?? 0)
                    let value = Double(user.rating(at: slots[i].position)) - incumbent * 0.001
                    if value > best {
                        best = value
                        slot = i
                    }
                }
            }
            guard selection.lineup.indices.contains(slot) else {
                selection.lineup.append(user.id)
                break
            }
            let displaced = selection.lineup[slot]
            selection.lineup[slot] = user.id
            if let i = seat(forKeeper: byID[displaced]?.position == .gk) {
                selection.bench[i] = displaced
            } else if selection.bench.count < SquadPicker.benchSize {
                selection.bench.append(displaced)
            }
        }
        return selection
    }

    // MARK: Bookkeeping

    mutating func log(_ key: String, _ arguments: [TextArgument] = []) {
        events.append(PlayerCareerEvent(seasonYear: season.year, day: season.day, text: KeyedText(key, arguments)))
        if events.count > PlayerCareer.eventLimit { events.removeFirst(events.count - PlayerCareer.eventLimit) }
    }

    /// Records a milestone unless it has already happened.
    @discardableResult
    mutating func addMoment(_ kind: CareerMomentKind, _ arguments: [TextArgument] = []) -> CareerMoment? {
        guard !moments.contains(where: { $0.kind == kind }) else { return nil }
        let moment = CareerMoment(kind: kind, seasonYear: season.year, day: season.day, clubID: clubID,
                                  text: KeyedText(kind.bodyKey, arguments))
        moments.append(moment)
        return moment
    }

    mutating func gainXP(_ amount: Int) {
        guard amount > 0 else { return }
        xp += amount
        totalXP += amount
    }

    mutating func apply(_ effects: [PlayerSkillEffect]) {
        world.updatePlayer(playerID) { p in
            for effect in effects { p.attributes[effect.attribute] = p.attributes[effect.attribute] + effect.amount }
            p.potential = max(p.potential, p.overall)
        }
    }

    /// Gives every trait whose feat has been reached. Returns the new ones.
    @discardableResult
    mutating func awardTraits() -> [PlayerTrait] {
        guard let position = player?.position else { return [] }
        var earned: [PlayerTrait] = []
        for trait in PlayerTrait.allCases where !traits.contains(trait) && trait.isEarned(feats) {
            traits.append(trait)
            apply(trait.effects(for: position))
            log("pc.event.traitEarned", [.key(trait.nameKey)])
            earned.append(trait)
        }
        return earned
    }

    /// The squad role the world sees follows the coach's trust.
    mutating func syncRole() {
        let role: SquadRole = coachConfidence >= PlayerCareer.starterConfidence ? .starter : (age <= 21 ? .prospect : .rotation)
        if player?.role != role { world.updatePlayer(playerID) { $0.role = role } }
    }

    /// Where the footballer's ability alone would put him in his club's pecking order, as a confidence level.
    func meritConfidence() -> Double {
        guard let p = player, let club else { return 50 }
        let line = p.position.line
        let places = max(1, club.tactic.formation.slots.filter { $0.position.line == line }.count)
        let ahead = world.players(of: club.id).filter { $0.id != p.id && $0.position.line == line && $0.overall > p.overall }.count
        if ahead < places { return 80 }
        if ahead < places * 2 { return 58 }
        if ahead < places * 3 { return 45 }
        return 38
    }

    // MARK: Skill tree

    func skillState(_ id: String) -> PlayerSkillState? {
        guard let node = PlayerSkillTree.node(id), let p = player else { return nil }
        if unlockedSkills.contains(id) { return .unlocked }
        if node.branch.isGoalkeeping != (p.position == .gk) { return .wrongPosition }
        let missing = node.prerequisites.filter { !unlockedSkills.contains($0) }
        if !missing.isEmpty { return .missingPrerequisites(missing) }
        if xp < node.cost { return .notEnoughXP(missing: node.cost - xp) }
        return .available
    }

    /// Spends experience on a node. Nothing happens unless its prerequisites and its cost are met.
    @discardableResult
    mutating func unlockSkill(_ id: String) -> Bool {
        guard !retired, skillState(id) == .available, let node = PlayerSkillTree.node(id) else { return false }
        xp -= node.cost
        unlockedSkills.append(id)
        apply(node.effects)
        log("pc.event.skillUnlocked", [.key(node.nameKey)])
        return true
    }

    // MARK: Boots

    /// Changes the pair the footballer wears. Which pairs the user owns is the profile's business.
    mutating func equipBoot(_ id: Int) {
        guard BootCatalog.all.indices.contains(id) else { return }
        world.updatePlayer(playerID) { $0.boot = id }
    }
}

enum CareerBoots {
    /// The chosen pair when it is a starter model, otherwise the first starter pair that suits the position.
    static func starter(_ id: Int, position: Position) -> Int {
        let starters = PlayerCreation.starterBoots
        if starters.contains(where: { $0.id == id }) { return id }
        let preferred = BootCatalog.model(BootCatalog.defaultBoot(for: position, seed: 0)).family
        return starters.first { $0.family == preferred }?.id ?? starters.first?.id ?? 0
    }
}
