// Draws the ShoesBall app icon: a boot, seen from the side, touching a ball over the orange-to-amber gradient.
// Run from the repository root:  swift Icon/make_icon.swift
// Writes the iOS and macOS icon files into the asset catalogue and docs/icon.png.
import AppKit
import CoreGraphics
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let iconSet = root.appendingPathComponent("ShoesBall/Resources/Assets.xcassets/AppIcon.appiconset")
let docs = root.appendingPathComponent("docs")

func colour(_ hex: UInt32, _ alpha: CGFloat = 1) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
            blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
}

/// Draws the artwork into a square of side `s` whose origin is the bottom-left corner.
func drawArtwork(_ ctx: CGContext, side s: CGFloat) {
    let space = CGColorSpaceCreateDeviceRGB()

    // Background: burnt orange at the bottom-left rising to amber at the top-right.
    let gradient = CGGradient(colorsSpace: space, colors: [colour(0xDD7400), colour(0xF99C00), colour(0xFCBB00)] as CFArray,
                              locations: [0, 0.55, 1])!
    ctx.drawLinearGradient(gradient, start: CGPoint(x: 0, y: 0), end: CGPoint(x: s, y: s), options: [])

    // A floodlight glow behind the boot.
    let glow = CGGradient(colorsSpace: space, colors: [colour(0xFFF3C4, 0.55), colour(0xFFF3C4, 0)] as CFArray, locations: [0, 1])!
    ctx.drawRadialGradient(glow, startCenter: CGPoint(x: s * 0.42, y: s * 0.6), startRadius: 0,
                           endCenter: CGPoint(x: s * 0.42, y: s * 0.6), endRadius: s * 0.6, options: [])

    // Pitch: a dark band with mown stripes along the bottom.
    ctx.saveGState()
    ctx.clip(to: CGRect(x: 0, y: 0, width: s, height: s * 0.17))
    ctx.setFillColor(colour(0x0A0A0F))
    ctx.fill(CGRect(x: 0, y: 0, width: s, height: s * 0.2))
    ctx.setFillColor(colour(0x1D7A34))
    ctx.fill(CGRect(x: 0, y: 0, width: s, height: s * 0.165))
    ctx.setFillColor(colour(0x23913E))
    var x: CGFloat = -s * 0.1
    while x < s {
        ctx.move(to: CGPoint(x: x, y: 0))
        ctx.addLine(to: CGPoint(x: x + s * 0.09, y: 0))
        ctx.addLine(to: CGPoint(x: x + s * 0.13, y: s * 0.165))
        ctx.addLine(to: CGPoint(x: x + s * 0.04, y: s * 0.165))
        ctx.closePath()
        ctx.fillPath()
        x += s * 0.18
    }
    ctx.setFillColor(colour(0xF7F3EA, 0.9))
    ctx.fill(CGRect(x: 0, y: s * 0.158, width: s, height: s * 0.012))
    ctx.restoreGState()

    // Ball, bottom right, resting on the grass.
    let ballRadius = s * 0.165
    let ballCentre = CGPoint(x: s * 0.745, y: s * 0.165 + ballRadius * 0.98)
    ctx.setFillColor(colour(0x0A0A0F, 0.28))
    ctx.fillEllipse(in: CGRect(x: ballCentre.x - ballRadius * 1.05, y: s * 0.135, width: ballRadius * 2.1, height: s * 0.05))
    ctx.saveGState()
    ctx.addEllipse(in: CGRect(x: ballCentre.x - ballRadius, y: ballCentre.y - ballRadius, width: ballRadius * 2, height: ballRadius * 2))
    ctx.clip()
    let ballShade = CGGradient(colorsSpace: space, colors: [colour(0xFFFFFF), colour(0xE9E2D2), colour(0xB9B09B)] as CFArray,
                               locations: [0, 0.6, 1])!
    ctx.drawRadialGradient(ballShade, startCenter: CGPoint(x: ballCentre.x - ballRadius * 0.35, y: ballCentre.y + ballRadius * 0.4),
                           startRadius: 0, endCenter: ballCentre, endRadius: ballRadius * 1.25, options: [])
    // Panels: one in the middle and five around it, cut off by the edge.
    ctx.setFillColor(colour(0x0A0A0F))
    func pentagon(centre: CGPoint, radius: CGFloat, rotation: CGFloat) {
        for k in 0..<5 {
            let a = rotation + CGFloat(k) * 2 * .pi / 5
            let p = CGPoint(x: centre.x + cos(a) * radius, y: centre.y + sin(a) * radius)
            if k == 0 { ctx.move(to: p) } else { ctx.addLine(to: p) }
        }
        ctx.closePath()
        ctx.fillPath()
    }
    pentagon(centre: CGPoint(x: ballCentre.x + ballRadius * 0.08, y: ballCentre.y + ballRadius * 0.05), radius: ballRadius * 0.34, rotation: .pi / 2 + 0.2)
    for k in 0..<5 {
        let a = .pi / 2 + 0.2 + CGFloat(k) * 2 * .pi / 5 + .pi / 5
        let c = CGPoint(x: ballCentre.x + ballRadius * 0.08 + cos(a) * ballRadius * 0.95, y: ballCentre.y + ballRadius * 0.05 + sin(a) * ballRadius * 0.95)
        pentagon(centre: c, radius: ballRadius * 0.3, rotation: a + .pi)
    }
    ctx.setStrokeColor(colour(0x0A0A0F, 0.55))
    ctx.setLineWidth(s * 0.006)
    for k in 0..<5 {
        let a = .pi / 2 + 0.2 + CGFloat(k) * 2 * .pi / 5
        let from = CGPoint(x: ballCentre.x + ballRadius * 0.08 + cos(a) * ballRadius * 0.34, y: ballCentre.y + ballRadius * 0.05 + sin(a) * ballRadius * 0.34)
        let to = CGPoint(x: ballCentre.x + ballRadius * 0.08 + cos(a) * ballRadius * 0.78, y: ballCentre.y + ballRadius * 0.05 + sin(a) * ballRadius * 0.78)
        ctx.move(to: from)
        ctx.addLine(to: to)
        ctx.strokePath()
    }
    ctx.restoreGState()

    // Boot: side view, toe to the right, just meeting the ball.
    func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: s * x, y: s * y) }
    ctx.saveGState()
    ctx.translateBy(x: s * 0.36, y: s * 0.4)
    ctx.rotate(by: -0.2)
    ctx.translateBy(x: -s * 0.36, y: -s * 0.4)

    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.012), blur: s * 0.035, color: colour(0x0A0A0F, 0.45))
    let boot = CGMutablePath()
    boot.move(to: p(0.13, 0.33))                                                   // heel, at the sole
    boot.addCurve(to: p(0.1, 0.52), control1: p(0.085, 0.38), control2: p(0.08, 0.46))      // back of the heel
    boot.addCurve(to: p(0.17, 0.71), control1: p(0.11, 0.6), control2: p(0.12, 0.69))       // up the ankle
    boot.addCurve(to: p(0.33, 0.69), control1: p(0.22, 0.735), control2: p(0.29, 0.73))     // collar
    boot.addCurve(to: p(0.45, 0.53), control1: p(0.36, 0.64), control2: p(0.4, 0.57))       // down the tongue
    boot.addCurve(to: p(0.61, 0.44), control1: p(0.51, 0.5), control2: p(0.57, 0.48))       // instep
    boot.addCurve(to: p(0.635, 0.335), control1: p(0.66, 0.41), control2: p(0.665, 0.36))   // toe
    boot.addCurve(to: p(0.13, 0.33), control1: p(0.5, 0.31), control2: p(0.28, 0.31))       // sole
    boot.closeSubpath()
    ctx.addPath(boot)
    ctx.setFillColor(colour(0x0A0A0F))
    ctx.fillPath()
    ctx.setShadow(offset: .zero, blur: 0, color: nil)

    // Sheen on the upper.
    ctx.saveGState()
    ctx.addPath(boot)
    ctx.clip()
    let sheen = CGGradient(colorsSpace: space, colors: [colour(0x3A3A52, 0.9), colour(0x12121F, 0)] as CFArray, locations: [0, 1])!
    ctx.drawLinearGradient(sheen, start: p(0.2, 0.74), end: p(0.42, 0.4), options: [])
    // The amber flash along the side.
    let stripe = CGMutablePath()
    stripe.move(to: p(0.14, 0.42))
    stripe.addCurve(to: p(0.6, 0.385), control1: p(0.3, 0.47), control2: p(0.46, 0.44))
    stripe.addLine(to: p(0.62, 0.35))
    stripe.addCurve(to: p(0.135, 0.365), control1: p(0.46, 0.39), control2: p(0.3, 0.41))
    stripe.closeSubpath()
    ctx.addPath(stripe)
    ctx.setFillColor(colour(0xFCBB00))
    ctx.fillPath()
    // Sole plate.
    ctx.setFillColor(colour(0xF7F3EA))
    let sole = CGMutablePath()
    sole.move(to: p(0.125, 0.345))
    sole.addCurve(to: p(0.64, 0.35), control1: p(0.28, 0.325), control2: p(0.5, 0.325))
    sole.addLine(to: p(0.64, 0.3))
    sole.addLine(to: p(0.12, 0.3))
    sole.closeSubpath()
    ctx.addPath(sole)
    ctx.fillPath()
    ctx.restoreGState()

    // Laces.
    ctx.setStrokeColor(colour(0xF7F3EA))
    ctx.setLineWidth(s * 0.016)
    ctx.setLineCap(.round)
    let laces: [(CGPoint, CGPoint)] = [(p(0.35, 0.655), p(0.4, 0.69)), (p(0.385, 0.615), p(0.435, 0.65)),
                                       (p(0.42, 0.578), p(0.47, 0.612)), (p(0.46, 0.546), p(0.508, 0.578))]
    for (a, b) in laces {
        ctx.move(to: a)
        ctx.addLine(to: b)
        ctx.strokePath()
    }

    // Studs.
    ctx.setFillColor(colour(0xFCBB00))
    for sx in [0.17, 0.27, 0.45, 0.55, 0.61] as [CGFloat] {
        let stud = CGMutablePath()
        stud.move(to: p(sx - 0.022, 0.322))
        stud.addLine(to: p(sx + 0.022, 0.322))
        stud.addLine(to: p(sx + 0.012, 0.275))
        stud.addLine(to: p(sx - 0.012, 0.275))
        stud.closeSubpath()
        ctx.addPath(stud)
        ctx.fillPath()
    }
    ctx.restoreGState()

    // Speed lines trailing behind the boot.
    ctx.setLineCap(.round)
    for (i, y) in ([0.66, 0.58, 0.5] as [CGFloat]).enumerated() {
        ctx.setStrokeColor(colour(0xF7F3EA, 0.75 - CGFloat(i) * 0.15))
        ctx.setLineWidth(s * 0.014)
        ctx.move(to: p(0.035, y - 0.02))
        ctx.addLine(to: p(0.075 - CGFloat(i) * 0.012, y - 0.03))
        ctx.strokePath()
    }
}

func makeContext(_ pixels: Int, alpha: Bool) -> CGContext {
    let info = alpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
    return CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: 0,
                     space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info)!
}

func write(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

/// Full-bleed square for iOS: the system applies the mask.
func iosIcon(_ pixels: Int) -> CGImage {
    let ctx = makeContext(pixels, alpha: false)
    drawArtwork(ctx, side: CGFloat(pixels))
    return ctx.makeImage()!
}

/// macOS icons carry their own rounded card with a margin and a soft shadow.
func macIcon(_ pixels: Int) -> CGImage {
    let ctx = makeContext(pixels, alpha: true)
    let s = CGFloat(pixels)
    let card = CGRect(x: s * 100 / 1024, y: s * 100 / 1024, width: s * 824 / 1024, height: s * 824 / 1024)
    let path = CGPath(roundedRect: card, cornerWidth: s * 185 / 1024, cornerHeight: s * 185 / 1024, transform: nil)
    ctx.saveGState()
    ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.025, color: colour(0x000000, 0.35))
    ctx.addPath(path)
    ctx.setFillColor(colour(0xDD7400))
    ctx.fillPath()
    ctx.restoreGState()
    ctx.saveGState()
    ctx.addPath(path)
    ctx.clip()
    ctx.translateBy(x: card.minX, y: card.minY)
    drawArtwork(ctx, side: card.width)
    ctx.restoreGState()
    return ctx.makeImage()!
}

try! FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)
try! FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)

write(iosIcon(1024), to: iconSet.appendingPathComponent("icon-ios-1024.png"))
write(iosIcon(1024), to: docs.appendingPathComponent("icon.png"))

var images: [[String: String]] = [["filename": "icon-ios-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"]]
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = "icon-mac-\(points)@\(scale)x.png"
    write(macIcon(points * scale), to: iconSet.appendingPathComponent(name))
    images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)"])
}
let contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
let data = try! JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys])
try! data.write(to: iconSet.appendingPathComponent("Contents.json"))
print("Icon written to \(iconSet.path) and docs/icon.png")
