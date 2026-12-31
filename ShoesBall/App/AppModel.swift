import Foundation
import Observation
import SwiftUI

/// Launch options used by interface tests and by the screenshot script. They only exist in debug builds.
struct LaunchOptions {
    var uiTesting = false
    var skipSplash = false
    var splashHold: Double?
    var language: AppLanguage?
    var appearance: AppearanceChoice?
    var screen: String?

    static func parse(_ arguments: [String] = ProcessInfo.processInfo.arguments) -> LaunchOptions {
        var options = LaunchOptions()
        #if DEBUG
        func value(after flag: String) -> String? {
            guard let i = arguments.firstIndex(of: flag), i + 1 < arguments.count else { return nil }
            return arguments[i + 1]
        }
        options.uiTesting = arguments.contains("-uiTesting")
        options.skipSplash = arguments.contains("-skipSplash")
        options.splashHold = value(after: "-splashHold").flatMap(Double.init)
        options.language = value(after: "-language").flatMap(AppLanguage.init(rawValue:))
        options.appearance = value(after: "-appearance").flatMap(AppearanceChoice.init(rawValue:))
        options.screen = value(after: "-screen")
        #endif
        return options
    }
}

/// The one object the whole app hangs from. It lives in the `App`, so every window shares it.
@Observable
final class AppModel {
    let options: LaunchOptions
    let settings: AppSettings
    let language: LanguageManager
    let audio = AudioDirector()
    let haptics = HapticsDirector()
    let keyboard = KeyboardMonitor()
    /// Where saves and the profile are written.
    let storage: URL

    var showSplash: Bool
    var isReady = false
    /// The invented football world: nations, leagues, clubs and players. The same on every device.
    private(set) var world: World?
    /// The match being played right now, shown over everything else.
    var activeMatch: ActiveMatch?

    init(options: LaunchOptions = .parse()) {
        self.options = options
        let defaults: UserDefaults
        var folder = "ShoesBall"
        if options.uiTesting {
            // Tests start from a clean slate and never touch what the user has saved.
            let suite = "dev.ividi.ShoesBall.uitests"
            UserDefaults().removePersistentDomain(forName: suite)
            defaults = UserDefaults(suiteName: suite) ?? .standard
            folder = "ShoesBall-UITests"
        } else {
            defaults = .standard
        }
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        storage = support.appendingPathComponent(folder, isDirectory: true)
        if options.uiTesting { try? FileManager.default.removeItem(at: storage) }
        try? FileManager.default.createDirectory(at: storage, withIntermediateDirectories: true)

        settings = AppSettings(defaults: defaults)
        if let forced = options.language { settings.data.language = forced }
        if let forced = options.appearance { settings.data.appearance = forced }
        language = LanguageManager(language: settings.data.language)
        showSplash = !options.skipSplash
        haptics.enabled = settings.data.haptics
        keyboard.start()
    }

    /// Loads what the menu needs. Runs while the opening presentation plays and never holds it up.
    func bootstrap() async {
        guard !isReady else { return }
        let audio = self.audio
        let data = settings.data
        let muted = options.uiTesting
        let made = await Task.detached(priority: .userInitiated) { () -> World in
            if !muted {
                audio.setVolumes(music: data.musicVolume, crowd: data.crowdVolume, effects: data.effectsVolume)
                audio.start()
            }
            return World.generate()
        }.value
        world = made
        haptics.prepare()
        isReady = true
    }

    func play(_ setup: MatchSetup, canAbandon: Bool = true, commentator: Commentator? = nil,
              onFinish: @escaping (MatchResult) -> Void = { _ in }, onAbandon: @escaping () -> Void = {}) {
        activeMatch = ActiveMatch(setup: setup, canAbandon: canAbandon, commentator: commentator ?? MatchCommentator(lang: language, seed: setup.seed),
                                  onFinish: onFinish, onAbandon: onAbandon)
    }

    func applySettings() {
        let data = settings.data
        language.set(data.language)
        haptics.enabled = data.haptics
        audio.setVolumes(music: data.musicVolume, crowd: data.crowdVolume, effects: data.effectsVolume)
    }
}

struct ActiveMatch: Identifiable {
    let id = UUID()
    var setup: MatchSetup
    var canAbandon: Bool
    var commentator: Commentator?
    var onFinish: (MatchResult) -> Void
    var onAbandon: () -> Void
}
