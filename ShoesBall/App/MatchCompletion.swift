import Foundation

/// Applies a finished match to whatever it was part of: records, a competition, a career.
final class MatchCompletion {
    func handle(_ result: MatchResult, context: MatchContext, setup: MatchSetup, model: AppModel) {
        switch context {
        case .quick, .shootout, .daily, .competition, .manager, .player, .trial, .demo:
            break
        }
    }
}
