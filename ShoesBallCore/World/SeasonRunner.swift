import Foundation

struct PlayedFixture: Hashable {
    var slot: SeasonSlot
    var fixture: Fixture
    var result: MatchResult
}

struct DayReport: Hashable {
    var day: Int
    /// Matches simulated by this call.
    var played: [PlayedFixture] = []
    /// Matches of user-controlled teams that still have to be played before the day can end.
    var pending: [SeasonFixture] = []
    /// True when the calendar moved on to the next day.
    var dayClosed = false
}

/// Moves a season forward one day at a time: plays the fixtures nobody controls,
/// keeps tables, tallies, fitness and discipline up to date, and closes the season.
enum SeasonRunner {
    // MARK: Day by day

    /// Simulates today's fixtures except those of user-controlled teams. When nothing is left to play
    /// the day is closed: players recover, wages are paid and `season.day` advances.
    /// Record the user's own results with `record` and call this again to close the day.
    @discardableResult
    static func simulateDay(world: inout World, season: inout SeasonState, userClubs: Set<Int> = [],
                            userNations: Set<Int> = [], rules: MatchRules = MatchRules()) -> DayReport {
        var report = DayReport(day: season.day)
        guard !season.isOver else { return report }
        for item in season.unplayedFixtures(onDay: season.day) {
            let users = item.slot.isInternational ? userNations : userClubs
            if users.contains(item.fixture.home) || users.contains(item.fixture.away) {
                report.pending.append(item)
                continue
            }
            if !item.slot.isInternational {
                world.autoSelectLineup(clubID: item.fixture.home)
                world.autoSelectLineup(clubID: item.fixture.away)
            }
            let result = simulate(item, world: world, season: season, rules: rules)
            if record(result, for: item, world: &world, season: &season) {
                let fixture = season.competition(item.slot)?.fixture(item.fixture.id) ?? item.fixture
                report.played.append(PlayedFixture(slot: item.slot, fixture: fixture, result: result))
            }
        }
        if report.pending.isEmpty {
            closeDay(world: &world, season: &season)
            report.dayClosed = true
        }
        return report
    }

    /// Plays one fixture with the quick model, without recording it.
    static func simulate(_ item: SeasonFixture, world: World, season: SeasonState, rules: MatchRules = MatchRules()) -> MatchResult {
        let setup = matchSetup(for: item, world: world, season: season, rules: rules)
        var aggregate: (home: Int, away: Int)?
        if let competition = season.competition(item.slot), case .aggregate(let home, let away) = competition.decider(for: item.fixture) {
            aggregate = (home, away)
        }
        return QuickSim.simulate(home: setup.home, away: setup.away, rules: setup.rules, seed: setup.seed,
                                 neutralVenue: item.fixture.neutral, aggregate: aggregate)
    }

    /// Everything the match engine needs to play this fixture: both teams, the rules the competition
    /// imposes, the ground and a seed of its own.
    static func matchSetup(for item: SeasonFixture, world: World, season: SeasonState, rules: MatchRules = MatchRules()) -> MatchSetup {
        var setup = MatchSetup()
        if item.slot.isInternational {
            setup.home = world.nationalTeam(nationID: item.fixture.home)
            setup.away = world.nationalTeam(nationID: item.fixture.away)
            if setup.home.kit.clashes(with: setup.away.kit) {
                let spare = setup.away.kit
                setup.away.kit = Kit(pattern: .plain, primary: spare.secondary, secondary: spare.primary,
                                     shorts: spare.primary, socks: spare.secondary)
            }
        } else {
            let teams = world.matchTeams(home: item.fixture.home, away: item.fixture.away)
            setup.home = teams.home
            setup.away = teams.away
            setup.stadium = world.club(item.fixture.home)?.stadium ?? Stadium()
        }
        setup.rules = season.competition(item.slot)?.rules(for: item.fixture, base: rules) ?? rules
        if let competition = season.competition(item.slot), case .aggregate(let home, let away) = competition.decider(for: item.fixture) {
            setup.aggregate = AggregateScore(home: home, away: away)
        }
        setup.seed = fixtureSeed(item, season: season)
        setup.competition = world.competitionName(item.slot)
        return setup
    }

    static func fixtureSeed(_ item: SeasonFixture, season: SeasonState) -> UInt64 {
        let slotIndex = UInt64(season.entries.firstIndex { $0.slot == item.slot } ?? 0)
        return SeededRandom(seed: season.seed).fork(slotIndex &* 10_007 &+ UInt64(item.fixture.id) &+ 1).state
    }

    /// Stores a result, simulated or played, and applies what follows from it: table or bracket,
    /// tallies, form, fitness, injuries, suspensions and gate money.
    /// Returns false when the competition refuses it (for instance a level knockout tie without a shootout).
    @discardableResult
    static func record(_ result: MatchResult, for item: SeasonFixture, world: inout World, season: inout SeasonState) -> Bool {
        var accepted = false
        season.update(item.slot) { accepted = $0.submit(fixtureID: item.fixture.id, result: result) }
        guard accepted, !item.slot.isInternational else { return accepted }

        var rng = SeededRandom(seed: fixtureSeed(item, season: season) ^ 0xA5A5_5A5A)
        let clubs = [item.fixture.home, item.fixture.away]
        // Bans are served by this match, whether or not the player was named in the squad.
        for clubID in clubs {
            for id in world.playerIDs(of: clubID) where (world.player(id)?.suspendedMatches ?? 0) > 0 {
                world.updatePlayer(id) { $0.suspendedMatches -= 1 }
            }
        }
        let goals = [result.homeGoals, result.awayGoals]
        for line in result.lines where line.played {
            let team = clamp(line.team, 0, 1)
            let margin = goals[team] - goals[1 - team]
            let cleanSheet = goals[1 - team] == 0 && line.stats.minutes >= 60 && line.position.line.rawValue <= PitchLine.defence.rawValue
            let injuryDays = line.injured ? injuryLength(rng: &rng) : 0
            world.updatePlayer(line.playerID) { p in
                guard p.clubID == clubs[team] else { return }
                apply(line, to: &p, margin: margin, cleanSheet: cleanSheet, injuryDays: injuryDays)
            }
        }
        if !item.fixture.neutral, let home = world.club(item.fixture.home) {
            let gate = Economy.gateReceipts(for: home)
            world.updateClub(home.id) { $0.balance += gate }
        }
        return true
    }

    private static func apply(_ line: PlayerMatchLine, to p: inout Player, margin: Int, cleanSheet: Bool, injuryDays: Int) {
        p.season.appearances += 1
        p.season.goals += line.stats.goals
        p.season.assists += line.stats.assists
        p.season.ratingTotal += line.stats.rating
        if cleanSheet { p.season.cleanSheets += 1 }
        if line.sentOff {
            p.season.redCards += 1
            p.suspendedMatches += 1
        } else if line.yellowCards > 0 {
            p.season.yellowCards += line.yellowCards
            p.yellowsAccumulated += line.yellowCards
            if p.yellowsAccumulated >= yellowsForBan {
                p.yellowsAccumulated -= yellowsForBan
                p.suspendedMatches += 1
            }
        }
        // Tiredness comes from the minutes played, so both engines cost the same.
        let cost = line.stats.minutes / 90 * (38 - Double(p.attributes.stamina) * 0.12)
        p.fitness = clamp(p.fitness - Int(cost.rounded()), 25, 100)
        p.form = clamp(Int((Double(p.form) * 0.8 + (50 + (line.stats.rating - 6.5) * 22) * 0.2).rounded()), 0, 100)
        p.morale = clamp(p.morale + (margin > 0 ? 2 : (margin < 0 ? -2 : 0)), 20, 100)
        if injuryDays > 0 { p.injuryDays = max(p.injuryDays, injuryDays) }
    }

    static let yellowsForBan = 5
    static let dailyRecovery = 5

    /// Most injuries are knocks of a week; a few end a season.
    static func injuryLength(rng: inout SeededRandom) -> Int {
        let roll = rng.unit()
        if roll < 0.6 { return rng.int(3...10) }
        if roll < 0.9 { return rng.int(11...35) }
        return rng.int(36...120)
    }

    private static func closeDay(world: inout World, season: inout SeasonState) {
        world.updateAllPlayers { p in
            if p.injuryDays > 0 {
                p.injuryDays -= 1
                // Back from injury fit enough to sit on the bench, not to start.
                if p.injuryDays == 0 { p.fitness = min(p.fitness, 80) }
            }
            if p.fitness < 100 { p.fitness = min(100, p.fitness + dailyRecovery) }
        }
        if season.day % 7 == 6 { payWeek(world: &world) }
        season.day += 1
    }

    private static func payWeek(world: inout World) {
        for club in world.clubs {
            let wages = world.players(of: club.id).reduce(0) { $0 + $1.weeklyWage }
            let income = Economy.weeklyIncome(reputation: club.reputation)
            world.updateClub(club.id) { $0.balance += income - wages }
        }
    }

    // MARK: Whole seasons

    /// Plays every remaining day of the season with nobody in control, then closes it and
    /// leaves `season` ready for the next one.
    @discardableResult
    static func simulateSeason(world: inout World, season: inout SeasonState, rules: MatchRules = MatchRules()) -> SeasonSummary {
        while !season.isOver {
            simulateDay(world: &world, season: &season, rules: rules)
        }
        let summary = endSeason(world: &world, season: season)
        season = world.makeSeason()
        return summary
    }
}
