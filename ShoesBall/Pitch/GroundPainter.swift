import CoreGraphics
import SpriteKit

/// Paints the pitch and the stadium around it, seen from straight above. The scene squashes it into the camera's view.
enum GroundPainter {
    /// Metres of surroundings drawn beyond each line.
    static let margin = 30.0
    static let pixelsPerMetre = 11.0

    static var worldWidth: Double { Pitch.length + margin * 2 }
    static var worldHeight: Double { Pitch.width + margin * 2 }

    struct Look: Hashable {
        var home: Kit
        var away: Kit
        var stadium: Stadium
        var weather: Weather
        var time: TimeOfDay
        var seed: UInt64
    }

    static func paint(_ look: Look) -> CGImage? {
        let ppm = pixelsPerMetre
        let width = Int(worldWidth * ppm), height = Int(worldHeight * ppm)
        return Textures.image(width: width, height: height, opaque: true) { ctx in
            // Work in metres with the centre spot at the origin.
            ctx.translateBy(x: CGFloat(width) / 2, y: CGFloat(height) / 2)
            ctx.scaleBy(x: CGFloat(ppm), y: CGFloat(ppm))
            let hl = Pitch.halfLength, hw = Pitch.halfWidth
            var rng = SeededRandom(seed: look.seed ^ 0x51AD)
            let night = look.time == .night
            let snow = look.weather == .snow

            // Outside the ground.
            ctx.setFillColor(Textures.rgb(night ? 0x06060A : 0x1B1D24))
            ctx.fill(CGRect(x: -worldWidth / 2, y: -worldHeight / 2, width: worldWidth, height: worldHeight))

            stands(ctx, look: look, rng: &rng)

            // Apron between the stands and the grass.
            ctx.setFillColor(Textures.rgb(night ? 0x2A2C33 : 0x4A4D57))
            ctx.fill(CGRect(x: -hl - 7, y: -hw - 7, width: (hl + 7) * 2, height: (hw + 7) * 2))

            // Grass, with the run-off a shade darker than the playing surface.
            let grassA: UInt32 = snow ? 0xCFDCD2 : 0x2C9A47
            let grassB: UInt32 = snow ? 0xBFD0C4 : 0x26883E
            ctx.setFillColor(Textures.rgb(snow ? 0xB4C6BA : 0x1F7435))
            ctx.fill(CGRect(x: -hl - 4, y: -hw - 4, width: (hl + 4) * 2, height: (hw + 4) * 2))
            let bands = 20
            let band = Pitch.length / Double(bands)
            for i in 0..<bands {
                ctx.setFillColor(Textures.rgb(i % 2 == 0 ? grassA : grassB))
                ctx.fill(CGRect(x: -hl + Double(i) * band, y: -hw, width: band + 0.02, height: Pitch.width))
            }
            if !snow {
                // Mown across as well as along, so the surface reads as a chequerboard of light and dark.
                let rows = 12
                let row = Pitch.width / Double(rows)
                for j in 0..<rows where j % 2 == 0 {
                    ctx.setFillColor(Textures.rgb(0x0B3D1C, 0.1))
                    ctx.fill(CGRect(x: -hl, y: -hw + Double(j) * row, width: Pitch.length, height: row))
                }
                // Grain: thousands of short blades, lighter and darker, so the grass is never a flat colour.
                ctx.setLineWidth(0.07)
                for index in 0..<9000 {
                    let x = rng.double(-hl - 4, hl + 4), y = rng.double(-hw - 4, hw + 4)
                    ctx.setStrokeColor(index % 2 == 0 ? Textures.rgb(0xCFF5B0, 0.1) : Textures.rgb(0x0A2E14, 0.12))
                    ctx.move(to: CGPoint(x: x, y: y))
                    ctx.addLine(to: CGPoint(x: x + rng.double(-0.12, 0.12), y: y + rng.double(0.25, 0.6)))
                    ctx.strokePath()
                }
                // Sun or floodlight falling across the pitch: brighter towards the far touchline.
                if let sweep = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                          colors: [Textures.rgb(0x000000, 0.1), Textures.rgb(0xFFFFFF, 0), Textures.rgb(0xF6FFD8, 0.09)] as CFArray,
                                          locations: [0, 0.5, 1]) {
                    ctx.saveGState()
                    ctx.clip(to: CGRect(x: -hl - 4, y: -hw - 4, width: (hl + 4) * 2, height: (hw + 4) * 2))
                    ctx.drawLinearGradient(sweep, start: CGPoint(x: 0, y: -hw - 4), end: CGPoint(x: 0, y: hw + 4), options: [])
                    ctx.restoreGState()
                }
            }
            // Wear in the goalmouths and the centre circle.
            for (x, y, r) in [(-hl + 4, 0.0, 7.0), (hl - 4, 0.0, 7.0), (0.0, 0.0, 6.0)] {
                if let worn = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [Textures.rgb(snow ? 0x7A8F7E : 0x6B7A3A, 0.3), Textures.rgb(0x6B7A3A, 0)] as CFArray, locations: [0, 1]) {
                    ctx.drawRadialGradient(worn, startCenter: CGPoint(x: x, y: y), startRadius: 0, endCenter: CGPoint(x: x, y: y), endRadius: r, options: [])
                }
            }
            if snow {
                // Grass showing through where the ground staff have swept and the players have run.
                ctx.setLineWidth(0.09)
                for index in 0..<5200 {
                    let x = rng.double(-hl - 4, hl + 4), y = rng.double(-hw - 4, hw + 4)
                    ctx.setStrokeColor(index % 3 == 0 ? Textures.rgb(0x4E8F5C, 0.2) : Textures.rgb(0xFFFFFF, 0.28))
                    ctx.move(to: CGPoint(x: x, y: y))
                    ctx.addLine(to: CGPoint(x: x + rng.double(-0.3, 0.3), y: y + rng.double(0.2, 0.7)))
                    ctx.strokePath()
                }
                // Drifts: soft, and thicker towards the edges where nobody treads.
                for _ in 0..<150 {
                    let x = rng.double(-hl - 4, hl + 4), y = rng.double(-hw - 4, hw + 4), r = rng.double(2.5, 7)
                    let edge = max(abs(x) / hl, abs(y) / hw)
                    guard let drift = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                                 colors: [Textures.rgb(0xFFFFFF, 0.16 + 0.22 * edge * edge), Textures.rgb(0xFFFFFF, 0)] as CFArray,
                                                 locations: [0, 1]) else { continue }
                    ctx.saveGState()
                    ctx.translateBy(x: x, y: y)
                    ctx.scaleBy(x: 1, y: 0.6)
                    ctx.drawRadialGradient(drift, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: r, options: [])
                    ctx.restoreGState()
                }
            }

            lines(ctx, colour: snow ? Textures.rgb(0xF07A00) : Textures.rgb(0xFFFFFF, 0.93))
            boards(ctx, look: look, rng: &rng)

            // Dugouts and technical areas on the far side.
            for side in [-1.0, 1.0] {
                ctx.setFillColor(Textures.rgb(0x15161C))
                ctx.fill(CGRect(x: side * 12 - 5, y: hw + 4.6, width: 10, height: 2.2))
                ctx.setFillColor(Textures.rgb(side < 0 ? look.home.primary : look.away.primary, 0.9))
                ctx.fill(CGRect(x: side * 12 - 5, y: hw + 4.6, width: 10, height: 0.5))
                ctx.setStrokeColor(Textures.rgb(0xFFFFFF, 0.6))
                ctx.setLineWidth(0.1)
                ctx.setLineDash(phase: 0, lengths: [0.6, 0.5])
                ctx.stroke(CGRect(x: side * 12 - 6, y: hw + 1, width: 12, height: 3.4))
                ctx.setLineDash(phase: 0, lengths: [])
            }

            // Light: the pitch is brightest in the middle; evening and night pull the surroundings down.
            if let vignette = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                         colors: [Textures.rgb(0x000000, 0), Textures.rgb(0x000000, night ? 0.5 : 0.22)] as CFArray, locations: [0.45, 1]) {
                ctx.drawRadialGradient(vignette, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: worldWidth * 0.62, options: [.drawsAfterEndLocation])
            }
            if look.time == .sunset {
                ctx.setFillColor(Textures.rgb(0xFF8A2A, 0.14))
                ctx.fill(CGRect(x: -worldWidth / 2, y: -worldHeight / 2, width: worldWidth, height: worldHeight))
                // The sun is low behind one goal: gold at that end, the other already going to dusk.
                if let low = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(),
                                        colors: [Textures.rgb(0xFFC860, 0.3), Textures.rgb(0xFF9A3C, 0.06), Textures.rgb(0x2A1B4D, 0.3)] as CFArray,
                                        locations: [0, 0.5, 1]) {
                    ctx.drawLinearGradient(low, start: CGPoint(x: -worldWidth / 2, y: 0), end: CGPoint(x: worldWidth / 2, y: 0), options: [])
                }
            }
        }
    }

    private static func lines(_ ctx: CGContext, colour: CGColor) {
        let hl = Pitch.halfLength, hw = Pitch.halfWidth
        ctx.setStrokeColor(colour)
        ctx.setFillColor(colour)
        ctx.setLineWidth(0.2)
        ctx.stroke(CGRect(x: -hl, y: -hw, width: Pitch.length, height: Pitch.width))
        ctx.move(to: CGPoint(x: 0, y: -hw))
        ctx.addLine(to: CGPoint(x: 0, y: hw))
        ctx.strokePath()
        let r = Pitch.centreCircleRadius
        ctx.strokeEllipse(in: CGRect(x: -r, y: -r, width: r * 2, height: r * 2))
        ctx.fillEllipse(in: CGRect(x: -0.3, y: -0.3, width: 0.6, height: 0.6))
        for side in [-1.0, 1.0] {
            let x0 = side * hl
            let pd = Pitch.penaltyAreaDepth, pw = Pitch.penaltyAreaHalfWidth
            ctx.stroke(CGRect(x: min(x0, x0 - side * pd), y: -pw, width: pd, height: pw * 2))
            let gd = Pitch.goalAreaDepth, gw = Pitch.goalAreaHalfWidth
            ctx.stroke(CGRect(x: min(x0, x0 - side * gd), y: -gw, width: gd, height: gw * 2))
            let spot = x0 - side * Pitch.penaltySpotDistance
            ctx.fillEllipse(in: CGRect(x: spot - 0.25, y: -0.25, width: 0.5, height: 0.5))
            // The arc outside the area.
            let reach = acos((pd - Pitch.penaltySpotDistance) / r)
            if side < 0 {
                ctx.addArc(center: CGPoint(x: spot, y: 0), radius: r, startAngle: -reach, endAngle: reach, clockwise: false)
            } else {
                ctx.addArc(center: CGPoint(x: spot, y: 0), radius: r, startAngle: .pi - reach, endAngle: .pi + reach, clockwise: false)
            }
            ctx.strokePath()
            for corner in [-1.0, 1.0] {
                let c = CGPoint(x: x0, y: corner * hw)
                let start: CGFloat = side < 0 ? (corner < 0 ? 0 : -.pi / 2) : (corner < 0 ? .pi / 2 : .pi)
                ctx.addArc(center: c, radius: Pitch.cornerArcRadius, startAngle: start, endAngle: start + .pi / 2, clockwise: false)
                ctx.strokePath()
            }
        }
    }

    /// Hoardings behind both goals and along the far touchline. The words on them belong to the game's own world.
    private static func boards(_ ctx: CGContext, look: Look, rng: inout SeededRandom) {
        let hl = Pitch.halfLength, hw = Pitch.halfWidth
        let palette: [UInt32] = [0xF99C00, 0xFCBB00, 0xDD7400, 0xF7F3EA, 0x12121F, 0x1D4ED8, 0x0F766E, 0xB91C1C]
        func strip(from: Double, to: Double, fixed: Double, alongX: Bool) {
            var at = from
            while at < to - 0.5 {
                let length = min(to - at, rng.double(6, 10))
                ctx.setFillColor(Textures.rgb(palette[rng.int(0...palette.count - 1)]))
                let rect = alongX ? CGRect(x: at, y: fixed, width: length - 0.3, height: 0.9) : CGRect(x: fixed, y: at, width: 0.9, height: length - 0.3)
                ctx.fill(rect)
                ctx.setFillColor(Textures.rgb(0x0A0A0F, 0.35))
                let inner = alongX ? CGRect(x: at + 0.8, y: fixed + 0.3, width: length - 1.9, height: 0.3)
                                   : CGRect(x: fixed + 0.3, y: at + 0.8, width: 0.3, height: length - 1.9)
                ctx.fill(inner)
                at += length
            }
        }
        strip(from: -hl - 4, to: hl + 4, fixed: hw + 5.2 + 2.2, alongX: true)
        strip(from: -hw - 3, to: hw + 3, fixed: -hl - 5.4, alongX: false)
        strip(from: -hw - 3, to: hw + 3, fixed: hl + 4.5, alongX: false)
    }

    private static func stands(_ ctx: CGContext, look: Look, rng: inout SeededRandom) {
        let hl = Pitch.halfLength, hw = Pitch.halfWidth
        let night = look.time == .night
        let inner = 7.5
        // Bigger grounds have deeper stands.
        let depth = clamp(8 + Double(look.stadium.capacity) / 4500, 9, margin - inner - 1.5)
        let fill = clamp(0.45 + Double(look.stadium.atmosphere) * 0.1, 0.5, 0.97)
        let outer = CGRect(x: -hl - inner - depth, y: -hw - inner - depth, width: (hl + inner + depth) * 2, height: (hw + inner + depth) * 2)
        ctx.setFillColor(Textures.rgb(night ? 0x14151B : 0x2B2D36))
        ctx.addPath(CGPath(roundedRect: outer, cornerWidth: 10, cornerHeight: 10, transform: nil))
        ctx.fillPath()

        let home = look.home.primary
        let coats: [UInt32] = [0x20242C, 0x3A3F4B, 0xE8E2D4, 0x7A1F1F, 0x1F3A6B, 0x4B5563, 0x8B6B3D]
        let rows = Int(depth / 0.95)
        for row in 0..<rows {
            let d = inner + 0.7 + Double(row) * 0.95
            // Each row is a ring around the pitch; seats are dots along it.
            let x0 = -hl - d, x1 = hl + d, y0 = -hw - d, y1 = hw + d
            ctx.setStrokeColor(Textures.rgb(night ? 0x1C1E26 : 0x383B46))
            ctx.setLineWidth(0.12)
            ctx.addPath(CGPath(roundedRect: CGRect(x: x0, y: y0, width: x1 - x0, height: y1 - y0), cornerWidth: min(9, d - 2), cornerHeight: min(9, d - 2), transform: nil))
            ctx.strokePath()
            func seat(_ x: Double, _ y: Double, awayEnd: Bool) {
                guard rng.chance(fill) else { return }
                let colour: CGColor
                let roll = rng.unit()
                if awayEnd, roll < 0.7 {
                    colour = Textures.rgb(look.away.primary, night ? 0.8 : 1)
                } else if !awayEnd, roll < 0.52 {
                    colour = Textures.rgb(home, night ? 0.8 : 1)
                } else if roll < 0.62 {
                    colour = Textures.rgb(Textures.skinTones[rng.int(0...5)], night ? 0.7 : 0.95)
                } else {
                    colour = Textures.rgb(coats[rng.int(0...coats.count - 1)], night ? 0.85 : 1)
                }
                ctx.setFillColor(colour)
                ctx.fillEllipse(in: CGRect(x: x - 0.3, y: y - 0.3, width: 0.6, height: 0.6))
            }
            var x = x0 + 6
            while x < x1 - 6 {
                // Aisles every so often.
                if Int((x + 200) / 0.62) % 22 != 0 {
                    seat(x, y1, awayEnd: false)
                    seat(x, y0, awayEnd: false)
                }
                x += 0.62
            }
            var y = y0 + 6
            while y < y1 - 6 {
                if Int((y + 200) / 0.62) % 22 != 0 {
                    seat(x0, y, awayEnd: false)
                    // The visiting support sits in one corner of the right-hand end.
                    seat(x1, y, awayEnd: y > 6)
                }
                y += 0.62
            }
        }
        // Roof edge.
        ctx.setStrokeColor(Textures.rgb(night ? 0x0A0A0F : 0x15161C))
        ctx.setLineWidth(1.6)
        ctx.addPath(CGPath(roundedRect: outer.insetBy(dx: 0.8, dy: 0.8), cornerWidth: 10, cornerHeight: 10, transform: nil))
        ctx.strokePath()
    }
}
