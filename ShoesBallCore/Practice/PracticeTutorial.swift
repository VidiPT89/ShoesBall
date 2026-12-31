import Foundation

extension PracticeEngine {
    /// Seconds a step may take before the tutorial moves on without it. Seven steps fit in five minutes.
    static let tutorialStepTime = 40.0
    static let tutorialMoveDistance = 12.0
    static let tutorialSprintDistance = 15.0

    var tutorialStep: PracticeTutorialStep {
        let steps = PracticeTutorialStep.allCases
        return steps[clamp(attempt - 1, 0, steps.count - 1)]
    }

    mutating func setUpTutorial() {
        timeLeft = PracticeEngine.tutorialStepTime
        layOutTutorial()
        prompt = PracticePrompt(step: tutorialStep, progress: 0)
    }

    /// Lays the step's situation out again without touching its clock: a failed try starts over at once.
    private mutating func layOutTutorial() {
        scene.kicked = false
        scene.rightKick = false
        scene.kickTime = stageTime
        let forward = Vec2(1, 0)
        switch tutorialStep {
        case .move, .sprint:
            let start = Vec2(-14, 0)
            // The ball waits out of the way: these two steps are about the legs.
            clearPitch(ball: Vec2(0, 16))
            place(cast.user, at: start, facing: start + forward, slot: 9)
            scene.lastUserPos = start
            targets = []

        case .pass:
            let start = Vec2(-6, 0)
            clearPitch(ball: start)
            place(cast.user, at: start, facing: start + forward, slot: 7)
            giveBall(to: cast.user)
            let mate = cast.mates[0]
            scene.marked = mate
            scene.zone = Vec2(7, 4)
            place(mate, at: scene.zone, facing: start, slot: 10, puppet: true)
            targets = [PracticeTarget(kind: .marker, position: scene.zone, radius: 1.2, player: mate)]

        case .throughBall:
            let start = Vec2(-10, 0)
            clearPitch(ball: start)
            place(cast.user, at: start, facing: start + forward, slot: 7)
            giveBall(to: cast.user)
            let mate = cast.mates[0]
            scene.marked = mate
            scene.zoneA = Vec2(0, 9)
            scene.zoneB = Vec2(26, 9)
            scene.zoneForward = true
            place(mate, at: scene.zoneA, facing: scene.zoneB, slot: 10, puppet: true)
            targets = [PracticeTarget(kind: .marker, position: scene.zoneA, radius: 1.2, player: mate)]

        case .shoot:
            let start = Vec2(Pitch.halfLength - 18, 0)
            clearPitch(ball: start)
            place(cast.user, at: start, facing: Vec2(Pitch.halfLength, 0), slot: 9)
            giveBall(to: cast.user)
            targets = []

        case .tackle:
            let rival = cast.rivals[1]
            let start = Vec2(6, 5)
            clearPitch(ball: start)
            place(rival, at: start, facing: start - forward, slot: 9, puppet: true)
            giveBall(to: rival)
            scene.marked = rival
            // Off his line, so the ball is only won by going to get it.
            place(cast.user, at: Vec2(-8, 0), facing: start, slot: 2)
            targets = [PracticeTarget(kind: .marker, position: start, radius: 1.2, player: rival)]

        case .switchPlayer:
            // The ball lies next to the marked team-mate, so a plain press of the button finds him.
            clearPitch(ball: Vec2(10, 6))
            place(cast.user, at: Vec2(-10, -8), facing: Vec2(10, 6), slot: 7)
            let marked = cast.mates[0], other = cast.mates[1]
            scene.marked = marked
            place(marked, at: Vec2(7.5, 6), facing: Vec2(10, 6), slot: 10, puppet: true)
            place(other, at: Vec2(-4, 16), facing: Vec2(10, 6), slot: 6, puppet: true)
            // This is the one lesson where the controller has to be free to leave the user's player.
            match.state.setup.controllers[0].lockedPlayerID = nil
            targets = [PracticeTarget(kind: .marker, position: Vec2(7.5, 6), radius: 1.2, player: marked)]
        }
    }

    mutating func directTutorial() {
        guard let marked = scene.marked else { return }
        let p = match.state.players[marked]
        if !targets.isEmpty { targets[0].position = p.pos }
        switch tutorialStep {
        case .pass:
            var target = scene.zone
            var effort = 0.0
            if scene.kicked, let hit = match.interception(by: marked, reaction: 0.05), hit.point.distance(to: scene.zone) < 5 {
                target = hit.point
                effort = 1
            }
            send(marked, to: target, effort: effort)

        case .throughBall:
            if scene.kicked {
                let point = match.interception(by: marked, reaction: 0.05)?.point ?? match.ballRestPoint
                send(marked, to: Pitch.clampInside(point, margin: -1), effort: 1)
                match.state.players[marked].faceTarget = nil
            } else {
                // He runs his lane up and down so there is always a run to find.
                let end = scene.zoneForward ? scene.zoneB : scene.zoneA
                if p.pos.distance(to: end) < 1 { scene.zoneForward.toggle() }
                send(marked, to: scene.zoneForward ? scene.zoneB : scene.zoneA, effort: scene.zoneForward ? 0.7 : 0.45)
                match.state.players[marked].faceTarget = nil
            }

        case .tackle:
            if match.state.owner == marked || p.pos.distance(to: ball) < 4 {
                walkBall(marked, towards: Vec2(-1, 0), effort: 0.28)
            } else {
                send(marked, to: p.pos, effort: 0)
            }

        default:
            send(marked, to: p.pos, effort: 0)
        }
    }

    private mutating func completeStep() {
        let step = tutorialStep
        prompt = PracticePrompt(step: step, progress: 1)
        pending.append(.stepCompleted(step))
        resolve(100, at: userPos, .stepDone)
    }

    mutating func observeTutorial(_ events: [MatchEvent], _ input: PadInput) {
        let step = tutorialStep
        let me = match.state.players[cast.user]
        let kicked = kick(by: cast.user, in: events)
        if kicked != nil {
            scene.kicked = true
            scene.kickTime = stageTime
        }
        let sinceKick = stageTime - scene.kickTime
        let ballGone = match.state.phase != .play
        var progress = 0.0

        switch step {
        case .move, .sprint:
            let moved = me.pos.distance(to: scene.lastUserPos)
            scene.lastUserPos = me.pos
            let stick = input.move.length >= 0.14
            if stick, step == .move || input.sprint { scene.travelled += moved }
            let needed = step == .move ? PracticeEngine.tutorialMoveDistance : PracticeEngine.tutorialSprintDistance
            progress = clamp(scene.travelled / needed, 0, 1)
            if scene.travelled >= needed {
                completeStep()
                return
            }
            if ballGone {
                // Someone found the ball and ran it out: put it back without losing the distance covered.
                match.state.phase = .play
                match.state.ball = Ball()
                match.state.ball.pos = Vec3(0, 16, Pitch.ballRadius)
                match.state.owner = nil
            }

        case .pass, .throughBall:
            let wanted: KickKind = step == .pass ? .pass : .through
            if let kind = kicked { scene.rightKick = kind == wanted }
            if scene.kicked, scene.rightKick, match.state.lastTouch == scene.marked {
                completeStep()
                return
            }
            progress = scene.kicked && scene.rightKick ? 0.5 : 0
            let over = match.state.lastTouch == scene.marked || sinceKick > 4
                || (sinceKick > 0.6 && (ballIsResting || match.state.owner == cast.user))
            if ballGone || (scene.kicked && over) { layOutTutorial() }

        case .shoot:
            for e in events {
                if case .shot(let player, _, let onTarget) = e, player == cast.user, onTarget {
                    completeStep()
                    return
                }
            }
            if ballGone || (scene.kicked && (sinceKick > 3 || (sinceKick > 0.6 && ballIsResting))) { layOutTutorial() }

        case .tackle:
            var won = false
            for e in events {
                switch e {
                case .foul:
                    layOutTutorial()
                    return
                case .tackle(let player, let wonBall, _) where player == cast.user && wonBall:
                    won = true
                default:
                    break
                }
            }
            if won {
                completeStep()
                return
            }
            let rivalX = scene.marked.map { match.state.players[$0].pos.x } ?? 0
            // Picking the ball up without a tackle teaches nothing: set it up again.
            if ballGone || rivalX < -38 || match.state.owner == cast.user { layOutTutorial() }

        case .switchPlayer:
            if match.state.controlled[0] == scene.marked {
                completeStep()
                return
            }
            if ballGone { layOutTutorial() }
        }

        prompt = PracticePrompt(step: step, progress: progress)
        if timeLeft <= 0 { fail(.timeOut) }
    }
}
