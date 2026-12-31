import SwiftUI

/// The opening presentation: a ball drops in, the name lands, and the author's credits appear in order.
/// It lasts about three seconds and loading carries on behind it.
struct SplashView: View {
    let onFinish: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var start = Date()
    @State private var finished = false

    private var duration: Double { model.options.splashHold ?? 3.0 }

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
                    VStack(spacing: unit * 0.035) {
                        ball(t: t, unit: unit)
                        Text(Credits.appName)
                            .font(Tokens.display(unit * 0.15))
                            .foregroundStyle(Tokens.brandGradient)
                            .scaleEffect(reduceMotion ? 1 : 0.7 + 0.3 * spring(t, 0.75))
                            .opacity(ease(t, 0.75, 1.05))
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
        .task {
            start = Date()
            model.audio.play(.splashBall)
            try? await Task.sleep(for: .seconds(0.75))
            model.audio.play(.splashLogo)
            try? await Task.sleep(for: .seconds(max(0.1, duration - 0.75)))
            guard !finished else { return }
            finished = true
            onFinish()
        }
    }

    private func ball(t: Double, unit: CGFloat) -> some View {
        // Three bounces of falling height, then rest.
        let drop: Double = {
            guard !reduceMotion else { return 0 }
            // Falls for 0.22 s, then bounces twice, each lower and shorter.
            if t < 0.22 { return 1 - pow(t / 0.22, 2) }
            for (from, length, height) in [(0.22, 0.34, 0.3), (0.56, 0.2, 0.09)] where t < from + length {
                let p = (t - from) / length
                return height * 4 * p * (1 - p)
            }
            return 0
        }()
        return BallMark()
            .frame(width: unit * 0.2, height: unit * 0.2)
            .rotationEffect(.degrees(reduceMotion ? 0 : min(t, 1.0) * 220))
            .offset(y: -CGFloat(drop) * unit * 0.3)
            .opacity(ease(t, 0, 0.12))
            .shadow(color: Tokens.orange.opacity(0.5), radius: unit * 0.03)
            .accessibilityHidden(true)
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

/// The ball drawn by code: a warm-white sphere with dark panels.
struct BallMark: View {
    var body: some View {
        Canvas { context, size in
            let r = min(size.width, size.height) / 2
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let circle = Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            context.fill(circle, with: .radialGradient(Gradient(colors: [.white, Color(hex: 0xE9E2D2), Color(hex: 0xB9B09B)]),
                                                       center: CGPoint(x: c.x - r * 0.35, y: c.y - r * 0.4), startRadius: 0, endRadius: r * 1.5))
            context.clip(to: circle)
            func pentagon(_ centre: CGPoint, _ radius: CGFloat, _ rotation: CGFloat) -> Path {
                var path = Path()
                for k in 0..<5 {
                    let a = rotation + CGFloat(k) * 2 * .pi / 5
                    let p = CGPoint(x: centre.x + cos(a) * radius, y: centre.y + sin(a) * radius)
                    if k == 0 { path.move(to: p) } else { path.addLine(to: p) }
                }
                path.closeSubpath()
                return path
            }
            let ink = GraphicsContext.Shading.color(Tokens.ink)
            context.fill(pentagon(c, r * 0.34, -.pi / 2), with: ink)
            for k in 0..<5 {
                let a = -.pi / 2 + CGFloat(k) * 2 * .pi / 5
                var seam = Path()
                seam.move(to: CGPoint(x: c.x + cos(a) * r * 0.34, y: c.y + sin(a) * r * 0.34))
                seam.addLine(to: CGPoint(x: c.x + cos(a) * r * 0.75, y: c.y + sin(a) * r * 0.75))
                context.stroke(seam, with: .color(Tokens.ink.opacity(0.55)), lineWidth: max(1, r * 0.05))
                let b = a + .pi / 5
                context.fill(pentagon(CGPoint(x: c.x + cos(b) * r * 0.95, y: c.y + sin(b) * r * 0.95), r * 0.3, b + .pi), with: ink)
            }
        }
    }
}
