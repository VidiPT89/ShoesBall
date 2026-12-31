import SwiftUI

@main
struct ShoesBallApp: App {
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        #if os(macOS)
        Window(Credits.appName, id: "main") {
            root
                .frame(minWidth: 1100, minHeight: 700)
        }
        .defaultSize(width: 1280, height: 800)
        .commands { AppCommands(model: model) }
        #else
        WindowGroup {
            root
                .statusBarHidden(true)
                .persistentSystemOverlays(.hidden)
        }
        #endif
    }

    private var root: some View {
        RootView()
            .environment(model)
            .environment(model.language)
            .environment(model.settings)
            .environment(\.locale, model.language.locale)
            .preferredColorScheme(model.settings.data.appearance.colorScheme)
            .tint(Tokens.accent)
            .onChange(of: model.settings.data) { _, _ in model.applySettings() }
            .onChange(of: scenePhase) { _, phase in
                switch phase {
                case .active: model.audio.resume()
                case .background: model.audio.suspend()
                default: break
                }
            }
    }
}
