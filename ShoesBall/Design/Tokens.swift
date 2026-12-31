import SwiftUI
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Every colour, size and type style the interface uses. Screens never write a colour by hand.
enum Tokens {
    // MARK: - Brand

    static let ink = Color(hex: 0x0A0A0F)
    static let orange = Color(hex: 0xF99C00)
    static let amber = Color(hex: 0xFCBB00)
    static let burnt = Color(hex: 0xDD7400)
    static let warmWhite = Color(hex: 0xF7F3EA)
    static let pitch = Color(hex: 0x1F8A3B)
    static let pitchDeep = Color(hex: 0x15692B)
    static let danger = Color(hex: 0xEF4444)
    static let success = Color(hex: 0x22C55E)
    static let info = Color(hex: 0x38BDF8)
    static let yellowCard = Color(hex: 0xFACC15)

    // MARK: - Surfaces and text, in both appearances

    static let background = Color(light: 0xF7F3EA, dark: 0x0A0A0F)
    static let backgroundRaised = Color(light: 0xEDE2CB, dark: 0x0D0D18)
    static let surface = Color(light: 0xFFFDF8, dark: 0x12121F)
    static let surfaceStrong = Color(light: 0xF1E8D6, dark: 0x1A1A2B)
    static let stroke = Color(light: 0x735214, dark: 0xFFFFFF, lightOpacity: 0.16, darkOpacity: 0.09)
    static let text = Color(light: 0x0A0A0F, dark: 0xE2E8F0)
    static let textSecondary = Color(light: 0x5B5246, dark: 0x94A3B8)
    static let textFaint = Color(light: 0x8F8576, dark: 0x5B6474)
    /// Accent that stays readable as text on the surface of each appearance.
    static let accent = Color(light: 0xB45F00, dark: 0xFCBB00)
    static let onAccent = Color(hex: 0x0A0A0F)
    /// Something gained or lost, as text that stays readable on the surface of each appearance.
    static let gain = Color(light: 0x15803D, dark: 0x4ADE80)
    static let loss = Color(light: 0xB91C1C, dark: 0xF87171)
    static let glow = Color(hex: 0xF99C00, opacity: 0.35)
    static let scrim = Color(hex: 0x0A0A0F, opacity: 0.55)

    // The stadium behind the main menu: daytime in the light appearance, night in the dark one.
    static let skyTop = Color(light: 0x6FB7E8, dark: 0x05060F)
    static let skyBottom = Color(light: 0xF6E3BC, dark: 0x1B1F3D)
    static let stand = Color(light: 0x8D8478, dark: 0x101223)
    static let standFront = Color(light: 0x6E665C, dark: 0x191C33)
    static let crowdDot = Color(light: 0xFFFDF8, dark: 0xFCBB00)
    static let floodlight = Color(light: 0xFFFFFF, dark: 0xFFF4D6)

    // The locker room: signed boot effects, achievement tiers, locked pairs and the lines of drawings.
    static let positive = Color(light: 0x15803D, dark: 0x4ADE80)
    static let negative = Color(light: 0xB91C1C, dark: 0xF87171)
    static let bronze = Color(light: 0x9A5B2A, dark: 0xCD8B4E)
    static let silver = Color(light: 0x64748B, dark: 0xCBD5E1)
    static let gold = Color(light: 0xA97700, dark: 0xFCBB00)
    static let silhouette = Color(light: 0xCFC4B0, dark: 0x2A2A40)
    static let outline = Color(hex: 0x0A0A0F, opacity: 0.35)
    /// The edge of a drawing that may itself be near black: dark on light surfaces, light on dark ones.
    static let edge = Color(light: 0x0A0A0F, dark: 0xFFFFFF, lightOpacity: 0.35, darkOpacity: 0.4)

    /// The swatches the editor offers for kits and crests, before reaching for the system colour picker.
    static let editorPalette: [RGB] = [0xF7F3EA, 0x94A3B8, 0x0A0A0F, 0xEF4444, 0x9F1239, 0xDD7400, 0xF99C00, 0xFCBB00,
                                       0x22C55E, 0x15692B, 0x5EEAD4, 0x38BDF8, 0x1D4ED8, 0x1E3A8A, 0x6366F1, 0xC084FC].map { RGB($0) }

    static let brandGradient = LinearGradient(colors: [burnt, orange, amber], startPoint: .bottomLeading, endPoint: .topTrailing)

    // MARK: - Metrics

    enum Space {
        static let xs: CGFloat = 4
        static let s: CGFloat = 8
        static let m: CGFloat = 12
        static let l: CGFloat = 16
        static let xl: CGFloat = 24
        static let xxl: CGFloat = 36
    }

    enum Radius {
        static let s: CGFloat = 10
        static let m: CGFloat = 16
        static let l: CGFloat = 24
        static let xl: CGFloat = 32
    }

    // MARK: - Type

    /// Rounded and heavy: titles and anything on the scoreboard.
    static func display(_ size: CGFloat, weight: Font.Weight = .heavy) -> Font {
        .system(size: size, weight: weight, design: .rounded)
    }

    static func title(_ style: Font.TextStyle = .title2) -> Font {
        .system(style, design: .rounded).weight(.heavy)
    }

    static func body(_ style: Font.TextStyle = .body, weight: Font.Weight = .regular) -> Font {
        .system(style).weight(weight)
    }

    /// Numbers that line up in tables and never jiggle while they count.
    static func number(_ style: Font.TextStyle = .body, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .rounded).weight(weight).monospacedDigit()
    }

    // MARK: - Motion

    static let spring = Animation.spring(response: 0.42, dampingFraction: 0.8)
    static let snappy = Animation.spring(response: 0.28, dampingFraction: 0.72)
    static let gentle = Animation.easeInOut(duration: 0.35)
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }

    /// A colour with a value for each appearance, resolved by the system as the scheme changes.
    init(light: UInt32, dark: UInt32, lightOpacity: Double = 1, darkOpacity: Double = 1) {
        #if os(macOS)
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
            return NSColor(hex: isDark ? dark : light, alpha: isDark ? darkOpacity : lightOpacity)
        })
        #else
        self.init(uiColor: UIColor { traits in
            let isDark = traits.userInterfaceStyle == .dark
            return UIColor(hex: isDark ? dark : light, alpha: isDark ? darkOpacity : lightOpacity)
        })
        #endif
    }

    init(_ rgb: RGB, opacity: Double = 1) {
        self.init(hex: rgb.hex, opacity: opacity)
    }
}

#if os(macOS)
typealias PlatformColor = NSColor
#else
typealias PlatformColor = UIColor
#endif

extension PlatformColor {
    convenience init(hex: UInt32, alpha: Double = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: CGFloat(alpha))
    }

    convenience init(_ rgb: RGB, alpha: Double = 1) {
        self.init(hex: rgb.hex, alpha: alpha)
    }
}

extension RGB {
    var cgColor: CGColor {
        CGColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: 1)
    }

    /// Black or white, whichever reads better on this colour.
    var contrasting: RGB { luminance > 0.6 ? RGB(0x0A0A0F) : RGB(0xF7F3EA) }

    func mixed(with other: RGB, _ t: Double) -> RGB {
        func mix(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8(clamp(Double(a) + (Double(b) - Double(a)) * t, 0, 255)) }
        return RGB(r: mix(r, other.r), g: mix(g, other.g), b: mix(b, other.b))
    }
}
