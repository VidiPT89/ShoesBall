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
        var mine = 0, theirs = 0
        for seed: UInt64 in [21, 22] {
            var m = humanMatch(seed: seed)
            var ticks = 0
            while m.state.phase != .finished, ticks < 60 * 60 * 10 {
                if m.state.phase == .halfTime { m.resume() }
                m.step(inputs: [PadInput()])
                ticks += 1
                if m.state.phase == .play, let o = m.state.owner {
                    if m.state.players[o].team == 0 { mine += 1 } else { theirs += 1 }
                }
            }
        }
        XCTAssertGreaterThan(Double(theirs) / Double(mine + theirs), 0.1, "an opponent never takes the ball off a player who just stands there")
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
        XCTAssertGreaterThan(Double(completed) / Double(played), 0.5, "\(completed) of \(played) passes arrived")
    }
}
