import Foundation

/// Applies a finished match to whatever it was part of: records, a competition, a career.
final class MatchCompletion {
    func handle(_ result: MatchResult, context: MatchPurpose, setup: MatchSetup, model: AppModel) {
        guard let world = model.world else { return }
        let userTeam = setup.controllers.first?.team
        switch context {
        case .competition(let fixture):
            let before = model.competitions.current?.competition
            guard model.competitions.record(result, fixtureID: fixture, home: setup.home.clubID, away: setup.away.clubID) else {
                model.resultNotRecorded = true
                return
            }
            // The other matches of the round are played out once the user's own are done.
            if let competition = model.competitions.current?.competition, !competition.nextFixtures.contains(where: { competition.isHuman($0) }) {
                model.competitions.simulateRound(world: world, includingHuman: false)
            }
            let after = model.competitions.current?.competition
            let isFinal = before?.fixture(fixture).map { before?.fixtures(inRound: $0.round).count == 1 && $0.tie >= 0 } ?? false
            let champion = after?.championID ?? -1
            let won = before?.isFinished == false && champion >= 0 && after?.humanTeams.contains(champion) == true
            record(result, mode: .competition, setup: setup, userTeam: userTeam, isFinal: isFinal, trophyWon: won, model: model)
        case .quick:
            record(result, mode: .quickMatch, setup: setup, userTeam: userTeam, model: model)
        case .shootout:
            record(result, mode: .shootout, setup: setup, userTeam: userTeam, model: model)
        case .daily(let year, let month, let day):
            record(result, mode: .dailyChallenge, setup: setup, userTeam: userTeam, model: model)
            let date = DateComponents(year: year, month: month, day: day)
            if DailyChallenge.make(for: date, world: world).isWon(result) {
                model.profile.update { $0.completeDaily(date: date) }
            }
        case .scenario(let name):
            record(result, mode: .dailyChallenge, setup: setup, userTeam: userTeam, model: model)
            if let kind = DailyScenarioKind(rawValue: name), DailyChallenge.classic(kind, world: world).isWon(result) {
                model.profile.update { $0.completeScenario(kind, stars: DailyChallenge.stars(for: setup.difficulty)) }
            }
        case .player(let slot):
            model.completePlayerMatch(result, slot: slot, setup: setup)
        case .trial:
            model.playerDraft?.finishTrial(result, setup: setup)
        case .manager(let slot):
            // The all-time numbers only take a match the career itself accepted.
            let counted = { [weak model] in
                guard let model else { return }
                self.record(result, mode: .managerCareer, setup: setup, userTeam: userTeam, model: model)
            }
            // With the career open the session records the result; after a relaunch it may not be loaded.
            if let session = model.managerSession, session.slot == slot {
                if ManagerSession.matches(setup, session.career) { counted() } else { model.resultNotRecorded = true }
                session.recordPlayed(result, setup: setup)
            } else {
                model.managerShelf.recordResumed(result, setup: setup, slot: slot, accepted: counted) { [weak model] in
                    model?.resultNotRecorded = true
                }
            }
        case .demo:
            break
        }
    }

    /// Adds a match outside the careers to the all-time numbers, with the boots the user has on.
    func record(_ result: MatchResult, mode: MatchMode, setup: MatchSetup, userTeam: Int?, isFinal: Bool = false, trophyWon: Bool = false,
                model: AppModel) {
        let opponent = userTeam.map { $0 == 0 ? setup.away.name : setup.home.name } ?? ""
        let context = MatchContext(mode: mode, difficulty: setup.difficulty, scenario: setup.scenario, opponentName: opponent,
                                   isFinal: isFinal, trophyWon: trophyWon)
        model.profile.update {
            $0.record(match: result, userTeam: userTeam, userPlayerID: nil, bootID: userTeam == nil ? nil : $0.equippedBoot, context: context)
        }
    }
}
