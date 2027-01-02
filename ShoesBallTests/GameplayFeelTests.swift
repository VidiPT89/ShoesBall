import XCTest
@testable import ShoesBallCore

/// How the match feels in the hands: things a player notices within a minute if they go wrong.
final class GameplayFeelTests: XCTestCase {
    private func humanMatch(seed: UInt64) -> MatchEngine {
        var setup = TestSquads.match(seed: seed, halfMinutes: 3)
        setup.controllers = [ControllerSetup(team: 0)]
        return MatchEngine(setup: setup)
    }

    private func keeperIsHolding(_ m: MatchEngine, team: Int) -> Int? {
        guard let o = m.state.owner, m.state.players[o].team == team, m.state.players[o].slot == 0, m.state.players[o].action == .hold else { return nil }
        return o
    }

    func testTheUsersKeeperThrowsItOutWhenAButtonIsPressedAndIsGivenRoom() {
        var holds = 0
        for seed: UInt64 in [21, 22, 23, 24] {
            var m = humanMatch(seed: seed)
            var heldFor = 0
            var pressedAt: Int?
            var ticks = 0
            while m.state.phase != .finished, ticks < 60 * 60 * 10 {
                var pad = PadInput()
                if let k = keeperIsHolding(m, team: 0) {
                    heldFor += 1
                    XCTAssertEqual(m.state.controlled[0], k, "the keeper with the ball is the player in the user's hands")
                    // From the tick after the catch the ball is in his hands and stays there.
                    if heldFor > 2 {
                        XCTAssertEqual(m.state.ball.pos.xy.distance(to: m.state.players[k].pos), 0.3, accuracy: 0.05, "the ball stays in his hands")
                    }
                    if heldFor == 60 {
                        for q in m.state.players where q.onPitch && q.team == 1 {
                            XCTAssertGreaterThan(q.pos.distance(to: m.state.players[k].pos), MatchEngine.keeperRoomRadius - 0.5, "an opponent is crowding the keeper")
                        }
                    }
                    if heldFor > 60, heldFor < 66 { pad.pass = true }
                    if heldFor == 66 { pressedAt = ticks }
                } else {
                    if let pressed = pressedAt {
                        XCTAssertLessThan(ticks - pressed, 4, "the ball left his hands as the button was let go")
                        holds += 1
                        pressedAt = nil
                    }
                    heldFor = 0
                }
                if m.state.phase == .halfTime { m.resume() }
                m.step(inputs: [pad])
                ticks += 1
            }
        }
        XCTAssertGreaterThan(holds, 2, "the keeper caught the ball too rarely for this to test anything")
    }

    func testStandingOverTheBallDoesNotKeepItForEver() {
        // The longest the user's own player is left alone with the ball while the controls are untouched.
        var longest = 0
        for seed: UInt64 in [21, 22] {
            var m = humanMatch(seed: seed)
            var ticks = 0, spell = 0
            while m.state.phase != .finished, ticks < 60 * 60 * 10 {
                if m.state.phase == .halfTime { m.resume() }
                m.step(inputs: [PadInput()])
                ticks += 1
                if m.state.phase == .play, let o = m.state.owner, o == m.state.controlled[0], m.state.players[o].slot != 0 {
                    spell += 1
                    longest = max(longest, spell)
                } else {
                    spell = 0
                }
            }
        }
        XCTAssertLessThan(Double(longest) / 60, 25, "a player who just stands on the ball kept it for \(longest / 60) s")
    }

    func testAButtonStillHeldFromBeforeTheSaveDoesNotThrowTheBallStraightOut() {
        var caught = 0
        for seed: UInt64 in [21, 22, 23, 24] {
            var m = humanMatch(seed: seed)
            var ticks = 0, heldFor = 0
            while m.state.phase != .finished, ticks < 60 * 60 * 10 {
                var pad = PadInput()
                // Pressing the whole time without the ball, and letting go half a second after the keeper has it.
                let holding = keeperIsHolding(m, team: 0) != nil
                heldFor = holding ? heldFor + 1 : 0
                let teamHasIt = m.state.owner.map { m.state.players[$0].team == 0 } ?? false
                pad.pass = !teamHasIt || (holding && heldFor < 30)
                if heldFor == 60 {
                    caught += 1
                }
                if holding, heldFor > 31, heldFor < 90 {
                    XCTAssertNotNil(keeperIsHolding(m, team: 0))
                }
                if m.state.phase == .halfTime { m.resume() }
                m.step(inputs: [pad])
                ticks += 1
                if heldFor >= 31, heldFor < 60 {
                    XCTAssertNotNil(keeperIsHolding(m, team: 0), "the ball left his hands when a button from before the save was let go")
                }
            }
        }
        XCTAssertGreaterThan(caught, 1)
    }

    /// A passer at the centre spot, a team-mate fourteen metres up the pitch, one opponent placed by the test
    /// and everybody else sent to the corners. Returns who touched the ball next, and how far it had gone.
    private func passPastAnOpponent(offLine: Double, along: Double, opponentSwinging: Bool = false) -> (touchedByOpponent: Bool, controlledByOpponent: Bool, travelled: Double, swungEarly: Bool) {
        var setup = TestSquads.match(seed: 9, halfMinutes: 3, difficulty: .professional)
        setup.controllers = [ControllerSetup(team: 0)]
        var m = MatchEngine(setup: setup)
        var guardTicks = 0
        while m.state.phase != .play, guardTicks < 600 { m.step(inputs: [PadInput()]); guardTicks += 1 }
        let d = m.direction(0)
        let mine = m.state.players.indices.filter { m.state.players[$0].onPitch && m.state.players[$0].team == 0 && m.state.players[$0].slot != 0 }
        let theirs = m.state.players.indices.filter { m.state.players[$0].onPitch && m.state.players[$0].team == 1 && m.state.players[$0].slot != 0 }
        let passer = mine[0], mate = mine[1], opponent = theirs[0]
        for (n, i) in (mine.dropFirst(2) + theirs.dropFirst()).enumerated() {
            m.state.players[i].pos = Vec2(-40 * d, n % 2 == 0 ? 30 : -30)
            m.state.players[i].vel = .zero
        }
        for i in [passer, mate, opponent] { m.state.players[i].vel = .zero; m.state.players[i].action = .none; m.state.players[i].touchCooldown = 0 }
        m.state.players[passer].pos = .zero
        m.state.players[passer].facing = d > 0 ? 0 : .pi
        m.state.players[mate].pos = Vec2(14 * d, 0)
        m.state.players[opponent].pos = Vec2(along * d, offLine)
        // He stands his ground: the test is about the ball going past him, not about a tackle.
        m.state.players[opponent].reactionTimer = 5
        m.state.ball.pos = Vec3(0.4 * d, 0, Pitch.ballRadius)
        m.state.ball.vel = .zero
        m.state.owner = passer
        m.state.passAge = nil
        m.state.lastTouch = passer
        m.state.possessionTeam = 0
        m.state.controlled[0] = passer
        m.requestKick(passer, KickIntent(kind: .pass, direction: Vec2(d, 0), power: 0.4, targetIndex: mate))

        var touchedByOpponent = false, controlled = false
        var asked = false, swungEarly = false
        for _ in 0..<120 {
            m.step(inputs: [PadInput()])
            if opponentSwinging, !asked, m.state.passAge != nil {
                // The instant the pass leaves, he asks for a kick of his own and waits for it to come within reach.
                asked = true
                m.requestKick(opponent, KickIntent(kind: .pass, direction: Vec2(-d, 0), power: 0.4, targetIndex: nil))
            }
            if m.state.players[opponent].action == .kick, (m.state.passAge ?? 1) < 0.1 { swungEarly = true }
            if let last = m.state.lastTouch, m.state.players[last].team == 1 { touchedByOpponent = true }
            if let o = m.state.owner, m.state.players[o].team == 1 { controlled = true }
            if touchedByOpponent || m.state.owner == mate { break }
        }
        return (touchedByOpponent, controlled, abs(m.ballXY.x), swungEarly)
    }

    func testAPassGoesPastTheOpponentStandingBesideThePasser() {
        // Half a metre off the line and a metre up it: close enough to have taken it off the passer's toe before.
        let beside = passPastAnOpponent(offLine: 0.55, along: 1.2)
        XCTAssertFalse(beside.touchedByOpponent, "the man beside the passer took a pass he had no time to move for")
        XCTAssertGreaterThan(beside.travelled, 3)
    }

    func testAnOpponentAlreadySwingingCannotHitAFreshPassFirstTime() {
        let swinging = passPastAnOpponent(offLine: 0.55, along: 1.2, opponentSwinging: true)
        XCTAssertFalse(swinging.touchedByOpponent, "the man beside the passer hit first time a pass he had no time to move for")
        XCTAssertFalse(swinging.swungEarly, "he swung at a pass before he could have seen it leave")
    }

    func testAPassStruckStraightAtAnOpponentIsBlockedButNotBroughtUnderControl() {
        let inTheWay = passPastAnOpponent(offLine: 0.05, along: 1.6)
        XCTAssertTrue(inTheWay.touchedByOpponent, "the ball went through a man standing in its way")
        XCTAssertFalse(inTheWay.controlledByOpponent, "he killed dead a pass hit at him from a stride away")
    }

    func testAnOpponentFurtherUpTheLineStillCutsThePassOut() {
        // Nine metres on he has had time to see it coming.
        let waiting = passPastAnOpponent(offLine: 0.3, along: 9)
        XCTAssertTrue(waiting.touchedByOpponent, "a pass hit straight at a waiting opponent got through")
    }

    func testTheUsersButtonsAreAnsweredAtOnce() {
        // Tap pass a second and a half after getting the ball, over and over, jogging and sprinting.
        var answered = 0, ignored = 0, slow = 0
        for seed: UInt64 in [41, 42] {
            for sprinting in [false, true] {
                var m = humanMatch(seed: seed)
                var ticks = 0, ownedFor = 0
                var pressAt: Int?, releaseAt: Int?
                while m.state.phase != .finished, ticks < 60 * 60 * 10 {
                    var pad = PadInput()
                    let me = m.state.controlled[0]
                    if me >= 0, m.state.phase == .play {
                        let p = m.state.players[me]
                        let goal = Vec2(Pitch.halfLength * m.direction(0), 0)
                        if m.state.owner == me {
                            ownedFor += 1
                            pad.move = (goal - p.pos).normalized
                            pad.sprint = sprinting
                            if pressAt == nil, releaseAt == nil, ownedFor > 90 { pressAt = ticks }
                            if let pressed = pressAt, releaseAt == nil {
                                if ticks - pressed < 4 { pad.pass = true } else { releaseAt = ticks }
                            }
                        } else {
                            // The ball was won off him while the button was down: that press is not counted.
                            if releaseAt == nil { pressAt = nil }
                            ownedFor = 0
                            if m.state.owner == nil { pad.move = (m.ballXY - p.pos).normalized }
                        }
                    }
                    if m.state.phase == .halfTime { m.resume() }
                    let events = m.step(inputs: [pad])
                    ticks += 1
                    for event in events {
                        if case .kick(let player, _, _) = event, let released = releaseAt, m.state.players[player].team == 0 {
                            answered += 1
                            if ticks - released > 12 { slow += 1 }
                            pressAt = nil
                            releaseAt = nil
                        }
                    }
                    if let released = releaseAt, ticks - released > 60 {
                        ignored += 1
                        pressAt = nil
                        releaseAt = nil
                    }
                }
            }
        }
        XCTAssertGreaterThan(answered, 60)
        XCTAssertLessThan(Double(ignored) / Double(answered + ignored), 0.08, "\(ignored) presses of \(answered + ignored) did nothing")
        XCTAssertLessThan(Double(slow) / Double(answered), 0.05, "\(slow) passes of \(answered) left the foot late")
    }

    func testAPassAskedForUnderADroppingBallIsPlayedWhenItComesDown() {
        for height in [1.5, 1.7, 1.9] {
            var setup = TestSquads.match(seed: 9, halfMinutes: 3, difficulty: .professional)
            setup.controllers = [ControllerSetup(team: 0)]
            var m = MatchEngine(setup: setup)
            var guardTicks = 0
            while m.state.phase != .play, guardTicks < 600 { m.step(inputs: [PadInput()]); guardTicks += 1 }
            let d = m.direction(0)
            let mine = m.state.players.indices.filter { m.state.players[$0].onPitch && m.state.players[$0].team == 0 && m.state.players[$0].slot != 0 }
            let me = mine[0], mate = mine[1]
            for i in m.state.players.indices where m.state.players[i].onPitch && i != me && i != mate && m.state.players[i].slot != 0 {
                m.state.players[i].pos = Vec2(-40 * d, m.state.players[i].team == 0 ? 30 : -30)
            }
            m.state.players[me].pos = .zero
            m.state.players[me].vel = .zero
            m.state.players[me].action = .none
            m.state.players[me].touchCooldown = 0.3
            m.state.players[mate].pos = Vec2(12 * d, 0)
            m.state.ball.pos = Vec3(0.2 * d, 0, height)
            m.state.ball.vel = Vec3(0, 0, -1)
            m.state.owner = me
            m.state.lastTouch = me
            m.state.passAge = nil
            m.state.possessionTeam = 0
            m.state.controlled[0] = me
            m.requestKick(me, KickIntent(kind: .pass, direction: Vec2(d, 0), power: 0.4, targetIndex: mate))
            var kicked = false, jumped = false
            for _ in 0..<90 {
                for event in m.step(inputs: [PadInput()]) {
                    if case .kick(let player, _, _) = event, player == me { kicked = true }
                }
                if m.state.players[me].action == .jump { jumped = true }
                if kicked { break }
            }
            XCTAssertTrue(kicked, "a pass asked for under a ball dropping from \(height) m was never played")
            XCTAssertFalse(jumped, "he jumped at a ball he had been asked to pass")
        }
    }

    func testATeamMateGoesInForTheBallWhileTheUserIsClose() {
        // The user follows the ball about without ever pressing a button: the tackles have to come from the
        // team-mate who closes down beside him.
        var helped = 0
        for seed: UInt64 in [61, 62] {
            var m = humanMatch(seed: seed)
            var ticks = 0
            while m.state.phase != .finished, ticks < 60 * 60 * 10 {
                var pad = PadInput()
                let me = m.state.controlled[0]
                var close = false
                if me >= 0, m.state.phase == .play, let o = m.state.owner, m.state.players[o].team == 1 {
                    let away = m.ballXY - m.state.players[me].pos
                    close = away.length < 11
                    // Hanging a few yards off, so that he never wins it himself.
                    if away.length > 6 { pad.move = away.normalized }
                }
                if m.state.phase == .halfTime { m.resume() }
                for event in m.step(inputs: [pad]) {
                    if case .tackle(let player, _, _) = event, close, m.state.players[player].team == 0, player != me { helped += 1 }
                }
                ticks += 1
            }
        }
        XCTAssertGreaterThan(helped, 8, "only \(helped) tackles came from team-mates while the user stood close by")
    }

    func testALooseBallBringsTheSelectionToTheManNearestIt() {
        var m = humanMatch(seed: 31)
        var guardTicks = 0
        while m.state.phase != .play, guardTicks < 600 { m.step(inputs: [PadInput()]); guardTicks += 1 }
        let d = m.direction(0)
        let mine = m.state.players.indices.filter { m.state.players[$0].onPitch && m.state.players[$0].team == 0 && m.state.players[$0].slot != 0 }
        let far = mine[0], near = mine[1]
        for i in m.state.players.indices where m.state.players[i].onPitch && m.state.players[i].slot != 0 {
            m.state.players[i].pos = Vec2(-35 * d, m.state.players[i].team == 0 ? 28 : -28)
            m.state.players[i].vel = .zero
        }
        m.state.players[far].pos = Vec2(-20 * d, 20)
        m.state.players[near].pos = Vec2(10 * d, -3)
        m.state.ball.pos = Vec3(12 * d, -4, Pitch.ballRadius)
        m.state.ball.vel = .zero
        m.state.owner = nil
        m.state.receiver = nil
        m.state.controlled[0] = far
        for _ in 0..<25 { m.step(inputs: [PadInput()]) }
        XCTAssertEqual(m.state.controlled[0], near, "the user was left on a man twenty-five metres from a ball nobody had")
    }

    func testAShotHeldOnTheRunNearlyAlwaysLeavesTheFoot() {
        // Hold shoot for half a second at full tilt, over and over, with defenders closing in. Some are tackled
        // before they let go; of the rest, few may come to nothing.
        var answered = 0, ignored = 0, lost = 0
        for seed: UInt64 in [51, 52, 53] {
            var setup = TestSquads.match(seed: seed, halfMinutes: 4, difficulty: .amateur)
            setup.controllers = [ControllerSetup(team: 0)]
            var m = MatchEngine(setup: setup)
            var ticks = 0, ownedFor = 0, watch = -1
            var pressAt: Int?, releaseAt: Int?
            var mineAtRelease = false
            while m.state.phase != .finished, ticks < 60 * 60 * 9 {
                var pad = PadInput()
                let me = m.state.controlled[0]
                if me >= 0, m.state.phase == .play {
                    let p = m.state.players[me]
                    let goal = Vec2(Pitch.halfLength * m.direction(0), 0)
                    if m.state.owner == me || (pressAt != nil && me == watch) {
                        if m.state.owner == me { ownedFor += 1 }
                        pad.move = (goal - p.pos).normalized
                        pad.sprint = true
                        if pressAt == nil, releaseAt == nil, ownedFor > 50 { pressAt = ticks; watch = me }
                        if let pressed = pressAt, releaseAt == nil {
                            if ticks - pressed < 30, p.charging != nil || ticks == pressed { pad.shoot = true } else {
                                releaseAt = ticks
                                mineAtRelease = m.state.owner == me
                            }
                        }
                    } else {
                        ownedFor = 0
                        if m.state.owner == nil { pad.move = (m.ballXY - p.pos).normalized; pad.sprint = true }
                    }
                }
                if m.state.phase == .halfTime { m.resume() }
                let events = m.step(inputs: [pad])
                ticks += 1
                for event in events {
                    if case .kick(let player, _, _) = event, player == watch, releaseAt != nil {
                        answered += 1
                        pressAt = nil; releaseAt = nil; ownedFor = 0
                    }
                }
                if let released = releaseAt, ticks - released > 60 {
                    if mineAtRelease { ignored += 1 } else { lost += 1 }
                    pressAt = nil; releaseAt = nil; ownedFor = 0
                }
                if pressAt != nil, releaseAt == nil, m.state.phase != .play { pressAt = nil }
            }
        }
        XCTAssertGreaterThan(answered, 40)
        XCTAssertGreaterThan(Double(answered) / Double(answered + ignored + lost), 0.75)
        XCTAssertLessThan(Double(ignored) / Double(answered + ignored), 0.15, "\(ignored) shots of \(answered + ignored) never left the foot")
    }

    func testTheSwitchButtonGivesTheBestPlacedManAndASecondPressMovesOn() {
        var checked = 0, presses = 0, asShown = 0
        for seed: UInt64 in [21, 22, 23] {
            var m = humanMatch(seed: seed)
            var ticks = 0
            var phase = 0, first = -1, start = -1, pressedAt = 0
            while m.state.phase != .finished, ticks < 60 * 60 * 10, checked < 40 {
                var pad = PadInput()
                let defending = m.state.phase == .play && (m.state.owner.map { m.state.players[$0].team == 1 } ?? false)
                if defending, phase == 0, ticks - pressedAt > 240, let candidate = m.switchCandidate(0) {
                    // The man offered is never further from the ball than twice the nearest free team-mate.
                    let me = m.state.controlled[0]
                    let free = m.state.players.indices.filter { m.state.players[$0].onPitch && m.state.players[$0].team == 0 && m.state.players[$0].slot != 0 && $0 != me }
                    let nearest = free.map { m.state.players[$0].pos.distance(to: m.ballXY) }.min() ?? 0
                    XCTAssertLessThan(m.state.players[candidate].pos.distance(to: m.ballXY), nearest * 2 + 6)
                    start = me
                    first = candidate
                    pad.switchPlayer = true
                    phase = 1
                    pressedAt = ticks
                } else if phase == 1 {
                    // The marker is drawn a frame before the press lands, and the ball can change hands in between:
                    // the press always moves on, and all but a few times to the very man shown.
                    if defending {
                        XCTAssertNotEqual(m.state.controlled[0], start, "the switch button did nothing")
                        presses += 1
                        if m.state.controlled[0] == first { asShown += 1 }
                    }
                    first = m.state.controlled[0]
                    phase = 2
                } else if phase == 2, ticks - pressedAt == 12 {
                    // Whoever he has now: the ball may have changed hands since the first press.
                    first = m.state.controlled[0]
                    pad.switchPlayer = true
                    phase = 3
                } else if phase == 3 {
                    if defending {
                        XCTAssertNotEqual(m.state.controlled[0], start, "a second press handed back the player just left")
                        XCTAssertNotEqual(m.state.controlled[0], first, "a second press did nothing")
                    }
                    checked += 1
                    phase = 0
                }
                if m.state.phase == .halfTime { m.resume() }
                m.step(inputs: [pad])
                ticks += 1
            }
        }
        XCTAssertGreaterThan(checked, 10)
        XCTAssertGreaterThan(Double(asShown) / Double(max(presses, 1)), 0.85, "\(asShown) of \(presses) presses gave the man the marker showed")
    }

    func testPassesPlayedWithHelpMostlyReachATeamMateEvenFromCarelessHands() {
        // A careless player: runs straight at goal and only passes, straight ahead, when someone closes him down.
        var played = 0, completed = 0
        for seed: UInt64 in [21, 22, 23] {
            var m = humanMatch(seed: seed)
            var ticks = 0
            while m.state.phase != .finished, ticks < 60 * 60 * 10 {
                var pad = PadInput()
                let me = m.state.controlled[0]
                if me >= 0 {
                    let p = m.state.players[me]
                    let goal = Vec2(Pitch.halfLength * m.direction(0), 0)
                    if m.state.owner == me {
                        pad.move = (goal - p.pos).normalized
                        let near = m.state.players.filter { $0.onPitch && $0.team == 1 }.map { $0.pos.distance(to: p.pos) }.min() ?? 99
                        if near < 4.5, ticks % 40 < 5 { pad.pass = true }
                    } else if m.state.receiver == me {
                        // Still holding the stick where the passer was going.
                        pad.move = (goal - p.pos).normalized
                    } else if let o = m.state.owner, m.state.players[o].team != 0 {
                        pad.move = (m.ballXY - p.pos).normalized
                        pad.sprint = true
                    }
                }
                if m.state.phase == .halfTime { m.resume() }
                m.step(inputs: [pad])
                ticks += 1
            }
            played += m.state.teams[0].stats.passes
            completed += m.state.teams[0].stats.passesCompleted
        }
        XCTAssertGreaterThan(played, 60)
        XCTAssertGreaterThan(Double(completed) / Double(played), 0.55, "\(completed) of \(played) passes arrived")
    }
}

final class KitTellingApartTests: XCTestCase {
    func testTwoSidesOnThePitchNeverLookAlike() {
        let palette = KitDesigner.palette
        var checked = 0
        for a in palette {
            for b in palette {
                for pattern in KitPattern.allCases {
                    for c in [palette[0], palette[3], palette[5]] {
                        var setup = TestSquads.match(seed: 3)
                        setup.home.kit = Kit(pattern: pattern, primary: a, secondary: c, shorts: c, socks: a)
                        setup.away.kit = Kit(pattern: .stripes, primary: b, secondary: a, shorts: b, socks: b)
                        let m = MatchEngine(setup: setup)
                        let home = m.state.teams[0].kit, away = m.state.teams[1].kit
                        XCTAssertFalse(home.isHardToTell(from: away), "\(home) v \(away)")
                        XCTAssertEqual(home, setup.home.kit, "the home side keeps its colours")
                        checked += 1
                    }
                }
            }
        }
        XCTAssertGreaterThan(checked, 1000)
    }
}
