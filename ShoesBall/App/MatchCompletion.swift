import Foundation

/// Applies a finished match to whatever it was part of: records, a competition, a career.
final class MatchCompletion {
    func handle(_ result: MatchResult, context: MatchPurpose, setup: MatchSetup, model: AppModel) {
        guard let world = model.world else { return }
        switch context {
        case .competition(let fixture):
            model.competitions.record(result, fixtureID: fixture, world: world)
            // The other matches of the round are played out once the user's own are done.
            if let competition = model.competitions.current?.competition, !competition.nextFixtures.contains(where: { competition.isHuman($0) }) {
                model.competitions.simulateRound(world: world, includingHuman: false)
            }
        case .quick, .shootout, .daily, .manager, .player, .trial, .demo:
            break
        }
    }
}
