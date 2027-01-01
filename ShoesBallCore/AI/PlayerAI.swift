import Foundation

struct PassOption {
    var receiver: Int?
    var kind: KickKind
    var point: Vec2
    var safety: Double
    var value: Double
    var score: Double
}

extension MatchEngine {
    func difficulty(of team: Int) -> Difficulty {
        setup.difficultyFor(team: team, engine: self)
    }

    // MARK: - Per-player thinking

    mutating func thinkPlayers(_ dt: Double) {
        for i in state.players.indices where state.players[i].onPitch {
            if state.players[i].reactionTimer > 0 { state.players[i].reactionTimer -= dt }
            if state.players[i].decisionTimer > 0 { state.players[i].decisionTimer -= dt }
            if isPuppet(i) { continue }
            if state.players[i].slot == 0 {
                thinkKeeper(i, dt)
                continue
            }
            guard !isHuman(i) else { continue }
            guard !state.players[i].isBusy else { continue }
            // A keeper with the ball in his hands is left alone: whoever is near him drops off.
            if let room = keeperRoom, state.players[i].team != room.team {
                let away = state.players[i].pos - room.centre
                if away.length < MatchEngine.keeperRoomRadius + 3 {
                    let out = away.length > 0.1 ? away.normalized : Vec2(direction(room.team), 0)
                    state.players[i].target = Pitch.clampInside(room.centre + out * (MatchEngine.keeperRoomRadius + 4), margin: 1)
                    state.players[i].effort = 0.75
                    state.players[i].faceTarget = room.centre
                    continue
                }
            }

            switch state.players[i].role {
            case .carrier:
                if state.owner == i { thinkCarrier(i) }
            case .chase, .receive:
                chaseBall(i)
            case .press:
                thinkPresser(i)
            default:
                // Anyone the ball falls to deals with it even if the team had other plans for him.
                if state.owner == nil, state.players[i].pos.distance(to: ballXY) < 2.2 {
                    chaseBall(i)
                }
            }
        }
    }

    /// How far opponents keep from a keeper who holds the ball.
    static let keeperRoomRadius = 8.0

    /// The keeper holding the ball in his hands right now, if any.
    var keeperRoom: (team: Int, centre: Vec2)? {
        guard let o = state.owner, state.players[o].slot == 0, state.players[o].action == .hold else { return nil }
        return (state.players[o].team, state.players[o].pos)
    }

    /// Nobody may crowd a keeper who has caught it. Opponents who are too close are moved out, so that
    /// the throw or kick that follows cannot be taken off his fingertips.
    mutating func giveKeeperRoom(_ dt: Double) {
        guard let room = keeperRoom else { return }
        for i in state.players.indices where state.players[i].onPitch && state.players[i].team != room.team {
            let away = state.players[i].pos - room.centre
            let gap = MatchEngine.keeperRoomRadius - away.length
            guard gap > 0 else { continue }
            let out = away.length > 0.1 ? away.normalized : Vec2(direction(room.team), 0)
            state.players[i].pos = Pitch.clampInside(state.players[i].pos + out * min(gap, 9 * dt), margin: 3.5)
        }
    }

    private mutating func chaseBall(_ i: Int) {
        let reaction = state.receiver == i ? 0.05 : difficulty(of: state.players[i].team).reaction * 0.5
        if let hit = interception(by: i, reaction: reaction) {
            state.players[i].target = hit.point
        } else {
            state.players[i].target = Pitch.clampInside(ballRestPoint, margin: 0.5)
        }
        state.players[i].effort = 1
        state.players[i].faceTarget = nil
    }

    // MARK: - Pressing and tackling

    private mutating func thinkPresser(_ i: Int) {
        let p = state.players[i]
        let team = p.team
        let level = difficulty(of: team)
        guard let c = state.owner, state.players[c].team != team else {
            chaseBall(i)
            return
        }
        let carrier = state.players[c]
        let ball = ballXY
        let goalSide = (ownGoal(team) - carrier.pos).normalized
        let distance = p.pos.distance(to: ball)
        let aggression = level.pressAggression * (0.8 + Double(state.teams[team].tactic.pressing) / 250)

        // From distance run to cut him off; up close hold a yard off and wait for the touch.
        let lead = carrier.vel * min(distance / 9, 0.9)
        let dawdling = carrier.vel.length < 1.3 && carrier.action != .kick
        if distance > 5 {
            state.players[i].target = carrier.pos + lead + goalSide * 2.2
            state.players[i].effort = 1
        } else {
            // A carrier who stands over the ball invites the challenge: nobody waits a yard off for ever.
            let keen = clamp(aggression - 0.5, 0, 1)
            let standOff = dawdling ? lerp(1.35, 0.6, keen) : lerp(1.9, 1.1, keen)
            state.players[i].target = carrier.pos + lead * 0.5 + goalSide * standOff
            // Against a man who is going nowhere he goes for the ball itself, whichever side of him it lies:
            // holding station goal side would leave him a stride short of it for as long as the man stood there.
            if dawdling, distance > standOff { state.players[i].target = ball }
            state.players[i].effort = distance > 2.4 ? 0.95 : 0.8
        }
        state.players[i].faceTarget = ball

        guard state.players[i].reactionTimer <= 0, state.restartImmunity <= 0 else { return }
        let gap = carrier.pos.distance(to: ball)
        let reach = distance
        let tackling = Double(p.attributes.tackling) / 99
        // The moment to go in is when the ball is off his foot and within reach.
        if reach < 1.45 {
            // How far the ball is off his foot is judged against how close that carrier keeps it.
            let open = isHuman(c) ? unlerp(0.45, 1.05, gap) : unlerp(0.6, 1.4, gap)
            var urge = open * 0.75 + tackling * 0.12 + (reach < 0.9 ? 0.2 : 0)
            if dawdling { urge += lerp(0.12, 0.5, clamp(aggression - 0.5, 0, 1)) }
            urge *= aggression
            if carrier.action == .shield { urge *= 0.3 }
            if carrier.action == .skill { urge *= 0.5 }
            if state.random.chance(clamp(urge, 0, 0.95) * 2.4 * MatchEngine.dt) {
                startTackle(i, sliding: false)
                state.players[i].reactionTimer = level.reaction * 3 + 0.35
                return
            }
        } else if reach < 3.4, reach > 1.9 {
            // A slide is the last resort: an attacker getting away near goal.
            let nearGoal = relX(ball, team: team) < -22
            let losing = (carrier.vel.length > p.vel.length + 0.4) && goalSide.dot((p.pos - carrier.pos).normalized) < 0.2
            let aggressive = Double(p.attributes.aggression) / 99
            if nearGoal, losing, state.random.chance((0.25 + aggressive * 0.6) * MatchEngine.dt) {
                startTackle(i, sliding: true, towards: ball + carrier.vel * 0.25)
                state.players[i].reactionTimer = level.reaction * 3
            }
        }
    }

    // MARK: - On the ball

    private mutating func thinkCarrier(_ i: Int) {
        let p = state.players[i]
        let team = p.team
        let level = difficulty(of: team)
        let quality = level.decisionQuality
        let tactic = state.teams[team].tactic
        let d = direction(team)
        let ball = ballXY
        let goal = targetGoal(team)
        let goalDistance = ball.distance(to: goal)
        let nearest = nearestOpponent(to: p.pos, team: team)
        let pressured = (nearest?.1 ?? 10) < 2.6

        steerCarrier(i)
        if p.intent != nil { return }
        // A point-blank chance is taken without a second thought.
        let xgNow = shotChance(from: ball, team: team)
        let instinct = goalDistance < 11 && xgNow > 0.2
        guard p.decisionTimer <= 0 || instinct || (pressured && p.decisionTimer < 0.12) else { return }

        let composure = Double(p.attributes.composure) / 99
        var interval = lerp(0.5, 0.2, composure) * lerp(1.3, 0.8, quality) * lerp(1.25, 0.75, Double(tactic.tempo) / 100)
        if pressured { interval *= 0.6 }
        state.players[i].decisionTimer = interval

        func noise() -> Double { state.random.gaussian() * (1 - quality) * 0.07 }
        let here = zoneValue(ball, team: team)
        let lossCost = 0.05 + zoneValue(ball, team: 1 - team) * 0.9

        // Shot.
        var shotScore = -1.0
        if goalDistance < 33, relX(ball, team: team) > 14 {
            shotScore = xgNow * 1.6 + (xgNow > 0.04 ? 0.1 : 0) + noise()
            if state.teams[team].requestKind == .shot, state.teams[team].requestTimer > 0 { shotScore += 0.1 }
            if goalDistance > 25 { shotScore -= 0.04 }
        }

        // Pass.
        // Going long is for when he is being closed down in his own half, or for teams told to play direct.
        let mayGoLong = (pressured && relX(ball, team: team) < 5) || tactic.tempo >= 75
        let option = bestPass(for: i, minDistance: 3.5, maxDistance: 58, allowLob: mayGoLong, forRestart: false)
        var passScore = -1.0
        if let o = option {
            passScore = o.score + noise()
            // Quick, direct teams value ground gained; patient ones value the safe ball.
            let gain = relX(o.point, team: team) - relX(ball, team: team)
            passScore += gain * 0.004 * Double(tactic.tempo) / 50
            let closing = nearest?.1 ?? 10
            passScore += 0.05 * unlerp(6, 2, closing)
        }

        // Carry it.
        var dribbleScore = -1.0
        var dribbleDir = Vec2(d, 0)
        var dribbleSpace = 0.0
        let dribbling = Double(p.attributes.dribbling) / 99
        let angles: [Double] = [0, 0.5, -0.5, 1.0, -1.0, 1.6, -1.6, 2.6, -2.6]
        let toGoal = (goal - ball).normalized
        for a in angles {
            let dir = toGoal.rotated(by: a)
            let free = freeDistance(from: ball, direction: dir, team: team)
            let step = min(free, 7.0)
            let spot = ball + dir * step
            guard Pitch.isInside(spot, margin: -1.5) else { continue }
            let keep = unlerp(1.2, 5.5, free) * (0.75 + dribbling * 0.25)
            var s = keep * zoneValue(spot, team: team) - (1 - keep) * lossCost * 0.6 + 0.012
            if abs(a) > 2 { s -= 0.03 }
            s += noise()
            if s > dribbleScore {
                dribbleScore = s
                dribbleDir = dir
                dribbleSpace = free
            }
        }
        dribbleScore -= (here * 0.08)

        // Under real pressure near our own goal: get rid.
        if pressured, relX(ball, team: team) < -34, passScore < 0.0 {
            var out = Vec2(d, ball.y >= 0 ? 0.55 : -0.55).normalized
            // Deep in the area with a man on his back, a defender takes no risks and concedes the corner.
            if relX(ball, team: team) < -44, abs(ball.y) > 6, state.random.chance(0.45) {
                out = Vec2(-d * 0.8, ball.y >= 0 ? 1 : -1).normalized
            }
            requestKick(i, KickIntent(kind: .clearance, direction: out, power: 0.8))
            return
        }

        if shotScore >= passScore, shotScore >= dribbleScore, shotScore > 0.12 {
            requestKick(i, aiShot(i))
            return
        }
        if let o = option, passScore >= dribbleScore, passScore > -0.02 {
            var intent = KickIntent(kind: o.kind, direction: (o.point - ball).normalized, power: o.kind == .pass ? 0.25 : 0.6,
                                    targetIndex: o.receiver, targetPoint: o.kind == .pass ? nil : o.point)
            if o.kind == .through, ball.distance(to: o.point) > 30 { intent.curl = 1 }
            requestKick(i, intent)
            state.teams[team].requestedReceiver = nil
            return
        }

        // Dribble: sprint into open grass, keep it tighter with a defender close.
        var effort = dribbleSpace > 8 ? 0.95 : (dribbleSpace > 4 ? 0.78 : 0.6)
        if relX(ball, team: team) < -25, !pressured { effort = min(effort, 0.7) }
        state.players[i].carry = dribbleDir * effort
        steerCarrier(i)

        // Better players try something when a defender squares up.
        if let (j, dist) = nearest, dist < 2.3, dist > 1.1, state.players[i].action == .none,
           state.random.chance(0.02 + dribbling * 0.05 * quality) {
            let away = (p.pos - state.players[j].pos).normalized
            let side = dribbleDir.cross(away) >= 0 ? 1.0 : -1.0
            performSkill(i, direction: dribbleDir.rotated(by: side * 0.9))
        }
    }

    /// Keeps the carrier on the ball: he runs where he wants to take it, but goes to meet it when it is off his foot.
    private mutating func steerCarrier(_ i: Int) {
        let p = state.players[i]
        let ball = ballXY
        let carry = p.carry
        if p.pos.distance(to: ball) > 0.72 {
            state.players[i].target = ball + state.ball.vel.xy * 0.12
            state.players[i].effort = max(carry.length, 0.62)
        } else if carry.length > 0.05 {
            state.players[i].target = Pitch.clampInside(p.pos + carry.normalized * 9, margin: -0.5)
            state.players[i].effort = carry.length
        } else {
            state.players[i].target = p.pos
            state.players[i].effort = 0
        }
        state.players[i].faceTarget = nil
    }

    /// Distance along a direction before an opponent could step in.
    func freeDistance(from origin: Vec2, direction dir: Vec2, team: Int) -> Double {
        var free = 14.0
        for j in state.teams[1 - team].squad where state.players[j].onPitch {
            let rel = state.players[j].pos - origin
            let along = rel.dot(dir)
            guard along > -0.5, along < 14 else { continue }
            let across = abs(rel.cross(dir))
            // An opponent covers ground sideways while the carrier runs at him.
            if across < 1.2 + along * 0.45 {
                free = min(free, max(0, along - across * 0.5))
            }
        }
        return free
    }

    /// Expected goal with the bodies in the way taken into account.
    func shotChance(from ball: Vec2, team: Int) -> Double {
        var xg = expectedGoal(from: ball, team: team)
        let goal = targetGoal(team)
        for j in state.teams[1 - team].squad where state.players[j].onPitch && state.players[j].slot != 0 {
            let (dist, t) = distanceToSegment(state.players[j].pos, ball, goal)
            if dist < 1.0, t > 0.02, t < 0.6 { xg *= 0.55 }
        }
        return xg
    }

    private mutating func aiShot(_ i: Int) -> KickIntent {
        let p = state.players[i]
        let team = p.team
        let goal = targetGoal(team)
        let ball = ballXY
        let distance = ball.distance(to: goal)
        let finishing = Double(p.attributes.finishing) / 99
        let keeperPos = keeper(1 - team).map { state.players[$0].pos } ?? goal

        // Keeper well off his line: lift it over him.
        if keeperPos.distance(to: goal) > 7.5, distance > 14, distance < 30, keeperPos.distance(to: ball) > 5 {
            return KickIntent(kind: .chip, direction: (goal - ball).normalized, power: 0.5, targetPoint: goal + Vec2(-direction(team) * 0.5, 0))
        }
        let margin = lerp(1.35, 0.55, finishing)
        let side: Double = keeperPos.y > 0 ? -1 : (keeperPos.y < 0 ? 1 : (state.random.chance(0.5) ? 1 : -1))
        // Not every shot goes for the far corner; lesser finishers play safer.
        let width = state.random.chance(0.75) ? (Pitch.goalHalfWidth - margin) : state.random.double(0.6, 2.4)
        let aim = Vec2(goal.x, side * width)
        let kind: KickKind = distance > 13 && distance < 23 && state.random.chance(0.2 + finishing * 0.15) ? .finesse : .shot
        var intent = KickIntent(kind: kind, direction: (aim - ball).normalized,
                                power: lerp(0.42, 0.86, unlerp(7, 28, distance)), targetPoint: aim)
        intent.height = state.random.double(0.25, distance < 10 ? 1.1 : 1.9)
        return intent
    }

    // MARK: - Passing options

    /// The pass the player would most like to play, if any is worth playing.
    func bestPass(for i: Int, minDistance: Double, maxDistance: Double, allowLob: Bool, forRestart: Bool) -> PassOption? {
        let p = state.players[i]
        let team = p.team
        let origin = ballXY
        let d = direction(team)
        let a = p.attributes
        let shortSkill = Double(a.shortPassing) / 99
        let longSkill = Double(a.longPassing) / 99
        let vision = Double(a.vision) / 99
        let offside = state.teams[team].offsideLine
        let exempt = forRestart && (state.lastRestartKind == .throwIn || state.lastRestartKind == .goalKick || state.lastRestartKind == .corner)
        let lossCost = 0.05 + zoneValue(origin, team: 1 - team) * 0.9
        let opponents = state.teams[1 - team].squad.filter { state.players[$0].onPitch }
        let request = state.teams[team].requestTimer > 0 ? state.teams[team].requestedReceiver : nil
        let attackingThird = relX(origin, team: team) > 22

        var best: PassOption?
        func consider(_ o: PassOption) {
            if best == nil || o.score > best!.score { best = o }
        }

        for j in state.teams[team].squad where j != i && state.players[j].onPitch {
            let q = state.players[j]
            if q.action == .down { continue }
            let to = q.pos - origin
            let dist = to.length
            guard dist >= minDistance, dist <= maxDistance else { continue }
            let rel = relX(q.pos, team: team)
            let isOffside = setup.rules.offside && !exempt && rel > offside + 0.3
            // Limited vision misses the far options.
            if dist > 16 + vision * 40 { continue }

            var space = 20.0
            var lane = 20.0
            for o in opponents {
                let op = state.players[o].pos
                space = min(space, op.distance(to: q.pos))
                let (across, t) = distanceToSegment(op, origin, q.pos)
                let ballTime = t * dist / 14
                let reach = 0.7 + max(0, ballTime - 0.22) * 5.5
                lane = min(lane, across - reach)
            }
            var value = zoneValue(q.pos, team: team)
            if q.slot == 0 { value -= 0.04 }
            if state.passer == nil, state.previousTouch == j { value -= 0.02 }
            if request == j { value += 0.15 }

            if !isOffside {
                var safe = unlerp(-1.2, 1.6, lane)
                safe *= 0.55 + 0.45 * unlerp(0.6, 3.2, space)
                safe *= lerp(0.82, 1.0, shortSkill)
                safe *= 1 - unlerp(22, 48, dist) * 0.4
                let kind: KickKind = state.lastRestartKind == .throwIn && forRestart ? .throwIn : .pass
                consider(PassOption(receiver: j, kind: kind, point: q.pos, safety: safe, value: value,
                                    score: safe * value - (1 - safe) * lossCost))

                if allowLob, safe < 0.3, dist > 20 {
                    // Going long is a gamble: it is only worth it when the ground route is shut.
                    let inBox = Pitch.isInPenaltyArea(q.pos, goalSide: d)
                    let crossing = attackingThird && abs(origin.y) > 13 && inBox
                    var lofted = lerp(0.26, 0.6, longSkill) * (0.45 + 0.55 * unlerp(1.0, 5.0, space))
                    lofted *= 1 - unlerp(35, 60, dist) * 0.35
                    let v = value + (crossing ? 0.06 : -0.015)
                    consider(PassOption(receiver: j, kind: crossing ? .cross : .lob, point: q.pos, safety: lofted, value: v,
                                        score: lofted * v - (1 - lofted) * lossCost))
                }
            }

            // Ball into the space in front of a runner.
            let forward = q.vel.x * d
            if !forRestart, q.slot != 0, (q.role == .run || forward > 2.6), rel <= offside + 0.3 || !setup.rules.offside, rel > relX(origin, team: team) - 6 {
                let point = throughPoint(for: j, from: origin, power: 0.45)
                guard Pitch.isInside(point, margin: -2) else { continue }
                let runner = q.pos.distance(to: point) / max(topSpeed(j), 1)
                var rival = 99.0
                for o in opponents {
                    let op = state.players[o]
                    rival = min(rival, op.pos.distance(to: point) / 7.6 + 0.25)
                    let (across, t) = distanceToSegment(op.pos, origin, point)
                    if across < 1.0 + t * 1.5, t < 0.9 { rival = min(rival, 0) }
                }
                let ballTime = origin.distance(to: point) / 13
                if runner < rival - 0.3, runner < ballTime + 1.3, origin.distance(to: point) < 34 {
                    let safe = lerp(0.4, 0.74, (shortSkill + vision) / 2) * unlerp(0, 0.9, rival - runner)
                    let v = zoneValue(point, team: team) + 0.06 + (request == j ? 0.15 : 0)
                    consider(PassOption(receiver: j, kind: .through, point: point, safety: safe, value: v,
                                        score: safe * v - (1 - safe) * lossCost * 0.7))
                }
            }
        }
        return best
    }

    // MARK: - Skill moves

    /// A skill move costs a moment and asks the nearest defender a question he may or may not answer.
    mutating func performSkill(_ i: Int, direction dir: Vec2) {
        guard state.owner == i, state.players[i].action == .none || state.players[i].action == .shield else { return }
        guard state.players[i].pos.distance(to: ballXY) < 1.3 else { return }
        let p = state.players[i]
        let facing = p.vel.length > 0.8 ? p.vel.normalized : Vec2(angle: p.facing)
        let forward = dir.dot(facing)
        let sideways = dir.cross(facing)
        let nearest = nearestOpponent(to: p.pos, team: p.team)
        let dribbling = Double(p.attributes.dribbling)

        var move: SkillMove
        if forward < -0.5 {
            move = .stop
        } else if abs(sideways) > 0.6 {
            move = .roulette
        } else if let (j, dist) = nearest, dist < 2.0, (state.players[j].pos - p.pos).normalized.dot(facing) > 0.8 {
            move = .nutmeg
            _ = j
        } else {
            move = .stepOver
        }

        let speed = p.vel.length
        switch move {
        case .stop:
            state.players[i].vel = p.vel * 0.1
            state.ball.vel = Vec3(p.vel * 0.1, 0)
            state.ball.pos.xy = p.pos + facing * 0.35
            begin(.skill, for: i, duration: 0.3, direction: dir)
        case .roulette:
            let out = dir.normalized
            state.players[i].vel = out * max(speed * 0.85, 2.5)
            state.ball.vel = Vec3(out * (max(speed * 0.85, 2.5) + 1.4), 0)
            state.ball.pos.xy = p.pos + out * 0.5
            begin(.skill, for: i, duration: 0.45, direction: out)
        case .nutmeg:
            state.ball.vel = Vec3(facing * (max(speed, 3) + 3.4), 0)
            begin(.skill, for: i, duration: 0.3, direction: facing)
        case .stepOver:
            let out = (facing + dir.normalized * 0.6).normalized
            state.ball.vel = Vec3(out * (max(speed, 2.5) + 1.6), 0)
            state.ball.pos.xy = p.pos + out * 0.45
            begin(.skill, for: i, duration: 0.38, direction: out)
        }
        state.players[i].skill = move
        state.players[i].touchCooldown = move == .nutmeg ? 0.3 : 0.14
        state.owner = i
        emit(.skill(player: i, move: move))

        // The defender either buys it or reads it.
        if let (j, dist) = nearest, dist < 3.2 {
            let reading = Double(state.players[j].attributes.marking + state.players[j].attributes.positioning) / 2
            let fooled = 0.45 + (dribbling - reading) / 160
            if state.random.chance(clamp(fooled, 0.12, 0.85)) {
                state.players[j].reactionTimer = max(state.players[j].reactionTimer, 0.55)
                state.players[j].touchCooldown = max(state.players[j].touchCooldown, move == .nutmeg ? 0.5 : 0.3)
                state.players[j].vel = state.players[j].vel * 0.4
                addRating(i, 0.05, .dribble)
            } else {
                state.players[j].reactionTimer = 0
            }
        }
    }
}
