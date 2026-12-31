import XCTest
@testable import ShoesBallCore

final class CompetitionTests: XCTestCase {
    // MARK: Fixtures

    func testDoubleRoundRobinPairsEveryoneTwiceWithVenuesSwapped() {
        for count in 4...32 {
            let teams = Array(100..<(100 + count))
            let rounds = RoundRobin.rounds(teams: teams, double: true)
            XCTAssertEqual(rounds.count, 2 * (count % 2 == 0 ? count - 1 : count), "\(count) teams")
            var seen: [String: Int] = [:]
            var homes: [Int: Int] = [:]
            for day in rounds {
                var busy: Set<Int> = []
                for match in day {
                    XCTAssertNotEqual(match.home, match.away)
                    XCTAssertTrue(busy.insert(match.home).inserted, "\(count): team twice in a day")
                    XCTAssertTrue(busy.insert(match.away).inserted, "\(count): team twice in a day")
                    seen["\(match.home)-\(match.away)", default: 0] += 1
                    homes[match.home, default: 0] += 1
                }
                XCTAssertEqual(day.count, count / 2)
            }
            XCTAssertEqual(seen.count, count * (count - 1))
            XCTAssertTrue(seen.values.allSatisfy { $0 == 1 })
            XCTAssertTrue(teams.allSatisfy { homes[$0] == count - 1 })
        }
    }

    func testSingleRoundRobinBalancesVenues() {
        for count in 4...32 {
            let teams = Array(0..<count)
            let rounds = RoundRobin.rounds(teams: teams, double: false)
            var homes = Array(repeating: 0, count: count), total = Array(repeating: 0, count: count)
            for match in rounds.flatMap({ $0 }) {
                homes[match.home] += 1
                total[match.home] += 1
                total[match.away] += 1
            }
            for team in teams {
                XCTAssertEqual(total[team], count - 1)
                XCTAssertLessThanOrEqual(abs(2 * homes[team] - total[team]), count % 2 == 0 ? 1 : 2, "\(count) teams, team \(team)")
            }
        }
    }

    // MARK: Table

    func testTableSortsByPointsGoalDifferenceAndGoals() {
        var table = LeagueTable(teams: [1, 2, 3, 4])
        table.record(home: 1, away: 2, homeGoals: 2, awayGoals: 0)
        table.record(home: 3, away: 4, homeGoals: 3, awayGoals: 1)
        table.record(home: 1, away: 3, homeGoals: 1, awayGoals: 1)
        table.record(home: 2, away: 4, homeGoals: 4, awayGoals: 0)
        let standings = table.standings
        XCTAssertEqual(standings.map(\.teamID), [3, 1, 2, 4])
        XCTAssertEqual(standings[0].points, 4)
        XCTAssertEqual(standings[0].goalsFor, 4)
        XCTAssertEqual(standings[1].goalDifference, 2)
        XCTAssertEqual(standings[2].won, 1)
        XCTAssertEqual(standings[3].lost, 2)
        XCTAssertEqual(table.position(of: 2), 2)
    }

    func testTableBreaksFullTiesByHeadToHeadThenID() {
        var table = LeagueTable(teams: [1, 2, 3])
        // 1 and 2 finish level on everything; 2 won the match between them.
        table.record(home: 2, away: 1, homeGoals: 1, awayGoals: 0)
        table.record(home: 1, away: 2, homeGoals: 1, awayGoals: 1)
        table.record(home: 1, away: 3, homeGoals: 2, awayGoals: 0)
        table.record(home: 3, away: 1, homeGoals: 0, awayGoals: 1)
        table.record(home: 2, away: 3, homeGoals: 2, awayGoals: 0)
        table.record(home: 3, away: 2, homeGoals: 1, awayGoals: 0)
        let rows = table.standings
        XCTAssertEqual(rows[0].points, rows[1].points)
        XCTAssertEqual(rows[0].goalDifference, rows[1].goalDifference)
        XCTAssertEqual(rows[0].goalsFor, rows[1].goalsFor)
        XCTAssertEqual(rows.map(\.teamID), [2, 1, 3])

        var untouched = LeagueTable(teams: [9, 4, 7])
        XCTAssertEqual(untouched.standings.map(\.teamID), [4, 7, 9])
        untouched.record(home: 9, away: 4, homeGoals: 1, awayGoals: 1)
        XCTAssertEqual(untouched.standings.map(\.teamID), [4, 9, 7])
    }

    // MARK: Cups

    func testCupWithByesReachesAChampion() {
        for count in 4...32 {
            var cup = Competition.cup(name: "Cup", teams: Array(1...count))
            var size = 2
            while size < count { size *= 2 }
            let firstRound = cup.bracket[0]
            XCTAssertEqual(firstRound.count, size / 2)
            XCTAssertEqual(firstRound.filter { $0.second == KnockoutTie.bye }.count, size - count)
            // The seeds given first are the ones excused from the first round.
            let excused = Set(firstRound.filter { $0.second == KnockoutTie.bye }.map(\.first))
            XCTAssertEqual(excused, Set(1...count).filter { $0 <= size - count })
            var played = 0
            while !cup.isFinished {
                let next = cup.nextFixtures
                XCTAssertFalse(next.isEmpty, "\(count) teams: stuck")
                for fixture in next {
                    XCTAssertEqual(cup.decider(for: fixture), .winnerNeeded)
                    XCTAssertFalse(cup.submit(fixtureID: fixture.id, homeGoals: 1, awayGoals: 1), "a level cup tie was accepted")
                    XCTAssertTrue(cup.submit(fixtureID: fixture.id, homeGoals: 1, awayGoals: 1, shootoutWinner: fixture.id % 2))
                    played += 1
                }
            }
            XCTAssertEqual(played, count - 1)
            XCTAssertTrue((1...count).contains(cup.championID))
            XCTAssertEqual(cup.bracket.last?.first?.winner, cup.championID)
            XCTAssertTrue(cup.nextFixtures.isEmpty)
        }
    }

    func testCupFinalIsNeutralAndStrongerSideAdvances() {
        var cup = Competition.cup(name: "Cup", teams: [10, 20, 30, 40, 50, 60])
        while !cup.isFinished {
            for fixture in cup.nextFixtures {
                // The lower id always wins.
                let homeWins = fixture.home < fixture.away
                XCTAssertTrue(cup.submit(fixtureID: fixture.id, homeGoals: homeWins ? 2 : 0, awayGoals: homeWins ? 0 : 3))
                XCTAssertEqual(fixture.neutral, cup.bracket.last?.first?.fixtures.contains(fixture.id))
            }
        }
        XCTAssertEqual(cup.championID, 10)
    }

    func testTwoLeggedTieIsDecidedOnAggregate() {
        let settings = CompetitionSettings(twoLeggedTies: true)
        var cup = Competition.cup(name: "Cup", teams: [1, 2, 3, 4], settings: settings)
        XCTAssertEqual(cup.roundCount, 3)
        let semis = cup.bracket[0]
        XCTAssertTrue(semis.allSatisfy { $0.fixtures.count == 2 })
        XCTAssertEqual(cup.bracket[1][0].fixtures.count, 1)

        // First tie: 1-0 then 0-2, so the team at home first goes through 3-0... as the away side of leg two.
        let a = semis[0]
        let firstLeg = cup.fixture(a.fixtures[0])!, secondLeg = cup.fixture(a.fixtures[1])!
        XCTAssertEqual(firstLeg.home, secondLeg.away)
        XCTAssertEqual(cup.decider(for: firstLeg), .none)
        XCTAssertTrue(cup.submit(fixtureID: firstLeg.id, homeGoals: 1, awayGoals: 0))
        XCTAssertEqual(cup.decider(for: cup.fixture(secondLeg.id)!), .aggregate(home: 0, away: 1))
        XCTAssertTrue(cup.needsExtraTime(secondLeg, homeGoals: 1, awayGoals: 0))
        XCTAssertFalse(cup.needsExtraTime(secondLeg, homeGoals: 1, awayGoals: 1))
        XCTAssertTrue(cup.submit(fixtureID: secondLeg.id, homeGoals: 0, awayGoals: 2))
        XCTAssertEqual(cup.bracket[0][0].winner, firstLeg.home)
        XCTAssertEqual(cup.aggregate(ofTie: a.id).first, 3)
        XCTAssertEqual(cup.aggregate(ofTie: a.id).second, 0)

        // Second tie: level on aggregate, so the second leg needs a shootout.
        let b = semis[1]
        XCTAssertTrue(cup.submit(fixtureID: b.fixtures[0], homeGoals: 2, awayGoals: 1))
        XCTAssertFalse(cup.submit(fixtureID: b.fixtures[1], homeGoals: 1, awayGoals: 0))
        XCTAssertFalse(cup.isFinished)
        XCTAssertTrue(cup.submit(fixtureID: b.fixtures[1], score: FixtureScore(home: 2, away: 1, homeShootout: 4, awayShootout: 2, extraTime: true)))
        XCTAssertEqual(cup.bracket[0][1].winner, cup.fixture(b.fixtures[1])!.home)

        let final = cup.nextFixtures
        XCTAssertEqual(final.count, 1)
        XCTAssertTrue(final[0].neutral)
        XCTAssertEqual(cup.rules(for: final[0]).extraTime, true)
        XCTAssertTrue(cup.submit(fixtureID: final[0].id, homeGoals: 0, awayGoals: 1))
        XCTAssertEqual(cup.championID, final[0].away)
    }

    // MARK: Whole competitions

    /// Plays every fixture with scores from a seeded generator until the competition names a champion.
    private func playOut(_ competition: inout Competition, seed: UInt64) -> Int {
        var rng = SeededRandom(seed: seed)
        var played = 0
        var guardCount = 0
        while !competition.isFinished && guardCount < 2_000 {
            guardCount += 1
            let next = competition.nextFixtures
            XCTAssertFalse(next.isEmpty, "\(competition.name) has no fixtures and no champion")
            for fixture in next {
                let home = rng.poisson(1.4), away = rng.poisson(1.1)
                if competition.needsExtraTime(fixture, homeGoals: home, awayGoals: away) {
                    XCTAssertTrue(competition.submit(fixtureID: fixture.id, homeGoals: home, awayGoals: away, shootoutWinner: rng.int(0...1)))
                } else {
                    XCTAssertTrue(competition.submit(fixtureID: fixture.id, homeGoals: home, awayGoals: away))
                }
                played += 1
            }
        }
        return played
    }

    func testCustomLeagueRunsToAChampion() {
        for count in [4, 7, 12, 32] {
            var league = Competition.league(name: "League", teams: Array(1...count), humanTeams: [1, 2])
            XCTAssertTrue(league.isHuman(league.nextFixture(for: 2)!))
            let played = playOut(&league, seed: UInt64(count))
            XCTAssertEqual(played, count * (count - 1))
            let table = league.table()
            XCTAssertEqual(table.count, count)
            XCTAssertTrue(table.allSatisfy { $0.played == 2 * (count - 1) })
            XCTAssertEqual(league.championID, table[0].teamID)
            XCTAssertEqual(table.reduce(0) { $0 + $1.goalsFor }, table.reduce(0) { $0 + $1.goalsAgainst })
            XCTAssertFalse(league.submit(fixtureID: 0, homeGoals: 9, awayGoals: 9), "a played fixture was overwritten")
        }
    }

    func testCustomCupRunsToAChampion() {
        for count in [4, 5, 11, 16, 24, 32] {
            for twoLegs in [false, true] {
                var cup = Competition.cup(name: "Cup", teams: Array(1...count), settings: CompetitionSettings(twoLeggedTies: twoLegs))
                _ = playOut(&cup, seed: UInt64(count) &* 31)
                XCTAssertTrue((1...count).contains(cup.championID))
            }
        }
    }

    func testCustomTournamentRunsToAChampion() {
        for count in 4...32 {
            var tournament = Competition.tournament(name: "Tournament", teams: Array(1...count), humanTeams: [3])
            XCTAssertEqual(tournament.groups.flatMap { $0 }.sorted(), Array(1...count))
            XCTAssertTrue(tournament.groups.allSatisfy { (3...5).contains($0.count) }, "\(count): \(tournament.groups.map(\.count))")
            if count % 4 == 0 { XCTAssertTrue(tournament.groups.allSatisfy { $0.count == 4 }) }
            _ = playOut(&tournament, seed: UInt64(count) &* 77)
            XCTAssertTrue((1...count).contains(tournament.championID), "\(count) teams")
            let qualified = Set(tournament.groups.indices.flatMap { tournament.table(group: $0).prefix(2).map(\.teamID) })
            let inBracket = Set(tournament.bracket[0].flatMap { [$0.first, $0.second] }.filter { $0 >= 0 })
            XCTAssertEqual(qualified, inBracket)
        }
    }

    func testSixteenTeamTournamentKeepsGroupRivalsApart() {
        var tournament = Competition.tournament(name: "Tournament", teams: Array(1...16))
        var rng = SeededRandom(seed: 5)
        while tournament.bracket[0][0].first < 0 {
            for fixture in tournament.nextFixtures {
                tournament.submit(fixtureID: fixture.id, homeGoals: rng.poisson(1.5), awayGoals: rng.poisson(1.2))
            }
        }
        func group(of team: Int) -> Int { tournament.groups.firstIndex { $0.contains(team) }! }
        let quarterFinals = tournament.bracket[0]
        XCTAssertEqual(quarterFinals.count, 4)
        for tie in quarterFinals {
            XCTAssertNotEqual(group(of: tie.first), group(of: tie.second))
            XCTAssertEqual(tournament.table(group: group(of: tie.first))[0].teamID, tie.first, "group winners host")
        }
        let upper = Set(quarterFinals.prefix(2).flatMap { [group(of: $0.first), group(of: $0.second)] })
        XCTAssertEqual(upper.count, 4, "two teams of one group share a half")
    }

    func testCompetitionSurvivesSavingMidway() throws {
        var tournament = Competition.tournament(name: "Saved", teams: Array(1...8), settings: CompetitionSettings(twoLeggedTies: true))
        for fixture in tournament.nextFixtures { tournament.submit(fixtureID: fixture.id, homeGoals: 2, awayGoals: 1) }
        let data = try JSONEncoder().encode(tournament)
        var restored = try JSONDecoder().decode(Competition.self, from: data)
        XCTAssertEqual(restored, tournament)
        _ = playOut(&restored, seed: 3)
        _ = playOut(&tournament, seed: 3)
        XCTAssertEqual(restored.championID, tournament.championID)
    }

    // MARK: Season structure

    func testSeasonCalendarHoldsEveryCompetition() {
        var world = World.generate()
        let season = world.makeSeason()
        XCTAssertEqual(season.entries.count, 13)
        XCTAssertFalse(season.hasNationsCup)
        for league in 0..<4 {
            for division in 0..<2 {
                let competition = season.competition(.division(league: league, division: division))!
                XCTAssertEqual(competition.roundCount, 22)
                XCTAssertEqual(Set(competition.teams), Set(world.clubs(inLeague: league, division: division).map(\.id)))
            }
            let cup = season.competition(.cup(league: league))!
            XCTAssertEqual(cup.teams.count, 24)
            XCTAssertEqual(cup.bracket[0].filter { $0.second == KnockoutTie.bye }.count, 8)
        }
        let continental = season.competition(.continental)!
        XCTAssertEqual(continental.groups.count, 4)
        for group in continental.groups {
            XCTAssertEqual(Set(group.map { world.club($0)!.league }).count, 4, "a group holds two clubs of one league")
        }
        XCTAssertEqual(continental.roundCount, 11)
        XCTAssertEqual(continental.bracket.map { $0.first!.fixtures.count }, [2, 2, 1])

        // Nobody plays twice on one day, and every match day has a date inside the season.
        XCTAssertEqual(season.calendar.count, 8 * 22 + 4 * 5 + 11)
        XCTAssertTrue(season.calendar.allSatisfy { (0..<SeasonState.length).contains($0.day) })
        let days = Dictionary(grouping: season.calendar, by: \.day)
        for (day, entries) in days {
            var clubs: Set<Int> = []
            for entry in entries {
                for fixture in season.competition(entry.slot)!.fixtures(inRound: entry.round) where fixture.isReady {
                    XCTAssertTrue(clubs.insert(fixture.home).inserted, "day \(day)")
                    XCTAssertTrue(clubs.insert(fixture.away).inserted, "day \(day)")
                }
            }
        }
        let leagueDays = SeasonCalendar.leagueDays
        XCTAssertEqual(leagueDays, leagueDays.sorted())
        XCTAssertTrue(zip(leagueDays, leagueDays.dropFirst()).allSatisfy { $1 - $0 >= 7 })
        XCTAssertNotNil(season.nextFixture(forClub: 0))
        XCTAssertEqual(season.nextMatchDay, SeasonCalendar.leagueDays[0])
        XCTAssertEqual(season.fixtures(ofClub: 0).filter { if case .division = $0.slot { return true } else { return false } }.count, 22)

        world.seasonYear = World.firstSeasonYear + 3
        let fourth = world.makeSeason()
        XCTAssertTrue(fourth.hasNationsCup)
        XCTAssertEqual(fourth.competition(.nations)!.groups.map(\.count), [4, 4, 4, 4])
        XCTAssertEqual(fourth.competition(.nations)!.roundCount, 6)
    }
}
