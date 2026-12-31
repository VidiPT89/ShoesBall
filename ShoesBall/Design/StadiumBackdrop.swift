import SwiftUI

/// A stadium seen from far away, alive behind the main menu: daylight in the light appearance, floodlit at night in the dark one.
struct StadiumBackdrop: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        // A slow frame rate is plenty for twinkling stands and keeps the menu cheap while it idles.
        TimelineView(.animation(minimumInterval: 1.0 / 20.0, paused: reduceMotion || scenePhase != .active)) { timeline in
            let t = reduceMotion ? 0 : timeline.date.timeIntervalSinceReferenceDate
            Canvas { context, size in
                draw(in: &context, size: size, time: t, night: scheme == .dark)
            }
        }
        .overlay(LinearGradient(colors: [Tokens.background.opacity(0.15), Tokens.background.opacity(0.72)], startPoint: .top, endPoint: .bottom))
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }

    /// Stable pseudo-random value per seat, so the crowd does not reshuffle between frames.
    private func hash(_ a: Int, _ b: Int) -> Double {
        var x = UInt64(truncatingIfNeeded: a &* 73856093 ^ b &* 19349663) &+ 0x9E3779B97F4A7C15
        x = (x ^ (x >> 30)) &* 0xBF58476D1CE4E5B9
        x = (x ^ (x >> 27)) &* 0x94D049BB133111EB
        return Double((x ^ (x >> 31)) % 10_000) / 10_000
    }

    private func draw(in context: inout GraphicsContext, size: CGSize, time: Double, night: Bool) {
        let w = size.width, h = size.height
        context.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: [Tokens.skyTop, Tokens.skyBottom]), startPoint: .zero, endPoint: CGPoint(x: 0, y: h * 0.7)))

        let horizon = h * 0.62
        // Far stand: a shallow bowl across the whole width.
        var far = Path()
        far.move(to: CGPoint(x: -20, y: horizon))
        far.addQuadCurve(to: CGPoint(x: w + 20, y: horizon), control: CGPoint(x: w / 2, y: horizon - h * 0.34))
        far.addLine(to: CGPoint(x: w + 20, y: h))
        far.addLine(to: CGPoint(x: -20, y: h))
        far.closeSubpath()
        context.fill(far, with: .color(Tokens.stand))

        // The crowd: rows of dots that follow the curve of the bowl, a few of them flickering.
        let rows = 9
        let columns = Int(w / 9)
        for row in 0..<rows {
            let depth = Double(row) / Double(rows)
            for column in 0..<columns {
                let u = (Double(column) + 0.5) / Double(columns)
                let arch = 4 * u * (1 - u)
                let top = horizon - h * 0.17 * arch
                let y = top + (horizon - top) * depth * 0.85 + 6
                guard y < horizon - 2 else { continue }
                let seed = hash(row, column)
                let wave = sin(time * (0.8 + seed * 2.2) + seed * 40)
                // Most seats sit still; the ones that move bob a little and brighten.
                let lively = seed > 0.55
                let alpha = (night ? 0.16 : 0.3) + (lively ? 0.22 * (wave * 0.5 + 0.5) : 0)
                let bob = lively ? wave * 0.9 : 0
                let rect = CGRect(x: u * w - 1.4, y: y + bob, width: 2.8, height: 2.8)
                context.fill(Path(ellipseIn: rect), with: .color(Tokens.crowdDot.opacity(alpha)))
            }
        }

        // Front wall and the pitch beyond it.
        context.fill(Path(CGRect(x: 0, y: horizon - 2, width: w, height: h * 0.05)), with: .color(Tokens.standFront))
        let pitchTop = horizon + h * 0.045
        context.fill(Path(CGRect(x: 0, y: pitchTop, width: w, height: h - pitchTop)),
                     with: .linearGradient(Gradient(colors: [Tokens.pitch, Tokens.pitchDeep]), startPoint: CGPoint(x: 0, y: pitchTop), endPoint: CGPoint(x: 0, y: h)))
        // Mown stripes fan out towards the viewer.
        for stripe in stride(from: -8, through: 8, by: 2) {
            var path = Path()
            let x0 = w / 2 + Double(stripe) * w * 0.035, x1 = w / 2 + Double(stripe + 1) * w * 0.035
            path.move(to: CGPoint(x: x0, y: pitchTop))
            path.addLine(to: CGPoint(x: x1, y: pitchTop))
            path.addLine(to: CGPoint(x: w / 2 + Double(stripe + 1) * w * 0.14, y: h))
            path.addLine(to: CGPoint(x: w / 2 + Double(stripe) * w * 0.14, y: h))
            path.closeSubpath()
            context.fill(path, with: .color(Tokens.warmWhite.opacity(0.05)))
        }

        // Floodlight pylons at both ends of the bowl.
        for side in [0.1, 0.9] {
            let x = w * side
            let top = horizon - h * 0.36
            context.fill(Path(CGRect(x: x - 2, y: top, width: 4, height: horizon - top)), with: .color(Tokens.standFront))
            let head = CGRect(x: x - 20, y: top - 12, width: 40, height: 16)
            context.fill(Path(roundedRect: head, cornerRadius: 3), with: .color(Tokens.standFront))
            for lamp in 0..<4 {
                let rect = CGRect(x: head.minX + 4 + Double(lamp) * 9, y: head.minY + 4, width: 6, height: 8)
                context.fill(Path(ellipseIn: rect), with: .color(Tokens.floodlight.opacity(night ? 1 : 0.55)))
            }
            if night {
                let pulse = 0.85 + 0.15 * sin(time * 0.7 + side * 9)
                let radius = h * 0.5
                let glow = CGRect(x: x - radius, y: top - radius, width: radius * 2, height: radius * 2)
                context.fill(Path(ellipseIn: glow),
                             with: .radialGradient(Gradient(colors: [Tokens.floodlight.opacity(0.34 * pulse), .clear]),
                                                   center: CGPoint(x: x, y: top), startRadius: 0, endRadius: radius))
                // The beam that falls on the grass.
                var beam = Path()
                beam.move(to: CGPoint(x: x, y: top))
                beam.addLine(to: CGPoint(x: w / 2 - w * 0.3, y: h))
                beam.addLine(to: CGPoint(x: w / 2 + w * 0.3, y: h))
                beam.closeSubpath()
                context.fill(beam, with: .linearGradient(Gradient(colors: [Tokens.floodlight.opacity(0.12 * pulse), .clear]),
                                                         startPoint: CGPoint(x: x, y: top), endPoint: CGPoint(x: w / 2, y: h)))
            }
        }

        // Every so often a ball sails across.
        let cycle = 11.0
        let phase = time.truncatingRemainder(dividingBy: cycle) / 3.2
        if phase < 1, time > 0 {
            let pass = Int(time / cycle)
            let leftToRight = pass % 2 == 0
            let u = leftToRight ? phase : 1 - phase
            let x = -30 + (w + 60) * u
            let peak = h * (0.2 + 0.12 * hash(pass, 7))
            let y = pitchTop + h * 0.1 - peak * 4 * phase * (1 - phase)
            let radius = 7.0
            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
            context.fill(Path(ellipseIn: rect.offsetBy(dx: 0, dy: 1.5)), with: .color(Tokens.ink.opacity(0.25)))
            context.fill(Path(ellipseIn: rect), with: .color(Tokens.warmWhite))
            var panel = Path()
            let spin = time * 6
            for k in 0..<3 {
                let a = spin + Double(k) * 2.094
                panel.addEllipse(in: CGRect(x: x + cos(a) * 3.4 - 1.6, y: y + sin(a) * 3.4 - 1.6, width: 3.2, height: 3.2))
            }
            context.fill(panel, with: .color(Tokens.ink.opacity(0.8)))
        }
    }
}
