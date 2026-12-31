// Builds every icon and logo file from the artwork in docs/ShoesBall_icon.jpeg.
// Run from the repository root:  swift Icon/make_icon.swift
// Writes the iOS and macOS app icons, the in-app logo and docs/icon.png.
import AppKit
import CoreGraphics
import Foundation

let root = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
let source = root.appendingPathComponent("docs/ShoesBall_icon.jpeg")
let assets = root.appendingPathComponent("ShoesBall/Resources/Assets.xcassets")
let iconSet = assets.appendingPathComponent("AppIcon.appiconset")
let logoSet = assets.appendingPathComponent("Logo.imageset")
let docs = root.appendingPathComponent("docs")

guard let loaded = NSImage(contentsOf: source)?.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fatalError("Cannot read \(source.path)")
}

/// The artwork sits on a white sheet inside a rounded frame. These are the frame's edges, as fractions of the sheet.
let frameInset = 148.0 / 2048.0
let frameSide = 1751.0 / 2048.0
/// Radius of the frame's corners, as a fraction of its side.
let frameRadius = 0.182

func context(_ pixels: Int, alpha: Bool) -> CGContext {
    let info = alpha ? CGImageAlphaInfo.premultipliedLast.rawValue : CGImageAlphaInfo.noneSkipLast.rawValue
    let ctx = CGContext(data: nil, width: pixels, height: pixels, bitsPerComponent: 8, bytesPerRow: pixels * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: info)!
    ctx.interpolationQuality = .high
    return ctx
}

/// The artwork cropped to its frame, as a full square of `pixels`. The white outside the rounded corners
/// is painted over with the colours next to it, so the square is artwork from edge to edge.
func fullBleed(_ pixels: Int) -> CGImage {
    let ctx = context(pixels, alpha: false)
    let scale = Double(pixels) / (frameSide * Double(loaded.width))
    let drawn = Double(loaded.width) * scale
    let offset = -frameInset * Double(loaded.width) * scale
    ctx.draw(loaded, in: CGRect(x: offset, y: offset, width: drawn, height: drawn))

    let data = ctx.data!.bindMemory(to: UInt8.self, capacity: pixels * pixels * 4)
    let r = frameRadius * Double(pixels)
    let safe = r - Double(pixels) * 0.012
    for corner in 0..<4 {
        let cx = corner % 2 == 0 ? r : Double(pixels) - r
        let cy = corner < 2 ? r : Double(pixels) - r
        let xs = corner % 2 == 0 ? 0..<Int(r) : (pixels - Int(r))..<pixels
        let ys = corner < 2 ? 0..<Int(r) : (pixels - Int(r))..<pixels
        for y in ys {
            for x in xs {
                let dx = Double(x) - cx, dy = Double(y) - cy
                let d = (dx * dx + dy * dy).squareRoot()
                guard d > safe else { continue }
                // Take the colour from just inside the frame, on the line towards the corner's centre.
                let sx = min(pixels - 1, max(0, Int(cx + dx / d * safe)))
                let sy = min(pixels - 1, max(0, Int(cy + dy / d * safe)))
                let from = (sy * pixels + sx) * 4, to = (y * pixels + x) * 4
                data[to] = data[from]
                data[to + 1] = data[from + 1]
                data[to + 2] = data[from + 2]
            }
        }
    }
    return ctx.makeImage()!
}

func write(_ image: CGImage, to url: URL) {
    let rep = NSBitmapImageRep(cgImage: image)
    try! rep.representation(using: .png, properties: [:])!.write(to: url)
}

let master = fullBleed(1024)

/// The artwork in a rounded card on a transparent ground, optionally with the margin and shadow macOS icons carry.
func card(_ pixels: Int, margin: Double, radius: Double, shadow: Bool) -> CGImage {
    let ctx = context(pixels, alpha: true)
    let s = CGFloat(pixels)
    let rect = CGRect(x: s * margin, y: s * margin, width: s * (1 - 2 * margin), height: s * (1 - 2 * margin))
    let path = CGPath(roundedRect: rect, cornerWidth: rect.width * radius, cornerHeight: rect.width * radius, transform: nil)
    if shadow {
        ctx.saveGState()
        ctx.setShadow(offset: CGSize(width: 0, height: -s * 0.01), blur: s * 0.025, color: CGColor(red: 0, green: 0, blue: 0, alpha: 0.35))
        ctx.addPath(path)
        ctx.setFillColor(CGColor(red: 0.04, green: 0.06, blue: 0.12, alpha: 1))
        ctx.fillPath()
        ctx.restoreGState()
    }
    ctx.addPath(path)
    ctx.clip()
    ctx.draw(master, in: rect)
    return ctx.makeImage()!
}

try! FileManager.default.createDirectory(at: iconSet, withIntermediateDirectories: true)
try! FileManager.default.createDirectory(at: logoSet, withIntermediateDirectories: true)
for old in (try? FileManager.default.contentsOfDirectory(at: iconSet, includingPropertiesForKeys: nil)) ?? [] where old.pathExtension == "png" {
    try? FileManager.default.removeItem(at: old)
}

// iOS: a full square with no transparency; the system rounds the corners.
write(master, to: iconSet.appendingPathComponent("icon-ios-1024.png"))
write(master, to: docs.appendingPathComponent("icon.png"))

var images: [[String: String]] = [["filename": "icon-ios-1024.png", "idiom": "universal", "platform": "ios", "size": "1024x1024"]]
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = "icon-mac-\(points)@\(scale)x.png"
    write(card(points * scale, margin: 100.0 / 1024, radius: 185.0 / 824, shadow: true), to: iconSet.appendingPathComponent(name))
    images.append(["filename": name, "idiom": "mac", "scale": "\(scale)x", "size": "\(points)x\(points)"])
}
var contents: [String: Any] = ["images": images, "info": ["author": "xcode", "version": 1]]
try! JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: iconSet.appendingPathComponent("Contents.json"))

// The logo shown inside the app.
write(card(720, margin: 0, radius: 0.2, shadow: false), to: logoSet.appendingPathComponent("logo.png"))
contents = ["images": [["filename": "logo.png", "idiom": "universal"]], "info": ["author": "xcode", "version": 1]]
try! JSONSerialization.data(withJSONObject: contents, options: [.prettyPrinted, .sortedKeys]).write(to: logoSet.appendingPathComponent("Contents.json"))

print("Icons and logo written from \(source.lastPathComponent)")
