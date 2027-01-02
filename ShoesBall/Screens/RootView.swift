import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    private var router: Router { model.router }

    var body: some View {
        ZStack {
            Tokens.background.ignoresSafeArea()
            if model.showSplash {
                SplashView {
                    withAnimation(Tokens.gentle) { model.showSplash = false }
                }
                .transition(.opacity)
            } else if let match = model.activeMatch {
                MatchView(match: match, model: model,
                          onFinish: { result in
                              model.activeMatch = nil
                              model.complete(result, context: match.context, setup: match.setup)
                              match.onFinish(result)
                          },
                          onAbandon: {
                              model.activeMatch = nil
                              model.clearInterruptedMatch { $0 == match.context }
                              match.onAbandon()
                          },
                          onRematch: match.context == .quick || match.context == .shootout ? { result in
                              model.complete(result, context: match.context, setup: match.setup)
                              var again = match.setup
                              again.seed = UInt64.random(in: 1...UInt64.max / 2)
                              model.play(again, context: match.context)
                          } : nil)
                    .id(match.id)
                    .transition(.opacity)
            } else if let practice = model.activePractice {
                PracticeView(practice: practice, model: model)
                    .id(practice.id)
                    .transition(.opacity)
            } else if !model.isReady {
                ProgressView()
                    .controlSize(.large)
                    .tint(Tokens.orange)
            } else {
                screens
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .top) {
            if !model.showSplash, model.activeMatch == nil, model.activePractice == nil, let toast = model.profile.toasts.first {
                ToastView(toast: toast)
                    .id(toast.id)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task {
                        model.audio.play(.uiConfirm)
                        try? await Task.sleep(for: .seconds(2.8))
                        withAnimation(Tokens.gentle) { model.profile.toasts.removeAll { $0.id == toast.id } }
                    }
                    .padding(.top, Tokens.Space.m)
            }
        }
        .animation(Tokens.spring, value: model.profile.toasts.first?.id)
        .alert(lang.t("match.notRecorded.title"), isPresented: Binding(get: { model.resultNotRecorded }, set: { model.resultNotRecorded = $0 })) {
            Button(lang.t("common.ok"), role: .cancel) {}
        } message: {
            Text(lang.t("match.notRecorded.message"))
        }
        .environment(router)
        .task {
            await model.bootstrap()
            openRequestedScreen()
        }
    }

    /// Lets tests and the screenshot script start on a given screen.
    private func openRequestedScreen() {
        #if DEBUG
        if model.openPlayerDemo() { return }
        if model.options.managerDemo { model.managerShelf.openDemo(model: model) }
        #endif
        guard let screen = model.options.screen, let world = model.world else { return }
        switch screen {
        case "tutorial":
            model.startTutorial()
        case "freePlay":
            model.startFreePlay()
        case let name where name.hasPrefix("drill."):
            if let drill = Challenges.drill(String(name.dropFirst(6))) { model.startDrill(drill) }
        case "match", "watch", "fullTime":
            var setup = QuickMatchView.setup(world: world, home: world.clubs[0].id, away: world.clubs[1].id, settings: model.settings.data,
                                             side: screen == "match" ? 0 : nil, weather: model.options.weather ?? .clear,
                                             time: model.options.timeOfDay ?? .night, extraTime: false, seed: 11)
            setup.rules.halfMinutes = 2
            // The closing minutes only, to reach the full-time panel quickly.
            if screen == "fullTime" { setup.scenario = MatchScenario(homeGoals: 1, awayGoals: 1, minute: 78) }
            model.play(setup, context: .demo)
        default:
            let routes: [String: Route] = ["quickMatch": .quickMatch, "settings": .settings, "about": .about, "competitions": .competitions,
                                           "manager": .managerSaves, "player": .playerSaves, "daily": .daily, "shootout": .shootout,
                                           "training": .training, "boots": .boots, "editor": .editor, "records": .records,
                                           "achievements": .achievements]
            if let route = routes[screen] { router.push(route) }
        }
    }

    @ViewBuilder
    private var screens: some View {
        ZStack {
            switch router.current {
            case nil: MainMenuView()
            case .hub(let section): HubView(section: section)
            case .quickMatch: QuickMatchView()
            case .shootout: QuickMatchView(shootoutOnly: true)
            case .competitions: CompetitionsView()
            case .training: TrainingCentreView()
            case .daily: DailyChallengeView()
            case .managerSaves: ManagerCareerView()
            case .settings: SettingsView()
            case .about: AboutView()
            case .boots: BootsView()
            case .editor: EditorView()
            case .records: RecordsView()
            case .achievements: AchievementsView()
            case .playerSaves: PlayerCareerRoot()
            }
        }
        .id(router.path.count)
        .transition(.opacity.combined(with: .scale(scale: 0.985)))
        .animation(Tokens.gentle, value: router.path)
    }
}

#if os(macOS)
struct AppCommands: Commands {
    let model: AppModel

    /// Menu commands only make sense from the menus: not over the splash, nor in the middle of a match.
    private var available: Bool {
        !model.showSplash && model.activeMatch == nil && model.activePractice == nil && model.isReady && !model.hasUnsavedEdits
    }

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button(model.language.t("command.newMatch")) { model.router.open(.quickMatch) }
                .keyboardShortcut("n", modifiers: .command)
                .disabled(!available)
        }
        CommandGroup(replacing: .appSettings) {
            Button(model.language.t("command.settings")) { model.router.open(.settings) }
                .keyboardShortcut(",", modifiers: .command)
                .disabled(!available)
        }
        CommandGroup(replacing: .help) {}
    }
}
#endif

/// A short notice that something was earned. It leaves by itself.
struct ToastView: View {
    let toast: Toast

    var body: some View {
        HStack(spacing: Tokens.Space.m) {
            Image(systemName: toast.icon)
                .font(.title3.weight(.bold))
                .foregroundStyle(Tokens.onAccent)
                .frame(width: 40, height: 40)
                .background(Tokens.brandGradient, in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(toast.title)
                    .font(Tokens.body(.caption, weight: .bold))
                    .foregroundStyle(Tokens.accent)
                Text(toast.detail)
                    .font(Tokens.title(.subheadline))
                    .foregroundStyle(Tokens.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        .padding(.horizontal, Tokens.Space.l)
        .padding(.vertical, Tokens.Space.s)
        .background(.regularMaterial, in: Capsule())
        .overlay(Capsule().strokeBorder(Tokens.stroke))
        .shadow(color: Tokens.scrim.opacity(0.3), radius: 12, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("toast")
    }
}
