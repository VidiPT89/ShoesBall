import GameController
import SpriteKit
import SwiftUI

/// The match itself: the pitch, the HUD over it, and the panels for pause, half-time and full time.
struct MatchView: View {
    @State private var session: MatchSession
    /// False where walking away is not an option (a career fixture has to produce a result).
    let canAbandon: Bool
    let onFinish: (MatchResult) -> Void
    let onAbandon: () -> Void
    /// Set when the same match can be played again straight away.
    var onRematch: ((MatchResult) -> Void)?
    @Environment(LanguageManager.self) private var lang
    @Environment(AppSettings.self) private var settings
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase
    @State private var showTeam = false
    @State private var showControls = false
    @State private var showSettings = false
    @State private var confirmQuit = false
    /// The save slot of the player career this match belongs to, if it belongs to one.
    private var playerSlot: Int?

    init(match: ActiveMatch, model: AppModel, onFinish: @escaping (MatchResult) -> Void, onAbandon: @escaping () -> Void,
         onRematch: ((MatchResult) -> Void)? = nil) {
        self.onRematch = onRematch
        let made = MatchSession(setup: match.setup, model: model, resume: match.resume)
        made.commentary = match.commentator
        let context = match.context
        made.onCheckpoint = { [weak model] state in model?.checkpoint(state, context: context) }
        _session = State(initialValue: made)
        self.canAbandon = match.canAbandon
        if case .player(let slot) = context { playerSlot = slot }
        self.onFinish = onFinish
        self.onAbandon = onAbandon
    }

    private var showsTouchControls: Bool {
        #if os(macOS)
        return false
        #else
        return session.humanTeam != nil && !session.input.hasController
        #endif
    }

    var body: some View {
        ZStack {
            SpriteView(scene: session.scene, preferredFramesPerSecond: 60, options: [.ignoresSiblingOrder])
                .ignoresSafeArea()
                .accessibilityHidden(true)

            if session.result == nil {
                // Under the scoreboard, so the pause button still answers.
                if session.isIntro, !session.isPaused { lineups }
                hud
                if showsTouchControls, !session.isIntro, !session.isPaused, !session.isReplaying, session.phase != .halfTime, session.phase != .periodBreak {
                    TouchControls(hub: session.input, hasBall: session.teamHasBall, setPiece: session.isSetPiece)
                }
                if session.isReplaying { replayBadge }
            }

            if let result = session.result {
                FullTimePanel(session: session, result: result, onRematch: onRematch.map { again in { again(result) } }) {
                    session.stop()
                    onFinish(result)
                }
            } else if session.phase == .halfTime || session.phase == .periodBreak {
                BreakPanel(session: session, showTeam: $showTeam)
            } else if session.isPaused {
                pausePanel
            }
        }
        .background(Tokens.ink)
        .sheet(isPresented: $showTeam) {
            if let team = session.humanTeam {
                MatchTeamSheet(session: session, team: team)
                    .environment(lang)
                    .environment(model)
                    .environment(settings)
            }
        }
        .sheet(isPresented: $showSettings) {
            PauseSettings()
                .environment(lang)
                .environment(settings)
        }
        .sheet(isPresented: $showControls) {
            ControlsHelp()
                .environment(lang)
                .environment(settings)
        }
        .onAppear {
            model.audio.setMusic(.none)
            model.keyboard.capturing = true
            session.audio?.setCrowd(active: true, intensity: 0.2)
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-startPaused") {
                DispatchQueue.main.asyncAfter(deadline: .now() + 6) { session.isPaused = true }
            }
            #endif
            if let playerSlot { session.coachObjectives = model.playerSession(slot: playerSlot)?.career.pending?.objectives ?? [] }
        }
        .onDisappear {
            model.keyboard.capturing = false
            session.stop()
        }
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, session.result == nil { session.isPaused = true }
        }
        // A controller that drops out mid-match must not leave its player running on his own.
        .onReceive(NotificationCenter.default.publisher(for: .GCControllerDidDisconnect)) { _ in
            if session.result == nil { session.isPaused = true }
        }
        .onChange(of: session.isPaused) { _, paused in
            model.keyboard.capturing = !paused
        }
    }

    // MARK: - HUD

    private var hud: some View {
        VStack(spacing: 0) {
            HStack(alignment: .top, spacing: Tokens.Space.m) {
                VStack(alignment: .leading, spacing: 6) {
                    Scoreboard(session: session)
                    if session.advantage {
                        Text(lang.t("match.advantage"))
                            .font(Tokens.body(.caption, weight: .bold))
                            .foregroundStyle(Tokens.ink)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(Tokens.amber, in: Capsule())
                    }
                    if session.phase == .shootout || session.period == .shootout { shootout }
                    if session.liveRating != nil { PlayerMatchPanel(session: session) }
                }
                Spacer(minLength: 0)
                if let banner = session.banner {
                    BannerView(banner: banner)
                        .transition(.move(edge: .top).combined(with: .opacity))
                        .id(banner.id)
                }
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 8) {
                    Button {
                        model.audio.play(.uiTap)
                        session.isPaused = true
                    } label: {
                        Image(systemName: "pause.fill")
                            .font(.headline)
                            .foregroundStyle(Tokens.warmWhite)
                            .frame(width: 44, height: 44)
                            .background(Tokens.ink.opacity(0.7), in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(lang.t("match.pause"))
                    .accessibilityIdentifier("match.pause")
                }
            }
            .animation(Tokens.spring, value: session.banner)
            Spacer(minLength: 0)
            if settings.data.radar, !session.isReplaying {
                RadarView(session: session)
                    .scaleEffect(0.82, anchor: .bottom)
                    .opacity(0.78)
                    .allowsHitTesting(false)
                    .padding(.bottom, 4)
            }
            // During a replay the bottom of the screen belongs to the button that skips it.
            if !session.commentaryLine.isEmpty, !session.isReplaying {
                Text(session.commentaryLine)
                    .font(Tokens.body(.subheadline, weight: .semibold))
                    .foregroundStyle(Tokens.warmWhite)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 7)
                    .background(Tokens.ink.opacity(0.72), in: Capsule())
                    .frame(maxWidth: 520)
                    .transition(.opacity)
                    .allowsHitTesting(false)
                    .accessibilityIdentifier("hud.commentary")
            }
        }
        .padding(.horizontal, Tokens.Space.l)
        .padding(.vertical, Tokens.Space.m)
        .animation(Tokens.gentle, value: session.commentaryLine)
    }

    private var shootout: some View {
        VStack(alignment: .leading, spacing: 3) {
            ForEach(0..<2, id: \.self) { team in
                HStack(spacing: 4) {
                    Text(session.shortName(team))
                        .font(Tokens.number(.caption, weight: .heavy))
                        .foregroundStyle(Tokens.warmWhite)
                        .frame(width: 40, alignment: .leading)
                    ForEach(Array(session.shootoutMarks[team].enumerated()), id: \.offset) { _, scored in
                        Image(systemName: scored ? "checkmark.circle.fill" : "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(scored ? Tokens.success : Tokens.danger)
                    }
                }
            }
        }
        .padding(8)
        .background(Tokens.ink.opacity(0.8), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
    }

    private var replayBadge: some View {
        VStack {
            Spacer()
            Text(lang.t("match.replay"))
                .font(Tokens.title(.headline))
                .foregroundStyle(Tokens.ink)
                .padding(.horizontal, 14)
                .padding(.vertical, 6)
                .background(Tokens.brandGradient, in: Capsule())
            Button(lang.t("match.replay.skip")) { session.skipReplay() }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .keyboardShortcut(.defaultAction)
        }
        .padding(Tokens.Space.l)
    }

    // MARK: - Line-ups

    /// Both elevens at the sides while the teams come out; a touch anywhere kicks the match off.
    private var lineups: some View {
        ZStack(alignment: .bottom) {
            Color.clear
                .contentShape(Rectangle())
                .onTapGesture { session.skipIntro() }
                .accessibilityIdentifier("match.intro")
                .accessibilityLabel(lang.t("match.intro.skip"))
                .accessibilityAddTraits(.isButton)
            HStack(alignment: .center) {
                lineup(0)
                Spacer()
                lineup(1)
            }
            .padding(.horizontal, Tokens.Space.l)
            .frame(maxHeight: .infinity)
            .allowsHitTesting(false)
            Text(lang.t("match.intro.skip"))
                .font(Tokens.body(.footnote, weight: .semibold))
                .foregroundStyle(Tokens.text)
                .padding(.horizontal, Tokens.Space.m)
                .padding(.vertical, Tokens.Space.xs)
                .background(.regularMaterial, in: Capsule())
                .padding(.bottom, Tokens.Space.m)
                .allowsHitTesting(false)
        }
        .transition(.opacity)
    }

    private func lineup(_ team: Int) -> some View {
        let eleven = session.state.players.filter { $0.team == team && $0.onPitch }.sorted { $0.slot < $1.slot }
        return VStack(alignment: .leading, spacing: 2) {
            Text(session.teamName(team))
                .font(Tokens.body(.subheadline, weight: .bold))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(verbatim: session.state.teams[team].tactic.formation.label)
                .font(Tokens.number(.caption))
                .foregroundStyle(Tokens.accent)
                .padding(.bottom, 2)
            ForEach(eleven, id: \.slot) { player in
                HStack(spacing: Tokens.Space.xs) {
                    Text(verbatim: "\(player.number)")
                        .font(Tokens.number(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                        .frame(width: 22, alignment: .trailing)
                    Text(verbatim: player.name)
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                }
            }
        }
        .padding(Tokens.Space.m)
        .frame(width: 190, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    // MARK: - Pause

    private func pauseSide(_ team: Int) -> some View {
        Text(session.teamName(team))
            .font(Tokens.body(.subheadline, weight: .semibold))
            .foregroundStyle(Tokens.textSecondary)
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .frame(maxWidth: .infinity, alignment: team == 0 ? .trailing : .leading)
    }

    private func pauseAction(_ key: String, icon: String, action: @escaping () -> Void) -> some View {
        Button {
            model.audio.play(.uiTap)
            action()
        } label: {
            Label(lang.t(key), systemImage: icon)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
        }
        .buttonStyle(SecondaryButtonStyle(compact: true))
    }

    private var pausePanel: some View {
        ZStack {
            Tokens.scrim.ignoresSafeArea()
            Card(padding: Tokens.Space.xl) {
                VStack(spacing: Tokens.Space.m) {
                    Text(lang.t("match.paused"))
                        .font(Tokens.display(26))
                        .foregroundStyle(Tokens.brandGradient)
                    HStack(spacing: Tokens.Space.m) {
                        pauseSide(0)
                        Text(verbatim: "\(session.homeGoals) – \(session.awayGoals)")
                            .font(Tokens.number(.title2, weight: .black))
                            .foregroundStyle(Tokens.text)
                            .fixedSize()
                        pauseSide(1)
                    }
                    .accessibilityElement(children: .combine)
                    Button {
                        model.audio.play(.uiConfirm)
                        session.isPaused = false
                    } label: {
                        Label(lang.t("match.resume"), systemImage: "play.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("match.resume")
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: Tokens.Space.s), GridItem(.flexible())], spacing: Tokens.Space.s) {
                        if session.humanTeam != nil {
                            pauseAction("match.team", icon: "person.3.fill") { showTeam = true }
                        }
                        if session.canWatchReplay {
                            pauseAction("match.pause.replay", icon: "backward.end.fill") { session.watchReplay() }
                                .accessibilityIdentifier("match.pause.replay")
                        }
                        pauseAction("match.controls", icon: "gamecontroller.fill") { showControls = true }
                        pauseAction("settings.title", icon: "gearshape.fill") { showSettings = true }
                            .accessibilityIdentifier("match.pause.settings")
                        if canAbandon {
                            pauseAction("match.quit", icon: "rectangle.portrait.and.arrow.right") { confirmQuit = true }
                                .accessibilityIdentifier("match.quit")
                        } else {
                            pauseAction("match.simulate", icon: "forward.end.fill") { session.simulateToEnd() }
                        }
                    }
                }
                .frame(width: 400)
            }
        }
        .confirmationDialog(lang.t("match.quit.confirm"), isPresented: $confirmQuit, titleVisibility: .visible) {
            Button(lang.t("match.quit"), role: .destructive) {
                session.stop()
                onAbandon()
            }
            Button(lang.t("common.cancel"), role: .cancel) {}
        }
    }
}

/// Half-time, and the pause before extra time or penalties.
struct BreakPanel: View {
    let session: MatchSession
    @Binding var showTeam: Bool
    @Environment(LanguageManager.self) private var lang
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = session.state
        ZStack {
            Tokens.scrim.ignoresSafeArea()
            Card(padding: Tokens.Space.l) {
                VStack(spacing: Tokens.Space.s) {
                    Text(lang.t(title(s)))
                        .font(Tokens.title(.title2))
                        .foregroundStyle(Tokens.accent)
                    ScoreLine(session: session)
                    StatsTable(home: s.teams[0].stats, away: s.teams[1].stats, possession: possession(s))
                    HStack(spacing: Tokens.Space.m) {
                        if session.humanTeam != nil {
                            Button(lang.t("match.team")) { showTeam = true }
                                .buttonStyle(SecondaryButtonStyle())
                        }
                        Button(lang.t("common.continue")) {
                            model.audio.play(.uiConfirm)
                            session.resumePlay()
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("match.continue")
                    }
                }
                .frame(width: 440)
            }
        }
    }

    private func title(_ s: MatchState) -> String {
        if s.phase == .halfTime { return "match.halfTime" }
        switch s.period {
        case .secondHalf: return "match.extraTime.next"
        case .extraFirst: return "match.extraTime.half"
        default: return "match.shootout.next"
        }
    }

    private func possession(_ s: MatchState) -> Double {
        let total = s.teams[0].stats.possessionTicks + s.teams[1].stats.possessionTicks
        return total > 0 ? Double(s.teams[0].stats.possessionTicks) / Double(total) : 0.5
    }
}

struct ScoreLine: View {
    let session: MatchSession

    var body: some View {
        HStack(spacing: Tokens.Space.m) {
            Text(session.teamName(0))
                .frame(maxWidth: .infinity, alignment: .trailing)
            Text(verbatim: "\(session.homeGoals) – \(session.awayGoals)")
                .font(Tokens.display(34))
                .foregroundStyle(Tokens.text)
                .accessibilityIdentifier("match.score")
            Text(session.teamName(1))
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .font(Tokens.title(.headline))
        .foregroundStyle(Tokens.text)
        .lineLimit(1)
        .minimumScaleFactor(0.6)
    }
}

struct FullTimePanel: View {
    let session: MatchSession
    let result: MatchResult
    var onRematch: (() -> Void)?
    let onContinue: () -> Void
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        ZStack {
            Tokens.scrim.ignoresSafeArea()
            Card(padding: Tokens.Space.l) {
                VStack(spacing: Tokens.Space.s) {
                    Text(lang.t("match.fullTime"))
                        .font(Tokens.title(.title2))
                        .foregroundStyle(Tokens.accent)
                    ScoreLine(session: session)
                    if let h = result.homeShootout, let a = result.awayShootout {
                        Text(lang.t("match.shootout.score", h, a))
                            .font(Tokens.number(.subheadline))
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    HStack(alignment: .top, spacing: Tokens.Space.xl) {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(result.goals.enumerated()), id: \.offset) { _, goal in
                                HStack(spacing: 6) {
                                    Circle().fill(Color(session.state.teams[goal.team].kit.primary)).frame(width: 8, height: 8)
                                    Text(verbatim: "\(goal.minute)'  \(goal.scorerName)" + (goal.ownGoal ? " (\(lang.t("match.ownGoal.short")))" : (goal.penalty ? " (\(lang.t("match.penalty.short")))" : "")))
                                        .font(Tokens.number(.footnote))
                                        .foregroundStyle(Tokens.text)
                                }
                            }
                            if let best = result.lines.first(where: { $0.playerID == result.playerOfTheMatchID }) {
                                Text(lang.t("match.playerOfTheMatch"))
                                    .font(Tokens.body(.caption, weight: .bold))
                                    .foregroundStyle(Tokens.accent)
                                    .padding(.top, 6)
                                Text(verbatim: "\(best.name)  \(String(format: "%.1f", best.stats.rating))")
                                    .font(Tokens.number(.subheadline))
                                    .foregroundStyle(Tokens.text)
                            }
                        }
                        .frame(width: 190, alignment: .leading)
                        StatsTable(home: result.homeStats, away: result.awayStats, possession: result.possession(of: 0))
                            .frame(width: 330)
                        VStack(spacing: Tokens.Space.s) {
                            if !result.shots.isEmpty {
                                ShotMap(shots: result.shots, home: Color(session.state.teams[0].kit.primary), away: Color(session.state.teams[1].kit.primary))
                                    .frame(width: 180, height: 110)
                                    .accessibilityLabel(lang.t("match.shotMap"))
                            }
                            if session.heatIsWhole, session.heat.samples >= 20 {
                                HeatMap(grid: session.heat)
                                    .frame(width: 180, height: 110)
                                    .accessibilityLabel(lang.t(session.lockedPlayerID == nil ? "match.heat.ball" : "match.heat.you"))
                                Text(lang.t(session.lockedPlayerID == nil ? "match.heat.ball" : "match.heat.you"))
                                    .font(Tokens.body(.caption2))
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                        }
                    }
                    HStack(spacing: Tokens.Space.m) {
                        if let onRematch {
                            Button(lang.t("match.playAgain"), action: onRematch)
                                .buttonStyle(SecondaryButtonStyle())
                                .accessibilityIdentifier("match.playAgain")
                        }
                        Button(lang.t("common.continue"), action: onContinue)
                            .buttonStyle(PrimaryButtonStyle())
                            .keyboardShortcut(.defaultAction)
                            .accessibilityIdentifier("match.finish")
                    }
                }
            }
        }
    }
}

/// The settings worth reaching for in the middle of a match. They take effect as soon as play resumes.
struct PauseSettings: View {
    @Environment(LanguageManager.self) private var lang
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
            HStack {
                Text(lang.t("settings.title")).font(Tokens.title(.title2)).foregroundStyle(Tokens.text)
                Spacer()
                Button(lang.t("common.close")) { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(spacing: Tokens.Space.s) {
                    SettingRow(title: lang.t("settings.camera")) {
                        ChoiceBar(options: CameraChoice.allCases.map { ($0, lang.t("settings.camera." + $0.rawValue)) }, selection: $settings.data.camera)
                    }
                    Divider().overlay(Tokens.stroke)
                    toggle("settings.radar", $settings.data.radar)
                    toggle("settings.commentary", $settings.data.commentary)
                    toggle("settings.replays", $settings.data.replays)
                    Divider().overlay(Tokens.stroke)
                    volume("settings.crowdVolume", $settings.data.crowdVolume)
                    volume("settings.effectsVolume", $settings.data.effectsVolume)
                    Divider().overlay(Tokens.stroke)
                    toggle("settings.highContrast", $settings.data.highContrast)
                    toggle("settings.largeIndicators", $settings.data.largeIndicators)
                }
            }
        }
        .padding(Tokens.Space.l)
        .frame(minWidth: 380, minHeight: 320)
        .background(Tokens.surface)
    }

    private func toggle(_ key: String, _ value: Binding<Bool>) -> some View {
        SettingRow(title: lang.t(key)) {
            Toggle("", isOn: value).labelsHidden().tint(Tokens.orange).accessibilityLabel(lang.t(key))
        }
    }

    private func volume(_ key: String, _ value: Binding<Double>) -> some View {
        SettingRow(title: lang.t(key)) {
            Slider(value: value, in: 0...1).frame(width: 160).tint(Tokens.orange).accessibilityLabel(lang.t(key))
        }
    }
}

struct ControlsHelp: View {
    @Environment(LanguageManager.self) private var lang
    @Environment(AppSettings.self) private var settings
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
            HStack {
                Text(lang.t("match.controls")).font(Tokens.title(.title2)).foregroundStyle(Tokens.text)
                Spacer()
                Button(lang.t("common.close")) { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(GameAction.allCases) { action in
                        HStack {
                            Text(lang.t("action." + action.rawValue))
                            Spacer()
                            Text(KeyboardMonitor.label(for: settings.data.key(for: action)))
                                .font(Tokens.number(.subheadline, weight: .bold))
                                .foregroundStyle(Tokens.accent)
                        }
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.text)
                    }
                    Text(lang.t("controls.help"))
                        .font(Tokens.body(.footnote))
                        .foregroundStyle(Tokens.textSecondary)
                        .padding(.top, Tokens.Space.s)
                    Text(lang.t("settings.controls.gamepad.detail"))
                        .font(Tokens.body(.footnote))
                        .foregroundStyle(Tokens.textSecondary)
                }
            }
        }
        .padding(Tokens.Space.xl)
        .frame(minWidth: 420, minHeight: 380)
        .background(Tokens.background)
    }
}

/// Where the ball, or the user's footballer, spent the match: the warmer the cell, the longer it was there.
struct HeatMap: View {
    let grid: HeatGrid

    var body: some View {
        Canvas { context, size in
            let frame = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            context.fill(Path(roundedRect: frame, cornerRadius: 6), with: .color(Tokens.pitchDeep))
            let peak = Double(max(1, grid.peak))
            let cw = frame.width / Double(HeatGrid.columns), ch = frame.height / Double(HeatGrid.rows)
            context.clip(to: Path(roundedRect: frame, cornerRadius: 6))
            for row in 0..<HeatGrid.rows {
                for column in 0..<HeatGrid.columns where grid[column, row] > 0 {
                    // The square root keeps the quieter parts of the pitch visible beside the busiest one.
                    let share = (Double(grid[column, row]) / peak).squareRoot()
                    let cell = CGRect(x: frame.minX + Double(column) * cw, y: frame.maxY - Double(row + 1) * ch, width: cw + 0.5, height: ch + 0.5)
                    context.fill(Path(cell), with: .color(Tokens.amber.opacity(0.15 + share * 0.5)))
                    if share > 0.6 { context.fill(Path(cell), with: .color(Tokens.orange.opacity((share - 0.6) * 1.6))) }
                }
            }
            var lines = Path(roundedRect: frame, cornerRadius: 6)
            lines.move(to: CGPoint(x: size.width / 2, y: 1))
            lines.addLine(to: CGPoint(x: size.width / 2, y: size.height - 1))
            context.stroke(lines, with: .color(Tokens.warmWhite.opacity(0.45)), lineWidth: 1)
            // The way the team attacks.
            var arrow = Path()
            let y = size.height - 8
            arrow.move(to: CGPoint(x: size.width / 2 - 14, y: y)); arrow.addLine(to: CGPoint(x: size.width / 2 + 14, y: y))
            arrow.move(to: CGPoint(x: size.width / 2 + 9, y: y - 4)); arrow.addLine(to: CGPoint(x: size.width / 2 + 14, y: y))
            arrow.addLine(to: CGPoint(x: size.width / 2 + 9, y: y + 4))
            context.stroke(arrow, with: .color(Tokens.warmWhite.opacity(0.8)), lineWidth: 1.4)
        }
    }
}

struct ShotMap: View {
    let shots: [ShotRecord]
    let home: Color
    let away: Color

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            let frame = CGRect(origin: .zero, size: size).insetBy(dx: 1, dy: 1)
            context.fill(Path(roundedRect: frame, cornerRadius: 6), with: .color(Tokens.pitchDeep))
            var lines = Path(roundedRect: frame, cornerRadius: 6)
            lines.move(to: CGPoint(x: w / 2, y: 1))
            lines.addLine(to: CGPoint(x: w / 2, y: h - 1))
            let areaDepth = w * Pitch.penaltyAreaDepth / Pitch.length, areaHalf = h * 20.16 / Pitch.width
            lines.addRect(CGRect(x: 1, y: h / 2 - areaHalf, width: areaDepth, height: areaHalf * 2))
            lines.addRect(CGRect(x: w - 1 - areaDepth, y: h / 2 - areaHalf, width: areaDepth, height: areaHalf * 2))
            context.stroke(lines, with: .color(Tokens.warmWhite.opacity(0.45)), lineWidth: 1)
            for shot in shots {
                let side: Double = shot.team == 0 ? 1 : -1
                let x = w / 2 + side * abs(shot.position.x) / Pitch.length * w
                let y = h / 2 - side * shot.position.y / Pitch.width * h
                let colour = shot.team == 0 ? home : away
                let r = 3.0 + shot.xg * 5
                let rect = CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)
                if shot.goal {
                    context.fill(Path(ellipseIn: rect), with: .color(colour))
                    context.stroke(Path(ellipseIn: rect), with: .color(Tokens.warmWhite), lineWidth: 1.5)
                } else if shot.onTarget {
                    context.stroke(Path(ellipseIn: rect), with: .color(Tokens.warmWhite), lineWidth: 2.4)
                    context.stroke(Path(ellipseIn: rect), with: .color(colour), lineWidth: 1.4)
                } else {
                    var cross = Path()
                    cross.move(to: CGPoint(x: x - 3, y: y - 3)); cross.addLine(to: CGPoint(x: x + 3, y: y + 3))
                    cross.move(to: CGPoint(x: x + 3, y: y - 3)); cross.addLine(to: CGPoint(x: x - 3, y: y + 3))
                    context.stroke(cross, with: .color(Tokens.warmWhite.opacity(0.75)), lineWidth: 1.4)
                }
            }
        }
    }
}
