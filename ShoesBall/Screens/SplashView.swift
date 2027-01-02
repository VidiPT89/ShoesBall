import SwiftUI

/// The opening presentation: the logo lands and the author's credits appear in order.
/// It lasts about three seconds and loading carries on behind it.
struct SplashView: View {
    let onFinish: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var finished = false

    private var duration: Double { model.options.splashHold ?? (reduceMotion ? 2.0 : 3.0) }
    @FocusState private var listening: Bool

    private func finish() {
        guard !finished else { return }
        finished = true
        onFinish()
    }

    var body: some View {
        TimelineView(.animation) { timeline in
            let t = timeline.date.timeIntervalSince(start)
            GeometryReader { geo in
                let size = geo.size
                let unit = min(size.width, size.height)
                ZStack {
                    Tokens.ink
                    RadialGradient(colors: [Tokens.orange.opacity(0.32 * ease(t, 0.2, 1.2)), .clear],
                                   center: .center, startRadius: 0, endRadius: unit * 0.75)
                    VStack(spacing: unit * 0.04) {
                        LogoView()
                            .frame(width: unit * 0.5, height: unit * 0.5)
                            .shadow(color: Tokens.orange.opacity(0.45), radius: unit * 0.05)
                            .scaleEffect(reduceMotion ? 1 : 0.6 + 0.4 * spring(t, 0.1))
                            .opacity(ease(t, 0.05, 0.45))
                            .accessibilityIdentifier("splash.title")
                        VStack(spacing: unit * 0.012) {
                            credit(Credits.developer, t: t, at: 1.25, size: unit * 0.042, weight: .semibold, id: "splash.developer")
                            credit(Credits.site, t: t, at: 1.55, size: unit * 0.036, weight: .regular, id: "splash.site")
                            credit(Credits.github, t: t, at: 1.85, size: unit * 0.036, weight: .regular, id: "splash.github")
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .opacity(1 - ease(t, duration - 0.3, duration))
            }
            .ignoresSafeArea()
        }
        .accessibilityElement(children: .contain)
        // A touch, a click or any key moves on at once.
        .contentShape(Rectangle())
        .onTapGesture { finish() }
        .focusable()
        .focusEffectDisabled()
        .focused($listening)
        .onKeyPress { _ in
            finish()
            return .handled
        }
        .onAppear { listening = true }
        .task {
            start = Date()
            model.audio.play(.splashBall)
            try? await Task.sleep(for: .seconds(0.3))
            model.audio.play(.splashLogo)
            try? await Task.sleep(for: .seconds(max(0.1, duration - 0.3)))
            finish()
        }
    }

    private func credit(_ text: String, t: Double, at: Double, size: CGFloat, weight: Font.Weight, id: String) -> some View {
        Text(verbatim: text)
            .font(.system(size: max(12, size), weight: weight, design: .rounded))
            .foregroundStyle(Tokens.warmWhite.opacity(weight == .semibold ? 1 : 0.8))
            .opacity(ease(t, at, at + 0.3))
            .offset(y: reduceMotion ? 0 : (1 - ease(t, at, at + 0.3)) * 10)
            .accessibilityIdentifier(id)
    }

    private func ease(_ t: Double, _ from: Double, _ to: Double) -> Double {
        let p = clamp((t - from) / max(0.001, to - from), 0, 1)
        return p * p * (3 - 2 * p)
    }

    private func spring(_ t: Double, _ from: Double) -> Double {
        let p = max(0, t - from)
        return 1 - exp(-7 * p) * cos(14 * p)
    }
}

/// The game's logo.
struct LogoView: View {
    var body: some View {
        Image("Logo")
            .resizable()
            .interpolation(.high)
            .aspectRatio(1, contentMode: .fit)
            .accessibilityLabel(Credits.appName)
    }
}
