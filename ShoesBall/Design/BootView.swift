import SwiftUI

/// A boot seen from the side, drawn from the model's colours and pattern. Works from thumbnail to poster size.
/// The upper carries the primary colour and the trim the secondary, as the figures on the pitch wear them.
struct BootView: View {
    let model: BootModel
    /// A pair not yet earned shows only its outline.
    var locked = false

    /// The drawing is laid out on this grid and scaled to whatever space it is given.
    private static let grid = CGSize(width: 160, height: 100)

    var body: some View {
        Canvas { context, size in
            let scale = min(size.width / BootView.grid.width, size.height / BootView.grid.height)
            context.translateBy(x: (size.width - BootView.grid.width * scale) / 2, y: (size.height - BootView.grid.height * scale) / 2)
            context.scaleBy(x: scale, y: scale)
            // Lines keep a visible weight on small drawings without turning heavy on large ones.
            let hairline = max(0.8, 0.9 / scale)
            if locked {
                let shade = GraphicsContext.Shading.color(Tokens.silhouette)
                context.fill(BootView.studs, with: shade)
                context.fill(BootView.sole, with: shade)
                context.fill(BootView.upper, with: shade)
                context.stroke(BootView.upper, with: .color(Tokens.edge), style: StrokeStyle(lineWidth: hairline, dash: [4, 3]))
                return
            }
            let trim = GraphicsContext.Shading.color(Color(model.secondary))
            let studColour = model.secondary.mixed(with: model.secondary.contrasting, 0.35)
            context.fill(BootView.studs, with: .color(Color(studColour)))
            context.stroke(BootView.studs, with: .color(Tokens.edge), lineWidth: hairline)
            context.fill(BootView.sole, with: trim)
            context.stroke(BootView.sole, with: .color(Tokens.edge), lineWidth: hairline)
            context.fill(BootView.upper, with: .color(Color(model.primary)))
            context.drawLayer { layer in
                layer.clip(to: BootView.upper)
                BootView.drawPattern(model.pattern, in: &layer, with: trim)
                // A soft light along the top of the foot gives the upper some volume.
                layer.fill(BootView.upper, with: .linearGradient(Gradient(colors: [Tokens.warmWhite.opacity(0.28), .clear, Tokens.ink.opacity(0.22)]),
                                                                 startPoint: CGPoint(x: 80, y: 10), endPoint: CGPoint(x: 80, y: 84)))
            }
            let laces = GraphicsContext.Shading.color(Color(model.primary.contrasting))
            for x in stride(from: CGFloat(78), through: 114, by: 9) {
                let edge = 21 + (x - 72) * 0.455
                var lace = Path()
                lace.move(to: CGPoint(x: x, y: edge + 2.5))
                lace.addLine(to: CGPoint(x: x - 8, y: edge + 13))
                context.stroke(lace, with: laces, style: StrokeStyle(lineWidth: 2.2, lineCap: .round))
            }
            context.stroke(BootView.collar, with: trim, style: StrokeStyle(lineWidth: 3.5, lineCap: .round, lineJoin: .round))
            context.stroke(BootView.upper, with: .color(Tokens.edge), lineWidth: hairline)
        }
        .aspectRatio(BootView.grid.width / BootView.grid.height, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: model.name))
        .accessibilityAddTraits(.isImage)
    }

    // MARK: - Shapes

    private static let upper: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 20, y: 24))
        p.addQuadCurve(to: CGPoint(x: 50, y: 22), control: CGPoint(x: 35, y: 31))
        p.addLine(to: CGPoint(x: 58, y: 12))
        p.addQuadCurve(to: CGPoint(x: 70, y: 20), control: CGPoint(x: 66, y: 10))
        p.addCurve(to: CGPoint(x: 146, y: 62), control1: CGPoint(x: 92, y: 34), control2: CGPoint(x: 128, y: 44))
        p.addQuadCurve(to: CGPoint(x: 154, y: 77), control: CGPoint(x: 157, y: 67))
        p.addLine(to: CGPoint(x: 14, y: 80))
        p.addQuadCurve(to: CGPoint(x: 12, y: 50), control: CGPoint(x: 7, y: 68))
        p.addQuadCurve(to: CGPoint(x: 20, y: 24), control: CGPoint(x: 13, y: 34))
        p.closeSubpath()
        return p
    }()

    private static let collar: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 20, y: 25))
        p.addQuadCurve(to: CGPoint(x: 50, y: 23), control: CGPoint(x: 35, y: 32))
        p.addLine(to: CGPoint(x: 58, y: 13))
        return p
    }()

    private static let sole: Path = {
        var p = Path()
        p.move(to: CGPoint(x: 10, y: 77))
        p.addLine(to: CGPoint(x: 155, y: 74.5))
        p.addQuadCurve(to: CGPoint(x: 149, y: 85), control: CGPoint(x: 158, y: 82))
        p.addLine(to: CGPoint(x: 96, y: 86))
        p.addQuadCurve(to: CGPoint(x: 52, y: 86), control: CGPoint(x: 74, y: 81))
        p.addLine(to: CGPoint(x: 17, y: 86.5))
        p.addQuadCurve(to: CGPoint(x: 10, y: 77), control: CGPoint(x: 8, y: 85))
        p.closeSubpath()
        return p
    }()

    /// Two studs under the heel and four under the forefoot; the arch has none.
    private static let studs: Path = {
        var p = Path()
        for x in [22, 40, 100, 116, 132, 145] as [CGFloat] {
            p.move(to: CGPoint(x: x - 4.5, y: 84))
            p.addLine(to: CGPoint(x: x + 4.5, y: 84))
            p.addLine(to: CGPoint(x: x + 2.8, y: 95))
            p.addLine(to: CGPoint(x: x - 2.8, y: 95))
            p.closeSubpath()
        }
        return p
    }()

    /// The four ways an upper is decorated. The context is already clipped to the upper.
    private static func drawPattern(_ pattern: Int, in layer: inout GraphicsContext, with shading: GraphicsContext.Shading) {
        switch pattern {
        case 0: // toe cap and heel counter
            var toe = Path()
            toe.move(to: CGPoint(x: 124, y: 84))
            toe.addQuadCurve(to: CGPoint(x: 134, y: 46), control: CGPoint(x: 120, y: 64))
            toe.addLine(to: CGPoint(x: 164, y: 46))
            toe.addLine(to: CGPoint(x: 164, y: 84))
            toe.closeSubpath()
            layer.fill(toe, with: shading)
            var heel = Path()
            heel.move(to: CGPoint(x: 0, y: 84))
            heel.addLine(to: CGPoint(x: 32, y: 84))
            heel.addQuadCurve(to: CGPoint(x: 26, y: 46), control: CGPoint(x: 36, y: 62))
            heel.addLine(to: CGPoint(x: 0, y: 46))
            heel.closeSubpath()
            layer.fill(heel, with: shading)
        case 1: // a zigzag along the side
            var zigzag = Path()
            zigzag.move(to: CGPoint(x: 8, y: 70))
            for (step, x) in stride(from: CGFloat(22), through: 134, by: 14).enumerated() {
                zigzag.addLine(to: CGPoint(x: x, y: step % 2 == 0 ? 54 : 70))
            }
            layer.stroke(zigzag, with: shading, style: StrokeStyle(lineWidth: 5, lineJoin: .miter))
        case 2: // dots over the side
            var dots = Path()
            for (row, y) in stride(from: CGFloat(47), through: 74, by: 9).enumerated() {
                for x in stride(from: CGFloat(24) + (row % 2 == 0 ? 0 : 6), through: 132, by: 12) {
                    dots.addEllipse(in: CGRect(x: x - 2.3, y: y - 2.3, width: 4.6, height: 4.6))
                }
            }
            layer.fill(dots, with: shading)
        default: // ripples from heel to toe
            for offset in [0, 9] as [CGFloat] {
                var ripple = Path()
                ripple.move(to: CGPoint(x: 6, y: 58 + offset))
                for x in stride(from: CGFloat(6), to: 150, by: 36) {
                    ripple.addCurve(to: CGPoint(x: x + 36, y: 58 + offset), control1: CGPoint(x: x + 12, y: 46 + offset),
                                    control2: CGPoint(x: x + 24, y: 70 + offset))
                }
                layer.stroke(ripple, with: shading, style: StrokeStyle(lineWidth: 3.5, lineCap: .round))
            }
        }
    }
}
