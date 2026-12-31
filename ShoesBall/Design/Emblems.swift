import SwiftUI

/// A club crest, drawn from its description: an outline, a way of dividing the field, and a symbol.
struct CrestView: View {
    let crest: Crest

    var body: some View {
        Canvas { context, size in
            let side = min(size.width, size.height)
            let rect = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side).insetBy(dx: side * 0.04, dy: side * 0.04)
            let outline = CrestView.outline(crest.shape, in: rect)
            context.fill(outline, with: .color(Color(crest.primary)))
            context.drawLayer { layer in
                layer.clip(to: outline)
                let second = GraphicsContext.Shading.color(Color(crest.secondary))
                switch crest.division % Crest.divisionCount {
                case 1:
                    layer.fill(Path(CGRect(x: rect.midX, y: rect.minY, width: rect.width / 2, height: rect.height)), with: second)
                case 2:
                    for i in stride(from: 0, to: 5, by: 2) {
                        layer.fill(Path(CGRect(x: rect.minX + rect.width * (CGFloat(i) + 0.5) / 5.5, y: rect.minY, width: rect.width / 5.5, height: rect.height)), with: second)
                    }
                case 3:
                    var chevron = Path()
                    chevron.move(to: CGPoint(x: rect.minX, y: rect.maxY))
                    chevron.addLine(to: CGPoint(x: rect.midX, y: rect.midY - rect.height * 0.05))
                    chevron.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                    chevron.closeSubpath()
                    layer.fill(chevron, with: second)
                case 4:
                    layer.fill(Path(CGRect(x: rect.midX - rect.width * 0.09, y: rect.minY, width: rect.width * 0.18, height: rect.height)), with: second)
                    layer.fill(Path(CGRect(x: rect.minX, y: rect.midY - rect.height * 0.13, width: rect.width, height: rect.height * 0.18)), with: second)
                case 5:
                    layer.fill(Path(CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.3)), with: second)
                default:
                    break
                }
                let glyph = CrestView.symbol(crest.symbol, in: rect.insetBy(dx: rect.width * 0.27, dy: rect.height * 0.27).offsetBy(dx: 0, dy: rect.height * 0.04))
                layer.fill(glyph, with: .color(Color(crest.accent)))
                layer.stroke(glyph, with: .color(Color.black.opacity(0.35)), lineWidth: max(0.5, side * 0.012))
            }
            context.stroke(outline, with: .color(Color(crest.accent)), lineWidth: max(1, side * 0.05))
            context.stroke(outline, with: .color(Color.black.opacity(0.35)), lineWidth: max(0.5, side * 0.012))
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }

    static func outline(_ shape: Int, in r: CGRect) -> Path {
        var p = Path()
        switch shape % Crest.shapeCount {
        case 0: // shield
            p.move(to: CGPoint(x: r.minX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addQuadCurve(to: CGPoint(x: r.midX, y: r.maxY), control: CGPoint(x: r.maxX, y: r.maxY - r.height * 0.1))
            p.addQuadCurve(to: CGPoint(x: r.minX, y: r.midY), control: CGPoint(x: r.minX, y: r.maxY - r.height * 0.1))
            p.closeSubpath()
        case 1:
            p.addEllipse(in: r)
        case 2: // diamond
            p.move(to: CGPoint(x: r.midX, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX, y: r.midY))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX, y: r.midY))
            p.closeSubpath()
        case 3: // pennant
            p.move(to: CGPoint(x: r.minX + r.width * 0.08, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - r.width * 0.08, y: r.minY))
            p.addLine(to: CGPoint(x: r.maxX - r.width * 0.08, y: r.maxY - r.height * 0.28))
            p.addLine(to: CGPoint(x: r.midX, y: r.maxY))
            p.addLine(to: CGPoint(x: r.minX + r.width * 0.08, y: r.maxY - r.height * 0.28))
            p.closeSubpath()
        case 4: // hexagon
            for k in 0..<6 {
                let a = CGFloat(k) * .pi / 3 - .pi / 2
                let pt = CGPoint(x: r.midX + cos(a) * r.width / 2, y: r.midY + sin(a) * r.height / 2)
                if k == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            p.closeSubpath()
        default:
            p.addRoundedRect(in: r.insetBy(dx: r.width * 0.04, dy: r.height * 0.04), cornerSize: CGSize(width: r.width * 0.16, height: r.width * 0.16))
        }
        return p
    }

    static func symbol(_ index: Int, in r: CGRect) -> Path {
        func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: r.minX + x * r.width, y: r.minY + y * r.height) }
        func polygon(_ points: [(CGFloat, CGFloat)]) -> Path {
            var p = Path()
            for (i, q) in points.enumerated() {
                if i == 0 { p.move(to: pt(q.0, q.1)) } else { p.addLine(to: pt(q.0, q.1)) }
            }
            p.closeSubpath()
            return p
        }
        func star(points n: Int, inner: CGFloat) -> Path {
            var list: [(CGFloat, CGFloat)] = []
            for k in 0..<(n * 2) {
                let a = CGFloat(k) * .pi / CGFloat(n) - .pi / 2
                let radius: CGFloat = k % 2 == 0 ? 0.5 : inner
                list.append((0.5 + cos(a) * radius, 0.5 + sin(a) * radius))
            }
            return polygon(list)
        }
        switch index % Crest.symbolCount {
        case 0: return Path(ellipseIn: r.insetBy(dx: r.width * 0.08, dy: r.height * 0.08))
        case 1: return star(points: 5, inner: 0.2)
        case 2: return polygon([(0, 0.85), (0, 0.25), (0.25, 0.55), (0.5, 0.1), (0.75, 0.55), (1, 0.25), (1, 0.85)])       // crown
        case 3: return polygon([(0.15, 1), (0.15, 0.3), (0, 0.3), (0, 0), (0.22, 0), (0.22, 0.15), (0.4, 0.15), (0.4, 0), (0.6, 0), (0.6, 0.15), (0.78, 0.15), (0.78, 0), (1, 0), (1, 0.3), (0.85, 0.3), (0.85, 1)]) // tower
        case 4: return polygon([(0.5, 0), (1, 1), (0.5, 0.75), (0, 1)])                                                 // arrowhead
        case 5: return polygon([(0.5, 0), (0.95, 0.55), (0.7, 0.55), (1, 0.85), (0.6, 0.85), (0.6, 1), (0.4, 1), (0.4, 0.85), (0, 0.85), (0.3, 0.55), (0.05, 0.55)]) // tree
        case 6: return star(points: 12, inner: 0.33)                                                                    // sun
        case 7: return polygon([(0, 0.35), (0.25, 0.15), (0.5, 0.35), (0.75, 0.15), (1, 0.35), (1, 0.55), (0.75, 0.35), (0.5, 0.55), (0.25, 0.35), (0, 0.55)])
                    .union(polygon([(0, 0.7), (0.25, 0.5), (0.5, 0.7), (0.75, 0.5), (1, 0.7), (1, 0.9), (0.75, 0.7), (0.5, 0.9), (0.25, 0.7), (0, 0.9)])) // waves
        case 8: return polygon([(0, 1), (0.35, 0.2), (0.55, 0.6), (0.7, 0.35), (1, 1)])                                 // mountains
        case 9: return polygon([(0.55, 0), (0.2, 0.55), (0.45, 0.55), (0.35, 1), (0.8, 0.4), (0.55, 0.4), (0.7, 0)])     // bolt
        case 10: return polygon([(0.35, 0), (0.65, 0), (0.65, 0.35), (1, 0.35), (1, 0.65), (0.65, 0.65), (0.65, 1), (0.35, 1), (0.35, 0.65), (0, 0.65), (0, 0.35), (0.35, 0.35)]) // cross
        case 11: return polygon([(0.5, 0), (1, 0.5), (0.5, 1), (0, 0.5)])                                               // lozenge
        case 12:                                                                                                         // crescent
            var p = Path()
            p.addArc(center: pt(0.5, 0.5), radius: r.width * 0.5, startAngle: .degrees(50), endAngle: .degrees(310), clockwise: false)
            p.addArc(center: pt(0.68, 0.5), radius: r.width * 0.4, startAngle: .degrees(290), endAngle: .degrees(70), clockwise: true)
            p.closeSubpath()
            return p
        case 13: return polygon([(0.5, 0), (0.8, 0.45), (0.7, 0.9), (0.5, 1), (0.3, 0.9), (0.2, 0.45)])                  // flame
        case 14: return star(points: 4, inner: 0.18)                                                                    // compass
        default: return polygon([(0, 0.2), (0.5, 0), (1, 0.2), (0.85, 0.75), (0.5, 1), (0.15, 0.75)])                    // small shield
        }
    }
}

/// A national flag from its two or three colours and a layout.
struct FlagView: View {
    let colours: [RGB]
    let layout: Int

    var body: some View {
        Canvas { context, size in
            let r = CGRect(origin: .zero, size: size)
            let c = colours.isEmpty ? [RGB(0xF7F3EA)] : colours
            func colour(_ i: Int) -> GraphicsContext.Shading { .color(Color(c[i % c.count])) }
            context.fill(Path(r), with: colour(0))
            let n = CGFloat(max(2, c.count))
            switch layout % 6 {
            case 0:
                for i in 0..<Int(n) { context.fill(Path(CGRect(x: 0, y: r.height * CGFloat(i) / n, width: r.width, height: r.height / n + 0.5)), with: colour(i)) }
            case 1:
                for i in 0..<Int(n) { context.fill(Path(CGRect(x: r.width * CGFloat(i) / n, y: 0, width: r.width / n + 0.5, height: r.height)), with: colour(i)) }
            case 2:
                context.fill(Path(CGRect(x: r.width * 0.3, y: 0, width: r.width * 0.16, height: r.height)), with: colour(1))
                context.fill(Path(CGRect(x: 0, y: r.height * 0.4, width: r.width, height: r.height * 0.2)), with: colour(1))
            case 3:
                var p = Path()
                p.move(to: CGPoint(x: 0, y: r.height))
                p.addLine(to: CGPoint(x: r.width, y: 0))
                p.addLine(to: CGPoint(x: r.width, y: r.height))
                p.closeSubpath()
                context.fill(p, with: colour(1))
                if c.count > 2 {
                    var band = Path()
                    band.move(to: CGPoint(x: 0, y: r.height))
                    band.addLine(to: CGPoint(x: r.width, y: 0))
                    context.stroke(band, with: colour(2), lineWidth: r.height * 0.16)
                }
            case 4:
                context.fill(Path(CGRect(x: 0, y: r.height / 2, width: r.width, height: r.height / 2)), with: colour(1))
                var p = Path()
                p.move(to: .zero)
                p.addLine(to: CGPoint(x: r.width * 0.42, y: r.height / 2))
                p.addLine(to: CGPoint(x: 0, y: r.height))
                p.closeSubpath()
                context.fill(p, with: colour(2))
            default:
                let d = r.height * 0.5
                context.fill(Path(ellipseIn: CGRect(x: r.midX - d / 2, y: r.midY - d / 2, width: d, height: d)), with: colour(1))
            }
        }
        .aspectRatio(1.5, contentMode: .fit)
        .clipShape(RoundedRectangle(cornerRadius: 3, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 3, style: .continuous).strokeBorder(Color.black.opacity(0.25), lineWidth: 0.5))
        .accessibilityHidden(true)
    }
}

/// A shirt in the kit's colours and pattern.
struct KitView: View {
    let kit: Kit

    var body: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            var shirt = Path()
            shirt.move(to: CGPoint(x: w * 0.3, y: h * 0.04))
            shirt.addQuadCurve(to: CGPoint(x: w * 0.7, y: h * 0.04), control: CGPoint(x: w * 0.5, y: h * 0.2))
            shirt.addLine(to: CGPoint(x: w, y: h * 0.22))
            shirt.addLine(to: CGPoint(x: w * 0.88, y: h * 0.46))
            shirt.addLine(to: CGPoint(x: w * 0.76, y: h * 0.38))
            shirt.addLine(to: CGPoint(x: w * 0.76, y: h * 0.96))
            shirt.addLine(to: CGPoint(x: w * 0.24, y: h * 0.96))
            shirt.addLine(to: CGPoint(x: w * 0.24, y: h * 0.38))
            shirt.addLine(to: CGPoint(x: w * 0.12, y: h * 0.46))
            shirt.addLine(to: CGPoint(x: 0, y: h * 0.22))
            shirt.closeSubpath()
            context.fill(shirt, with: .color(Color(kit.primary)))
            context.drawLayer { layer in
                layer.clip(to: shirt)
                let second = GraphicsContext.Shading.color(Color(kit.secondary))
                switch kit.pattern {
                case .plain:
                    layer.fill(Path(CGRect(x: 0, y: h * 0.9, width: w, height: h * 0.1)), with: second)
                case .stripes:
                    for i in stride(from: 0, to: 7, by: 2) { layer.fill(Path(CGRect(x: w * (0.1 + CGFloat(i) * 0.115), y: 0, width: w * 0.115, height: h)), with: second) }
                case .hoops:
                    for i in stride(from: 1, to: 7, by: 2) { layer.fill(Path(CGRect(x: 0, y: h * CGFloat(i) * 0.14, width: w, height: h * 0.14)), with: second) }
                case .quarters:
                    layer.fill(Path(CGRect(x: 0, y: 0, width: w / 2, height: h / 2)), with: second)
                    layer.fill(Path(CGRect(x: w / 2, y: h / 2, width: w / 2, height: h / 2)), with: second)
                case .sash:
                    var sash = Path()
                    sash.move(to: CGPoint(x: w * 0.2, y: 0))
                    sash.addLine(to: CGPoint(x: w * 0.42, y: 0))
                    sash.addLine(to: CGPoint(x: w * 0.85, y: h))
                    sash.addLine(to: CGPoint(x: w * 0.63, y: h))
                    sash.closeSubpath()
                    layer.fill(sash, with: second)
                }
            }
            context.stroke(shirt, with: .color(Color.black.opacity(0.35)), lineWidth: 1)
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityHidden(true)
    }
}
