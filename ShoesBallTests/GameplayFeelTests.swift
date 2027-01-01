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
