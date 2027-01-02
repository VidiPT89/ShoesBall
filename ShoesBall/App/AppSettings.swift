import Foundation
import Observation
import SwiftUI

enum AppearanceChoice: String, Codable, CaseIterable, Identifiable {
    case system, light, dark

    var id: String { rawValue }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum CameraChoice: String, Codable, CaseIterable, Identifiable {
    case broadcast, tactical, dynamic

    var id: String { rawValue }
}

enum GameAction: String, Codable, CaseIterable, Identifiable {
    case up, down, left, right, pass, shoot, through, cross, sprint, modifier, skill, switchPlayer, press, pause

    var id: String { rawValue }

    var defaultKey: String {
        switch self {
        case .up: return "w"
        case .down: return "s"
        case .left: return "a"
        case .right: return "d"
        case .pass: return "j"
        case .shoot: return "k"
        case .through: return "l"
        case .cross: return "i"
        case .sprint: return "shift"
        case .modifier: return "space"
        case .skill: return "f"
        case .switchPlayer: return "q"
        case .press: return "e"
        case .pause: return "escape"
        }
    }
}

/// Everything the Settings screen can change. Stored as one value so a new field never loses old choices.
struct SettingsData: Codable, Equatable {
    var language: AppLanguage = .systemDefault
    var appearance: AppearanceChoice = .system

    var difficulty: Difficulty = .amateur
    var halfMinutes = 6
    var camera: CameraChoice = .broadcast
    var autoSwitch: AutoSwitch = .always
    var passAssist: AssistLevel = .assisted
    var shotAssist: AssistLevel = .assisted
    var radar = true
    var commentary = true
    var replays = true

    var buttonScale = 1.0
    var buttonOpacity = 0.85
    var buttonOffsetX = 0.0
    var buttonOffsetY = 0.0
    var leftHanded = false
    var twoButton = SettingsData.touchFirst
    /// True once the gentler starting point (simple buttons on touch, an easier level) has been applied to
    /// settings stored by an earlier version. It is applied once; what the player chooses after that stays.
    var gentleStart = true

    /// Phones and tablets start with the simple buttons; the Mac, with its keyboard, with all of them.
    static var touchFirst: Bool {
        #if os(macOS)
        return false
        #else
        return true
        #endif
    }
    /// Sprint switches on and off with a press, for players who cannot hold a button down while steering.
    var sprintToggle = false
    var stickSensitivity = 1.0
    var keys: [String: String] = [:]

    var musicVolume = 0.6
    var crowdVolume = 0.8
    var effectsVolume = 0.9
    var haptics = true

    var gameSpeed = 1.0
    var highContrast = false
    var largeIndicators = false
    var shapeCoding = false
    var reduceFlashes = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = SettingsData()
        language = try c.decodeIfPresent(AppLanguage.self, forKey: .language) ?? d.language
        appearance = try c.decodeIfPresent(AppearanceChoice.self, forKey: .appearance) ?? d.appearance
        difficulty = try c.decodeIfPresent(Difficulty.self, forKey: .difficulty) ?? d.difficulty
        halfMinutes = try c.decodeIfPresent(Int.self, forKey: .halfMinutes) ?? d.halfMinutes
        camera = try c.decodeIfPresent(CameraChoice.self, forKey: .camera) ?? d.camera
        autoSwitch = try c.decodeIfPresent(AutoSwitch.self, forKey: .autoSwitch) ?? d.autoSwitch
        passAssist = try c.decodeIfPresent(AssistLevel.self, forKey: .passAssist) ?? d.passAssist
        shotAssist = try c.decodeIfPresent(AssistLevel.self, forKey: .shotAssist) ?? d.shotAssist
        radar = try c.decodeIfPresent(Bool.self, forKey: .radar) ?? d.radar
        commentary = try c.decodeIfPresent(Bool.self, forKey: .commentary) ?? d.commentary
        replays = try c.decodeIfPresent(Bool.self, forKey: .replays) ?? d.replays
        buttonScale = try c.decodeIfPresent(Double.self, forKey: .buttonScale) ?? d.buttonScale
        buttonOpacity = try c.decodeIfPresent(Double.self, forKey: .buttonOpacity) ?? d.buttonOpacity
        buttonOffsetX = try c.decodeIfPresent(Double.self, forKey: .buttonOffsetX) ?? d.buttonOffsetX
        buttonOffsetY = try c.decodeIfPresent(Double.self, forKey: .buttonOffsetY) ?? d.buttonOffsetY
        leftHanded = try c.decodeIfPresent(Bool.self, forKey: .leftHanded) ?? d.leftHanded
        twoButton = try c.decodeIfPresent(Bool.self, forKey: .twoButton) ?? d.twoButton
        gentleStart = try c.decodeIfPresent(Bool.self, forKey: .gentleStart) ?? false
        sprintToggle = try c.decodeIfPresent(Bool.self, forKey: .sprintToggle) ?? d.sprintToggle
        stickSensitivity = try c.decodeIfPresent(Double.self, forKey: .stickSensitivity) ?? d.stickSensitivity
        keys = try c.decodeIfPresent([String: String].self, forKey: .keys) ?? d.keys
        musicVolume = try c.decodeIfPresent(Double.self, forKey: .musicVolume) ?? d.musicVolume
        crowdVolume = try c.decodeIfPresent(Double.self, forKey: .crowdVolume) ?? d.crowdVolume
        effectsVolume = try c.decodeIfPresent(Double.self, forKey: .effectsVolume) ?? d.effectsVolume
        haptics = try c.decodeIfPresent(Bool.self, forKey: .haptics) ?? d.haptics
        gameSpeed = try c.decodeIfPresent(Double.self, forKey: .gameSpeed) ?? d.gameSpeed
        highContrast = try c.decodeIfPresent(Bool.self, forKey: .highContrast) ?? d.highContrast
        largeIndicators = try c.decodeIfPresent(Bool.self, forKey: .largeIndicators) ?? d.largeIndicators
        shapeCoding = try c.decodeIfPresent(Bool.self, forKey: .shapeCoding) ?? d.shapeCoding
        reduceFlashes = try c.decodeIfPresent(Bool.self, forKey: .reduceFlashes) ?? d.reduceFlashes
    }

    /// Real minutes per half the game offers.
    static let halfLengths = [4, 6, 8, 10, 15, 20]

    func key(for action: GameAction) -> String {
        keys[action.rawValue] ?? action.defaultKey
    }
}

@Observable
final class AppSettings {
    var data: SettingsData {
        didSet {
            guard data != oldValue else { return }
            save()
        }
    }

    @ObservationIgnored private let defaults: UserDefaults
    private static let storageKey = "settings.v1"

    init(defaults: UserDefaults) {
        self.defaults = defaults
        if let stored = defaults.data(forKey: AppSettings.storageKey),
           let decoded = try? JSONDecoder().decode(SettingsData.self, from: stored) {
            var stored = decoded
            if !stored.gentleStart {
                // Settings from before the controls were simplified: start again from the gentler defaults.
                stored.gentleStart = true
                if SettingsData.touchFirst { stored.twoButton = true }
                if stored.difficulty == .professional { stored.difficulty = .amateur }
            }
            data = stored
            if stored != decoded { save() }
        } else {
            data = SettingsData()
        }
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(data) {
            defaults.set(encoded, forKey: AppSettings.storageKey)
        }
    }

    func resetKeys() {
        data.keys = [:]
    }
}
