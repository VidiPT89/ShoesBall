import Foundation

struct PressAnswer: Codable, Hashable {
    var key: String
    /// Change to the morale of everybody in the squad.
    var squadMorale: Int
    /// Change to the morale of the player the question is about, if there is one.
    var playerMorale: Int
    var boardConfidence: Int

    init(_ key: String, squad: Int = 0, player: Int = 0, board: Int = 0) {
        self.key = key
        squadMorale = squad
        playerMorale = player
        boardConfidence = board
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        key = try c.value(.key, "")
        squadMorale = try c.value(.squadMorale, 0)
        playerMorale = try c.value(.playerMorale, 0)
        boardConfidence = try c.value(.boardConfidence, 0)
    }
}

struct PressConference: Codable, Hashable, Identifiable {
    var id: Int
    var afterMatch: Bool
    var questionKey: String
    var arguments: [String]
    /// The player the question is about, -1 when it is about the team.
    var playerID: Int
    var answers: [PressAnswer]

    init(id: Int, afterMatch: Bool, questionKey: String, arguments: [String], playerID: Int = -1, answers: [PressAnswer]) {
        self.id = id
        self.afterMatch = afterMatch
        self.questionKey = questionKey
        self.arguments = arguments
        self.playerID = playerID
        self.answers = answers
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, 0)
        afterMatch = try c.value(.afterMatch, false)
        questionKey = try c.value(.questionKey, "")
        arguments = try c.value(.arguments, [])
        playerID = try c.value(.playerID, -1)
        answers = try c.value(.answers, [])
    }
}

extension ManagerCareer {
    private mutating func call(_ question: PressConference) {
        var conference = question
        conference.id = market.takeID()
        pendingPress = conference
        post(.press, title: "mc.inbox.press.title", body: conference.questionKey, conference.arguments,
             action: InboxAction(.pressConference, conference.id))
    }

    /// The day before a match that matters, the press wants a word.
    mutating func preparePressBeforeMatch() {
        guard status == .employed, let next = season.nextFixture(forClub: clubID), next.day == season.day + 1 else { return }
        let opponentID = next.fixture.home == clubID ? next.fixture.away : next.fixture.home
        guard let opponent = world.club(opponentID) else { return }
        let competition = world.competitionName(next.slot)
        if club.rivalID == opponentID {
            call(PressConference(id: 0, afterMatch: false, questionKey: "mc.press.rival.q", arguments: [opponent.name], answers: [
                PressAnswer("mc.press.rival.bold", squad: 3, board: 1),
                PressAnswer("mc.press.rival.respect", squad: 1),
                PressAnswer("mc.press.rival.calm", squad: -1, board: 1),
            ]))
        } else if next.fixture.tie >= 0 && next.fixture.round >= (season.competition(next.slot)?.roundCount ?? 99) - 2 {
            call(PressConference(id: 0, afterMatch: false, questionKey: "mc.press.final.q", arguments: [competition, opponent.name], answers: [
                PressAnswer("mc.press.final.win", squad: 3, board: -1),
                PressAnswer("mc.press.final.enjoy", squad: 2),
                PressAnswer("mc.press.final.pressure", squad: -2, board: 2),
            ]))
        } else if opponent.reputation >= club.reputation + 12 {
            call(PressConference(id: 0, afterMatch: false, questionKey: "mc.press.underdog.q", arguments: [opponent.name], answers: [
                PressAnswer("mc.press.underdog.believe", squad: 3),
                PressAnswer("mc.press.underdog.realistic", squad: -1, board: 1),
                PressAnswer("mc.press.underdog.nothing", squad: 1),
            ]))
        } else if let star = squad.filter({ $0.isAvailable && $0.season.appearances >= 5 })
                    .max(by: { ($0.form, -$0.id) < ($1.form, -$1.id) }), star.form >= 72, random.chance(0.25) {
            call(PressConference(id: 0, afterMatch: false, questionKey: "mc.press.star.q", arguments: [star.fullName, opponent.name],
                                 playerID: star.id, answers: [
                PressAnswer("mc.press.star.praise", player: 5),
                PressAnswer("mc.press.star.team", squad: 2, player: -1),
                PressAnswer("mc.press.star.more", player: -4, board: 1),
            ]))
        }
    }

    /// After a result that people will talk about.
    mutating func preparePressAfterMatch(outcome: Int, margin: Int, opponentID: Int, isRival: Bool, knockout: Bool,
                                         result: MatchResult, team: Int) {
        guard status == .employed, let opponent = world.club(opponentID) else { return }
        let losses = record.recent.reversed().prefix { $0 < 0 }.count
        if outcome < 0 && losses >= 3 {
            call(PressConference(id: 0, afterMatch: true, questionKey: "mc.press.slump.q", arguments: [String(losses)], answers: [
                PressAnswer("mc.press.slump.mine", squad: 3, board: -2),
                PressAnswer("mc.press.slump.players", squad: -5, board: 1),
                PressAnswer("mc.press.slump.turn", squad: 1),
            ]))
        } else if outcome < 0 && margin <= -3 {
            call(PressConference(id: 0, afterMatch: true, questionKey: "mc.press.heavy.q", arguments: [opponent.name], answers: [
                PressAnswer("mc.press.heavy.sorry", squad: 1, board: 1),
                PressAnswer("mc.press.heavy.angry", squad: -4, board: 1),
                PressAnswer("mc.press.heavy.oneoff", squad: 2, board: -1),
            ]))
        } else if outcome > 0 && (margin >= 3 || isRival || (knockout && opponent.reputation > club.reputation + 8)) {
            let best = result.lines.filter { $0.team == team && $0.played }.max { ($0.stats.rating, -$0.playerID) < ($1.stats.rating, -$1.playerID) }
            if let best, world.player(best.playerID)?.clubID == clubID {
                call(PressConference(id: 0, afterMatch: true, questionKey: "mc.press.win.q", arguments: [best.name, opponent.name],
                                     playerID: best.playerID, answers: [
                    PressAnswer("mc.press.win.player", player: 6),
                    PressAnswer("mc.press.win.group", squad: 3),
                    PressAnswer("mc.press.win.feet", squad: -1, board: 2),
                ]))
            }
        }
    }

    /// Gives one of the three answers of the conference under way and applies what it causes.
    @discardableResult
    mutating func answerPress(_ index: Int) -> PressAnswer? {
        guard let conference = pendingPress, conference.answers.indices.contains(index) else { return nil }
        let answer = conference.answers[index]
        pendingPress = nil
        if answer.squadMorale != 0 {
            for id in world.playerIDs(of: clubID) {
                world.updatePlayer(id) { $0.morale = clamp($0.morale + answer.squadMorale, 0, 100) }
            }
        }
        if answer.playerMorale != 0, world.player(conference.playerID)?.clubID == clubID {
            world.updatePlayer(conference.playerID) { $0.morale = clamp($0.morale + answer.playerMorale, 0, 100) }
        }
        if answer.boardConfidence != 0 { changeConfidence(by: answer.boardConfidence) }
        return answer
    }

    /// Sends the journalists away without a word.
    mutating func skipPress() {
        pendingPress = nil
    }
}
