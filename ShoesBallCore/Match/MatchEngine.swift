import Foundation

/// Switches the practice drills flip on the engine they wrap. A normal match never sets them,
/// so it plays exactly as it would without them.
struct PracticeHooks {
    /// Players a drill moves by hand: the team and player AI leave their targets alone.
    var puppets: Set<Int> = []
    /// The human steers and dives with the goalkeeper himself instead of only watching the AI do it.
    var manualKeeper = false
    /// The AI keeper waits on his line for the shot instead of coming out to meet a lone attacker.
    var keeperHoldsLine = false
}

/// The whole match as a value: feed it one `PadInput` per controller every step and read the state back.
/// Nothing here knows about the screen, which is what lets whole matches run in tests and replays
/// be rebuilt from a snapshot plus the inputs that followed it.
struct MatchEngine {
    static let dt = 1.0 / 60.0

    var state: MatchState
    /// Events raised by the most recent step.
    var events: [MatchEvent] = []

    /// Sampled free path of the ball, refreshed a few times per second for the AI.
    var ballPath: [Ball] = []
    static let pathInterval = 0.1
    static let pathDuration = 3.6

    /// Nil in every real match. Not part of the saved state: a drill is rebuilt, never resumed.
    var practice: PracticeHooks?

    var setup: MatchSetup { state.setup }
    /// Match seconds that pass per real second.
    var clockScale: Double { 2700.0 / state.setup.rules.halfSeconds }
    var weather: Weather { state.setup.weather }
    /// The second leg of a tie always needs a winner over the two matches.
    var allowsExtraTime: Bool { state.setup.rules.extraTime || state.setup.aggregate != nil }
    var allowsShootout: Bool { state.setup.rules.shootout || state.setup.aggregate != nil }

    // MARK: - Construction

    /// Picks a match up again from a saved state.
    init(state: MatchState) {
        self.state = state
        // The path the AI was reading is rebuilt from the ball it was sampled from, so play continues identically.
        ballPath = BallPhysics.path(state.pathBall, duration: MatchEngine.pathDuration,
                                    interval: MatchEngine.pathInterval, weather: state.setup.weather)
    }

    init(setup: MatchSetup) {
        var random = SeededRandom(seed: setup.seed)
        var players: [MatchPlayer] = []
        var teams: [TeamState] = []

        for (t, side) in [setup.home, setup.away].enumerated() {
            var team = TeamState(name: side.name, shortName: side.shortName, clubID: side.clubID, kit: side.kit,
                                 keeperKit: side.keeperKit, crest: side.crest, tactic: side.tactic)
            let slots = side.tactic.formation.slots
            for (i, p) in side.starters.prefix(11).enumerated() {
                var mp = MatchEngine.makePlayer(p, index: players.count, team: t, slotPosition: slots[i].position, rules: setup.rules)
                mp.slot = i
                mp.onPitch = true
                mp.hasPlayed = true
                team.squad.append(mp.index)
                players.append(mp)
            }
            for p in side.bench {
                let mp = MatchEngine.makePlayer(p, index: players.count, team: t, slotPosition: p.position, rules: setup.rules)
                team.squad.append(mp.index)
                players.append(mp)
            }
            team.thinkTimer = Double(t) * 0.05
            teams.append(team)
        }

        // A clashing away kit is swapped for its inverse so the teams can always be told apart.
        if teams.count == 2, teams[0].kit.isHardToTell(from: teams[1].kit) {
            teams[1].kit = teams[1].kit.changeStrip(against: teams[0].kit)
        }
        // Each keeper must stand apart from both sets of outfield players, and from the other keeper.
        for t in teams.indices {
            var others = teams.map { $0.kit.look }
            if t > 0 { others.append(teams[0].keeperKit.primary) }
            func clear(_ c: RGB) -> Double { others.map { c.distance(to: $0) }.min() ?? 1 }
            guard clear(teams[t].keeperKit.look) < 0.25 else { continue }
            let options = [0x2FBF71, 0xFACC15, 0xA855F7, 0x94A3B8, 0x0A0A0F, 0xF97316, 0x38BDF8].map { RGB(UInt32($0)) }
            if let colour = options.max(by: { clear($0) < clear($1) }) {
                teams[t].keeperKit = Kit(pattern: .plain, primary: colour, secondary: RGB(0x0A0A0F), shorts: colour, socks: colour)
            }
        }

        state = MatchState(setup: setup, random: random.fork(1))
        state.players = players
        state.teams = teams
        state.inputs = Array(repeating: .idle, count: setup.controllers.count)
        state.previousInputs = state.inputs
        state.controlled = Array(repeating: -1, count: setup.controllers.count)
        state.firstKickoffTeam = random.chance(0.5) ? 0 : 1
        state.kickoffTeam = state.firstKickoffTeam

        if let scenario = setup.scenario {
            applyScenario(scenario)
        }
        if state.phase != .shootout {
            beginKickOff(team: state.kickoffTeam)
        }
        assignInitialControl()
        emit(.periodStarted(state.period))
    }

    private static func makePlayer(_ p: Player, index: Int, team: Int, slotPosition: Position, rules: MatchRules) -> MatchPlayer {
        var attributes = p.attributes
        // Out of position: technique and reading of the game suffer, legs do not.
        let familiarity = p.position.familiarity(with: slotPosition)
        // Form and morale nudge the same attributes by a few percent either way.
        let mood = 1 + (Double(p.form - 50) / 50) * 0.02 + (Double(p.morale - 60) / 40) * 0.015
        let factor = familiarity * mood
        if abs(factor - 1) > 0.001 {
            for key in Attributes.Key.allCases where !Attributes.Key.physical.contains(key) {
                attributes[key] = Int((Double(attributes[key]) * factor).rounded())
            }
        }
        var mp = MatchPlayer(index: index, team: team, playerID: p.id, name: p.shirtName, number: p.number,
                             naturalPosition: p.position, attributes: attributes, appearance: p.appearance,
                             foot: p.foot, boot: p.boot,
                             effects: rules.neutralBoots ? .neutral : BootCatalog.effects(for: p.boot), age: p.age)
        mp.condition = clamp(0.55 + Double(p.fitness) / 100 * 0.45, 0.55, 1)
        mp.energy = mp.condition
        return mp
    }

    private mutating func applyScenario(_ scenario: MatchScenario) {
        state.teams[0].stats.goals = scenario.homeGoals
        state.teams[1].stats.goals = scenario.awayGoals
        for (team, count) in [(0, scenario.homeSentOff), (1, scenario.awaySentOff)] where count > 0 {
            // The furthest forward players leave first, as a coach would rearrange.
            let outfield = state.teams[team].squad.filter { state.players[$0].onPitch && state.players[$0].slot > 0 }
            for i in outfield.suffix(count) {
                state.players[i].onPitch = false
                state.players[i].sentOff = true
                state.teams[team].stats.redCards += 1
            }
        }
        if scenario.startWithShootout {
            state.period = .shootout
            beginShootout()
            return
        }
        let minute = clamp(scenario.minute, 0, 119)
        if minute >= 105 {
            state.period = .extraSecond
            state.wentToExtraTime = true
        } else if minute >= 90 {
            state.period = .extraFirst
            state.wentToExtraTime = true
        } else if minute >= 45 {
            state.period = .secondHalf
        }
        state.clock = Double(minute - state.period.startMinute) * 60
        state.homeDirection = (state.period == .secondHalf || state.period == .extraSecond) ? -1 : 1
        // Tired legs for a match that is already under way.
        let wear = Double(minute) / 90 * 0.3
        for i in state.players.indices where state.players[i].onPitch {
            state.players[i].condition = max(0.5, state.players[i].condition - wear)
            state.players[i].energy = state.players[i].condition
        }
    }

    // MARK: - Small helpers

    mutating func emit(_ event: MatchEvent) {
        events.append(event)
    }

    func direction(_ team: Int) -> Double { state.direction(of: team) }

    /// Position along the pitch as the team sees it: negative near its own goal, positive near the other.
    func relX(_ p: Vec2, team: Int) -> Double { p.x * direction(team) }

    func ownGoal(_ team: Int) -> Vec2 { Vec2(-Pitch.halfLength * direction(team), 0) }
    func targetGoal(_ team: Int) -> Vec2 { Vec2(Pitch.halfLength * direction(team), 0) }

    func onPitch(_ team: Int) -> [Int] {
        state.teams[team].squad.filter { state.players[$0].onPitch }
    }

    func keeper(_ team: Int) -> Int? {
        state.teams[team].squad.first { state.players[$0].onPitch && state.players[$0].slot == 0 }
    }

    func isHuman(_ index: Int) -> Bool {
        state.controlled.contains(index)
    }

    func isPuppet(_ index: Int) -> Bool {
        practice?.puppets.contains(index) ?? false
    }

    func controller(of index: Int) -> Int? {
        state.controlled.firstIndex(of: index)
    }

    func teamIsHuman(_ team: Int) -> Bool {
        setup.controllers.contains { $0.team == team }
    }

    var ballXY: Vec2 { state.ball.pos.xy }

    mutating func addRating(_ player: Int, _ delta: Double, _ reason: RatingReason) {
        state.players[player].stats.rating = clamp(state.players[player].stats.rating + delta, 1, 10)
        emit(.rating(player: player, delta: delta, reason: reason))
    }

    // MARK: - Step

    /// Advances the match by one fixed step and returns what happened in it.
    @discardableResult
    mutating func step(inputs: [PadInput] = []) -> [MatchEvent] {
        events.removeAll(keepingCapacity: true)
        state.tick += 1
        state.previousInputs = state.inputs
        for c in state.inputs.indices {
            state.inputs[c] = c < inputs.count ? inputs[c] : .idle
        }

        switch state.phase {
        case .play:
            stepPlay()
        case .dead:
            stepDead()
        case .restart:
            stepRestart()
        case .goal:
            stepGoalCelebration()
        case .shootout:
            stepShootout()
        case .halfTime, .periodBreak, .finished:
            break
        }
        return events
    }

    private mutating func stepPlay() {
        let dt = MatchEngine.dt
        advanceClock(dt)
        refreshBallPath()
        thinkTeams(dt)
        applyHumanInputs(dt)
        thinkPlayers(dt)
        updateActions(dt)
        movePlayers(dt)
        giveKeeperRoom(dt)
        resolveCollisions()
        resolveBallContacts(dt)
        stepBall(dt)
        updateOwnership(dt)
        guard state.phase == .play else { return }
        checkBallOut()
        guard state.phase == .play else { return }
        updateAdvantage(dt)
        updateDanger(dt)
        checkPeriodEnd()
    }

    /// Where players come on and go off: the halfway line, on the side of their own bench.
    static func changeGate(team: Int) -> Vec2 { Vec2((team == 0 ? -1.0 : 1.0) * 3.5, Pitch.halfWidth - 0.3) }

    /// The nearest point on the boundary: a replaced player leaves there, not across the whole pitch.
    static func nearestWayOff(from pos: Vec2) -> Vec2 {
        let toSide = Pitch.halfWidth - abs(pos.y), toEnd = Pitch.halfLength - abs(pos.x)
        if toSide <= toEnd { return Vec2(pos.x, (pos.y < 0 ? -1 : 1) * (Pitch.halfWidth - 0.3)) }
        return Vec2((pos.x < 0 ? -1 : 1) * (Pitch.halfLength - 0.3), pos.y)
    }

    private mutating func stepDead() {
        let dt = MatchEngine.dt
        // The watch is stopped while a change is being made.
        if state.changeClock == nil { advanceClock(dt, stopped: true) }
        // Players ease off while the referee sorts things out.
        for i in state.players.indices where state.players[i].onPitch {
            if state.players[i].action == .none || state.players[i].action == .shield {
                state.players[i].target = state.players[i].pos
                state.players[i].effort = 0
            }
        }
        // A change is made the way it is on any ground: the man coming off leaves by the nearest line while his
        // replacement waits at halfway, and only then does the game go on. A man who is down hurt is not waited for.
        var stillLeaving = false
        if state.changeClock != nil {
            for sub in state.pendingSubstitutions where state.players[sub.off].onPitch && state.players[sub.off].slot != 0 {
                guard state.players[sub.off].action != .down, !state.players[sub.off].sentOff else { continue }
                let gate = MatchEngine.nearestWayOff(from: state.players[sub.off].pos)
                guard state.players[sub.off].pos.distance(to: gate) > 1.2 else { continue }
                stillLeaving = true
                state.players[sub.off].target = gate
                state.players[sub.off].effort = 0.75
                state.players[sub.off].faceTarget = nil
            }
        }
        updateActions(dt)
        movePlayers(dt, idle: true)
        stepBall(dt)
        state.phaseTimer -= dt
        if state.phaseTimer <= 0 {
            showPendingCards()
            if !state.pendingSubstitutions.isEmpty {
                let waited = state.changeClock ?? 0
                // Nobody is kept waiting for a man at the far corner: after a few seconds the change is made.
                if waited == 0 || (stillLeaving && waited < 6) {
                    state.changeClock = waited + dt
                    return
                }
            }
            state.changeClock = nil
            runPendingSubstitutions()
            if let next = state.pendingRestart {
                state.pendingRestart = nil
                place(next)
            } else {
                state.phase = .play
            }
        }
    }

    private mutating func stepGoalCelebration() {
        let dt = MatchEngine.dt
        advanceClock(dt, stopped: true)
        celebrate(dt)
        updateActions(dt)
        movePlayers(dt, idle: true)
        stepBall(dt)
        state.phaseTimer -= dt
        if state.phaseTimer <= 0 {
            for i in state.players.indices where state.players[i].action == .celebrate {
                state.players[i].action = .none
            }
            showPendingCards()
            runPendingSubstitutions()
            beginKickOff(team: state.kickoffTeam)
        }
    }

    mutating func stepBall(_ dt: Double) {
        var contacts: [BallContact] = []
        BallPhysics.step(&state.ball, dt: dt, weather: weather, contacts: &contacts)
        for c in contacts {
            switch c {
            case .bounce(let speed): emit(.bounce(speed: speed))
            case .post(let speed):
                emit(.post(speed: speed))
                if state.lastKickWasShot, let team = state.shotTeam { emit(.nearMiss(team: team)) }
            case .net: emit(.net)
            }
        }
    }

    mutating func refreshBallPath() {
        if state.tick % 4 == 0 || ballPath.isEmpty {
            refreshBallPathNow()
        }
    }

    // MARK: - Clock and periods

    private mutating func advanceClock(_ dt: Double, stopped: Bool = false) {
        guard state.period != .shootout else { return }
        state.clock += dt * clockScale
        if stopped { state.stoppage += dt * clockScale }
        for i in state.players.indices where state.players[i].onPitch {
            state.players[i].stats.minutes += dt * clockScale / 60
        }
        if state.addedTime == nil, state.clock >= state.period.regulationSeconds {
            let minutes = addedMinutes()
            state.addedTime = Double(minutes) * 60
            emit(.added(minutes: minutes))
        }
    }

    /// Added time from what actually stopped the game in this period.
    private func addedMinutes() -> Int {
        let fromStoppages = state.stoppage / 60 * 0.3
        let raw = fromStoppages.rounded()
        let cap = state.period == .firstHalf ? 4.0 : (state.period == .secondHalf ? 7.0 : 3.0)
        let floor = state.period == .secondHalf ? 2.0 : 1.0
        return Int(clamp(raw, floor, cap))
    }

    private mutating func checkPeriodEnd() {
        guard let added = state.addedTime else { return }
        let limit = state.period.regulationSeconds + added
        guard state.clock >= limit else { return }
        // The referee lets a promising attack finish, within reason.
        let overtime = state.clock - limit
        if overtime < 40, state.danger > 0.55 { return }
        endPeriod()
    }

    private mutating func endPeriod() {
        state.advantage = nil
        state.offsideWatch = nil
        state.owner = nil
        state.receiver = nil
        showPendingCards()
        let level = state.score(0) + (setup.aggregate?.home ?? 0) == state.score(1) + (setup.aggregate?.away ?? 0)
        switch state.period {
        case .firstHalf:
            emit(.whistle(.long))
            emit(.halfTime)
            state.phase = .halfTime
        case .secondHalf:
            if level, allowsExtraTime {
                emit(.whistle(.long))
                state.wentToExtraTime = true
                state.phase = .periodBreak
            } else if level, allowsShootout {
                emit(.whistle(.long))
                state.phase = .periodBreak
            } else {
                finish()
            }
        case .extraFirst:
            emit(.whistle(.long))
            state.phase = .periodBreak
        case .extraSecond:
            if level, allowsShootout {
                emit(.whistle(.long))
                state.phase = .periodBreak
            } else {
                finish()
            }
        case .shootout:
            finish()
        }
    }

    mutating func finish() {
        emit(.whistle(.fullTime))
        emit(.fullTime)
        state.phase = .finished
        // Clean sheets and the final word on ratings.
        for team in 0..<2 where state.score(1 - team) == 0 {
            for i in onPitch(team) where state.players[i].slot <= 4 {
                state.players[i].stats.rating = min(10, state.players[i].stats.rating + (state.players[i].slot == 0 ? 0.6 : 0.3))
            }
        }
    }

    /// Called by the app (or a test) to leave half-time or the break before extra time or penalties.
    mutating func resume() {
        events.removeAll(keepingCapacity: true)
        switch state.phase {
        case .halfTime:
            startPeriod(.secondHalf)
        case .periodBreak:
            switch state.period {
            case .secondHalf:
                if allowsExtraTime {
                    grantExtraSubstitution()
                    startPeriod(.extraFirst)
                } else {
                    state.period = .shootout
                    beginShootout()
                }
            case .extraFirst:
                startPeriod(.extraSecond)
            default:
                state.period = .shootout
                beginShootout()
            }
        default:
            break
        }
    }

    private mutating func grantExtraSubstitution() {
        for t in 0..<2 { state.teams[t].extraSubstitutionGranted = true }
    }

    private mutating func startPeriod(_ period: PeriodKind) {
        state.period = period
        state.clock = 0
        state.addedTime = nil
        state.stoppage = 0
        state.homeDirection = (period == .secondHalf || period == .extraSecond) ? -1 : 1
        // The side that did not start the match starts the second half; extra time alternates the same way.
        let first = state.firstKickoffTeam
        let starter = (period == .secondHalf || period == .extraSecond) ? 1 - first : first
        if period == .secondHalf || period == .extraFirst {
            // A proper rest: sprint energy comes back, deep fatigue only partly.
            for i in state.players.indices where state.players[i].onPitch {
                state.players[i].condition = min(1, state.players[i].condition + 0.05)
                state.players[i].energy = state.players[i].condition
            }
        }
        runPendingSubstitutions()
        emit(.periodStarted(period))
        beginKickOff(team: starter)
    }

    // MARK: - Danger

    private mutating func updateDanger(_ dt: Double) {
        var target = 0.0
        if let team = state.possessionTeam {
            let goal = targetGoal(team)
            let distance = ballXY.distance(to: goal)
            target = unlerp(42, 8, distance) * (state.owner != nil ? 1 : 0.7)
            if state.teams[team].phase == .counter { target = max(target, 0.5) }
        }
        if state.shotTimer > 0 {
            target = 1
            state.shotTimer -= dt
        }
        if state.period == .secondHalf, state.clock > 80 * 60 - 45 * 60, abs(state.score(0) - state.score(1)) <= 1 {
            target = min(1, target + 0.15)
        }
        let rate = target > state.danger ? 2.5 : 0.8
        state.danger += (target - state.danger) * min(1, rate * dt)
    }

    // MARK: - Result

    func result() -> MatchResult {
        var r = MatchResult()
        r.homeGoals = state.score(0)
        r.awayGoals = state.score(1)
        if let so = state.shootout {
            r.homeShootout = so.history[0].filter { $0 }.count
            r.awayShootout = so.history[1].filter { $0 }.count
        }
        r.wentToExtraTime = state.wentToExtraTime
        r.goals = state.goals
        r.homeStats = state.teams[0].stats
        r.awayStats = state.teams[1].stats
        r.shots = state.shots
        var best = -1
        var bestRating = -1.0
        for p in state.players {
            r.lines.append(PlayerMatchLine(playerID: p.playerID, team: p.team, name: p.name, position: p.naturalPosition,
                                           played: p.hasPlayed, stats: p.stats, yellowCards: p.yellowCards,
                                           sentOff: p.sentOff, injured: p.injured, conditionLeft: p.condition))
            if p.hasPlayed, p.stats.rating > bestRating {
                bestRating = p.stats.rating
                best = p.playerID
            }
        }
        r.playerOfTheMatchID = best
        return r
    }

    /// Plays the rest of the match with every player under AI control. Used by tests and by "simulate".
    mutating func runToEnd(maxSteps: Int = 2_000_000) {
        var steps = 0
        while state.phase != .finished, steps < maxSteps {
            if state.phase == .halfTime || state.phase == .periodBreak {
                resume()
            } else {
                step()
            }
            steps += 1
        }
    }
}
