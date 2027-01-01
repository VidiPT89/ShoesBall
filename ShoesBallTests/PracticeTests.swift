import XCTest
@testable import ShoesBallCore

/// A scripted player good enough to finish every drill: it reads the pitch and presses the right button.
struct PracticeBot {
    private var attempt = 0
    private var tick = 0
    private var cooldown = 0
    private var crossed = false
    /// Which way the free-kick aim is steered: +1 to the keeper's side, -1 over the wall.
    var freeKickSide = 1.0

    mutating func input(for p: PracticeEngine) -> PadInput {
        if p.attempt != attempt {
            attempt = p.attempt
            tick = 0
            cooldown = 0
            crossed = false
        }
        defer {
            tick += 1
            cooldown = max(0, cooldown - 1)
        }
        var pad = PadInput()
        guard p.stage != .pause else { return pad }
        let s = p.match.state
        let me = s.players[p.cast.user]
        let ball = s.ball.pos.xy
        let goal = Vec2(Pitch.halfLength, 0)

        switch p.kind {
        case .passing:
            if p.stage == .ready, (20..<23).contains(tick), let zone = p.targets.first(where: { $0.kind == .zone }) {
                pad.move = (zone.position - ball).normalized
                pad.pass = true
            }

        case .slalom:
            if let gate = p.targets.first(where: { $0.isActive }) {
                pad.move = (gate.position - ball).normalized
                // Turns round a ball that has ended up behind him instead of running away from it.
                let toBall = ball - me.pos
                if me.vel.length < 0.6, toBall.length > 0.6, toBall.normalized.dot(pad.move) < 0 { pad.move = toBall.normalized }
            }

        case .shooting:
            if p.stage == .ready, (20..<46).contains(tick) {
                let keeperY = s.players[p.cast.awayKeeper].pos.y
                pad.move = (Vec2(goal.x, keeperY > 0 ? -3 : 3) - ball).normalized
                pad.shoot = true
            }

        case .freeKicks:
            if p.stage == .ready {
                let nearSide: Double = ball.y >= 0 ? 1 : -1
                if tick < 30 { pad.move = Vec2(1, -nearSide * freeKickSide) }
                if (40..<72).contains(tick) { pad.shoot = true }
            }

        case .crossing:
            if p.stage == .ready {
                pad.move = Vec2(1, 0)
                pad.sprint = ball.x < 29
                // The cross is struck as he catches up with the ball, not while it is still running away from him.
                if ball.x >= 33, !crossed, me.pos.distance(to: ball) < 0.95 {
                    crossed = true
                    cooldown = 3
                }
                pad.lob = crossed && cooldown > 0
            }

        case .defending:
            let ownGoal = Vec2(-Pitch.halfLength, 0)
            let spot = ball + (ownGoal - ball).normalized * 1.2
            let gap = me.pos.distance(to: ball)
            pad.move = ((gap < 2.5 ? ball : spot) - me.pos).normalized
            pad.sprint = gap > 4
            if gap < 1.25, cooldown == 0 {
                pad.shoot = true
                cooldown = 45
            }

        case .goalkeeping:
            if p.stage == .flight, s.ball.vel.x < -1 {
                let t = (me.pos.x - s.ball.pos.x) / s.ball.vel.x
                let y = s.ball.pos.y + s.ball.vel.y * t
                let off = y - me.pos.y
                if abs(off) > 0.25 { pad.move = Vec2(0, off > 0 ? 1 : -1) }
                if abs(off) > 0.9, t < 0.55, cooldown == 0 {
                    pad.shoot = true
                    cooldown = 60
                }
            }

        case .freePlay:
            pad.move = (goal - me.pos).normalized
            pad.shoot = tick % 90 < 12
        case .tutorial:
            guard let step = p.prompt?.step else { break }
            let marked = p.scene.marked.map { s.players[$0].pos } ?? .zero
            switch step {
            case .move:
                pad.move = Vec2(tick % 240 < 120 ? 1 : -1, 0)
            case .sprint:
                pad.move = Vec2(tick % 240 < 120 ? 1 : -1, 0)
                pad.sprint = true
            case .pass:
                if tick % 120 >= 20, tick % 120 < 23 {
                    pad.move = (marked - ball).normalized
                    pad.pass = true
                }
            case .throughBall:
                if tick % 180 >= 60, tick % 180 < 63 {
                    pad.move = (marked - ball).normalized
                    pad.through = true
                }
            case .shoot:
                if tick % 150 >= 20, tick % 150 < 40 {
                    pad.move = Vec2(1, 0)
                    pad.shoot = true
                }
            case .tackle:
                let gap = me.pos.distance(to: ball)
                pad.move = (ball - me.pos).normalized
                if gap < 1.25, cooldown == 0 {
                    pad.shoot = true
                    cooldown = 45
                }
            case .switchPlayer:
                pad.switchPlayer = tick % 60 == 30
            }
        }
        return pad
    }
}

final class PracticeTests: XCTestCase {
    static func player(id: Int = 501, position: Position = .cm, level: Int = 74) -> Player {
        var rng = SeededRandom(seed: 12)
        var p = Player(id: id, firstName: "P", lastName: "Trainee", nation: 0, age: 24, position: position)
        p.attributes = TestSquads.attributes(for: position, level: level, rng: &rng)
        p.morale = 60
        return p
    }

    static func practice(_ kind: PracticeKind, seed: UInt64 = 5, difficulty: Difficulty = .professional) -> PracticeEngine {
        PracticeEngine(kind: kind, player: player(), seed: seed, difficulty: difficulty)
    }

    /// Longest any drill can last, with room to spare: the tutorial's seven steps of forty seconds.
    static let tickCap = 60 * 400

    @discardableResult
    static func run(_ p: inout PracticeEngine, bot: Bool) -> Int {
        var driver = PracticeBot()
        var ticks = 0
        while !p.isFinished, ticks < tickCap {
            p.step(input: bot ? driver.input(for: p) : .idle)
            ticks += 1
        }
        return ticks
    }

    /// Steps until the attempt in progress is decided and returns how it ended.
    private func outcome(of p: inout PracticeEngine, input: (PracticeEngine, Int) -> PadInput = { _, _ in .idle },
                         file: StaticString = #filePath, line: UInt = #line) -> (points: Int, outcome: PracticeOutcome)? {
        for tick in 0..<1500 {
            for e in p.step(input: input(p, tick)) {
                switch e {
                case .scored(let points, _, let outcome): return (points, outcome)
                case .missed(let outcome): return (0, outcome)
                default: break
                }
            }
        }
        XCTFail("the attempt never ended", file: file, line: line)
        return nil
    }

    // MARK: Every drill

    func testEveryDrillFinishesAndASimpleBotBeatsIdleHands() {
        for kind in PracticeKind.scored {
            let guide = PracticeEngine.scoreGuide(for: kind)
            XCTAssertLessThan(guide.bronze, guide.silver, "\(kind)")
            XCTAssertLessThan(guide.silver, guide.gold, "\(kind)")
            XCTAssertLessThanOrEqual(guide.gold, guide.max, "\(kind)")
            for seed: UInt64 in [3, 8, 14] {
                var played = PracticeTests.practice(kind, seed: seed)
                let botTicks = PracticeTests.run(&played, bot: true)
                var idle = PracticeTests.practice(kind, seed: seed)
                let idleTicks = PracticeTests.run(&idle, bot: false)

                XCTAssertTrue(played.isFinished, "\(kind) \(seed) hung with the bot after \(botTicks) ticks")
                XCTAssertTrue(idle.isFinished, "\(kind) \(seed) hung with idle hands after \(idleTicks) ticks")
                XCTAssertGreaterThan(played.score, idle.score, "\(kind) \(seed)")
                XCTAssertGreaterThanOrEqual(played.score, guide.bronze, "\(kind) \(seed): the bot is at least a casual player")
                XCTAssertLessThan(idle.score, guide.bronze, "\(kind) \(seed): doing nothing earns no medal")
                for p in [played, idle] {
                    XCTAssertTrue((0...guide.max).contains(p.score), "\(kind) \(seed) scored \(p.score)")
                    XCTAssertEqual(p.results.count, max(p.attempts, 1), "\(kind) \(seed)")
                    XCTAssertEqual(p.match.state.phase == .finished || p.match.state.phase == .halfTime, false)
                }
                // A finished drill stays finished.
                XCTAssertTrue(played.step(input: .idle).isEmpty)
            }
        }
    }

    func testEveryLevelCanBePlayed() {
        for difficulty in Difficulty.allCases {
            for kind in PracticeKind.scored {
                var p = PracticeTests.practice(kind, seed: 41, difficulty: difficulty)
                PracticeTests.run(&p, bot: true)
                XCTAssertTrue(p.isFinished, "\(kind) \(difficulty)")
                XCTAssertGreaterThan(p.score, 0, "\(kind) \(difficulty)")
            }
        }
    }

    func testDrillAnnouncesItsAttemptsAndItsEnd() {
        var p = PracticeTests.practice(.shooting, seed: 2)
        var driver = PracticeBot()
        var started: [Int] = []
        var decided = 0
        var finished: Int?
        while !p.isFinished {
            for e in p.step(input: driver.input(for: p)) {
                switch e {
                case .attemptStarted(let n): started.append(n)
                case .scored, .missed: decided += 1
                case .finished(let score): finished = score
                default: break
                }
            }
        }
        XCTAssertEqual(started, Array(1...10))
        XCTAssertEqual(decided, 10)
        XCTAssertEqual(finished, p.score)
        XCTAssertEqual(p.score, p.results.reduce(0, +))
    }

    // MARK: Free play

    func testFreePlayNeverEndsAndLaysTheBallOutAgain() {
        var idle = PracticeTests.practice(.freePlay, seed: 4)
        for _ in 0..<2400 { idle.step(input: .idle) }
        XCTAssertFalse(idle.isFinished)
        XCTAssertEqual(idle.match.state.phase, .play)

        // Shooting at goal again and again: every ball that goes in, wide or to the keeper comes back.
        var p = PracticeTests.practice(.freePlay, seed: 4)
        var goals = 0
        for tick in 0..<12_000 {
            var pad = PadInput()
            pad.move = Vec2(1, 0)
            pad.shoot = tick % 90 < 12
            for e in p.step(input: pad) {
                if case .scored = e { goals += 1 }
            }
        }
        XCTAssertFalse(p.isFinished)
        XCTAssertGreaterThan(p.attempt, 3, "the ball was laid out again after each shot")
        XCTAssertEqual(p.score, goals)
        XCTAssertTrue(p.targets.isEmpty)
    }

    // MARK: Determinism

    func testSameSeedAndInputsGiveTheSameDrill() {
        for kind in PracticeKind.scored {
            var a = PracticeTests.practice(kind, seed: 17)
            var b = PracticeTests.practice(kind, seed: 17)
            PracticeTests.run(&a, bot: true)
            PracticeTests.run(&b, bot: true)
            XCTAssertEqual(a.score, b.score, "\(kind)")
            XCTAssertEqual(a.results, b.results, "\(kind)")
            XCTAssertEqual(a.match.state, b.match.state, "\(kind)")
        }
    }

    func testRecordedPadReproducesTheDrill() {
        // Inputs that owe nothing to the drill's state, like a recording played back.
        var rng = SeededRandom(seed: 6)
        var inputs: [PadInput] = []
        var current = PadInput()
        for tick in 0..<3000 {
            if tick % 15 == 0 {
                current = PadInput()
                current.move = Vec2(angle: rng.double(0, 2 * .pi), length: rng.chance(0.8) ? 1 : 0)
                current.sprint = rng.chance(0.4)
                current.pass = rng.chance(0.2)
                current.shoot = rng.chance(0.2)
                current.lob = rng.chance(0.1)
                current.through = rng.chance(0.1)
                current.switchPlayer = rng.chance(0.1)
            }
            inputs.append(current)
        }
        for kind in PracticeKind.allCases {
            func play() -> PracticeEngine {
                var p = PracticeTests.practice(kind, seed: 23)
                for input in inputs where !p.isFinished { p.step(input: input) }
                return p
            }
            let a = play(), b = play()
            XCTAssertEqual(a.score, b.score, "\(kind)")
            XCTAssertEqual(a.match.state, b.match.state, "\(kind)")
            XCTAssertEqual(a.targets, b.targets, "\(kind)")
        }
    }

    // MARK: Passing

    private func passOutcome(reversed: Bool) -> (points: Int, outcome: PracticeOutcome)? {
        var p = PracticeTests.practice(.passing, seed: 9)
        return outcome(of: &p) { p, tick in
            var pad = PadInput()
            // The stick is still held when the button comes up: that is the moment the pass is aimed.
            if (10..<16).contains(tick), let zone = p.targets.first(where: { $0.kind == .zone }) {
                let aim = (zone.position - p.ball).normalized
                pad.move = reversed ? -aim : aim
                pad.pass = tick < 13
            }
            return pad
        }
    }

    func testPassStraightToTheTargetScores() {
        let result = passOutcome(reversed: false)
        XCTAssertEqual(result?.outcome, .passReceived)
        XCTAssertGreaterThanOrEqual(result?.points ?? 0, 50)
        XCTAssertLessThanOrEqual(result?.points ?? 0, 100)
    }

    func testPassTheOtherWayDoesNotScore() {
        let result = passOutcome(reversed: true)
        XCTAssertEqual(result?.points, 0)
        XCTAssertEqual(result?.outcome, .passMissed)
    }

    func testCarryingTheBallOutOfThePassingAreaVoidsTheAttempt() {
        var p = PracticeTests.practice(.passing, seed: 9)
        let result = outcome(of: &p) { _, _ in
            var pad = PadInput()
            pad.move = Vec2(-1, 0)
            return pad
        }
        XCTAssertEqual(result?.outcome, .leftArea)
    }

    // MARK: Shooting

    /// Strikes the ball at a point in an unguarded goal, with nobody near enough to touch it.
    private func strike(at y: Double, height: Double) -> (points: Int, outcome: PracticeOutcome)? {
        var p = PracticeTests.practice(.shooting, seed: 4)
        p.match.state.players[p.cast.awayKeeper].onPitch = false
        let from = p.ball
        let target = Vec2(Pitch.halfLength + 0.5, y)
        let dir = (target - from).normalized
        let speed = 24.0
        let elevation = MatchEngine.elevation(distance: from.distance(to: target), speed: speed, height: height)
        p.match.state.players[p.cast.user].pos = from - dir * 3
        p.match.state.owner = nil
        p.match.state.ball.vel = Vec3(dir * (speed * cos(elevation)), speed * sin(elevation))
        return outcome(of: &p)
    }

    func testBallStruckIntoAnEmptyTopCornerScoresTheTopValue() {
        let zones = PracticeEngine.goalZones()
        XCTAssertEqual(zones.count, 4)
        XCTAssertEqual(zones.map(\.points).max(), 100)
        for side in [1.0, -1.0] {
            let top = strike(at: side * 2.8, height: 1.85)
            XCTAssertEqual(top?.points, 100)
            XCTAssertEqual(top?.outcome, .goalTopCorner)
        }
        let low = strike(at: -2.8, height: 0.4)
        XCTAssertEqual(low?.points, 80)
        XCTAssertEqual(low?.outcome, .goalLowCorner)
        let middle = strike(at: 0.3, height: 0.8)
        XCTAssertEqual(middle?.points, 50)
        let wide = strike(at: 7, height: 0.8)
        XCTAssertEqual(wide?.points, 0)
    }

    func testCornerZoneIsMarkedWhenItIsHit() {
        var p = PracticeTests.practice(.shooting, seed: 4)
        XCTAssertEqual(p.targets.filter { $0.kind == .goalZone }.count, 4)
        XCTAssertEqual(p.targets.filter { $0.kind == .area }.count, 1)
        var driver = PracticeBot()
        while !p.isFinished, p.lastOutcome != .goalTopCorner, p.lastOutcome != .goalLowCorner {
            p.step(input: driver.input(for: p))
        }
        guard !p.isFinished else { return }
        XCTAssertEqual(p.targets.filter { $0.isHit }.count, 1)
    }

    // MARK: Free kicks

    func testFreeKickIsADeadBallBehindAWallFromTheRightDistance() {
        var p = PracticeTests.practice(.freeKicks, seed: 12)
        for n in 1...8 {
            XCTAssertEqual(p.attempt, n)
            let s = p.match.state
            XCTAssertEqual(s.phase, .restart)
            XCTAssertEqual(s.restart?.kind, .freeKick)
            XCTAssertEqual(s.restart?.taker, p.cast.user)
            let distance = p.ball.distance(to: Vec2(Pitch.halfLength, 0))
            XCTAssertTrue((17.9...28.1).contains(distance), "\(distance)")
            let wall = s.restart?.wall ?? []
            XCTAssertTrue((3...4).contains(wall.count))
            for i in wall {
                XCTAssertTrue(s.players[i].onPitch)
                XCTAssertEqual(s.players[i].pos.distance(to: p.ball), Pitch.freeKickDistance, accuracy: 1.2)
            }
            let before = wall.map { s.players[$0].pos }
            _ = outcome(of: &p)
            // The wall never moved while the kick was waited for.
            XCTAssertEqual(wall.map { p.match.state.players[$0].pos.distance(to: before[wall.firstIndex(of: $0)!]) }.max() ?? 0, 0, accuracy: 0.3)
            while p.stage == .pause, !p.isFinished { p.step(input: .idle) }
        }
        XCTAssertTrue(p.isFinished)
        XCTAssertEqual(p.score, 0)
    }

    // MARK: Slalom

    private func carry(_ p: inout PracticeEngine, toGate k: Int) {
        let gate = p.targets[k].position
        p.match.state.players[p.cast.user].pos = gate - Vec2(0.4, 0)
        p.match.state.players[p.cast.user].vel = .zero
        p.match.state.ball = Ball(pos: Vec3(gate, Pitch.ballRadius), vel: .zero)
        p.match.state.owner = p.cast.user
        p.step(input: .idle)
    }

    func testSlalomGatesCountInOrder() {
        var p = PracticeTests.practice(.slalom, seed: 5)
        XCTAssertEqual(p.attempts, 0)
        XCTAssertEqual(p.targets.count, 8)
        XCTAssertEqual(p.targets.filter(\.isActive).count, 1)
        XCTAssertTrue(p.targets[0].isActive)
        for k in 0..<3 {
            carry(&p, toGate: k)
            XCTAssertTrue(p.targets[k].isHit)
            XCTAssertTrue(p.targets[k + 1].isActive)
        }
        XCTAssertEqual(p.score, 150)
        // Going back through one already taken is worth nothing.
        carry(&p, toGate: 1)
        XCTAssertEqual(p.score, 150)
    }

    func testSlalomGateTakenOutOfTurnCostsTheOnesSkipped() {
        var p = PracticeTests.practice(.slalom, seed: 5)
        carry(&p, toGate: 0)
        carry(&p, toGate: 3)
        XCTAssertTrue(p.targets[3].isHit)
        XCTAssertTrue(p.targets[1].isMissed && p.targets[2].isMissed)
        XCTAssertFalse(p.targets[1].isHit || p.targets[2].isHit)
        XCTAssertEqual(p.score, 50 + 50 - 2 * PracticeEngine.skippedGatePenalty)
        // The skipped gates cannot be collected afterwards.
        carry(&p, toGate: 1)
        XCTAssertFalse(p.targets[1].isHit)
        XCTAssertEqual(p.score, 40)
        XCTAssertTrue(p.targets[4].isActive)
    }

    func testLosingTheBallInTheSlalomCostsPoints() {
        var p = PracticeTests.practice(.slalom, seed: 5)
        carry(&p, toGate: 0)
        p.match.state.ball.pos = Vec3(p.userPos + Vec2(0, 6), Pitch.ballRadius)
        var penalties = 0
        for _ in 0..<30 {
            for e in p.step(input: .idle) {
                if case .penalty(let points, .ballLost) = e { penalties += points }
            }
        }
        XCTAssertEqual(penalties, PracticeEngine.lostBallPenalty)
        XCTAssertEqual(p.score, 50 - PracticeEngine.lostBallPenalty)
    }

    // MARK: Defending

    func testFoulScoresNothingForTheDuel() {
        var p = PracticeTests.practice(.defending, seed: 6)
        for _ in 0..<20 { p.step(input: .idle) }
        XCTAssertEqual(p.stage, .ready)
        let attacker = p.cast.rivals[0]
        p.match.state.players[p.cast.user].pos = p.match.state.players[attacker].pos + Vec2(-0.6, 0)
        p.match.judgeContact(by: p.cast.user, on: attacker, severity: 0.8, wonBall: true)
        let result = outcome(of: &p)
        XCTAssertEqual(result?.outcome, .foul)
        XCTAssertEqual(p.results, [0])
        XCTAssertEqual(p.score, 0)
        // The drill goes on to the next duel instead of the engine's free kick.
        while p.stage == .pause { p.step(input: .idle) }
        XCTAssertEqual(p.attempt, 2)
        XCTAssertEqual(p.match.state.phase, .play)
        XCTAssertEqual(p.match.state.owner, attacker)
    }

    func testAttackerStartsThirtyFiveMetresOutAndGoesForGoal() {
        var p = PracticeTests.practice(.defending, seed: 6)
        let attacker = p.cast.rivals[0]
        let goal = Vec2(-Pitch.halfLength, 0)
        XCTAssertEqual(p.match.state.players[attacker].pos.distance(to: goal), 35, accuracy: 0.01)
        for _ in 0..<180 { p.step(input: .idle) }
        XCTAssertLessThan(p.match.state.players[attacker].pos.distance(to: goal), 26)
    }

    // MARK: Goalkeeping

    /// A slow shot rolling towards a spot beside the keeper, out of reach unless he moves.
    private func slowShot(_ input: @escaping (PracticeEngine, Int) -> PadInput) -> (result: (points: Int, outcome: PracticeOutcome)?, keeperY: Double) {
        var p = PracticeTests.practice(.goalkeeping, seed: 3)
        let from = Vec2(-Pitch.halfLength + 16, 0)
        let aim = Vec2(-Pitch.halfLength, 2.2)
        p.match.state.players[p.cast.rivals[0]].pos = from + Vec2(3, 0)
        p.match.state.ball = Ball(pos: Vec3(from, Pitch.ballRadius), vel: Vec3((aim - from).normalized * 13, 0))
        p.match.state.owner = nil
        p.match.state.lastTouch = p.cast.rivals[0]
        p.match.state.lastKickWasShot = true
        p.match.state.shotTeam = 1
        p.match.refreshBallPathNow()
        p.stage = .flight
        p.stageTime = 0
        let result = outcome(of: &p, input: input)
        return (result, p.userPos.y)
    }

    func testHumanKeeperReachesAndStopsASlowShot() {
        XCTAssertEqual(PracticeTests.practice(.goalkeeping).match.state.players[1].isKeeper, true)
        let walked = slowShot { p, _ in
            var pad = PadInput()
            if p.userPos.y < 1.9 { pad.move = Vec2(0, 1) }
            return pad
        }
        XCTAssertGreaterThan(walked.keeperY, 0.8, "the keeper answers the stick")
        XCTAssertGreaterThanOrEqual(walked.result?.points ?? 0, 60)
        XCTAssertTrue([.caught, .parried].contains(walked.result?.outcome ?? .timeOut))

        var driver = PracticeBot()
        let saved = slowShot { p, _ in driver.input(for: p) }
        XCTAssertGreaterThanOrEqual(saved.result?.points ?? 0, 60)

        let watched = slowShot { _, _ in .idle }
        XCTAssertEqual(watched.result?.outcome, .goalConceded)
        XCTAssertEqual(watched.result?.points, 0)
    }

    func testDiveButtonThrowsTheKeeperTheWayTheStickPoints() {
        for side in [1.0, -1.0] {
            var p = PracticeTests.practice(.goalkeeping, seed: 3)
            var pad = PadInput()
            pad.move = Vec2(0, side)
            pad.shoot = true
            let start = p.userPos.y
            p.step(input: pad)
            XCTAssertEqual(p.match.state.players[p.cast.user].action, .dive)
            pad.shoot = false
            for _ in 0..<20 { p.step(input: pad) }
            XCTAssertGreaterThan((p.userPos.y - start) * side, 1)
        }
    }

    // MARK: Tutorial

    func testTutorialStepsCompleteInOrderAndOnlyWhenEarned() {
        var p = PracticeTests.practice(.tutorial, seed: 7)
        XCTAssertEqual(p.attempts, PracticeTutorialStep.allCases.count)
        var done: [PracticeTutorialStep] = []
        func note(_ events: [PracticeEvent]) {
            for e in events {
                if case .stepCompleted(let step) = e { done.append(step) }
            }
        }

        // Standing still teaches nothing.
        for _ in 0..<120 { note(p.step(input: .idle)) }
        XCTAssertEqual(p.prompt, PracticePrompt(step: .move, progress: 0))
        XCTAssertTrue(done.isEmpty)

        var driver = PracticeBot()
        while p.attempt == 1 {
            let progress = p.prompt?.progress ?? 0
            note(p.step(input: driver.input(for: p)))
            if p.attempt == 1, p.stage == .ready { XCTAssertGreaterThanOrEqual(p.prompt?.progress ?? 0, progress) }
        }
        XCTAssertEqual(done, [.move])

        // Jogging is not sprinting.
        var jog = PadInput()
        jog.move = Vec2(1, 0)
        for _ in 0..<170 { note(p.step(input: jog)) }
        XCTAssertEqual(p.prompt, PracticePrompt(step: .sprint, progress: 0))
        XCTAssertEqual(done, [.move])
        while p.attempt == 2 { note(p.step(input: driver.input(for: p))) }
        XCTAssertEqual(done, [.move, .sprint])

        // A shot is not the pass that was asked for.
        var wrong = PadInput()
        for tick in 0..<240 {
            wrong.shoot = tick < 15
            note(p.step(input: wrong))
        }
        XCTAssertEqual(p.prompt?.step, .pass)
        XCTAssertEqual(done, [.move, .sprint])

        while !p.isFinished { note(p.step(input: driver.input(for: p))) }
        XCTAssertEqual(done, PracticeTutorialStep.allCases)
        XCTAssertEqual(p.score, 700)
        XCTAssertNil(p.prompt)
    }

    func testTutorialFitsInFiveMinutesEvenWhenEveryStepTimesOut() {
        var p = PracticeTests.practice(.tutorial, seed: 7)
        let ticks = PracticeTests.run(&p, bot: false)
        XCTAssertTrue(p.isFinished)
        XCTAssertEqual(p.score, 0)
        XCTAssertLessThanOrEqual(Double(ticks) * PracticeEngine.dt, 300)
    }

    func testSwitchStepFreesTheControllerAndTheNextDrillPinsItAgain() {
        var p = PracticeTests.practice(.tutorial, seed: 7)
        var driver = PracticeBot()
        while p.prompt?.step != .switchPlayer, !p.isFinished { p.step(input: driver.input(for: p)) }
        XCTAssertNil(p.match.state.setup.controllers[0].lockedPlayerID)
        XCTAssertEqual(p.match.state.controlled, [p.cast.user])
        while !p.isFinished { p.step(input: driver.input(for: p)) }
        XCTAssertEqual(p.match.state.controlled, [p.cast.mates[0]])
    }

    // MARK: The wrapped match

    func testOnlyTheCastOfTheAttemptIsOnThePitch() {
        let expected: [PracticeKind: Int] = [.passing: 2, .slalom: 1, .shooting: 2, .crossing: 3, .defending: 3, .goalkeeping: 2]
        for (kind, count) in expected {
            let p = PracticeTests.practice(kind)
            XCTAssertEqual(p.match.state.players.filter(\.onPitch).count, count, "\(kind)")
            XCTAssertEqual(p.match.state.controlled, [p.cast.user], "\(kind)")
            XCTAssertTrue(p.match.state.players[p.cast.user].onPitch)
        }
    }

    func testMatchClockNeverEndsTheDrill() {
        var p = PracticeTests.practice(.tutorial, seed: 1)
        PracticeTests.run(&p, bot: false)
        XCTAssertEqual(p.match.state.period, .firstHalf)
        XCTAssertEqual(p.match.state.clock, 0)
        XCTAssertNotEqual(p.match.state.phase, .finished)
    }

    func testUsersOwnSquadSuppliesTheHelpers() {
        let team = TestSquads.team(name: "Home", level: 70, seed: 4)
        let me = team.starters[9]
        let p = PracticeEngine(kind: .passing, player: me, team: team, seed: 3, difficulty: .amateur)
        let s = p.match.state
        XCTAssertEqual(s.players[p.cast.user].playerID, me.id)
        XCTAssertEqual(s.players[p.cast.user].naturalPosition, me.position)
        XCTAssertEqual(s.players[p.cast.user].attributes, me.attributes)
        let ids = Set(team.starters.map(\.id) + team.bench.map(\.id))
        for i in [p.cast.homeKeeper] + p.cast.mates {
            XCTAssertTrue(ids.contains(s.players[i].playerID))
            XCTAssertNotEqual(s.players[i].playerID, me.id)
        }
        XCTAssertEqual(s.teams[0].name, "Home")
    }

    func testNormalMatchesNeverSeeThePracticeHooks() {
        var engine = MatchEngine(setup: TestSquads.match(seed: 5))
        XCTAssertNil(engine.practice)
        for _ in 0..<600 { engine.step() }
        XCTAssertNil(engine.practice)
        XCTAssertFalse(engine.isPuppet(3))
    }
}
