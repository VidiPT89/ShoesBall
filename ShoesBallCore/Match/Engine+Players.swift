import Foundation

extension MatchEngine {
    // MARK: - Physical limits

    func topSpeed(_ i: Int) -> Double {
        let p = state.players[i]
        var v = lerp(6.5, 9.2, Double(p.attributes.pace) / 99) * (1 + p.effects.pace)
        if p.energy < 0.3 { v *= lerp(0.82, 1, p.energy / 0.3) }
        v *= lerp(0.9, 1, unlerp(0.4, 1, p.condition))
        if state.owner == i {
            v *= 0.9 + 0.08 * Double(p.attributes.dribbling) / 99
        }
        return v
    }

    func acceleration(_ i: Int) -> Double {
        let p = state.players[i]
        var a = lerp(4, 7, Double(p.attributes.acceleration) / 99) * (1 + p.effects.acceleration)
        // The player in the user's hands answers the stick at once: it is the stick that is felt, not the boots.
        if isHuman(i) { a *= 1.6 }
        a *= min(1, weather.footing * (1 + p.effects.grip))
        if p.energy < 0.3 { a *= lerp(0.85, 1, p.energy / 0.3) }
        return a
    }

    /// 0 when fresh, rising towards 1 as the player tires. Feeds every error model.
    func fatigue(_ i: Int) -> Double {
        let p = state.players[i]
        let short = p.energy < 0.3 ? (0.3 - p.energy) / 0.3 : 0
        let long = 1 - unlerp(0.45, 1, p.condition)
        return clamp(short * 0.6 + long * 0.5, 0, 1)
    }

    // MARK: - Actions

    mutating func begin(_ action: PlayerAction, for i: Int, duration: Double, direction: Vec2 = .zero) {
        state.players[i].action = action
        state.players[i].actionTime = 0
        state.players[i].actionDuration = duration
        state.players[i].actionDirection = direction
        state.players[i].actionHit = false
        if action != .kick {
            state.players[i].intent = nil
            state.players[i].charging = nil
            state.players[i].charge = 0
        }
    }

    mutating func updateActions(_ dt: Double) {
        for i in state.players.indices where state.players[i].onPitch {
            if state.players[i].touchCooldown > 0 { state.players[i].touchCooldown -= dt }
            let action = state.players[i].action
            guard action != .none, action != .shield, action != .hold, action != .celebrate else { continue }
            state.players[i].actionTime += dt
            let t = state.players[i].actionTime
            let d = state.players[i].actionDuration

            switch action {
            case .kick:
                if t >= d {
                    strike(i)
                    if state.players[i].action == .kick { state.players[i].action = .none }
                }
            case .tackle:
                if t >= 0.06, t <= 0.3, !state.players[i].actionHit { resolveTackle(i, sliding: false) }
                if t >= d {
                    let missed = !state.players[i].actionHit
                    begin(.recover, for: i, duration: missed ? 0.5 : 0.18)
                }
            case .slide:
                if t >= 0.05, t <= 0.55, !state.players[i].actionHit { resolveTackle(i, sliding: true) }
                if t >= d { begin(.recover, for: i, duration: 0.6) }
            case .jump:
                let phase = clamp(t / d, 0, 1)
                state.players[i].height = 0.55 * 4 * phase * (1 - phase)
                if t >= d {
                    state.players[i].height = 0
                    state.players[i].action = .none
                }
            case .dive:
                let phase = clamp(t / d, 0, 1)
                state.players[i].height = state.players[i].actionDirection.y * 4 * phase * (1 - phase)
                if t >= d {
                    state.players[i].height = 0
                    begin(.recover, for: i, duration: 0.65)
                }
            case .skill:
                if t >= d {
                    state.players[i].skill = nil
                    state.players[i].action = .none
                }
            case .recover, .stumble, .down, .throwIn:
                if t >= d {
                    if action == .down, state.players[i].injured {
                        // Stays down until he is replaced.
                        state.players[i].actionTime = d
                    } else {
                        state.players[i].action = .none
                    }
                }
            default:
                break
            }
        }
    }

    // MARK: - Movement

    mutating func movePlayers(_ dt: Double, idle: Bool = false) {
        let matchSeconds = setup.rules.halfSeconds * 2
        for i in state.players.indices where state.players[i].onPitch {
            var p = state.players[i]
            let maxSpeed = topSpeed(i)
            let accel = acceleration(i)
            var desired = Vec2.zero
            var limit = accel

            switch p.action {
            case .tackle:
                let lunge = p.actionTime < 0.22 ? 5.2 : 1.0
                desired = p.actionDirection * lunge
                limit = 30
            case .slide:
                let phase = clamp(p.actionTime / max(p.actionDuration, 0.01), 0, 1)
                desired = p.actionDirection * lerp(7.6, 1.2, phase)
                limit = 26
            case .recover, .down, .throwIn:
                desired = .zero
                limit = 14
            case .stumble:
                desired = p.vel * 0.4
                limit = 10
            case .dive:
                // Horizontal part of the dive is stored in x of the action direction, along the goal line.
                let lateral = p.actionDirection.x
                let phase = clamp(p.actionTime / max(p.actionDuration, 0.01), 0, 1)
                desired = Vec2(0, lateral * (phase < 0.7 ? 1 : 0.2))
                limit = 40
            case .kick:
                desired = p.vel * 0.75
                limit = accel
            case .hold:
                desired = .zero
                limit = 12
            default:
                let to = p.target - p.pos
                let dist = to.length
                if dist > 0.15, p.effort > 0.01 {
                    var speed = maxSpeed * clamp(p.effort, 0, 1)
                    if p.action == .skill { speed *= 0.8 }
                    if p.action == .shield { speed = min(speed, 1.6) }
                    // Ease in on arrival instead of overshooting.
                    let brake = (2 * accel * 1.6 * dist).squareRoot()
                    speed = min(speed, max(brake, 0.6))
                    desired = to / dist * speed
                }
            }

            let dv = desired - p.vel
            // Braking is quicker than building speed, and the ball at your feet slows every change.
            var step = limit * dt
            if dv.dot(p.vel) < 0 { step *= isHuman(i) ? 2.5 : 1.9 }
            if state.owner == i { step *= isHuman(i) ? 0.92 : 0.86 }
            p.vel += dv.clamped(maxLength: step)

            let before = p.pos
            p.pos += p.vel * dt
            p.pos = Pitch.clampInside(p.pos, margin: 3.5)
            p.stats.distance += p.pos.distance(to: before)

            // Facing follows movement when running, otherwise whatever the player is watching.
            var wanted: Double?
            switch p.action {
            case .tackle, .slide:
                wanted = p.actionDirection.angle
            case .dive, .down, .recover:
                wanted = nil
            default:
                if let face = p.faceTarget, p.vel.length < 2.6 {
                    wanted = (face - p.pos).angle
                } else if p.vel.length > 0.7 {
                    wanted = p.vel.angle
                } else {
                    wanted = (ballXY - p.pos).angle
                }
            }
            if let wanted {
                let delta = angleDelta(p.facing, wanted)
                let rate = 11.0 * dt
                p.facing += clamp(delta, -rate, rate)
            }

            // Energy: sprinting empties it, easing off refills it up to what the legs have left.
            let speedFraction = p.vel.length / max(maxSpeed, 0.1)
            let stamina = Double(p.attributes.stamina) / 99
            if speedFraction > 0.84 {
                p.energy -= dt / lerp(24, 52, stamina)
            } else if speedFraction < 0.62 {
                p.energy += dt / lerp(22, 12, stamina) * (idle ? 1.6 : 1)
            }
            p.energy = clamp(p.energy, 0, p.condition)
            let load = 0.45 + speedFraction * speedFraction * 1.5
            p.condition -= dt / matchSeconds * 0.3 * load * lerp(1.35, 0.7, stamina)
            p.condition = max(0.3, p.condition)

            state.players[i] = p
        }
    }

    // MARK: - Collisions

    mutating func resolveCollisions() {
        let active = state.players.indices.filter { state.players[$0].onPitch }
        let radius = 0.42
        for a in 0..<active.count {
            for b in (a + 1)..<active.count {
                let i = active[a], j = active[b]
                let d = state.players[j].pos - state.players[i].pos
                let dist = d.length
                guard dist < radius * 2, dist > 1e-6 else { continue }
                let n = d / dist
                let overlap = radius * 2 - dist
                let si = Double(state.players[i].attributes.strength) + (state.players[i].action == .shield ? 30 : 0)
                let sj = Double(state.players[j].attributes.strength) + (state.players[j].action == .shield ? 30 : 0)
                let share = si / (si + sj)
                state.players[i].pos -= n * (overlap * (1 - share))
                state.players[j].pos += n * (overlap * share)

                guard state.players[i].team != state.players[j].team, state.phase == .play else { continue }
                let closing = (state.players[i].vel - state.players[j].vel).dot(n)
                guard closing > 4.2 else { continue }
                let busy: Set<PlayerAction> = [.tackle, .slide, .down, .recover, .dive, .stumble]
                if busy.contains(state.players[i].action) || busy.contains(state.players[j].action) { continue }
                // Shoulder to shoulder: the weaker one is knocked off his stride.
                let weaker = si * state.players[i].vel.length < sj * state.players[j].vel.length ? i : j
                let stronger = weaker == i ? j : i
                state.players[weaker].vel *= 0.55
                state.players[stronger].vel *= 0.85
                emit(.collision(a: i, b: j, force: closing))
                // Flattening a player who is nowhere near the ball is a foul, when the referee sees it.
                let ballFar = ballXY.distance(to: state.players[weaker].pos) > 4.0
                if closing > 8.5, ballFar, state.restartImmunity <= 0, state.random.chance(0.12) {
                    let severity = 0.4 + (closing - 8.5) * 0.06 + state.random.double(0, 0.12)
                    judgeContact(by: stronger, on: weaker, severity: severity, wonBall: false)
                } else if closing > 6.5 {
                    begin(.stumble, for: weaker, duration: 0.35)
                }
            }
        }
    }

    // MARK: - Tackles

    mutating func startTackle(_ i: Int, sliding: Bool, towards point: Vec2? = nil) {
        guard state.players[i].canAct else { return }
        let aim = point ?? ballXY
        var dir = (aim - state.players[i].pos).normalized
        if dir == .zero { dir = Vec2(angle: state.players[i].facing) }
        // Timing a tackle is a skill: poorer tacklers lunge a little off line.
        let skill = Double(state.players[i].attributes.tackling) / 99 * (1 + state.players[i].effects.tackling)
        dir = dir.rotated(by: state.random.gaussian() * lerp(0.42, 0.1, clamp(skill, 0, 1)))
        begin(sliding ? .slide : .tackle, for: i, duration: sliding ? 0.78 : 0.4, direction: dir)
        state.players[i].stats.tackles += 1
        state.teams[state.players[i].team].stats.tackles += 1
    }

    private mutating func resolveTackle(_ i: Int, sliding: Bool) {
        let p = state.players[i]
        let reach = sliding ? 1.55 : 1.05
        let foot = p.pos + p.actionDirection * reach
        let ball = state.ball
        let (ballDistance, _) = distanceToSegment(ball.pos.xy, p.pos, foot)
        let ballReachable = ball.pos.z < (sliding ? 0.45 : 0.7)
        let skill = Double(p.attributes.tackling) / 99 * (1 + p.effects.tackling)
        let window = (sliding ? 0.32 : 0.2) + skill * 0.1

        // Did the lunge find the ball?
        var wonBall = false
        if ballReachable, ballDistance < window {
            wonBall = true
            // A carrier with his body in the way cannot be tackled through.
            if let o = state.owner, state.players[o].team != p.team {
                let body = state.players[o].pos
                let (blocked, t) = distanceToSegment(body, p.pos, ball.pos.xy)
                if blocked < 0.3, t > 0.1, t < 0.92 { wonBall = false }
            }
        }

        // Did it find a man?
        var victim: Int?
        var victimDistance = 10.0
        for j in onPitch(1 - p.team) {
            let q = state.players[j]
            if q.action == .down { continue }
            let (d, _) = distanceToSegment(q.pos, p.pos, foot)
            if d < 0.5, d < victimDistance {
                victim = j
                victimDistance = d
            }
        }

        if wonBall {
            state.players[i].actionHit = true
            let previousOwner = state.owner
            // A clean standing tackle from a good tackler keeps the ball close; a slide sends it away.
            let clean = !sliding && state.random.unit() < 0.35 + skill * 0.5
            var out = p.actionDirection.rotated(by: state.random.double(-0.5, 0.5))
            if let prev = previousOwner, state.players[prev].team != p.team {
                // The ball tends to break away from the man who had it.
                out = (out + (ball.pos.xy - state.players[prev].pos).normalized * 0.5).normalized
            }
            let speed = clean ? state.random.double(1.5, 3.0) : state.random.double(5, sliding ? 10 : 7.5)
            state.ball.vel = Vec3(out * speed, sliding ? state.random.double(0, 1.5) : 0)
            state.ball.spin = 0
            touched(by: i, controlled: clean)
            if let prev = previousOwner, state.players[prev].team != p.team {
                state.players[i].stats.tacklesWon += 1
                addRating(i, 0.18, .tackle)
                state.players[prev].stats.turnovers += 1
                addRating(prev, -0.08, .lostBall)
            }
            emit(.tackle(player: i, won: true, sliding: sliding))
        }

        guard let v = victim, state.restartImmunity <= 0 else { return }
        if state.players[i].actionHit && !wonBall { return }
        // Contact with a player. How bad it is depends on speed, angle and whether the ball came first.
        let q = state.players[v]
        let closing = max(0, (p.vel - q.vel).dot(p.actionDirection))
        let fromBehind = max(0, Vec2(angle: q.facing).dot(p.actionDirection))
        var severity = (sliding ? 0.36 : 0.25)
        severity += closing / 12 * 0.3
        severity += fromBehind * (sliding ? 0.34 : 0.2)
        severity += Double(p.attributes.aggression) / 99 * 0.06
        if wonBall { severity -= sliding ? 0.42 : 0.5 }
        severity += state.random.double(-0.08, 0.1)
        severity -= skill * 0.1
        state.players[i].actionHit = true
        if !wonBall { emit(.tackle(player: i, won: false, sliding: sliding)) }
        judgeContact(by: i, on: v, severity: clamp(severity, 0, 1), wonBall: wonBall)
    }
}
