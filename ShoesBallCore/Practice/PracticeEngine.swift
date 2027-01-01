import Foundation

/// A training drill as a value. It wraps a real `MatchEngine`, so the pitch is drawn from `match.state`
/// exactly as in a match, and after every match step it bends the game to the exercise: the clock never
/// runs out, unused players stay off the pitch, and each attempt is laid out by hand.
struct PracticeEngine {
    static let dt = MatchEngine.dt
    /// Seconds the result of an attempt stays on show before the next one is laid out.
    static let pauseLength = 1.3

    /// Rendered by the app as usual. Drills only ever change it between steps.
    var match: MatchEngine
    let kind: PracticeKind
    let difficulty: Difficulty
    let cast: PracticeCast
    /// Attempts (or tutorial steps) in the drill. Zero for a timed run.
    let attempts: Int
    var score = 0
    /// Current attempt, counted from 1.
    var attempt = 0
    /// Seconds left: for the whole run when timed, otherwise for the current attempt.
    var timeLeft = 0.0
    var isFinished = false
    var targets: [PracticeTarget] = []
    /// Tutorial only: the step being taught.
    var prompt: PracticePrompt?
    /// Points of each attempt so far, for the summary.
    var results: [Int] = []
    var lastOutcome: PracticeOutcome?

    var stage: PracticeStage = .ready
    var stageTime = 0.0
    var scene = PracticeScene()
    var rng: SeededRandom
    var pending: [PracticeEvent] = []
    /// The user's player id, to pin the controller back to him after the tutorial lets go of it.
    let lockID: Int

    init(kind: PracticeKind, player: Player, team: MatchTeamSetup = MatchTeamSetup(), seed: UInt64,
         difficulty: Difficulty = .professional, controls: ControllerSetup = ControllerSetup()) {
        self.kind = kind
        self.difficulty = difficulty
        let built = PracticeEngine.makeSetup(kind: kind, player: player, team: team, seed: seed,
                                             difficulty: difficulty, controls: controls)
        cast = built.cast
        lockID = player.id
        match = MatchEngine(setup: built.setup)
        // A shooting drill is about beating a keeper on his line, not about rounding one who rushes out.
        match.practice = PracticeHooks(puppets: [], manualKeeper: kind == .goalkeeping, keeperHoldsLine: kind == .shooting)
        match.state.players[built.cast.user].naturalPosition = player.position
        match.events.removeAll()
        rng = SeededRandom(seed: seed).fork(UInt64(PracticeKind.allCases.firstIndex(of: kind) ?? 0) + 11)
        switch kind {
        case .passing, .shooting, .goalkeeping: attempts = 10
        case .freeKicks, .crossing, .defending: attempts = 8
        case .tutorial: attempts = PracticeTutorialStep.allCases.count
        case .slalom, .freePlay: attempts = 0
        }
        begin(1)
    }

    /// What a run is measured against: bronze is a casual run, silver a good one, gold an excellent one.
    /// Every drill's score stays between 0 and `max`.
    ///
    /// - passing: 10 passes of up to 100 (50 received, up to 30 for accuracy, up to 20 for a quick release).
    /// - slalom: 8 gates of 50 and up to 200 for the time left; 20 off for a lost ball, 30 for a skipped gate.
    /// - shooting: 10 shots; 100 top corner, 80 low corner, 50 any other goal, 20 saved on target.
    /// - freeKicks: 8 kicks scored like shots.
    /// - crossing: 8 crosses; 100 goal, 70 effort on target, 50 met in the zone.
    /// - defending: 8 duels; 100 ball won, 60 held up or forced out, 30 forced to shoot wide.
    /// - goalkeeping: 10 shots; 100 caught, 60 parried.
    /// - tutorial: 100 for each of the 7 steps.
    static func scoreGuide(for kind: PracticeKind) -> PracticeScoreGuide {
        switch kind {
        case .passing: return PracticeScoreGuide(bronze: 400, silver: 600, gold: 750, max: 1000)
        case .slalom: return PracticeScoreGuide(bronze: 250, silver: 400, gold: 480, max: 600)
        case .shooting: return PracticeScoreGuide(bronze: 200, silver: 350, gold: 500, max: 1000)
        case .freeKicks: return PracticeScoreGuide(bronze: 100, silver: 200, gold: 350, max: 800)
        case .crossing: return PracticeScoreGuide(bronze: 200, silver: 350, gold: 500, max: 800)
        case .defending: return PracticeScoreGuide(bronze: 240, silver: 400, gold: 560, max: 800)
        case .goalkeeping: return PracticeScoreGuide(bronze: 300, silver: 480, gold: 660, max: 1000)
        case .tutorial: return PracticeScoreGuide(bronze: 400, silver: 600, gold: 700, max: 700)
        // Never reached: free play has no end. The marks only keep the guide well formed.
        case .freePlay: return PracticeScoreGuide(bronze: 1, silver: 2, gold: 3, max: Int.max)
        }
    }

    // MARK: - Step

    /// Advances the drill by one fixed step of 1/60 s and returns what happened in it.
    @discardableResult
    mutating func step(input: PadInput) -> [PracticeEvent] {
        guard !isFinished else { return [] }
        if stage != .pause { direct() }
        scene.ballBefore = match.state.ball.pos
        // While a result is on show the pad is ignored, so a held button cannot spoil the next attempt.
        let matchEvents = match.step(inputs: [stage == .pause ? .idle : input])
        for e in matchEvents { pending.append(.match(e)) }
        holdMatchOpen()
        noteGoalLine()
        stageTime += PracticeEngine.dt
        if stage == .pause {
            if stageTime >= PracticeEngine.pauseLength { advance() }
        } else {
            if stage == .ready { timeLeft = max(0, timeLeft - PracticeEngine.dt) }
            observe(matchEvents, input)
        }
        let out = pending
        pending.removeAll(keepingCapacity: true)
        return out
    }

    /// Keeps the wrapped match from running its own course: no full time, no cards, no restarts of its own.
    private mutating func holdMatchOpen() {
        match.state.clock = 0
        match.state.addedTime = nil
        match.state.stoppage = 0
        match.state.pendingCards.removeAll()
        if match.state.phase == .dead || match.state.phase == .goal {
            match.state.pendingRestart = nil
            match.state.phaseTimer = max(match.state.phaseTimer, 1)
        }
    }

    /// Remembers where the ball went over a goal line, to tell which part of the goal it found.
    private mutating func noteGoalLine() {
        let a = scene.ballBefore, b = match.state.ball.pos
        for x in [Pitch.halfLength, -Pitch.halfLength] where (a.x - x) * (b.x - x) <= 0 && a.x != b.x {
            let t = (x - a.x) / (b.x - a.x)
            scene.crossing = Vec2(a.y + (b.y - a.y) * t, a.z + (b.z - a.z) * t)
        }
    }

    private mutating func direct() {
        switch kind {
        case .passing: directPassing()
        case .crossing: directCrossing()
        case .goalkeeping: directGoalkeeping()
        case .tutorial: directTutorial()
        case .slalom, .shooting, .freeKicks, .defending, .freePlay: break
        }
    }

    private mutating func observe(_ events: [MatchEvent], _ input: PadInput) {
        switch kind {
        case .passing: observePassing(events)
        case .slalom: observeSlalom()
        case .shooting, .freeKicks: observeShooting(events)
        case .crossing: observeCrossing(events)
        case .defending: observeDefending(events)
        case .goalkeeping: observeGoalkeeping(events)
        case .tutorial: observeTutorial(events, input)
        case .freePlay: observeFreePlay(events)
        }
    }

    private mutating func setUp() {
        switch kind {
        case .passing: setUpPassing()
        case .slalom: setUpSlalom()
        case .shooting: setUpShooting()
        case .freeKicks: setUpFreeKick()
        case .crossing: setUpCrossing()
        case .defending: setUpDefending()
        case .goalkeeping: setUpGoalkeeping()
        case .tutorial: setUpTutorial()
        case .freePlay: setUpFreePlay()
        }
    }

    // MARK: - Attempts

    mutating func begin(_ n: Int) {
        attempt = n
        stage = .ready
        stageTime = 0
        scene = PracticeScene()
        setUp()
        pending.append(.attemptStarted(n))
    }

    private mutating func advance() {
        if kind != .freePlay, attempt >= attempts {
            finish()
        } else {
            begin(attempt + 1)
        }
    }

    mutating func finish() {
        isFinished = true
        prompt = nil
        for i in targets.indices { targets[i].isActive = false }
        pending.append(.finished(score: score))
    }

    /// Ends the attempt with points.
    mutating func resolve(_ points: Int, at point: Vec2, _ outcome: PracticeOutcome) {
        score += points
        results.append(points)
        lastOutcome = outcome
        pending.append(.scored(points: points, at: point, outcome: outcome))
        stage = .pause
        stageTime = 0
    }

    /// Ends the attempt with nothing.
    mutating func fail(_ outcome: PracticeOutcome) {
        results.append(0)
        lastOutcome = outcome
        pending.append(.missed(outcome))
        stage = .pause
        stageTime = 0
    }

    // MARK: - Laying out the pitch

    var ball: Vec2 { match.ballXY }
    var userPos: Vec2 { match.state.players[cast.user].pos }
    func level(_ values: [Double]) -> Double { values[difficulty.rawValue] }

    func kick(by i: Int, in events: [MatchEvent]) -> KickKind? {
        for e in events {
            if case .kick(let player, let kind, _) = e, player == i { return kind }
        }
        return nil
    }

    var ballIsResting: Bool {
        !match.state.ball.isAirborne && match.state.ball.groundSpeed < 0.4
    }

    /// Empties the pitch and puts a dead-still ball on `spot`, with the game in open play.
    mutating func clearPitch(ball spot: Vec2) {
        var s = match.state
        s.phase = .play
        s.phaseTimer = 0
        s.restart = nil
        s.pendingRestart = nil
        s.advantage = nil
        s.offsideWatch = nil
        s.pendingCards.removeAll()
        s.owner = nil
        s.receiver = nil
        s.passer = nil
        s.passOrigin = nil
        s.lastTouch = nil
        s.previousTouch = nil
        s.lastKickKind = nil
        s.lastKickWasShot = false
        s.shotTeam = nil
        s.shotTimer = 0
        s.looseTime = 0
        s.restartImmunity = 0
        s.lastRestartKind = nil
        s.firstTouchAfterRestart = false
        s.possessionTeam = nil
        s.danger = 0
        s.scorer = nil
        s.ball = Ball()
        s.ball.pos = Vec3(spot, Pitch.ballRadius)
        for i in s.players.indices {
            s.players[i].onPitch = false
            s.players[i].action = .none
            s.players[i].actionTime = 0
            s.players[i].vel = .zero
            s.players[i].height = 0
            s.players[i].intent = nil
            s.players[i].intentAge = 0
            s.players[i].charge = 0
            s.players[i].charging = nil
            s.players[i].touchCooldown = 0
            s.players[i].carry = .zero
            s.players[i].skill = nil
            // Every attempt is taken on fresh legs.
            s.players[i].energy = 1
            s.players[i].condition = 1
            s.players[i].role = .hold
            s.players[i].effort = 0
            s.players[i].faceTarget = nil
            s.players[i].markIndex = nil
            s.players[i].decisionTimer = 0
            s.players[i].reactionTimer = 0
            s.players[i].runTimer = 0
            s.players[i].yellowCards = 0
            s.players[i].stats.fouls = 0
        }
        for t in s.teams.indices {
            s.teams[t].requestedReceiver = nil
            s.teams[t].requestKind = nil
            s.teams[t].requestTimer = 0
            s.teams[t].keeperRush = 0
            s.teams[t].extraPress = 0
            s.teams[t].phaseTime = 0
            s.teams[t].thinkTimer = 0
        }
        s.setup.controllers[0].lockedPlayerID = lockID
        s.controlled[0] = cast.user
        match.state = s
        match.practice?.puppets = []
        match.refreshBallPathNow()
    }

    /// Brings a player on at `pos`, looking at `point`. A puppet goes only where the drill sends him.
    mutating func place(_ i: Int, at pos: Vec2, facing point: Vec2, slot: Int, puppet: Bool = false) {
        match.state.players[i].onPitch = true
        match.state.players[i].slot = slot
        match.state.players[i].pos = pos
        match.state.players[i].target = pos
        match.state.players[i].effort = 0
        match.state.players[i].facing = (point - pos).length > 0.01 ? (point - pos).angle : 0
        match.state.players[i].faceTarget = point
        if puppet { match.practice?.puppets.insert(i) }
    }

    /// Puts the ball at a player's feet, his to play.
    mutating func giveBall(to i: Int) {
        let p = match.state.players[i]
        match.state.ball = Ball()
        match.state.ball.pos = Vec3(p.pos + Vec2(angle: p.facing) * 0.4, Pitch.ballRadius)
        match.state.owner = i
        match.state.lastTouch = i
        match.state.possessionTeam = p.team
        match.state.phase = .play
        match.state.pendingRestart = nil
        match.refreshBallPathNow()
    }

    mutating func send(_ i: Int, to target: Vec2, effort: Double) {
        match.state.players[i].target = target
        match.state.players[i].effort = effort
        match.state.players[i].faceTarget = ball
    }

    /// A puppet walking the ball along: the engine's own dribble touches do the rest.
    mutating func walkBall(_ i: Int, towards dir: Vec2, effort: Double) {
        let p = match.state.players[i]
        match.state.players[i].carry = dir * effort
        if p.pos.distance(to: ball) > 0.72 {
            match.state.players[i].target = ball + match.state.ball.vel.xy * 0.12
            match.state.players[i].effort = max(effort, 0.45)
        } else {
            match.state.players[i].target = p.pos + dir * 9
            match.state.players[i].effort = effort
        }
        match.state.players[i].faceTarget = nil
    }
}
