import Foundation
import Observation

/// The sections of the career hub.
enum ManagerTab: String, CaseIterable, Identifiable {
    case home, inbox, squad, tactics, training, transfers, scouting, academy, club

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .inbox: return "tray.full.fill"
        case .squad: return "person.3.fill"
        case .tactics: return "sportscourt.fill"
        case .training: return "figure.run"
        case .transfers: return "arrow.left.arrow.right.circle.fill"
        case .scouting: return "binoculars.fill"
        case .academy: return "graduationcap.fill"
        case .club: return "building.columns.fill"
        }
    }
}

/// Everything the hub can present over itself. One at a time, by value, so that a sheet never shows stale data.
enum ManagerSheet: Hashable, Identifiable {
    /// One of the user's own players.
    case player(Int)
    /// A footballer of another club, or one without a club.
    case target(Int)
    case youth(Int)
    case negotiation(Int)
    case offer(Int)
    case scoutReport(Int)
    case assignScout(Int)
    case press
    case result
    case seasonSummary
    case quickViewSetup

    var id: String { "\(self)" }
}

/// A match of the user's club that has just been played or simulated.
struct PlayedMatch: Hashable {
    var result: MatchResult
    var homeID: Int
    var awayID: Int
    /// 0 when the user's club was at home, 1 when away.
    var userTeam: Int
    var competition: String
}

/// A simulated match being shown minute by minute. Its result is recorded when the showing ends.
struct LiveSimulation: Hashable {
    var match: PlayedMatch
    var minute = 0
    var paused = false
    var speed = 1
}

enum ManagerNotice: Hashable {
    /// The save was damaged and the one before it was loaded.
    case recovered
    case saveFailed
}

struct ManagerBusy: Hashable {
    enum Kind: Hashable { case advancing, recording }

    var kind: Kind
    var days = 0
}

enum SquadSort: String, CaseIterable {
    case position, name, age, overall, potential, morale, form, fitness, role, contract, wage
}

enum TransferTab: String, CaseIterable {
    case search, offers, talks, history
}

enum ClubTab: String, CaseIterable {
    case board, competitions, calendar, history
}

struct MarketFilter: Hashable {
    var text = ""
    var position: Position?
    var maxAge: Int?
    var maxValue: Int?
    var league: Int?
    var freeAgents = false
    var listed = false
}

/// The manager career that is open: the career itself, where the user is in the hub, and the autosave.
/// Views read `career` and change it through `change`, which also writes the save.
@Observable
final class ManagerSession {
    /// Match minute a "last fifteen minutes" match starts from.
    static let keyMomentsMinute = 75

    private(set) var career: ManagerCareer
    let slot: Int

    var tab: ManagerTab = .home
    var sheet: ManagerSheet?
    var notice: ManagerNotice?
    private(set) var busy: ManagerBusy?
    private(set) var lastPlayed: PlayedMatch?
    var live: LiveSimulation?

    var selectedMessage: Int?
    var inboxFilter: InboxCategory?
    var squadSort: SquadSort = .position
    var squadAscending = true
    var editingPlan: Int
    var tacticSelection: Int?
    var transferTab: TransferTab = .search
    var marketFilter = MarketFilter()
    var clubTab: ClubTab = .board
    var shownCompetition: SeasonSlot?

    @ObservationIgnored private let writer: CareerSaveWriter<ManagerCareer>
    @ObservationIgnored private weak var model: AppModel?

    init(career: ManagerCareer, slot: Int, model: AppModel, notice: ManagerNotice? = nil) {
        self.career = career
        self.slot = slot
        self.model = model
        self.notice = notice
        editingPlan = career.activePlan
        writer = CareerSaveWriter(store: model.saves, kind: ManagerCareer.saveKind, slot: slot)
        // The list of saves hears about every write, even the last one, which lands after the career is closed.
        let shelf = model.managerShelf
        writer.onFinish = { [weak self] header in
            if let header { shelf.update(slot: slot, header: header) }
            self?.saveFinished(header)
        }
    }

    // MARK: Saving

    /// What the list of saves shows about a career, readable without opening it.
    static func summary(of career: ManagerCareer) -> [String: String] {
        let club = career.club
        let crest = club.crest
        return [
            "manager": career.managerName,
            "club": club.name,
            "season": String(career.season.year),
            "position": String(career.leaguePosition),
            "division": career.world.competitionName(.division(league: club.league, division: club.division)),
            "status": career.status.rawValue,
            "crest": [crest.shape, crest.division, crest.symbol, Int(crest.primary.hex), Int(crest.secondary.hex), Int(crest.accent.hex)]
                .map(String.init).joined(separator: ","),
        ]
    }

    /// The crest stored in a save's summary.
    static func crest(from summary: [String: String]) -> Crest? {
        let parts = (summary["crest"] ?? "").split(separator: ",").compactMap { Int($0) }
        guard parts.count == 6 else { return nil }
        return Crest(shape: parts[0], division: parts[1], symbol: parts[2], primary: RGB(UInt32(clamp(parts[3], 0, 0xFFFFFF))),
                     secondary: RGB(UInt32(clamp(parts[4], 0, 0xFFFFFF))), accent: RGB(UInt32(clamp(parts[5], 0, 0xFFFFFF))))
    }

    func save() {
        writer.submit(career, summary: ManagerSession.summary(of: career))
    }

    private func saveFinished(_ header: SaveHeader?) {
        if header != nil {
            if notice == .saveFailed { notice = nil }
        } else {
            // The career stays in memory and the previous save on disk; the next change tries again.
            notice = .saveFailed
        }
    }

    /// Changes the career and writes it to its slot.
    @discardableResult
    func change<T>(_ body: (inout ManagerCareer) -> T) -> T {
        // On a copy, so that a change may read the career it is changing without overlapping the write.
        var draft = career
        let out = body(&draft)
        career = draft
        save()
        return out
    }

    /// Leaves the career. The last save may still be on its way to disk; the writer finishes on its own.
    func close() {
        save()
        model?.managerSession = nil
    }

    // MARK: Calendar

    /// Moves the calendar on, one day or up to the next match, away from the main thread.
    func advance(untilMatch: Bool) {
        guard busy == nil else { return }
        busy = ManagerBusy(kind: .advancing)
        let start = career
        Task.detached(priority: .userInitiated) { [weak self] in
            var working = start
            var last = CareerAdvance(stop: .dayAdvanced)
            var total = 0
            repeat {
                last = working.advanceDay()
                total += last.daysAdvanced
                let days = total
                await MainActor.run { [weak self] in self?.busy?.days = days }
            } while untilMatch && last.stop == .dayAdvanced && last.daysAdvanced > 0 && total <= SeasonState.length
            let finished = working, stop = last.stop
            await MainActor.run { [weak self] in self?.finishAdvance(finished, stop: stop) }
        }
    }

    private func finishAdvance(_ finished: ManagerCareer, stop: CareerAdvance.Stop) {
        career = finished
        busy = nil
        editingPlan = clamp(editingPlan, 0, max(0, career.plans.count - 1))
        save()
        switch stop {
        case .seasonEnded:
            tab = .home
            sheet = .seasonSummary
        case .sacked:
            tab = .home
        case .dayAdvanced, .matchDay:
            break
        }
    }

    // MARK: The user's match

    /// True when a match of this career was left unfinished and can be picked up again.
    var hasInterruptedMatch: Bool {
        if case .manager(let other)? = model?.interruptedMatch?.context { return other == slot }
        return false
    }

    func resumeInterruptedMatch() {
        model?.resumeInterruptedMatch()
    }

    /// Plays the pending fixture in the match engine: all of it, or only its last fifteen minutes
    /// from the score a quick simulation had reached by then.
    func play(keyMoments: Bool) {
        guard let model, busy == nil else { return }
        let data = model.settings.data
        guard var setup = career.matchSetupForPendingFixture(halfMinutes: data.halfMinutes, difficulty: data.difficulty) else { return }
        if var controller = setup.controllers.first {
            controller.passAssist = data.passAssist
            controller.shotAssist = data.shotAssist
            controller.autoSwitch = data.autoSwitch
            controller.twoButton = data.twoButton
            setup.controllers = [controller]
        }
        if keyMoments, let simulated = career.simulatePendingFixture() {
            let early = ManagerSession.earlyGoals(of: simulated)
            setup.scenario = MatchScenario(homeGoals: early.filter { $0.team == 0 }.count, awayGoals: early.filter { $0.team == 1 }.count,
                                           minute: ManagerSession.keyMomentsMinute)
        }
        model.clearInterruptedMatch()
        model.play(setup, context: .manager(slot: slot), canAbandon: false)
    }

    func simulate() {
        guard busy == nil, let result = career.simulatePendingFixture() else { return }
        record(result, setup: nil, show: true)
    }

    /// Simulates the pending fixture and shows it minute by minute. Nothing is recorded until `finishLive`.
    func startLive() {
        guard busy == nil, let item = career.pendingFixture, let result = career.simulatePendingFixture() else { return }
        live = LiveSimulation(match: played(result, item: item, in: career))
    }

    func finishLive() {
        guard let shown = live else { return }
        live = nil
        record(shown.match.result, setup: nil, show: true)
    }

    /// A match played in the engine has ended.
    /// A drill played by the user with the squad's centre-forward; a good score helps the eleven that trained.
    func playDrill() {
        guard let model, career.drillsLeftThisWeek > 0 else { return }
        let team = career.world.matchTeam(for: career.clubID)
        let kinds: [DrillKind] = [.passing, .shooting, .crossing, .defending, .freeKicks]
        let kind = kinds[(career.season.day + career.drillsLeftThisWeek) % kinds.count]
        let guide = PracticeEngine.scoreGuide(for: kind.practice)
        model.practise(kind.practice, player: team.starters.last, team: team) { [weak self] score in
            guard let self else { return }
            model.profile.update { $0.recordDrill(kind.rawValue, score: score) }
            self.career.applyDrillBonus(playerIDs: team.starters.map(\.id), score: Double(score) / Double(max(1, guide.gold)))
            self.save()
        }
    }

    func recordPlayed(_ result: MatchResult, setup: MatchSetup) {
        record(result, setup: setup, show: false)
    }

    private func played(_ result: MatchResult, item: SeasonFixture, in career: ManagerCareer) -> PlayedMatch {
        PlayedMatch(result: result, homeID: item.fixture.home, awayID: item.fixture.away,
                    userTeam: item.fixture.home == career.clubID ? 0 : 1, competition: career.world.competitionName(item.slot))
    }

    private func record(_ result: MatchResult, setup: MatchSetup?, show: Bool) {
        guard let item = career.pendingFixture else { return }
        if let setup, !ManagerSession.matches(setup, career) { return }
        busy = ManagerBusy(kind: .recording)
        let start = career
        Task.detached(priority: .userInitiated) { [weak self] in
            var working = start
            let merged = setup.map { ManagerSession.withEarlierGoals(result, setup: $0, career: working) } ?? result
            let settled = ManagerSession.settle(merged, in: &working)
            let finished = working
            await MainActor.run { [weak self] in self?.finishRecord(finished, settled, item: item, show: show) }
        }
    }

    private func finishRecord(_ finished: ManagerCareer, _ settled: MatchResult?, item: SeasonFixture, show: Bool) {
        busy = nil
        guard let settled else { return }
        lastPlayed = played(settled, item: item, in: career)
        career = finished
        // A snapshot of this fixture left from an earlier launch must not be resumed into the next one.
        if hasInterruptedMatch { model?.clearInterruptedMatch() }
        save()
        if career.status == .sacked { tab = .home }
        if show { sheet = .result }
    }

    // MARK: Recording rules shared with a match resumed outside the hub

    /// True when the set-up is the career's pending fixture, so that its result belongs to it.
    static func matches(_ setup: MatchSetup, _ career: ManagerCareer) -> Bool {
        guard let item = career.pendingFixture else { return false }
        return setup.home.clubID == item.fixture.home && setup.away.clubID == item.fixture.away
    }

    /// Records a result; a knockout tie left level without a shootout is settled on penalties first.
    static func settle(_ result: MatchResult, in career: inout ManagerCareer) -> MatchResult? {
        if career.recordPendingResult(result) { return result }
        let settled = career.settledOnPenalties(result)
        return career.recordPendingResult(settled) ? settled : nil
    }

    static func earlyGoals(of simulated: MatchResult) -> [GoalRecord] {
        simulated.goals.filter { $0.minute <= keyMomentsMinute }
    }

    /// A match that started in the 75th minute only knows what happened from there on. The simulation
    /// that gave it its starting score is repeatable, so the goals scored before are put back in:
    /// scorers and minutes count for the players as in any other match.
    static func withEarlierGoals(_ result: MatchResult, setup: MatchSetup, career: ManagerCareer) -> MatchResult {
        guard let scenario = setup.scenario, scenario.minute == keyMomentsMinute, !scenario.startWithShootout,
              let simulated = career.simulatePendingFixture() else { return result }
        let early = earlyGoals(of: simulated)
        guard early.filter({ $0.team == 0 }).count == scenario.homeGoals, early.filter({ $0.team == 1 }).count == scenario.awayGoals else {
            return result
        }
        var merged = result
        merged.goals = early + result.goals
        let starters = Set(setup.home.starters.map(\.id) + setup.away.starters.map(\.id))
        for i in merged.lines.indices {
            let line = merged.lines[i]
            if line.played && starters.contains(line.playerID) { merged.lines[i].stats.minutes += Double(keyMomentsMinute) }
            for goal in early where goal.team == line.team {
                if !goal.ownGoal && goal.scorerID == line.playerID { merged.lines[i].stats.goals += 1 }
                if goal.assistID == line.playerID { merged.lines[i].stats.assists += 1 }
            }
        }
        return merged
    }

    // MARK: Shortcuts used from several screens

    /// Opens talks over a player and shows them, or returns why they cannot start.
    func negotiate(playerID: Int, loan: Bool = false) -> TransferError? {
        switch change({ $0.openNegotiation(playerID: playerID, loan: loan) }) {
        case .success(let talks):
            sheet = .negotiation(talks.id)
            return nil
        case .failure(let error):
            return error
        }
    }
}

/// The three manager saves as the list shows them, and the way into a career.
@Observable
final class ManagerSaveShelf {
    enum Problem: Hashable {
        case unreadable(slot: Int)
        /// Written by a later version of the game.
        case newerVersion(slot: Int)
        case startFailed
        case saveFailed
    }

    private(set) var slots: [SlotSummary] = []
    /// The slot being loaded, created or written, if any. Nothing else may touch the saves meanwhile.
    private(set) var workingSlot: Int?
    var problem: Problem?
    @ObservationIgnored private let saves: SaveStore

    init(saves: SaveStore) {
        self.saves = saves
    }

    private var kind: String { ManagerCareer.saveKind }

    /// Reads the headers again. Off the main thread: each one means parsing a whole save.
    func refresh() async {
        let saves = self.saves, kind = self.kind
        slots = await Task.detached(priority: .userInitiated) { saves.summaries(kind: kind) }.value
    }

    func update(slot: Int, header: SaveHeader) {
        guard let i = slots.firstIndex(where: { $0.slot == slot }) else { return }
        slots[i].state = .ready(header)
    }

    /// The save written last, which is the one "Continue" opens.
    var latest: (slot: Int, header: SaveHeader)? {
        var best: (slot: Int, header: SaveHeader)?
        for entry in slots {
            guard case .ready(let header) = entry.state else { continue }
            if best == nil || header.savedAt > (best?.header.savedAt ?? header.savedAt) { best = (entry.slot, header) }
        }
        return best
    }

    func continueItem(model: AppModel) -> ContinueItem? {
        guard let latest else { return nil }
        let summary = latest.header.summary
        let detail = [summary["club"], summary["manager"]].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · ")
        return ContinueItem(id: "manager", icon: Route.managerSaves.icon, title: model.language.t("mgr.continue"), detail: detail) { [weak self, weak model] in
            guard let self, let model else { return }
            model.router.open(.managerSaves)
            if model.managerSession?.slot != latest.slot {
                model.managerSession = nil
                self.open(latest.slot, model: model)
            }
        }
    }

    func open(_ slot: Int, model: AppModel) {
        guard workingSlot == nil else { return }
        workingSlot = slot
        problem = nil
        let saves = self.saves, kind = self.kind
        Task.detached(priority: .userInitiated) { [weak self] in
            let outcome = saves.load(ManagerCareer.self, kind: kind, slot: slot)
            let list = saves.summaries(kind: kind)
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.slots = list
                self.workingSlot = nil
                switch outcome {
                case .loaded(let career, _):
                    model.managerSession = ManagerSession(career: career, slot: slot, model: model)
                case .recoveredFromBackup(let career, _):
                    model.managerSession = ManagerSession(career: career, slot: slot, model: model, notice: .recovered)
                case .unreadable(let error):
                    // The file stays where it is. Only the user can decide to delete it.
                    if case .newerVersion = error { self.problem = .newerVersion(slot: slot) } else { self.problem = .unreadable(slot: slot) }
                case .missing:
                    break
                }
            }
        }
    }

    /// Builds a new career away from the main thread (the world is generated on the way) and opens it.
    func create(slot: Int, model: AppModel, make: @escaping () -> ManagerCareer?) {
        guard workingSlot == nil else { return }
        workingSlot = slot
        problem = nil
        Task.detached(priority: .userInitiated) { [weak self] in
            let career = make()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.workingSlot = nil
                guard let career else {
                    self.problem = .startFailed
                    return
                }
                let session = ManagerSession(career: career, slot: slot, model: model)
                session.save()
                model.managerSession = session
            }
        }
    }

    func delete(_ slot: Int, model: AppModel) {
        guard workingSlot == nil else { return }
        model.clearInterruptedMatch { $0 == .manager(slot: slot) }
        try? saves.delete(kind: kind, slot: slot)
        if case .unreadable(let other) = problem, other == slot { problem = nil }
        if case .newerVersion(let other) = problem, other == slot { problem = nil }
        Task { await refresh() }
    }

    /// A career match that was interrupted and then finished from the main menu, with no career open:
    /// the career is loaded from its slot, given the result and saved again.
    func recordResumed(_ result: MatchResult, setup: MatchSetup, slot: Int, accepted: @escaping () -> Void, rejected: @escaping () -> Void) {
        workingSlot = slot
        let saves = self.saves, kind = self.kind
        Task.detached(priority: .userInitiated) { [weak self] in
            var failed = false
            var recorded = false
            if var career = saves.load(ManagerCareer.self, kind: kind, slot: slot).payload, ManagerSession.matches(setup, career) {
                let merged = ManagerSession.withEarlierGoals(result, setup: setup, career: career)
                if ManagerSession.settle(merged, in: &career) != nil {
                    do {
                        try saves.save(career, kind: kind, slot: slot, summary: ManagerSession.summary(of: career))
                        recorded = true
                    } catch {
                        failed = true
                    }
                }
            }
            let counts = recorded
            let list = saves.summaries(kind: kind)
            let problem: Problem? = failed ? .saveFailed : nil
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.slots = list
                self.workingSlot = nil
                if let problem { self.problem = problem }
                if counts { accepted() } else if problem == nil { rejected() }
            }
        }
    }

    #if DEBUG
    /// Opens a career without any tapping, for interface tests and screenshots: the one in the first slot,
    /// or a new one when the slot is empty, optionally moved on by a number of simulated match days.
    func openDemo(model: AppModel) {
        guard workingSlot == nil else { return }
        workingSlot = 0
        let saves = self.saves, kind = self.kind
        let matchDays = model.options.managerAdvance
        let tab = model.options.managerTab.flatMap(ManagerTab.init(rawValue:))
        Task.detached(priority: .userInitiated) { [weak self] in
            var career = saves.load(ManagerCareer.self, kind: kind, slot: 0).payload ?? ManagerCareer.start(managerName: "Demo", clubID: 20)
            for _ in 0..<max(0, matchDays) {
                guard var next = career else { break }
                if next.advanceToNextMatch().stop == .matchDay, let result = next.simulatePendingFixture() {
                    _ = ManagerSession.settle(result, in: &next)
                }
                career = next
            }
            let made = career
            await MainActor.run { [weak self] in
                self?.workingSlot = nil
                guard let made else { return }
                let session = ManagerSession(career: made, slot: 0, model: model)
                if let tab { session.tab = tab }
                session.save()
                model.managerSession = session
                model.router.open(.managerSaves)
            }
        }
    }
    #endif
}
