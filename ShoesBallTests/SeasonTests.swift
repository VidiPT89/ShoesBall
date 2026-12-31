import XCTest
@testable import ShoesBallCore

final class SeasonTests: XCTestCase {
    /// One finished season, shared by the tests that only read it.
    private static let played: (before: World, world: World, finished: SeasonState, summary: SeasonSummary) = {
        let before = World.generate()
        var world = before
        var season = world.makeSeason()
        while !season.isOver { SeasonRunner.simulateDay(world: &world, season: &season) }
        let finished = season
        let summary = SeasonRunner.endSeason(world: &world, season: season)
        return (before, world, finished, summary)
    }()

    func testFullSeasonEndsWithCoherentTables() {
        let (before, _, season, summary) = SeasonTests.played
        for league in 0..<4 {
            for division in 0..<2 {
                let competition = season.competition(.division(league: league, division: division))!
                XCTAssertTrue(competition.isFinished)
                let table = competition.table()
                XCTAssertEqual(table.count, 12)
                XCTAssertTrue(table.allSatisfy { $0.played == 22 })
                XCTAssertTrue(table.allSatisfy { $0.points == $0.won * 3 + $0.drawn })
                XCTAssertTrue(table.allSatisfy { $0.won + $0.drawn + $0.lost == 22 })
                XCTAssertEqual(table.reduce(0) { $0 + $1.won }, table.reduce(0) { $0 + $1.lost })
                XCTAssertEqual(table.reduce(0) { $0 + $1.goalsFor }, table.reduce(0) { $0 + $1.goalsAgainst })
                let draws = table.reduce(0) { $0 + $1.drawn } / 2
                XCTAssertEqual(table.reduce(0) { $0 + $1.points }, 132 * 3 - draws)
                XCTAssertEqual(table.map(\.points), table.map(\.points).sorted(by: >))
                XCTAssertEqual(competition.championID, table[0].teamID)
                let goals = Double(table.reduce(0) { $0 + $1.goalsFor }) / 132
                XCTAssertTrue((2.0...3.6).contains(goals), "goals per match \(goals)")
            }
            let entry = summary.leagues[league]
            let top = season.competition(.division(league: league, division: 0))!.table().map(\.teamID)
            let second = season.competition(.division(league: league, division: 1))!.table().map(\.teamID)
            XCTAssertEqual(entry.finalTables, [top, second])
            XCTAssertEqual(entry.championID, top[0])
            XCTAssertEqual(entry.promoted, Array(second.prefix(2)))
            XCTAssertEqual(entry.relegated, Array(top.suffix(2)))
            XCTAssertTrue(season.competition(.cup(league: league))!.isFinished)
            XCTAssertEqual(before.club(entry.cupWinnerID)?.league, league)
            XCTAssertNotNil(entry.topScorer)
            XCTAssertNotNil(entry.bestPlayer)
            XCTAssertNotNil(entry.bestYoungPlayer)
            XCTAssertGreaterThan(entry.topScorer!.value, 8)
            XCTAssertGreaterThan(entry.bestPlayer!.value, 6.5)
        }
        XCTAssertTrue(season.competition(.continental)!.isFinished)
        XCTAssertTrue(before.continentalEntrants.contains(summary.continentalWinnerID))
        XCTAssertEqual(summary.nationsCupWinnerID, -1)
        XCTAssertTrue(season.calendar.allSatisfy { season.unplayedFixtures(onDay: $0.day).isEmpty })
    }

    func testPromotionRelegationAndQualificationAreApplied() {
        let (before, world, _, summary) = SeasonTests.played
        XCTAssertEqual(world.seasonYear, before.seasonYear + 1)
        XCTAssertEqual(world.history.count, 1)
        for entry in summary.leagues {
            XCTAssertEqual(entry.promoted.count, 2)
            XCTAssertEqual(entry.relegated.count, 2)
            XCTAssertTrue(entry.promoted.allSatisfy { before.club($0)?.division == 1 && world.club($0)?.division == 0 })
            XCTAssertTrue(entry.relegated.allSatisfy { before.club($0)?.division == 0 && world.club($0)?.division == 1 })
            XCTAssertEqual(world.clubs(inLeague: entry.league, division: 0).count, 12)
            XCTAssertEqual(world.clubs(inLeague: entry.league, division: 1).count, 12)
            XCTAssertEqual(Array(world.continentalEntrants[(entry.league * 4)..<(entry.league * 4 + 4)]), Array(entry.finalTables[0].prefix(4)))
            let museum = world.honours(of: entry.championID)
            XCTAssertTrue(museum.contains { $0.kind == .leagueTitle && $0.year == before.seasonYear })
            XCTAssertTrue(world.honours(of: entry.promoted[0]).contains { $0.kind == .secondDivisionTitle })
            XCTAssertTrue(world.honours(of: entry.promoted[1]).contains { $0.kind == .promotion })
            XCTAssertTrue(world.honours(of: entry.cupWinnerID).contains { $0.kind == .cup })
        }
        XCTAssertTrue(world.honours.contains { $0.kind == .continental && $0.holderID == summary.continentalWinnerID })
        let next = world.makeSeason()
        XCTAssertEqual(next.year, before.seasonYear + 1)
        XCTAssertEqual(next.entries.count, 13)
    }

    func testTalliesFitnessAndDisciplineAreTracked() {
        var world = World.generate()
        var season = world.makeSeason()
        var sawSuspension = false, sawInjury = false, sawTired = false
        while season.day <= SeasonCalendar.leagueDays[11] {
            let report = SeasonRunner.simulateDay(world: &world, season: &season)
            XCTAssertTrue(report.dayClosed)
            if !report.played.isEmpty {
                sawSuspension = sawSuspension || world.players.contains { $0.suspendedMatches > 0 }
                sawInjury = sawInjury || world.players.contains { $0.injuryDays > 0 }
                sawTired = sawTired || world.players.contains { $0.fitness < 85 }
                for match in report.played {
                    for line in match.result.lines where line.played {
                        XCTAssertFalse(line.playerID < 0)
                    }
                }
            }
        }
        XCTAssertTrue(sawSuspension)
        XCTAssertTrue(sawInjury)
        XCTAssertTrue(sawTired)
        for club in world.clubs {
            let squad = world.players(of: club.id)
            let division = season.competition(.division(league: club.league, division: club.division))!
            let row = division.table().first { $0.teamID == club.id }!
            XCTAssertEqual(row.played, 12)
            XCTAssertEqual(squad.reduce(0) { $0 + $1.season.goals } > 0, true)
            XCTAssertGreaterThanOrEqual(squad.map(\.season.appearances).max() ?? 0, 10)
            XCTAssertTrue(squad.allSatisfy { $0.yellowsAccumulated < SeasonRunner.yellowsForBan })
            XCTAssertTrue(squad.allSatisfy { (0...100).contains($0.fitness) && (0...100).contains($0.form) && (0...100).contains($0.morale) })
            let used = squad.filter { $0.season.appearances > 0 }.count
            XCTAssertGreaterThanOrEqual(used, 16, "\(club.name) never rotates")
        }
        let appearances = world.players.reduce(0) { $0 + $1.season.appearances }
        let ratings = world.players.reduce(0.0) { $0 + $1.season.ratingTotal }
        XCTAssertEqual(ratings / Double(appearances), 6.4, accuracy: 0.4)
    }

    func testSuspendedPlayerMissesExactlyOneMatch() {
        var world = World.generate()
        var season = world.makeSeason()
        let club = world.clubs[3]
        let star = club.lineup[9]
        world.updatePlayer(star) { $0.suspendedMatches = 1 }
        var appearancesAfterFirst = -1
        var matches = 0
        while matches < 2 {
            let playsToday = season.unplayedFixtures(onDay: season.day).contains { $0.fixture.involves(club.id) }
            SeasonRunner.simulateDay(world: &world, season: &season)
            if playsToday {
                matches += 1
                if matches == 1 {
                    appearancesAfterFirst = world.player(star)!.season.appearances
                    XCTAssertEqual(world.player(star)!.suspendedMatches, 0)
                }
            }
        }
        XCTAssertEqual(appearancesAfterFirst, 0)
    }

    func testUserFixturesWaitForTheirResult() {
        var world = World.generate()
        var season = world.makeSeason()
        let user = world.clubs[40].id
        let matchDay = season.nextFixture(forClub: user)!.day
        while season.day < matchDay {
            XCTAssertTrue(SeasonRunner.simulateDay(world: &world, season: &season, userClubs: [user]).dayClosed)
        }
        let report = SeasonRunner.simulateDay(world: &world, season: &season, userClubs: [user])
        XCTAssertFalse(report.dayClosed)
        XCTAssertEqual(report.pending.count, 1)
        XCTAssertEqual(season.day, matchDay)
        XCTAssertEqual(report.played.count, 47)
        // Asking again changes nothing while the match is outstanding.
        let again = SeasonRunner.simulateDay(world: &world, season: &season, userClubs: [user])
        XCTAssertTrue(again.played.isEmpty)
        XCTAssertEqual(again.pending, report.pending)

        let fixture = report.pending[0]
        let setup = SeasonRunner.matchSetup(for: fixture, world: world, season: season)
        XCTAssertEqual(setup.home.clubID, fixture.fixture.home)
        XCTAssertEqual(setup.home.starters.count, 11)
        XCTAssertEqual(setup.away.bench.count, 7)
        XCTAssertFalse(setup.competition.isEmpty)
        XCTAssertFalse(setup.home.kit.clashes(with: setup.away.kit))
        let result = SeasonRunner.simulate(fixture, world: world, season: season)
        XCTAssertTrue(SeasonRunner.record(result, for: fixture, world: &world, season: &season))
        XCTAssertFalse(SeasonRunner.record(result, for: fixture, world: &world, season: &season))
        let closing = SeasonRunner.simulateDay(world: &world, season: &season, userClubs: [user])
        XCTAssertTrue(closing.dayClosed)
        XCTAssertEqual(season.day, matchDay + 1)
        let row = season.competition(.division(league: world.club(user)!.league, division: world.club(user)!.division))!
            .table().first { $0.teamID == user }!
        XCTAssertEqual(row.played, 1)
    }

    func testSeasonIsDeterministic() throws {
        func run() throws -> Data {
            var world = World.generate(seed: 99)
            var season = world.makeSeason()
            SeasonRunner.simulateSeason(world: &world, season: &season)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            return try encoder.encode(world) + encoder.encode(season)
        }
        XCTAssertEqual(try run(), try run())
    }

    func testSavedMidSeasonContinuesIdentically() throws {
        var world = World.generate(seed: 5)
        var season = world.makeSeason()
        for _ in 0..<120 { SeasonRunner.simulateDay(world: &world, season: &season) }
        var loadedWorld = try JSONDecoder().decode(World.self, from: JSONEncoder().encode(world))
        var loadedSeason = try JSONDecoder().decode(SeasonState.self, from: JSONEncoder().encode(season))
        XCTAssertEqual(loadedSeason, season)
        let a = SeasonRunner.simulateSeason(world: &world, season: &season)
        let b = SeasonRunner.simulateSeason(world: &loadedWorld, season: &loadedSeason)
        XCTAssertEqual(a, b)
        XCTAssertEqual(world.players, loadedWorld.players)
        XCTAssertEqual(world.clubs, loadedWorld.clubs)
    }

    func testTenSeasonsKeepTheWorldHealthy() {
        var world = World.generate()
        let initial = world
        var season = world.makeSeason()
        let start = Date()
        var nationsCups = 0
        for index in 0..<10 {
            let hadNations = season.hasNationsCup
            let summary = SeasonRunner.simulateSeason(world: &world, season: &season)
            if hadNations {
                nationsCups += 1
                XCTAssertTrue((0..<16).contains(summary.nationsCupWinnerID))
            }
            XCTAssertEqual(world.seasonYear, World.firstSeasonYear + index + 1)
            XCTAssertEqual(Set(world.players.map(\.id)).count, world.players.count)
            XCTAssertTrue(world.players.allSatisfy { (16...44).contains($0.age) })
            XCTAssertTrue(world.players.allSatisfy { $0.potential >= $0.overall && $0.season.appearances == 0 })
            XCTAssertLessThan(world.freeAgents.count, 400)
            var levels = 0.0
            for club in world.clubs {
                let squad = world.players(of: club.id)
                XCTAssertTrue((20...30).contains(squad.count), "\(club.name) has \(squad.count) players in season \(index)")
                XCTAssertGreaterThanOrEqual(squad.filter { $0.position == .gk }.count, 2, club.name)
                XCTAssertEqual(Set(squad.map(\.number)).count, squad.count, "\(club.name) repeats a number")
                XCTAssertEqual(club.lineup.count, 11)
                XCTAssertEqual(world.player(club.lineup[0])?.position, .gk)
                XCTAssertTrue(squad.allSatisfy { $0.contractEndYear > world.seasonYear }, "\(club.name) keeps an expired contract")
                let scale = Double(initial.club(club.id)!.balance)
                XCTAssertLessThanOrEqual(abs(Double(club.balance)), scale * 10, "\(club.name) balance \(club.balance)")
                XCTAssertTrue((0...Int(scale * 10)).contains(club.transferBudget))
                XCTAssertGreaterThan(club.wageBudget, 0)
                XCTAssertGreaterThanOrEqual(club.wageBudget, squad.reduce(0) { $0 + $1.weeklyWage })
                XCTAssertTrue((1...100).contains(club.reputation))
                levels += Double(club.lineup.compactMap { world.player($0)?.overall }.reduce(0, +)) / 11
            }
            for league in 0..<4 {
                XCTAssertEqual(world.clubs(inLeague: league, division: 0).count, 12)
                XCTAssertEqual(summary.leagues[league].promoted.count, 2)
            }
            let ages = world.players.filter { $0.clubID >= 0 }.map(\.age)
            print(String(format: "season %d: %d players, XI level %.1f, mean age %.1f, %d retired, %d new, %d free agents, balance %.0f%%",
                         index + 1, world.players.count, levels / 96, Double(ages.reduce(0, +)) / Double(ages.count),
                         summary.retiredPlayerNames.count, summary.youthIntakeIDs.count, world.freeAgents.count,
                         100 * Double(world.clubs.reduce(0) { $0 + $1.balance }) / Double(initial.clubs.reduce(0) { $0 + $1.balance })))
        }
        let elapsed = Date().timeIntervalSince(start)
        print(String(format: "ten seasons in %.2f s", elapsed))
        XCTAssertLessThan(elapsed / 10, 2.0)
        XCTAssertEqual(nationsCups, 2)
        XCTAssertEqual(world.history.count, 10)
        XCTAssertTrue(world.honours.contains { $0.kind == .nationsCup })
        func level(_ w: World) -> Double {
            w.clubs.reduce(0.0) { $0 + Double($1.lineup.compactMap { w.player($0)?.overall }.reduce(0, +)) / 11 } / 96
        }
        XCTAssertEqual(level(world), level(initial), accuracy: 4, "the world drifted in quality")
        XCTAssertTrue(world.players.allSatisfy { !NameBlocklist.contains($0.fullName) })
        let veterans = world.players.filter { $0.career.appearances > 150 }
        XCTAssertFalse(veterans.isEmpty)
    }

    func testUserClubsAndProtectedPlayersAreLeftAlone() {
        var world = World.generate()
        var season = world.makeSeason()
        let user = world.clubs[10].id
        let oldest = world.players.filter { $0.clubID != user }.max { ($0.age, $0.id) < ($1.age, $1.id) }!
        world.updatePlayer(oldest.id) { $0.age = 40 }
        let squadBefore = Set(world.playerIDs(of: user))
        while !season.isOver { SeasonRunner.simulateDay(world: &world, season: &season) }
        let summary = SeasonRunner.endSeason(world: &world, season: season, userClubs: [user], protectedPlayers: [oldest.id])
        XCTAssertNotNil(world.player(oldest.id))
        XCTAssertEqual(world.player(oldest.id)?.age, 41)
        let squadAfter = Set(world.playerIDs(of: user))
        XCTAssertTrue(squadAfter.isSubset(of: squadBefore), "somebody was signed for the user")
        let expired = world.players(of: user).filter { $0.contractEndYear <= world.seasonYear }.map(\.id)
        XCTAssertEqual(Set(summary.expiredUserContracts), Set(expired))
        XCTAssertFalse(expired.isEmpty)
        XCTAssertTrue(summary.youthIntakeIDs.allSatisfy { world.player($0)?.clubID != user })
    }
}
