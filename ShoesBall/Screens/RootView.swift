import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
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
                              model.clearInterruptedMatch()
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
            } else if !model.isReady {
                ProgressView()
                    .controlSize(.large)
                    .tint(Tokens.orange)
            } else {
                screens
                    .transition(.opacity)
            }
        }
        .environment(router)
        .task {
            await model.bootstrap()
            openRequestedScreen()
        }
    }

    /// Lets tests and the screenshot script start on a given screen.
    private func openRequestedScreen() {
        guard let screen = model.options.screen, let world = model.world else { return }
        switch screen {
        case "match", "watch":
            var setup = QuickMatchView.setup(world: world, home: world.clubs[0].id, away: world.clubs[1].id, settings: model.settings.data,
                                             side: screen == "watch" ? nil : 0, weather: .clear, time: .night, extraTime: false, seed: 11)
            setup.rules.halfMinutes = 2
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
            case .settings: SettingsView()
            case .about: AboutView()
            default: MainMenuView()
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
    private var available: Bool { !model.showSplash && model.activeMatch == nil && model.isReady }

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
