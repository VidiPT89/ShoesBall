import Foundation

extension MatchEngine {
    /// Where and when the ball reaches the keeper's depth, if it is heading for his goal.
    private func threat(to k: Int) -> (time: Double, y: Double, z: Double)? {
        let p = state.players[k]
        let team = p.team
        let goalX = ownGoal(team).x
        let side: Double = goalX > 0 ? 1 : -1
        // Only balls travelling towards the goal line count.
        guard state.ball.vel.x * side > 3 else { return nil }
        // Judge it at the keeper's own depth, but never behind the line.
        let planeX = side * min(abs(p.pos.x), Pitch.halfLength - 0.2)
        var previous = state.ball
        for (n, sample) in ballPath.enumerated() where n > 0 {
            if (previous.pos.x - planeX) * (sample.pos.x - planeX) <= 0, previous.pos.x != sample.pos.x {
                let f = (planeX - previous.pos.x) / (sample.pos.x - previous.pos.x)
                let y = previous.pos.y + (sample.pos.y - previous.pos.y) * f
                let z = previous.pos.z + (sample.pos.z - previous.pos.z) * f
                let time = (Double(n - 1) + f) * MatchEngine.pathInterval
                guard abs(y) < Pitch.goalHalfWidth + 1.6, z < Pitch.goalHeight + 0.8 else { return nil }
                return (time, y, z)
            }
            previous = sample
        }
        return nil
    }

    mutating func thinkKeeper(_ k: Int, _ dt: Double) {
        let p = state.players[k]
        let team = p.team
        if practice?.manualKeeper == true, isHuman(k) {
            // His positioning and his dives are the human's; only the ball in his hands is still looked after.
            if p.action == .hold { holdBall(k, dt) }
            return
        }
        // The ball in his hands is looked after here whoever steers him: it is held there, and it is from
        // here that a human's buttons throw or kick it.
        if p.action == .hold {
            holdBall(k, dt)
            return
        }
        guard !isHuman(k) || state.owner != k else { return }
        let ball = ballXY
        let goal = ownGoal(team)
        let level = difficulty(of: team)
        let reflexes = Double(p.attributes.reflexes) / 99
        let rushing = Double(p.attributes.rushing) / 99

        guard !p.isBusy else { return }

        // With the ball at his feet he plays like anyone else, only more carefully.
        if state.owner == k {
            if state.players[k].decisionTimer <= 0 {
                state.players[k].decisionTimer = 0.35
                let pressed = (nearestOpponent(to: p.pos, team: team)?.1 ?? 20) < 7
                if !pressed, let o = bestPass(for: k, minDistance: 6, maxDistance: 50, allowLob: true, forRestart: false), o.safety > 0.6 {
                    requestKick(k, KickIntent(kind: o.kind, direction: (o.point - ball).normalized, power: 0.35,
                                              targetIndex: o.receiver, targetPoint: o.kind == .pass ? nil : o.point))
                } else {
                    let out = Vec2(direction(team), ball.y >= 0 ? 0.45 : -0.45).normalized
                    requestKick(k, KickIntent(kind: .clearance, direction: out, power: 0.9))
                }
            }
            state.players[k].target = p.pos
            state.players[k].effort = 0
            return
        }

        var target = keeperHome(team: team, ball: ball)
        var effort = 0.75

        // A shot or anything else flying at the goal.
        if let t = threat(to: k), state.lastTouch.map({ state.players[$0].team != team || state.lastKickWasShot }) ?? true {
            if state.players[k].reactionTimer <= 0, state.players[k].role != .keeper {
                // First sight of it: reactions decide how late the dive starts.
                state.players[k].role = .keeper
                state.players[k].reactionTimer = lerp(0.3, 0.11, reflexes) * (level.reaction / 0.28)
            }
            if state.players[k].reactionTimer <= 0 {
                let lateral = t.y - p.pos.y
                if abs(lateral) < 0.75, t.z < 2.2 {
                    target = Vec2(p.pos.x, t.y)
                    effort = 1
                } else if t.time < 1.1 {
                    let needed = abs(lateral) / max(t.time - 0.04, 0.1)
                    let most = lerp(4.3, 6.7, reflexes)
                    let peak = clamp(t.z * 0.62, 0.1, 1.5)
                    begin(.dive, for: k, duration: clamp(t.time + 0.25, 0.45, 0.75),
                          direction: Vec2((lateral > 0 ? 1 : -1) * min(needed, most), peak))
                    return
                } else {
                    target = Vec2(p.pos.x, clamp(t.y, -Pitch.goalHalfWidth, Pitch.goalHalfWidth))
                    effort = 1
                }
            } else {
                target = p.pos
            }
        } else {
            if state.players[k].role == .keeper { state.players[k].role = .hold }

            let inArea = Pitch.isInPenaltyArea(ball, goalSide: -direction(team))
            let rushOrder = state.teams[team].keeperRush > 0
            if state.owner == nil {
                // Loose ball he can win: come and get it.
                if let mine = interception(by: k, reaction: 0.1) {
                    var rival = 9.0
                    for j in state.teams[1 - team].squad where state.players[j].onPitch {
                        if let other = interception(by: j, reaction: 0.15) { rival = min(rival, other.time) }
                    }
                    let reachable = mine.point.distance(to: goal) < 15 + rushing * 12
                    if reachable, mine.time < rival - 0.25 + rushing * 0.2 || (inArea && mine.time < rival) {
                        target = mine.point
                        effort = 1
                    }
                }
                // Crosses and lobs dropping near him.
                if let landing = ballPath.first(where: { $0.pos.z < 2.4 && $0.vel.z < 0 }),
                   state.ball.pos.z > 2.4, landing.pos.xy.distance(to: goal) < 5.5 + rushing * 5 {
                    target = landing.pos.xy
                    effort = 1
                }
            } else if let o = state.owner, state.players[o].team != team, practice?.keeperHoldsLine != true {
                // One on one: narrow the angle.
                let attacker = state.players[o]
                let through = !onPitch(team).contains { j in
                    j != k && state.players[j].pos.distance(to: goal) < attacker.pos.distance(to: goal) - 0.5
                        && abs(state.players[j].pos.y - attacker.pos.y) < 9
                }
                let distance = attacker.pos.distance(to: goal)
                if (through && distance < 24 + rushing * 6) || (rushOrder && distance < 32) {
                    let out = min(distance * lerp(0.3, 0.5, rushing), 11)
                    target = goal + (ball - goal).normalized * out
                    effort = 0.95
                    // The ball has run away from him: go down at his feet.
                    let gap = attacker.pos.distance(to: ball)
                    if p.pos.distance(to: ball) < 2.2, gap > (isHuman(o) ? 0.5 : 0.7), state.players[k].reactionTimer <= 0 {
                        let towards = (ball - p.pos)
                        begin(.dive, for: k, duration: 0.5, direction: Vec2(clamp(towards.y, -1, 1) * 4.5, 0.15))
                        state.players[k].vel = towards.normalized * 4
                        return
                    }
                }
            }
        }
        state.players[k].target = target
        state.players[k].effort = effort
        state.players[k].faceTarget = ball
    }

    /// A human in goal throws himself the way the stick points, or at the ball when the stick is at rest.
    /// Going the right way the dive is measured to meet the shot, as the AI keeper's is.
    mutating func humanKeeperDive(_ k: Int, stick: Vec2) {
        guard state.players[k].canAct else { return }
        let p = state.players[k]
        let most = lerp(4.3, 6.7, Double(p.attributes.reflexes) / 99)
        let steered = abs(stick.y) > 0.3
        var side: Double = steered ? (stick.y > 0 ? 1 : -1) : (ballXY.y >= p.pos.y ? 1 : -1)
        var speed = most
        var peak = 0.3
        var duration = 0.6
        if let t = threat(to: k) {
            let lateral = t.y - p.pos.y
            let ballSide: Double = lateral >= 0 ? 1 : -1
            if !steered { side = ballSide }
            if side == ballSide {
                speed = min(abs(lateral) / max(t.time - 0.04, 0.1), most)
                peak = clamp(t.z * 0.62, 0.1, 1.5)
                duration = clamp(t.time + 0.25, 0.45, 0.75)
            }
        }
        begin(.dive, for: k, duration: duration, direction: Vec2(side * speed, peak))
    }

    /// The keeper has it in his hands: wait for the team to spread, then throw or kick.
    private mutating func holdBall(_ k: Int, _ dt: Double) {
        let p = state.players[k]
        let team = p.team
        let front = Vec2(direction(team), 0)
        state.ball.pos = Vec3(p.pos + front * 0.3, 1.15)
        state.ball.vel = .zero
        state.ball.spin = 0
        state.owner = k
        state.players[k].target = p.pos
        state.players[k].effort = 0
        state.players[k].actionTime += dt
        let waited = state.players[k].actionTime
        var release = waited > 5.5

        var intent: KickIntent?
        if let c = controller(of: k) {
            // A human who has the keeper selected distributes with the usual buttons.
            let input = state.inputs[c], previous = state.previousInputs[c]
            let dir = input.move.length > 0.25 ? input.move.normalized : front
            // Only a button pressed with the ball already in his hands counts: one still held from the tackle
            // or the pressing a moment before the save must not send it straight back out when it is let go.
            if waited <= dt * 1.5 { state.players[k].charge = 0 }
            let pressedNow = (input.pass && !previous.pass) || (input.through && !previous.through)
                || (input.lob && !previous.lob) || (input.shoot && !previous.shoot)
            if pressedNow { state.players[k].charge = 0.01 }
            let armed = state.players[k].charge > 0
            // The through-ball button throws it out like a pass: no button is dead with the ball in his hands.
            if armed, previous.through, !input.through { intent = humanIntent(k, controller: c, kind: .pass, direction: dir, power: 0.55, hasStick: input.move.length > 0.25) }
            if armed, previous.pass, !input.pass { intent = humanIntent(k, controller: c, kind: .pass, direction: dir, power: 0.4, hasStick: input.move.length > 0.25) }
            if armed, previous.lob, !input.lob { intent = humanIntent(k, controller: c, kind: .lob, direction: dir, power: 0.8, hasStick: input.move.length > 0.25) }
            if armed, previous.shoot, !input.shoot { intent = humanIntent(k, controller: c, kind: .lob, direction: dir, power: 1, hasStick: input.move.length > 0.25) }
        } else if waited > state.players[k].actionDuration {
            release = true
        }
        if intent == nil, release {
            let counter = state.teams[team].tactic.tempo > 65
            if let o = bestPass(for: k, minDistance: 9, maxDistance: counter ? 50 : 32, allowLob: counter, forRestart: true), o.safety > 0.4 {
                intent = KickIntent(kind: o.kind == .pass ? .pass : .goalKick, direction: (o.point - p.pos).normalized,
                                    power: o.kind == .pass ? 0.45 : 0.8, targetIndex: o.receiver, targetPoint: o.kind == .pass ? nil : o.point)
            } else {
                let point = Vec2(p.pos.x + direction(team) * 48, state.random.double(-14, 14))
                intent = KickIntent(kind: .goalKick, direction: (point - p.pos).normalized, power: 0.9, targetPoint: point)
            }
        }
        guard let kick = intent else { return }
        state.players[k].charge = 0
        state.players[k].action = .none
        state.ball.pos = Vec3(p.pos + front * 0.5, kick.kind == .pass ? 0.9 : 0.3)
        state.players[k].intent = kick
        state.firstTouchAfterRestart = false
        state.lastRestartKind = nil
        strike(k)
        state.restartImmunity = 0.5
    }

    /// Hands on the ball: catch it if it can be held, otherwise push it away. Returns true when a keeper dealt with it.
    mutating func keeperBallContact() -> Bool {
        for team in 0..<2 {
            guard let k = keeper(team) else { continue }
            let p = state.players[k]
            if p.action == .hold { return true }
            guard p.action == .none || p.action == .dive || p.action == .jump, p.touchCooldown <= 0 else { continue }
            guard Pitch.isInPenaltyArea(p.pos, goalSide: -direction(team)) else { continue }
            // A deliberate pass back from a team-mate has to be played with the feet.
            if let last = state.lastTouch, state.players[last].team == team, last != k,
               state.lastKickKind == .pass || state.lastKickKind == .through, !state.lastKickWasShot {
                continue
            }
            if state.owner == k { continue }

            let ball = state.ball
            let diving = p.action == .dive
            var centre = p.pos
            var reach = 0.9
            var top = 2.35
            if diving {
                // Stretched out: the hands lead the body along the line of the dive.
                let side: Double = p.actionDirection.x >= 0 ? 1 : -1
                centre = p.pos + Vec2(0, side * 0.75)
                reach = 1.3
                top = p.height + 1.1
            }
            let flat = centre.distance(to: ball.pos.xy)
            guard flat < reach, ball.pos.z < top else { continue }

            let speed = ball.vel.length
            let handling = Double(p.attributes.handling) / 99
            let wasShot = state.lastKickWasShot && state.shotTeam != team
            let stretch = unlerp(0.3, reach, flat)
            // A shot straight at a set keeper is gathered; it is the stretch and the dive that turn a catch into a parry.
            let holdLimit = lerp(16, 29, handling) - (diving ? 6 : 0) - stretch * 4 - (weather == .rain ? 2.5 : 0)
            let hardness = clamp(speed / 34 * 0.6 + stretch * 0.4 + (diving ? 0.2 : 0), 0, 1)

            if speed < holdLimit {
                state.ball.vel = .zero
                state.ball.spin = 0
                touched(by: k, controlled: true)
                guard state.phase == .play || state.phase == .shootout else { return true }
                state.players[k].action = .hold
                state.players[k].actionTime = 0
                state.players[k].actionDuration = state.random.double(1.3, 2.8)
                state.players[k].height = 0
                state.players[k].vel = .zero
                state.lastKickWasShot = false
                if wasShot { creditSave(k, difficulty: hardness, held: true) }
            } else {
                // Parry: away from goal and towards the side the hands were going.
                let side: Double = ball.pos.y >= p.pos.y ? 1 : -1
                let away = -(ownGoal(team).x > 0 ? 1.0 : -1.0)
                let control = lerp(0.5, 1.0, handling)
                var out = Vec2(away * state.random.double(0.25, 0.8), side * state.random.double(0.5, 1.0) * control).normalized
                var over = false
                if diving, abs(ball.pos.y) > 1.8, state.random.chance(0.7) {
                    // Turned round the post for a corner.
                    out = Vec2(-away * state.random.double(0.55, 0.9), (ball.pos.y > 0 ? 1 : -1)).normalized
                } else if ball.pos.z > 1.7, state.random.chance(0.65) {
                    // Tipped over the bar.
                    out = Vec2(-away, state.random.double(-0.3, 0.3)).normalized
                    over = true
                } else if state.random.chance((1 - handling) * 0.3) {
                    // A poor parry drops it in front of goal.
                    out = Vec2(away, state.random.double(-0.3, 0.3)).normalized
                }
                let keep = state.random.double(0.25, 0.42)
                state.ball.vel = Vec3(out * max(speed * keep, 6.5), over ? state.random.double(6, 8.5) : state.random.double(1.5, 5))
                state.ball.spin = 0
                state.players[k].touchCooldown = 0.45
                touched(by: k, controlled: false)
                state.lastKickWasShot = false
                if wasShot { creditSave(k, difficulty: hardness, held: false) }
            }
            return true
        }
        return false
    }

    private mutating func creditSave(_ k: Int, difficulty: Double, held: Bool) {
        let team = state.players[k].team
        state.players[k].stats.saves += 1
        state.teams[team].stats.saves += 1
        addRating(k, 0.25 + difficulty * 0.35, .save)
        emit(.save(keeper: k, difficulty: difficulty, held: held))
        // What the keeper saved was on target, whatever the first guess said.
        if let n = state.shots.lastIndex(where: { $0.team != team }), !state.shots[n].onTarget {
            state.shots[n].onTarget = true
            state.teams[1 - team].stats.shotsOnTarget += 1
        }
    }
}
