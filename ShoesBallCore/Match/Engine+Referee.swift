import Foundation

extension MatchEngine {
    // MARK: - Ball out of play and goals

    mutating func checkBallOut() {
        let b = state.ball.pos
        let r = Pitch.ballRadius

        if BallPhysics.isInsideGoal(b) {
            scoreGoal(end: b.x > 0 ? 1 : -1)
            return
        }

        let overGoalLine = abs(b.x) > Pitch.halfLength + r
        let overTouchline = abs(b.y) > Pitch.halfWidth + r
        guard overGoalLine || overTouchline else { return }

        // A foul being played on does not vanish because the ball ran out.
        if let adv = state.advantage {
            whistleFoul(adv.foul)
            return
        }

        let lastTeam = state.lastTouch.map { state.players[$0].team } ?? 0
        state.offsideWatch = nil
        state.receiver = nil
        state.passer = nil
        state.owner = nil

        if overGoalLine {
            let end: Double = b.x > 0 ? 1 : -1
            // The team defending this end is the one attacking the other way.
            let defending = direction(0) == end ? 1 : 0
            if state.lastKickWasShot, state.shotTeam != defending, abs(b.y) < Pitch.goalHalfWidth + 2.5, b.z < Pitch.goalHeight + 1.5 {
                emit(.nearMiss(team: 1 - defending))
            }
            state.lastKickWasShot = false
            if lastTeam == defending {
                let corner = Vec2(end * (Pitch.halfLength - 0.4), (b.y >= 0 ? 1 : -1) * (Pitch.halfWidth - 0.4))
                state.teams[1 - defending].stats.corners += 1
                goDead(1.1, then: Restart(kind: .corner, team: 1 - defending, spot: corner, taker: -1))
            } else {
                let spot = Vec2(end * (Pitch.halfLength - Pitch.goalAreaDepth), b.y >= 0 ? 5.5 : -5.5)
                goDead(1.1, then: Restart(kind: .goalKick, team: defending, spot: spot, taker: -1))
            }
        } else {
            state.lastKickWasShot = false
            let spot = Vec2(clamp(b.x, -Pitch.halfLength + 0.5, Pitch.halfLength - 0.5), (b.y >= 0 ? 1 : -1) * Pitch.halfWidth)
            goDead(0.9, then: Restart(kind: .throwIn, team: 1 - lastTeam, spot: spot, taker: -1))
        }
    }

    mutating func goDead(_ seconds: Double, then restart: Restart?) {
        state.phase = .dead
        state.phaseTimer = seconds
        state.pendingRestart = restart
        state.advantage = nil
        for i in state.players.indices {
            state.players[i].intent = nil
            state.players[i].charge = 0
            state.players[i].charging = nil
            if state.players[i].action == .hold || state.players[i].action == .shield { state.players[i].action = .none }
        }
        considerSubstitutions()
    }

    private mutating func scoreGoal(end: Double) {
        let team = direction(0) == end ? 0 : 1
        state.advantage = nil
        state.offsideWatch = nil
        state.teams[team].stats.goals += 1

        var scorer = state.lastTouch ?? onPitch(team).last ?? 0
        var ownGoal = state.players[scorer].team != team
        // A deflection off a defender on its way in still belongs to the man who shot.
        if ownGoal, state.lastKickWasShot || state.shotTimer > 0, let shooter = lastShooter(team: team) {
            scorer = shooter
            ownGoal = false
        }
        var assist: Int?
        if !ownGoal, let prev = state.previousTouch, prev != scorer, state.players[prev].team == team {
            assist = prev
        }
        let penalty = state.lastKickKind == .penalty

        if !ownGoal {
            state.players[scorer].stats.goals += 1
            addRating(scorer, 1.0, .goal)
            if let a = assist {
                state.players[a].stats.assists += 1
                state.players[a].stats.keyPasses += 1
                addRating(a, 0.6, .assist)
            }
            if let k = state.shots.lastIndex(where: { $0.team == team }) {
                state.shots[k].goal = true
                state.shots[k].onTarget = true
            }
        } else {
            addRating(scorer, -0.7, .conceded)
        }
        for i in onPitch(1 - team) where state.players[i].slot <= 4 {
            addRating(i, state.players[i].slot == 0 ? -0.3 : -0.12, .conceded)
        }

        state.goals.append(GoalRecord(team: team, scorerID: state.players[scorer].playerID, scorerName: state.players[scorer].name,
                                      assistID: assist.map { state.players[$0].playerID }, minute: state.minute + 1,
                                      ownGoal: ownGoal, penalty: penalty))
        emit(.goal(team: team, scorer: scorer, assist: assist, ownGoal: ownGoal, minute: state.minute + 1))
        emit(.whistle(.short))

        state.lastKickWasShot = false
        state.scorer = ownGoal ? nil : scorer
        state.kickoffTeam = 1 - team
        state.phase = .goal
        state.phaseTimer = 4.4
        state.owner = nil
        state.receiver = nil
        state.passer = nil
        state.danger = 1
        for i in state.players.indices where state.players[i].onPitch {
            state.players[i].intent = nil
            state.players[i].charge = 0
            state.players[i].charging = nil
            if state.players[i].team == team {
                state.players[i].action = .celebrate
                state.players[i].actionTime = 0
            } else if !state.players[i].isBusy || state.players[i].action == .hold {
                state.players[i].action = .none
            }
        }
        considerSubstitutions()
    }

    private func lastShooter(team: Int) -> Int? {
        guard let record = state.shots.last, record.team == team else { return nil }
        return state.players.firstIndex { $0.playerID == record.player && $0.team == team }
    }

    /// Scoring side runs to the scorer; the scorer goes where the stick points, or to the nearest corner.
    mutating func celebrate(_ dt: Double) {
        guard let scorer = state.scorer else {
            for i in state.players.indices where state.players[i].onPitch {
                state.players[i].target = state.players[i].pos
                state.players[i].effort = 0
            }
            return
        }
        let team = state.players[scorer].team
        var runTo = Vec2((Pitch.halfLength - 3) * direction(team), (state.players[scorer].pos.y >= 0 ? 1 : -1) * (Pitch.halfWidth - 3))
        if let c = controller(of: scorer), state.inputs[c].move.length > 0.3 {
            runTo = state.players[scorer].pos + state.inputs[c].move.normalized * 8
        }
        runTo = Pitch.clampInside(runTo, margin: 2)
        for i in state.players.indices where state.players[i].onPitch {
            if i == scorer {
                state.players[i].target = runTo
                state.players[i].effort = state.phaseTimer > 1.4 ? 0.8 : 0.1
            } else if state.players[i].team == team {
                let offset = Vec2(angle: Double(i) * 1.7, length: 1.6)
                state.players[i].target = state.players[scorer].pos + offset
                state.players[i].effort = state.players[i].slot == 0 ? 0.2 : 0.75
            } else {
                state.players[i].target = state.players[i].pos
                state.players[i].effort = 0
            }
            state.players[i].faceTarget = nil
        }
    }

    // MARK: - Offside

    mutating func snapshotOffside(kicker: Int) {
        let team = state.players[kicker].team
        let ballRel = relX(ballXY, team: team)
        var defenders = onPitch(1 - team).map { relX(state.players[$0].pos, team: team) }
        defenders.sort(by: >)
        let secondLast = defenders.count >= 2 ? defenders[1] : -Pitch.halfLength
        let line = max(ballRel, secondLast, 0)
        var offside: [Int] = []
        var spots: [Vec2] = []
        for j in onPitch(team) where j != kicker {
            // Level is onside, and the attacker gets the benefit of the doubt.
            if relX(state.players[j].pos, team: team) > line + 0.3 {
                offside.append(j)
                spots.append(state.players[j].pos)
            }
        }
        state.offsideWatch = offside.isEmpty ? nil
            : OffsideWatch(players: offside, team: team, lineX: line * direction(team), spotByPlayer: spots)
    }

    mutating func callOffside(_ i: Int, lineX: Double) {
        let team = state.players[i].team
        state.teams[team].stats.offsides += 1
        emit(.offside(player: i, lineX: lineX))
        emit(.whistle(.short))
        state.possessionTeam = 1 - team
        state.owner = nil
        state.receiver = nil
        state.passer = nil
        state.lastKickWasShot = false
        let spot = Pitch.clampInside(state.players[i].pos, margin: -1)
        goDead(1.2, then: Restart(kind: .indirectFreeKick, team: 1 - team, spot: spot, taker: -1))
    }

    // MARK: - Fouls

    /// The referee's view of a coming together. Below his threshold it is a fair challenge.
    mutating func judgeContact(by: Int, on: Int, severity: Double, wonBall: Bool) {
        guard state.phase == .play else { return }
        let fouler = state.players[by]
        let victim = state.players[on]
        guard fouler.team != victim.team else { return }

        if severity < setup.referee.foulThreshold {
            // Fair, but a firm one still knocks the other player off the ball.
            if !wonBall, severity > setup.referee.foulThreshold * 0.6, victim.action == .none {
                begin(.stumble, for: on, duration: 0.3)
            }
            return
        }

        let spot = Pitch.clampInside(victim.pos, margin: -0.5)
        let penalty = Pitch.isInPenaltyArea(spot, goalSide: -direction(fouler.team))
        var record = FoulRecord(by: by, on: on, spot: spot, severity: severity, penalty: penalty,
                                deniedGoal: deniesGoal(victim: on, fouler: by))
        record.indirect = false

        state.players[by].stats.fouls += 1
        state.players[on].stats.fouled += 1
        state.teams[fouler.team].stats.fouls += 1
        addRating(by, -0.1, .foul)
        begin(.down, for: on, duration: 1.0 + severity * 1.4)
        if state.owner == on { state.owner = nil }

        if setup.rules.injuries, severity > 0.62, state.random.chance((severity - 0.55) * 0.35) {
            state.players[on].injured = true
            emit(.injury(player: on))
        }

        // Play on when the fouled side still has the ball in a useful place.
        if !penalty, let owner = state.owner, owner != on, state.players[owner].team == victim.team,
           relX(ballXY, team: victim.team) > -15, !state.players[on].injured {
            state.advantage = Advantage(team: victim.team, spot: spot, remaining: 3.0, foul: record)
            emit(.foul(by: by, on: on, severity: severity))
            emit(.advantage(team: victim.team))
            queueCard(for: record)
            return
        }
        emit(.foul(by: by, on: on, severity: severity))
        queueCard(for: record)
        whistleFoul(record, cardQueued: true)
    }

    private func deniesGoal(victim: Int, fouler: Int) -> Bool {
        let v = state.players[victim]
        let team = v.team
        let goal = targetGoal(team)
        guard v.pos.distance(to: goal) < 30, ballXY.distance(to: v.pos) < 3.5 else { return false }
        let victimRel = relX(v.pos, team: team)
        for j in onPitch(1 - team) where j != fouler && state.players[j].slot != 0 {
            let q = state.players[j]
            if relX(q.pos, team: team) > victimRel - 1, abs(q.pos.y - v.pos.y) < 12 { return false }
        }
        return true
    }

    private mutating func queueCard(for foul: FoulRecord) {
        let ref = setup.referee
        var red = foul.severity >= ref.redThreshold
        var yellow = foul.severity >= ref.yellowThreshold
        if foul.deniedGoal {
            // Denying a clear chance: sent off, unless the penalty already restores it.
            if foul.penalty { yellow = true } else { red = true }
        }
        if state.players[foul.by].stats.fouls >= 4 { yellow = true }
        if red {
            state.pendingCards.append(PendingCard(player: foul.by, red: true))
        } else if yellow {
            state.pendingCards.append(PendingCard(player: foul.by, red: false))
        }
    }

    mutating func whistleFoul(_ foul: FoulRecord, cardQueued: Bool = true) {
        emit(.whistle(.short))
        state.advantage = nil
        state.offsideWatch = nil
        state.owner = nil
        state.receiver = nil
        state.passer = nil
        state.lastKickWasShot = false
        let team = state.players[foul.on].team
        state.possessionTeam = team
        let delay = 1.5 + (state.pendingCards.isEmpty ? 0 : 0.9)
        if foul.penalty {
            let end = direction(team)
            let spot = Vec2(end * (Pitch.halfLength - Pitch.penaltySpotDistance), 0)
            goDead(delay + 0.4, then: Restart(kind: .penalty, team: team, spot: spot, taker: -1))
        } else {
            goDead(delay, then: Restart(kind: foul.indirect ? .indirectFreeKick : .freeKick, team: team, spot: foul.spot, taker: -1))
        }
    }

    mutating func updateAdvantage(_ dt: Double) {
        guard var adv = state.advantage else { return }
        adv.remaining -= dt
        let lost = state.owner.map { state.players[$0].team != adv.team } ?? false
        if lost, adv.remaining > 0.6 {
            // The advantage never came: back for the free kick.
            whistleFoul(adv.foul)
            return
        }
        if adv.remaining <= 0 {
            state.advantage = nil
            emit(.advantageOver)
        } else {
            state.advantage = adv
        }
    }

    // MARK: - Cards

    mutating func showPendingCards() {
        guard !state.pendingCards.isEmpty else { return }
        let cards = state.pendingCards
        state.pendingCards.removeAll()
        for card in cards {
            let i = card.player
            guard state.players[i].onPitch else { continue }
            let team = state.players[i].team
            if card.red {
                state.teams[team].stats.redCards += 1
                emit(.card(player: i, kind: .red))
                addRating(i, -1.5, .card)
                sendOff(i)
            } else {
                state.players[i].yellowCards += 1
                state.teams[team].stats.yellowCards += 1
                if state.players[i].yellowCards >= 2 {
                    state.teams[team].stats.redCards += 1
                    emit(.card(player: i, kind: .secondYellow))
                    addRating(i, -1.2, .card)
                    sendOff(i)
                } else {
                    emit(.card(player: i, kind: .yellow))
                    addRating(i, -0.3, .card)
                }
            }
        }
    }

    private mutating func sendOff(_ i: Int) {
        let team = state.players[i].team
        let wasKeeper = state.players[i].slot == 0
        state.players[i].onPitch = false
        state.players[i].sentOff = true
        state.players[i].action = .none
        if state.owner == i { state.owner = nil }
        if wasKeeper {
            // Someone has to go in goal: a substitute keeper if a change is left, otherwise an outfielder.
            let bench = state.teams[team].squad.filter { !state.players[$0].onPitch && !state.players[$0].hasPlayed && state.players[$0].naturalPosition == .gk }
            let forwards = onPitch(team).sorted { state.players[$0].slot > state.players[$1].slot }
            if let gk = bench.first, let sacrifice = forwards.first, canSubstitute(team: team) {
                state.players[sacrifice].slot = 0
                applySubstitution(team: team, off: sacrifice, on: gk)
            } else if let stand = forwards.first {
                state.players[stand].slot = 0
            }
        }
        reassignControlIfNeeded()
    }

    // MARK: - Substitutions

    func substitutionsAllowed(team: Int) -> Int {
        setup.rules.substitutions + (state.teams[team].extraSubstitutionGranted ? 1 : 0)
    }

    func canSubstitute(team: Int) -> Bool {
        let t = state.teams[team]
        guard t.substitutionsMade < substitutionsAllowed(team: team) else { return false }
        let betweenPeriods = state.phase == .halfTime || state.phase == .periodBreak
        return betweenPeriods || t.windowsUsed < setup.rules.substitutionWindows + (t.extraSubstitutionGranted ? 1 : 0)
    }

    /// Players on the bench who may still come on.
    func availableBench(team: Int) -> [Int] {
        state.teams[team].squad.filter { !state.players[$0].onPitch && !state.players[$0].hasPlayed }
    }

    /// Asks for a change. It happens at once between periods, otherwise at the next stoppage.
    @discardableResult
    mutating func requestSubstitution(team: Int, off: Int, on: Int) -> Bool {
        guard state.players.indices.contains(off), state.players.indices.contains(on) else { return false }
        guard state.players[off].team == team, state.players[on].team == team else { return false }
        guard state.players[off].onPitch, !state.players[on].onPitch, !state.players[on].hasPlayed else { return false }
        let queued = state.pendingSubstitutions.filter { $0.team == team }
        guard state.teams[team].substitutionsMade + queued.count < substitutionsAllowed(team: team) else { return false }
        guard !queued.contains(where: { $0.off == off || $0.on == on }) else { return false }
        guard canSubstitute(team: team) || !queued.isEmpty else { return false }
        state.pendingSubstitutions.append(PendingSubstitution(team: team, off: off, on: on))
        if state.phase == .halfTime || state.phase == .periodBreak || state.phase == .restart {
            events.removeAll(keepingCapacity: true)
            runPendingSubstitutions()
        }
        return true
    }

    mutating func runPendingSubstitutions() {
        guard !state.pendingSubstitutions.isEmpty else { return }
        let pending = state.pendingSubstitutions
        state.pendingSubstitutions.removeAll()
        let inPlayWindow = !(state.phase == .halfTime || state.phase == .periodBreak)
        for team in 0..<2 {
            let mine = pending.filter { $0.team == team }
            guard !mine.isEmpty else { continue }
            var made = false
            for sub in mine where state.players[sub.off].onPitch && !state.players[sub.on].onPitch {
                guard state.teams[team].substitutionsMade < substitutionsAllowed(team: team) else { break }
                applySubstitution(team: team, off: sub.off, on: sub.on)
                made = true
            }
            if made, inPlayWindow { state.teams[team].windowsUsed += 1 }
        }
    }

    private mutating func applySubstitution(team: Int, off: Int, on: Int) {
        let slot = state.players[off].slot
        state.players[on].slot = slot
        state.players[on].onPitch = true
        state.players[on].hasPlayed = true
        state.players[on].pos = state.players[off].pos
        state.players[on].vel = .zero
        state.players[on].facing = state.players[off].facing
        state.players[on].target = state.players[off].pos
        if state.restart?.taker == off { state.restart?.taker = on }
        state.players[off].onPitch = false
        state.players[off].subbedOff = true
        state.players[off].slot = -1
        state.players[off].action = .none
        // Out of position costs the newcomer the same as it would a starter.
        let slotPosition = state.teams[team].tactic.formation.slots[max(slot, 0)].position
        let familiarity = state.players[on].naturalPosition.familiarity(with: slotPosition)
        if familiarity < 0.999 {
            for key in Attributes.Key.allCases where !Attributes.Key.physical.contains(key) {
                state.players[on].attributes[key] = Int((Double(state.players[on].attributes[key]) * familiarity).rounded())
            }
        }
        state.teams[team].substitutionsMade += 1
        emit(.substitution(team: team, off: off, on: on))
        if state.owner == off { state.owner = nil }
        if state.receiver == off { state.receiver = nil }
        for c in state.controlled.indices where state.controlled[c] == off {
            if setup.controllers[c].lockedPlayerID != nil {
                state.controlled[c] = -1
            } else {
                state.controlled[c] = on
            }
        }
    }

    /// Forced changes for injured players, and the coach's own changes for teams the AI runs.
    private mutating func considerSubstitutions() {
        for team in 0..<2 {
            // Injuries first: nobody plays on hurt.
            for i in onPitch(team) where state.players[i].injured {
                let already = state.pendingSubstitutions.contains { $0.off == i }
                if already { continue }
                if let replacement = bestReplacement(for: i, team: team),
                   state.teams[team].substitutionsMade + state.pendingSubstitutions.filter({ $0.team == team }).count < substitutionsAllowed(team: team) {
                    state.pendingSubstitutions.append(PendingSubstitution(team: team, off: i, on: replacement))
                } else {
                    // No changes left: the team carries on a man short.
                    state.players[i].onPitch = false
                    state.players[i].subbedOff = true
                    if state.players[i].slot == 0, let stand = onPitch(team).sorted(by: { state.players[$0].slot > state.players[$1].slot }).first {
                        state.players[stand].slot = 0
                    }
                    reassignControlIfNeeded()
                }
            }
            guard !teamIsHuman(team) || setup.controllers.allSatisfy({ $0.lockedPlayerID != nil }) else { continue }
            guard state.minute >= 58, canSubstitute(team: team) else { continue }
            let queued = state.pendingSubstitutions.filter { $0.team == team }.count
            guard queued == 0, state.teams[team].substitutionsMade < min(4, substitutionsAllowed(team: team)) else { continue }
            // Freshen up the most tired outfield player.
            let locked = Set(setup.controllers.compactMap { $0.lockedPlayerID })
            let tired = onPitch(team)
                .filter { state.players[$0].slot != 0 && !locked.contains(state.players[$0].playerID) }
                .min { state.players[$0].condition < state.players[$1].condition }
            if let off = tired, state.players[off].condition < 0.62, let on = bestReplacement(for: off, team: team) {
                state.pendingSubstitutions.append(PendingSubstitution(team: team, off: off, on: on))
            }
        }
    }

    private func bestReplacement(for i: Int, team: Int) -> Int? {
        let slot = max(state.players[i].slot, 0)
        let position = state.teams[team].tactic.formation.slots[slot].position
        let taken = Set(state.pendingSubstitutions.map { $0.on })
        let bench = availableBench(team: team).filter { !taken.contains($0) && !state.players[$0].injured }
        return bench.max {
            score(of: $0, at: position) < score(of: $1, at: position)
        }
    }

    private func score(of i: Int, at position: Position) -> Double {
        let p = state.players[i]
        return Double(p.attributes.overall(for: position)) * p.naturalPosition.familiarity(with: position)
    }

    // MARK: - Tactics during the match

    mutating func setTactic(_ tactic: Tactic, team: Int) {
        state.teams[team].tactic = tactic
        state.teams[team].thinkTimer = 0
    }

    /// Swaps the roles of two players of the same team who are on the pitch.
    mutating func swapSlots(_ a: Int, _ b: Int) {
        guard state.players.indices.contains(a), state.players.indices.contains(b) else { return }
        guard state.players[a].team == state.players[b].team, state.players[a].onPitch, state.players[b].onPitch else { return }
        let s = state.players[a].slot
        state.players[a].slot = state.players[b].slot
        state.players[b].slot = s
    }
}
