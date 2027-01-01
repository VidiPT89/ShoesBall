import Foundation

private let goalLine = Pitch.halfLength

extension PracticeEngine {
    // MARK: - Passing

    static let passOrigin = Vec2(-6, 0)
    static let passAreaRadius = 4.0
    static let passZoneRadius = 3.0
    private static let passDistances: [Double] = [10, 15, 20, 12, 25, 17, 30, 14, 22, 27]

    mutating func setUpPassing() {
        let n = attempt - 1
        let origin = PracticeEngine.passOrigin
        clearPitch(ball: origin)
        place(cast.user, at: origin, facing: origin + Vec2(1, 0), slot: 7)
        giveBall(to: cast.user)

        let distance = PracticeEngine.passDistances[n % PracticeEngine.passDistances.count] + rng.double(-1.5, 1.5)
        let angle = rng.double(-1.25, 1.25)
        let centre = origin + Vec2(angle: angle, length: distance)
        // Later passes go to a team-mate on the move; beginners only meet two of those.
        let moving = difficulty == .beginner ? n >= 7 && n % 2 == 1 : n >= 3 && n % 2 == 1
        scene.zone = centre
        if moving {
            let across = Vec2(angle: angle).perpendicular
            scene.zoneA = centre - across * 5
            scene.zoneB = centre + across * 5
            scene.zone = scene.zoneA
            scene.zoneSpeed = level([1.5, 2.0, 2.6, 3.2, 3.8])
        }
        let mate = cast.mates[0]
        place(mate, at: scene.zone, facing: origin, slot: 10, puppet: true)
        targets = [
            PracticeTarget(kind: .area, position: origin, radius: PracticeEngine.passAreaRadius),
            PracticeTarget(kind: .zone, position: scene.zone, radius: PracticeEngine.passZoneRadius, points: 100, player: mate),
        ]
        timeLeft = 10
    }

    /// Where the receiving zone will be `time` seconds from now, as it shuttles between its two ends.
    private func zone(after time: Double) -> (centre: Vec2, forward: Bool) {
        var centre = scene.zone, forward = scene.zoneForward
        var left = scene.zoneSpeed * time
        while left > 1e-9 {
            let end = forward ? scene.zoneB : scene.zoneA
            let to = end - centre
            if to.length <= left {
                left -= to.length
                centre = end
                forward.toggle()
                if scene.zoneA == scene.zoneB { break }
            } else {
                centre += to.normalized * left
                left = 0
            }
        }
        return (centre, forward)
    }

    mutating func directPassing() {
        if scene.zoneSpeed > 0 {
            let next = zone(after: PracticeEngine.dt)
            scene.zone = next.centre
            scene.zoneForward = next.forward
            targets[1].position = scene.zone
        }
        let mate = cast.mates[0]
        var target = scene.zone
        var effort = scene.zoneSpeed > 0 ? 0.7 : 0.5
        // He steps onto a pass that will meet his zone, and lets a wayward one go.
        if stage == .flight, let hit = match.interception(by: mate, reaction: 0.05),
           hit.point.distance(to: zone(after: hit.time).centre) <= PracticeEngine.passZoneRadius + 0.5 {
            target = hit.point
            effort = 1
        }
        send(mate, to: target, effort: effort)
    }

    mutating func observePassing(_ events: [MatchEvent]) {
        let mate = cast.mates[0]
        if stage == .ready {
            if kick(by: cast.user, in: events) != nil {
                stage = .flight
                scene.kickTime = stageTime
                stageTime = 0
            } else if match.state.phase != .play {
                fail(.passMissed)
            } else if ball.distance(to: PracticeEngine.passOrigin) > PracticeEngine.passAreaRadius {
                fail(.leftArea)
            } else if timeLeft <= 0 {
                fail(.timeOut)
            }
            return
        }
        if match.state.lastTouch == mate {
            let controlled = match.state.owner == mate
            let off = ball.distance(to: scene.zone)
            let accuracy = 30 * (1 - clamp(off / PracticeEngine.passZoneRadius, 0, 1))
            let speed = 20 * unlerp(6, 2, scene.kickTime)
            let points = (controlled ? 50 : 25) + Int((accuracy + speed).rounded())
            targets[1].isHit = true
            resolve(points, at: ball, controlled ? .passReceived : .passDeflected)
        } else if match.state.phase != .play || stageTime > 5
                    || (stageTime > 0.6 && (ballIsResting || match.state.owner == cast.user)) {
            fail(.passMissed)
        }
    }

    // MARK: - Slalom

    static let slalomTime = 40.0
    static let gatePoints = 50
    static let lostBallPenalty = 20
    static let skippedGatePenalty = 30
    static let slalomStart = Vec2(-40, 0)

    mutating func setUpSlalom() {
        let start = PracticeEngine.slalomStart
        clearPitch(ball: start)
        place(cast.user, at: start, facing: start + Vec2(1, 0), slot: 7)
        giveBall(to: cast.user)
        let mirror: Double = rng.chance(0.5) ? 1 : -1
        var gates: [PracticeTarget] = []
        var previous = start
        for k in 0..<8 {
            let centre = Vec2(-30 + 9.5 * Double(k) + rng.double(-1, 1), mirror * (k % 2 == 0 ? 6 : -6) + rng.double(-1, 1))
            var gate = PracticeTarget(kind: .gate, position: centre, radius: 1.8, points: PracticeEngine.gatePoints)
            gate.angle = (centre - previous).angle
            gate.isActive = k == 0
            gates.append(gate)
            previous = centre
        }
        targets = gates
        timeLeft = PracticeEngine.slalomTime
    }

    private mutating func penalise(_ points: Int, _ outcome: PracticeOutcome) {
        let taken = min(points, score)
        score -= taken
        lastOutcome = outcome
        pending.append(.penalty(points: taken, outcome: outcome))
    }

    mutating func observeSlalom() {
        if match.state.phase != .play {
            // Ran it out of play: back to the last gate taken.
            if !scene.ballLost { penalise(PracticeEngine.lostBallPenalty, .ballLost) }
            scene.ballLost = false
            let back = scene.nextGate > 0 ? targets[scene.nextGate - 1].position : PracticeEngine.slalomStart
            match.state.players[cast.user].pos = back
            match.state.players[cast.user].vel = .zero
            match.state.players[cast.user].action = .none
            giveBall(to: cast.user)
        }
        let gap = userPos.distance(to: ball)
        if gap > 3, !scene.ballLost {
            scene.ballLost = true
            penalise(PracticeEngine.lostBallPenalty, .ballLost)
        } else if gap < 1.5 {
            scene.ballLost = false
        }
        if gap <= 3, let j = (scene.nextGate..<targets.count).first(where: { ball.distance(to: targets[$0].position) <= targets[$0].radius }) {
            targets[j].isHit = true
            targets[j].isActive = false
            score += PracticeEngine.gatePoints
            lastOutcome = .gate
            pending.append(.scored(points: PracticeEngine.gatePoints, at: targets[j].position, outcome: .gate))
            // Gates run past are gone for good, and cost more than the next one pays.
            for k in scene.nextGate..<j {
                targets[k].isMissed = true
                targets[k].isActive = false
                penalise(PracticeEngine.skippedGatePenalty, .gateSkipped)
            }
            scene.nextGate = j + 1
            if scene.nextGate < targets.count { targets[scene.nextGate].isActive = true }
        }
        if scene.nextGate >= targets.count {
            // The clock only pays for gates that were actually taken.
            let taken = Double(targets.filter(\.isHit).count) / Double(targets.count)
            let bonus = Int((min(200, timeLeft * 8) * taken).rounded())
            score += bonus
            pending.append(.scored(points: bonus, at: ball, outcome: .courseCompleted))
            results = [score]
            finish()
        } else if timeLeft <= 0 {
            results = [score]
            pending.append(.missed(.timeOut))
            finish()
        }
    }

    // MARK: - Shooting

    static let shootAreaRadius = 5.0
    /// Distance from the goal line and offset from the middle of each shooting spot.
    private static let shootSpots: [(Double, Double)] = [(18, 0), (19, -9), (19, 9), (17, -4), (17, 4),
                                                         (21, -14), (21, 14), (22, 0), (20, -6), (20, 6)]

    /// The four corners of the goal the user shoots at, drawn in the goal mouth.
    static func goalZones() -> [PracticeTarget] {
        let half = 0.9, rise = Pitch.goalHeight / 4
        var zones: [PracticeTarget] = []
        for top in [true, false] {
            for side in [1.0, -1.0] {
                var z = PracticeTarget(kind: .goalZone, position: Vec2(goalLine, side * (Pitch.goalHalfWidth - half)), radius: half)
                z.height = top ? 3 * rise : rise
                z.rise = rise
                z.points = top ? 100 : 80
                zones.append(z)
            }
        }
        return zones
    }

    /// What a goal is worth from where it crossed the line.
    static func goalPoints(y: Double, z: Double) -> (points: Int, outcome: PracticeOutcome) {
        guard abs(y) >= Pitch.goalHalfWidth - 1.8 else { return (50, .goal) }
        return z >= Pitch.goalHeight / 2 ? (100, .goalTopCorner) : (80, .goalLowCorner)
    }

    mutating func setUpShooting() {
        let n = attempt - 1
        let entry = PracticeEngine.shootSpots[n % PracticeEngine.shootSpots.count]
        let spot = Vec2(goalLine - entry.0 + rng.double(-1, 1), entry.1 + rng.double(-1, 1))
        let goal = Vec2(goalLine, 0)
        scene.spot = spot
        clearPitch(ball: spot)
        place(cast.user, at: spot - (goal - spot).normalized * 0.4, facing: goal, slot: 9)
        giveBall(to: cast.user)
        place(cast.awayKeeper, at: match.keeperHome(team: 1, ball: spot), facing: spot, slot: 0)
        targets = PracticeEngine.goalZones() + [PracticeTarget(kind: .area, position: spot, radius: PracticeEngine.shootAreaRadius)]
        timeLeft = 10
    }

    /// Shots and free kicks end the same way: a goal, a save, or nothing.
    mutating func observeShooting(_ events: [MatchEvent]) {
        for e in events {
            switch e {
            case .goal(let team, _, _, _, _):
                guard team == 0 else {
                    fail(.goalConceded)
                    return
                }
                let mouth = scene.crossing ?? Vec2(match.state.ball.pos.y, match.state.ball.pos.z)
                let worth = PracticeEngine.goalPoints(y: mouth.x, z: mouth.y)
                if let i = targets.firstIndex(where: { $0.kind == .goalZone && abs($0.position.y - mouth.x) <= $0.radius && abs($0.height - mouth.y) <= $0.rise + 0.01 }) {
                    targets[i].isHit = true
                }
                resolve(worth.points, at: Vec2(goalLine, mouth.x), worth.outcome)
                return
            case .save(let keeper, _, _) where keeper == cast.awayKeeper:
                resolve(20, at: ball, .saved)
                return
            default:
                break
            }
        }
        if stage == .ready {
            if kick(by: cast.user, in: events) != nil {
                stage = .flight
                stageTime = 0
            } else if kind == .shooting, match.state.owner == cast.user, ball.distance(to: scene.spot) > PracticeEngine.shootAreaRadius {
                fail(.leftArea)
            } else if kind == .shooting, match.state.phase != .play {
                fail(.offTarget)
            } else if timeLeft <= 0 {
                // A dead ball left alone long enough would be taken by the engine itself.
                match.state.restart?.elapsed = 0
                fail(.timeOut)
            }
            return
        }
        let last = match.state.lastTouch
        let offWall = last.map { cast.rivals.contains($0) } ?? false
        if match.state.phase != .play || stageTime > 4 || match.state.owner == cast.awayKeeper
            || (stageTime > 0.6 && (ballIsResting || match.state.owner == cast.user)) {
            fail(offWall ? .blocked : .offTarget)
        }
    }

    // MARK: - Free play

    /// The user with the ball some way out, a team-mate to play off and a keeper to beat. Nothing is asked of him.
    mutating func setUpFreePlay() {
        let goal = Vec2(goalLine, 0)
        let spot = Vec2(goalLine - rng.double(24, 34), rng.double(-14, 14))
        scene.spot = spot
        clearPitch(ball: spot)
        place(cast.user, at: spot - (goal - spot).normalized * 0.4, facing: goal, slot: 9)
        giveBall(to: cast.user)
        place(cast.mates[0], at: Vec2(goalLine - 18, spot.y > 0 ? -11 : 11), facing: goal, slot: 10)
        place(cast.awayKeeper, at: match.keeperHome(team: 1, ball: spot), facing: spot, slot: 0)
        targets = []
        timeLeft = 0
    }

    /// Goals are counted; a ball out of play or in the keeper's hands simply comes back for another go.
    mutating func observeFreePlay(_ events: [MatchEvent]) {
        for e in events {
            if case .goal(let team, _, _, _, _) = e {
                if team == 0 {
                    resolve(1, at: Vec2(goalLine, match.state.ball.pos.y), .goal)
                } else {
                    fail(.goalConceded)
                }
                return
            }
        }
        if match.state.owner == cast.awayKeeper {
            fail(.saved)
        } else if match.state.phase != .play {
            fail(.offTarget)
        }
    }

    // MARK: - Free kicks

    /// Distance to the middle of the goal and offset from the middle of the pitch.
    private static let freeKickSpots: [(Double, Double)] = [(20, 0), (23, -7), (19, 6), (26, 9), (22, -12), (28, -3), (18, -5), (25, 12)]

    mutating func setUpFreeKick() {
        let n = attempt - 1
        let entry = PracticeEngine.freeKickSpots[n % PracticeEngine.freeKickSpots.count]
        let y = entry.1 + rng.double(-1, 1)
        let spot = Vec2(goalLine - (entry.0 * entry.0 - y * y).squareRoot(), y)
        let goal = Vec2(goalLine, 0)
        let toGoal = (goal - spot).normalized
        scene.spot = spot
        clearPitch(ball: spot)
        place(cast.user, at: spot - toGoal * 0.55, facing: spot, slot: 9)
        place(cast.awayKeeper, at: match.keeperHome(team: 1, ball: spot), facing: spot, slot: 0)

        // The wall stands where the engine's own would: ten yards off, covering the near post.
        let count = entry.0 < 24 ? 4 : 3
        let centre = spot + toGoal * Pitch.freeKickDistance
        let across = toGoal.perpendicular
        let nearSide: Double = spot.y >= 0 ? 1 : -1
        let shift = across.y * nearSide >= 0 ? 1.0 : -1.0
        var wall: [Int] = []
        for k in 0..<count {
            let i = cast.rivals[k + 1]
            let offset = (Double(k) - Double(count - 1) / 2) * 0.62 + shift * 0.5
            place(i, at: centre + across * offset, facing: spot, slot: k + 1, puppet: true)
            match.state.players[i].role = .wall
            wall.append(i)
        }

        // Taken as a real free kick, so the engine's own aiming, height and curl controls apply.
        var restart = Restart(kind: .freeKick, team: 0, spot: spot, taker: cast.user)
        restart.aim = Vec2(0, 0.3)
        restart.wall = wall
        match.state.restart = restart
        match.state.phase = .restart
        match.state.possessionTeam = 0
        match.state.lastRestartKind = .freeKick
        match.state.firstTouchAfterRestart = true
        match.state.players[cast.user].role = .restart
        targets = PracticeEngine.goalZones() + [PracticeTarget(kind: .marker, position: spot, radius: 0.6)]
        timeLeft = 12
    }

    // MARK: - Crossing

    static let crossZone = Vec2(goalLine - 9, 0)
    static let crossZoneRadius = 7.5

    mutating func setUpCrossing() {
        // Alternate wings, so both feet get their turn.
        let side: Double = attempt % 2 == 1 ? 1 : -1
        scene.side = side
        let start = Vec2(22 + rng.double(0, 4), side * (28 + rng.double(-2, 2)))
        clearPitch(ball: start)
        place(cast.user, at: start, facing: start + Vec2(1, 0), slot: 8)
        giveBall(to: cast.user)
        let mate = cast.mates[0]
        place(mate, at: Vec2(30, -side * 7), facing: Vec2(goalLine, 0), slot: 10, puppet: true)
        place(cast.awayKeeper, at: match.keeperHome(team: 1, ball: start), facing: start, slot: 0)
        targets = [PracticeTarget(kind: .zone, position: PracticeEngine.crossZone, radius: PracticeEngine.crossZoneRadius, points: 100),
                   PracticeTarget(kind: .marker, position: match.state.players[mate].pos, radius: 1.2, player: mate)]
        timeLeft = 12
    }

    mutating func directCrossing() {
        let mate = cast.mates[0]
        targets[1].position = match.state.players[mate].pos
        if stage == .ready {
            // He times his run to arrive in the box as the winger gets level with it.
            send(mate, to: Vec2(goalLine - 9, -scene.side * 2.5), effort: 0.85)
            return
        }
        if match.state.owner == mate {
            // Brought it down instead of heading it: finish across the keeper.
            if match.state.players[mate].intent == nil, match.state.players[mate].action == .none {
                let keeperY = match.state.players[cast.awayKeeper].pos.y
                let aim = Vec2(goalLine, keeperY > 0 ? -2.6 : 2.6)
                var intent = KickIntent(kind: .shot, direction: (aim - ball).normalized, power: 0.55, targetPoint: aim)
                intent.height = 0.6
                match.requestKick(mate, intent)
            }
            send(mate, to: match.state.players[mate].pos, effort: 0)
        } else if !scene.touched {
            send(mate, to: meetingPoint(for: mate), effort: 1)
            match.state.players[mate].faceTarget = nil
        }
    }

    /// Where the helper goes to meet a ball in the air: the first place he can get to where it is low enough
    /// to head or volley. The engine's own chase would send him under a ball that is still over his head.
    private func meetingPoint(for i: Int) -> Vec2 {
        let p = match.state.players[i]
        let speed = match.topSpeed(i) * 0.94
        var landing: Vec2?
        for (k, sample) in match.ballPath.enumerated() where sample.pos.z <= 1.85 {
            let point = sample.pos.xy
            guard Pitch.isInside(point, margin: -0.5) else { break }
            if landing == nil { landing = point }
            let time = Double(k) * MatchEngine.pathInterval
            if p.pos.distance(to: point) - 0.3 <= max(0, time - 0.05) * speed { return point }
        }
        return landing ?? Pitch.clampInside(match.ballRestPoint, margin: -0.5)
    }

    mutating func observeCrossing(_ events: [MatchEvent]) {
        let mate = cast.mates[0]
        if stage == .ready {
            if let kind = kick(by: cast.user, in: events) {
                // It has to be a ball in the air from out wide, not a cut-back or a shot.
                let lofted = kind == .cross || kind == .lob || kind == .lowCross
                if lofted, abs(scene.ballBefore.y) > 11 {
                    stage = .flight
                    stageTime = 0
                } else {
                    fail(.wrongKick)
                }
            } else if match.state.phase != .play {
                fail(.crossMissed)
            } else if timeLeft <= 0 {
                fail(.timeOut)
            }
            return
        }
        for e in events {
            switch e {
            case .goal(let team, _, _, _, _):
                if team == 0 { resolve(100, at: Vec2(goalLine, 0), .crossGoal) } else { fail(.goalConceded) }
                return
            case .save(let keeper, _, _) where keeper == cast.awayKeeper && scene.touched:
                resolve(70, at: ball, .crossOnTarget)
                return
            default:
                break
            }
        }
        if !scene.touched, match.state.lastTouch == mate {
            guard ball.distance(to: PracticeEngine.crossZone) <= PracticeEngine.crossZoneRadius else {
                fail(.crossMissed)
                return
            }
            scene.touched = true
            scene.touchTime = stageTime
            targets[0].isHit = true
        }
        if scene.touched {
            if match.state.phase != .play || stageTime - scene.touchTime > 2.5 {
                resolve(50, at: ball, .crossMet)
            }
        } else if match.state.phase != .play || stageTime > 5 || match.state.owner == cast.awayKeeper
                    || (stageTime > 1 && ballIsResting) {
            fail(.crossMissed)
        }
    }

    // MARK: - Defending

    mutating func setUpDefending() {
        let ownGoal = Vec2(-goalLine, 0)
        let y = rng.double(-9, 9)
        // 35 m from goal, as the duel is defined.
        let start = Vec2(-goalLine + (35.0 * 35.0 - y * y).squareRoot(), y)
        let attacker = cast.rivals[0]
        clearPitch(ball: start)
        place(attacker, at: start, facing: ownGoal, slot: 9)
        giveBall(to: attacker)
        // He sets off at once instead of waiting for his team to think.
        match.state.players[attacker].role = .carrier
        match.state.players[attacker].carry = (ownGoal - start).normalized * 0.9
        let me = Vec2(-goalLine + 21 + rng.double(-2, 2), y * 0.5 + rng.double(-3, 3))
        place(cast.user, at: me, facing: start, slot: 2)
        place(cast.homeKeeper, at: match.keeperHome(team: 0, ball: start), facing: start, slot: 0)
        targets = [PracticeTarget(kind: .marker, position: start, radius: 1.2, player: attacker)]
        scene.fouls = match.state.teams[0].stats.fouls
        timeLeft = 8
    }

    mutating func observeDefending(_ events: [MatchEvent]) {
        let attacker = cast.rivals[0]
        targets[0].position = match.state.players[attacker].pos
        var won = false
        var shot: Bool?
        // A foul throws the duel away, whatever else the challenge achieved.
        if match.state.teams[0].stats.fouls > scene.fouls {
            fail(.foul)
            return
        }
        for e in events {
            switch e {
            case .goal:
                fail(.goalConceded)
                return
            case .shot(let player, _, let onTarget) where player == attacker:
                shot = onTarget
            case .tackle(let player, let wonBall, _) where player == cast.user && wonBall:
                won = true
            default:
                break
            }
        }
        // Only a defender who is on his man gets the credit for what the attacker then does wrong.
        let pressing = userPos.distance(to: match.state.players[attacker].pos) < 5
        if let onTarget = shot {
            if onTarget || !pressing { fail(.shotConceded) } else { resolve(30, at: ball, .forcedWide) }
        } else if won {
            resolve(100, at: ball, .tackleWon)
        } else if match.state.owner == cast.user {
            resolve(100, at: ball, .interception)
        } else if match.state.owner == cast.homeKeeper || match.state.phase != .play {
            if pressing { resolve(60, at: ball, .forcedOut) } else { fail(.timeOut) }
        } else if timeLeft <= 0 {
            if pressing { resolve(60, at: ball, .heldUp) } else { fail(.timeOut) }
        }
    }

    // MARK: - Goalkeeping

    mutating func setUpGoalkeeping() {
        let ownGoal = Vec2(-goalLine, 0)
        let shooter = cast.rivals[0]
        let from = Vec2(-goalLine + rng.double(14, 22), rng.double(-9, 9))
        clearPitch(ball: from)
        place(shooter, at: from, facing: ownGoal, slot: 9, puppet: true)
        giveBall(to: shooter)
        // The user is the keeper for this drill; the squad's own keeper sits it out.
        match.state.players[cast.homeKeeper].slot = 1
        place(cast.user, at: ownGoal + Vec2(1, 0), facing: from, slot: 0)
        scene.delay = rng.double(1.0, 1.8)
        targets = [PracticeTarget(kind: .marker, position: from, radius: 1.2, player: shooter)]
        timeLeft = 0
    }

    mutating func directGoalkeeping() {
        let shooter = cast.rivals[0]
        send(shooter, to: match.state.players[shooter].pos, effort: 0)
        guard stage == .ready, stageTime >= scene.delay else { return }
        if scene.shotAsked {
            // The swing never came (the ball rolled off his foot): ask again.
            if match.state.players[shooter].intent == nil, match.state.players[shooter].action == .none {
                scene.shotAsked = false
                scene.delay = stageTime + 0.3
            }
            return
        }
        // Harder levels hit it harder, higher and nearer the posts.
        let width = level([1.6, 2.1, 2.6, 3.0, 3.2])
        let side: Double = rng.chance(0.5) ? 1 : -1
        let aim = Vec2(-goalLine, side * rng.double(0.9, width))
        var intent = KickIntent(kind: .shot, direction: (aim - ball).normalized,
                                power: rng.double(level([0.12, 0.15, 0.2, 0.28, 0.35]), level([0.2, 0.3, 0.42, 0.55, 0.7])),
                                targetPoint: aim)
        intent.height = rng.double(0.2, level([0.9, 1.2, 1.6, 1.9, 2.1]))
        intent.patience = 1.5
        match.requestKick(shooter, intent)
        scene.shotAsked = true
    }

    mutating func observeGoalkeeping(_ events: [MatchEvent]) {
        let shooter = cast.rivals[0]
        for e in events {
            if case .goal = e {
                fail(.goalConceded)
                return
            }
        }
        if stage == .ready {
            if kick(by: shooter, in: events) != nil {
                stage = .flight
                stageTime = 0
            } else if stageTime > 8 {
                fail(.offTarget)
            }
            return
        }
        let me = match.state.players[cast.user]
        if me.action == .hold {
            resolve(100, at: ball, .caught)
            return
        }
        if !scene.touched, match.state.lastTouch == cast.user {
            scene.touched = true
            scene.touchTime = stageTime
        }
        if scene.touched {
            // A parry only counts once the rebound has stayed out.
            if match.state.phase != .play || stageTime - scene.touchTime > 1.2 {
                resolve(60, at: ball, .parried)
            }
        } else if match.state.phase != .play || stageTime > 4 {
            fail(.offTarget)
        }
    }
}
