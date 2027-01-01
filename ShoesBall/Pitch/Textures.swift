import CoreGraphics
import SpriteKit

/// Every texture in the game is drawn here by code. There are no image files in the project.
enum Textures {
    /// Draws into a bitmap whose origin is the bottom-left corner, in pixels.
    static func image(width: Int, height: Int, opaque: Bool = false, draw: (CGContext) -> Void) -> CGImage? {
        let info = opaque ? CGImageAlphaInfo.noneSkipLast.rawValue : CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(data: nil, width: max(1, width), height: max(1, height), bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info) else { return nil }
        ctx.interpolationQuality = .high
        draw(ctx)
        return ctx.makeImage()
    }

    static func texture(width: Int, height: Int, opaque: Bool = false, draw: (CGContext) -> Void) -> SKTexture {
        guard let image = image(width: width, height: height, opaque: opaque, draw: draw) else { return SKTexture() }
        let texture = SKTexture(cgImage: image)
        texture.filteringMode = .linear
        return texture
    }

    static func rgb(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }

    static func rgb(_ c: RGB, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(srgbRed: CGFloat(c.r) / 255, green: CGFloat(c.g) / 255, blue: CGFloat(c.b) / 255, alpha: alpha)
    }

    // MARK: - Shared shapes

    /// White disc; tinted by the sprite that uses it.
    static let disc: SKTexture = texture(width: 64, height: 64) { ctx in
        ctx.setFillColor(rgb(0xFFFFFF))
        ctx.fillEllipse(in: CGRect(x: 1, y: 1, width: 62, height: 62))
    }

    /// White capsule standing upright; tinted and stretched into limbs.
    static let capsule: SKTexture = texture(width: 32, height: 96) { ctx in
        ctx.setFillColor(rgb(0xFFFFFF))
        ctx.addPath(CGPath(roundedRect: CGRect(x: 1, y: 1, width: 30, height: 94), cornerWidth: 15, cornerHeight: 15, transform: nil))
        ctx.fillPath()
    }

    static let softShadow: SKTexture = texture(width: 96, height: 96) { ctx in
        let colours = [rgb(0x000000, 0.5), rgb(0x000000, 0)] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours, locations: [0.2, 1]) else { return }
        ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: 48, y: 48), startRadius: 0, endCenter: CGPoint(x: 48, y: 48), endRadius: 48, options: [])
    }

    static let glow: SKTexture = texture(width: 128, height: 128) { ctx in
        let colours = [rgb(0xFFFFFF, 0.9), rgb(0xFFFFFF, 0)] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours, locations: [0, 1]) else { return }
        ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: 64, y: 64), startRadius: 0, endCenter: CGPoint(x: 64, y: 64), endRadius: 64, options: [])
    }

    /// Darkens the corners of the view, so the eye stays on the play.
    static let vignette: SKTexture = texture(width: 256, height: 256) { ctx in
        let colours = [rgb(0x000000, 0), rgb(0x000000, 0), rgb(0x000000, 0.42)] as CFArray
        if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours, locations: [0, 0.55, 1]) {
            ctx.drawRadialGradient(gradient, startCenter: CGPoint(x: 128, y: 128), startRadius: 0,
                                   endCenter: CGPoint(x: 128, y: 128), endRadius: 182, options: [.drawsAfterEndLocation])
        }
    }

    static let ring: SKTexture = texture(width: 128, height: 128) { ctx in
        ctx.setStrokeColor(rgb(0xFFFFFF))
        ctx.setLineWidth(12)
        ctx.strokeEllipse(in: CGRect(x: 8, y: 8, width: 112, height: 112))
    }

    static let triangle: SKTexture = texture(width: 64, height: 64) { ctx in
        ctx.setFillColor(rgb(0xFFFFFF))
        ctx.move(to: CGPoint(x: 6, y: 58))
        ctx.addLine(to: CGPoint(x: 58, y: 58))
        ctx.addLine(to: CGPoint(x: 32, y: 8))
        ctx.closePath()
        ctx.fillPath()
        ctx.setStrokeColor(rgb(0x0A0A0F, 0.8))
        ctx.setLineWidth(4)
        ctx.move(to: CGPoint(x: 6, y: 58))
        ctx.addLine(to: CGPoint(x: 58, y: 58))
        ctx.addLine(to: CGPoint(x: 32, y: 8))
        ctx.closePath()
        ctx.strokePath()
    }

    static let diamond: SKTexture = texture(width: 64, height: 64) { ctx in
        ctx.setFillColor(rgb(0xFFFFFF))
        ctx.move(to: CGPoint(x: 32, y: 4))
        ctx.addLine(to: CGPoint(x: 60, y: 32))
        ctx.addLine(to: CGPoint(x: 32, y: 60))
        ctx.addLine(to: CGPoint(x: 4, y: 32))
        ctx.closePath()
        ctx.fillPath()
    }

    static let square: SKTexture = texture(width: 32, height: 32) { ctx in
        ctx.setFillColor(rgb(0xFFFFFF))
        ctx.fill(CGRect(x: 0, y: 0, width: 32, height: 32))
    }

    static let streak: SKTexture = texture(width: 8, height: 48) { ctx in
        let colours = [rgb(0xFFFFFF, 0), rgb(0xFFFFFF, 0.9)] as CFArray
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colours, locations: [0, 1]) else { return }
        ctx.drawLinearGradient(gradient, start: CGPoint(x: 4, y: 48), end: CGPoint(x: 4, y: 0), options: [])
    }

    // MARK: - Ball

    static func ball(highContrast: Bool) -> SKTexture {
        texture(width: 96, height: 96) { ctx in
            let r: CGFloat = 46
            let c = CGPoint(x: 48, y: 48)
            ctx.addEllipse(in: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
            ctx.clip()
            let base: [CGColor] = highContrast ? [rgb(0xFFFF66), rgb(0xFFE100), rgb(0xD9B800)] : [rgb(0xFFFFFF), rgb(0xECE6D8), rgb(0xB9B09B)]
            if let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: base as CFArray, locations: [0, 0.6, 1]) {
                ctx.drawRadialGradient(shade, startCenter: CGPoint(x: c.x - 14, y: c.y + 16), startRadius: 0, endCenter: c, endRadius: r * 1.25, options: [])
            }
            ctx.setFillColor(rgb(0x0A0A0F))
            func pentagon(_ centre: CGPoint, _ radius: CGFloat, _ rotation: CGFloat) {
                for k in 0..<5 {
                    let a = rotation + CGFloat(k) * 2 * .pi / 5
                    let p = CGPoint(x: centre.x + cos(a) * radius, y: centre.y + sin(a) * radius)
                    if k == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
                }
                ctx.closePath()
                ctx.fillPath()
            }
            pentagon(c, r * 0.36, .pi / 2)
            for k in 0..<5 {
                let a = .pi / 2 + CGFloat(k) * 2 * .pi / 5 + .pi / 5
                pentagon(CGPoint(x: c.x + cos(a) * r * 0.95, y: c.y + sin(a) * r * 0.95), r * 0.32, a + .pi)
            }
        }
    }

    // MARK: - Shirts

    private static var shirtCache: [Kit: SKTexture] = [:]

    /// The front of a shirt in the kit's pattern, with rounded shoulders.
    static func shirt(_ kit: Kit) -> SKTexture {
        if let cached = shirtCache[kit] { return cached }
        let made = texture(width: 48, height: 60) { ctx in
            let body = CGPath(roundedRect: CGRect(x: 1, y: 1, width: 46, height: 58), cornerWidth: 12, cornerHeight: 12, transform: nil)
            ctx.addPath(body)
            ctx.clip()
            ctx.setFillColor(rgb(kit.primary))
            ctx.fill(CGRect(x: 0, y: 0, width: 48, height: 60))
            ctx.setFillColor(rgb(kit.secondary))
            switch kit.pattern {
            case .plain:
                ctx.fill(CGRect(x: 0, y: 52, width: 48, height: 8))
            case .stripes:
                for x in stride(from: 6, to: 48, by: 16) { ctx.fill(CGRect(x: x, y: 0, width: 8, height: 60)) }
            case .hoops:
                for y in stride(from: 6, to: 60, by: 18) { ctx.fill(CGRect(x: 0, y: y, width: 48, height: 9)) }
            case .quarters:
                ctx.fill(CGRect(x: 0, y: 30, width: 24, height: 30))
                ctx.fill(CGRect(x: 24, y: 0, width: 24, height: 30))
            case .sash:
                ctx.move(to: CGPoint(x: 0, y: 60))
                ctx.addLine(to: CGPoint(x: 14, y: 60))
                ctx.addLine(to: CGPoint(x: 48, y: 8))
                ctx.addLine(to: CGPoint(x: 48, y: 0))
                ctx.addLine(to: CGPoint(x: 36, y: 0))
                ctx.addLine(to: CGPoint(x: 0, y: 46))
                ctx.closePath()
                ctx.fillPath()
            }
            // A soft shade down one side gives the torso some volume.
            if let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [rgb(0x000000, 0), rgb(0x000000, 0.22)] as CFArray, locations: [0.45, 1]) {
                ctx.drawLinearGradient(shade, start: CGPoint(x: 0, y: 30), end: CGPoint(x: 48, y: 30), options: [])
            }
        }
        shirtCache[kit] = made
        return made
    }

    // MARK: - Hair

    /// Hair drawn to sit on a head disc of the same frame. Style 0 is a shaved head.
    static let hair: [SKTexture?] = (0..<6).map { style in
        guard style > 0 else { return nil }
        return texture(width: 64, height: 80) { ctx in
            ctx.setFillColor(rgb(0xFFFFFF))
            switch style {
            case 1: // short
                ctx.addArc(center: CGPoint(x: 32, y: 34), radius: 30, startAngle: 0.1, endAngle: .pi - 0.1, clockwise: false)
                ctx.closePath()
                ctx.fillPath()
            case 2: // swept back, longer at the neck
                ctx.addArc(center: CGPoint(x: 32, y: 34), radius: 31, startAngle: -0.5, endAngle: .pi - 0.2, clockwise: false)
                ctx.addLine(to: CGPoint(x: 8, y: 30))
                ctx.addLine(to: CGPoint(x: 44, y: 40))
                ctx.closePath()
                ctx.fillPath()
                ctx.fill(CGRect(x: 46, y: 8, width: 14, height: 30))
            case 3: // crest down the middle
                ctx.addPath(CGPath(roundedRect: CGRect(x: 14, y: 44, width: 40, height: 32), cornerWidth: 12, cornerHeight: 12, transform: nil))
                ctx.fillPath()
            case 4: // big and round
                ctx.fillEllipse(in: CGRect(x: -2, y: 22, width: 68, height: 58))
            default: // tied up
                ctx.addArc(center: CGPoint(x: 32, y: 34), radius: 30, startAngle: 0.1, endAngle: .pi - 0.1, clockwise: false)
                ctx.closePath()
                ctx.fillPath()
                ctx.fillEllipse(in: CGRect(x: 40, y: 54, width: 22, height: 22))
            }
        }
    }

    static let skinTones: [UInt32] = [0xF6D7BD, 0xEBC29C, 0xD7A77B, 0xB98256, 0x8D5A3A, 0x5E3A25]
    static let hairColours: [UInt32] = [0x1A1410, 0x3B2A1E, 0x6B4A2B, 0xB98A4A, 0xD8C27A, 0x9AA0A8]
}
