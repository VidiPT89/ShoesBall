import SwiftUI

/// A footballer standing in a kit, drawn from an appearance: skin, hair, height and build.
/// The tones and the six hair styles are the ones the figures on the pitch use.
struct PlayerFigureView: View {
    let appearance: Appearance
    let kit: Kit
    /// Shown on the shirt when there is one.
    var number: Int?
    /// The pair on his feet; plain dark boots when none is given.
    var boot: BootModel?
    /// Only the head, for choosing a hair style.
    var portrait = false

    /// The tallest footballer fills the drawing; everyone else stands a little lower.
    private static let tallest = 205.0

    var body: some View {
        Canvas { context, size in
            let skin = Color(hex: Textures.skinTones[clamp(appearance.skinTone, 0, Textures.skinTones.count - 1)])
            let hair = Color(hex: Textures.hairColours[clamp(appearance.hairColour, 0, Textures.hairColours.count - 1)])
            let style = clamp(appearance.hairStyle, 0, 5)
            // The figure is drawn with its feet at the origin and its head up the negative y axis, 200 units tall at most.
            if portrait {
                let scale = min(size.width, size.height) / 46
                context.translateBy(x: size.width / 2, y: size.height / 2 + 178 * scale)
                context.scaleBy(x: scale, y: scale)
            } else {
                let scale = min(size.width / 84, size.height / 208)
                let tall = CGFloat(clamp(Double(appearance.heightCm), 150, PlayerFigureView.tallest) / PlayerFigureView.tallest)
                let wide: CGFloat = [0.9, 1.0, 1.12][clamp(appearance.build, 0, 2)]
                context.translateBy(x: size.width / 2, y: size.height / 2 + 102 * scale)
                context.fill(Path(ellipseIn: CGRect(x: -26 * scale, y: -4 * scale, width: 52 * scale, height: 9 * scale)), with: .color(Tokens.scrim.opacity(0.25)))
                context.scaleBy(x: scale * tall * wide, y: scale * tall)
                drawBody(&context, skin: skin)
            }
            drawHead(&context, skin: skin, hair: hair, style: style)
        } symbols: {
            KitView(kit: kit)
                .frame(width: 136, height: 136)
                .tag(0)
        }
        .accessibilityHidden(true)
    }

    private func drawBody(_ context: inout GraphicsContext, skin: Color) {
        func block(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, radius: CGFloat = 3) -> Path {
            Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: radius)
        }
        for side in [-1, 1] as [CGFloat] {
            let x = side < 0 ? -15 : 4 as CGFloat
            context.fill(block(x, -80, 11, 32), with: .color(skin))
            context.fill(block(x, -52, 11, 44), with: .color(Color(kit.socks)))
            context.fill(block(side < 0 ? -18 : 3, -9, 15, 9, radius: 4), with: .color(boot.map { Color($0.primary) } ?? Tokens.ink))
            if let boot { context.fill(block(side < 0 ? -18 : 3, -3, 15, 3, radius: 1.5), with: .color(Color(boot.secondary))) }
            context.stroke(block(side < 0 ? -18 : 3, -9, 15, 9, radius: 4), with: .color(Tokens.edge), lineWidth: 0.7)
            var arm = Path()
            arm.move(to: CGPoint(x: side * 29, y: -134))
            arm.addLine(to: CGPoint(x: side * 31, y: -104))
            context.stroke(arm, with: .color(skin), style: StrokeStyle(lineWidth: 7.5, lineCap: .round))
        }
        context.fill(block(-18.5, -102, 37, 30, radius: 5), with: .color(Color(kit.shorts)))
        context.stroke(block(-18.5, -102, 37, 30, radius: 5), with: .color(Tokens.outline), lineWidth: 0.6)
        context.fill(block(-5, -166, 10, 12, radius: 2), with: .color(skin))
        if let shirt = context.resolveSymbol(id: 0) {
            context.draw(shirt, in: CGRect(x: -34, y: -162, width: 68, height: 68))
        }
        if let number {
            // A patch in the shirt colour keeps the number readable over stripes and hoops.
            context.fill(Path(roundedRect: CGRect(x: -11, y: -134, width: 22, height: 20), cornerRadius: 4), with: .color(Color(kit.primary)))
            context.draw(Text(verbatim: String(number)).font(Tokens.display(17)).foregroundStyle(Color(kit.primary.contrasting)),
                         at: CGPoint(x: 0, y: -124))
        }
    }

    private func drawHead(_ context: inout GraphicsContext, skin: Color, hair: Color, style: Int) {
        let head = Path(ellipseIn: CGRect(x: -12, y: -191.5, width: 24, height: 27))
        // Short hair as a cap over the top of the head; several styles build on it.
        var cap = Path()
        cap.move(to: CGPoint(x: -12.6, y: -179))
        cap.addCurve(to: CGPoint(x: 12.6, y: -179), control1: CGPoint(x: -13.5, y: -198), control2: CGPoint(x: 13.5, y: -198))
        cap.addQuadCurve(to: CGPoint(x: -12.6, y: -179), control: CGPoint(x: 0, y: -188))
        cap.closeSubpath()
        if style == 4 {
            context.fill(Path(ellipseIn: CGRect(x: -19, y: -200, width: 38, height: 32)), with: .color(hair))
        }
        context.fill(head, with: .color(skin))
        context.stroke(head, with: .color(Tokens.outline), lineWidth: 0.5)
        switch style {
        case 0: // shaved
            break
        case 1: // short
            context.fill(cap, with: .color(hair))
        case 2: // swept back, longer at the neck
            context.fill(cap, with: .color(hair))
            for x in [-15, 11] as [CGFloat] {
                context.fill(Path(roundedRect: CGRect(x: x, y: -182, width: 4, height: 20), cornerRadius: 2), with: .color(hair))
            }
        case 3: // crest down the middle
            context.fill(Path(roundedRect: CGRect(x: -4, y: -198, width: 8, height: 16), cornerRadius: 3.5), with: .color(hair))
        case 4: // big and round
            context.fill(cap, with: .color(hair))
        default: // tied up
            context.fill(cap, with: .color(hair))
            context.fill(Path(ellipseIn: CGRect(x: -5.5, y: -202, width: 11, height: 11)), with: .color(hair))
        }
        for x in [-4.6, 4.6] as [CGFloat] {
            context.fill(Path(ellipseIn: CGRect(x: x - 1.2, y: -178.5, width: 2.4, height: 2.4)), with: .color(Tokens.ink.opacity(0.8)))
        }
    }
}
