import SwiftUI

struct MenuEntry: Identifiable {
    let id: String
    let icon: String
    let action: () -> Void
}

struct MainMenuView: View {
    @Environment(LanguageManager.self) private var lang
    @Environment(Router.self) private var router
    @Environment(AppModel.self) private var model

    private var entries: [MenuEntry] {
        [
            MenuEntry(id: "quickMatch", icon: "sportscourt.fill") { router.push(.quickMatch) },
            MenuEntry(id: "settings", icon: "gearshape.fill") { router.push(.settings) },
            MenuEntry(id: "about", icon: "info.circle.fill") { router.push(.about) },
        ]
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: Tokens.Space.l) {
                HStack(spacing: Tokens.Space.m) {
                    LogoView().frame(width: 64, height: 64)
                    Text(Credits.appName)
                        .font(Tokens.display(46))
                        .foregroundStyle(Tokens.brandGradient)
                        .accessibilityAddTraits(.isHeader)
                    Spacer()
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 320), spacing: Tokens.Space.l)], spacing: Tokens.Space.l) {
                    ForEach(entries) { entry in
                        Button {
                            model.audio.play(.uiTap)
                            entry.action()
                        } label: {
                            MenuTile(icon: entry.icon, title: lang.t("menu." + entry.id), detail: lang.t("menu." + entry.id + ".detail"))
                        }
                        .buttonStyle(TileButtonStyle())
                        .accessibilityIdentifier("menu." + entry.id)
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(Tokens.Space.xl)
        }
        .onAppear { model.audio.setMusic(.menu) }
    }
}

struct MenuTile: View {
    let icon: String
    let title: String
    let detail: String
    var prominent = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            Image(systemName: icon)
                .font(.title2.weight(.bold))
                .foregroundStyle(prominent ? Tokens.onAccent : Tokens.accent)
            Spacer(minLength: 0)
            Text(title)
                .font(Tokens.title(.title3))
                .foregroundStyle(prominent ? Tokens.onAccent : Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail)
                .font(Tokens.body(.caption))
                .foregroundStyle(prominent ? Tokens.onAccent.opacity(0.75) : Tokens.textSecondary)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
        }
        .padding(Tokens.Space.l)
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .fill(prominent ? AnyShapeStyle(Tokens.brandGradient) : AnyShapeStyle(Tokens.surface))
        }
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(Tokens.stroke))
        .contentShape(Rectangle())
    }
}

struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Tokens.snappy, value: configuration.isPressed)
    }
}
