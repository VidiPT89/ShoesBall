import Foundation

/// Chooses a line of written commentary for what has just happened, in the language the app is set to.
final class MatchCommentator: Commentator {
    /// How many variants the string catalogue holds for each kind of remark.
    static let counts: [String: Int] = [
        "kickoff": 8, "secondHalf": 6, "extraTime": 5, "goal": 24, "goalLate": 8, "goalEqualiser": 8, "goalLead": 8, "ownGoal": 6,
        "penaltyGoal": 6, "shotSaved": 20, "greatSave": 10, "shotWide": 18, "nearMiss": 10, "post": 10, "corner": 10, "foul": 14,
        "yellow": 10, "secondYellow": 5, "red": 8, "offside": 10, "penaltyGiven": 8, "freeKick": 8, "tackle": 12, "skill": 8,
        "substitution": 8, "injury": 6, "added": 6, "halfTime": 8, "fullTimeWin": 8, "fullTimeDraw": 6, "filler": 16,
        "shootoutStart": 5, "shootoutScored": 8, "shootoutMissed": 8, "shootoutWon": 6,
    ]

    private let lang: LanguageManager
    private var random: SeededRandom
    private var recent: [String: [Int]] = [:]
    private var lastTick = -10_000
    private var lastFillerTick = 0
    private var pendingShot: (player: Int, onTarget: Bool)?

    init(lang: LanguageManager, seed: UInt64) {
        self.lang = lang
        random = SeededRandom(seed: seed ^ 0xC0FFEE)
    }

    /// Picks a variant that has not been heard lately.
    private func pick(_ category: String) -> String? {
        guard let count = MatchCommentator.counts[category], count > 0 else { return nil }
        var used = recent[category] ?? []
        var choice = random.int(1...count)
        var attempts = 0
        while used.contains(choice), attempts < 12 {
            choice = random.int(1...count)
            attempts += 1
        }
        used.append(choice)
        if used.count > max(1, count / 2) { used.removeFirst() }
        recent[category] = used
        let key = "c.\(category).\(choice)"
        return lang.has(key) ? lang.t(key) : nil
    }

    private func fill(_ category: String, state: MatchState, player: Int? = nil, team: Int? = nil, minute: Int? = nil) -> String? {
        guard var line = pick(category) else { return nil }
        let side = team ?? player.map { state.players[$0].team }
        if let player { line = line.replacingOccurrences(of: "{player}", with: state.players[player].name) }
        if let side {
            line = line.replacingOccurrences(of: "{team}", with: state.teams[side].name)
            line = line.replacingOccurrences(of: "{opponent}", with: state.teams[1 - side].name)
        }
        line = line.replacingOccurrences(of: "{minute}", with: "\(minute ?? state.minute)")
        // A token the event could not fill would read badly: say nothing instead.
        return line.contains("{") ? nil : line
    }

    func line(for event: MatchEvent, state: MatchState) -> String? {
        let important: Bool
        var line: String?
        switch event {
        case .periodStarted(let kind):
            important = true
            switch kind {
            case .firstHalf: line = fill("kickoff", state: state, team: state.kickoffTeam)
            case .secondHalf: line = fill("secondHalf", state: state)
            case .extraFirst: line = fill("extraTime", state: state)
            case .extraSecond: line = nil
            case .shootout: line = fill("shootoutStart", state: state)
            }
        case .goal(let team, let scorer, _, let ownGoal, let minute):
            important = true
            let mine = state.score(team), theirs = state.score(1 - team)
            if ownGoal {
                line = fill("ownGoal", state: state, player: scorer, minute: minute)
            } else if state.goals.last?.penalty == true {
                line = fill("penaltyGoal", state: state, player: scorer, team: team, minute: minute)
            } else if minute >= 80, random.chance(0.6) {
                line = fill("goalLate", state: state, player: scorer, team: team, minute: minute)
            } else if mine == theirs, random.chance(0.6) {
                line = fill("goalEqualiser", state: state, player: scorer, team: team, minute: minute)
            } else if mine == theirs + 1, random.chance(0.5) {
                line = fill("goalLead", state: state, player: scorer, team: team, minute: minute)
            } else {
                line = fill("goal", state: state, player: scorer, team: team, minute: minute)
            }
        case .shot(let player, _, let onTarget):
            important = false
            if !onTarget { line = fill("shotWide", state: state, player: player) }
        case .save(let keeper, let difficulty, _):
            important = false
            if difficulty > 0.6 {
                line = fill("greatSave", state: state, player: keeper)
            } else if let shooter = state.shots.last?.player {
                line = fill("shotSaved", state: state, player: shooter)
            }
        case .nearMiss(let team):
            important = false
            line = fill("nearMiss", state: state, team: team)
        case .post:
            important = true
            line = fill("post", state: state)
        case .restart(let kind, let team):
            important = kind == .penalty
            switch kind {
            case .corner: line = fill("corner", state: state, team: team)
            case .penalty: line = state.shootout == nil ? fill("penaltyGiven", state: state, team: team) : nil
            case .freeKick:
                let goal = Vec2(Pitch.halfLength * state.direction(of: team), 0)
                if let spot = state.restart?.spot, spot.distance(to: goal) < 30 { line = fill("freeKick", state: state, team: team) }
            default: line = nil
            }
        case .foul(let by, _, let severity):
            important = false
            if severity > 0.25 { line = fill("foul", state: state, player: by) }
        case .card(let player, let kind):
            important = true
            line = fill(kind == .yellow ? "yellow" : (kind == .secondYellow ? "secondYellow" : "red"), state: state, player: player)
        case .offside(let player, _):
            important = false
            line = fill("offside", state: state, player: player)
        case .tackle(let player, let won, _):
            important = false
            if won, random.chance(0.3) { line = fill("tackle", state: state, player: player) }
        case .skill(let player, _):
            important = false
            if random.chance(0.6) { line = fill("skill", state: state, player: player) }
        case .substitution(_, _, let on):
            important = true
            line = fill("substitution", state: state, player: on)
        case .injury(let player):
            important = true
            line = fill("injury", state: state, player: player)
        case .added(let minutes):
            important = true
            line = fill("added", state: state, minute: minutes)
        case .halfTime:
            important = true
            line = fill("halfTime", state: state)
        case .fullTime:
            important = true
            let h = state.score(0), a = state.score(1)
            line = h == a ? fill("fullTimeDraw", state: state) : fill("fullTimeWin", state: state, team: h > a ? 0 : 1)
        case .shootoutKick(_, let player, let scored):
            important = true
            line = fill(scored ? "shootoutScored" : "shootoutMissed", state: state, player: player)
        case .shootoutWon(let team):
            important = true
            line = fill("shootoutWon", state: state, team: team)
        case .possession:
            important = false
            // Quiet spells get a general remark now and then.
            if state.tick - lastTick > 60 * 14, state.tick - lastFillerTick > 60 * 30, state.phase == .play {
                line = fill("filler", state: state)
                if line != nil { lastFillerTick = state.tick }
            }
        default:
            return nil
        }
        guard let line else { return nil }
        // Minor remarks never talk over something that has only just been said.
        if !important, state.tick - lastTick < 60 * 3 { return nil }
        lastTick = state.tick
        return line
    }
}
