import XCTest
@testable import ShoesBallCore

/// Whole matches played by the engine with nobody at the controls.
final class MatchTests: XCTestCase {
    private func play(_ setup: MatchSetup) -> MatchEngine {
        var engine = MatchEngine(setup: setup)
        engine.runToEnd()
        XCTAssertEqual(engine.state.phase, .finished)
        return engine
    }

    // MARK: Balance

    func testGoalsPerMatchLookLikeFootballOverTwoHundredMatches() {
        var goals = 0, shots = 0, draws = 0, passes = 0, completed = 0
        let matches = 200
        for seed in 1...matches {
            let result = play(TestSquads.match(seed: UInt64(seed))).result()
            goals += result.homeGoals + result.awayGoals
            shots += result.homeStats.shots + result.awayStats.shots
            passes += result.homeStats.passes + result.awayStats.passes
            completed += result.homeStats.passesCompleted + result.awayStats.passesCompleted
            if result.homeGoals == result.awayGoals { draws += 1 }
        }
        let average = Double(goals) / Double(matches)
        XCTAssertGreaterThanOrEqual(average, 2.0, "average \(average)")
        XCTAssertLessThanOrEqual(average, 3.5, "average \(average)")
        XCTAssertGreaterThan(Double(shots) / Double(matches), 9)
        XCTAssertLessThan(Double(shots) / Double(matches), 32)
        XCTAssertGreaterThan(Double(completed) / Double(passes), 0.6)
        XCTAssertGreaterThan(draws, matches / 10)
        XCTAssertLessThan(draws, matches / 2)
    }

    func testStrongerTeamWinsMoreOften() {
        var strong = 0, weak = 0
        for seed in 1...60 {
            // Alternate who plays at home so the venue cancels out.
            let strongAtHome = seed % 2 == 0
            let setup = TestSquads.match(home: strongAtHome ? 80 : 62, away: strongAtHome ? 62 : 80, seed: UInt64(seed) &+ 500)
            let result = play(setup).result()
            guard let winner = result.winner else { continue }
            if (winner == 0) == strongAtHome { strong += 1 } else { weak += 1 }
        }
        XCTAssertGreaterThan(strong, weak * 2, "strong \(strong) weak \(weak)")
        XCTAssertGreaterThan(strong, 30)
    }

    // MARK: Determinism

    func testSameSeedGivesTheSameMatch() {
        let a = play(TestSquads.match(seed: 77))
        let b = play(TestSquads.match(seed: 77))
        XCTAssertEqual(a.state, b.state)
        XCTAssertEqual(a.result(), b.result())
        let c = play(TestSquads.match(seed: 78))
        XCTAssertNotEqual(a.state.tick == c.state.tick && a.result() == c.result(), true)
    }

    /// Pad inputs that vary from tick to tick but come from a seed, like a recorded player.
    private func scriptedInputs(count: Int, seed: UInt64) -> [PadInput] {
        var rng = SeededRandom(seed: seed)
        var inputs: [PadInput] = []
        var current = PadInput()
        for tick in 0..<count {
            if tick % 20 == 0 {
                current = PadInput()
                current.move = Vec2(angle: rng.double(0, 2 * .pi), length: rng.chance(0.85) ? 1 : 0)
                current.sprint = rng.chance(0.5)
                current.pass = rng.chance(0.25)
                current.shoot = rng.chance(0.08)
                current.through = rng.chance(0.08)
                current.lob = rng.chance(0.05)
                current.switchPlayer = rng.chance(0.1)
                current.modifier = rng.chance(0.1)
            }
            inputs.append(current)
        }
        return inputs
    }

    private func humanSetup(seed: UInt64) -> MatchSetup {
        var setup = TestSquads.match(seed: seed, halfMinutes: 2)
        setup.controllers = [ControllerSetup(team: 0)]
        return setup
    }

    func testRecordedInputsReproduceTheMatchExactly() {
        let inputs = scriptedInputs(count: 6000, seed: 9)
        func run() -> MatchState {
            var engine = MatchEngine(setup: humanSetup(seed: 21))
            for input in inputs {
                if engine.state.phase == .halfTime || engine.state.phase == .periodBreak { engine.resume() }
                if engine.state.phase == .finished { break }
                engine.step(inputs: [input])
            }
            return engine.state
        }
        let first = run(), second = run()
        XCTAssertEqual(first, second)
        XCTAssertGreaterThan(first.players.filter { $0.team == 0 }.map(\.stats.touches).reduce(0, +), 3, "the scripted player did take part")
    }

    func testMatchResumesFromASavedSnapshot() throws {
        let inputs = scriptedInputs(count: 5000, seed: 4)
        var full = MatchEngine(setup: humanSetup(seed: 33))
        var saved: Data?
        for (tick, input) in inputs.enumerated() {
            if tick == 2000 { saved = try JSONEncoder().encode(full.state) }
            if full.state.phase == .halfTime || full.state.phase == .periodBreak { full.resume() }
            full.step(inputs: [input])
        }
        let state = try JSONDecoder().decode(MatchState.self, from: XCTUnwrap(saved))
        var resumed = MatchEngine(state: state)
        for input in inputs[2000...] {
            if resumed.state.phase == .halfTime || resumed.state.phase == .periodBreak { resumed.resume() }
            resumed.step(inputs: [input])
        }
        XCTAssertEqual(resumed.state, full.state)
    }

    // MARK: Time

    func testAddedTimeIsAnnouncedAndPlayedInBothHalves() {
        var engine = MatchEngine(setup: TestSquads.match(seed: 12))
        var announced: [PeriodKind: Int] = [:]
        var endClock: [PeriodKind: Double] = [:]
        while engine.state.phase != .finished {
            if engine.state.phase == .halfTime { engine.resume() }
            let period = engine.state.period
            let events = engine.step()
            for event in events {
                if case .added(let minutes) = event { announced[period] = minutes }
                if event == .halfTime || event == .fullTime { endClock[period] = engine.state.clock }
            }
        }
        XCTAssertEqual(Set(announced.keys), [.firstHalf, .secondHalf])
        XCTAssertTrue((1...4).contains(announced[.firstHalf] ?? 0))
        XCTAssertTrue((2...7).contains(announced[.secondHalf] ?? 0))
        for period in [PeriodKind.firstHalf, .secondHalf] {
            let limit = 45.0 * 60 + Double(announced[period] ?? 0) * 60
            XCTAssertGreaterThanOrEqual(endClock[period] ?? 0, limit - 0.5)
            // The referee may let an attack finish, but not for long.
            XCTAssertLessThan(endClock[period] ?? 0, limit + 45)
        }
        XCTAssertEqual(engine.state.homeDirection, -1, "the sides change ends at half-time")
    }

    func testLevelKnockoutMatchGoesToExtraTimeAndThenPenalties() {
        var sawExtraTime = false, sawShootout = false
        for seed in 1...12 {
            var setup = TestSquads.match(seed: UInt64(seed) &+ 900)
            setup.rules.extraTime = true
            setup.rules.shootout = true
            setup.scenario = MatchScenario(homeGoals: 1, awayGoals: 1, minute: 88)
            let engine = play(setup)
            let result = engine.result()
            XCTAssertNotNil(result.winner, "a knockout match always has a winner")
            if result.wentToExtraTime {
                sawExtraTime = true
                XCTAssertGreaterThanOrEqual(engine.state.period.rawValue, PeriodKind.extraSecond.rawValue)
            } else {
                XCTAssertNotEqual(result.homeGoals, result.awayGoals)
            }
            if let h = result.homeShootout, let a = result.awayShootout {
                sawShootout = true
                XCTAssertEqual(result.homeGoals, result.awayGoals)
                XCTAssertNotEqual(h, a)
            }
        }
        XCTAssertTrue(sawExtraTime)
        XCTAssertTrue(sawShootout)
    }

    func testSecondLegIsDecidedOnAggregate() {
        for seed in 1...8 {
            // 1-0 up on the night but 0-1 from the first leg: level over the two matches.
            var setup = TestSquads.match(seed: UInt64(seed) &+ 300)
            setup.aggregate = AggregateScore(home: 0, away: 1)
            setup.scenario = MatchScenario(homeGoals: 1, awayGoals: 0, minute: 89)
            let result = play(setup).result()
            let home = result.homeGoals, away = result.awayGoals + 1
            if home == away {
                XCTAssertTrue(result.wentToExtraTime)
                XCTAssertNotNil(result.homeShootout, "level on aggregate after extra time means penalties")
            }
            // Ahead on the night and on aggregate: it ends at ninety minutes.
            setup.aggregate = AggregateScore(home: 2, away: 0)
            let clear = play(setup).result()
            XCTAssertFalse(clear.wentToExtraTime)
        }
    }

    func testDrawStandsWhenTheRulesDoNotAskForAWinner() {
        var setup = TestSquads.match(seed: 5)
        setup.scenario = MatchScenario(homeGoals: 2, awayGoals: 2, minute: 89)
        var draws = 0
        for seed in 1...6 {
            setup.seed = UInt64(seed)
            let result = play(setup).result()
            XCTAssertFalse(result.wentToExtraTime)
            XCTAssertNil(result.homeShootout)
            if result.homeGoals == result.awayGoals { draws += 1 }
        }
        XCTAssertGreaterThan(draws, 0)
    }

    func testShootoutFollowsTheRules() {
        for seed in 1...25 {
            var setup = TestSquads.match(seed: UInt64(seed) &+ 40)
            setup.scenario = MatchScenario(homeGoals: 0, awayGoals: 0, minute: 0, startWithShootout: true)
            let engine = play(setup)
            let history = engine.state.shootout?.history ?? [[], []]
            let goals = history.map { $0.filter { $0 }.count }
            let taken = history.map(\.count)
            XCTAssertNotEqual(goals[0], goals[1], "seed \(seed)")
            XCTAssertLessThanOrEqual(abs(taken[0] - taken[1]), 1)
            let winner = goals[0] > goals[1] ? 0 : 1
            if max(taken[0], taken[1]) <= 5 {
                // Decided inside the first five: the loser could no longer catch up, and it stopped at once.
                XCTAssertGreaterThan(goals[winner], goals[1 - winner] + (5 - taken[1 - winner]) - (taken[0] == 5 && taken[1] == 5 ? 1 : 0))
            } else {
                // Sudden death: the same number of kicks each, one goal apart.
                XCTAssertEqual(taken[0], taken[1])
                XCTAssertEqual(goals[winner] - goals[1 - winner], 1)
            }
            let result = engine.result()
            XCTAssertEqual(result.homeShootout, goals[0])
            XCTAssertEqual(result.awayShootout, goals[1])
            XCTAssertEqual(result.winner, winner)
        }
    }

    // MARK: Artificial intelligence

    func testTeamsKeepTheirShapeAndNobodyStandsIdle() {
        var engine = MatchEngine(setup: TestSquads.match(seed: 15))
        var lineSum: [Int: [PitchLine: Double]] = [0: [:], 1: [:]]
        var samples = 0
        var keeperInArea = [0, 0], keeperSamples = 0
        var stillFor = [Int: Double]()
        var longestStill = 0.0
        while engine.state.phase != .finished {
            if engine.state.phase == .halfTime { engine.resume() }
            engine.step()
            let s = engine.state
            guard s.phase == .play else {
                stillFor.removeAll()
                continue
            }
            for p in s.players where p.onPitch && !p.isKeeper {
                if p.vel.length < 0.15, p.action == .none {
                    stillFor[p.index, default: 0] += MatchEngine.dt
                    longestStill = max(longestStill, stillFor[p.index] ?? 0)
                } else {
                    stillFor[p.index] = 0
                }
            }
            guard s.tick % 120 == 0 else { continue }
            samples += 1
            keeperSamples += 1
            for team in 0..<2 {
                let slots = s.teams[team].tactic.formation.slots
                for p in s.players where p.onPitch && p.team == team {
                    let rel = engine.relX(p.pos, team: team)
                    if p.isKeeper {
                        if rel < -Pitch.halfLength + Pitch.penaltyAreaDepth + 6 { keeperInArea[team] += 1 }
                    } else if slots.indices.contains(p.slot) {
                        lineSum[team]?[slots[p.slot].position.line, default: 0] += rel
                    }
                }
            }
        }
        XCTAssertGreaterThan(samples, 100)
        for team in 0..<2 {
            let slots = engine.state.teams[team].tactic.formation.slots
            func mean(_ line: PitchLine) -> Double {
                let count = slots.filter { $0.position.line == line }.count
                return (lineSum[team]?[line] ?? 0) / Double(max(1, count) * samples)
            }
            // On average the defence sits behind the midfield, and the midfield behind the attack.
            XCTAssertLessThan(mean(.defence), mean(.midfield) - 4, "team \(team)")
            XCTAssertLessThan(mean(.midfield), mean(.attack) - 4, "team \(team)")
            XCTAssertGreaterThan(Double(keeperInArea[team]) / Double(keeperSamples), 0.9, "team \(team) keeper strays")
        }
        // With the ball in play nobody plants his feet for long.
        XCTAssertLessThan(longestStill, 12, "an outfield player stood still for \(longestStill) s")
        for p in engine.state.players where p.onPitch && !p.isKeeper && p.stats.minutes > 80 {
            XCTAssertGreaterThan(p.stats.distance, 1200, "\(p.name) covered only \(p.stats.distance) m")
        }
    }

    func testHarderLevelsThinkFasterDecideBetterAndPressMore() {
        let levels = Difficulty.allCases
        XCTAssertEqual(levels.count, 5)
        for (easier, harder) in zip(levels, levels.dropFirst()) {
            XCTAssertGreaterThan(easier.reaction, harder.reaction)
            XCTAssertLessThan(easier.decisionQuality, harder.decisionQuality)
            XCTAssertLessThan(easier.pressAggression, harder.pressAggression)
        }
    }

    func testOpponentIsMoreDangerousOnAHarderLevel() {
        // A player who never touches the controls, against the game on its easiest and hardest levels.
        func balance(_ difficulty: Difficulty) -> Int {
            var total = 0
            for seed in 1...14 {
                var setup = TestSquads.match(seed: UInt64(seed) &+ 70, halfMinutes: 4, difficulty: difficulty)
                setup.controllers = [ControllerSetup(team: 0)]
                let result = play(setup).result()
                total += (result.awayGoals - result.homeGoals) * 3 + result.awayStats.shotsOnTarget - result.homeStats.shotsOnTarget
            }
            return total
        }
        XCTAssertGreaterThan(balance(.legend), balance(.beginner))
    }

    func testResultAddsUp() {
        let engine = play(TestSquads.match(seed: 31))
        let result = engine.result()
        XCTAssertEqual(result.goals.filter { $0.team == 0 }.count, result.homeGoals)
        XCTAssertEqual(result.goals.filter { $0.team == 1 }.count, result.awayGoals)
        XCTAssertEqual(result.homeStats.goals, result.homeGoals)
        XCTAssertGreaterThanOrEqual(result.homeStats.shots, result.homeStats.shotsOnTarget)
        XCTAssertGreaterThanOrEqual(result.homeStats.shotsOnTarget, result.homeGoals - result.goals.filter { $0.team == 0 && $0.ownGoal }.count)
        XCTAssertEqual(result.possession(of: 0) + result.possession(of: 1), 1, accuracy: 0.0001)
        XCTAssertTrue(result.lines.contains { $0.playerID == result.playerOfTheMatchID })
        for line in result.lines where line.played {
            XCTAssertTrue((1.0...10.0).contains(line.stats.rating), "\(line.name) rated \(line.stats.rating)")
        }
        XCTAssertEqual(result.lines.filter { $0.played && $0.team == 0 }.count >= 11, true)
    }

    func testAReplacedPlayerLeavesByTheNearestLineBeforeTheChangeIsMade() {
        var reached = 0, changes = 0
        for seed: UInt64 in [5, 6, 7, 8, 9, 10] {
            var engine = MatchEngine(setup: TestSquads.match(seed: seed, halfMinutes: 3))
            var ticks = 0
            var asked = false, off = -1, made = false
            var held = 0, clockAtStart: Double?, lastGap = 1e9
            while engine.state.phase != .finished, ticks < 60 * 60 * 8, !made {
                if !asked, engine.state.phase == .play, ticks > 600,
                   let leaving = engine.state.players.firstIndex(where: { $0.team == 0 && $0.onPitch && $0.slot == 9 }),
                   let on = engine.state.players.firstIndex(where: { $0.team == 0 && !$0.onPitch && $0.naturalPosition != .gk }) {
                    asked = engine.requestSubstitution(team: 0, off: leaving, on: on)
                    off = leaving
                }
                if engine.state.changeClock != nil, off >= 0 {
                    held += 1
                    let pos = engine.state.players[off].pos
                    lastGap = pos.distance(to: MatchEngine.nearestWayOff(from: pos))
                    if clockAtStart == nil { clockAtStart = engine.state.clock }
                    XCTAssertEqual(engine.state.clock, clockAtStart ?? 0, accuracy: 0.0001, "the watch ran while the change was made")
                }
                for event in engine.step(inputs: []) {
                    if case .substitution = event { made = true }
                }
                ticks += 1
            }
            XCTAssertTrue(made, "the change was never made")
            XCTAssertNil(engine.state.changeClock)
            XCTAssertLessThanOrEqual(held, 60 * 6 + 2, "the stoppage was held for \(held) ticks")
            if held > 0 {
                changes += 1
                if lastGap < 1.6 { reached += 1 }
            }
        }
        XCTAssertGreaterThan(changes, 2, "hardly any change was made during a stoppage")
        XCTAssertGreaterThanOrEqual(reached, changes - 1, "only \(reached) of \(changes) replaced players were off before the game went on")
    }
}
