import Foundation
import Observation
import GameController
import SpriteKit
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Counts of where something was on the pitch, in cells, with the attack running towards the last column.
struct HeatGrid {
    static let columns = 21
    static let rows = 14
    private(set) var cells = [Int](repeating: 0, count: HeatGrid.columns * HeatGrid.rows)
    private(set) var samples = 0

    var peak: Int { cells.max() ?? 0 }

    subscript(column: Int, row: Int) -> Int { cells[row * HeatGrid.columns + column] }

    mutating func add(column: Int, row: Int) {
        let c = min(max(column, 0), HeatGrid.columns - 1), r = min(max(row, 0), HeatGrid.rows - 1)
        cells[r * HeatGrid.columns + c] += 1
        samples += 1
    }
}

/// A short message shown across the top of the pitch.
struct MatchBanner: Equatable, Identifiable {
    enum Kind { case goal, card, info, whistle }

    let id: Int
    var kind: Kind
    var title: String
    var detail: String
    var colour: RGB
}

/// Runs one match: steps the engine at a fixed rate, feeds it the player's input, and turns what happens
/// into frames for the scene, values for the HUD, sound and commentary.
@Observable
final class MatchSession {
    // MARK: Shown by the HUD

    private(set) var homeGoals = 0
    private(set) var awayGoals = 0
    private(set) var clockText = "00:00"
    private(set) var addedText = ""
    private(set) var period: PeriodKind = .firstHalf
    private(set) var phase: MatchPhase = .restart
    private(set) var banner: MatchBanner?
    private(set) var commentaryLine = ""
    private(set) var isReplaying = false
    private(set) var teamHasBall = false
    private(set) var isSetPiece = false
    private(set) var radar: [RadarDot] = []
    private(set) var radarBall = Vec2.zero
    private(set) var shootoutMarks: [[Bool]] = [[], []]
    private(set) var result: MatchResult?
    private(set) var advantage = false
    /// Set while a practice drill is running instead of a match.
    private(set) var drill: DrillStatus?
    /// Changes whenever something on the team sheet does, so open sheets refresh.
    private(set) var sheetVersion = 0
    /// True while the teams come out and the line-ups are shown, before the kick-off.
    private(set) var isIntro = false
    @ObservationIgnored private var introElapsed = 0.0
    @ObservationIgnored private var introStep = 0.0
    @ObservationIgnored private var introArrived = false
    /// What the kick-off has to say, kept until the teams are out.
    @ObservationIgnored private var opening: [MatchEvent] = []
    var isPaused = false {
        didSet {
            guard isPaused != oldValue else { return }
            input.reset()
            audio?.setCrowd(active: !isPaused, intensity: 0.2)
        }
    }

    /// What the practice HUD shows.
    struct DrillStatus: Equatable {
        var kind: PracticeKind
        var score = 0
        var attempt = 1
        var attempts = 0
        var timeLeft = 0.0
        var lastOutcome: PracticeOutcome?
        var lastPoints = 0
        /// Counts scoring moments, so the HUD can animate each one.
        var feedback = 0
        var step: PracticeTutorialStep?
        var stepProgress = 0.0
        var completedSteps: [PracticeTutorialStep] = []
        var finished = false
    }

    // MARK: Shown by the HUD in a player career

    /// One thing the footballer has just done, and what it did to his rating.
    struct RatingNote: Equatable, Identifiable {
        let id: Int
        var reason: RatingReason
        var delta: Double
    }

    /// The rating of the footballer the controller is locked to; nil in every other kind of match.
    private(set) var liveRating: Double?
    private(set) var ratingNotes: [RatingNote] = []
    private(set) var lockedOnPitch = false
    /// What the coach asked of him today, and which of it stands as met right now.
    var coachObjectives: [CoachObjective] = [] {
        didSet { refreshHUD(force: true) }
    }
    private(set) var objectivesMet: [Bool] = []

    struct RadarDot: Equatable {
        var pos: Vec2
        var team: Int
        var controlled: Bool
        var keeper: Bool
    }

    // MARK: Fixed for the match

    @ObservationIgnored let setup: MatchSetup
    @ObservationIgnored let input: InputHub
    @ObservationIgnored let scene: PitchScene
    @ObservationIgnored private(set) var engine: MatchEngine
    @ObservationIgnored private var practice: PracticeEngine?
    @ObservationIgnored private let settings: AppSettings
    @ObservationIgnored private let lang: LanguageManager
    @ObservationIgnored weak var audio: AudioDirector?
    @ObservationIgnored weak var haptics: HapticsDirector?
    @ObservationIgnored var commentary: Commentator?
    /// The human's team, or nil when both sides are played by the game.
    @ObservationIgnored let humanTeam: Int?
    /// The one footballer the user plays as, in a player career.
    @ObservationIgnored let lockedPlayerID: Int?
    /// Where the match was played, for the map shown at full time.
    @ObservationIgnored private(set) var heat = HeatGrid()
    /// False for a match picked up again half-way: its map would only tell part of the story.
    @ObservationIgnored private(set) var heatIsWhole = true

    // MARK: Loop state

    @ObservationIgnored private var accumulator = 0.0
    @ObservationIgnored private var previous = RenderFrame()
    @ObservationIgnored private var current = RenderFrame()
    @ObservationIgnored private var strides: [Double]
    @ObservationIgnored private var ballRoll = 0.0
    /// Players walking off after being replaced: where they were, and when.
    @ObservationIgnored private var leaving: [Int: (from: Vec2, start: Double)] = [:]
    /// Changes whose board is up, and how many boards stand side by side.
    @ObservationIgnored private var boardsUp: [Int: Double] = [:]
    /// Players the game has waited for while they left the pitch.
    @ObservationIgnored private var walkedOff: Set<Int> = []
    @ObservationIgnored private var history: [RenderFrame] = []
    @ObservationIgnored private var replay: [RenderFrame] = []
    @ObservationIgnored private var replayCursor = 0.0
    @ObservationIgnored private var replayPending: Double?
    @ObservationIgnored private var bannerTimer = 0.0
    @ObservationIgnored private var bannerCount = 0
    @ObservationIgnored private var commentaryTimer = 0.0
    @ObservationIgnored private var offsideLine: (x: Double, timer: Double)?
    @ObservationIgnored private var trail: RGB?
    @ObservationIgnored private var hudTimer = 0.0
    @ObservationIgnored private var snapCamera = true
    @ObservationIgnored private var lastInput = PadInput()
    @ObservationIgnored private var started = false
    @ObservationIgnored private var ratingNoteTimer = 0.0
    @ObservationIgnored private var ratingNoteCount = 0

    /// Called with the match state every time play stops for a restart or a break.
    @ObservationIgnored var onCheckpoint: ((MatchState) -> Void)?

    /// A practice drill, drawn and controlled like a match.
    convenience init(practice: PracticeEngine, model: AppModel) {
        self.init(setup: practice.match.setup, model: model, practice: practice)
    }

    private static var playsByTouch: Bool {
        #if os(macOS)
        return false
        #else
        return !InputHub.controllerConnected
        #endif
    }

    init(setup: MatchSetup, model: AppModel, resume: MatchState? = nil, practice: PracticeEngine? = nil) {
        self.setup = setup
        var practice = practice
        if !MatchSession.playsByTouch, let controllers = practice?.match.state.setup.controllers.indices {
            for c in controllers { practice?.match.state.setup.controllers[c].twoButton = false }
        }
        self.practice = practice
        self.settings = model.settings
        self.lang = model.language
        self.audio = model.audio
        self.haptics = model.haptics
        self.input = InputHub(keyboard: model.keyboard)
        self.humanTeam = setup.controllers.first?.team
        self.lockedPlayerID = setup.controllers.first?.lockedPlayerID
        var engine = practice?.match ?? resume.map { MatchEngine(state: $0) } ?? MatchEngine(setup: setup)
        // The simple buttons are a touch layout. With a controller or a keyboard every button is there already,
        // and sprinting stays in the player's hands.
        if !MatchSession.playsByTouch {
            for c in engine.state.setup.controllers.indices { engine.state.setup.controllers[c].twoButton = false }
        }
        heatIsWhole = resume == nil
        self.engine = engine
        if let practice {
            drill = DrillStatus(kind: practice.kind, attempts: practice.attempts, timeLeft: practice.timeLeft,
                                step: practice.prompt?.step)
        }
        strides = Array(repeating: 0, count: engine.state.players.count)
        let look = GroundPainter.Look(home: engine.state.teams[0].kit, away: engine.state.teams[1].kit, stadium: setup.stadium,
                                      weather: setup.weather, time: setup.timeOfDay, seed: setup.seed)
        scene = PitchScene(look: look, styles: MatchSession.styles(for: engine.state), options: MatchSession.sceneOptions(model.settings.data))
        // A new match opens with the teams coming out. Automated runs go straight to the kick-off unless they ask.
        let asked = ProcessInfo.processInfo.arguments.contains("-intro")
        isIntro = practice == nil && resume == nil && engine.state.tick == 0 && engine.state.phase != .shootout
            && (setup.scenario?.minute ?? 0) == 0 && (!model.options.uiTesting || asked)
        current = snapshot()
        previous = current
        refreshHUD(force: true)
        scene.onFrame = { [weak self] dt in self?.frame(dt) }
        // The whistle, the roar and the first words wait until the teams are out.
        if isIntro {
            opening = engine.events
        } else {
            handle(engine.events)
        }
        self.engine.events.removeAll()
    }

    /// The system-wide wish for less movement on screen.
    static var systemReducesMotion: Bool {
        #if os(macOS)
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        #else
        UIAccessibility.isReduceMotionEnabled
        #endif
    }

    static func sceneOptions(_ data: SettingsData) -> SceneOptions {
        SceneOptions(camera: data.camera, highContrast: data.highContrast, largeIndicators: data.largeIndicators, reduceFlashes: data.reduceFlashes,
                     reduceMotion: MatchSession.systemReducesMotion)
    }

    static func styles(for state: MatchState) -> [PlayerNode.Style] {
        state.players.map { p in
            let team = state.teams[p.team]
            let keeper = p.slot == 0 || (p.slot < 0 && p.naturalPosition == .gk)
            let boot = BootCatalog.model(p.boot)
            return PlayerNode.Style(kit: keeper ? team.keeperKit : team.kit, appearance: p.appearance,
                                    bootPrimary: boot.primary, bootSecondary: boot.secondary, keeper: keeper)
        }
    }

    var state: MatchState { engine.state }

    func teamName(_ team: Int) -> String { engine.state.teams[team].name }
    func shortName(_ team: Int) -> String { engine.state.teams[team].shortName }

    // MARK: - Frame

    private func frame(_ dt: Double) -> (RenderFrame, SceneOverlay)? {
        scene.options = MatchSession.sceneOptions(settings.data)
        if input.consumePause(), result == nil, !isReplaying { isPaused.toggle() }


        tickBanner(dt)
        if isReplaying {
            return replayFrame(dt)
        }

        let pads = input.read(settings: settings.data, players: max(1, setup.controllers.count))
        lastInput = pads[0]
        if isIntro, !isPaused {
            introElapsed += dt
            introStep = dt
            current = snapshot()
            previous = current
            if introElapsed > 12 || (introArrived && introElapsed > 4) || (introElapsed > 0.5 && pads.contains { $0.pass || $0.shoot }) {
                skipIntro()
            }
        }
        #if os(macOS)
        // While he is playing, the pointer has no business over the pitch: it goes until the mouse is moved again.
        if !isPaused, result == nil, pads[0].move.length > 0.2 { NSCursor.setHiddenUntilMouseMoves(true) }
        #endif
        if !isPaused, !isIntro, result == nil, phase != .halfTime, phase != .periodBreak {
            if let wait = replayPending {
                replayPending = wait - dt
                if wait - dt <= 0 {
                    replayPending = nil
                    beginReplay()
                }
            }
            // On the bench, or after leaving the pitch, there is nothing to play: the match hurries along.
            let waiting = lockedPlayerID != nil && !engine.state.controlled.contains { $0 >= 0 }
            let limit = waiting ? 20 : 5
            accumulator += min(dt, 0.1) * settings.data.gameSpeed * (waiting ? 4 : 1)
            var steps = 0
            while accumulator >= MatchEngine.dt, steps < limit {
                accumulator -= MatchEngine.dt
                steps += 1
                step(pads)
                if engine.state.phase == .halfTime || engine.state.phase == .periodBreak || engine.state.phase == .finished { break }
            }
            if steps == limit { accumulator = 0 }
        }

        hudTimer -= dt
        if hudTimer <= 0 {
            hudTimer = 0.1
            refreshHUD(force: false)
        }
        let alpha = isPaused ? 1 : clamp(accumulator / MatchEngine.dt, 0, 1)
        let frame = RenderFrame.lerp(previous, current, alpha)
        let overlay = makeOverlay()
        snapCamera = false
        return (frame, overlay)
    }

    private func step(_ pads: [PadInput]) {
        let inputs = setup.controllers.isEmpty ? [] : Array(pads.prefix(setup.controllers.count))
        let events: [MatchEvent]
        if practice != nil {
            events = stepPractice(pads[0])
        } else {
            events = engine.step(inputs: inputs)
        }
        previous = current
        current = snapshot()
        if engine.state.tick % 2 == 0 {
            history.append(current)
            if history.count > 300 { history.removeFirst(history.count - 300) }
        }
        sampleHeat()
        if let line = offsideLine {
            offsideLine = line.timer > MatchEngine.dt ? (line.x, line.timer - MatchEngine.dt) : nil
        }
        if !events.isEmpty { handle(events) }
        audio?.setCrowd(active: true, intensity: engine.state.danger)
    }

    /// Twice a second in open play, notes where the footballer the user follows is, or the ball when he follows nobody.
    /// Turned so that the user's team (the home side when nobody plays) always attacks to the right.
    private func sampleHeat() {
        let s = engine.state
        guard practice == nil, s.phase == .play, s.tick % 30 == 0 else { return }
        let team = humanTeam ?? 0
        var point = s.ball.pos.xy
        if let id = lockedPlayerID {
            guard let me = s.players.first(where: { $0.playerID == id && $0.team == team && $0.onPitch }) else { return }
            point = me.pos
        }
        let side = s.direction(of: team)
        let column = Int(((point.x * side + Pitch.halfLength) / Pitch.length * Double(HeatGrid.columns)).rounded(.down))
        let row = Int(((point.y * side + Pitch.halfWidth) / Pitch.width * Double(HeatGrid.rows)).rounded(.down))
        heat.add(column: column, row: row)
    }

    /// One step of a drill: the wrapped match moves on, and the drill's own events update the practice HUD.
    private func stepPractice(_ pad: PadInput) -> [MatchEvent] {
        guard var running = practice, !running.isFinished else { return [] }
        let happened = running.step(input: pad)
        practice = running
        engine = running.match
        var status = drill ?? DrillStatus(kind: running.kind)
        var matchEvents: [MatchEvent] = []
        for event in happened {
            switch event {
            case .match(let inner): matchEvents.append(inner)
            case .scored(let points, _, let outcome):
                status.lastOutcome = outcome
                status.lastPoints = points
                status.feedback += 1
                audio?.play(.uiConfirm)
                haptics?.play(.selection)
            case .penalty(let points, let outcome):
                status.lastOutcome = outcome
                status.lastPoints = -points
                status.feedback += 1
            case .missed(let outcome):
                status.lastOutcome = outcome
                status.lastPoints = 0
                status.feedback += 1
            case .stepCompleted(let step):
                status.completedSteps.append(step)
                audio?.play(.uiConfirm)
                haptics?.play(.selection)
            case .attemptStarted, .finished:
                break
            }
        }
        status.score = running.score
        status.attempt = running.attempt
        status.timeLeft = running.timeLeft
        status.step = running.prompt?.step
        status.stepProgress = running.prompt?.progress ?? 0
        status.finished = running.isFinished
        if status != drill { drill = status }
        return matchEvents
    }

    /// Where the home and away benches are: on the far side, either side of halfway.
    private static func benchSide(_ team: Int) -> Double { team == 0 ? -1 : 1 }

    /// The spot on the far touchline where players come on and go off.
    static func touchlineGate(_ team: Int) -> Vec2 { MatchEngine.changeGate(team: team) + Vec2(0, 0.9) }

    /// One board for each change of a stoppage, side by side.
    private func raiseBoard(_ s: MatchState, off: Int, on: Int) {
        let now = Double(s.tick) * MatchEngine.dt
        boardsUp = boardsUp.filter { now - $0.value < 8 }
        guard boardsUp[off] == nil else { return }
        scene.showSubstitutionBoard(off: s.players[off].number, on: s.players[on].number, place: boardsUp.count)
        boardsUp[off] = now
    }

    /// Before the kick-off the teams come out from the halfway line and jog to their places.
    private func walkOut(_ frame: inout RenderFrame, _ s: MatchState) {
        var arrived = true
        for (i, p) in s.players.enumerated() where p.onPitch {
            let from = Vec2(p.team == 0 ? -1.4 : 1.4, Pitch.halfWidth + 2.5)
            let far = max(from.distance(to: p.pos), 0.1)
            let t = clamp((introElapsed - 0.3 - Double(max(p.slot, 0)) * 0.2) * 7 / far, 0, 1)
            guard t < 1 else { continue }
            arrived = false
            var r = frame.players[i]
            r.pos = from + (p.pos - from) * t
            r.facing = (p.pos - from).angle
            r.speed = t > 0 ? 7 : 0
            if t > 0 { strides[i] += 7 * introStep }
            r.stride = strides[i]
            frame.players[i] = r
        }
        introStep = 0
        introArrived = arrived
    }

    /// Ends the walk-out: the match kicks off.
    func skipIntro() {
        guard isIntro else { return }
        isIntro = false
        current = snapshot()
        previous = current
        handle(opening)
        opening.removeAll()
    }

    /// Everybody in the squad who is not on the pitch is somewhere to be seen: sitting in the dugout, warming
    /// up along the touchline, or on his way off after being replaced. None of it touches the match itself.
    private func seatTheBench(_ frame: inout RenderFrame, _ s: MatchState) {
        // The clock of the walk-out is added, so the men warming up are already moving before the kick-off.
        let now = Double(s.tick) * MatchEngine.dt + introElapsed
        for team in 0..<2 {
            let side = MatchSession.benchSide(team)
            // A goal has the whole bench on its feet.
            let joy = s.phase == .goal && s.players.contains { $0.team == team && $0.onPitch && $0.action == .celebrate }
            if joy { frame.rejoicing = team }
            let away = s.players.indices.filter { s.players[$0].team == team && !s.players[$0].onPitch && !s.players[$0].sentOff }
            // Two who have not been on yet jog up and down beyond the dugout.
            let fresh = away.filter { !s.players[$0].subbedOff && s.players[$0].naturalPosition != .gk }
            let warming = Array(fresh.prefix(2))
            var seat = 0
            // The men about to come on stand at the halfway line until the change is made.
            let waiting = s.changeClock == nil ? [] : s.pendingSubstitutions.filter { $0.team == team }.map(\.on)
            if s.changeClock != nil { for sub in s.pendingSubstitutions where sub.team == team { walkedOff.insert(sub.off) } }
            if s.changeClock != nil {
                for sub in s.pendingSubstitutions where sub.team == team { raiseBoard(s, off: sub.off, on: sub.on) }
            }
            for i in away {
                var r = RenderPlayer(onPitch: true)
                if let walk = leaving[i] {
                    // Replaced: off at the halfway line and round to his seat.
                    // From the bench side he walks round to his seat; from anywhere else he steps over the line
                    // and is next seen sitting down.
                    let out = walk.from + (walk.from - Vec2(walk.from.x * 0.9, walk.from.y * 0.9)).normalized * 3
                    let seatAt = Vec2(side * (8.5 + Double(seat)), Pitch.halfWidth + 4.9)
                    let path = walk.from.y > Pitch.halfWidth - 3 ? [walk.from, Vec2(walk.from.x, Pitch.halfWidth + 1.6), seatAt] : [walk.from, out, out]
                    let covered = (now - walk.start) * 3.6
                    let first = path[0].distance(to: path[1]), second = path[1].distance(to: path[2])
                    if covered < first + second {
                        let (a, b, t) = covered < first ? (path[0], path[1], covered / max(first, 0.01)) : (path[1], path[2], (covered - first) / max(second, 0.01))
                        r.pos = a + (b - a) * t
                        r.facing = (b - a).angle
                        r.speed = 3.6
                        strides[i] += 3.6 * MatchEngine.dt
                        r.stride = strides[i]
                        frame.players[i] = r
                        seat += 1
                        continue
                    }
                    leaving[i] = nil
                }
                if let place = waiting.firstIndex(of: i) {
                    r.pos = MatchSession.touchlineGate(team) + Vec2(side * (1.2 + Double(place) * 0.9), 0.3)
                    r.facing = -.pi / 2
                    frame.players[i] = r
                    continue
                }
                if let lane = warming.firstIndex(of: i) {
                    // Out and back over fourteen metres, the second man half a length behind the first.
                    let length = 12.0, pace = 3.0
                    let phase = (now * pace + Double(lane) * length * 0.5).truncatingRemainder(dividingBy: length * 2)
                    let along = phase < length ? phase : length * 2 - phase
                    r.pos = Vec2(side * (18 + along), Pitch.halfWidth + 2.4 + Double(lane) * 1.1)
                    r.facing = (phase < length) == (side > 0) ? 0 : .pi
                    r.speed = pace
                    strides[i] += pace * MatchEngine.dt
                    r.stride = strides[i]
                } else {
                    r.pos = Vec2(side * (8.5 + Double(seat)), Pitch.halfWidth + 4.9)
                    r.facing = -.pi / 2
                    r.seated = !joy
                    if joy { r.action = .celebrate }
                    seat += 1
                }
                frame.players[i] = r
            }
        }
    }

    private func snapshot() -> RenderFrame {
        let s = engine.state
        var frame = RenderFrame()
        frame.players.reserveCapacity(s.players.count)
        for (i, p) in s.players.enumerated() {
            let speed = p.vel.length
            if p.onPitch { strides[i] += speed * MatchEngine.dt }
            frame.players.append(RenderPlayer(pos: p.pos, facing: p.facing, height: p.height, speed: speed, stride: strides[i],
                                              action: p.action, progress: p.actionDuration > 0 ? p.actionTime / p.actionDuration : 0,
                                              actionDirection: p.actionDirection, onPitch: p.onPitch, sentOff: p.sentOff))
        }
        if practice == nil { seatTheBench(&frame, s) }
        if isIntro { walkOut(&frame, s) }
        let v = s.ball.vel.xy
        if !s.ball.isAirborne { ballRoll += v.length * MatchEngine.dt * (abs(v.x) > 0.2 ? (v.x > 0 ? 1 : -1) : (v.y > 0 ? 1 : -1)) }
        frame.ball = s.ball.pos
        frame.ballRoll = ballRoll
        frame.owner = s.owner
        return frame
    }

    private func makeOverlay() -> SceneOverlay {
        let s = engine.state
        var overlay = SceneOverlay()
        overlay.snapCamera = snapCamera
        overlay.ballSpeed = s.ball.speed
        overlay.trail = trail
        overlay.offsideLineX = offsideLine?.x
        if let practice { overlay.targets = practice.targets }
        for (c, index) in s.controlled.enumerated() where index >= 0 && !isIntro && s.players.indices.contains(index) {
            let p = s.players[index]
            let colour = c == 0 ? RGB(0xFCBB00) : RGB(0x38BDF8)
            overlay.markers.append(.init(player: index, colour: colour, label: "\(p.number) \(p.name)", charge: max(p.charge, s.restart?.taker == index ? (s.restart?.charge ?? 0) : 0)))
        }
        if let team = humanTeam, s.owner == nil, let r = s.receiver, s.players[r].team == team, s.phase == .play {
            overlay.receiver = r
        }
        // Without the ball, a faint marker shows who the switch button would give.
        if s.phase == .play, let team = humanTeam, let o = s.owner, s.players[o].team != team {
            overlay.nextPlayer = engine.switchCandidate(0)
        }
        // The player on the ball sees where he is pointing and who a pass would find.
        if s.phase == .play, let me = s.controlled.first, me >= 0, s.owner == me, s.players[me].action != .down {
            overlay.passTarget = engine.passPreview(controller: 0, stick: lastInput.move)
            if lastInput.move.length > 0.25, s.players[me].action != .hold {
                overlay.heading = (s.players[me].pos, lastInput.move.normalized)
            }
        }

        var focus = s.ball.pos.xy + s.ball.vel.xy * 0.28
        var zoom = 1.0
        // While a change is made the picture goes to the halfway line, where the board and the new man are.
        let changing = s.changeClock != nil ? s.pendingSubstitutions.first : nil
        switch s.phase {
        case .restart, .shootout:
            if let r = s.restart {
                let human = engine.controller(of: r.taker) != nil
                let aimed = r.kind == .penalty || (r.kind == .freeKick && r.spot.distance(to: engine.targetGoal(r.team)) < 34)
                if aimed {
                    let goal = engine.targetGoal(r.team)
                    focus = r.spot + (goal - r.spot) * 0.55
                    zoom = r.kind == .penalty ? 0.62 : 0.8
                    if human {
                        let aim = engine.setPieceAim(r, wobble: false)
                        overlay.aimFrom = r.spot
                        overlay.aimTo = Vec3(aim.point.x, aim.point.y, aim.height)
                    }
                } else {
                    focus = r.spot + (Vec2.zero - r.spot).normalized * 6
                    if human {
                        overlay.aimFrom = r.spot
                        let stick = lastInput.move
                        overlay.aimDirection = stick.length > 0.25 ? stick.normalized
                            : (r.kind == .throwIn ? Vec2(0, r.spot.y >= 0 ? -1 : 1) : (engine.targetGoal(r.team) - r.spot).normalized)
                    }
                }
            }
        case .goal:
            if let scorer = s.scorer, s.players.indices.contains(scorer) {
                focus = s.players[scorer].pos
                zoom = 0.7
            }
        default:
            // The Pro camera of a player career: it stays with the footballer and leans towards the ball.
            if let me = lockedIndex(in: s) {
                let position = s.players[me].pos
                let toBall = s.ball.pos.xy - position
                focus = position + toBall.normalized * min(toBall.length * 0.45, 13)
                zoom = 0.84
            }
        }
        focus.x = clamp(focus.x, -Pitch.halfLength - 4, Pitch.halfLength + 4)
        focus.y = clamp(focus.y, -Pitch.halfWidth - 2, Pitch.halfWidth + 2)
        // Look a little below the ball so the far touchline is not wasted on sky.
        if let changing { focus = MatchSession.touchlineGate(changing.team) + Vec2(0, -9) }
        if isIntro {
            // A wide picture from the halfway line, so both teams are seen coming out.
            focus = Vec2(0, 14)
            zoom = 1.35
            overlay.aimFrom = nil
            overlay.aimTo = nil
            overlay.aimDirection = nil
        }
        overlay.focus = focus
        #if DEBUG
        // For captures: look at the benches, and make a change a few seconds in.
        if ProcessInfo.processInfo.arguments.contains("-benchView") {
            overlay.focus = Vec2(0, Pitch.halfWidth - 6)
            if s.tick == 240, let off = s.players.firstIndex(where: { $0.team == 0 && $0.onPitch && $0.slot == 9 }),
               let on = s.players.firstIndex(where: { $0.team == 0 && !$0.onPitch && $0.naturalPosition != .gk }) {
                substitute(team: 0, off: off, on: on)
            }
        }
        #endif
        overlay.zoom = zoom
        return overlay
    }

    // MARK: - HUD

    private func refreshHUD(force: Bool) {
        let s = engine.state
        if homeGoals != s.score(0) { homeGoals = s.score(0) }
        if awayGoals != s.score(1) { awayGoals = s.score(1) }
        let c = s.displayClock
        let text = String(format: "%02d:%02d", c.minutes, c.seconds)
        if text != clockText { clockText = text }
        let added = s.addedTime.map { "+\(Int(($0 / 60).rounded(.up)))" } ?? ""
        if added != addedText { addedText = added }
        if period != s.period { period = s.period }
        if phase != s.phase { phase = s.phase }
        let has = humanTeam.map { team in s.owner.map { s.players[$0].team == team } ?? (s.possessionTeam == team) } ?? false
        if has != teamHasBall { teamHasBall = has }
        let setPiece = (s.phase == .restart || s.phase == .shootout) && s.restart.map { engine.controller(of: $0.taker) != nil } ?? false
        if setPiece != isSetPiece { isSetPiece = setPiece }
        let adv = s.advantage != nil
        if adv != advantage { advantage = adv }
        if settings.data.radar {
            let dots = s.players.filter(\.onPitch).map { RadarDot(pos: $0.pos, team: $0.team, controlled: s.controlled.contains($0.index), keeper: $0.isKeeper) }
            if dots != radar { radar = dots }
            radarBall = s.ball.pos.xy
        }
        if let so = s.shootout, so.history != shootoutMarks { shootoutMarks = so.history }
        if let id = lockedPlayerID, let team = humanTeam, let me = s.players.first(where: { $0.playerID == id && $0.team == team }) {
            if liveRating != me.stats.rating { liveRating = me.stats.rating }
            if lockedOnPitch != me.onPitch { lockedOnPitch = me.onPitch }
            let met = coachObjectives.map { $0.isMet(stats: me.stats, conceded: s.score(1 - team)) }
            if met != objectivesMet { objectivesMet = met }
        }
        if s.phase == .finished, result == nil {
            result = engine.result()
            audio?.setCrowd(active: false, intensity: 0)
        }
    }

    private func tickBanner(_ dt: Double) {
        if bannerTimer > 0 {
            bannerTimer -= dt
            if bannerTimer <= 0 { banner = nil }
        }
        if commentaryTimer > 0 {
            commentaryTimer -= dt
            if commentaryTimer <= 0 { commentaryLine = "" }
        }
        if !ratingNotes.isEmpty {
            ratingNoteTimer -= dt
            if ratingNoteTimer <= 0 {
                ratingNotes.removeFirst()
                ratingNoteTimer = 1.4
            }
        }
    }

    /// Where the locked footballer is among the match's players, while he is on the pitch.
    private func lockedIndex(in s: MatchState) -> Int? {
        guard let id = lockedPlayerID, let team = humanTeam else { return nil }
        return s.players.firstIndex { $0.playerID == id && $0.team == team && $0.onPitch }
    }

    /// Puts the reason for a change of the footballer's rating on screen. The same thing twice in a row adds up.
    private func note(_ reason: RatingReason, _ delta: Double) {
        if let last = ratingNotes.indices.last, ratingNotes[last].reason == reason {
            ratingNotes[last].delta += delta
        } else {
            ratingNoteCount += 1
            if ratingNotes.isEmpty { ratingNoteTimer = 2.2 }
            ratingNotes.append(RatingNote(id: ratingNoteCount, reason: reason, delta: delta))
            if ratingNotes.count > 3 { ratingNotes.removeFirst() }
        }
    }

    private func show(_ kind: MatchBanner.Kind, _ title: String, _ detail: String = "", colour: RGB = RGB(0xFCBB00), seconds: Double = 2.6) {
        bannerCount += 1
        banner = MatchBanner(id: bannerCount, kind: kind, title: title, detail: detail, colour: colour)
        bannerTimer = seconds
    }

    private func say(_ event: MatchEvent) {
        guard settings.data.commentary, let line = commentary?.line(for: event, state: engine.state) else { return }
        commentaryLine = line
        commentaryTimer = 4.2
    }

    // MARK: - Events

    private func handle(_ events: [MatchEvent]) {
        let s = engine.state
        for event in events {
            say(event)
            switch event {
            case .periodStarted(let kind):
                if kind != .firstHalf || started { snapCamera = true }
                started = true
                audio?.crowd(.kickOff)
            case .kick(let player, let kind, let speed):
                audio?.play(.kick(power: clamp(speed / 30, 0.15, 1)), pan: s.ball.pos.x / Pitch.halfLength * 0.7)
                let boot = BootCatalog.model(s.players[player].boot)
                trail = boot.trail
                if engine.isHuman(player) { haptics?.play(.kick(power: clamp(speed / 30, 0.2, 1))) }
                if speed > 17, kind != .header { scene.kickUpTurf(at: s.ball.pos.xy, strength: (speed - 12) / 20) }
                if speed > 23, kind == .shot || kind == .freeKick || kind == .penalty { scene.punchCamera(clamp((speed - 20) / 120, 0.03, 0.09)) }
            case .bounce(let speed):
                if speed > 2 { audio?.play(.bounce(power: clamp(speed / 14, 0.1, 1)), pan: s.ball.pos.x / Pitch.halfLength * 0.7) }
                if speed > 5 { scene.kickUpTurf(at: s.ball.pos.xy, strength: speed / 22) }
            case .post(let speed):
                audio?.play(.post)
                haptics?.play(.post)
                scene.shakeCamera(clamp(speed / 22, 0.3, 1))
                scene.sparkle(at: s.ball.pos.xy, height: s.ball.pos.z)
            case .net:
                audio?.play(.net)
                scene.rippleNets()
            case .goal(let team, let scorer, _, let ownGoal, let minute):
                refreshHUD(force: true)
                let name = s.players[scorer].name
                show(.goal, lang.t("match.goal"), ownGoal ? lang.t("match.goal.own", name, minute) : lang.t("match.goal.by", name, minute),
                     colour: s.teams[team].kit.primary, seconds: 4)
                audio?.crowd(team == 0 ? .goalHome : .goalAway)
                haptics?.play(.goal)
                scene.flashScreen()
                scene.shakeCamera(0.8)
                scene.shockwave(at: s.ball.pos.xy, colour: SKColor(red: CGFloat(s.teams[team].kit.primary.r) / 255, green: CGFloat(s.teams[team].kit.primary.g) / 255,
                                                                   blue: CGFloat(s.teams[team].kit.primary.b) / 255, alpha: 1))
                if practice == nil {
                    scene.crowdFlashes()
                    let kit = s.teams[team].kit
                    scene.throwConfetti([kit.primary, kit.secondary, RGB(0xFFFFFF)].map {
                        SKColor(red: CGFloat($0.r) / 255, green: CGFloat($0.g) / 255, blue: CGFloat($0.b) / 255, alpha: 1)
                    })
                }
                if settings.data.replays, practice == nil { replayPending = 2.4 }
            case .shot:
                break
            case .save(let keeper, _, _):
                audio?.crowd(.save)
                audio?.play(.gloves, pan: s.ball.pos.x / Pitch.halfLength * 0.7)
                if engine.isHuman(keeper) { haptics?.play(.collision) }
                scene.sparkle(at: s.ball.pos.xy, height: s.ball.pos.z)
            case .tackle(let player, let won, _):
                audio?.play(.tackle, pan: s.players[player].pos.x / Pitch.halfLength * 0.7)
                if engine.isHuman(player), won { haptics?.play(.light) }
                scene.kickUpTurf(at: s.players[player].pos, strength: s.players[player].action == .slide ? 1 : 0.45)
            case .collision(let a, let b, let force):
                if force > 0.5, engine.isHuman(a) || engine.isHuman(b) { haptics?.play(.collision) }
            case .foul(let by, _, _):
                if s.players[by].team == 1 { audio?.crowd(.foulByAway) }
                show(.whistle, lang.t("match.foul"), s.players[by].name, colour: RGB(0xF7F3EA), seconds: 1.8)
            case .advantage:
                break
            case .advantageOver:
                break
            case .card(let player, let kind):
                let p = s.players[player]
                let key = kind == .yellow ? "match.card.yellow" : (kind == .secondYellow ? "match.card.second" : "match.card.red")
                show(.card, lang.t(key), p.name, colour: kind == .yellow ? RGB(0xFACC15) : RGB(0xEF4444), seconds: 3)
                sheetVersion += 1
            case .offside(let player, let lineX):
                offsideLine = (lineX, 2.2)
                show(.whistle, lang.t("match.offside"), s.players[player].name, colour: RGB(0xF7F3EA), seconds: 2)
            case .restart(let kind, _):
                onCheckpoint?(engine.state)
                if kind == .corner { show(.info, lang.t("match.corner"), "", colour: RGB(0xF7F3EA), seconds: 1.4) }
                if kind == .penalty, s.shootout == nil { show(.info, lang.t("match.penalty"), "", colour: RGB(0xEF4444), seconds: 2.2) }
            case .whistle(let kind):
                audio?.play(kind == .short ? .whistleShort : (kind == .long ? .whistleLong : .whistleFullTime))
            case .substitution(_, let off, let on):
                show(.info, lang.t("match.substitution"), lang.t("match.substitution.detail", s.players[on].name, s.players[off].name), colour: RGB(0x22C55E), seconds: 3)
                if practice == nil, walkedOff.remove(off) != nil, previous.players.indices.contains(off) {
                    // The game waited while he left: he carries on from the line he reached.
                    leaving[off] = (previous.players[off].pos, Double(s.tick) * MatchEngine.dt + introElapsed)
                }
                sheetVersion += 1
            case .injury(let player):
                show(.info, lang.t("match.injury"), s.players[player].name, colour: RGB(0xEF4444), seconds: 2.4)
                sheetVersion += 1
            case .halfTime:
                onCheckpoint?(engine.state)
                refreshHUD(force: true)
                audio?.setCrowd(active: false, intensity: 0)
            case .fullTime:
                audio?.crowd(.finalWhistle)
                refreshHUD(force: true)
            case .possession:
                break
            case .controlChanged(_, _):
                haptics?.play(.selection)
            case .rating(let player, let delta, let reason):
                if s.players[player].playerID == lockedPlayerID, s.players[player].team == humanTeam { note(reason, delta) }
            case .skill:
                break
            case .shootoutKick(let team, let player, let scored):
                show(scored ? .goal : .info, lang.t(scored ? "match.shootout.scored" : "match.shootout.missed"), s.players[player].name,
                     colour: s.teams[team].kit.primary, seconds: 1.8)
                audio?.crowd(scored ? (team == 0 ? .goalHome : .goalAway) : .save)
                refreshHUD(force: true)
            case .shootoutWon(let team):
                show(.goal, lang.t("match.shootout.won", s.teams[team].name), "", colour: s.teams[team].kit.primary, seconds: 4)
            case .nearMiss:
                audio?.crowd(.nearMiss)
            case .added(let minutes):
                show(.info, lang.t("match.added", minutes), "", colour: RGB(0xF7F3EA), seconds: 2.4)
            }
        }
    }

    // MARK: - Replays

    /// True while the replay on screen was asked for from the pause menu: it ends back in that menu.
    @ObservationIgnored private var replayOnDemand = false

    /// Whether there is enough play on record to show again.
    var canWatchReplay: Bool { practice == nil && result == nil && history.count > 60 }

    /// Shows the last seconds of play again in slow motion, then returns to the pause menu.
    func watchReplay() {
        guard canWatchReplay, !isReplaying else { return }
        replayOnDemand = true
        isPaused = false
        beginReplay()
    }

    private func beginReplay() {
        guard history.count > 60 else { return }
        // The last seven seconds or so, recorded at thirty frames a second.
        replay = Array(history.suffix(210))
        replayCursor = 0
        isReplaying = true
        input.reset()
    }

    func skipReplay() {
        guard isReplaying else { return }
        isReplaying = false
        replay.removeAll()
        snapCamera = true
        if replayOnDemand {
            replayOnDemand = false
            isPaused = true
        }
    }

    private func replayFrame(_ dt: Double) -> (RenderFrame, SceneOverlay)? {
        let pad = input.read(settings: settings.data)
        if pad.pass || pad.shoot { skipReplay() }
        guard isReplaying, replay.count > 1 else { return (current, makeOverlay()) }
        // Slow motion for the last second and a half before the ball goes in.
        let remaining = Double(replay.count) - replayCursor
        let rate = replayOnDemand ? 0.5 : (remaining < 75 && remaining > 20 ? 0.4 : 0.8)
        replayCursor += dt * 30 * rate
        if replayCursor >= Double(replay.count - 1) {
            skipReplay()
            return (current, makeOverlay())
        }
        let i = Int(replayCursor)
        let frame = RenderFrame.lerp(replay[i], replay[i + 1], replayCursor - Double(i))
        var overlay = SceneOverlay()
        overlay.focus = frame.ball.xy
        overlay.focus.x = clamp(overlay.focus.x, -Pitch.halfLength, Pitch.halfLength)
        overlay.zoom = 0.68
        overlay.snapCamera = replayCursor < 1.5
        overlay.offsideLineX = nil
        return (frame, overlay)
    }

    // MARK: - Actions from the interface

    /// Carries on after half-time or the break before extra time.
    func resumePlay() {
        guard engine.state.phase == .halfTime || engine.state.phase == .periodBreak else { return }
        engine.resume()
        handle(engine.events)
        engine.events.removeAll()
        current = snapshot()
        previous = current
        snapCamera = true
        refreshHUD(force: true)
    }

    func canSubstitute(team: Int) -> Bool { engine.canSubstitute(team: team) }

    @discardableResult
    func substitute(team: Int, off: Int, on: Int) -> Bool {
        let done = engine.requestSubstitution(team: team, off: off, on: on)
        if done {
            handle(engine.events)
            engine.events.removeAll()
            sheetVersion += 1
        }
        return done
    }

    func setTactic(_ tactic: Tactic, team: Int) {
        engine.setTactic(tactic, team: team)
        sheetVersion += 1
    }

    func swap(_ a: Int, _ b: Int) {
        engine.swapSlots(a, b)
        sheetVersion += 1
    }

    /// Plays the rest of the match out without drawing it.
    func simulateToEnd() {
        skipIntro()
        engine.runToEnd()
        engine.events.removeAll()
        current = snapshot()
        previous = current
        refreshHUD(force: true)
    }

    func stop() {
        scene.onFrame = nil
        scene.isPaused = true
        audio?.setCrowd(active: false, intensity: 0)
        input.reset()
    }
}

/// Supplies a line of commentary for something that happened, or nothing when it is not worth a remark.
protocol Commentator: AnyObject {
    func line(for event: MatchEvent, state: MatchState) -> String?
}
