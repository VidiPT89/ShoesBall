import XCTest
@testable import ShoesBallCore

/// Builds small situations by hand and checks the referee's decision.
final class RulesTests: XCTestCase {
    /// A match frozen in open play in the first half: home attacks towards +x.
    private func openPlay(offside: Bool = true, seed: UInt64 = 3) -> MatchEngine {
        var setup = TestSquads.match(seed: seed)
        setup.rules.offside = offside
        var engine = MatchEngine(setup: setup)
        engine.state.phase = .play
        engine.state.restart = nil
        engine.state.pendingRestart = nil
        engine.state.firstTouchAfterRestart = false
        engine.state.lastRestartKind = nil
        engine.events.removeAll()
        XCTAssertEqual(engine.direction(0), 1)
        return engine
    }

    /// Puts every away outfielder on a line across the pitch at `x`, with the keeper on his line.
    private func setDefensiveLine(_ engine: inout MatchEngine, x: Double) {
        let away = engine.onPitch(1)
        for (n, i) in away.enumerated() {
            if engine.state.players[i].isKeeper {
                engine.state.players[i].pos = Vec2(51, 0)
            } else {
                engine.state.players[i].pos = Vec2(x, Double(n) * 5 - 25)
            }
        }
    }

    private func place(_ engine: inout MatchEngine, ballAt ball: Vec2, kicker: Int, at kickerPos: Vec2? = nil) {
        engine.state.ball = Ball(pos: Vec3(ball.x, ball.y, Pitch.ballRadius), vel: .zero)
        engine.state.players[kicker].pos = kickerPos ?? Vec2(ball.x - 0.4, ball.y)
        engine.state.owner = kicker
        engine.state.lastTouch = kicker
        engine.state.possessionTeam = engine.state.players[kicker].team
    }

    private func homeOutfield(_ engine: MatchEngine) -> [Int] {
        engine.onPitch(0).filter { !engine.state.players[$0].isKeeper }
    }

    // MARK: Offside

    func testAttackerBeyondTheSecondLastDefenderIsOffsideWhenHeReceives() {
        var engine = openPlay()
        let home = homeOutfield(engine)
        let passer = home[5], runner = home[9]
        for i in home { engine.state.players[i].pos = Vec2(-10, Double(i % 8) * 4 - 14) }
        setDefensiveLine(&engine, x: 20)
        place(&engine, ballAt: Vec2(0, 0), kicker: passer)
        engine.state.players[runner].pos = Vec2(30, 6)

        engine.snapshotOffside(kicker: passer)
        XCTAssertEqual(engine.state.offsideWatch?.players, [runner])
        XCTAssertEqual(engine.state.offsideWatch?.lineX ?? 0, 20, accuracy: 0.001)

        engine.touched(by: runner, controlled: true)
        XCTAssertEqual(engine.state.phase, .dead)
        XCTAssertEqual(engine.state.pendingRestart?.kind, .indirectFreeKick)
        XCTAssertEqual(engine.state.pendingRestart?.team, 1)
        XCTAssertEqual(engine.state.teams[0].stats.offsides, 1)
        XCTAssertTrue(engine.events.contains { if case .offside(let p, _) = $0 { return p == runner } else { return false } })
        // The free kick is taken from where he was standing.
        XCTAssertEqual(engine.state.pendingRestart?.spot.x ?? 0, 30, accuracy: 1.1)
    }

    func testLevelWithTheSecondLastDefenderIsOnside() {
        var engine = openPlay()
        let home = homeOutfield(engine)
        for i in home { engine.state.players[i].pos = Vec2(-10, Double(i % 8) * 4 - 14) }
        setDefensiveLine(&engine, x: 20)
        place(&engine, ballAt: Vec2(0, 0), kicker: home[5])
        engine.state.players[home[9]].pos = Vec2(20, 6)
        engine.snapshotOffside(kicker: home[5])
        XCTAssertNil(engine.state.offsideWatch)
    }

    func testNobodyIsOffsideInTheirOwnHalf() {
        var engine = openPlay()
        let home = homeOutfield(engine)
        for i in home { engine.state.players[i].pos = Vec2(-30, Double(i % 8) * 4 - 14) }
        // The whole away side has pushed up beyond the halfway line.
        setDefensiveLine(&engine, x: -20)
        for i in engine.onPitch(1) where engine.state.players[i].isKeeper { engine.state.players[i].pos = Vec2(-15, 0) }
        place(&engine, ballAt: Vec2(-35, 0), kicker: home[5])
        engine.state.players[home[9]].pos = Vec2(-2, 0)
        engine.snapshotOffside(kicker: home[5])
        XCTAssertNil(engine.state.offsideWatch)
        engine.state.players[home[9]].pos = Vec2(2, 0)
        engine.snapshotOffside(kicker: home[5])
        XCTAssertEqual(engine.state.offsideWatch?.players, [home[9]])
    }

    func testPlayerBehindTheBallIsOnside() {
        var engine = openPlay()
        let home = homeOutfield(engine)
        for i in home { engine.state.players[i].pos = Vec2(-10, Double(i % 8) * 4 - 14) }
        setDefensiveLine(&engine, x: 20)
        // The ball has been carried past the last line; the square pass goes backwards.
        place(&engine, ballAt: Vec2(44, 8), kicker: home[5])
        engine.state.players[home[9]].pos = Vec2(43, 0)
        engine.snapshotOffside(kicker: home[5])
        XCTAssertNil(engine.state.offsideWatch)
    }

    func testOffsidePositionAloneIsNotAnOffence() {
        var engine = openPlay()
        let home = homeOutfield(engine)
        for i in home { engine.state.players[i].pos = Vec2(-10, Double(i % 8) * 4 - 14) }
        setDefensiveLine(&engine, x: 20)
        place(&engine, ballAt: Vec2(0, 0), kicker: home[5])
        engine.state.players[home[9]].pos = Vec2(30, 6)
        engine.state.players[home[8]].pos = Vec2(15, -6)
        engine.snapshotOffside(kicker: home[5])
        XCTAssertEqual(engine.state.offsideWatch?.players, [home[9]])
        // A team-mate who was onside collects the pass: play goes on and the flag stays down.
        engine.touched(by: home[8], controlled: true)
        XCTAssertEqual(engine.state.phase, .play)
        XCTAssertNil(engine.state.offsideWatch)
        XCTAssertEqual(engine.state.teams[0].stats.offsides, 0)
    }

    func testDefenderTouchingTheBallResetsOffside() {
        var engine = openPlay()
        let home = homeOutfield(engine)
        for i in home { engine.state.players[i].pos = Vec2(-10, Double(i % 8) * 4 - 14) }
        setDefensiveLine(&engine, x: 20)
        place(&engine, ballAt: Vec2(0, 0), kicker: home[5])
        engine.state.players[home[9]].pos = Vec2(30, 6)
        engine.snapshotOffside(kicker: home[5])
        let defender = engine.onPitch(1).first { !engine.state.players[$0].isKeeper }!
        engine.touched(by: defender, controlled: false)
        XCTAssertNil(engine.state.offsideWatch)
        engine.touched(by: home[9], controlled: true)
        XCTAssertEqual(engine.state.phase, .play)
        XCTAssertEqual(engine.state.teams[0].stats.offsides, 0)
    }

    private func strikeFromRestart(_ kind: RestartKind?, offsideRule: Bool = true) -> MatchEngine {
        var engine = openPlay(offside: offsideRule)
        let home = homeOutfield(engine)
        for i in home { engine.state.players[i].pos = Vec2(-10, Double(i % 8) * 4 - 14) }
        setDefensiveLine(&engine, x: 20)
        place(&engine, ballAt: Vec2(0, 0), kicker: home[5])
        engine.state.players[home[9]].pos = Vec2(30, 6)
        if let kind {
            engine.state.firstTouchAfterRestart = true
            engine.state.lastRestartKind = kind
        }
        engine.state.players[home[5]].intent = KickIntent(kind: .pass, direction: Vec2(1, 0.2).normalized, power: 0.6, targetIndex: home[9])
        engine.strike(home[5])
        return engine
    }

    func testNoOffsideDirectlyFromThrowInGoalKickOrCorner() {
        for kind in [RestartKind.throwIn, .goalKick, .corner] {
            XCTAssertNil(strikeFromRestart(kind).state.offsideWatch, "\(kind)")
        }
    }

    func testOffsideAppliesFromFreeKicksAndOpenPlay() {
        XCTAssertNotNil(strikeFromRestart(.freeKick).state.offsideWatch)
        XCTAssertNotNil(strikeFromRestart(nil).state.offsideWatch)
    }

    func testOffsideCanBeSwitchedOff() {
        XCTAssertNil(strikeFromRestart(nil, offsideRule: false).state.offsideWatch)
    }

    // MARK: Advantage

    private func foul(_ engine: MatchEngine, severity: Double = 0.5) -> FoulRecord {
        let by = engine.onPitch(1).first { !engine.state.players[$0].isKeeper }!
        let on = homeOutfield(engine)[4]
        return FoulRecord(by: by, on: on, spot: Vec2(5, 5), severity: severity, penalty: false, deniedGoal: false)
    }

    func testAdvantageIsPlayedOutWhenTheFouledTeamKeepsTheBall() {
        var engine = openPlay()
        let record = foul(engine)
        place(&engine, ballAt: Vec2(8, 5), kicker: homeOutfield(engine)[6])
        engine.state.advantage = Advantage(team: 0, spot: record.spot, remaining: 0.5, foul: record)
        engine.updateAdvantage(0.6)
        XCTAssertNil(engine.state.advantage)
        XCTAssertEqual(engine.state.phase, .play)
        XCTAssertTrue(engine.events.contains(.advantageOver))
    }

    func testPlayComesBackForTheFreeKickWhenAdvantageIsLost() {
        var engine = openPlay()
        let record = foul(engine)
        let thief = engine.onPitch(1).first { !engine.state.players[$0].isKeeper }!
        place(&engine, ballAt: Vec2(8, 5), kicker: thief)
        engine.state.advantage = Advantage(team: 0, spot: record.spot, remaining: 2.5, foul: record)
        engine.updateAdvantage(1.0 / 60)
        XCTAssertEqual(engine.state.phase, .dead)
        XCTAssertEqual(engine.state.pendingRestart?.kind, .freeKick)
        XCTAssertEqual(engine.state.pendingRestart?.team, 0)
        XCTAssertEqual(engine.state.pendingRestart?.spot, record.spot)
    }

    func testCardFromAFoulPlayedOnIsStillShownAtTheNextStoppage() {
        var engine = openPlay()
        let record = foul(engine)
        engine.state.pendingCards = [PendingCard(player: record.by, red: false)]
        engine.state.advantage = Advantage(team: 0, spot: record.spot, remaining: 0.1, foul: record)
        place(&engine, ballAt: Vec2(8, 5), kicker: homeOutfield(engine)[6])
        engine.updateAdvantage(0.2)
        XCTAssertEqual(engine.state.pendingCards.count, 1, "the card waits for the ball to go dead")
        engine.showPendingCards()
        XCTAssertEqual(engine.state.players[record.by].yellowCards, 1)
    }

    // MARK: Cards

    func testSecondYellowSendsThePlayerOff() {
        var engine = openPlay()
        let i = homeOutfield(engine)[3]
        engine.state.pendingCards = [PendingCard(player: i, red: false)]
        engine.showPendingCards()
        XCTAssertTrue(engine.state.players[i].onPitch)
        XCTAssertEqual(engine.state.players[i].yellowCards, 1)
        XCTAssertTrue(engine.events.contains(.card(player: i, kind: .yellow)))

        engine.state.pendingCards = [PendingCard(player: i, red: false)]
        engine.showPendingCards()
        XCTAssertFalse(engine.state.players[i].onPitch)
        XCTAssertTrue(engine.state.players[i].sentOff)
        XCTAssertTrue(engine.events.contains(.card(player: i, kind: .secondYellow)))
        XCTAssertEqual(engine.state.teams[0].stats.redCards, 1)
        XCTAssertEqual(engine.state.teams[0].stats.yellowCards, 2)
        XCTAssertEqual(engine.onPitch(0).count, 10)
    }

    func testStraightRedAndASentOffPlayerCannotBeReplaced() {
        var engine = openPlay()
        let i = homeOutfield(engine)[3]
        engine.state.pendingCards = [PendingCard(player: i, red: true)]
        engine.showPendingCards()
        XCTAssertTrue(engine.state.players[i].sentOff)
        XCTAssertTrue(engine.events.contains(.card(player: i, kind: .red)))
        let bench = engine.availableBench(team: 0)
        XCTAssertFalse(engine.requestSubstitution(team: 0, off: i, on: bench[0]))
        XCTAssertEqual(engine.onPitch(0).count, 10)
    }

    func testWhenTheKeeperIsSentOffSomebodyGoesInGoal() {
        var engine = openPlay()
        let keeper = engine.keeper(0)!
        engine.state.pendingCards = [PendingCard(player: keeper, red: true)]
        engine.showPendingCards()
        XCTAssertNotNil(engine.keeper(0))
        XCTAssertNotEqual(engine.keeper(0), keeper)
        XCTAssertEqual(engine.onPitch(0).count, 10)
    }

    // MARK: Substitutions

    func testSubstitutionsAreLimitedInNumberAndInWindows() {
        var setup = TestSquads.match(seed: 4)
        setup.rules.substitutions = 5
        setup.rules.substitutionWindows = 3
        var engine = MatchEngine(setup: setup)
        XCTAssertEqual(engine.state.phase, .restart)
        var field = engine.onPitch(0).filter { !engine.state.players[$0].isKeeper }
        var bench = engine.availableBench(team: 0).filter { engine.state.players[$0].naturalPosition != .gk }

        // Three stoppages, one change in each: the windows are gone with two changes still unused.
        for _ in 0..<3 {
            XCTAssertTrue(engine.canSubstitute(team: 0))
            XCTAssertTrue(engine.requestSubstitution(team: 0, off: field.removeFirst(), on: bench.removeFirst()))
        }
        XCTAssertEqual(engine.state.teams[0].substitutionsMade, 3)
        XCTAssertEqual(engine.state.teams[0].windowsUsed, 3)
        XCTAssertFalse(engine.canSubstitute(team: 0))
        XCTAssertFalse(engine.requestSubstitution(team: 0, off: field[0], on: bench[0]))

        // Half-time does not count as a window.
        engine.state.phase = .halfTime
        XCTAssertTrue(engine.canSubstitute(team: 0))
        XCTAssertTrue(engine.requestSubstitution(team: 0, off: field.removeFirst(), on: bench.removeFirst()))
        XCTAssertTrue(engine.requestSubstitution(team: 0, off: field.removeFirst(), on: bench.removeFirst()))
        XCTAssertEqual(engine.state.teams[0].substitutionsMade, 5)
        XCTAssertFalse(engine.canSubstitute(team: 0))
        XCTAssertEqual(engine.onPitch(0).count, 11)
    }

    func testReplacedPlayerCannotComeBack() {
        var engine = MatchEngine(setup: TestSquads.match(seed: 4))
        let off = engine.onPitch(0).first { !engine.state.players[$0].isKeeper }!
        let on = engine.availableBench(team: 0).first { engine.state.players[$0].naturalPosition != .gk }!
        let slot = engine.state.players[off].slot
        XCTAssertTrue(engine.requestSubstitution(team: 0, off: off, on: on))
        XCTAssertEqual(engine.state.players[on].slot, slot)
        XCTAssertTrue(engine.state.players[on].onPitch)
        XCTAssertFalse(engine.state.players[off].onPitch)
        XCTAssertFalse(engine.availableBench(team: 0).contains(off))
        let other = engine.onPitch(0).first { !engine.state.players[$0].isKeeper && $0 != on }!
        XCTAssertFalse(engine.requestSubstitution(team: 0, off: other, on: off))
    }

    func testSubstitutionRequestedInPlayWaitsForTheBallToGoDead() {
        var engine = openPlay()
        let off = homeOutfield(engine)[2]
        let on = engine.availableBench(team: 0).first { engine.state.players[$0].naturalPosition != .gk }!
        XCTAssertTrue(engine.requestSubstitution(team: 0, off: off, on: on))
        XCTAssertTrue(engine.state.players[off].onPitch, "nobody walks on while the ball is in play")
        XCTAssertEqual(engine.state.pendingSubstitutions.count, 1)
        engine.runPendingSubstitutions()
        XCTAssertFalse(engine.state.players[off].onPitch)
        XCTAssertTrue(engine.state.players[on].onPitch)
    }

    // MARK: Ball out of play

    func testBallOverTheTouchlineIsAThrowInAgainstWhoeverTouchedItLast() {
        var engine = openPlay()
        let last = homeOutfield(engine)[2]
        engine.state.lastTouch = last
        engine.state.ball = Ball(pos: Vec3(10, Pitch.halfWidth + 0.5, Pitch.ballRadius), vel: Vec3(0, 3, 0))
        engine.checkBallOut()
        XCTAssertEqual(engine.state.pendingRestart?.kind, .throwIn)
        XCTAssertEqual(engine.state.pendingRestart?.team, 1)
    }

    func testBallOverTheGoalLineIsACornerOrAGoalKick() {
        var engine = openPlay()
        let defender = engine.onPitch(1).first { !engine.state.players[$0].isKeeper }!
        // Home attacks +x, so the away side defends that end.
        engine.state.lastTouch = defender
        engine.state.ball = Ball(pos: Vec3(Pitch.halfLength + 0.5, 15, Pitch.ballRadius), vel: Vec3(3, 0, 0))
        engine.checkBallOut()
        XCTAssertEqual(engine.state.pendingRestart?.kind, .corner)
        XCTAssertEqual(engine.state.pendingRestart?.team, 0)
        XCTAssertEqual(engine.state.teams[0].stats.corners, 1)

        var second = openPlay()
        second.state.lastTouch = homeOutfield(second)[8]
        second.state.ball = Ball(pos: Vec3(Pitch.halfLength + 0.5, 15, Pitch.ballRadius), vel: Vec3(3, 0, 0))
        second.checkBallOut()
        XCTAssertEqual(second.state.pendingRestart?.kind, .goalKick)
        XCTAssertEqual(second.state.pendingRestart?.team, 1)
    }

    func testBallInTheNetIsAGoalForTheAttackingSide() {
        var engine = openPlay()
        let striker = homeOutfield(engine)[9]
        engine.state.lastTouch = striker
        engine.state.ball = Ball(pos: Vec3(Pitch.halfLength + 0.8, 1, 0.5), vel: Vec3(10, 0, 0))
        engine.checkBallOut()
        XCTAssertEqual(engine.state.score(0), 1)
        XCTAssertEqual(engine.state.score(1), 0)
        XCTAssertEqual(engine.state.phase, .goal)
        XCTAssertEqual(engine.state.goals.last?.scorerID, engine.state.players[striker].playerID)
        XCTAssertFalse(engine.state.goals.last?.ownGoal ?? true)
    }

    func testDefenderPuttingItInHisOwnNetIsAnOwnGoal() {
        var engine = openPlay()
        let defender = engine.onPitch(1).first { !engine.state.players[$0].isKeeper }!
        engine.state.lastTouch = defender
        engine.state.ball = Ball(pos: Vec3(Pitch.halfLength + 0.8, 1, 0.5), vel: Vec3(10, 0, 0))
        engine.checkBallOut()
        XCTAssertEqual(engine.state.score(0), 1)
        XCTAssertTrue(engine.state.goals.last?.ownGoal ?? false)
    }
}
