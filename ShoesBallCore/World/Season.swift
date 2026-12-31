import Foundation

/// Which of the world's competitions a fixture belongs to.
enum SeasonSlot: Codable, Hashable {
    case division(league: Int, division: Int)
    case cup(league: Int)
    case continental
    case nations

    /// Nations play the tournament; everything else is between clubs.
    var isInternational: Bool { self == .nations }
}

struct SeasonEntry: Codable, Hashable {
    var slot: SeasonSlot
    var competition: Competition
}

struct CalendarDay: Codable, Hashable {
    /// Day of the season, from 0.
    var day: Int
    var slot: SeasonSlot
    /// Match day of that competition played on this day.
    var round: Int
}

struct SeasonFixture: Hashable, Identifiable {
    var slot: SeasonSlot
    var day: Int
    var fixture: Fixture

    var id: String { "\(slot)-\(fixture.id)" }
}

/// One season of every competition in the world, laid out on a calendar of numbered days.
struct SeasonState: Codable, Hashable {
    /// Days in a season. Matches end around day 285; the rest is the summer break.
    static let length = 300
    static let leagueRounds = 22

    var year: Int
    /// The day about to be played. Reaches `length` when the season is over.
    var day: Int
    var entries: [SeasonEntry]
    var calendar: [CalendarDay]
    var seed: UInt64

    init(year: Int, seed: UInt64, entries: [SeasonEntry], calendar: [CalendarDay]) {
        self.year = year
        self.seed = seed
        self.entries = entries
        self.calendar = calendar.sorted { $0.day < $1.day }
        day = 0
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        year = try c.decodeIfPresent(Int.self, forKey: .year) ?? World.firstSeasonYear
        day = try c.decodeIfPresent(Int.self, forKey: .day) ?? 0
        entries = try c.decodeIfPresent([SeasonEntry].self, forKey: .entries) ?? []
        calendar = try c.decodeIfPresent([CalendarDay].self, forKey: .calendar) ?? []
        seed = try c.decodeIfPresent(UInt64.self, forKey: .seed) ?? 1
    }

    var isOver: Bool { day >= SeasonState.length }
    var hasNationsCup: Bool { competition(.nations) != nil }

    func competition(_ slot: SeasonSlot) -> Competition? {
        entries.first { $0.slot == slot }?.competition
    }

    mutating func update(_ slot: SeasonSlot, _ body: (inout Competition) -> Void) {
        guard let i = entries.firstIndex(where: { $0.slot == slot }) else { return }
        body(&entries[i].competition)
    }

    /// Fixtures scheduled for a day whose teams are known, played or not.
    func fixtures(onDay day: Int) -> [SeasonFixture] {
        var result: [SeasonFixture] = []
        for entry in calendar where entry.day == day {
            guard let competition = competition(entry.slot) else { continue }
            for fixture in competition.fixtures(inRound: entry.round) where fixture.isReady {
                result.append(SeasonFixture(slot: entry.slot, day: day, fixture: fixture))
            }
        }
        return result
    }

    func unplayedFixtures(onDay day: Int) -> [SeasonFixture] {
        fixtures(onDay: day).filter { !$0.fixture.isPlayed }
    }

    /// The first day from today on which a match is still to be played.
    var nextMatchDay: Int? {
        calendar.first { $0.day >= day && !unplayedFixtures(onDay: $0.day).isEmpty }?.day
    }

    /// The club's next match, from today on.
    func nextFixture(forClub clubID: Int) -> SeasonFixture? {
        for entry in calendar where entry.day >= day && !entry.slot.isInternational {
            guard let competition = competition(entry.slot) else { continue }
            if let fixture = competition.fixtures(inRound: entry.round).first(where: { $0.isReady && !$0.isPlayed && $0.involves(clubID) }) {
                return SeasonFixture(slot: entry.slot, day: entry.day, fixture: fixture)
            }
        }
        return nil
    }

    /// Every fixture of a club this season, in calendar order, knockout matches included once their teams are known.
    func fixtures(ofClub clubID: Int) -> [SeasonFixture] {
        var result: [SeasonFixture] = []
        for entry in calendar where !entry.slot.isInternational {
            guard let competition = competition(entry.slot) else { continue }
            for fixture in competition.fixtures(inRound: entry.round) where fixture.isReady && fixture.involves(clubID) {
                result.append(SeasonFixture(slot: entry.slot, day: entry.day, fixture: fixture))
            }
        }
        return result
    }

    func day(of slot: SeasonSlot, round: Int) -> Int? {
        calendar.first { $0.slot == slot && $0.round == round }?.day
    }
}

/// Where each competition's match days fall. Leagues play at weekends, cups and the continental
/// competition in midweek, finals on free weekends, and the nations tournament after the club season.
enum SeasonCalendar {
    static func weekend(_ week: Int) -> Int { week * 7 + 5 }
    static func midweek(_ week: Int) -> Int { week * 7 + 2 }

    /// Twenty-two rounds over thirty-three weeks: two weekends on, one off.
    static let leagueDays: [Int] = (0..<SeasonState.leagueRounds).map { weekend(1 + ($0 * 3 + 1) / 2) }
    static let cupDays: [Int] = [midweek(5), midweek(11), midweek(17), midweek(23), weekend(35)]
    static let continentalDays: [Int] = [2, 6, 8, 12, 14, 18, 20, 21, 25, 26].map(midweek) + [weekend(36)]
    static let nationsDays: [Int] = [262, 266, 270, 275, 279, 284]

    static func days(for slot: SeasonSlot) -> [Int] {
        switch slot {
        case .division: return leagueDays
        case .cup: return cupDays
        case .continental: return continentalDays
        case .nations: return nationsDays
        }
    }
}

extension World {
    /// The nations tournament closes every fourth season.
    static func hasNationsCup(seasonYear: Int) -> Bool {
        (seasonYear - World.firstSeasonYear) % 4 == 3
    }

    func competitionName(_ slot: SeasonSlot) -> String {
        switch slot {
        case .division(let league, let division):
            guard leagues.indices.contains(league), leagues[league].divisionNames.indices.contains(division) else { return "" }
            return leagues[league].divisionNames[division]
        case .cup(let league): return leagues.indices.contains(league) ? leagues[league].cupName : ""
        case .continental: return continentalName
        case .nations: return nationsCupName
        }
    }

    /// Builds the competitions and the calendar of the season that starts in `seasonYear`.
    func makeSeason() -> SeasonState {
        let seasonSeed = seed ^ (UInt64(seasonYear) &* 0x9E37_79B9_7F4A_7C15)
        var rng = SeededRandom(seed: seasonSeed)
        var entries: [SeasonEntry] = []

        for league in leagues.indices {
            for division in 0..<World.divisionsPerLeague {
                var teams = clubs(inLeague: league, division: division).map(\.id)
                rng.shuffle(&teams)
                let slot = SeasonSlot.division(league: league, division: division)
                entries.append(SeasonEntry(slot: slot, competition: .league(id: entries.count, name: competitionName(slot), teams: teams)))
            }
            // The eight most reputed clubs of the top division join the cup in the second round.
            let top = clubs(inLeague: league, division: 0).sorted { ($0.reputation, -$0.id) > ($1.reputation, -$1.id) }
            let seeded = top.prefix(8).map(\.id)
            var others = clubs(inLeague: league).map(\.id).filter { !seeded.contains($0) }
            rng.shuffle(&others)
            let cup = SeasonSlot.cup(league: league)
            entries.append(SeasonEntry(slot: cup, competition: .cup(id: entries.count, name: competitionName(cup), teams: seeded + others)))
        }

        if continentalEntrants.count == 16 {
            // Entrants are stored four per league in finishing order; each group takes one club from each league.
            var groups = Array(repeating: [Int](), count: 4)
            for league in 0..<4 {
                for rank in 0..<4 { groups[(rank + league) % 4].append(continentalEntrants[league * 4 + rank]) }
            }
            let settings = CompetitionSettings(doubleRoundRobin: true, twoLeggedTies: true)
            entries.append(SeasonEntry(slot: .continental,
                                       competition: .tournament(id: entries.count, name: continentalName, teams: continentalEntrants,
                                                                groups: groups, settings: settings)))
        }

        if World.hasNationsCup(seasonYear: seasonYear) {
            var ids = nations.map(\.id)
            rng.shuffle(&ids)
            entries.append(SeasonEntry(slot: .nations,
                                       competition: .tournament(id: entries.count, name: nationsCupName, teams: ids)))
        }

        var calendar: [CalendarDay] = []
        for entry in entries {
            let days = SeasonCalendar.days(for: entry.slot)
            for round in 0..<min(entry.competition.roundCount, days.count) {
                calendar.append(CalendarDay(day: days[round], slot: entry.slot, round: round))
            }
        }
        return SeasonState(year: seasonYear, seed: seasonSeed, entries: entries, calendar: calendar)
    }
}
