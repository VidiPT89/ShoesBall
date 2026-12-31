import XCTest
@testable import ShoesBallCore

final class QuickSimTests: XCTestCase {
    private struct Tally {
        var homeWins = 0, draws = 0, awayWins = 0, goals = 0, matches = 0
        var homeShare: Double { Double(homeWins) / Double(matches) }
        var drawShare: Double { Double(draws) / Double(matches) }
        var awayShare: Double { Double(awayWins) / Double(matches) }
        var goalsPerMatch: Double { Double(goals) / Double(matches) }
    }

    private func run(home: Int, away: Int, matches: Int, neutral: Bool = false, rules: MatchRules = MatchRules()) -> Tally {
        let homeTeam = TestSquads.team(name: "Home", level: home, seed: 11, idBase: 0)
        let awayTeam = TestSquads.team(name: "Away", level: away, seed: 12, formation: .f433, idBase: 100)
        var tally = Tally()
        for seed in 0..<matches {
            let result = QuickSim.simulate(home: homeTeam, away: awayTeam, rules: rules, seed: UInt64(seed) &* 7_919 &+ 3,
                                           neutralVenue: neutral)
            tally.matches += 1
            tally.goals += result.homeGoals + result.awayGoals
            switch result.winner {
            case 0: tally.homeWins += 1
            case 1: tally.awayWins += 1
            default: tally.draws += 1
            }
        }
        return tally
    }

    func testEqualTeamsGiveBelievableScores() {
        let tally = run(home: 70, away: 70, matches: 2_000)
        print(String(format: "equal teams: %.2f goals, %.0f/%.0f/%.0f", tally.goalsPerMatch, tally.homeShare * 100,
                     tally.drawShare * 100, tally.awayShare * 100))
        XCTAssertTrue((2.2...3.1).contains(tally.goalsPerMatch))
        XCTAssertEqual(tally.homeShare, 0.44, accuracy: 0.05)
        XCTAssertEqual(tally.drawShare, 0.26, accuracy: 0.05)
        XCTAssertEqual(tally.awayShare, 0.30, accuracy: 0.05)
    }

    func testStrongerTeamWinsClearlyMoreOften() {
        let neutral = run(home: 78, away: 68, matches: 2_000, neutral: true)
        print(String(format: "+10 on neutral ground: %.0f/%.0f/%.0f", neutral.homeShare * 100, neutral.drawShare * 100,
                     neutral.awayShare * 100))
        XCTAssertGreaterThan(neutral.homeShare, 0.6)
        XCTAssertLessThan(neutral.homeShare, 0.82)
        let visiting = run(home: 68, away: 78, matches: 2_000)
        XCTAssertGreaterThan(visiting.awayShare, 0.55)
        let slight = run(home: 73, away: 70, matches: 2_000, neutral: true)
        XCTAssertGreaterThan(slight.homeShare, slight.awayShare + 0.05)
        XCTAssertLessThan(slight.homeShare, neutral.homeShare)
    }

    func testSameSeedGivesTheSameMatch() {
        let home = TestSquads.team(name: "Home", level: 72, seed: 1, idBase: 0)
        let away = TestSquads.team(name: "Away", level: 69, seed: 2, formation: .f4231, idBase: 100)
        let first = QuickSim.simulate(home: home, away: away, rules: MatchRules(), seed: 2_026)
        let second = QuickSim.simulate(home: home, away: away, rules: MatchRules(), seed: 2_026)
        XCTAssertEqual(first, second)
        let other = (1...20).map { QuickSim.simulate(home: home, away: away, rules: MatchRules(), seed: UInt64($0)) }
        XCTAssertGreaterThan(Set(other.map { "\($0.homeGoals)-\($0.awayGoals)" }).count, 3)
    }

    func testKnockoutRulesAlwaysGiveAWinner() {
        var rules = MatchRules()
        rules.extraTime = true
        rules.shootout = true
        let home = TestSquads.team(name: "Home", level: 70, seed: 1, idBase: 0)
        let away = TestSquads.team(name: "Away", level: 70, seed: 2, idBase: 100)
        var extraTimes = 0, shootouts = 0
        for seed in 0..<1_500 {
            let result = QuickSim.simulate(home: home, away: away, rules: rules, seed: UInt64(seed))
            XCTAssertNotNil(result.winner)
            if result.wentToExtraTime { extraTimes += 1 }
            if let h = result.homeShootout, let a = result.awayShootout {
                shootouts += 1
                XCTAssertEqual(result.homeGoals, result.awayGoals)
                XCTAssertNotEqual(h, a)
                XCTAssertTrue(result.wentToExtraTime)
                XCTAssertLessThanOrEqual(abs(h - a), 3)
            }
            XCTAssertTrue(result.goals.allSatisfy { $0.minute <= (result.wentToExtraTime ? 120 : 91) })
        }
        XCTAssertGreaterThan(extraTimes, 250)
        XCTAssertGreaterThan(shootouts, 150)
        XCTAssertLessThan(shootouts, extraTimes)

        rules.extraTime = false
        for seed in 0..<300 {
            let result = QuickSim.simulate(home: home, away: away, rules: rules, seed: UInt64(seed))
            XCTAssertNotNil(result.winner)
            XCTAssertFalse(result.wentToExtraTime)
        }
    }

    func testSecondLegGoesTheDistanceOnlyWhenLevelOnAggregate() {
        let home = TestSquads.team(name: "Home", level: 70, seed: 1, idBase: 0)
        let away = TestSquads.team(name: "Away", level: 70, seed: 2, idBase: 100)
        for seed in 0..<600 {
            let result = QuickSim.simulate(home: home, away: away, rules: MatchRules(), seed: UInt64(seed), aggregate: (home: 0, away: 1))
            let level = result.homeGoals == result.awayGoals + 1
            if result.homeShootout != nil { XCTAssertTrue(level && result.wentToExtraTime) }
            if level { XCTAssertNotNil(result.homeShootout) }
            if !result.wentToExtraTime { XCTAssertNotEqual(result.homeGoals, result.awayGoals + 1) }
        }
    }

    func testResultIsInternallyConsistent() {
        let home = TestSquads.team(name: "Home", level: 74, seed: 5, idBase: 0)
        let away = TestSquads.team(name: "Away", level: 71, seed: 6, formation: .f352, idBase: 100)
        var yellows = 0, reds = 0, injuries = 0, shots = 0, onTarget = 0, possession = 0.0, passes = 0
        let matches = 1_000
        for seed in 0..<matches {
            let r = QuickSim.simulate(home: home, away: away, rules: MatchRules(), seed: UInt64(seed) &+ 50_000)
            XCTAssertEqual(r.lines.count, 36)
            XCTAssertEqual(r.goals.filter { $0.team == 0 }.count, r.homeGoals)
            XCTAssertEqual(r.goals.filter { $0.team == 1 }.count, r.awayGoals)
            XCTAssertEqual(r.goals.map(\.minute), r.goals.map(\.minute).sorted())
            XCTAssertEqual(r.homeStats.goals, r.homeGoals)
            for (team, stats) in [r.homeStats, r.awayStats].enumerated() {
                let lines = r.lines.filter { $0.team == team }
                let goals = team == 0 ? r.homeGoals : r.awayGoals
                let ownGoalsFor = r.goals.filter { $0.team == team && $0.ownGoal }.count
                XCTAssertEqual(lines.reduce(0) { $0 + $1.stats.goals }, goals - ownGoalsFor)
                XCTAssertEqual(lines.reduce(0) { $0 + $1.stats.assists }, r.goals.filter { $0.team == team && $0.assistID != nil }.count)
                XCTAssertGreaterThanOrEqual(stats.shots, stats.shotsOnTarget)
                XCTAssertGreaterThanOrEqual(stats.shotsOnTarget, goals - ownGoalsFor)
                XCTAssertGreaterThanOrEqual(stats.passes, stats.passesCompleted)
                XCTAssertEqual(stats.yellowCards, lines.reduce(0) { $0 + $1.yellowCards })
                XCTAssertEqual(stats.redCards, lines.filter(\.sentOff).count)
                XCTAssertEqual(lines.prefix(11).filter(\.played).count, 11)
                XCTAssertLessThanOrEqual(lines.dropFirst(11).filter(\.played).count, MatchRules().substitutions)
                XCTAssertEqual(lines.first?.position, .gk)
                yellows += stats.yellowCards
                reds += stats.redCards
                shots += stats.shots
                onTarget += stats.shotsOnTarget
                passes += stats.passes
            }
            for goal in r.goals where !goal.ownGoal {
                let scorer = r.lines.first { $0.playerID == goal.scorerID }
                XCTAssertEqual(scorer?.team, goal.team)
                XCTAssertNotEqual(goal.assistID, goal.scorerID)
                XCTAssertFalse(scorer?.sentOff == true && scorer?.stats.minutes ?? 0 < Double(goal.minute) - 1 && scorer?.stats.minutes ?? 0 < 1)
            }
            for line in r.lines {
                XCTAssertTrue((3...10).contains(line.stats.rating))
                XCTAssertTrue((0...1).contains(line.conditionLeft))
                XCTAssertLessThanOrEqual(line.stats.minutes, 90)
                if !line.played { XCTAssertEqual(line.stats.minutes, 0) }
                if line.injured { injuries += 1 }
            }
            XCTAssertTrue(r.lines.contains { $0.playerID == r.playerOfTheMatchID && $0.played })
            XCTAssertEqual(r.shots.filter(\.goal).count, r.goals.filter { !$0.ownGoal }.count)
            possession += r.possession(of: 0)
        }
        let perTeam = Double(matches * 2)
        print(String(format: "per team: %.1f shots, %.1f on target, %.0f passes, %.2f yellows, %.3f reds; %.3f injuries a match; home possession %.0f%%",
                     Double(shots) / perTeam, Double(onTarget) / perTeam, Double(passes) / perTeam, Double(yellows) / perTeam,
                     Double(reds) / perTeam, Double(injuries) / Double(matches), possession / Double(matches) * 100))
        XCTAssertTrue((8...16).contains(Double(shots) / perTeam))
        XCTAssertTrue((1.2...2.6).contains(Double(yellows) / perTeam))
        XCTAssertTrue((0.02...0.15).contains(Double(reds) / perTeam))
        XCTAssertTrue((0.04...0.2).contains(Double(injuries) / Double(matches)))
        XCTAssertTrue((0.45...0.6).contains(possession / Double(matches)))

        var noInjuries = MatchRules()
        noInjuries.injuries = false
        for seed in 0..<300 {
            let r = QuickSim.simulate(home: home, away: away, rules: noInjuries, seed: UInt64(seed))
            XCTAssertFalse(r.lines.contains(where: \.injured))
        }
    }

    func testTacticsAndConditionMoveTheOdds() {
        var home = TestSquads.team(name: "Home", level: 70, seed: 1, idBase: 0)
        let away = TestSquads.team(name: "Away", level: 70, seed: 2, idBase: 100)
        let balanced = QuickSim.expectedGoals(home: home, away: away)
        XCTAssertEqual(balanced.home + balanced.away, 2.6, accuracy: 0.25)
        XCTAssertGreaterThan(balanced.home, balanced.away)

        home.tactic.mentality = .veryAttacking
        let bold = QuickSim.expectedGoals(home: home, away: away)
        XCTAssertGreaterThan(bold.home, balanced.home)
        XCTAssertGreaterThan(bold.away, balanced.away)

        home.tactic.mentality = .balanced
        for i in home.starters.indices {
            home.starters[i].fitness = 40
            home.starters[i].form = 15
            home.starters[i].morale = 30
        }
        let weary = QuickSim.expectedGoals(home: home, away: away)
        XCTAssertLessThan(weary.home, balanced.home)
        XCTAssertGreaterThan(weary.away, balanced.away)

        let neutral = QuickSim.expectedGoals(home: away, away: away, neutralVenue: true)
        XCTAssertEqual(neutral.home, neutral.away, accuracy: 0.0001)
    }

    func testAWorldFixtureSimulatesQuickly() {
        let world = World.generate()
        let teams = world.matchTeams(home: 0, away: 13)
        let start = Date()
        var goals = 0
        for seed in 0..<2_000 {
            let r = QuickSim.simulate(home: teams.home, away: teams.away, rules: MatchRules(), seed: UInt64(seed))
            goals += r.homeGoals + r.awayGoals
        }
        let each = Date().timeIntervalSince(start) / 2_000
        print(String(format: "quick match: %.3f ms, %.2f goals", each * 1_000, Double(goals) / 2_000))
        XCTAssertLessThan(each, 0.001)
    }
}
