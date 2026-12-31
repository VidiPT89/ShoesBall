import Foundation

// MARK: - Round robin

enum RoundRobin {
    /// Match days of a round robin (circle method). With an odd number of teams one rests each day.
    /// In a double round robin the second half repeats the first with the venues swapped.
    static func rounds(teams: [Int], double: Bool = true) -> [[(home: Int, away: Int)]] {
        guard teams.count >= 2 else { return [] }
        let rest = Int.min
        var ring = teams
        if ring.count % 2 == 1 { ring.append(rest) }
        let n = ring.count
        var result: [[(home: Int, away: Int)]] = []
        for round in 0..<(n - 1) {
            var day: [(home: Int, away: Int)] = []
            for i in 0..<(n / 2) {
                let a = ring[i], b = ring[n - 1 - i]
                if a == rest || b == rest { continue }
                // The fixed team alternates venue every day; the others alternate along the ring.
                let firstAtHome = i == 0 ? round % 2 == 0 : i % 2 == 1
                day.append(firstAtHome ? (a, b) : (b, a))
            }
            result.append(day)
            ring.insert(ring.removeLast(), at: 1)
        }
        if double {
            result += result.map { day in day.map { (home: $0.away, away: $0.home) } }
        }
        return result
    }
}

// MARK: - League table

struct TableRow: Codable, Hashable, Identifiable {
    var teamID: Int
    var played = 0
    var won = 0
    var drawn = 0
    var lost = 0
    var goalsFor = 0
    var goalsAgainst = 0
    var points = 0

    var id: Int { teamID }
    var goalDifference: Int { goalsFor - goalsAgainst }

    init(teamID: Int) {
        self.teamID = teamID
    }

    fileprivate mutating func add(scored: Int, conceded: Int, pointsForWin: Int) {
        played += 1
        goalsFor += scored
        goalsAgainst += conceded
        if scored > conceded {
            won += 1
            points += pointsForWin
        } else if scored == conceded {
            drawn += 1
            points += 1
        } else {
            lost += 1
        }
    }
}

struct LeagueTable: Hashable {
    private struct Played: Hashable {
        var home: Int
        var away: Int
        var homeGoals: Int
        var awayGoals: Int
    }

    private(set) var rows: [TableRow]
    private var played: [Played] = []
    var pointsForWin = 3

    init(teams: [Int], pointsForWin: Int = 3) {
        rows = teams.map { TableRow(teamID: $0) }
        self.pointsForWin = pointsForWin
    }

    mutating func record(home: Int, away: Int, homeGoals: Int, awayGoals: Int) {
        guard let h = rows.firstIndex(where: { $0.teamID == home }),
              let a = rows.firstIndex(where: { $0.teamID == away }) else { return }
        rows[h].add(scored: homeGoals, conceded: awayGoals, pointsForWin: pointsForWin)
        rows[a].add(scored: awayGoals, conceded: homeGoals, pointsForWin: pointsForWin)
        played.append(Played(home: home, away: away, homeGoals: homeGoals, awayGoals: awayGoals))
    }

    /// Points, goal difference, goals scored, then the matches between the teams still level, then the id.
    var standings: [TableRow] {
        func key(_ r: TableRow) -> [Int] { [r.points, r.goalDifference, r.goalsFor] }
        let sorted = rows.sorted { a, b in
            let ka = key(a), kb = key(b)
            return ka != kb ? ka.lexicographicallyPrecedes(kb, by: >) : a.teamID < b.teamID
        }
        var result: [TableRow] = []
        var start = 0
        while start < sorted.count {
            var end = start + 1
            while end < sorted.count && key(sorted[end]) == key(sorted[start]) { end += 1 }
            let level = Array(sorted[start..<end])
            result += level.count > 1 ? orderedByHeadToHead(level) : level
            start = end
        }
        return result
    }

    private func orderedByHeadToHead(_ level: [TableRow]) -> [TableRow] {
        let ids = Set(level.map(\.teamID))
        var mini = LeagueTable(teams: level.map(\.teamID), pointsForWin: pointsForWin)
        for match in played where ids.contains(match.home) && ids.contains(match.away) {
            mini.record(home: match.home, away: match.away, homeGoals: match.homeGoals, awayGoals: match.awayGoals)
        }
        let order = mini.rows.sorted { a, b in
            let ka = [a.points, a.goalDifference, a.goalsFor], kb = [b.points, b.goalDifference, b.goalsFor]
            return ka != kb ? ka.lexicographicallyPrecedes(kb, by: >) : a.teamID < b.teamID
        }
        return order.compactMap { row in level.first { $0.teamID == row.teamID } }
    }

    func position(of teamID: Int) -> Int? {
        standings.firstIndex { $0.teamID == teamID }
    }
}

// MARK: - Fixtures

struct FixtureScore: Codable, Hashable {
    /// Goals after ninety minutes, or after extra time when it was played.
    var home: Int
    var away: Int
    var homeShootout: Int?
    var awayShootout: Int?
    var extraTime = false

    init(home: Int, away: Int, homeShootout: Int? = nil, awayShootout: Int? = nil, extraTime: Bool = false) {
        self.home = home
        self.away = away
        self.homeShootout = homeShootout
        self.awayShootout = awayShootout
        self.extraTime = extraTime
    }

    init(_ result: MatchResult) {
        self.init(home: result.homeGoals, away: result.awayGoals, homeShootout: result.homeShootout,
                  awayShootout: result.awayShootout, extraTime: result.wentToExtraTime)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        home = try c.decodeIfPresent(Int.self, forKey: .home) ?? 0
        away = try c.decodeIfPresent(Int.self, forKey: .away) ?? 0
        homeShootout = try c.decodeIfPresent(Int.self, forKey: .homeShootout)
        awayShootout = try c.decodeIfPresent(Int.self, forKey: .awayShootout)
        extraTime = try c.decodeIfPresent(Bool.self, forKey: .extraTime) ?? false
    }

    /// 0 home, 1 away, nil when the shootout did not happen or was not recorded.
    var shootoutWinner: Int? {
        guard let h = homeShootout, let a = awayShootout, h != a else { return nil }
        return h > a ? 0 : 1
    }
}

struct Fixture: Codable, Hashable, Identifiable {
    var id: Int
    /// Match day within the competition, from 0.
    var round: Int
    /// Team ids; -1 while a knockout place is still open.
    var home: Int
    var away: Int
    /// Group index in a group stage or league, -1 in the knockout rounds.
    var group = -1
    /// Index of the knockout tie, -1 in a group stage or league.
    var tie = -1
    /// 0 for a single match, 1 and 2 for the legs of a two-legged tie.
    var leg = 0
    var neutral = false
    var score: FixtureScore?

    var isPlayed: Bool { score != nil }
    var isReady: Bool { home >= 0 && away >= 0 }

    init(id: Int, round: Int, home: Int, away: Int, group: Int = -1, tie: Int = -1, leg: Int = 0, neutral: Bool = false) {
        self.id = id
        self.round = round
        self.home = home
        self.away = away
        self.group = group
        self.tie = tie
        self.leg = leg
        self.neutral = neutral
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        round = try c.decodeIfPresent(Int.self, forKey: .round) ?? 0
        home = try c.decodeIfPresent(Int.self, forKey: .home) ?? -1
        away = try c.decodeIfPresent(Int.self, forKey: .away) ?? -1
        group = try c.decodeIfPresent(Int.self, forKey: .group) ?? -1
        tie = try c.decodeIfPresent(Int.self, forKey: .tie) ?? -1
        leg = try c.decodeIfPresent(Int.self, forKey: .leg) ?? 0
        neutral = try c.decodeIfPresent(Bool.self, forKey: .neutral) ?? false
        score = try c.decodeIfPresent(FixtureScore.self, forKey: .score)
    }

    func involves(_ team: Int) -> Bool { home == team || away == team }
}

struct KnockoutTie: Codable, Hashable, Identifiable {
    static let open = -1
    static let bye = -2

    var id: Int
    /// Knockout round, 0 for the first one. The last round is the final.
    var round: Int
    /// Place within the round; the winner moves to place `slot / 2` of the next round.
    var slot: Int
    /// Team ids, `open` until known, `bye` for an empty place. `first` hosts a single match and the first leg.
    var first = KnockoutTie.open
    var second = KnockoutTie.open
    var fixtures: [Int] = []
    var winner = KnockoutTie.open

    init(id: Int, round: Int, slot: Int) {
        self.id = id
        self.round = round
        self.slot = slot
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        round = try c.decodeIfPresent(Int.self, forKey: .round) ?? 0
        slot = try c.decodeIfPresent(Int.self, forKey: .slot) ?? 0
        first = try c.decodeIfPresent(Int.self, forKey: .first) ?? KnockoutTie.open
        second = try c.decodeIfPresent(Int.self, forKey: .second) ?? KnockoutTie.open
        fixtures = try c.decodeIfPresent([Int].self, forKey: .fixtures) ?? []
        winner = try c.decodeIfPresent(Int.self, forKey: .winner) ?? KnockoutTie.open
    }

    var isDecided: Bool { winner >= 0 }
}

/// What a fixture needs beyond ninety minutes.
enum FixtureDecider: Hashable {
    /// A draw is a valid result.
    case none
    /// Single knockout match: extra time, then penalties.
    case winnerNeeded
    /// Second leg: extra time and penalties only when the tie is level on aggregate.
    /// The goals are those of this fixture's home and away teams in the first leg.
    case aggregate(home: Int, away: Int)
}

// MARK: - Competition

enum CompetitionFormat: String, Codable, CaseIterable {
    case league, cup, groupsAndKnockout
}

struct CompetitionSettings: Codable, Hashable {
    /// League and group stage: every pair meets home and away.
    var doubleRoundRobin = true
    var twoLeggedTies = false
    var singleLegFinal = true
    var neutralFinal = true
    var groupSize = 4
    var qualifiersPerGroup = 2
    var pointsForWin = 3

    init(doubleRoundRobin: Bool = true, twoLeggedTies: Bool = false, singleLegFinal: Bool = true,
         neutralFinal: Bool = true, groupSize: Int = 4, qualifiersPerGroup: Int = 2, pointsForWin: Int = 3) {
        self.doubleRoundRobin = doubleRoundRobin
        self.twoLeggedTies = twoLeggedTies
        self.singleLegFinal = singleLegFinal
        self.neutralFinal = neutralFinal
        self.groupSize = groupSize
        self.qualifiersPerGroup = qualifiersPerGroup
        self.pointsForWin = pointsForWin
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        doubleRoundRobin = try c.decodeIfPresent(Bool.self, forKey: .doubleRoundRobin) ?? true
        twoLeggedTies = try c.decodeIfPresent(Bool.self, forKey: .twoLeggedTies) ?? false
        singleLegFinal = try c.decodeIfPresent(Bool.self, forKey: .singleLegFinal) ?? true
        neutralFinal = try c.decodeIfPresent(Bool.self, forKey: .neutralFinal) ?? true
        groupSize = try c.decodeIfPresent(Int.self, forKey: .groupSize) ?? 4
        qualifiersPerGroup = try c.decodeIfPresent(Int.self, forKey: .qualifiersPerGroup) ?? 2
        pointsForWin = try c.decodeIfPresent(Int.self, forKey: .pointsForWin) ?? 3
    }
}

/// A league, a knockout cup or a tournament with groups, for 4 to 32 teams.
/// It hands out the next fixtures, takes their results and moves itself forward until there is a champion.
struct Competition: Codable, Hashable, Identifiable {
    static let teamRange = 4...32

    var id: Int
    var name: String
    var format: CompetitionFormat
    var settings: CompetitionSettings
    var teams: [Int]
    /// Teams played by people; several are allowed.
    var humanTeams: [Int]
    /// One entry for a league, one per group in a tournament, empty for a cup.
    private(set) var groups: [[Int]]
    private(set) var fixtures: [Fixture]
    private(set) var ties: [KnockoutTie]
    /// Match day on which the knockout rounds begin.
    private(set) var knockoutStart: Int
    private(set) var championID: Int

    enum CodingKeys: String, CodingKey {
        case id, name, format, settings, teams, humanTeams, groups, fixtures, ties, knockoutStart, championID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(Int.self, forKey: .id) ?? 0
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        format = try c.decodeIfPresent(CompetitionFormat.self, forKey: .format) ?? .league
        settings = try c.decodeIfPresent(CompetitionSettings.self, forKey: .settings) ?? CompetitionSettings()
        teams = try c.decodeIfPresent([Int].self, forKey: .teams) ?? []
        humanTeams = try c.decodeIfPresent([Int].self, forKey: .humanTeams) ?? []
        groups = try c.decodeIfPresent([[Int]].self, forKey: .groups) ?? []
        fixtures = try c.decodeIfPresent([Fixture].self, forKey: .fixtures) ?? []
        ties = try c.decodeIfPresent([KnockoutTie].self, forKey: .ties) ?? []
        knockoutStart = try c.decodeIfPresent(Int.self, forKey: .knockoutStart) ?? 0
        championID = try c.decodeIfPresent(Int.self, forKey: .championID) ?? -1
    }

    private init(id: Int, name: String, format: CompetitionFormat, settings: CompetitionSettings, teams: [Int], humanTeams: [Int]) {
        self.id = id
        self.name = name
        self.format = format
        self.settings = settings
        self.teams = teams
        self.humanTeams = humanTeams
        groups = []
        fixtures = []
        ties = []
        knockoutStart = 0
        championID = -1
    }

    // MARK: Building

    static func league(id: Int = 0, name: String, teams: [Int], humanTeams: [Int] = [],
                       settings: CompetitionSettings = CompetitionSettings()) -> Competition {
        var c = Competition(id: id, name: name, format: .league, settings: settings, teams: teams, humanTeams: humanTeams)
        c.groups = [teams]
        c.addGroupFixtures()
        return c
    }

    /// Knockout cup. Teams are seeded in the order given: when the field is not a power of two,
    /// the first ones go straight to the second round.
    static func cup(id: Int = 0, name: String, teams: [Int], humanTeams: [Int] = [],
                    settings: CompetitionSettings = CompetitionSettings()) -> Competition {
        var c = Competition(id: id, name: name, format: .cup, settings: settings, teams: teams, humanTeams: humanTeams)
        c.buildBracket(entrants: teams.count)
        c.seat(teams)
        return c
    }

    /// Group stage followed by knockout rounds. Without `groups`, the teams are dealt in order into
    /// groups of `settings.groupSize` where the number allows it (group sizes then differ by one at most).
    static func tournament(id: Int = 0, name: String, teams: [Int], groups: [[Int]]? = nil, humanTeams: [Int] = [],
                           settings: CompetitionSettings = CompetitionSettings(doubleRoundRobin: false)) -> Competition {
        var c = Competition(id: id, name: name, format: .groupsAndKnockout, settings: settings, teams: teams, humanTeams: humanTeams)
        c.groups = groups ?? Competition.deal(teams, groupSize: settings.groupSize)
        c.addGroupFixtures()
        c.knockoutStart = (c.fixtures.map(\.round).max() ?? -1) + 1
        c.buildBracket(entrants: c.qualifierCount)
        return c
    }

    static func deal(_ teams: [Int], groupSize: Int) -> [[Int]] {
        let size = max(3, groupSize)
        let count = max(1, (teams.count + size / 2) / size)
        var groups = Array(repeating: [Int](), count: count)
        // Dealt like cards, so that seeds given first are spread over the groups.
        for (i, team) in teams.enumerated() { groups[i % count].append(team) }
        return groups
    }

    private var qualifierCount: Int {
        groups.reduce(0) { $0 + min(settings.qualifiersPerGroup, $1.count) }
    }

    private mutating func addGroupFixtures() {
        for (g, members) in groups.enumerated() {
            let rounds = RoundRobin.rounds(teams: members, double: settings.doubleRoundRobin)
            for (round, day) in rounds.enumerated() {
                for match in day {
                    fixtures.append(Fixture(id: fixtures.count, round: round, home: match.home, away: match.away, group: g))
                }
            }
        }
        fixtures.sort { ($0.round, $0.id) < ($1.round, $1.id) }
        for i in fixtures.indices { fixtures[i].id = i }
    }

    /// Creates every tie and fixture of the knockout rounds with their places still open.
    private mutating func buildBracket(entrants: Int) {
        guard entrants >= 2 else { return }
        var size = 2
        while size < entrants { size *= 2 }
        var tiesInRound = size / 2
        var round = 0
        var day = knockoutStart
        while tiesInRound >= 1 {
            let isFinal = tiesInRound == 1
            let legs = settings.twoLeggedTies && !(isFinal && settings.singleLegFinal) ? 2 : 1
            for slot in 0..<tiesInRound {
                var tie = KnockoutTie(id: ties.count, round: round, slot: slot)
                for leg in 0..<legs {
                    let fixture = Fixture(id: fixtures.count, round: day + leg, home: -1, away: -1, tie: tie.id,
                                          leg: legs == 2 ? leg + 1 : 0, neutral: isFinal && legs == 1 && settings.neutralFinal)
                    tie.fixtures.append(fixture.id)
                    fixtures.append(fixture)
                }
                ties.append(tie)
            }
            day += legs
            round += 1
            tiesInRound /= 2
        }
        // Empty places are spread evenly over the first round.
        let firstRound = size / 2
        let byes = size - entrants
        for slot in 0..<firstRound where (slot + 1) * byes / firstRound > slot * byes / firstRound {
            ties[slot].second = KnockoutTie.bye
        }
    }

    /// Puts the entrants into the first round: the first ones take the byes, the rest meet best against worst.
    private mutating func seat(_ entrants: [Int]) {
        let firstRound = ties.filter { $0.round == 0 }
        let byeTies = firstRound.filter { $0.second == KnockoutTie.bye }
        let fullTies = firstRound.filter { $0.second != KnockoutTie.bye }
        var pairs: [(tie: Int, first: Int, second: Int)] = []
        for (i, tie) in byeTies.enumerated() where i < entrants.count {
            pairs.append((tie.id, entrants[i], KnockoutTie.bye))
        }
        let rest = Array(entrants.dropFirst(byeTies.count))
        for (i, tie) in fullTies.enumerated() where rest.count - 1 - i > i {
            pairs.append((tie.id, rest[i], rest[rest.count - 1 - i]))
        }
        place(pairs)
    }

    private mutating func place(_ pairs: [(tie: Int, first: Int, second: Int)]) {
        for pair in pairs {
            ties[pair.tie].first = pair.first
            ties[pair.tie].second = pair.second
            syncFixtures(ofTie: pair.tie)
        }
        for pair in pairs where pair.second == KnockoutTie.bye {
            decide(tie: pair.tie, winner: pair.first)
        }
    }

    private mutating func syncFixtures(ofTie index: Int) {
        let tie = ties[index]
        guard tie.first >= 0, tie.second >= 0 else { return }
        for (leg, fixtureID) in tie.fixtures.enumerated() {
            fixtures[fixtureID].home = leg == 0 ? tie.first : tie.second
            fixtures[fixtureID].away = leg == 0 ? tie.second : tie.first
        }
    }

    private mutating func decide(tie index: Int, winner: Int) {
        ties[index].winner = winner
        let tie = ties[index]
        guard let next = ties.firstIndex(where: { $0.round == tie.round + 1 && $0.slot == tie.slot / 2 }) else {
            championID = winner
            return
        }
        if tie.slot % 2 == 0 {
            ties[next].first = winner
        } else {
            ties[next].second = winner
        }
        syncFixtures(ofTie: next)
    }

    /// Group winners and runners-up enter the bracket so that two teams from one group
    /// cannot meet again before the final when the numbers allow it.
    private mutating func seatQualifiers() {
        let tables = groups.indices.map { table(group: $0) }
        let winners = tables.compactMap { $0.first?.teamID }
        let runners = settings.qualifiersPerGroup >= 2 ? tables.compactMap { $0.count > 1 ? $0[1].teamID : nil } : []
        let firstRound = ties.filter { $0.round == 0 }
        let crossed = winners.count == runners.count && winners.count % 2 == 0 && firstRound.count == winners.count
            && settings.qualifiersPerGroup == 2
        guard crossed else {
            var ranked: [TableRow] = tables.compactMap(\.first)
            ranked.sort { ($0.points, $0.goalDifference, $0.goalsFor, -$0.teamID) > ($1.points, $1.goalDifference, $1.goalsFor, -$1.teamID) }
            var entrants = ranked.map(\.teamID)
            for place in 1..<max(1, settings.qualifiersPerGroup) {
                entrants += tables.compactMap { $0.count > place ? $0[place].teamID : nil }
            }
            seat(entrants)
            return
        }
        // A1-B2, C1-D2 … in one half and B1-A2, D1-C2 … in the other.
        var pairs: [(winner: Int, runner: Int)] = []
        for g in stride(from: 0, to: winners.count, by: 2) { pairs.append((winners[g], runners[g + 1])) }
        for g in stride(from: 0, to: winners.count, by: 2) { pairs.append((winners[g + 1], runners[g])) }
        // The group winner hosts a single match, or the second leg.
        let twoLegs = firstRound.first.map { $0.fixtures.count == 2 } ?? false
        place(pairs.enumerated().map { i, pair in
            twoLegs ? (firstRound[i].id, pair.runner, pair.winner) : (firstRound[i].id, pair.winner, pair.runner)
        })
    }

    // MARK: Reading

    var isFinished: Bool { championID >= 0 }
    var roundCount: Int { (fixtures.map(\.round).max() ?? -1) + 1 }
    var hasGroups: Bool { !groups.isEmpty }

    func fixture(_ id: Int) -> Fixture? {
        fixtures.indices.contains(id) ? fixtures[id] : nil
    }

    func fixtures(inRound round: Int) -> [Fixture] {
        fixtures.filter { $0.round == round }
    }

    /// The earliest match day that still has something to play.
    var nextRound: Int? {
        fixtures.filter { !$0.isPlayed && $0.isReady }.map(\.round).min()
    }

    /// The unplayed fixtures of the next match day.
    var nextFixtures: [Fixture] {
        guard let round = nextRound else { return [] }
        return fixtures.filter { $0.round == round && !$0.isPlayed && $0.isReady }
    }

    func nextFixture(for team: Int) -> Fixture? {
        fixtures.filter { !$0.isPlayed && $0.isReady && $0.involves(team) }.min { ($0.round, $0.id) < ($1.round, $1.id) }
    }

    func isHuman(_ fixture: Fixture) -> Bool {
        humanTeams.contains(fixture.home) || humanTeams.contains(fixture.away)
    }

    /// Standings of a league (group 0) or of one group of a tournament.
    func table(group: Int = 0) -> [TableRow] {
        guard groups.indices.contains(group) else { return [] }
        var table = LeagueTable(teams: groups[group], pointsForWin: settings.pointsForWin)
        for f in fixtures where f.group == group {
            if let score = f.score { table.record(home: f.home, away: f.away, homeGoals: score.home, awayGoals: score.away) }
        }
        return table.standings
    }

    /// Knockout rounds in order, the final last.
    var bracket: [[KnockoutTie]] {
        let rounds = (ties.map(\.round).max() ?? -1) + 1
        return (0..<rounds).map { round in ties.filter { $0.round == round } }
    }

    /// Goals of the tie's two teams over the legs played so far.
    func aggregate(ofTie index: Int) -> (first: Int, second: Int) {
        guard ties.indices.contains(index) else { return (0, 0) }
        let tie = ties[index]
        var first = 0, second = 0
        for id in tie.fixtures {
            guard let score = fixtures[id].score else { continue }
            first += fixtures[id].home == tie.first ? score.home : score.away
            second += fixtures[id].home == tie.first ? score.away : score.home
        }
        return (first, second)
    }

    func decider(for fixture: Fixture) -> FixtureDecider {
        guard fixture.tie >= 0 else { return .none }
        switch fixture.leg {
        case 0: return .winnerNeeded
        case 1: return .none
        default:
            let tie = ties[fixture.tie]
            guard let firstLeg = tie.fixtures.first.flatMap({ fixtures[$0].score }) else { return .aggregate(home: 0, away: 0) }
            // The second leg is hosted by the team that was away in the first.
            return .aggregate(home: firstLeg.away, away: firstLeg.home)
        }
    }

    /// Match rules for a fixture: knockout matches that cannot end level get extra time and penalties.
    func rules(for fixture: Fixture, base: MatchRules = MatchRules()) -> MatchRules {
        var rules = base
        switch decider(for: fixture) {
        case .none:
            rules.extraTime = false
            rules.shootout = false
        case .winnerNeeded:
            rules.extraTime = true
            rules.shootout = true
        case .aggregate:
            // Whether extra time is needed is only known at the final whistle; see `needsExtraTime`.
            rules.extraTime = false
            rules.shootout = false
        }
        return rules
    }

    /// True when this score, after ninety minutes, leaves the fixture's tie undecided.
    func needsExtraTime(_ fixture: Fixture, homeGoals: Int, awayGoals: Int) -> Bool {
        switch decider(for: fixture) {
        case .none: return false
        case .winnerNeeded: return homeGoals == awayGoals
        case .aggregate(let home, let away): return homeGoals + home == awayGoals + away
        }
    }

    // MARK: Results

    /// Records a result. Returns false, changing nothing, when the fixture is unknown, not ready,
    /// already played, or a knockout result that still leaves the tie level without a shootout.
    @discardableResult
    mutating func submit(fixtureID: Int, score: FixtureScore) -> Bool {
        guard fixtures.indices.contains(fixtureID), !fixtures[fixtureID].isPlayed, fixtures[fixtureID].isReady else { return false }
        let fixture = fixtures[fixtureID]
        if needsExtraTime(fixture, homeGoals: score.home, awayGoals: score.away) && score.shootoutWinner == nil {
            return false
        }
        fixtures[fixtureID].score = score
        if fixture.tie >= 0 {
            resolve(tie: fixture.tie)
        } else if fixtures.allSatisfy({ $0.group < 0 || $0.isPlayed }) {
            finishGroups()
        }
        return true
    }

    @discardableResult
    mutating func submit(fixtureID: Int, result: MatchResult) -> Bool {
        submit(fixtureID: fixtureID, score: FixtureScore(result))
    }

    /// Records a plain score. `shootoutWinner` is 0 for the home team and 1 for the away team;
    /// when the kicks themselves are not known they are stored as 5-4.
    @discardableResult
    mutating func submit(fixtureID: Int, homeGoals: Int, awayGoals: Int, shootoutWinner: Int? = nil,
                         extraTime: Bool = false) -> Bool {
        var score = FixtureScore(home: homeGoals, away: awayGoals, extraTime: extraTime || shootoutWinner != nil)
        if let winner = shootoutWinner {
            score.homeShootout = winner == 0 ? 5 : 4
            score.awayShootout = winner == 0 ? 4 : 5
        }
        return submit(fixtureID: fixtureID, score: score)
    }

    private mutating func resolve(tie index: Int) {
        let tie = ties[index]
        guard tie.fixtures.allSatisfy({ fixtures[$0].isPlayed }), let last = tie.fixtures.last else { return }
        let total = aggregate(ofTie: index)
        if total.first != total.second {
            decide(tie: index, winner: total.first > total.second ? tie.first : tie.second)
        } else if let side = fixtures[last].score?.shootoutWinner {
            decide(tie: index, winner: side == 0 ? fixtures[last].home : fixtures[last].away)
        }
    }

    private mutating func finishGroups() {
        if format == .league {
            championID = table().first?.teamID ?? -1
        } else if format == .groupsAndKnockout && ties.allSatisfy({ $0.first == KnockoutTie.open }) {
            seatQualifiers()
        }
    }
}
