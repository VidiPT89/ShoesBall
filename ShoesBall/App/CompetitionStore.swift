import Foundation
import Observation

/// A league, cup or tournament the user set up, with what is needed to carry it on later.
struct CustomCompetition: Codable {
    var competition: Competition
    var halfMinutes = 6
    var difficulty: Difficulty = .professional
    var seed: UInt64 = 1
    /// Goals per player, for the scorers' list.
    var scorers: [Int: Int] = [:]
    var scorerNames: [Int: String] = [:]
    var scorerTeams: [Int: Int] = [:]
    /// Assists per player. The names and teams are kept with those of the scorers.
    var assists: [Int: Int] = [:]

    init(competition: Competition, halfMinutes: Int, difficulty: Difficulty, seed: UInt64) {
        self.competition = competition
        self.halfMinutes = halfMinutes
        self.difficulty = difficulty
        self.seed = seed
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        competition = try c.decode(Competition.self, forKey: .competition)
        halfMinutes = try c.decodeIfPresent(Int.self, forKey: .halfMinutes) ?? 6
        difficulty = try c.decodeIfPresent(Difficulty.self, forKey: .difficulty) ?? .professional
        seed = try c.decodeIfPresent(UInt64.self, forKey: .seed) ?? 1
        scorers = try c.decodeIfPresent([Int: Int].self, forKey: .scorers) ?? [:]
        scorerNames = try c.decodeIfPresent([Int: String].self, forKey: .scorerNames) ?? [:]
        scorerTeams = try c.decodeIfPresent([Int: Int].self, forKey: .scorerTeams) ?? [:]
        assists = try c.decodeIfPresent([Int: Int].self, forKey: .assists) ?? [:]
    }
}

/// Holds the competition in progress and writes it to disk after every result.
@Observable
final class CompetitionStore {
    private(set) var current: CustomCompetition?
    /// True when a file was found but could not be read; it is kept on disk untouched until the user starts over.
    private(set) var unreadable = false
    private let url: URL

    init(folder: URL) {
        url = folder.appendingPathComponent("competition.json")
        guard FileManager.default.fileExists(atPath: url.path) else { return }
        if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode(CustomCompetition.self, from: data) {
            current = saved
        } else {
            unreadable = true
        }
    }

    func start(_ made: CustomCompetition) {
        current = made
        unreadable = false
        save()
    }

    func discard() {
        current = nil
        unreadable = false
        try? FileManager.default.removeItem(at: url)
    }

    private func save() {
        guard let current, let data = try? JSONEncoder().encode(current) else { return }
        try? data.write(to: url, options: .atomic)
    }

    /// Everything the engine needs to play one fixture of the competition.
    func matchSetup(for fixture: Fixture, world: World, settings: SettingsData) -> MatchSetup? {
        guard let current else { return nil }
        let competition = current.competition
        let humans = [fixture.home, fixture.away].enumerated().filter { competition.humanTeams.contains($0.element) }.map(\.offset)
        var setup = QuickMatchView.setup(world: world, home: fixture.home, away: fixture.away, settings: settings, side: humans.first,
                                         weather: .clear, time: fixture.round % 2 == 0 ? .night : .afternoon, extraTime: false,
                                         seed: SeededRandom(seed: current.seed).fork(UInt64(fixture.id) &+ 1).state)
        var base = MatchRules()
        base.halfMinutes = current.halfMinutes
        setup.rules = competition.rules(for: fixture, base: base)
        if case .aggregate(let home, let away) = competition.decider(for: fixture) {
            setup.aggregate = AggregateScore(home: home, away: away)
        }
        setup.difficulty = current.difficulty
        setup.competition = competition.name
        // Two of the user's teams meeting each other is a match for two players.
        if humans.count == 2, let first = setup.controllers.first {
            var second = first
            second.team = 1
            setup.controllers.append(second)
        }
        return setup
    }

    /// Stores the result of a played fixture, then lets the rest of that round be played out.
    /// False when the result does not belong to this competition, as with a match left over from an earlier one.
    @discardableResult
    func record(_ result: MatchResult, fixtureID: Int, home: Int, away: Int) -> Bool {
        guard var saved = current, let fixture = saved.competition.fixture(fixtureID), fixture.home == home, fixture.away == away else { return false }
        guard saved.competition.submit(fixtureID: fixtureID, result: result) else { return false }
        tally(result, fixture: fixture, into: &saved)
        current = saved
        save()
        return true
    }

    /// Plays one fixture with the quick model.
    func simulate(fixtureID: Int, world: World) {
        guard var saved = current, let fixture = saved.competition.fixture(fixtureID), fixture.isReady, !fixture.isPlayed else { return }
        let teams = world.matchTeams(home: fixture.home, away: fixture.away)
        var base = MatchRules()
        base.halfMinutes = saved.halfMinutes
        var aggregate: (home: Int, away: Int)?
        if case .aggregate(let home, let away) = saved.competition.decider(for: fixture) { aggregate = (home, away) }
        let result = QuickSim.simulate(home: teams.home, away: teams.away, rules: saved.competition.rules(for: fixture, base: base),
                                       seed: SeededRandom(seed: saved.seed).fork(UInt64(fixture.id) &+ 1).state,
                                       neutralVenue: fixture.neutral, aggregate: aggregate)
        guard saved.competition.submit(fixtureID: fixtureID, result: result) else { return }
        tally(result, fixture: fixture, into: &saved)
        current = saved
        save()
    }

    /// Plays every fixture of the coming round that no user team is in. With `includingHuman`, the user's too.
    func simulateRound(world: World, includingHuman: Bool) {
        guard let competition = current?.competition else { return }
        for fixture in competition.nextFixtures where includingHuman || !competition.isHuman(fixture) {
            simulate(fixtureID: fixture.id, world: world)
        }
    }

    private func tally(_ result: MatchResult, fixture: Fixture, into saved: inout CustomCompetition) {
        for goal in result.goals where !goal.ownGoal {
            saved.scorers[goal.scorerID, default: 0] += 1
            saved.scorerNames[goal.scorerID] = goal.scorerName
            saved.scorerTeams[goal.scorerID] = goal.team == 0 ? fixture.home : fixture.away
            if let maker = goal.assistID, let line = result.lines.first(where: { $0.playerID == maker && $0.team == goal.team }) {
                saved.assists[maker, default: 0] += 1
                saved.scorerNames[maker] = line.name
                saved.scorerTeams[maker] = goal.team == 0 ? fixture.home : fixture.away
            }
        }
    }
}
