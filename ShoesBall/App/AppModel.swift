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
    let router = Router()
    let competitions: CompetitionStore
    /// Career saves: three slots per kind, written atomically with a backup of the previous one.
    let saves: SaveStore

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

        competitions = CompetitionStore(folder: storage)
        saves = SaveStore(directory: storage.appendingPathComponent("saves", isDirectory: true), currentVersion: 1)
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
        loadInterruptedMatch()
        haptics.prepare()
        isReady = true
    }

    /// A match that was left at a stoppage and can be picked up again.
    private(set) var interruptedMatch: SavedMatch?

    private var interruptedMatchURL: URL { storage.appendingPathComponent("match.json") }

    func play(_ setup: MatchSetup, context: MatchPurpose, canAbandon: Bool = true,
              onFinish: @escaping (MatchResult) -> Void = { _ in }, onAbandon: @escaping () -> Void = {}) {
        activeMatch = ActiveMatch(setup: setup, context: context, resume: nil, canAbandon: canAbandon,
                                  commentator: MatchCommentator(lang: language, seed: setup.seed), onFinish: onFinish, onAbandon: onAbandon)
    }

    /// Carries on with the match that was interrupted.
    func resumeInterruptedMatch() {
        guard let saved = interruptedMatch else { return }
        activeMatch = ActiveMatch(setup: saved.state.setup, context: saved.context, resume: saved.state, canAbandon: saved.context.canAbandon,
                                  commentator: MatchCommentator(lang: language, seed: saved.state.setup.seed), onFinish: { _ in }, onAbandon: {})
    }

    /// Called by the match at every stoppage, so that closing the app loses at most the current passage of play.
    func checkpoint(_ state: MatchState, context: MatchPurpose) {
        guard context.isResumable else { return }
        let saved = SavedMatch(context: context, state: state)
        interruptedMatch = saved
        let url = interruptedMatchURL
        Task.detached(priority: .utility) {
            if let data = try? JSONEncoder().encode(saved) { try? data.write(to: url, options: .atomic) }
        }
    }

    func clearInterruptedMatch() {
        interruptedMatch = nil
        try? FileManager.default.removeItem(at: interruptedMatchURL)
    }

    private func loadInterruptedMatch() {
        guard let data = try? Data(contentsOf: interruptedMatchURL) else { return }
        // A snapshot from an older version that no longer decodes is simply dropped: it is only a convenience.
        if let saved = try? JSONDecoder().decode(SavedMatch.self, from: data), saved.state.phase != .finished {
            interruptedMatch = saved
        } else {
            try? FileManager.default.removeItem(at: interruptedMatchURL)
        }
    }

    /// Every finished match comes through here, whichever mode it belonged to.
    func complete(_ result: MatchResult, context: MatchPurpose, setup: MatchSetup) {
        clearInterruptedMatch()
        completion.handle(result, context: context, setup: setup, model: self)
    }

    @ObservationIgnored lazy var completion = MatchCompletion()

    /// What the menu offers under "Continue", most pressing first.
    func continueItems() -> [ContinueItem] {
        var items: [ContinueItem] = []
        if let saved = interruptedMatch {
            let setup = saved.state.setup
            items.append(ContinueItem(id: "match", icon: "play.circle.fill", title: language.t("menu.continue.match"),
                                      detail: "\(setup.home.name) \(saved.state.score(0)) - \(saved.state.score(1)) \(setup.away.name)") { [weak self] in
                self?.resumeInterruptedMatch()
            })
        }
        if let running = competitions.current, !running.competition.isFinished {
            items.append(ContinueItem(id: "competition", icon: "trophy.fill", title: language.t("menu.continue.competition"),
                                      detail: running.competition.name) { [weak self] in
                self?.router.open(.competitions)
            })
        }
        return items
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
    var context: MatchPurpose
    /// Set when the match continues from a saved stoppage.
    var resume: MatchState?
    var canAbandon: Bool
    var commentator: Commentator?
    var onFinish: (MatchResult) -> Void
    var onAbandon: () -> Void
}

/// What a match is being played for. Stored with an interrupted match so that its result still counts.
enum MatchPurpose: Codable, Hashable {
    case quick
    case competition(fixture: Int)
    case manager(slot: Int)
    case player(slot: Int)
    case daily(year: Int, month: Int, day: Int)
    case shootout
    case trial
    case demo

    /// Leaving a career fixture is not allowed: the calendar needs a result.
    var canAbandon: Bool {
        switch self {
        case .manager, .player, .competition: return false
        default: return true
        }
    }

    var isResumable: Bool {
        switch self {
        case .trial, .demo: return false
        default: return true
        }
    }
}

struct SavedMatch: Codable {
    var context: MatchPurpose
    var state: MatchState
}
