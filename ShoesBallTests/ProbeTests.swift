import XCTest
@testable import ShoesBallCore

/// Measurements used while tuning. They print, they do not assert.
final class ProbeTests: XCTestCase {
    func testPassBreakdown() {
        var outcomes: [String: Int] = [:]
        var kinds: [String: Int] = [:]
        var phases: [String: Int] = [:]
        var tackles = 0, tacklesWon = 0, fouls = 0
        var ownerTicks = 0, looseTicks = 0, playTicks = 0
        var restarts: [String: Int] = [:]
        var shotXG: [Double] = []
        for seed in 1...4 {
            var engine = MatchEngine(setup: TestSquads.match(seed: UInt64(seed)))
            var pendingKind: String?
            var pendingTeam = 0
            while engine.state.phase != .finished {
                if engine.state.phase == .halfTime || engine.state.phase == .periodBreak { engine.resume(); continue }
                let events = engine.step()
                phases[engine.state.phase.rawValue, default: 0] += 1
                if engine.state.phase == .play {
                    playTicks += 1
                    if engine.state.owner != nil { ownerTicks += 1 } else {
                        looseTicks += 1
                        let b = engine.state.ball
                        let key = b.pos.z > 0.4 ? "air" : (b.vel.length > 6 ? "fast" : (b.vel.length > 2 ? "mid" : "slow"))
                        phases["loose-\(key)", default: 0] += 1
                        if key == "slow" || key == "mid" {
                            let d = engine.state.players.filter { $0.onPitch }.map { $0.pos.distance(to: b.pos.xy) }.min() ?? 0
                            phases["loose-\(key)-near\(d < 1 ? "<1" : (d < 3 ? "<3" : ">3"))", default: 0] += 1
                        }
                    }
                }
                for e in events {
                    switch e {
                    case .kick(let player, let kind, _):
                        if let k = pendingKind { outcomes["\(k):rekicked", default: 0] += 1 }
                        kinds[kind.rawValue, default: 0] += 1
                        pendingKind = [.pass, .through, .lob, .cross, .throwIn, .goalKick, .header, .lowCross].contains(kind) ? kind.rawValue : nil
                        pendingTeam = engine.state.players[player].team
                    case .possession(let team):
                        if let k = pendingKind { outcomes["\(k):\(team == pendingTeam ? "kept" : "lost")", default: 0] += 1; pendingKind = nil }
                    case .restart(let kind, _):
                        restarts[kind.rawValue, default: 0] += 1
                        if let k = pendingKind { outcomes["\(k):out", default: 0] += 1; pendingKind = nil }
                    case .tackle(_, let won, _):
                        tackles += 1
                        if won { tacklesWon += 1 }
                    case .foul: fouls += 1
                    case .shot(_, let xg, _): shotXG.append(xg)
                    default: break
                    }
                }
                if let k = pendingKind, let o = engine.state.owner {
                    outcomes["\(k):\(engine.state.players[o].team == pendingTeam ? "ok" : "intercepted")", default: 0] += 1
                    pendingKind = nil
                }
            }
        }
        print("KINDS", kinds.sorted { $0.key < $1.key })
        print("OUTCOMES", outcomes.sorted { $0.key < $1.key })
        print("PHASES", phases.sorted { $0.key < $1.key })
        print("RESTARTS", restarts.sorted { $0.key < $1.key })
        print("tackles \(tackles) won \(tacklesWon) fouls \(fouls) ownerTicks \(ownerTicks) loose \(looseTicks) play \(playTicks)")
        print("shots xg avg", shotXG.reduce(0, +) / Double(max(shotXG.count, 1)), "n", shotXG.count)
    }
}

extension ProbeTests {
    func testTrace() {
        var engine = MatchEngine(setup: TestSquads.match(seed: 3))
        var line = ""
        for tick in 0..<(60 * 50) {
            let events = engine.step()
            for e in events {
                switch e {
                case .kick(let p, let kind, let speed): line += " KICK(\(p) \(kind.rawValue) \(Int(speed)))"
                case .possession(let t): line += " POSS\(t)"
                case .restart(let k, let t): line += " RESTART(\(k.rawValue) t\(t))"
                case .tackle(let p, let won, _): line += " TKL(\(p) \(won))"
                case .foul: line += " FOUL"
                case .shot: line += " SHOT"
                case .goal: line += " GOAL"
                default: break
                }
            }
            if tick % 30 == 0 {
                let s = engine.state
                let b = s.ball
                var near = ""
                let sorted = s.players.filter { $0.onPitch }.sorted { $0.pos.distance(to: b.pos.xy) < $1.pos.distance(to: b.pos.xy) }
                for p in sorted.prefix(3) { near += " \(p.index)[t\(p.team) \(p.role.rawValue) d\(String(format: "%.1f", p.pos.distance(to: b.pos.xy))) v\(String(format: "%.1f", p.vel.length)) \(p.action.rawValue)]" }
                print(String(format: "T%.1f %@ ball(%.0f,%.0f,%.1f) v%.1f own %@ rcv %@ |%@ |%@", Double(tick) / 60, s.phase.rawValue, b.pos.x, b.pos.y, b.pos.z, b.vel.length,
                             s.owner.map(String.init) ?? "-", s.receiver.map(String.init) ?? "-", near, line))
                line = ""
            }
        }
    }
}

extension ProbeTests {
    func testAscii() {
        var engine = MatchEngine(setup: TestSquads.match(seed: 5))
        var shown = 0
        var cooldown = 0
        var ends: [String: Int] = [:]
        var zone: [Int] = [0, 0, 0, 0, 0, 0]
        while engine.state.phase != .finished {
            if engine.state.phase == .halfTime || engine.state.phase == .periodBreak { engine.resume(); continue }
            engine.step()
            let s = engine.state
            if s.phase == .play, let o = s.owner {
                let rel = engine.relX(s.ball.pos.xy, team: s.players[o].team)
                zone[min(5, max(0, Int((rel + 52.5) / 17.5)))] += 1
            }
            cooldown -= 1
            guard s.phase == .play, let o = s.owner, cooldown <= 0, shown < 5 else { continue }
            let team = s.players[o].team
            guard engine.relX(s.ball.pos.xy, team: team) > 22 else { continue }
            cooldown = 60 * 25
            shown += 1
            var grid = Array(repeating: Array(repeating: Character("."), count: 106), count: 35)
            for p in s.players where p.onPitch {
                let gx = min(105, max(0, Int(p.pos.x + 52.5)))
                let gy = min(34, max(0, Int((p.pos.y + 34) / 2)))
                let ch: Character = p.team == 0 ? (p.index == o ? "H" : "h") : (p.index == o ? "A" : "a")
                grid[gy][gx] = ch
            }
            let bx = min(105, max(0, Int(s.ball.pos.x + 52.5))), by = min(34, max(0, Int((s.ball.pos.y + 34) / 2)))
            if grid[by][bx] == "." { grid[by][bx] = "o" }
            print("FRAME t=\(s.tick / 60)s owner team \(team) dir \(engine.direction(team)) phases \(s.teams[0].phase.rawValue)/\(s.teams[1].phase.rawValue) roles: " + s.players.filter { $0.onPitch && $0.team == team }.map { "\($0.role.rawValue.prefix(3))" }.joined(separator: ","))
            for row in grid { print("G " + String(row)) }
        }
        print("ZONES", zone, ends)
    }
}
