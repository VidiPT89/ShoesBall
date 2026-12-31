import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var router = Router()

    var body: some View {
        ZStack {
            Tokens.background.ignoresSafeArea()
            if model.showSplash {
                SplashView {
                    withAnimation(Tokens.gentle) { model.showSplash = false }
                }
                .transition(.opacity)
            } else {
                screens
                    .transition(.opacity)
            }
        }
        .environment(router)
        .task { await model.bootstrap() }
    }

    @ViewBuilder
    private var screens: some View {
        ZStack {
            switch router.current {
            case nil:
                MainMenuView()
            case .settings:
                SettingsView()
            case .about:
                AboutView()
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

    var body: some Commands {
        CommandGroup(replacing: .newItem) {}
        CommandGroup(replacing: .help) {}
    }
}
#endif
