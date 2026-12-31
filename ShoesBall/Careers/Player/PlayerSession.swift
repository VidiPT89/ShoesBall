import Foundation
import Observation
import os

/// The sections of the career hub.
enum PlayerTab: String, CaseIterable, Identifiable {
    case home, training, skills, career, book, club, boots

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .training: return "figure.run"
        case .skills: return "point.3.connected.trianglepath.dotted"
        case .career: return "doc.text.fill"
        case .book: return "book.fill"
        case .club: return "shield.lefthalf.filled"
        case .boots: return "shoe.2.fill"
        }
    }
}

/// Something about the save file the user has to be told.
enum PlayerSaveNotice: String, Identifiable {
    /// The save was damaged and the one before it was loaded.
    case recovered
    /// The last change could not be written to disk.
    case saveFailed

    var id: String { rawValue }
}

/// What a club answered when asked for better terms.
struct PlayerOfferAnswer: Hashable {
    var club: String
    var reply: PlayerOfferReply
}

extension CareerMoment: Identifiable {
    // Each kind happens once in a career.
    var id: String { kind.rawValue }
}

extension PlayerSeasonReview: Identifiable {
    var id: Int { entry.seasonYear }
}

/// What the slots screen and the main menu know about the three player saves, without loading them.
@Observable
final class PlayerSlotIndex {
    private(set) var slots: [SlotSummary] = []
    private(set) var isLoaded = false
    /// A slot the main menu asked for: the slots screen opens it as soon as it appears.
    @ObservationIgnored var openOnArrival: Int?
    @ObservationIgnored private let saves: SaveStore

    init(saves: SaveStore) {
        self.saves = saves
        refresh()
    }

    /// Reads the three envelopes again. They hold a whole world each, so this never runs on the main thread.
    func refresh() {
        let saves = self.saves
        Task.detached(priority: .userInitiated) {
            let list = saves.summaries(kind: PlayerCareer.saveKind)
            await MainActor.run {
                self.slots = list
                self.isLoaded = true
            }
        }
    }

    /// Notes a save that has just been written, so that the list is right without reading the file back.
    func saved(slot: Int, summary: [String: String], at date: Date) {
        guard let i = slots.firstIndex(where: { $0.slot == slot }) else { return }
        let header = SaveHeader(version: saves.currentVersion, kind: PlayerCareer.saveKind, savedAt: date, summary: summary)
        slots[i].state = .ready(header)
    }

    func delete(slot: Int) {
        try? saves.delete(kind: PlayerCareer.saveKind, slot: slot)
        refresh()
    }

    /// The save written last, for "Continue" on the main menu.
    var latest: (slot: Int, header: SaveHeader)? {
        slots.compactMap { entry -> (slot: Int, header: SaveHeader)? in
            if case .ready(let header) = entry.state { return (entry.slot, header) }
            return nil
        }
        .max { $0.header.savedAt < $1.header.savedAt }
    }
}

/// One open player career: the career itself, what the hub is showing, and the autosave.
/// It outlives the hub's views, which are rebuilt every time a match is played.
@Observable
final class PlayerSession {
    let slot: Int
    private(set) var career: PlayerCareer
    var tab: PlayerTab = .home
    /// The calendar is moving or a match is being simulated.
    private(set) var isBusy = false
    var notice: PlayerSaveNotice?
    /// Milestones waiting for their card, oldest first.
    private(set) var moments: [CareerMoment] = []
    /// The season that has just closed, until its review is dismissed.
    var review: PlayerSeasonReview?
    private(set) var trainingResult: PlayerTrainingResult?
    private(set) var offerAnswer: PlayerOfferAnswer?
    var showsRetrospective = false
    /// The manager slot the retired footballer's new career was written to. Kept in the save, so the offer is made once.
    var managerSlot: Int? {
        get { career.managerSlot }
        set {
            career.managerSlot = newValue
            save()
        }
    }

    @ObservationIgnored private let saves: SaveStore
    @ObservationIgnored private let profile: ProfileStore
    @ObservationIgnored private let index: PlayerSlotIndex
    @ObservationIgnored private let writer = DispatchQueue(label: "dev.ividi.ShoesBall.player-save", qos: .utility)
    /// Number of the newest state handed to the writer. Older ones still waiting are skipped.
    @ObservationIgnored private let newest = OSAllocatedUnfairLock(initialState: 0)

    init(career: PlayerCareer, slot: Int, model: AppModel, recovered: Bool = false) {
        self.career = career
        self.slot = slot
        saves = model.saves
        profile = model.profile
        index = model.playerSlots
        notice = recovered ? .recovered : nil
        collectMoments()
    }

    // MARK: Reading

    var player: Player? { career.player }
    var world: World { career.world }

    func clubName(_ id: Int) -> String { career.world.club(id)?.name ?? "" }

    // MARK: Saving

    /// Writes the career as it is now. Encoding a whole world takes a moment, so it happens on a queue of its own;
    /// when several states pile up only the newest is written.
    func save() {
        let snapshot = career
        let summary = career.saveSummary
        let number = newest.withLock { value -> Int in
            value += 1
            return value
        }
        let saves = self.saves, slot = self.slot, newest = self.newest, index = self.index
        writer.async { [weak self] in
            guard newest.withLock({ $0 }) == number else { return }
            let date = Date()
            let written = (try? saves.save(snapshot, kind: PlayerCareer.saveKind, slot: slot, summary: summary, savedAt: date)) != nil
            DispatchQueue.main.async {
                // The list of saves hears about the write even when the career has been closed meanwhile.
                if written { index.saved(slot: slot, summary: summary, at: date) }
                guard let self else { return }
                if written {
                    if self.notice == .saveFailed { self.notice = nil }
                } else {
                    self.notice = .saveFailed
                }
            }
        }
    }

    private func collectMoments() {
        moments += career.takeNewMoments()
    }

    func dismissMoment() {
        if !moments.isEmpty { moments.removeFirst() }
    }

    // MARK: Calendar

    /// Moves the calendar by a day, or on to the next fixture. Runs off the main thread: a day simulates every
    /// other match of the world.
    func advance(toNextMatch: Bool) {
        guard !isBusy, !career.retired else { return }
        isBusy = true
        let start = career
        Task.detached(priority: .userInitiated) {
            var moved = start
            let step = toNextMatch ? moved.advanceToNextMatch() : moved.advanceDay()
            let result = moved
            await MainActor.run { self.finishAdvance(result, step) }
        }
    }

    private func finishAdvance(_ moved: PlayerCareer, _ step: PlayerCareerAdvance) {
        career = moved
        isBusy = false
        if case .seasonEnded(let closed) = step {
            review = closed
            let boot = closed.entry.bootID
            profile.update { $0.recordSeasonCompleted(bootID: boot, seasonYear: closed.entry.seasonYear) }
            // Matches never report a trophy to the profile in this mode, so each one is counted here and only here.
            for _ in closed.entry.trophies { profile.update { $0.recordTrophy(bootID: boot) } }
        }
        collectMoments()
        save()
    }

    // MARK: Matches

    /// The waiting fixture for the match engine, with the user's own settings, or nil when the footballer
    /// is not in the squad and the match can only be simulated.
    func matchSetup(settings: SettingsData) -> MatchSetup? {
        guard var setup = career.matchSetupForPendingFixture(halfMinutes: settings.halfMinutes, difficulty: settings.difficulty),
              !setup.controllers.isEmpty else { return nil }
        setup.controllers[0].passAssist = settings.passAssist
        setup.controllers[0].shotAssist = settings.shotAssist
        setup.controllers[0].twoButton = settings.twoButton
        return setup
    }

    /// Stores the result of the waiting fixture, played or simulated.
    @discardableResult
    func record(_ result: MatchResult) -> PlayerMatchReport? {
        guard let report = career.recordPendingResult(result) else { return nil }
        trainingResult = nil
        collectMoments()
        save()
        return report
    }

    /// Plays the waiting fixture with the quick model and records it.
    func simulateMatch() {
        guard !isBusy, career.pending != nil else { return }
        isBusy = true
        let start = career
        Task.detached(priority: .userInitiated) {
            let result = start.simulatePendingFixture()
            await MainActor.run {
                self.isBusy = false
                if let result { self.record(result) }
            }
        }
    }

    // MARK: Training and skills

    func train(_ focus: PlayerTrainingFocus) {
        guard let result = career.train(focus) else { return }
        trainingResult = result
        save()
    }

    /// A training session spent on the pitch: the drill that suits his position, played by the footballer himself.
    func playDrill(model: AppModel) {
        guard let player else { return }
        let kind: DrillKind
        switch player.position.line {
        case .goalkeeper: kind = .goalkeeper
        case .defence: kind = .defending
        case .midfield: kind = .passing
        case .attack: kind = .shooting
        }
        model.practise(kind.practice, player: player, team: world.matchTeam(for: player.clubID)) { [weak self] score in
            guard let self else { return }
            model.profile.update { $0.recordDrill(kind.rawValue, score: score) }
            guard let result = self.career.applyDrillResult(score: score, drillID: kind.rawValue) else { return }
            self.trainingResult = result
            self.save()
        }
    }

    @discardableResult
    func unlockSkill(_ id: String) -> Bool {
        guard career.unlockSkill(id) else { return false }
        save()
        return true
    }

    func equipBoot(_ id: Int) {
        career.equipBoot(id)
        save()
    }

    // MARK: Life off the pitch

    func askForMore(_ offer: PlayerCareerOffer) {
        let reply = career.askForMore(offer.id)
        offerAnswer = PlayerOfferAnswer(club: clubName(offer.clubID), reply: reply)
        save()
    }

    func reject(_ offer: PlayerCareerOffer) {
        career.rejectOffer(offer.id)
        offerAnswer = nil
        save()
    }

    @discardableResult
    func accept(_ offer: PlayerCareerOffer) -> Bool {
        guard career.acceptOffer(offer.id) else { return false }
        offerAnswer = nil
        collectMoments()
        save()
        return true
    }

    func respondToCaptaincy(accept: Bool) {
        career.respondToCaptaincy(accept: accept)
        collectMoments()
        save()
    }

    func retire() {
        guard career.retire() != nil else { return }
        collectMoments()
        showsRetrospective = true
        save()
    }
}

// MARK: - The app's side of a player career

extension AppModel {
    /// The session of a slot, loaded from disk when it is not the one in memory. This is what happens
    /// when a career match that was interrupted is picked up again from the main menu.
    func playerSession(slot: Int) -> PlayerSession? {
        if let open = playerSession, open.slot == slot { return open }
        switch saves.load(PlayerCareer.self, kind: PlayerCareer.saveKind, slot: slot) {
        case .loaded(let career, _):
            playerSession = PlayerSession(career: career, slot: slot, model: self)
        case .recoveredFromBackup(let career, _):
            playerSession = PlayerSession(career: career, slot: slot, model: self, recovered: true)
        case .missing, .unreadable:
            return nil
        }
        return playerSession
    }

    /// True while a match of this slot's career is waiting to be picked up again.
    func hasInterruptedPlayerMatch(slot: Int) -> Bool {
        interruptedMatch?.context == .player(slot: slot)
    }

    /// Applies a match the user has just played as his footballer to the career and to the profile.
    func completePlayerMatch(_ result: MatchResult, slot: Int, setup: MatchSetup) {
        guard let session = playerSession(slot: slot), let pending = session.career.pending,
              // A snapshot of a fixture the career has since moved past must not be recorded as another match.
              session.career.matchSetupForPendingFixture()?.seed == setup.seed else {
            resultNotRecorded = true
            return
        }
        let playerID = session.career.playerID
        let boot = session.player?.boot
        let opponent = pending.userTeam == 0 ? setup.away.name : setup.home.name
        guard let report = session.record(result) else { return }
        if report.played {
            let context = MatchContext(mode: .playerCareer, difficulty: setup.difficulty, opponentName: opponent, isFinal: pending.isFinal)
            profile.update {
                $0.record(match: result, userTeam: pending.userTeam, userPlayerID: playerID, bootID: boot, context: context)
            }
        }
        session.tab = .home
        if router.current != .playerSaves { router.open(.playerSaves) }
    }

    func playerContinueItem() -> ContinueItem? {
        guard let latest = playerSlots.latest else { return nil }
        let summary = latest.header.summary
        let detail = [summary["name"], summary["club"]].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        return ContinueItem(id: "player", icon: "figure.soccer", title: language.t("plr.continue"), detail: detail) { [weak self] in
            guard let self else { return }
            if self.playerSession?.slot != latest.slot {
                self.playerSession = nil
                self.playerSlots.openOnArrival = latest.slot
            }
            self.router.open(.playerSaves)
        }
    }

    #if DEBUG
    /// `-playerDemo`: opens the hub on a career in slot 0, creating one with fixed values when the slot is empty.
    /// `-playerAdvance <n>` simulates that many matches first and `-playerTab <name>` chooses the section.
    func openPlayerDemo() -> Bool {
        guard options.playerDemo, let world else { return false }
        if playerSession(slot: 0) == nil {
            let creation = PlayerCreation(firstName: "Tomé", lastName: "Calisto", nationID: world.nations.first?.id ?? 0, foot: .left,
                                          position: .st, heightCm: 183, archetype: .poacher, shirtNumber: 37)
            playerSession = PlayerSession(career: PlayerCareer.start(creation, seed: 11, world: world), slot: 0, model: self)
        }
        guard let session = playerSession else { return false }
        // With a section asked for, the cards of the simulated matches would only stand in the way of it.
        session.simulateForDemo(matches: options.playerAdvance, showMoments: options.playerTab == nil)
        if let tab = options.playerTab.flatMap(PlayerTab.init(rawValue:)) { session.tab = tab }
        router.open(.playerSaves)
        return true
    }
    #endif
}

#if DEBUG
extension PlayerSession {
    /// Plays a number of fixtures the quick way, for screenshots of a career that is under way.
    func simulateForDemo(matches: Int, showMoments: Bool) {
        var played = 0
        while played < matches {
            guard case .match = career.advanceToNextMatch(), let result = career.simulatePendingFixture(),
                  career.recordPendingResult(result) != nil else { break }
            played += 1
        }
        let fresh = career.takeNewMoments()
        if showMoments { moments += fresh }
        save()
    }
}
#endif
