import Foundation

struct KickOutcome {
    var velocity: Vec3
    var spin = 0.0
    var receiver: Int?
}

extension MatchEngine {
    // MARK: - Touch bookkeeping

    /// Records that `i` played the ball. `controlled` means he has it at his feet afterwards.
    mutating func touched(by i: Int, controlled: Bool) {
        let team = state.players[i].team
        state.passAge = nil
        state.players[i].stats.touches += 1

        // Offside is judged when a player who was in an offside position gets involved.
        if let watch = state.offsideWatch {
            if watch.team == team, watch.players.contains(i), state.lastTouch != i {
                state.offsideWatch = nil
                callOffside(i, lineX: watch.lineX)
                return
            }
            state.offsideWatch = nil
        }

        if let passer = state.passer, passer != i {
            let fromTeam = state.players[passer].team
            if fromTeam == team {
                if controlled {
                    state.players[passer].stats.passesCompleted += 1
                    state.teams[fromTeam].stats.passesCompleted += 1
                    let gain = relX(state.players[i].pos, team: team) - relX(state.passOrigin ?? state.players[i].pos, team: team)
                    addRating(passer, gain > 12 ? 0.07 : 0.03, .pass)
                }
            } else {
                state.players[i].stats.interceptions += 1
                addRating(i, 0.12, .interception)
                addRating(passer, -0.07, .badPass)
            }
            state.passer = nil
            state.passOrigin = nil
        }

        if let last = state.lastTouch, last != i {
            state.previousTouch = state.players[last].team == team ? last : nil
        }
        state.lastTouch = i
        if state.firstTouchAfterRestart {
            state.firstTouchAfterRestart = false
        } else {
            state.lastRestartKind = nil
        }

        if state.lastKickWasShot, state.shotTeam != team || controlled {
            state.lastKickWasShot = false
        }

        if controlled {
            if state.possessionTeam != team {
                state.possessionTeam = team
                state.teams[team].phaseTime = 0
                state.teams[1 - team].phaseTime = 0
                emit(.possession(team: team))
            }
            state.owner = i
            state.receiver = nil
            state.looseTime = 0
            handOverControl(to: i)
        } else if state.owner != i {
            state.owner = nil
        }
    }

    mutating func updateOwnership(_ dt: Double) {
        if let o = state.owner {
            let p = state.players[o]
            let far = p.pos.distance(to: ballXY) > 3.4
            if far || !p.onPitch || p.action == .down || p.action == .stumble {
                state.owner = nil
            }
        }
        if state.owner == nil { state.looseTime += dt } else { state.looseTime = 0 }
        if let team = state.possessionTeam {
            state.teams[team].stats.possessionTicks += 1
        }
        if state.restartImmunity > 0 { state.restartImmunity -= dt }
        if let age = state.passAge { state.passAge = age + dt }
        for t in 0..<2 {
            state.teams[t].phaseTime += dt
            if state.teams[t].extraPress > 0 { state.teams[t].extraPress -= dt }
        }
    }

    // MARK: - Contacts

    /// True while a pass is so newly struck that this opponent of the passer has not had time to move for it.
    /// Keepers are never caught like this, and nor is anybody once the ball has been touched again.
    func isCaughtCold(_ i: Int) -> Bool {
        guard let age = state.passAge, let passer = state.lastTouch else { return false }
        let p = state.players[i]
        guard p.team != state.players[passer].team, !p.isKeeper else { return false }
        let window = isHuman(i) ? 0.14 : 0.1 + difficulty(of: p.team).reaction * 0.42
        return age < window
    }

    mutating func resolveBallContacts(_ dt: Double) {
        // Players who have asked for a kick start their swing once the ball is within range.
        for i in state.players.indices where state.players[i].onPitch && state.players[i].intent != nil {
            guard state.players[i].action == .none || state.players[i].action == .shield || state.players[i].action == .skill else { continue }
            // A pass struck a moment ago cannot be hit first time by the opponent beside the passer either.
            if state.owner == nil, state.ball.vel.xy.length > 8, state.ball.pos.z <= 1.3, isCaughtCold(i) { continue }
            state.players[i].intentAge += dt
            let p = state.players[i]
            let d = p.pos.distance(to: ballXY)
            let z = state.ball.pos.z
            let header = z > 1.25
            // The user's man on the ball plays it from wherever his last touch left it: a button is answered at
            // once, without catching the ball up first or waiting out the pause after a dribbling touch.
            let mine = state.owner == i && isHuman(i)
            // A ball he has just brought down and that is still in the air is left to drop: he asked for a
            // pass or a shot, not for a jump at it.
            if header, mine, p.intent?.kind != .header { continue }
            // Kept waiting, he stretches for it rather than let the moment go.
            let stretch = mine ? (p.intentAge > 0.15 ? 2.4 : 1.7) : 1.05
            let inRange = header ? (d < 0.75 && z < 2.5) : (d < stretch && z < 1.25)
            if inRange, p.touchCooldown <= 0 || (mine && !header), let intent = p.intent {
                if header {
                    begin(.jump, for: i, duration: 0.42)
                    state.players[i].intent = intent
                    strike(i)
                } else {
                    let windup = kickWindup(intent)
                    state.players[i].action = .kick
                    state.players[i].actionTime = 0
                    state.players[i].actionDuration = windup
                    state.players[i].actionDirection = intent.direction
                }
            } else if p.intentAge > (p.intent?.patience ?? 0.8) {
                state.players[i].intent = nil
                state.players[i].intentAge = 0
            }
        }

        if keeperBallContact() { return }

        // Whoever is nearest and able gets the next touch.
        let ball = state.ball
        var best: Int?
        var bestDistance = 10.0
        // A pass that has only just been struck is past the man beside the passer before he can move for it:
        // for a moment an opponent only stops it with his body, by standing in its way. Shots are left out,
        // so a defender throwing himself in front of one blocks it as he always did.
        let fresh = state.owner == nil && ball.vel.xy.length > 8 && ball.pos.z <= 1.3
        var blocked = false
        for i in state.players.indices where state.players[i].onPitch {
            let p = state.players[i]
            guard p.touchCooldown <= 0 else { continue }
            var caughtCold = false
            if fresh, isCaughtCold(i) {
                // Measured against the stretch the ball covers this step, so a fast one cannot slip through him.
                let previous = ball.pos.xy - ball.vel.xy * dt
                guard distanceToSegment(p.pos, previous, ball.pos.xy).0 <= 0.34 else { continue }
                caughtCold = true
            }
            guard p.action == .none || p.action == .shield || p.action == .skill || p.action == .jump else { continue }
            let d = p.pos.distance(to: ball.pos.xy)
            let z = ball.pos.z
            let reach: Double
            if z <= 0.55 {
                // The man the pass is meant for is set for it and stretches a leg to it.
                reach = state.receiver == i && state.owner == nil ? 0.98 : 0.62
            } else if z <= 2.0 + p.height {
                reach = 0.46
            } else {
                continue
            }
            // The man on the ball keeps a small edge in a tie.
            let effective = state.owner == i ? d - 0.12 : d
            if d <= reach || caughtCold, effective < bestDistance {
                best = i
                bestDistance = effective
                blocked = caughtCold
            }
        }
        guard let i = best else { return }
        if state.owner == i {
            dribbleTouch(i)
        } else {
            receive(i, blockOnly: blocked)
        }
    }

    private func kickWindup(_ intent: KickIntent) -> Double {
        switch intent.kind {
        case .pass, .throwIn: return 0.07
        case .through, .lowCross: return 0.08
        case .lob, .cross, .clearance, .goalKick: return 0.12
        case .shot, .freeKick, .penalty: return 0.11 + 0.1 * intent.power
        case .finesse: return 0.16
        case .chip: return 0.13
        case .header: return 0.02
        }
    }

    /// The carrier pushes the ball ahead of himself. How far depends on his speed and his dribbling.
    private mutating func dribbleTouch(_ i: Int) {
        let p = state.players[i]
        let wantsToMove = p.carry.length > 0.05

        if p.action == .shield {
            // Keep the ball on the far side of the nearest opponent.
            var away = Vec2(angle: p.facing)
            if let (j, _) = nearestOpponent(to: p.pos, team: p.team) {
                away = (p.pos - state.players[j].pos).normalized
            }
            let spot = p.pos + away * 0.45
            let v = ((spot - ballXY) / 0.12).clamped(maxLength: 3.5)
            state.ball.vel = Vec3(v + p.vel, 0)
            state.ball.pos.z = Pitch.ballRadius
            state.players[i].touchCooldown = 0.08
            return
        }

        guard wantsToMove else {
            // Standing on it.
            let spot = p.pos + Vec2(angle: p.facing) * 0.38
            let v = ((spot - ballXY) / 0.1).clamped(maxLength: 2.5)
            state.ball.vel = Vec3(v, 0)
            state.ball.spin = 0
            state.players[i].touchCooldown = 0.06
            return
        }

        let dir = p.carry.normalized
        let maxSpeed = topSpeed(i)
        let wanted = maxSpeed * clamp(p.carry.length, 0, 1)
        let dribbling = Double(p.attributes.dribbling) / 99 * (1 + p.effects.dribbling)
        // The touch is sized for the speed he is actually moving at: small while getting going, long at full tilt.
        let along = max(p.vel.dot(dir), 0)
        let pace = max(along, wanted * 0.4)
        let fraction = clamp(pace / 9.2, 0, 1)
        // In the user's hands the ball is kept close, so that a pass or a shot asked for at any moment can be
        // played at once; left to themselves players knock it further ahead at speed.
        var lead = isHuman(i) ? lerp(0.35, 1.3, fraction * fraction) * (1.2 - 0.45 * dribbling)
                              : lerp(0.4, 2.2, fraction * fraction) * (1.3 - 0.6 * dribbling)
        let turning = p.vel.length > 1 ? max(0, 1 - p.vel.normalized.dot(dir)) : 0
        lead *= 1 - 0.45 * min(1, turning)
        if p.action == .skill { lead *= 0.6 }
        let speed = pace + (2 * weather.rollingDeceleration * lead).squareRoot()
        // Tired or clumsy feet do not always send it exactly where intended.
        let wobble = (1 - dribbling) * 0.09 * (1 + fatigue(i)) * fraction
        let actual = dir.rotated(by: state.random.gaussian() * wobble)
        state.ball.vel = Vec3(actual * speed, 0)
        state.ball.pos.z = Pitch.ballRadius
        state.ball.spin = 0
        state.players[i].touchCooldown = 0.1
        state.players[i].stats.touches += 1
    }

    /// First touch on a ball the player did not have: control it, or see it bounce off.
    private mutating func receive(_ i: Int, blockOnly: Bool = false) {
        let p = state.players[i]
        let ball = state.ball
        let relative = ball.vel.xy - p.vel
        let relSpeed = relative.length + abs(ball.vel.z) * 0.4

        // Up in the air at head height: head it when there is a reason to, otherwise bring it down.
        if ball.pos.z > 1.3 {
            if let intent = p.intent ?? headerIntent(i) {
                state.players[i].intent = intent
                if p.action != .jump { begin(.jump, for: i, duration: 0.42) }
                state.players[i].intent = intent
                strike(i)
                return
            }
            let touch = Double(p.attributes.firstTouch) / 99 * (1 + p.effects.firstTouch)
            let spill = (1 - touch * 0.8) * min(relSpeed, 20) * 0.16
            let loose = Vec2(angle: state.random.double(0, 2 * .pi), length: spill)
            state.ball.vel = Vec3(p.vel * 0.9 + loose, -1.5)
            state.ball.spin = 0
            state.players[i].touchCooldown = 0.3
            touched(by: i, controlled: true)
            return
        }

        let touch = Double(p.attributes.firstTouch) / 99 * (1 + p.effects.firstTouch)
        let expected = state.receiver == i
        let limit = 13 + 13 * touch + (expected ? 4 : 0)

        if relSpeed > limit * 1.2 || blockOnly {
            // Too hot to handle: a block or a ricochet.
            let incoming = relative.normalized
            // Most blocks only take the pace off and turn the ball aside, which is where corners come from;
            // the rest come straight back off the body.
            let glancing = state.random.chance(0.62)
            let out = glancing ? incoming.rotated(by: state.random.double(0.35, 1.15) * (state.random.chance(0.5) ? 1 : -1))
                               : (-incoming).rotated(by: state.random.double(-1.1, 1.1))
            let speed = relSpeed * (glancing ? state.random.double(0.4, 0.62) : state.random.double(0.22, 0.4))
            state.ball.vel = Vec3(out * speed + p.vel * 0.5, state.random.double(0.5, 3))
            state.ball.spin = 0
            state.players[i].touchCooldown = 0.35
            touched(by: i, controlled: false)
            return
        }

        let difficulty = unlerp(4, limit * 1.2, relSpeed)
        let error = difficulty * (1 - touch * 0.8) * (1 + fatigue(i) * 0.6)
        // The first touch goes where the stick asks, or for the AI away from the nearest opponent and upfield.
        var dir: Vec2
        if isHuman(i) {
            dir = p.carry.length > 0.1 ? p.carry.normalized : Vec2(angle: p.facing)
        } else {
            var away = Vec2.zero
            if let (j, d) = nearestOpponent(to: p.pos, team: p.team), d < 6 {
                away = (p.pos - state.players[j].pos).normalized
            }
            dir = (Vec2(direction(p.team), 0) * 0.6 + away * 0.8).normalized
        }
        if dir == .zero { dir = Vec2(direction(p.team), 0) }
        let loose = relative.normalized.rotated(by: state.random.double(-0.9, 0.9)) * (relSpeed * error * 0.4)
        // Sized by how fast he is already going that way: turned across his run, the touch is a cushion that
        // drops the ball at his feet, not a push that sends it off without him.
        let base = isHuman(i) ? dir * (max(p.vel.dot(dir), 0) * 0.9 + 1.3) : dir * (p.vel.length * 0.9 + 1.4)
        state.ball.vel = Vec3(base + loose, ball.pos.z > 0.6 ? -1 : 0)
        if ball.pos.z <= 0.6 { state.ball.pos.z = Pitch.ballRadius }
        state.ball.spin = 0
        state.players[i].touchCooldown = 0.16
        touched(by: i, controlled: true)
    }

    // MARK: - Kicks

    mutating func requestKick(_ i: Int, _ intent: KickIntent) {
        guard state.players[i].onPitch, state.players[i].action != .kick else { return }
        state.players[i].intent = intent
        state.players[i].intentAge = 0
    }

    /// The moment boot (or head) meets ball.
    mutating func strike(_ i: Int) {
        guard let intent = state.players[i].intent else { return }
        state.players[i].intent = nil
        state.players[i].intentAge = 0
        state.players[i].charge = 0
        state.players[i].charging = nil
        let p = state.players[i]
        let d = p.pos.distance(to: ballXY)
        let reachable: Bool
        switch intent.kind {
        case .header: reachable = d < 1.0 && state.ball.pos.z < 2.7
        case .throwIn: reachable = d < 1.4 && state.ball.pos.z < 2.4
        // A swing that began with the ball at his feet is finished even if the ball has rolled on a little.
        default: reachable = d < (isHuman(i) && (state.owner == i || state.lastTouch == i) ? 2.9 : 1.4) && state.ball.pos.z < 1.4
        }
        guard reachable else { return }

        let wasRestart = state.firstTouchAfterRestart
        let exempt = wasRestart && (state.lastRestartKind == .throwIn || state.lastRestartKind == .goalKick || state.lastRestartKind == .corner)
        let outcome = computeKick(i, intent)

        // Registering the touch first lets an offside player be caught by his own touch.
        state.ball.vel = outcome.velocity
        state.ball.spin = outcome.spin
        if state.ball.pos.z < Pitch.ballRadius { state.ball.pos.z = Pitch.ballRadius }
        touched(by: i, controlled: false)
        guard state.phase == .play || state.phase == .restart || state.phase == .shootout else { return }
        state.owner = nil
        state.players[i].touchCooldown = 0.3
        state.lastKickKind = intent.kind
        let team = p.team
        if state.possessionTeam != team {
            state.possessionTeam = team
            emit(.possession(team: team))
        }

        let isShot = intent.kind == .shot || intent.kind == .finesse || intent.kind == .chip
            || intent.kind == .penalty || intent.kind == .freeKick
            || (intent.kind == .header && intent.targetIndex == nil && isGoalward(outcome.velocity, team: team))
        if isShot {
            registerShot(i, velocity: outcome.velocity, penalty: intent.kind == .penalty)
            state.receiver = nil
        } else if intent.kind == .clearance {
            state.receiver = nil
        } else {
            state.players[i].stats.passes += 1
            state.teams[team].stats.passes += 1
            state.passer = i
            state.passOrigin = p.pos
            state.receiver = outcome.receiver
            if let r = outcome.receiver {
                state.players[r].reactionTimer = 0
                state.players[r].role = .receive
                preselect(receiver: r, team: team)
            }
            state.passAge = 0
        }

        if setup.rules.offside, !exempt, intent.kind != .penalty {
            snapshotOffside(kicker: i)
        }
        if intent.runOn {
            state.players[i].runTimer = 2.2
        }
        emit(.kick(player: i, kind: intent.kind, speed: outcome.velocity.length))
        refreshBallPathNow()
    }

    mutating func refreshBallPathNow() {
        state.pathBall = state.ball
        ballPath = BallPhysics.path(state.ball, duration: MatchEngine.pathDuration,
                                    interval: MatchEngine.pathInterval, weather: weather)
    }

    private func isGoalward(_ v: Vec3, team: Int) -> Bool {
        let goal = targetGoal(team)
        let to = goal - ballXY
        return to.length < 20 && v.xy.normalized.dot(to.normalized) > 0.85
    }

    private mutating func registerShot(_ i: Int, velocity: Vec3, penalty: Bool) {
        let team = state.players[i].team
        let xg = penalty ? 0.76 : expectedGoal(from: ballXY, team: team)
        // Would it hit the target if nobody got in the way?
        var onTarget = false
        let goalX = Pitch.halfLength * direction(team)
        var probe = state.ball
        var contacts: [BallContact] = []
        for _ in 0..<150 {
            let before = probe.pos
            BallPhysics.step(&probe, dt: 0.02, weather: weather, contacts: &contacts)
            if (before.x - goalX) * (probe.pos.x - goalX) <= 0, before.x != probe.pos.x {
                let t = (goalX - before.x) / (probe.pos.x - before.x)
                let y = before.y + (probe.pos.y - before.y) * t
                let z = before.z + (probe.pos.z - before.z) * t
                onTarget = abs(y) < Pitch.goalHalfWidth && z < Pitch.goalHeight
                break
            }
            if probe.vel.length < 0.5 { break }
        }
        state.players[i].stats.shots += 1
        state.teams[team].stats.shots += 1
        state.teams[team].stats.xg += xg
        if onTarget {
            state.players[i].stats.shotsOnTarget += 1
            state.teams[team].stats.shotsOnTarget += 1
        }
        state.shots.append(ShotRecord(team: team, player: state.players[i].playerID, position: ballXY, xg: xg,
                                      onTarget: onTarget, goal: false, minute: state.minute))
        state.lastKickWasShot = true
        state.shotTeam = team
        state.shotTimer = 1.6
        state.passer = nil
        addRating(i, onTarget ? 0.1 : -0.03, onTarget ? .shotOnTarget : .shotOff)
        emit(.shot(player: i, xg: xg, onTarget: onTarget))
    }

    /// Chance of scoring from a position, from distance and the angle the goal offers.
    func expectedGoal(from p: Vec2, team: Int) -> Double {
        let goalX = Pitch.halfLength * direction(team)
        let a = Vec2(goalX, Pitch.goalHalfWidth) - p
        let b = Vec2(goalX, -Pitch.goalHalfWidth) - p
        let angle = abs(angleDelta(a.angle, b.angle))
        let distance = p.distance(to: Vec2(goalX, 0))
        return clamp(0.75 * pow(angle, 1.2) * exp(-distance / 28), 0.01, 0.92)
    }

    func nearestOpponent(to point: Vec2, team: Int) -> (Int, Double)? {
        var best: (Int, Double)?
        for j in state.teams[1 - team].squad where state.players[j].onPitch {
            let d = state.players[j].pos.distance(to: point)
            if best == nil || d < best!.1 { best = (j, d) }
        }
        return best
    }

    /// 1 with nobody near, rising to about 1.6 with a defender on top of the player.
    func pressure(on i: Int) -> Double {
        guard let (_, d) = nearestOpponent(to: state.players[i].pos, team: state.players[i].team) else { return 1 }
        return 1 + 0.6 * unlerp(3.2, 0.8, d)
    }

    /// Works out the velocity the ball leaves with: the intention, bent by what the player is capable of.
    func computeKick(_ i: Int, _ intent: KickIntent) -> KickOutcome {
        var rng = state.random.fork(UInt64(state.tick) &* 31 &+ UInt64(i))
        let p = state.players[i]
        let team = p.team
        let origin = ballXY
        let a = p.attributes
        let fx = p.effects
        let tired = 1 + fatigue(i) * 0.5
        let press = pressure(on: i)

        func sigma(_ skill: Double, wide: Double, tight: Double, direction: Vec2) -> Double {
            let body = 1 + 0.5 * abs(angleDelta(p.facing, direction.angle)) / .pi
            let composure = lerp(1.15, 0.9, Double(a.composure) / 99)
            return lerp(wide, tight, clamp(skill, 0, 1)) * tired * (1 + (press - 1) * composure) * body
        }

        // A goal kick played softly is just a pass.
        let kind: KickKind = intent.kind == .goalKick && intent.power < 0.5 ? .pass : intent.kind
        switch kind {
        case .pass, .throwIn, .lowCross:
            let skill = Double(a.shortPassing) / 99 * (1 + fx.shortPassing)
            var aim = origin + intent.direction * 14
            var receiver: Int?
            if let r = intent.targetIndex, state.players[r].onPitch {
                receiver = r
                let q = state.players[r]
                let d0 = q.pos.distance(to: origin)
                let v0 = clamp(BallPhysics.groundSpeed(forDistance: d0, arrivalSpeed: 9.5 + 4 * intent.power, weather: weather), 9, 19)
                aim = q.pos + q.vel * (d0 / v0 * 0.85)
            } else if let point = intent.targetPoint {
                aim = point
            }
            let dist = max(aim.distance(to: origin), 1)
            var speed: Double
            if intent.kind == .lowCross {
                speed = 17
            } else {
                speed = clamp(BallPhysics.groundSpeed(forDistance: dist, arrivalSpeed: 9.5 + 4 * intent.power, weather: weather), 9, 19 + 2 * intent.power)
            }
            if intent.kind == .throwIn { speed = min(speed, 12) }
            var dir = (aim - origin).normalized
            dir = dir.rotated(by: rng.gaussian() * sigma(skill, wide: 0.12, tight: 0.018, direction: dir))
            speed *= 1 + rng.gaussian() * lerp(0.1, 0.025, skill)
            let lift = intent.kind == .throwIn ? 2.6 : 0
            return KickOutcome(velocity: Vec3(dir * speed, lift), spin: 0, receiver: receiver)

        case .through:
            let skill = (Double(a.shortPassing) + Double(a.vision)) / 198 * (1 + fx.shortPassing)
            var aim = intent.targetPoint ?? (origin + intent.direction * 18)
            var receiver = intent.targetIndex
            if intent.targetPoint == nil, let r = intent.targetIndex, state.players[r].onPitch {
                aim = throughPoint(for: r, from: origin, power: intent.power)
            }
            if let r = receiver, !state.players[r].onPitch { receiver = nil }
            let dist = max(aim.distance(to: origin), 1)
            var dir = (aim - origin).normalized
            dir = dir.rotated(by: rng.gaussian() * sigma(skill, wide: 0.13, tight: 0.022, direction: dir))
            if dist > 30 || intent.curl > 0.5 {
                let elevation = 0.5
                var speed = BallPhysics.loftSpeed(forDistance: dist * 0.88, elevation: elevation, weather: weather)
                speed *= 1 + rng.gaussian() * lerp(0.09, 0.03, skill)
                return KickOutcome(velocity: Vec3(dir * (speed * cos(elevation)), speed * sin(elevation)), spin: 0, receiver: receiver)
            }
            var speed = clamp(BallPhysics.groundSpeed(forDistance: dist, arrivalSpeed: 4.5, weather: weather), 8, 21)
            speed *= 1 + rng.gaussian() * lerp(0.1, 0.03, skill)
            return KickOutcome(velocity: Vec3(dir * speed, 0), spin: 0, receiver: receiver)

        case .lob, .cross, .goalKick:
            let skill = Double(a.longPassing) / 99 * (1 + fx.longPassing)
            var aim = intent.targetPoint ?? (origin + intent.direction * (22 + 22 * intent.power))
            var receiver = intent.targetIndex
            if let r = receiver, state.players[r].onPitch {
                if intent.targetPoint == nil {
                    let q = state.players[r]
                    aim = q.pos + q.vel * 1.1
                }
            } else {
                receiver = nil
            }
            let dist = max(aim.distance(to: origin), 3)
            let elevation = intent.kind == .cross ? 0.44 : 0.6
            var dir = (aim - origin).normalized
            dir = dir.rotated(by: rng.gaussian() * sigma(skill, wide: 0.11, tight: 0.022, direction: dir))
            var speed = BallPhysics.loftSpeed(forDistance: dist * 0.93, elevation: elevation, weather: weather)
            speed *= 1 + rng.gaussian() * lerp(0.085, 0.025, skill)
            let spin = intent.kind == .cross ? clamp(-dir.cross(Vec2(direction(team), 0)) * 0.5, -0.5, 0.5) : 0
            return KickOutcome(velocity: Vec3(dir * (speed * cos(elevation)), speed * sin(elevation)), spin: spin, receiver: receiver)

        case .clearance:
            var dir = intent.direction
            if dir == .zero { dir = Vec2(direction(team), origin.y >= 0 ? 0.5 : -0.5).normalized }
            dir = dir.rotated(by: rng.gaussian() * 0.12)
            let speed = lerp(20, 27, Double(a.shotPower) / 99) * rng.double(0.9, 1.05)
            let elevation = 0.66
            return KickOutcome(velocity: Vec3(dir * (speed * cos(elevation)), speed * sin(elevation)), spin: 0, receiver: nil)

        case .header:
            let skill = Double(a.heading) / 99
            let aim = intent.targetPoint ?? (origin + intent.direction * 12)
            var dir = (aim - origin).normalized
            if dir == .zero { dir = Vec2(direction(team), 0) }
            dir = dir.rotated(by: rng.gaussian() * sigma(skill, wide: 0.22, tight: 0.05, direction: dir))
            let speed = lerp(9, 17, intent.power) * lerp(0.85, 1.1, skill)
            // Attacking headers are sent down, clearing ones up.
            let vz = intent.targetIndex == nil && intent.height != nil ? -2.5 : 3.5
            return KickOutcome(velocity: Vec3(dir * speed, vz), spin: 0, receiver: intent.targetIndex)

        case .shot, .finesse, .chip, .penalty, .freeKick:
            let goalX = Pitch.halfLength * direction(team)
            let goalDistance = origin.distance(to: Vec2(goalX, 0))
            let near = goalDistance < 18
            var skill = Double(near ? a.finishing : a.shooting) / 99 * (1 + fx.shotAccuracy)
            if intent.kind == .penalty { skill = (Double(a.finishing) + Double(a.composure)) / 198 }
            if intent.kind == .finesse { skill = min(1, skill * 1.12) }
            let aim = intent.targetPoint ?? Vec2(goalX, 0)
            let dist = max(aim.distance(to: origin), 2)
            var dir = (aim - origin).normalized

            if intent.kind == .chip {
                let elevation = 0.78
                dir = dir.rotated(by: rng.gaussian() * sigma(skill, wide: 0.1, tight: 0.03, direction: dir))
                var speed = BallPhysics.loftSpeed(forDistance: dist * 0.96, elevation: elevation, weather: weather)
                speed *= 1 + rng.gaussian() * lerp(0.08, 0.025, skill)
                return KickOutcome(velocity: Vec3(dir * (speed * cos(elevation)), speed * sin(elevation)), spin: 0, receiver: nil)
            }

            let maxPower = lerp(26, 34, Double(a.shotPower) / 99) * (1 + fx.shotPower)
            var speed = lerp(17, maxPower, pow(clamp(intent.power, 0, 1), 0.8))
            var spin = intent.curl
            if intent.kind == .finesse {
                speed *= 0.8
                if spin == 0 {
                    // Curl it in from outside the far post.
                    let side: Double = aim.y >= origin.y ? 1 : -1
                    spin = -side * direction(team) * 0.85
                    dir = dir.rotated(by: -spin * 0.075)
                }
            } else if spin != 0 {
                dir = dir.rotated(by: -spin * 0.085 * min(1, dist / 25))
            }
            let wantedHeight = intent.height ?? lerp(0.3, 2.0, unlerp(0.25, 0.85, intent.power))
            var elevation = MatchEngine.elevation(distance: dist, speed: speed, height: wantedHeight)
            // Leaning back on a full-blooded strike sends it higher.
            let overhit = max(0, intent.power - 0.88) * 0.9
            let s = sigma(skill, wide: 0.105, tight: 0.022, direction: dir) * (intent.kind == .penalty ? 0.6 : 1)
            dir = dir.rotated(by: rng.gaussian() * s)
            elevation += abs(rng.gaussian()) * s * 0.55 * (0.4 + intent.power) + overhit * 0.12 + rng.gaussian() * s * 0.25
            elevation = clamp(elevation, 0, 0.8)
            speed *= 1 + rng.gaussian() * 0.03
            return KickOutcome(velocity: Vec3(dir * (speed * cos(elevation)), speed * sin(elevation)), spin: spin, receiver: nil)
        }
    }

    /// Elevation that makes a ball struck at `speed` pass `height` after `distance` metres.
    static func elevation(distance: Double, speed: Double, height: Double) -> Double {
        var lo = 0.0, hi = 0.7
        for _ in 0..<11 {
            let mid = (lo + hi) / 2
            if heightAt(distance: distance, speed: speed, elevation: mid) < height { lo = mid } else { hi = mid }
        }
        return (lo + hi) / 2
    }

    private static func heightAt(distance: Double, speed: Double, elevation: Double) -> Double {
        var x = 0.0, z = Pitch.ballRadius
        var vx = cos(elevation) * speed, vz = sin(elevation) * speed
        let dt = 0.01
        var n = 0
        while x < distance, n < 500 {
            let v = (vx * vx + vz * vz).squareRoot()
            vx += -BallPhysics.airDrag * v * vx * dt
            vz += (-BallPhysics.gravity - BallPhysics.airDrag * v * vz) * dt
            x += vx * dt
            z += vz * dt
            if z < Pitch.ballRadius {
                z = Pitch.ballRadius
                vz = 0
            }
            if vx < 0.5 { break }
            n += 1
        }
        return z
    }

    /// Where to put a through ball for a runner: in front of him, towards goal, into space.
    func throughPoint(for r: Int, from origin: Vec2, power: Double) -> Vec2 {
        let q = state.players[r]
        let attack = Vec2(direction(q.team), 0)
        let run = q.vel.length > 1.5 ? q.vel.normalized : attack
        let dir = (run * 0.55 + attack * 0.75).normalized
        let lead = 7 + 9 * power + q.vel.length * 0.7
        var point = q.pos + dir * lead
        point.x = clamp(point.x, -Pitch.halfLength + 4, Pitch.halfLength - 4)
        point.y = clamp(point.y, -Pitch.halfWidth + 2, Pitch.halfWidth - 2)
        return point
    }

    /// What a player does with a ball arriving at head height when nobody told him. Nil means he takes it down.
    func headerIntent(_ i: Int) -> KickIntent? {
        let p = state.players[i]
        let team = p.team
        let goal = targetGoal(team)
        let toGoal = goal - p.pos
        if toGoal.length < 15 {
            // Attack it: towards a corner of the goal.
            var rng = state.random.fork(UInt64(state.tick) &+ 77)
            let aim = Vec2(goal.x, rng.double(-3, 3))
            var intent = KickIntent(kind: .header, direction: (aim - p.pos).normalized, power: 0.9, targetPoint: aim)
            intent.height = 1
            return intent
        }
        let challenger = nearestOpponent(to: p.pos, team: team)?.1 ?? 20
        if relX(p.pos, team: team) < -26, challenger < 6 {
            // Defending with company: get it away.
            let out = Vec2(direction(team), p.pos.y >= 0 ? 0.6 : -0.6).normalized
            return KickIntent(kind: .header, direction: out, power: 0.8)
        }
        guard challenger < 2.2 else { return nil }
        // Contested: nod it to the nearest free team-mate.
        var best: Int?
        var bestScore = -1e9
        for j in onPitch(team) where j != i && state.players[j].slot != 0 {
            let q = state.players[j]
            let d = q.pos.distance(to: p.pos)
            guard d > 3, d < 16 else { continue }
            let space = nearestOpponent(to: q.pos, team: team)?.1 ?? 10
            let score = space * 1.2 + (relX(q.pos, team: team) - relX(p.pos, team: team)) * 0.3 - d * 0.2
            if score > bestScore {
                bestScore = score
                best = j
            }
        }
        if let j = best {
            return KickIntent(kind: .header, direction: (state.players[j].pos - p.pos).normalized, power: 0.35,
                              targetIndex: j, targetPoint: state.players[j].pos)
        }
        return KickIntent(kind: .header, direction: Vec2(direction(team), 0), power: 0.6)
    }

    // MARK: - Interception

    /// Earliest moment `i` can get to the ball on its current path, and where. Nil when he cannot within the horizon.
    func interception(by i: Int, reaction: Double = 0.1) -> (time: Double, point: Vec2)? {
        guard !ballPath.isEmpty else { return nil }
        let p = state.players[i]
        let speed = topSpeed(i) * 0.94
        let head = 2.2
        for (k, sample) in ballPath.enumerated() {
            let t = Double(k) * MatchEngine.pathInterval
            guard sample.pos.z <= head else { continue }
            let point = sample.pos.xy
            guard Pitch.isInside(point, margin: 1.5) else { return nil }
            let needed = p.pos.distance(to: point) - 0.5
            let available = max(0, t - reaction) * speed
            if needed <= available { return (t, point) }
        }
        return nil
    }

    /// Where the ball comes to rest, or leaves the pitch, if nobody gets to it.
    var ballRestPoint: Vec2 {
        ballPath.last?.pos.xy ?? ballXY
    }
}
