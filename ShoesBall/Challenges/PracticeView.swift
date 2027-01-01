import GameController
import SpriteKit
import SwiftUI

/// A drill of the training centre or the tutorial: the pitch, the usual controls and a small scoreboard of its own.
struct PracticeView: View {
    let practice: ActivePractice
    @State private var session: MatchSession
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(AppSettings.self) private var settings
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var showControls = false

    init(practice: ActivePractice, model: AppModel) {
        self.practice = practice
        _session = State(initialValue: PracticeView.makeSession(practice, model: model))
    }

    private static func makeSession(_ practice: ActivePractice, model: AppModel) -> MatchSession {
        let data = model.settings.data
        let controls = ControllerSetup(team: 0, lockedPlayerID: nil, passAssist: data.passAssist, shotAssist: data.shotAssist,
                                       autoSwitch: data.autoSwitch, twoButton: data.twoButton)
        let engine = PracticeEngine(kind: practice.kind, player: practice.player, team: practice.team,
                                    seed: UInt64.random(in: 1...UInt64.max / 2), difficulty: data.difficulty, controls: controls)
        return MatchSession(practice: engine, model: model)
    }

    private var showsTouchControls: Bool {
        #if os(macOS)
        return false
        #else
        return !session.input.hasController
        #endif
    }

    var body: some View {
        ZStack {
            SpriteView(scene: session.scene, preferredFramesPerSecond: 60, options: [.ignoresSiblingOrder])
                .ignoresSafeArea()
                .accessibilityHidden(true)
            if let drill = session.drill {
                if drill.finished {
                    finished(drill)
                } else {
                    hud(drill)
                    if showsTouchControls, !session.isPaused {
                        TouchControls(hub: session.input, hasBall: session.teamHasBall, setPiece: session.isSetPiece)
                    }
                    if session.isPaused { pausePanel }
                }
            }
        }
        .background(Tokens.ink)
        .sheet(isPresented: $showControls) {
            ControlsHelp()
                .environment(lang)
                .environment(settings)
        }
        .onAppear {
            model.audio.setMusic(.none)
            model.keyboard.capturing = true
        }
        .onDisappear {
            model.keyboard.capturing = false
            session.stop()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, session.drill?.finished == false { session.isPaused = true }
        }
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidDisconnect)) { _ in
            if session.drill?.finished == false { session.isPaused = true }
        }
        .onChange(of: session.isPaused) { _, paused in
            model.keyboard.capturing = !paused
        }
        .onChange(of: session.drill?.completedSteps ?? []) { _, steps in
            // Ticked off as they happen, so a tutorial left half-way carries on from there next time it matters.
            for step in steps where !model.profile.profile.tutorialSteps.contains(step.rawValue) {
                model.profile.update { $0.completeTutorialStep(step.rawValue) }
            }
        }
    }

    private var title: String {
        switch practice.kind {
        case .tutorial: return lang.t("practice.tutorial")
        case .freePlay: return lang.t("practice.free")
        default: return lang.t("ch.drill." + drillID)
        }
    }

    /// The catalogue calls the goalkeeper drill by another name than the engine does.
    private var drillID: String {
        DrillKind.allCases.first { $0.practice == practice.kind }?.rawValue ?? practice.kind.rawValue
    }

    // MARK: - HUD

    private func hud(_ drill: MatchSession.DrillStatus) -> some View {
        VStack(spacing: Tokens.Space.s) {
            HStack(alignment: .top, spacing: Tokens.Space.m) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(Tokens.body(.caption, weight: .bold))
                        .foregroundStyle(Tokens.amber)
                    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.m) {
                        Text(verbatim: "\(drill.score)")
                            .font(Tokens.number(.title, weight: .heavy))
                            .foregroundStyle(Tokens.warmWhite)
                            .contentTransition(.numericText())
                            .accessibilityLabel(lang.t("practice.score", drill.score))
                        if practice.kind == .slalom {
                            Label(String(format: "%.0f", max(0, drill.timeLeft)), systemImage: "timer")
                                .font(Tokens.number(.headline))
                                .foregroundStyle(drill.timeLeft < 8 ? Tokens.danger : Tokens.warmWhite)
                        } else if drill.attempts > 0 {
                            Text(verbatim: "\(min(drill.attempt, drill.attempts)) / \(drill.attempts)")
                                .font(Tokens.number(.headline))
                                .foregroundStyle(Tokens.warmWhite.opacity(0.8))
                        }
                    }
                }
                .padding(.horizontal, Tokens.Space.m)
                .padding(.vertical, Tokens.Space.s)
                .background(Tokens.ink.opacity(0.72), in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                // The tutorial has lessons, not points.
                .opacity(practice.kind == .tutorial ? 0 : 1)
                .accessibilityHidden(practice.kind == .tutorial)
                Spacer(minLength: 0)
                if let outcome = drill.lastOutcome {
                    feedback(outcome, points: drill.lastPoints)
                        .id(drill.feedback)
                        .transition(reduceMotion ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
                }
                Spacer(minLength: 0)
                Button {
                    model.audio.play(.uiTap)
                    session.isPaused = true
                } label: {
                    Image(systemName: "pause.fill")
                        .font(.headline)
                        .foregroundStyle(Tokens.warmWhite)
                        .frame(width: 44, height: 44)
                        .background(Tokens.ink.opacity(0.72), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(lang.t("match.pause"))
                .accessibilityIdentifier("practice.pause")
            }
            Spacer(minLength: 0)
            // Low and central: clear of the play above and of the thumbs at either side.
            if let step = drill.step { prompt(step, progress: drill.stepProgress, done: drill.completedSteps.count) }
        }
        .padding(Tokens.Space.m)
        .animation(Tokens.snappy, value: drill.feedback)
    }

    private func feedback(_ outcome: PracticeOutcome, points: Int) -> some View {
        HStack(spacing: Tokens.Space.s) {
            Image(systemName: points > 0 ? "checkmark.circle.fill" : (points < 0 ? "minus.circle.fill" : "xmark.circle.fill"))
            Text(lang.t("practice.outcome.\(outcome.rawValue)"))
            if points != 0 {
                Text(verbatim: points > 0 ? "+\(points)" : "\(points)").font(Tokens.number(.subheadline, weight: .heavy))
            }
        }
        .font(Tokens.body(.subheadline, weight: .bold))
        .foregroundStyle(Tokens.ink)
        .padding(.horizontal, Tokens.Space.m)
        .frame(minHeight: 36)
        .background(points > 0 ? Tokens.amber : Tokens.warmWhite, in: Capsule())
        .accessibilityElement(children: .combine)
    }

    private func prompt(_ step: PracticeTutorialStep, progress: Double, done: Int) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(lang.t("ch.tutorial.\(step.rawValue)"))
                    .font(Tokens.title(.headline))
                    .foregroundStyle(Tokens.amber)
                Spacer()
                Text(verbatim: "\(done + 1) / \(PracticeTutorialStep.allCases.count)")
                    .font(Tokens.number(.caption))
                    .foregroundStyle(Tokens.warmWhite.opacity(0.7))
            }
            Text(lang.t("ch.tutorial.\(step.rawValue).body"))
                .font(Tokens.body(.subheadline))
                .foregroundStyle(Tokens.warmWhite)
                .fixedSize(horizontal: false, vertical: true)
            Text(lang.t(deviceHint))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.warmWhite.opacity(0.7))
                .fixedSize(horizontal: false, vertical: true)
            ProgressView(value: clamp(progress, 0, 1))
                .tint(Tokens.amber)
        }
        .padding(Tokens.Space.m)
        .frame(maxWidth: 400, alignment: .leading)
        .background(Tokens.ink.opacity(0.8), in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("practice.prompt")
    }

    /// Where the controls are depends on what the player is holding.
    private var deviceHint: String {
        if session.input.hasController { return "practice.hint.pad" }
        #if os(macOS)
        return "practice.hint.keys"
        #else
        return "practice.hint.touch"
        #endif
    }

    // MARK: - Panels

    private var pausePanel: some View {
        ZStack {
            Tokens.scrim.ignoresSafeArea()
            Card(padding: Tokens.Space.xl) {
                VStack(spacing: Tokens.Space.m) {
                    Text(title).font(Tokens.title(.title2)).foregroundStyle(Tokens.text)
                    if practice.kind != .tutorial {
                        Text(lang.t(practice.kind == .freePlay ? "practice.free.body" : "ch.drill.\(drillID).body"))
                            .font(Tokens.body(.subheadline))
                            .foregroundStyle(Tokens.textSecondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 360)
                    }
                    Button(lang.t("match.resume")) { session.isPaused = false }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("practice.resume")
                    Button(lang.t("match.controls")) { showControls = true }
                        .buttonStyle(SecondaryButtonStyle())
                    Button(lang.t("practice.restart")) { restart() }
                        .buttonStyle(SecondaryButtonStyle())
                    Button(lang.t("practice.leave")) { leave() }
                        .buttonStyle(SecondaryButtonStyle())
                        .accessibilityIdentifier("practice.leave")
                }
            }
        }
    }

    private func finished(_ drill: MatchSession.DrillStatus) -> some View {
        let guide = PracticeEngine.scoreGuide(for: practice.kind)
        let medal: Medal = drill.score >= guide.gold ? .gold : (drill.score >= guide.silver ? .silver : (drill.score >= guide.bronze ? .bronze : .none))
        return ZStack {
            Tokens.scrim.ignoresSafeArea()
            Card(padding: Tokens.Space.xl) {
                VStack(spacing: Tokens.Space.m) {
                    Text(title).font(Tokens.title(.title3)).foregroundStyle(Tokens.accent)
                    if practice.kind == .tutorial {
                        Image(systemName: "checkmark.seal.fill").font(.system(size: 54)).foregroundStyle(Tokens.brandGradient)
                        Text(lang.t("practice.tutorial.done"))
                            .font(Tokens.body(.body))
                            .foregroundStyle(Tokens.text)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: 380)
                    } else {
                        MedalBadge(medal: medal).frame(width: 72, height: 72)
                        Text(verbatim: "\(drill.score)")
                            .font(Tokens.display(48))
                            .foregroundStyle(Tokens.text)
                            .accessibilityLabel(lang.t("practice.score", drill.score))
                        Text(lang.t(medal.key)).font(Tokens.title(.headline)).foregroundStyle(Tokens.textSecondary)
                        Text(lang.t("practice.marks", guide.bronze, guide.silver, guide.gold))
                            .font(Tokens.number(.caption))
                            .foregroundStyle(Tokens.textFaint)
                    }
                    HStack(spacing: Tokens.Space.m) {
                        Button(lang.t("practice.again")) { restart(recording: drill.score) }
                            .buttonStyle(SecondaryButtonStyle())
                            .accessibilityIdentifier("practice.again")
                        Button(lang.t("common.continue")) {
                            practice.onFinish(drill.score)
                            model.activePractice = nil
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("practice.finish")
                    }
                }
            }
        }
    }

    /// Starts the same drill from the top. A finished run is recorded first, so a retry never throws a score away.
    private func restart(recording score: Int? = nil) {
        if let score { practice.onFinish(score) }
        let again = ActivePractice(kind: practice.kind, player: practice.player, team: practice.team, onFinish: practice.onFinish)
        model.activePractice = again
    }

    private func leave() {
        model.activePractice = nil
    }
}

/// A medal drawn as a shape as well as a colour: none is an empty ring, then one, two and three chevrons.
struct MedalBadge: View {
    let medal: Medal

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let rect = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side).insetBy(dx: side * 0.06, dy: side * 0.06)
            let colour: Color
            switch medal {
            case .none: colour = Tokens.textFaint
            case .bronze: colour = Tokens.bronze
            case .silver: colour = Tokens.silver
            case .gold: colour = Tokens.amber
            }
            if medal == .none {
                context.stroke(Path(ellipseIn: rect), with: .color(colour), style: StrokeStyle(lineWidth: side * 0.06, dash: [side * 0.1, side * 0.08]))
                return
            }
            context.fill(Path(ellipseIn: rect), with: .color(colour))
            context.stroke(Path(ellipseIn: rect.insetBy(dx: side * 0.07, dy: side * 0.07)), with: .color(Tokens.ink.opacity(0.35)), lineWidth: side * 0.03)
            let count = medal.rawValue
            for i in 0..<count {
                let y = rect.midY + (CGFloat(i) - CGFloat(count - 1) / 2) * side * 0.16
                var chevron = Path()
                chevron.move(to: CGPoint(x: rect.midX - side * 0.18, y: y + side * 0.07))
                chevron.addLine(to: CGPoint(x: rect.midX, y: y - side * 0.07))
                chevron.addLine(to: CGPoint(x: rect.midX + side * 0.18, y: y + side * 0.07))
                context.stroke(chevron, with: .color(Tokens.ink), style: StrokeStyle(lineWidth: side * 0.07, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}
