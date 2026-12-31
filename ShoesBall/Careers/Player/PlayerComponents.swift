import SwiftUI

/// A footballer standing, facing the viewer: the preview of the creation screen and the figure of the career card.
struct PlayerFigureView: View {
    let appearance: Appearance
    let kit: Kit
    let boot: BootModel
    var number = 0

    var body: some View {
        Canvas { context, size in
            // Drawn on a 100 x 200 grid, scaled to fit and centred.
            let scale = min(size.width / 100, size.height / 200)
            let build = CGFloat(clamp(appearance.build, 0, 2))
            let tall = CGFloat(clamp(appearance.heightCm, 150, 210) - 150) / 60
            let height = 176 + tall * 20
            let top = 200 - height
            let origin = CGPoint(x: (size.width - 100 * scale) / 2, y: (size.height - 200 * scale) / 2)
            func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect {
                CGRect(x: origin.x + x * scale, y: origin.y + (top + y * height / 196) * scale, width: w * scale, height: h * height / 196 * scale)
            }
            func fill(_ path: Path, _ rgb: RGB) { context.fill(path, with: .color(Color(rgb))) }
            let skin = RGB(Textures.skinTones[clamp(appearance.skinTone, 0, 5)])
            let hair = RGB(Textures.hairColours[clamp(appearance.hairColour, 0, 5)])
            let shoulders = 40 + build * 7
            let left = 50 - shoulders / 2

            context.fill(Path(ellipseIn: rect(22, 186, 56, 10)), with: .color(Tokens.scrim.opacity(0.35)))
            // Legs, socks and boots.
            for side in [CGFloat(-1), 1] {
                let x = 50 + side * (7 + build) - 6
                fill(Path(roundedRect: rect(x, 108, 12, 44), cornerRadius: 4 * scale), skin)
                fill(Path(roundedRect: rect(x, 142, 12, 36), cornerRadius: 3 * scale), kit.socks)
                fill(Path(roundedRect: rect(x - 2 + side * 2, 176, 16, 11), cornerRadius: 4 * scale), boot.primary)
                fill(Path(rect(x - 2 + side * 2, 183, 16, 4)), boot.secondary)
            }
            fill(Path(roundedRect: rect(left + 3, 98, shoulders - 6, 28), cornerRadius: 4 * scale), kit.shorts)
            // Arms behind the shirt.
            for side in [CGFloat(-1), 1] {
                let x = side < 0 ? left - 8 : left + shoulders - 2
                fill(Path(roundedRect: rect(x, 50, 10, 46), cornerRadius: 5 * scale), skin)
                fill(Path(roundedRect: rect(x, 46, 10, 20), cornerRadius: 4 * scale), kit.primary)
            }
            let shirt = Path(roundedRect: rect(left, 44, shoulders, 60), cornerRadius: 7 * scale)
            fill(shirt, kit.primary)
            context.drawLayer { layer in
                layer.clip(to: shirt)
                let second = GraphicsContext.Shading.color(Color(kit.secondary))
                switch kit.pattern {
                case .plain:
                    break
                case .stripes:
                    for i in stride(from: 0, to: 6, by: 2) { layer.fill(Path(rect(left + CGFloat(i) * shoulders / 5, 44, shoulders / 5, 60)), with: second) }
                case .hoops:
                    for i in stride(from: 1, to: 6, by: 2) { layer.fill(Path(rect(left, 44 + CGFloat(i) * 10, shoulders, 10)), with: second) }
                case .quarters:
                    layer.fill(Path(rect(left, 44, shoulders / 2, 30)), with: second)
                    layer.fill(Path(rect(50, 74, shoulders / 2, 30)), with: second)
                case .sash:
                    var sash = Path()
                    let a = rect(left, 44, shoulders, 60)
                    sash.move(to: CGPoint(x: a.minX, y: a.minY))
                    sash.addLine(to: CGPoint(x: a.minX + a.width * 0.3, y: a.minY))
                    sash.addLine(to: CGPoint(x: a.maxX, y: a.maxY))
                    sash.addLine(to: CGPoint(x: a.maxX - a.width * 0.3, y: a.maxY))
                    sash.closeSubpath()
                    layer.fill(sash, with: second)
                }
            }
            if number > 0 {
                let label = Text(verbatim: "\(number)").font(.system(size: 20 * scale, weight: .heavy, design: .rounded))
                    .foregroundStyle(Color(kit.primary.contrasting))
                context.draw(label, at: CGPoint(x: origin.x + 50 * scale, y: rect(0, 76, 1, 1).midY))
            }
            // Neck, head and hair.
            fill(Path(rect(44, 34, 12, 14)), skin)
            let head = rect(34, 4, 32, 36)
            let style = clamp(appearance.hairStyle, 0, 5)
            if style == 4 { fill(Path(ellipseIn: head.insetBy(dx: -7 * scale, dy: -5 * scale).offsetBy(dx: 0, dy: -5 * scale)), hair) }
            if style == 2 { fill(Path(roundedRect: rect(32, 14, 36, 30), cornerRadius: 8 * scale), hair) }
            if style == 5 { fill(Path(ellipseIn: rect(43, -6, 14, 14)), hair) }
            fill(Path(ellipseIn: head), skin)
            if style > 0 {
                var cap = Path()
                let lift: CGFloat = style == 3 ? 0.2 : 0.42
                cap.addArc(center: CGPoint(x: head.midX, y: head.minY + head.height * 0.48), radius: head.width * 0.52,
                           startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
                cap.addQuadCurve(to: CGPoint(x: head.minX - head.width * 0.02, y: head.minY + head.height * 0.48),
                                 control: CGPoint(x: head.midX, y: head.minY + head.height * lift))
                if style == 3 {
                    fill(Path(roundedRect: rect(44, -2, 12, 22), cornerRadius: 5 * scale), hair)
                } else {
                    fill(cap, hair)
                }
            }
        }
        .aspectRatio(0.5, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A boot in the model's colours.
struct BootSwatch: View {
    let model: BootModel

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            var upper = Path()
            upper.move(to: CGPoint(x: w * 0.06, y: h * 0.2))
            upper.addLine(to: CGPoint(x: w * 0.36, y: h * 0.2))
            upper.addQuadCurve(to: CGPoint(x: w * 0.94, y: h * 0.62), control: CGPoint(x: w * 0.56, y: h * 0.5))
            upper.addQuadCurve(to: CGPoint(x: w * 0.9, y: h * 0.8), control: CGPoint(x: w, y: h * 0.74))
            upper.addLine(to: CGPoint(x: w * 0.08, y: h * 0.8))
            upper.addQuadCurve(to: CGPoint(x: w * 0.06, y: h * 0.2), control: CGPoint(x: 0, y: h * 0.5))
            context.fill(upper, with: .color(Color(model.primary)))
            context.drawLayer { layer in
                layer.clip(to: upper)
                let second = GraphicsContext.Shading.color(Color(model.secondary))
                switch model.pattern % 4 {
                case 0:
                    layer.fill(Path(CGRect(x: w * 0.3, y: 0, width: w * 0.12, height: h)), with: second)
                case 1:
                    layer.fill(Path(CGRect(x: 0, y: h * 0.62, width: w, height: h * 0.2)), with: second)
                case 2:
                    for i in 0..<3 { layer.fill(Path(CGRect(x: w * (0.42 + CGFloat(i) * 0.13), y: 0, width: w * 0.06, height: h)), with: second) }
                default:
                    layer.fill(Path(ellipseIn: CGRect(x: w * 0.1, y: h * 0.3, width: w * 0.3, height: h * 0.4)), with: second)
                }
            }
            context.stroke(upper, with: .color(Tokens.ink.opacity(0.4)), lineWidth: 1)
            for i in 0..<4 {
                let stud = CGRect(x: w * (0.14 + CGFloat(i) * 0.22), y: h * 0.8, width: w * 0.08, height: h * 0.12)
                context.fill(Path(stud), with: .color(Color(model.secondary)))
            }
        }
        .aspectRatio(1.6, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// A horizontal bar for a value out of a hundred, with optional marks along it.
struct MeterBar: View {
    let value: Double
    var marks: [Double] = []
    var tint: Color = Tokens.orange

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Tokens.surfaceStrong)
                Capsule().fill(tint).frame(width: max(6, geo.size.width * clamp(value, 0, 100) / 100))
                ForEach(marks, id: \.self) { mark in
                    Rectangle().fill(Tokens.text.opacity(0.55)).frame(width: 2).offset(x: geo.size.width * mark / 100 - 1)
                }
            }
        }
        .frame(height: 10)
        .animation(Tokens.gentle, value: value)
        .accessibilityHidden(true)
    }
}

/// A number with its caption underneath.
struct StatBlock: View {
    let value: String
    let caption: String

    var body: some View {
        VStack(spacing: 2) {
            Text(verbatim: value)
                .font(Tokens.number(.title3, weight: .heavy))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(Tokens.body(.caption2, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// A small rounded label: a status, a role, a badge.
struct TagLabel: View {
    let text: String
    var tint: Color = Tokens.accent

    var body: some View {
        Text(text)
            .font(Tokens.body(.caption, weight: .bold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .padding(.horizontal, Tokens.Space.s)
            .padding(.vertical, 3)
            .background(tint.opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.4)))
    }
}

/// The header of the player career's own screens. Unlike the shared scaffold its back button does what the
/// screen says, because these screens replace one another inside a single route.
struct PlayerHeader<Trailing: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder var trailing: Trailing
    @Environment(LanguageManager.self) private var lang
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Tokens.Space.m) {
            Button {
                model.audio.play(.uiBack)
                onBack()
            } label: {
                Image(systemName: "chevron.left")
                    .font(.headline.weight(.bold))
                    .foregroundStyle(Tokens.text)
                    .frame(width: 44, height: 44)
                    .background(Tokens.surfaceStrong, in: Circle())
                    .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .keyboardShortcut(.cancelAction)
            .accessibilityLabel(lang.t("common.back"))
            .accessibilityIdentifier("back")
            Text(title)
                .font(Tokens.title(.title2))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Tokens.Space.m)
            trailing
        }
        .padding(.horizontal, Tokens.Space.xl)
        .padding(.vertical, Tokens.Space.s)
    }
}

extension PlayerHeader where Trailing == EmptyView {
    init(title: String, onBack: @escaping () -> Void) {
        self.init(title: title, onBack: onBack, trailing: { EmptyView() })
    }
}

extension BootEffects {
    /// The changes a pair makes, strongest first, as attribute name keys and percentages.
    var listed: [(key: String, percent: Double)] {
        let all: [(String, Double)] = [
            ("pc.attr.pace", pace), ("pc.attr.acceleration", acceleration), ("pc.attr.shotPower", shotPower),
            ("plr.boot.shotAccuracy", shotAccuracy), ("pc.attr.shortPassing", shortPassing), ("pc.attr.longPassing", longPassing),
            ("pc.attr.firstTouch", firstTouch), ("pc.attr.dribbling", dribbling), ("plr.boot.grip", grip), ("pc.attr.tackling", tackling),
        ]
        return all.filter { $0.1 != 0 }.sorted { $0.1 > $1.1 }.map { (key: $0.0, percent: $0.1 * 100) }
    }
}

/// The effects of a pair of boots, one line each: what it adds in green with a plus, what it costs in red with a minus.
struct BootEffectsList: View {
    let effects: BootEffects
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(effects.listed, id: \.key) { effect in
                HStack(spacing: 4) {
                    Text(verbatim: String(format: "%+.1f%%", effect.percent))
                        .font(Tokens.number(.caption, weight: .bold))
                        .foregroundStyle(effect.percent > 0 ? Tokens.gain : Tokens.loss)
                    Text(lang.t(effect.key))
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                        .lineLimit(1)
                }
            }
        }
    }
}
