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
    var weather: Weather?
    var timeOfDay: TimeOfDay?
    var playerDemo = false
    var playerTab: String?
    var playerAdvance = 0
    var managerDemo = false
    var managerTab: String?
    var managerAdvance = 0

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
        options.weather = value(after: "-weather").flatMap(Weather.init(rawValue:))
        options.timeOfDay = value(after: "-timeOfDay").flatMap(TimeOfDay.init(rawValue:))
        InputHub.ignoresControllers = arguments.contains("-touchControls")
        options.playerDemo = arguments.contains("-playerDemo")
        options.playerTab = value(after: "-playerTab")
        options.playerAdvance = value(after: "-playerAdvance").flatMap(Int.init) ?? 0
        options.managerDemo = arguments.contains("-managerDemo")
        options.managerTab = value(after: "-managerTab")
        options.managerAdvance = value(after: "-managerAdvance").flatMap(Int.init) ?? 0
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
    /// Set when a finished match could not be added to the career or competition it was played for.
    var resultNotRecorded = false
    var isReady = false
    /// The invented football world: nations, leagues, clubs and players, with the user's edits applied.
    private(set) var world: World?
    /// The world as generated, the same on every device.
    @ObservationIgnored private(set) var baseWorld: World?
    /// The match being played right now, shown over everything else.
    var activeMatch: ActiveMatch?
    /// A practice drill being played right now, shown over everything else like a match.
    var activePractice: ActivePractice?
    let router = Router()
    let competitions: CompetitionStore
    let profile: ProfileStore
    /// Career saves: three slots per kind, written atomically with a backup of the previous one.
    let saves: SaveStore
    /// The player career that is open, and the footballer being created for a new one.
    var playerSession: PlayerSession?
    var playerDraft: PlayerDraft?
    @ObservationIgnored lazy var playerSlots = PlayerSlotIndex(saves: saves)
    /// The manager career that is open, and the list of its three saves.
    var managerSession: ManagerSession?
    let managerShelf: ManagerSaveShelf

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
        managerShelf = ManagerSaveShelf(saves: saves)
        settings = AppSettings(defaults: defaults)
        if let forced = options.language { settings.data.language = forced }
        if let forced = options.appearance { settings.data.appearance = forced }
        language = LanguageManager(language: settings.data.language)
        showSplash = !options.skipSplash
        profile = ProfileStore(saves: saves, language: language)
        haptics.enabled = settings.data.haptics
        keyboard.start()
    }

    /// Rebuilds the world the menus use after the editor changed a club or a player.
    func refreshWorld() {
        guard var made = baseWorld else { return }
        profile.profile.apply(to: &made)
        world = made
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
        baseWorld = made
        refreshWorld()
        await managerShelf.refresh()
        loadInterruptedMatch()
        haptics.prepare()
        isReady = true
    }

    /// A match that was left at a stoppage and can be picked up again.
    private(set) var interruptedMatch: SavedMatch?

    private var interruptedMatchURL: URL { storage.appendingPathComponent("match.json") }

    func play(_ setup: MatchSetup, context: MatchPurpose, canAbandon: Bool = true,
              onFinish: @escaping (MatchResult) -> Void = { _ in }, onAbandon: @escaping () -> Void = {}) {
        var setup = setup
        // Outside the careers the user's side plays in the pair chosen in the locker room.
        if context.wearsProfileBoots, let team = setup.controllers.first?.team {
            let boot = profile.profile.equippedBoot
            if team == 0 { setup.home.wear(boot) } else { setup.away.wear(boot) }
        }
        activeMatch = ActiveMatch(setup: setup, context: context, resume: nil, canAbandon: canAbandon,
                                  commentator: MatchCommentator(lang: language, seed: setup.seed), onFinish: onFinish, onAbandon: onAbandon)
    }

    /// Starts a drill of the training centre with a footballer of the user's choice, or a stock one.
    func practise(_ kind: PracticeKind, player: Player? = nil, team: MatchTeamSetup? = nil, onFinish: @escaping (Int) -> Void) {
        guard let world else { return }
        let side = team ?? world.matchTeam(for: world.clubs[0].id)
        // A forward by default: most drills are about what happens around the opposition's goal.
        guard let chosen = player ?? side.starters.last ?? side.starters.first else { return }
        activePractice = ActivePractice(kind: kind, player: chosen, team: side, onFinish: onFinish)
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
        // A match of a career or a competition left half-played is worth more than a friendly: it keeps its place.
        if let kept = interruptedMatch, kept.context != context, kept.context.belongsToProgress, !context.belongsToProgress { return }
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

    /// Drops the interrupted match when it belonged to something that has just been replaced or deleted.
    func clearInterruptedMatch(where belongs: (MatchPurpose) -> Bool) {
        if let saved = interruptedMatch, belongs(saved.context) { clearInterruptedMatch() }
    }

    /// Lets go of every career held in memory, before their saves are replaced or deleted underneath them.
    func closeCareers() {
        managerSession = nil
        playerSession = nil
        playerDraft = nil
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
        // A match finished after midnight on Sunday belongs to the new week's objectives.
        startWeekIfNeeded()
        clearInterruptedMatch { $0 == context }
        completion.handle(result, context: context, setup: setup, model: self)
    }

    @ObservationIgnored lazy var completion = MatchCompletion()

    /// True while a screen holds edits that leaving it would throw away.
    var hasUnsavedEdits = false

    /// Deals the objectives of the calendar week the first time the app is used in it.
    func startWeekIfNeeded() {
        let today = DailyDate(Calendar.current.dateComponents([.year, .month, .day], from: Date()))
        let known = Set(WeeklyObjectives.pool.map(\.metric.rawValue))
        let stale = profile.profile.weekly.map { !$0.objectives.allSatisfy { known.contains($0.metric) } } ?? false
        guard stale || WeeklyObjectives.week(of: today) > (profile.profile.weekly?.week ?? Int.min) else { return }
        profile.mutate {
            $0.repairWeekly()
            $0.refreshWeekly(on: today)
        }
    }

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
        // Somebody who has never played is pointed at the tutorial before anything else.
        if interruptedMatch == nil, profile.profile.tutorialSteps.isEmpty, profile.profile.stats.matches == 0 {
            items.append(ContinueItem(id: "tutorial", icon: "graduationcap.fill", title: language.t("practice.tutorial"),
                                      detail: language.t("menu.tutorial.detail")) { [weak self] in
                self?.startTutorial()
            })
        }
        if let item = managerShelf.continueItem(model: self) { items.append(item) }
        if let running = competitions.current, !running.competition.isFinished {
            items.append(ContinueItem(id: "competition", icon: "trophy.fill", title: language.t("menu.continue.competition"),
                                      detail: running.competition.name) { [weak self] in
                self?.router.open(.competitions)
            })
        }
        if let item = playerContinueItem() { items.append(item) }
        return items
    }

    func applySettings() {
        let data = settings.data
        language.set(data.language)
        haptics.enabled = data.haptics
        audio.setVolumes(music: data.musicVolume, crowd: data.crowdVolume, effects: data.effectsVolume)
    }
}

struct ActivePractice: Identifiable {
    let id = UUID()
    var kind: PracticeKind
    /// The footballer doing the drill and the squad his helpers come from.
    var player: Player
    var team: MatchTeamSetup
    /// Called with the final score when the drill was played to the end.
    var onFinish: (Int) -> Void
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
    case scenario(kind: String)
    case shootout
    case trial
    case demo

    /// Leaving a career fixture is not allowed: the calendar needs a result.
    /// True for matches whose result changes a career or a competition.
    var belongsToProgress: Bool {
        switch self {
        case .manager, .player, .competition: return true
        default: return false
        }
    }

    var isCompetition: Bool {
        if case .competition = self { return true }
        return false
    }

    var canAbandon: Bool {
        switch self {
        case .manager, .player, .competition: return false
        default: return true
        }
    }

    var wearsProfileBoots: Bool {
        switch self {
        case .quick, .competition, .daily, .scenario, .shootout: return true
        default: return false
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

extension MatchTeamSetup {
    /// Puts the whole side in one model of boot.
    mutating func wear(_ boot: Int) {
        for i in starters.indices { starters[i].boot = boot }
        for i in bench.indices { bench[i].boot = boot }
    }
}
