import Foundation

extension MatchEngine {
    // MARK: - Who each controller steers

    func isLocked(_ c: Int) -> Bool {
        setup.controllers[c].lockedPlayerID != nil
    }

    mutating func setControl(_ c: Int, to index: Int) {
        guard state.controlled[c] != index else { return }
        if state.controlled.indices.contains(c), state.controlled[c] >= 0 {
            let old = state.controlled[c]
            state.players[old].charge = 0
            state.players[old].charging = nil
            if state.players[old].action == .shield { state.players[old].action = .none }
        }
        state.controlled[c] = index
        emit(.controlChanged(controller: c, player: index))
    }

    mutating func assignInitialControl() {
        for c in state.controlled.indices {
            let team = setup.controllers[c].team
            if let id = setup.controllers[c].lockedPlayerID {
                state.controlled[c] = state.players.firstIndex { $0.playerID == id && $0.team == team && $0.onPitch } ?? -1
                continue
            }
            if let r = state.restart, r.team == team, !state.controlled.contains(r.taker) {
                state.controlled[c] = r.taker
            } else {
                state.controlled[c] = bestDefender(team: team, excluding: Set(state.controlled)) ?? -1
            }
        }
    }

    /// Controllers whose player left the pitch get the nearest team-mate. A locked player coming on is picked up again.
    mutating func reassignControlIfNeeded() {
        for c in state.controlled.indices {
            let team = setup.controllers[c].team
            if let id = setup.controllers[c].lockedPlayerID {
                let found = state.players.firstIndex { $0.playerID == id && $0.team == team && $0.onPitch } ?? -1
                if state.controlled[c] != found { state.controlled[c] = found }
                continue
            }
            let current = state.controlled[c]
            if current < 0 || !state.players[current].onPitch {
                if let next = bestDefender(team: team, excluding: Set(state.controlled)) {
                    setControl(c, to: next)
                }
            }
        }
    }

    /// Outfield player of `team` best placed to get to the ball.
    /// Where the ball is going to be played next: at the receiver of a pass, at the feet of the man who has it,
    /// or, when it is loose, where it will come to rest rather than where it happens to be in the air.
    private var switchFocus: Vec2 {
        if let r = state.receiver { return state.players[r].pos }
        if state.owner == nil { return Pitch.clampInside(ballRestPoint, margin: 0.5) }
        return ballXY
    }

    private func bestDefender(team: Int, excluding: Set<Int>) -> Int? {
        let focus = switchFocus
        let defending = state.possessionTeam != team
        // Nearest to the ball, but a man already behind it is worth less than one who can still get in its way.
        func cost(_ i: Int) -> Double {
            let p = state.players[i]
            var c = p.pos.distance(to: focus)
            if defending { c += max(0, relX(p.pos, team: team) - relX(focus, team: team)) * 0.7 }
            return c
        }
        return onPitch(team)
            .filter { state.players[$0].slot != 0 && !excluding.contains($0) }
            .min { cost($0) < cost($1) }
    }

    /// The team-mate who now has the ball becomes the controlled player.
    mutating func handOverControl(to i: Int) {
        let team = state.players[i].team
        if !state.controlled.contains(i) {
            for c in state.controlled.indices where setup.controllers[c].team == team && !isLocked(c) {
                if state.players[i].slot == 0, state.players[i].action == .hold { break }
                setControl(c, to: i)
                break
            }
        }
        autoSwitchDefence(team: 1 - team, force: false)
    }

    /// On a pass the controller follows the ball to its target.
    mutating func preselect(receiver r: Int, team: Int) {
        guard !state.controlled.contains(r), state.players[r].slot != 0 else {
            autoSwitchDefence(team: 1 - team, force: false)
            return
        }
        let passer = state.lastTouch
        let candidates = state.controlled.indices.filter { setup.controllers[$0].team == team && !isLocked($0) }
        if let c = candidates.first(where: { state.controlled[$0] == passer }) ?? candidates.first {
            setControl(c, to: r)
        }
        autoSwitchDefence(team: 1 - team, force: false)
    }

    /// `review` is the look taken every third of a second, with nothing having happened to prompt it: it is
    /// slower to act than a switch made when the ball changes hands, so that a man kept back on purpose is not
    /// taken away and the selection does not flicker between two players.
    private mutating func autoSwitchDefence(team: Int, force: Bool, review: Bool = false) {
        for c in state.controlled.indices where setup.controllers[c].team == team && !isLocked(c) {
            let mode = setup.controllers[c].autoSwitch
            if !force {
                if mode == .never { continue }
                if mode == .airBalls, !state.ball.isAirborne { continue }
                // A man the user has just chosen for himself is left to him.
                let note = state.switchNotes?[c] ?? SwitchNote()
                if note.to == state.controlled[c], state.tick - note.tick < 150 { continue }
                if review, state.tick - note.autoTick < 50 { continue }
            }
            let current = state.controlled[c]
            let others = Set(state.controlled.enumerated().filter { $0.offset != c }.map { $0.element })
            guard let best = bestDefender(team: team, excluding: others), best != current else { continue }
            let focus = switchFocus
            if current >= 0, state.players[current].onPitch {
                let mine = state.players[current].pos.distance(to: focus)
                let theirs = state.players[best].pos.distance(to: focus)
                // Do not snatch control away for a marginal gain.
                if mine < (review ? 12 : 7) || theirs > mine * (review ? 0.55 : 0.72) { continue }
                if state.players[current].isBusy { continue }
            }
            setControl(c, to: best)
            state.switchNotes = state.switchNotes ?? [:]
            state.switchNotes?[c, default: SwitchNote()].autoTick = state.tick
        }
    }

    /// The team-mate the switch button would give this controller now: the one best placed to get at the
    /// ball, nearest first and goal side of it for preference. The stick only settles close calls, because
    /// it is nearly always being held towards the ball already. Pressed again within a moment, the button
    /// moves on to the next man instead of handing back the one just left.
    func switchCandidate(_ c: Int) -> Int? {
        guard state.controlled.indices.contains(c), !isLocked(c) else { return nil }
        let team = setup.controllers[c].team
        let current = state.controlled[c]
        let others = Set(state.controlled.enumerated().filter { $0.offset != c }.map { $0.element })
        var pool = onPitch(team).filter { state.players[$0].slot != 0 && $0 != current && !others.contains($0) }
        if let note = state.switchNotes?[c], state.tick - note.tick < 75, pool.count > 1 {
            pool.removeAll { $0 == note.from }
        }
        guard !pool.isEmpty else { return nil }
        let stick = state.inputs[c].move
        let focus = state.receiver.map { state.players[$0].pos } ?? ballXY
        let from = current >= 0 ? state.players[current].pos : focus
        func cost(_ i: Int) -> Double {
            let p = state.players[i]
            var value = p.pos.distance(to: focus)
            value += max(0, relX(p.pos, team: team) - relX(focus, team: team)) * 0.7
            let to = p.pos - from
            if stick.length > 0.4, to.length > 1 { value += abs(angleDelta(stick.angle, to.angle)) * 1.2 }
            return value
        }
        return pool.min { cost($0) < cost($1) }
    }

    private mutating func manualSwitch(_ c: Int) {
        guard let next = switchCandidate(c) else { return }
        state.switchNotes = state.switchNotes ?? [:]
        state.switchNotes?[c, default: SwitchNote()].from = state.controlled[c]
        state.switchNotes?[c, default: SwitchNote()].to = next
        state.switchNotes?[c, default: SwitchNote()].tick = state.tick
        setControl(c, to: next)
    }

    // MARK: - Inputs

    mutating func applyHumanInputs(_ dt: Double) {
        // Three times a second, while the other side has the ball or nobody has, the selection is looked at
        // again: a ball that breaks loose or a runner who gets past should not leave the user on a man who is
        // out of the game. The same caution applies as at any other time: no switch for a small gain.
        // Never on the step in which the switch button goes down: that press gets the man the marker showed.
        if practice == nil, state.tick % 20 == 0, !state.inputs.contains(where: { $0.switchPlayer }) {
            for team in 0..<2 where state.owner.map({ state.players[$0].team != team }) ?? (state.receiver == nil) {
                autoSwitchDefence(team: team, force: false, review: true)
            }
        }
        for c in state.controlled.indices {
            let i = state.controlled[c]
            guard i >= 0, state.players[i].onPitch else { continue }
            let input = state.inputs[c]
            let previous = state.previousInputs[c]
            let config = setup.controllers[c]
            let team = config.team
            let p = state.players[i]
            let ball = ballXY
            let distance = p.pos.distance(to: ball)
            let hasBall = state.owner == i
            let teamHasBall = state.owner.map { state.players[$0].team == team } ?? (state.possessionTeam == team && state.receiver != nil)
            let expecting = state.owner == nil && (state.receiver == i || (state.possessionTeam == team && distance < 5))
            // A button already held stays held while a challenge takes the ball off his toe for an instant: the
            // kick he was winding up is still the one he wants, and letting go of the button still asks for it.
            // That holds only while the ball is nobody's: once an opponent has it under control there is nothing
            // of his to kick, and once a team-mate has it the button means something else.
            let chargeNear = p.charging != nil && distance < 2.5
            let stillWindingUp = chargeNear && state.owner == nil
            let attacking = hasBall || expecting || stillWindingUp

            if p.action == .hold { continue }

            // Movement.
            var move = input.move.clamped(maxLength: 1)
            if move.length < 0.14 { move = .zero }
            var sprint = input.sprint
            if config.twoButton {
                // Simplified controls sprint for you when there is room to, or ground to make up.
                let space = nearestOpponent(to: p.pos, team: team)?.1 ?? 20
                sprint = move != .zero && (hasBall ? space > 4.5 : true)
            }
            var effort = move == .zero ? 0 : (sprint ? 1.0 : min(1, move.length) * 0.72)
            var dir = move == .zero ? Vec2.zero : move.normalized
            state.players[i].carry = dir * effort

            if hasBall, distance > 0.7 {
                // The ball is out of his feet: he has to go and meet it before it does what he wants.
                let toBall = ((ball + state.ball.vel.xy * 0.12) - p.pos).normalized
                if dir == .zero {
                    if distance > 0.9 {
                        dir = toBall
                        effort = 0.6
                    }
                } else if distance > 1.3 {
                    // It has got away from him: nothing else matters until he is back on it.
                    dir = toBall
                    effort = 1
                } else if dir.dot(toBall) < 0.94 {
                    dir = (dir * 0.4 + toBall * 0.6).normalized
                    effort = max(effort, 0.8)
                }
            } else if !hasBall, expecting, dir == .zero || (state.receiver == i && config.passAssist != .manual) {
                // The pass is his: he goes to meet it. Control has only just jumped to him, and the stick is still
                // where the passer was heading, so with help on it only nudges the run instead of steering it away.
                if let hit = interception(by: i, reaction: 0) {
                    let to = hit.point - p.pos
                    if to.length > 0.4 {
                        let auto = to.normalized
                        dir = dir == .zero ? auto : (dir * 0.25 + auto * 0.75).normalized
                        effort = max(effort, 0.95)
                    } else {
                        dir = .zero
                        effort = 0
                    }
                } else if state.receiver == i, dir == .zero {
                    // It will not come to him where he stands: left to himself he goes after it, as far as the line.
                    let to = Pitch.clampInside(ballRestPoint, margin: 0.5) - p.pos
                    if to.length > 0.5 {
                        dir = to.normalized
                        effort = 1
                    }
                }
            } else if !attacking, !teamHasBall, input.pass, let o = state.owner {
                // Holding press: close the carrier down, goal side.
                let carrier = state.players[o]
                let spot = carrier.pos + carrier.vel * 0.25 + (ownGoal(team) - carrier.pos).normalized * 1.3
                let to = spot - p.pos
                if to.length > 0.5 {
                    let auto = to.normalized
                    dir = dir == .zero ? auto : (dir * 0.45 + auto * 0.55).normalized
                    effort = max(effort, sprint ? 1 : 0.85)
                }
            }

            if !p.isBusy || p.action == .shield {
                if dir == .zero {
                    state.players[i].target = p.pos
                    state.players[i].effort = 0
                } else {
                    state.players[i].target = p.pos + dir * 12
                    state.players[i].effort = effort
                }
                state.players[i].faceTarget = nil
            }

            if input.switchPlayer, !previous.switchPlayer, !hasBall {
                manualSwitch(c)
                continue
            }
            guard !p.isBusy || p.action == .shield else { continue }

            if attacking {
                // Shielding: modifier with the stick at rest.
                if hasBall, input.modifier, move == .zero, p.charging == nil {
                    if p.action != .shield { state.players[i].action = .shield }
                } else if p.action == .shield {
                    state.players[i].action = .none
                }
                if hasBall, input.skill.length > 0.5, previous.skill.length <= 0.5 {
                    performSkill(i, direction: input.skill.normalized)
                    continue
                }
                handleKickButtons(c, i, input: input, previous: previous, config: config, dt: dt)
            } else {
                if p.action == .shield { state.players[i].action = .none }
                // With an opponent's foot on it for an instant the charge neither grows nor fires, but it is not
                // thrown away while the button stays down: if the ball breaks back to him it carries on.
                var keepsCharge = false
                if chargeNear, let kind = p.charging, let o = state.owner, state.players[o].team != team {
                    switch kind {
                    case .pass: keepsCharge = input.pass
                    case .through: keepsCharge = input.through
                    case .lob: keepsCharge = input.lob
                    case .shot: keepsCharge = input.shoot
                    default: break
                    }
                }
                if !keepsCharge {
                    state.players[i].charge = 0
                    state.players[i].charging = nil
                }
                if teamHasBall, isLocked(c) {
                    // One footballer's career: ask the man on the ball for it.
                    if input.pass, !previous.pass { requestBall(i, .pass) }
                    if input.through, !previous.through { requestBall(i, .through) }
                    if input.shoot, !previous.shoot { requestBall(i, .shot) }
                } else if !teamHasBall {
                    if practice?.manualKeeper == true, p.slot == 0 {
                        // In goal the tackle buttons are the dive.
                        if (input.shoot && !previous.shoot) || (input.slide && !previous.slide) {
                            humanKeeperDive(i, stick: input.move)
                        }
                        continue
                    }
                    if input.shoot, !previous.shoot { startTackle(i, sliding: false) }
                    if (input.through && !previous.through) || (input.slide && !previous.slide) { startTackle(i, sliding: true) }
                    if input.callPress { state.teams[team].extraPress = 0.5 }
                    if input.lob { state.teams[team].keeperRush = 0.3 }
                }
            }
        }
    }

    private mutating func requestBall(_ i: Int, _ kind: KickKind) {
        let team = state.players[i].team
        state.teams[team].requestedReceiver = kind == .shot ? nil : i
        state.teams[team].requestKind = kind
        state.teams[team].requestTimer = 1.6
        if kind == .through { state.players[i].runTimer = 2.4 }
        if let o = state.owner, state.players[o].team == team { state.players[o].decisionTimer = min(state.players[o].decisionTimer, 0.1) }
    }

    private mutating func handleKickButtons(_ c: Int, _ i: Int, input: PadInput, previous: PadInput, config: ControllerSetup, dt: Double) {
        let p = state.players[i]

        // A second tap on the cross button turns a cross that has not left yet into a low one.
        if input.lob, !previous.lob, let pending = p.intent, pending.kind == .cross {
            state.players[i].intent?.kind = .lowCross
            return
        }

        let held: [(KickKind, Bool, Bool)] = [(.pass, input.pass, previous.pass), (.through, input.through, previous.through),
                                              (.lob, input.lob, previous.lob), (.shot, input.shoot, previous.shoot)]
        var fire: KickKind?
        if let kind = p.charging {
            guard let entry = held.first(where: { $0.0 == kind }) else { return }
            if entry.1 {
                let rate = kind == .shot ? 0.9 : 0.55
                state.players[i].charge = min(1, p.charge + dt / rate)
                if state.players[i].charge >= 1 { fire = kind }
            } else {
                fire = kind
            }
        } else if let entry = held.first(where: { $0.1 && !$0.2 }) {
            state.players[i].charging = entry.0
            state.players[i].charge = 0
        }
        guard let kind = fire else { return }
        let power = state.players[i].charge
        state.players[i].charge = 0
        state.players[i].charging = nil
        if p.action == .shield { state.players[i].action = .none }

        let stick = input.move.length > 0.25
        var dir = stick ? input.move.normalized : Vec2(angle: p.facing)
        if dir == .zero { dir = Vec2(direction(p.team), 0) }
        var chosen = kind
        if kind == .shot, input.modifier {
            // Modifier: placed with curl, or lifted over the keeper when only tapped.
            chosen = power < 0.3 ? .chip : .finesse
        }
        var intent = humanIntent(i, controller: c, kind: chosen, direction: dir, power: power, hasStick: stick)
        if kind == .pass, input.modifier { intent.runOn = true }
        if kind == .through, input.modifier { intent.curl = 1 }
        requestKick(i, intent)
    }

    /// Turns a button and a stick direction into a kick, with as much help as the player asked for.
    func humanIntent(_ i: Int, controller c: Int, kind: KickKind, direction dir: Vec2, power: Double, hasStick: Bool) -> KickIntent {
        let config = setup.controllers[c]
        let p = state.players[i]
        let team = p.team
        let origin = ballXY
        let d = direction(team)
        let goal = targetGoal(team)

        switch kind {
        case .pass, .throwIn:
            // Full help looks well to either side of the stick, so that a man standing in the way can be played round.
            let cone: Double? = config.passAssist == .assisted ? 1.5 : (config.passAssist == .semi ? 0.5 : nil)
            if let cone, let r = chooseReceiver(i, direction: dir, cone: hasStick ? cone : 3.2, preferForward: false) {
                return KickIntent(kind: kind, direction: (state.players[r].pos - origin).normalized, power: power, targetIndex: r)
            }
            return KickIntent(kind: kind, direction: dir, power: power, targetPoint: origin + dir * (9 + 22 * power))

        case .through:
            let cone: Double? = config.passAssist == .manual ? nil : (config.passAssist == .assisted ? 1.0 : 0.55)
            if let cone, let r = chooseReceiver(i, direction: dir, cone: hasStick ? cone : 1.6, preferForward: true) {
                return KickIntent(kind: .through, direction: (state.players[r].pos - origin).normalized, power: max(power, 0.25), targetIndex: r)
            }
            return KickIntent(kind: .through, direction: dir, power: power, targetPoint: origin + dir * (14 + 20 * power))

        case .lob, .cross, .lowCross, .goalKick:
            let wide = relX(origin, team: team) > 27 && abs(origin.y) > 11
            if wide || kind == .cross {
                // A cross looks for a team-mate in the box on the side the stick asks for.
                let inBox = onPitch(team).filter { $0 != i && Pitch.isInPenaltyArea(state.players[$0].pos, goalSide: d) }
                let chosen = inBox.min {
                    abs(angleDelta(dir.angle, (state.players[$0].pos - origin).angle)) < abs(angleDelta(dir.angle, (state.players[$1].pos - origin).angle))
                }
                let far = Vec2(goal.x - d * (6 + 8 * (1 - power)), origin.y >= 0 ? -2.5 : 2.5)
                let point = chosen.map { state.players[$0].pos + state.players[$0].vel * 0.6 } ?? far
                var intent = KickIntent(kind: .cross, direction: (point - origin).normalized, power: power, targetIndex: chosen, targetPoint: point)
                intent.curl = 0
                return intent
            }
            if config.passAssist != .manual, let r = chooseReceiver(i, direction: dir, cone: hasStick ? 0.7 : 1.4, preferForward: true, minDistance: 14, ground: false) {
                return KickIntent(kind: .lob, direction: (state.players[r].pos - origin).normalized, power: power, targetIndex: r)
            }
            return KickIntent(kind: .lob, direction: dir, power: power, targetPoint: origin + dir * (20 + 32 * power))

        case .shot, .finesse, .chip, .freeKick, .penalty:
            var aimY: Double
            let keeperY = keeper(1 - team).map { state.players[$0].pos.y } ?? 0
            let towardsGoal = dir.x * d > 0.15
            if hasStick, towardsGoal {
                // Where the stick's line meets the goal line.
                let t = (goal.x - origin.x) / dir.x
                aimY = origin.y + dir.y * t
            } else if hasStick {
                aimY = dir.y > 0 ? 2.6 : -2.6
            } else {
                aimY = keeperY > 0 ? -2.4 : 2.4
            }
            switch config.shotAssist {
            case .assisted:
                // Assisted shots are pulled inside the posts and towards a corner.
                if abs(aimY) > 1.1 { aimY = (aimY > 0 ? 1 : -1) * (Pitch.goalHalfWidth - 0.8) }
                aimY = clamp(aimY, -Pitch.goalHalfWidth + 0.6, Pitch.goalHalfWidth - 0.6)
            case .semi:
                aimY = clamp(aimY, -Pitch.goalHalfWidth - 1.2, Pitch.goalHalfWidth + 1.2)
            case .manual:
                aimY = clamp(aimY, -12, 12)
            }
            let point = Vec2(goal.x, aimY)
            var intent = KickIntent(kind: kind, direction: (point - origin).normalized, power: max(power, 0.12), targetPoint: point)
            if kind == .chip {
                let keeperPos = keeper(1 - team).map { state.players[$0].pos } ?? goal
                let beyond = keeperPos + (goal - keeperPos).normalized * min(4.5, keeperPos.distance(to: goal) * 0.6)
                intent.targetPoint = origin.distance(to: goal) < 30 ? beyond : point
            }
            return intent

        case .clearance, .header:
            return KickIntent(kind: kind, direction: dir, power: power)
        }
    }

    /// The team-mate a pass played now would go to, for the interface to point out before the button is pressed.
    func passPreview(controller c: Int, stick: Vec2) -> Int? {
        guard state.phase == .play, state.controlled.indices.contains(c), setup.controllers[c].passAssist != .manual else { return nil }
        let i = state.controlled[c]
        guard i >= 0, state.owner == i else { return nil }
        let hasStick = stick.length > 0.25
        let dir = hasStick ? stick.normalized : Vec2(angle: state.players[i].facing)
        let cone = setup.controllers[c].passAssist == .assisted ? 1.5 : 0.5
        return chooseReceiver(i, direction: dir, cone: hasStick ? cone : 3.2, preferForward: false)
    }

    /// The team-mate a pass in `dir` is most plausibly meant for.
    func chooseReceiver(_ i: Int, direction dir: Vec2, cone: Double, preferForward: Bool, minDistance: Double = 2.5, ground: Bool = true) -> Int? {
        let p = state.players[i]
        let team = p.team
        let origin = ballXY
        var best: Int?
        var bestScore = 1e9
        for j in onPitch(team) where j != i {
            let q = state.players[j]
            if q.action == .down { continue }
            let to = q.pos + q.vel * 0.3 - origin
            let dist = to.length
            guard dist > minDistance, dist < 62 else { continue }
            let angle = abs(angleDelta(dir.angle, to.angle))
            guard angle < cone else { continue }
            if q.slot == 0, angle > 0.25 { continue }
            var score = angle * 30 + abs(dist - 15) * 0.3
            // Help that is worth having reads the game a little: a team-mate with an opponent standing in the way,
            // or with one on his shoulder, is a worse answer than the free man a few degrees to the side.
            var blocked = 0.0
            var space = 20.0
            for o in onPitch(1 - team) {
                let op = state.players[o].pos
                space = min(space, op.distance(to: q.pos))
                let (across, t) = distanceToSegment(op, origin, q.pos)
                guard t * dist > 0.6, t < 0.97 else { continue }
                // The further along the pass he stands, the longer he has to step across to it.
                let reach = min(3.6, 0.8 + max(0, t * dist / 14 - 0.22) * 4.6)
                if ground, across < reach { blocked = max(blocked, 1 - across / reach) }
                // Right on the passer's toes he blocks it whatever the angle.
                if ground, t * dist < 3.2, across < 1.3 { blocked = 1 }
            }
            score += blocked * 60 + (1 - unlerp(1.2, 4, space)) * 8
            if dist > 30 { score += (dist - 30) * 0.9 }
            if preferForward {
                score -= (relX(q.pos, team: team) - relX(origin, team: team)) * 0.25
                if q.role == .run { score -= 6 }
            }
            if score < bestScore {
                bestScore = score
                best = j
            }
        }
        return best
    }
}
