import Foundation

extension MatchEngine {
    // MARK: - Shape

    /// Where a formation slot wants to be for a given ball position. Anchors slide with the ball,
    /// squeeze towards its side and move up or down with the team's line.
    func anchor(team: Int, slot: Int, ball: Vec2, inPossession: Bool) -> Vec2 {
        let tactic = state.teams[team].tactic
        let slots = tactic.formation.slots
        let s = slots[clamp(slot, 0, slots.count - 1)]
        let d = direction(team)
        let ballRel = ball.x * d
        let mentality = Double(tactic.mentality.rawValue - 2)
        let depth = Double(tactic.lineDepth)
        let phase = state.teams[team].phase

        var back: Double
        var stretch: Double
        if inPossession {
            back = ballRel - 27 + depth * 0.12 + mentality * 3
            stretch = 46 + mentality * 1.5
            if phase == .counter { stretch += 6 }
            if phase == .buildUp { back -= 3 }
            back = clamp(back, -39, 12)
        } else {
            back = ballRel - 21 - (50 - depth) * 0.2 + mentality * 1.5
            stretch = 32
            switch phase {
            case .highPress: back += 7; stretch = 36
            case .lowBlock: back -= 7; stretch = 26
            case .transition: back -= 3
            default: break
            }
            back = clamp(back, -41, 4)
        }

        // Normalise the slot depth so 0 is the back line and 1 the highest forward.
        let rel = (s.depth - 0.2) / 0.54
        var x = back + rel * stretch
        switch tactic.instruction(for: slot) {
        case .stayBack, .holdPosition: x -= inPossession ? 7 : 2
        case .getForward: x += inPossession ? 7 : 0
        default: break
        }
        x = clamp(x, -46, 47)

        let widthFactor = inPossession ? 0.6 + Double(tactic.width) * 0.0036 : 0.42 + Double(tactic.width) * 0.0022
        var side = s.side
        switch tactic.instruction(for: slot) {
        case .cutInside where inPossession: side *= 0.62
        case .stayWide where inPossession: side = side == 0 ? 0 : (side > 0 ? 1 : -1) * max(abs(side), 0.9)
        default: break
        }
        var y = side * Pitch.halfWidth * widthFactor * d
        y += ball.y * (inPossession ? 0.22 : 0.42)
        y = clamp(y, -Pitch.halfWidth + 1.5, Pitch.halfWidth - 1.5)
        return Vec2(x * d, y)
    }

    /// Where the goalkeeper waits when nothing is coming at him: on the line from the ball to the middle of the goal.
    func keeperHome(team: Int, ball: Vec2) -> Vec2 {
        let goal = ownGoal(team)
        let to = ball - goal
        let distance = to.length
        guard distance > 0.5 else { return goal }
        var depth: Double
        if distance > 45 {
            depth = 7.5
        } else if distance > 22 {
            depth = lerp(2.2, 7.5, unlerp(22, 45, distance))
        } else {
            depth = clamp(distance * 0.13, 0.7, 2.6)
        }
        depth = min(depth, distance * 0.5)
        var p = goal + to.normalized * depth
        p.y = clamp(p.y, -Pitch.goalHalfWidth + 0.3, Pitch.goalHalfWidth - 0.3)
        return p
    }

    /// The line an attacker of `team` must not be beyond when the ball is played, as the team sees the pitch.
    func offsideLine(for team: Int) -> Double {
        var defenders = onPitch(1 - team).map { relX(state.players[$0].pos, team: team) }
        defenders.sort(by: >)
        let secondLast = defenders.count >= 2 ? defenders[1] : -Pitch.halfLength
        return max(relX(ballXY, team: team), secondLast, 0)
    }

    /// Rough value of having the ball at a point, 0...0.4. Rises towards the opposition goal and the middle.
    func zoneValue(_ p: Vec2, team: Int) -> Double {
        let rel = relX(p, team: team)
        let along = unlerp(-Pitch.halfLength, Pitch.halfLength, rel)
        let central = 1 - abs(p.y) / Pitch.halfWidth * 0.55
        var v = 0.01 + 0.3 * pow(along, 2.3) * central
        if Pitch.isInPenaltyArea(p, goalSide: direction(team)) { v += 0.07 }
        return v
    }

    // MARK: - Thinking

    mutating func thinkTeams(_ dt: Double) {
        for team in 0..<2 {
            if state.teams[team].requestTimer > 0 {
                state.teams[team].requestTimer -= dt
                if state.teams[team].requestTimer <= 0 { state.teams[team].requestedReceiver = nil }
            }
            if state.teams[team].keeperRush > 0 { state.teams[team].keeperRush -= dt }
            state.teams[team].thinkTimer -= dt
            if state.teams[team].thinkTimer <= 0 {
                state.teams[team].thinkTimer = 0.1
                updatePhase(team)
                assignRoles(team)
            }
        }
    }

    private mutating func updatePhase(_ team: Int) {
        let t = state.teams[team]
        let ballRel = relX(ballXY, team: team)
        let has = state.possessionTeam == team
        var phase: TeamPhase
        if has {
            let ahead = onPitch(1 - team).filter { relX(state.players[$0].pos, team: team) > ballRel + 2 && state.players[$0].slot != 0 }.count
            if t.phaseTime < 7, ahead <= 5, ballRel < 30, t.tactic.tempo > 35 {
                phase = .counter
            } else if ballRel < -18 {
                phase = .buildUp
            } else {
                phase = .positional
            }
        } else {
            let pressing = Double(t.tactic.pressing) * setup.difficultyFor(team: team, engine: self).pressAggression
            let chasing = state.score(team) < state.score(1 - team) && state.period == .secondHalf && state.clock > 25 * 60
            if t.phaseTime < 3.5, pressing > 62 {
                phase = .transition
            } else if (pressing > 66 || chasing), ballRel > -8 {
                phase = .highPress
            } else if ballRel < -24 || t.tactic.mentality.rawValue <= 1 && ballRel < -5 {
                phase = .lowBlock
            } else {
                phase = .midBlock
            }
        }
        state.teams[team].phase = phase
        state.teams[team].offsideLine = offsideLine(for: team)
    }

    private mutating func assignRoles(_ team: Int) {
        let squad = onPitch(team)
        let outfield = squad.filter { state.players[$0].slot != 0 }
        let has = state.possessionTeam == team
        let ball = ballXY
        let d = direction(team)
        let ownerIndex = state.owner
        let ownerMine = ownerIndex.map { state.players[$0].team == team } ?? false
        let phase = state.teams[team].phase
        let tactic = state.teams[team].tactic

        // Loose ball: the player who gets there first goes for it. A pass's target has first call.
        var chaser: Int?
        if ownerIndex == nil {
            var bestTime = 1e9
            for i in outfield where !state.players[i].isBusy {
                var time = interception(by: i)?.time ?? (state.players[i].pos.distance(to: ballRestPoint) / 7 + 2)
                if state.receiver == i { time -= 0.7 }
                if time < bestTime {
                    bestTime = time
                    chaser = i
                }
            }
        }

        // Without the ball: who closes down.
        var pressers: [Int] = []
        if !has || (ownerIndex != nil && !ownerMine) {
            let focus = ownerIndex.map { state.players[$0].pos } ?? ball
            let ranked = outfield.filter { !state.players[$0].isBusy }
                .sorted { state.players[$0].pos.distance(to: focus) < state.players[$1].pos.distance(to: focus) }
            var wanted = 1
            let ballRel = relX(ball, team: team)
            if phase == .highPress || ballRel < -30 { wanted = 2 }
            if state.teams[team].extraPress > 0 { wanted = 2 }
            // A human defender does the pressing himself unless he is far from it.
            let humans = ranked.filter { isHuman($0) && setup.controllers[controller(of: $0) ?? 0].lockedPlayerID == nil }
            let humanClose = humans.contains { state.players[$0].pos.distance(to: focus) < 11 }
            // With the simple controls a team-mate closes down as well: defending is not left to one pair of hands.
            if humanClose, humans.contains(where: { setup.controllers[controller(of: $0) ?? 0].twoButton }) { wanted = max(wanted, 2) }
            for i in ranked {
                if pressers.count >= wanted { break }
                if isHuman(i) {
                    if humanClose, humans.first == i { pressers.append(i) }
                    continue
                }
                if humanClose, pressers.isEmpty, state.teams[team].extraPress <= 0, wanted == 1 { continue }
                pressers.append(i)
            }
        }

        var marked = Set<Int>()
        let offside = state.teams[team].offsideLine
        let carrierPos = ownerMine ? state.players[ownerIndex!].pos : ball
        // The two nearest midfielders or defenders come to offer a simple pass.
        let supportPool = outfield.filter { $0 != ownerIndex && $0 != chaser }
            .sorted { state.players[$0].pos.distance(to: carrierPos) < state.players[$1].pos.distance(to: carrierPos) }
        let supporters = Set(supportPool.prefix(2))

        for i in outfield {
            if isPuppet(i) { continue }
            var p = state.players[i]
            if p.runTimer > 0 { p.runTimer -= 0.1 }
            let slotInfo = tactic.formation.slots[p.slot]
            let home = anchor(team: team, slot: p.slot, ball: ball, inPossession: has)
            var role: AIRole = .hold
            var target = home
            var effort = 0.55
            p.markIndex = nil

            if i == ownerIndex {
                role = .carrier
            } else if i == chaser {
                role = state.receiver == i ? .receive : .chase
            } else if pressers.contains(i) {
                role = .press
            } else if has {
                let ballRel = relX(ball, team: team)
                let myRel = relX(p.pos, team: team)
                let attacker = slotInfo.position.line == .attack || slotInfo.position == .am
                    || (slotInfo.position.isWide && slotInfo.position.line == .midfield && ballRel > 0)
                    || tactic.instruction(for: p.slot) == .getForward

                // Forwards look to run in behind when the ball is where it can be played to them.
                if attacker, p.runTimer <= 0, ownerMine, ballRel > -22, myRel > ballRel - 4, myRel < offside + 1.5,
                   offside - myRel < 9, tactic.instruction(for: p.slot) != .holdPosition {
                    let urge = phase == .counter ? 0.4 : 0.16 + Double(tactic.tempo) * 0.0015
                    if state.random.chance(urge) { p.runTimer = state.random.double(1.6, 2.6) }
                }

                if p.runTimer > 0 {
                    role = .run
                    // Good positional players bend the run along the line until the pass is hit;
                    // the others go early and are caught more often.
                    let disciplined = Double(p.attributes.positioning) > Double((i * 37 + state.tick / 150) % 70) + 22
                    let pastLine = disciplined && state.receiver != i ? -0.4 : 9.0
                    let lane = p.pos.y * 0.72
                    let rel = min(offside + pastLine, Pitch.halfLength - 4)
                    target = Vec2(max(rel, myRel + (disciplined ? 0 : 2)) * d, lane)
                    if disciplined, state.receiver != i {
                        target = Vec2(rel * d, lane + (lane >= 0 ? -3 : 3))
                    }
                    effort = 1
                } else if supporters.contains(i), ownerMine {
                    role = .support
                    target = supportSpot(for: i, home: home, carrier: carrierPos, team: team)
                    effort = 0.7
                } else {
                    role = slotInfo.position.isWide ? .width : .hold
                    // Do not stand offside waiting for the ball. Poor positional sense drifts beyond the line.
                    let margin = lerp(-1.1, 0.9, Double(p.attributes.positioning) / 99)
                    var rel = relX(home, team: team)
                    rel = min(rel, offside - margin)
                    target = Vec2(rel * d, home.y)
                    let gap = p.pos.distance(to: target)
                    effort = gap > 12 ? 1 : (gap > 6 ? 0.85 : 0.55)
                    if slotInfo.position.line == .defence { effort = min(effort, 0.8) }
                    if phase == .counter, slotInfo.position.line != .defence { effort = max(effort, 0.95) }
                }
            } else {
                // Defending: hold the shape, lean towards the nearest opponent in the zone.
                role = .cover
                var weight: Double
                switch phase {
                case .lowBlock: weight = 0.72
                case .highPress, .transition: weight = 0.62
                default: weight = 0.5
                }
                var bestOpponent: Int?
                var bestDistance = 12.0
                for j in state.teams[1 - team].squad where state.players[j].onPitch && state.players[j].slot != 0 {
                    if j == ownerIndex || marked.contains(j) { continue }
                    let dist = state.players[j].pos.distance(to: home)
                    if dist < bestDistance {
                        bestDistance = dist
                        bestOpponent = j
                    }
                }
                if let j = bestOpponent {
                    marked.insert(j)
                    role = .mark
                    p.markIndex = j
                    let q = state.players[j]
                    let goalSide = (ownGoal(team) - q.pos).normalized
                    let gap = lerp(3.0, 1.3, Double(p.attributes.marking) / 99)
                    let dangerNearGoal = unlerp(-15, -40, relX(q.pos, team: team))
                    weight = min(0.92, weight + dangerNearGoal * 0.3)
                    // Shade towards the passing lane as well as the man.
                    let spot = q.pos + goalSide * gap + (ball - q.pos).normalized * 0.8
                    target = home.lerp(to: spot, weight)
                }
                if slotInfo.position.line == .defence {
                    // The back line does not get dragged upfield.
                    let lineRel = relX(anchor(team: team, slot: 2, ball: ball, inPossession: false), team: team)
                    var rel = relX(target, team: team)
                    rel = min(rel, lineRel + 4)
                    target = Vec2(rel * d, target.y)
                }
                let far = p.pos.distance(to: target)
                effort = far > 14 ? 1 : (far > 6 ? 0.8 : 0.55)
                if phase == .transition { effort = max(effort, 0.9) }
            }

            if tactic.instruction(for: p.slot) == .pressMore, role == .cover || role == .mark,
               p.pos.distance(to: ball) < 14, pressers.count < 3 {
                role = .press
            }

            p.role = role
            if role != .carrier, role != .chase, role != .press, role != .receive {
                p.target = Pitch.clampInside(target, margin: -1)
                p.effort = effort
            }
            p.faceTarget = ball
            if !isHuman(i) {
                state.players[i].role = p.role
                state.players[i].target = p.target
                state.players[i].effort = p.effort
                state.players[i].faceTarget = p.faceTarget
            }
            state.players[i].runTimer = p.runTimer
            state.players[i].markIndex = p.markIndex
            if isHuman(i) { state.players[i].role = role }
        }
    }

    /// A spot near the carrier with a clear line to it.
    private func supportSpot(for i: Int, home: Vec2, carrier: Vec2, team: Int) -> Vec2 {
        let d = direction(team)
        var best = home
        var bestScore = -1e9
        let towards = home - carrier
        let base = towards.length > 16 ? carrier + towards.normalized * 14 : (towards.length < 7 ? carrier + (towards.length > 0.5 ? towards.normalized : Vec2(-d, 0)) * 8 : home)
        let offsets = [Vec2.zero, Vec2(0, 5), Vec2(0, -5), Vec2(4 * d, 3), Vec2(4 * d, -3), Vec2(-4 * d, 0)]
        for o in offsets {
            let c = Pitch.clampInside(base + o, margin: -2)
            var lane = 20.0
            var space = 20.0
            for j in state.teams[1 - team].squad where state.players[j].onPitch {
                let q = state.players[j].pos
                lane = min(lane, distanceToSegment(q, carrier, c).distance)
                space = min(space, q.distance(to: c))
            }
            let score = min(lane, 5) * 1.4 + min(space, 6) + (c.x - base.x) * d * 0.15 - c.distance(to: home) * 0.12
            if score > bestScore {
                bestScore = score
                best = c
            }
        }
        return best
    }
}

extension MatchSetup {
    /// Difficulty only applies to teams the computer plays; a human's AI team-mates play at Professional.
    func difficultyFor(team: Int, engine: MatchEngine) -> Difficulty {
        controllers.contains { $0.team == team } ? .professional : difficulty
    }
}
