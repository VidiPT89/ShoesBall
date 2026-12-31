import XCTest
@testable import ShoesBallCore

final class ChallengesTests: XCTestCase {
    private static let world = World.generate()

    private func date(_ year: Int, _ month: Int, _ day: Int) -> DateComponents {
        DateComponents(year: year, month: month, day: day)
    }

    /// One challenge of every kind, found by walking the calendar.
    private static let onePerKind: [DailyScenarioKind: DailyChallenge] = {
        var found: [DailyScenarioKind: DailyChallenge] = [:]
        var day = DailyDate(year: 2027, month: 1, day: 1)
        for offset in 0..<40 where found.count < DailyScenarioKind.allCases.count {
            day = ChallengesTests.dateAfter(DailyDate(year: 2027, month: 1, day: 1), days: offset)
            let challenge = DailyChallenge.make(for: day, world: world)
            if found[challenge.kind] == nil { found[challenge.kind] = challenge }
        }
        return found
    }()

    private static func dateAfter(_ start: DailyDate, days: Int) -> DailyDate {
        let lengths = [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31]
        var date = start
        for _ in 0..<days {
            date.day += 1
            if date.day > lengths[date.month - 1] {
                date.day = 1
                date.month += 1
                if date.month > 12 {
                    date.month = 1
                    date.year += 1
                }
            }
        }
        return date
    }

    // MARK: Dates

    func testDayNumbersAreConsecutiveAcrossMonthsAndYears() {
        XCTAssertEqual(DailyDate(year: 1970, month: 1, day: 1).dayNumber, 0)
        XCTAssertEqual(DailyDate(year: 2000, month: 3, day: 1).dayNumber, 11_017)
        XCTAssertEqual(DailyDate(year: 2028, month: 3, day: 1).dayNumber - DailyDate(year: 2028, month: 2, day: 28).dayNumber, 2)
        XCTAssertEqual(DailyDate(year: 2027, month: 3, day: 1).dayNumber - DailyDate(year: 2027, month: 2, day: 28).dayNumber, 1)
        XCTAssertEqual(DailyDate(year: 2027, month: 1, day: 1).dayNumber - DailyDate(year: 2026, month: 12, day: 31).dayNumber, 1)
        var previous = DailyDate(year: 2027, month: 1, day: 1).dayNumber
        for offset in 1..<365 {
            let number = ChallengesTests.dateAfter(DailyDate(year: 2027, month: 1, day: 1), days: offset).dayNumber
            XCTAssertEqual(number, previous + 1)
            previous = number
        }
        XCTAssertLessThan(DailyDate(year: 2026, month: 12, day: 31), DailyDate(year: 2027, month: 1, day: 1))
        XCTAssertEqual(DailyDate(date(2027, 5, 9)), DailyDate(year: 2027, month: 5, day: 9))
    }

    // MARK: Match of the Day

    func testSameDateGivesSameChallenge() {
        let first = DailyChallenge.make(for: date(2027, 3, 14), world: ChallengesTests.world)
        let again = DailyChallenge.make(for: date(2027, 3, 14), world: World.generate())
        XCTAssertEqual(first, again)
        XCTAssertEqual(first.matchSetup(), again.matchSetup())
        XCTAssertEqual(first.date, DailyDate(year: 2027, month: 3, day: 14))
        let next = DailyChallenge.make(for: date(2027, 3, 15), world: ChallengesTests.world)
        XCTAssertNotEqual(first.seed, next.seed)
        XCTAssertNotEqual(first, next)
    }

    func testAYearOfDatesCoversEveryScenarioKind() {
        XCTAssertGreaterThanOrEqual(DailyScenarioKind.allCases.count, 8)
        var counts: [DailyScenarioKind: Int] = [:]
        var pairs: Set<[Int]> = []
        var sides: Set<Int> = []
        for offset in 0..<365 {
            let day = ChallengesTests.dateAfter(DailyDate(year: 2027, month: 1, day: 1), days: offset)
            let challenge = DailyChallenge.make(for: day, world: ChallengesTests.world)
            counts[challenge.kind, default: 0] += 1
            pairs.insert([challenge.home.clubID, challenge.away.clubID])
            sides.insert(challenge.userSide)
            XCTAssertNotEqual(challenge.home.clubID, challenge.away.clubID)
            XCTAssertEqual(challenge.home.starters.count, 11)
            XCTAssertEqual(challenge.away.starters.count, 11)
        }
        XCTAssertEqual(Set(counts.keys), Set(DailyScenarioKind.allCases))
        XCTAssertTrue(counts.values.allSatisfy { $0 >= 30 }, "\(counts)")
        XCTAssertGreaterThan(pairs.count, 300)
        XCTAssertEqual(sides, [0, 1])
    }

    func testScenariosAreWhatTheirKindSays() throws {
        let all = ChallengesTests.onePerKind
        XCTAssertEqual(all.count, DailyScenarioKind.allCases.count)
        for (kind, challenge) in all {
            let s = challenge.scenario
            let mine = challenge.userSide == 0 ? s.homeGoals : s.awayGoals
            let theirs = challenge.userSide == 0 ? s.awayGoals : s.homeGoals
            let mySentOff = challenge.userSide == 0 ? s.homeSentOff : s.awaySentOff
            let theirSentOff = challenge.userSide == 0 ? s.awaySentOff : s.homeSentOff
            switch kind {
            case .trailingLate:
                XCTAssertEqual(theirs - mine, 1)
                XCTAssertEqual(s.minute, 80)
            case .holdWithTen:
                XCTAssertEqual(mine, theirs)
                XCTAssertEqual(mySentOff, 1)
            case .shootout:
                XCTAssertTrue(s.startWithShootout)
                XCTAssertTrue(challenge.rules.shootout)
            case .protectLeadAway:
                XCTAssertEqual(challenge.userSide, 1)
                XCTAssertEqual(mine - theirs, 1)
                XCTAssertEqual(mySentOff, 1)
            case .twoLateGoals:
                XCTAssertEqual(s.minute, 75)
                XCTAssertEqual(challenge.goal, .scoreGoals(2))
            case .twoGoalComeback:
                XCTAssertEqual(theirs - mine, 2)
            case .giantKilling:
                XCTAssertEqual(s, MatchScenario())
                let own = try XCTUnwrap(ChallengesTests.world.club(challenge.userTeam.clubID))
                let rival = try XCTUnwrap(ChallengesTests.world.club(challenge.opponent.clubID))
                XCTAssertGreaterThan(rival.reputation, own.reputation + 15)
            case .shutOut:
                XCTAssertEqual(mine - theirs, 1)
                XCTAssertEqual(challenge.goal, .winWithoutConceding)
            case .extraTime:
                XCTAssertEqual(s.minute, 90)
                XCTAssertTrue(challenge.rules.extraTime && challenge.rules.shootout)
            case .winByTwo:
                XCTAssertEqual(theirSentOff, 1)
                XCTAssertEqual(challenge.goal, .winByMargin(2))
            }
            let setup = challenge.matchSetup(halfMinutes: 4, difficulty: .worldClass)
            XCTAssertEqual(setup.scenario, s)
            XCTAssertEqual(setup.controllers.count, 1)
            XCTAssertEqual(setup.controllers[0].team, challenge.userSide)
            XCTAssertNil(setup.controllers[0].lockedPlayerID)
            XCTAssertEqual(setup.rules.halfMinutes, 4)
            XCTAssertEqual(setup.difficulty, .worldClass)
            XCTAssertEqual(setup.seed, challenge.seed)
            XCTAssertEqual(challenge.description.arguments, [.text(challenge.userTeam.name), .text(challenge.opponent.name)])
        }
    }

    func testEveryScenarioCanBeWonAndLost() {
        for (kind, challenge) in ChallengesTests.onePerKind {
            let user = challenge.userSide
            func result(mine: Int, theirs: Int, kicks: (Int, Int)? = nil) -> MatchResult {
                var r = MatchResult()
                let startMine = user == 0 ? challenge.scenario.homeGoals : challenge.scenario.awayGoals
                let startTheirs = user == 0 ? challenge.scenario.awayGoals : challenge.scenario.homeGoals
                r.homeGoals = user == 0 ? startMine + mine : startTheirs + theirs
                r.awayGoals = user == 0 ? startTheirs + theirs : startMine + mine
                if let kicks {
                    r.homeShootout = user == 0 ? kicks.0 : kicks.1
                    r.awayShootout = user == 0 ? kicks.1 : kicks.0
                }
                return r
            }
            let good: MatchResult, bad: MatchResult
            switch challenge.goal {
            case .win:
                good = kind == .extraTime ? result(mine: 0, theirs: 0, kicks: (5, 4)) : result(mine: 1, theirs: 0)
                bad = kind == .extraTime ? result(mine: 0, theirs: 0, kicks: (3, 4)) : result(mine: 0, theirs: 1)
                XCTAssertTrue(challenge.isWon(result(mine: 2, theirs: 1)), "\(kind)")
            case .avoidDefeat:
                good = result(mine: 2, theirs: 0)
                bad = result(mine: 0, theirs: 1)
            case .winShootout:
                good = result(mine: 0, theirs: 0, kicks: (5, 3))
                bad = result(mine: 0, theirs: 0, kicks: (2, 4))
            case .scoreGoals(let n):
                good = result(mine: n, theirs: 5)
                bad = result(mine: n - 1, theirs: 0)
            case .winWithoutConceding:
                good = result(mine: 0, theirs: 0)
                bad = result(mine: 3, theirs: 1)
            case .winByMargin(let n):
                good = result(mine: n, theirs: 0)
                bad = result(mine: n, theirs: 1)
            }
            XCTAssertTrue(challenge.isWon(good), "\(kind) cannot be won")
            XCTAssertFalse(challenge.isWon(bad), "\(kind) cannot be lost")
        }
    }

    func testChallengeSetupRunsInTheQuickModel() {
        for (_, challenge) in ChallengesTests.onePerKind {
            let setup = challenge.matchSetup()
            let result = QuickSim.simulate(home: setup.home, away: setup.away, rules: setup.rules, seed: setup.seed)
            XCTAssertEqual(result.lines.filter { $0.played }.count >= 22, true)
            _ = challenge.isWon(result)
        }
    }

    func testStandaloneShootoutSetup() throws {
        let world = ChallengesTests.world
        let clubs = world.clubs(inLeague: 2, division: 0)
        let setup = Challenges.shootoutSetup(home: clubs[0].id, away: clubs[1].id, world: world, userSide: 1, seed: 99)
        XCTAssertEqual(setup.home.clubID, clubs[0].id)
        XCTAssertEqual(setup.away.clubID, clubs[1].id)
        XCTAssertEqual(setup.scenario?.startWithShootout, true)
        XCTAssertTrue(setup.rules.shootout)
        XCTAssertEqual(setup.controllers, [ControllerSetup(team: 1)])
        XCTAssertEqual(setup.seed, 99)
        XCTAssertEqual(setup.home.starters.count, 11)
        XCTAssertEqual(Challenges.shootoutSetup(home: clubs[0].id, away: clubs[1].id, world: world, userSide: 7, seed: 1).controllers[0].team, 1)
        // The engine takes it straight to the kicks and finds a winner.
        var engine = MatchEngine(setup: setup)
        XCTAssertEqual(engine.state.phase, .shootout)
        engine.runToEnd()
        XCTAssertNotNil(engine.result().winner)
    }

    // MARK: Training centre and tutorial

    func testDrillsAndMedalThresholds() {
        XCTAssertEqual(Challenges.drills.count, 7)
        XCTAssertEqual(Set(Challenges.drills.map(\.kind)), Set(DrillKind.allCases))
        XCTAssertEqual(Set(Challenges.drills.map(\.id)).count, 7)
        for drill in Challenges.drills {
            XCTAssertGreaterThan(drill.bronze, 0)
            XCTAssertLessThan(drill.bronze, drill.silver)
            XCTAssertLessThan(drill.silver, drill.gold)
            XCTAssertLessThanOrEqual(drill.gold, drill.maxScore)
            XCTAssertNotEqual(drill.durationSeconds == nil, drill.attempts == nil, "\(drill.id) is timed or counted, not both")
            XCTAssertEqual(drill.medal(for: drill.bronze - 1), .none)
            XCTAssertEqual(drill.medal(for: drill.bronze), .bronze)
            XCTAssertEqual(drill.medal(for: drill.silver - 1), .bronze)
            XCTAssertEqual(drill.medal(for: drill.silver), .silver)
            XCTAssertEqual(drill.medal(for: drill.gold - 1), .silver)
            XCTAssertEqual(drill.medal(for: drill.gold), .gold)
            XCTAssertEqual(drill.medal(for: drill.maxScore + 10), .gold)
            XCTAssertEqual(Challenges.drill(drill.id), drill)
        }
        XCTAssertNil(Challenges.drill("juggling"))
        XCTAssertLessThan(Medal.bronze, Medal.gold)
        XCTAssertEqual(Challenges.genericMedal(for: 10), .none)
        XCTAssertEqual(Challenges.genericMedal(for: 90), .gold)
    }

    func testTutorialStepsAndConditions() {
        XCTAssertEqual(Tutorial.steps.map(\.id), ["move", "sprint", "pass", "throughBall", "shoot", "tackle", "switchPlayer"])
        var progress = TutorialProgress()
        XCTAssertTrue(Tutorial.steps.allSatisfy { !$0.condition.isMet(by: progress) })
        progress.distance = 40
        progress.sprintSeconds = 4
        progress.passesCompleted = 5
        progress.throughBallsCompleted = 2
        progress.shotsOnTarget = 3
        progress.tacklesWon = 2
        progress.switches = 3
        XCTAssertTrue(Tutorial.steps.allSatisfy { $0.condition.isMet(by: progress) })
        progress.passesCompleted = 4
        XCTAssertFalse(TutorialCondition.completePasses(5).isMet(by: progress))
        XCTAssertEqual(Tutorial.nextStep(after: []), 0)
        XCTAssertEqual(Tutorial.nextStep(after: ["move", "sprint"]), 2)
        XCTAssertNil(Tutorial.nextStep(after: Set(Tutorial.steps.map(\.id))))
    }

    func testTextKeysAreUnique() {
        let keys = Challenges.allTextKeys
        XCTAssertEqual(Set(keys).count, keys.count)
        XCTAssertTrue(keys.allSatisfy { $0.hasPrefix("ch.") })
        XCTAssertTrue(PlayerCareer.allTextKeys.allSatisfy { $0.hasPrefix("pc.") })
        XCTAssertTrue(Profile.allTextKeys.allSatisfy { $0.hasPrefix("pf.") })
    }
}
