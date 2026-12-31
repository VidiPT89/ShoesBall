import Foundation

extension MatchEngine {
    // MARK: - Setting up a restart

    mutating func beginKickOff(team: Int) {
        place(Restart(kind: .kickOff, team: team, spot: .zero, taker: -1))
    }

    /// Puts the ball and every player where the restart needs them and waits for the taker.
    mutating func place(_ restart: Restart) {
        var r = restart
        r.taker = chooseTaker(r)
        r.elapsed = 0
        r.aiDelay = state.random.double(1.1, 1.9) + (r.kind == .penalty ? 0.7 : 0)
        r.aim = Vec2(0, 0.3)
        r.wall = []

        state.ball = Ball()
        state.ball.pos = Vec3(r.spot, Pitch.ballRadius)
        state.owner = nil
        state.receiver = nil
        state.passer = nil
        state.offsideWatch = nil
        state.advantage = nil
        state.lastTouch = nil
        state.previousTouch = nil
        state.lastKickWasShot = false
        state.possessionTeam = r.team
        state.lastRestartKind = r.kind
        state.firstTouchAfterRestart = true
        state.restartImmunity = 1.0
        state.danger = min(state.danger, r.kind == .penalty || r.kind == .corner ? 0.7 : 0.3)

        var spots = restartPositions(&r)
        // Minimum distances the laws ask of the defending side.
        let keepOut: Double
        switch r.kind {
        case .throwIn: keepOut = 2.2
        case .dropBall: keepOut = 4
        default: keepOut = Pitch.freeKickDistance + 0.2
        }
        for i in state.players.indices where state.players[i].onPitch {
            guard var p = spots[i] else { continue }
            if state.players[i].team != r.team, !r.wall.contains(i) {
                let d = p - r.spot
                if d.length < keepOut {
                    let away = d.length > 0.01 ? d.normalized : (ownGoal(state.players[i].team) - r.spot).normalized
                    p = r.spot + away * keepOut
                }
            }
            spots[i] = Pitch.clampInside(p, margin: i == r.taker ? 1.5 : -0.5)
        }

        for i in state.players.indices where state.players[i].onPitch {
            guard let p = spots[i] else { continue }
            state.players[i].pos = p
            state.players[i].vel = .zero
            state.players[i].target = p
            state.players[i].effort = 0
            state.players[i].facing = (r.spot - p).length > 0.2 ? (r.spot - p).angle : state.players[i].facing
            state.players[i].faceTarget = r.spot
            state.players[i].height = 0
            state.players[i].intent = nil
            state.players[i].charge = 0
            state.players[i].charging = nil
            state.players[i].touchCooldown = 0
            state.players[i].role = r.wall.contains(i) ? .wall : (i == r.taker ? .restart : .hold)
            if !(state.players[i].action == .down && state.players[i].injured) {
                state.players[i].action = .none
            }
        }

        state.restart = r
        state.phase = .restart
        for c in state.controlled.indices where setup.controllers[c].team == r.team && setup.controllers[c].lockedPlayerID == nil {
            if !state.controlled.enumerated().contains(where: { $0.offset != c && $0.element == r.taker }) {
                setControl(c, to: r.taker)
            }
        }
        reassignControlIfNeeded()
        emit(.restart(kind: r.kind, team: r.team))
        if r.kind == .kickOff || r.kind == .penalty || r.kind == .freeKick || r.kind == .indirectFreeKick {
            emit(.whistle(.short))
        }
    }

    private func chooseTaker(_ r: Restart) -> Int {
        let squad = onPitch(r.team).filter { !(state.players[$0].action == .down && state.players[$0].injured) }
        let outfield = squad.filter { state.players[$0].slot != 0 }
        let pool = outfield.isEmpty ? squad : outfield
        guard !pool.isEmpty else { return squad.first ?? 0 }
        func attr(_ i: Int) -> Attributes { state.players[i].attributes }
        switch r.kind {
        case .kickOff:
            return pool.max { state.players[$0].slot < state.players[$1].slot } ?? pool[0]
        case .goalKick:
            return keeper(r.team) ?? pool[0]
        case .corner:
            return pool.max { attr($0).longPassing < attr($1).longPassing } ?? pool[0]
        case .penalty:
            return pool.max { attr($0).finishing + attr($0).composure < attr($1).finishing + attr($1).composure } ?? pool[0]
        case .freeKick:
            if r.spot.distance(to: targetGoal(r.team)) < 32 {
                return pool.max { attr($0).shooting + attr($0).longPassing < attr($1).shooting + attr($1).longPassing } ?? pool[0]
            }
            fallthrough
        case .indirectFreeKick, .throwIn, .dropBall:
            // In its own penalty area the keeper takes it.
            if r.kind != .throwIn, Pitch.isInPenaltyArea(r.spot, goalSide: -direction(r.team)), let k = keeper(r.team) { return k }
            return pool.min { state.players[$0].pos.distance(to: r.spot) < state.players[$1].pos.distance(to: r.spot) } ?? pool[0]
        }
    }

    private mutating func restartPositions(_ r: inout Restart) -> [Int: Vec2] {
        var spots: [Int: Vec2] = [:]
        let attack = r.team
        let defend = 1 - r.team
        let d = direction(attack)
        let goal = targetGoal(attack)

        for team in 0..<2 {
            for i in onPitch(team) {
                let p = state.players[i]
                if p.slot == 0 {
                    spots[i] = keeperHome(team: team, ball: r.spot)
                } else {
                    spots[i] = anchor(team: team, slot: p.slot, ball: r.spot, inPossession: team == attack)
                }
            }
        }

        let behind = (r.spot - goal).normalized
        switch r.kind {
        case .kickOff:
            for team in 0..<2 {
                let td = direction(team)
                for i in onPitch(team) where state.players[i].slot != 0 {
                    var p = spots[i] ?? .zero
                    if p.x * td > -1.2 { p.x = -1.2 * td - state.random.double(0, 1.5) * td }
                    if team == defend, p.length < Pitch.centreCircleRadius + 0.6 {
                        p = Vec2(-(Pitch.centreCircleRadius + 0.8) * td, p.y)
                    }
                    spots[i] = p
                }
            }
            spots[r.taker] = Vec2(-0.45 * d, 0.25)
            let partner = onPitch(attack).filter { $0 != r.taker && state.players[$0].slot != 0 }
                .max { state.players[$0].slot < state.players[$1].slot }
            if let partner { spots[partner] = Vec2(-2.2 * d, -4.5) }

        case .throwIn:
            let side: Double = r.spot.y >= 0 ? 1 : -1
            spots[r.taker] = Vec2(r.spot.x, r.spot.y + side * 0.35)
            // Two team-mates come short to offer the throw.
            let helpers = onPitch(attack).filter { $0 != r.taker && state.players[$0].slot != 0 }
                .sorted { (spots[$0] ?? .zero).distance(to: r.spot) < (spots[$1] ?? .zero).distance(to: r.spot) }
            if helpers.count > 0 { spots[helpers[0]] = Vec2(r.spot.x + d * 7, r.spot.y - side * 5) }
            if helpers.count > 1 { spots[helpers[1]] = Vec2(r.spot.x - d * 6, r.spot.y - side * 8) }

        case .goalKick:
            spots[r.taker] = r.spot + behind * -0.0 + Vec2(-0.5 * d, 0)
            for i in onPitch(defend) {
                guard var p = spots[i] else { continue }
                if Pitch.isInPenaltyArea(p, goalSide: -d) {
                    p.x = -(Pitch.halfLength - Pitch.penaltyAreaDepth - 1.5) * d
                    spots[i] = p
                }
            }

        case .corner:
            let sy: Double = r.spot.y >= 0 ? 1 : -1
            let gx = goal.x
            spots[r.taker] = r.spot + Vec2(d * 0.5, sy * 0.5)
            let attackers = onPitch(attack).filter { $0 != r.taker && state.players[$0].slot != 0 }
                .sorted { state.players[$0].attributes.heading + state.players[$0].slot * 3 > state.players[$1].attributes.heading + state.players[$1].slot * 3 }
            let boxSpots = [Vec2(gx - d * 4.5, sy * 3.2), Vec2(gx - d * 5.5, -sy * 4.6), Vec2(gx - d * 10.5, sy * 0.5),
                            Vec2(gx - d * 7, -sy * 0.8), Vec2(gx - d * 18, -sy * 4), Vec2(gx - d * 7, sy * 24)]
            var inBox: [Int] = []
            for (k, i) in attackers.enumerated() {
                if k < boxSpots.count {
                    spots[i] = boxSpots[k] + Vec2(state.random.double(-0.6, 0.6), state.random.double(-0.6, 0.6))
                    if k < 5 { inBox.append(i) }
                } else {
                    spots[i] = Vec2(d * state.random.double(-4, 10), state.random.double(-14, 14))
                }
            }
            var markers = onPitch(defend).filter { state.players[$0].slot != 0 }
                .sorted { state.players[$0].attributes.marking + state.players[$0].attributes.heading > state.players[$1].attributes.marking + state.players[$1].attributes.heading }
            if let k = keeper(defend) { spots[k] = Vec2(gx - d * 0.6, sy * 0.8) }
            for i in inBox {
                guard !markers.isEmpty else { break }
                let m = markers.removeFirst()
                let towardGoal = (Vec2(gx, 0) - (spots[i] ?? .zero)).normalized
                spots[m] = (spots[i] ?? .zero) + towardGoal * 1.1
                state.players[m].markIndex = i
            }
            let extras = [Vec2(gx - d * 1.0, sy * 3.4), Vec2(gx - d * 14, sy * 7), Vec2(gx - d * 12, -sy * 8)]
            for e in extras {
                guard markers.count > 1 else { break }
                spots[markers.removeFirst()] = e
            }
            // Whoever is left waits for the break.
            for m in markers { spots[m] = Vec2(gx - d * state.random.double(38, 46), state.random.double(-10, 10)) }

        case .freeKick, .indirectFreeKick:
            let toGoal = goal - r.spot
            let distance = toGoal.length
            spots[r.taker] = r.spot + behind * 0.55
            if r.kind == .freeKick, distance < 34 {
                let wide = abs(r.spot.y) > 18
                let count = wide ? 2 : (distance < 24 ? 4 : 3)
                let centre = r.spot + toGoal.normalized * Pitch.freeKickDistance
                let across = toGoal.normalized.perpendicular
                // The wall covers the near post; the keeper takes the other side.
                let nearSide: Double = r.spot.y >= 0 ? 1 : -1
                let shift = across.y * nearSide >= 0 ? 1.0 : -1.0
                let candidates = onPitch(defend).filter { state.players[$0].slot != 0 }
                    .sorted { state.players[$0].slot > state.players[$1].slot }
                let chosen = Array(candidates.dropFirst(1).prefix(count))
                for (k, i) in chosen.enumerated() {
                    let offset = (Double(k) - Double(chosen.count - 1) / 2) * 0.62 + shift * 0.5
                    spots[i] = centre + across * offset
                    r.wall.append(i)
                }
            }

        case .penalty:
            spots[r.taker] = r.spot + Vec2(-1.1 * d, 0.2)
            let lineX = (Pitch.halfLength - Pitch.penaltyAreaDepth - 1.2) * d
            var k = 0
            for team in 0..<2 {
                for i in onPitch(team) where i != r.taker {
                    if state.players[i].slot == 0, team == defend {
                        spots[i] = Vec2(goal.x - d * 0.15, 0)
                        continue
                    }
                    if state.players[i].slot == 0 { continue }
                    var p = spots[i] ?? .zero
                    let inArea = Pitch.isInPenaltyArea(p, goalSide: d) || (p.x * d > lineX * d)
                    if inArea || p.distance(to: r.spot) < Pitch.freeKickDistance + 0.5 {
                        let lane = Double(k / 2 + 1) * 2.4 * (k % 2 == 0 ? 1 : -1)
                        p = Vec2(lineX - d * (abs(lane) < 10 ? 4.0 : 0.5), lane)
                        k += 1
                    }
                    spots[i] = p
                }
            }

        case .dropBall:
            spots[r.taker] = r.spot + behind * 0.5
        }
        return spots
    }

    // MARK: - Waiting for the taker

    mutating func stepRestart() {
        let dt = MatchEngine.dt
        guard var r = state.restart else {
            state.phase = .play
            return
        }
        // Stoppage time builds while the ball is dead.
        if state.period != .shootout {
            state.clock += dt * clockScale
            state.stoppage += dt * clockScale
            if state.addedTime == nil, state.clock >= state.period.regulationSeconds {
                state.addedTime = 60
                emit(.added(minutes: 1))
            }
        }
        r.elapsed += dt
        r.aimPhase += dt
        updateActions(dt)
        movePlayers(dt, idle: true)

        if r.kind == .dropBall {
            state.restart = nil
            state.phase = .play
            return
        }

        let taker = r.taker
        guard state.players.indices.contains(taker), state.players[taker].onPitch else {
            state.restart = r
            place(r)
            return
        }

        var intent: KickIntent?
        if let c = controller(of: taker), r.elapsed < 14 {
            intent = humanRestart(c, &r)
        } else if r.elapsed >= r.aiDelay {
            intent = aiRestart(r)
        }

        guard var kick = intent, r.elapsed > 0.45 else {
            state.restart = r
            return
        }
        if r.kind == .throwIn {
            kick.kind = .throwIn
            state.ball.pos.z = 1.9
        }
        state.restart = nil
        state.phase = .play
        state.players[taker].intent = kick
        if r.kind == .penalty { commitPenaltyKeeper(taker: taker, restart: r) }
        strike(taker)
        if r.kind == .throwIn { begin(.throwIn, for: taker, duration: 0.35) }
        state.restartImmunity = 0.6
        for i in state.players.indices where state.players[i].role == .wall || state.players[i].role == .restart {
            state.players[i].role = .hold
        }
        if state.phase == .play, state.lastTouch != taker {
            // The kick did not come off (it cannot really happen, but never leave a dead ball in play).
            touched(by: taker, controlled: true)
        }
    }

    /// Aim point and height on the goal for a set-piece shot, from the restart's aim values.
    func setPieceAim(_ r: Restart, wobble: Bool) -> (point: Vec2, height: Double) {
        var aim = r.aim
        if wobble, state.players.indices.contains(r.taker) {
            let composure = Double(state.players[r.taker].attributes.composure) / 99
            let amplitude = lerp(0.34, 0.05, composure) * (r.stutter ? 1.7 : 1)
            aim.x += sin(r.aimPhase * 4.3) * amplitude
            aim.y += cos(r.aimPhase * 3.1) * amplitude * 0.5
        }
        let goal = targetGoal(r.team)
        let reach = r.kind == .penalty ? 3.95 : 4.6
        return (Vec2(goal.x, clamp(aim.x, -1.15, 1.15) * reach), 0.2 + clamp(aim.y, 0, 1.1) * 2.55)
    }

    private mutating func humanRestart(_ c: Int, _ r: inout Restart) -> KickIntent? {
        let input = state.inputs[c]
        let previous = state.previousInputs[c]
        let taker = r.taker
        let p = state.players[taker]
        let dt = MatchEngine.dt
        let aimed = r.kind == .penalty || (r.kind == .freeKick && r.spot.distance(to: targetGoal(r.team)) < 34)

        if aimed {
            // Stick moves the target across and up the goal. Left and right follow the screen, not the kicker.
            let d = direction(r.team)
            r.aim.x = clamp(r.aim.x + input.move.y * dt * 1.25, -1.15, 1.15)
            r.aim.y = clamp(r.aim.y + input.move.x * d * dt * 0.9, 0, 1.1)
            if input.modifier, r.kind == .freeKick {
                r.curl = clamp(r.curl + input.move.y * dt * 1.5, -1, 1)
            }
            if input.skill.length > 0.3 { r.curl = clamp(r.curl + input.skill.y * dt * 2, -1, 1) }
            if r.kind == .penalty, input.modifier, !previous.modifier, r.charge > 0 { r.stutter = true }
            if input.shoot {
                r.charge = min(1, r.charge + dt / 0.9)
                state.players[taker].charge = r.charge
                state.players[taker].charging = .shot
                if r.charge < 1 { return nil }
            }
            if (previous.shoot && !input.shoot) || r.charge >= 1 {
                let aim = setPieceAim(r, wobble: r.kind == .penalty)
                var intent = KickIntent(kind: r.kind == .penalty ? .penalty : .freeKick,
                                        direction: (aim.point - r.spot).normalized, power: max(0.25, r.charge), targetPoint: aim.point)
                intent.height = aim.height
                intent.curl = r.curl
                return intent
            }
            if r.kind == .penalty { return nil }
        }

        // Everything else is played like open play, from a standing start.
        func released(_ now: Bool, _ before: Bool) -> Bool { before && !now }
        if input.pass || input.through || input.lob || (input.shoot && !aimed) {
            r.charge = min(1, r.charge + dt / 0.7)
            state.players[taker].charge = r.charge
            return nil
        }
        let power = clamp(r.charge, 0.15, 1)
        var kind: KickKind?
        if released(input.pass, previous.pass) { kind = .pass }
        if released(input.through, previous.through) { kind = .through }
        if released(input.lob, previous.lob) { kind = r.kind == .corner ? .cross : .lob }
        if !aimed, released(input.shoot, previous.shoot) { kind = r.kind == .goalKick ? .lob : .shot }
        guard let chosen = kind else { return nil }
        r.charge = 0
        var dir = input.move.length > 0.25 ? input.move.normalized : Vec2.zero
        if dir == .zero {
            dir = r.kind == .throwIn ? Vec2(0, r.spot.y >= 0 ? -1 : 1) : (targetGoal(r.team) - p.pos).normalized
        }
        return humanIntent(taker, controller: c, kind: chosen, direction: dir, power: power, hasStick: input.move.length > 0.25)
    }

    private mutating func aiRestart(_ r: Restart) -> KickIntent? {
        let taker = r.taker
        let p = state.players[taker]
        let team = r.team
        let goal = targetGoal(team)
        let d = direction(team)

        switch r.kind {
        case .kickOff:
            let mates = onPitch(team).filter { $0 != taker && state.players[$0].slot != 0 }
            if let j = mates.min(by: { state.players[$0].pos.distance(to: r.spot) < state.players[$1].pos.distance(to: r.spot) }) {
                return KickIntent(kind: .pass, direction: (state.players[j].pos - r.spot).normalized, power: 0.1, targetIndex: j)
            }
            return KickIntent(kind: .pass, direction: Vec2(-d, 0), power: 0.2)

        case .penalty:
            var aim = r
            aim.aim = Vec2(state.random.chance(0.5) ? state.random.double(0.55, 0.9) : -state.random.double(0.55, 0.9),
                           state.random.double(0.05, 0.75))
            let target = setPieceAim(aim, wobble: false)
            var intent = KickIntent(kind: .penalty, direction: (target.point - r.spot).normalized,
                                    power: state.random.double(0.5, 0.8), targetPoint: target.point)
            intent.height = target.height
            return intent

        case .corner:
            let sy: Double = r.spot.y >= 0 ? 1 : -1
            let inBox = onPitch(team).filter { $0 != taker && Pitch.isInPenaltyArea(state.players[$0].pos, goalSide: d) }
            if let j = inBox.isEmpty ? nil : state.random.pick(inBox) {
                var intent = KickIntent(kind: .cross, direction: (state.players[j].pos - r.spot).normalized, power: 0.6,
                                        targetIndex: j, targetPoint: state.players[j].pos + Vec2(-d * 0.8, 0))
                intent.curl = -sy * d * 0.4
                return intent
            }
            return KickIntent(kind: .cross, direction: (Vec2(goal.x - d * 9, 0) - r.spot).normalized, power: 0.6,
                              targetPoint: Vec2(goal.x - d * 9, 0))

        case .freeKick, .indirectFreeKick:
            let distance = r.spot.distance(to: goal)
            if r.kind == .freeKick, distance < 30, abs(r.spot.y) < 22 {
                // Go for goal: the side the wall leaves open, or over it with curl.
                let keeperSide: Double = r.spot.y >= 0 ? -1 : 1
                let overWall = state.random.chance(0.45)
                let side = overWall ? -keeperSide : keeperSide
                let point = Vec2(goal.x, side * state.random.double(2.3, 3.3))
                var intent = KickIntent(kind: .freeKick, direction: (point - r.spot).normalized,
                                        power: state.random.double(0.42, 0.62), targetPoint: point)
                intent.height = state.random.double(1.3, 2.2)
                intent.curl = side * d * state.random.double(0.3, 0.7) * (overWall ? 1 : -0.4)
                return intent
            }
            if relX(r.spot, team: team) > 18 {
                // Deliver it into the box.
                let targets = onPitch(team).filter { $0 != taker && Pitch.isInPenaltyArea(state.players[$0].pos, goalSide: d) }
                let point = targets.isEmpty ? Vec2(goal.x - d * 10, 0) : state.players[state.random.pick(targets)].pos
                return KickIntent(kind: .cross, direction: (point - r.spot).normalized, power: 0.6, targetPoint: point)
            }
            fallthrough

        case .goalKick, .throwIn, .dropBall:
            let maxDistance: Double = r.kind == .throwIn ? 20 : 60
            let allowLob = r.kind != .throwIn
            if let option = bestPass(for: taker, minDistance: 4, maxDistance: maxDistance, allowLob: allowLob, forRestart: true) {
                var intent = KickIntent(kind: option.kind, direction: (option.point - r.spot).normalized, power: option.kind == .pass ? 0.3 : 0.7,
                                        targetIndex: option.receiver, targetPoint: option.kind == .pass ? nil : option.point)
                if r.kind == .goalKick, option.kind != .pass { intent.kind = .goalKick; intent.power = 0.8 }
                return intent
            }
            // Nobody free: put it up the pitch.
            let point = Vec2(p.pos.x + d * 35, state.random.double(-12, 12))
            if r.kind == .throwIn {
                return KickIntent(kind: .throwIn, direction: Vec2(d * 0.6, r.spot.y >= 0 ? -0.8 : 0.8).normalized, power: 0.5)
            }
            return KickIntent(kind: .lob, direction: (point - r.spot).normalized, power: 0.8, targetPoint: point)
        }
    }

    /// At a penalty the keeper has to choose before the ball is struck.
    private mutating func commitPenaltyKeeper(taker: Int, restart r: Restart) {
        let defending = 1 - r.team
        guard let k = keeper(defending), let aim = state.players[taker].intent?.targetPoint else { return }
        let reflexes = Double(state.players[k].attributes.reflexes) / 99
        var side: Double
        if let c = controller(of: k) {
            let y = state.inputs[c].move.y
            side = abs(y) > 0.3 ? (y > 0 ? 1 : -1) : 0
        } else {
            var reads = 0.38 + 0.24 * reflexes
            if r.stutter { reads *= 0.55 }
            let truth: Double = abs(aim.y) < 0.9 ? 0 : (aim.y > 0 ? 1 : -1)
            if state.random.chance(reads) {
                side = truth
            } else {
                side = state.random.pick([-1.0, 0, 1.0].filter { $0 != truth })
            }
        }
        guard side != 0 else { return }
        let high = (state.players[taker].intent?.height ?? 1) > 1.2
        begin(.dive, for: k, duration: 0.62, direction: Vec2(side * lerp(4.6, 5.8, reflexes), high ? 0.75 : 0.25))
    }

    // MARK: - Shootout

    mutating func beginShootout() {
        var so = Shootout()
        so.kickingTeam = state.random.chance(0.5) ? 0 : 1
        so.end = 1
        state.shootout = so
        state.phase = .shootout
        state.period = .shootout
        state.advantage = nil
        state.offsideWatch = nil
        for team in 0..<2 {
            let order = onPitch(team).sorted {
                let a = state.players[$0], b = state.players[$1]
                if (a.slot == 0) != (b.slot == 0) { return b.slot == 0 }
                return a.attributes.finishing + a.attributes.composure > b.attributes.finishing + b.attributes.composure
            }
            state.teams[team].shootoutOrder = order
        }
        emit(.periodStarted(.shootout))
        setUpShootoutKick()
    }

    private mutating func setUpShootoutKick() {
        guard var so = state.shootout else { return }
        let team = so.kickingTeam
        let order = state.teams[team].shootoutOrder
        guard !order.isEmpty, let k = keeper(1 - team) ?? onPitch(1 - team).first else {
            finish()
            return
        }
        let taker = order[so.history[team].count % order.count]
        so.taker = taker
        so.keeper = k
        so.stage = .aiming
        so.timer = 0
        let spot = Vec2(so.end * (Pitch.halfLength - Pitch.penaltySpotDistance), 0)
        state.ball = Ball()
        state.ball.pos = Vec3(spot, Pitch.ballRadius)
        state.lastTouch = nil
        state.lastKickWasShot = false
        // Kicks are always taken at the same end, whichever way the teams were playing.
        state.homeDirection = team == 0 ? so.end : -so.end

        var line = 0
        for i in state.players.indices where state.players[i].onPitch {
            state.players[i].vel = .zero
            state.players[i].action = .none
            state.players[i].height = 0
            state.players[i].intent = nil
            state.players[i].charge = 0
            if i == taker {
                state.players[i].pos = spot + Vec2(-so.end * 1.1, 0.2)
            } else if i == k {
                state.players[i].pos = Vec2(so.end * (Pitch.halfLength - 0.15), 0)
            } else {
                let side: Double = state.players[i].team == 0 ? 1 : -1
                state.players[i].pos = Vec2(so.end * 2 + Double(line / 2) * 0.0, side * (2 + Double(line) * 0.75))
                line += 1
            }
            state.players[i].target = state.players[i].pos
            state.players[i].effort = 0
            state.players[i].facing = (spot - state.players[i].pos).angle
            state.players[i].faceTarget = spot
        }
        var r = Restart(kind: .penalty, team: team, spot: spot, taker: taker)
        r.aiDelay = state.random.double(1.4, 2.2)
        r.aim = Vec2(0, 0.3)
        state.restart = r
        state.shootout = so
        for c in state.controlled.indices where setup.controllers[c].lockedPlayerID == nil {
            state.controlled[c] = setup.controllers[c].team == team ? taker : k
        }
        emit(.restart(kind: .penalty, team: team))
    }

    mutating func stepShootout() {
        let dt = MatchEngine.dt
        guard var so = state.shootout else { return }
        so.timer += dt
        updateActions(dt)

        switch so.stage {
        case .setup:
            so.stage = .aiming
            state.shootout = so

        case .aiming:
            guard var r = state.restart else { return }
            r.elapsed += dt
            r.aimPhase += dt
            var intent: KickIntent?
            if let c = controller(of: so.taker), r.elapsed < 12 {
                intent = humanRestart(c, &r)
            } else if r.elapsed >= r.aiDelay {
                intent = aiRestart(r)
            }
            state.restart = r
            if let kick = intent, r.elapsed > 0.5 {
                state.players[so.taker].intent = kick
                commitPenaltyKeeper(taker: so.taker, restart: r)
                state.firstTouchAfterRestart = true
                strike(so.taker)
                state.restart = nil
                so.stage = .flight
                so.timer = 0
            }
            state.shootout = so

        case .flight:
            movePlayers(dt, idle: true)
            _ = keeperBallContact()
            stepBall(dt)
            let b = state.ball.pos
            var outcome: Bool?
            if BallPhysics.isInsideGoal(b) {
                outcome = true
            } else if abs(b.x) > Pitch.halfLength + 0.6 || abs(b.y) > Pitch.halfWidth || so.timer > 2.6 {
                outcome = false
            } else if so.timer > 0.9, state.ball.vel.x * so.end <= 0.5 {
                outcome = false
            }
            if let scored = outcome {
                so.history[so.kickingTeam].append(scored)
                emit(.shootoutKick(team: so.kickingTeam, player: so.taker, scored: scored))
                if scored { emit(.net) }
                so.stage = .result
                so.timer = 0
                state.teams[so.kickingTeam].shootoutGoals = so.history[so.kickingTeam].filter { $0 }.count
                state.teams[so.kickingTeam].shootoutTaken = so.history[so.kickingTeam].count
            }
            state.shootout = so

        case .result:
            movePlayers(dt, idle: true)
            stepBall(dt)
            guard so.timer > 1.5 else {
                state.shootout = so
                return
            }
            let goals = [so.history[0].filter { $0 }.count, so.history[1].filter { $0 }.count]
            let taken = [so.history[0].count, so.history[1].count]
            var winner: Int?
            if taken[0] <= 5, taken[1] <= 5, !(taken[0] == 5 && taken[1] == 5) {
                // Inside the first five: over as soon as one side cannot be caught.
                for t in 0..<2 where goals[t] > goals[1 - t] + (5 - taken[1 - t]) { winner = t }
            }
            if winner == nil, taken[0] == taken[1], taken[0] >= 5, goals[0] != goals[1] {
                winner = goals[0] > goals[1] ? 0 : 1
            }
            if let w = winner {
                so.decided = true
                state.shootout = so
                emit(.shootoutWon(team: w))
                finish()
                return
            }
            so.kickingTeam = 1 - so.kickingTeam
            so.round = min(taken[0], taken[1])
            state.shootout = so
            setUpShootoutKick()
        }
    }
}
