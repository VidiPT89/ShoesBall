import Foundation

enum ObjectiveKind: String, Codable, CaseIterable {
    case leaguePosition, cupRound, finances, youthMinutes
}

enum ObjectiveStatus: String, Codable {
    case pending, met, failed
}

struct BoardObjective: Codable, Hashable, Identifiable {
    var id: Int
    var kind: ObjectiveKind
    /// Final position (1 = champion), cup round to reach (0 = first round, 5 = win it),
    /// balance to end the season above, or minutes to give to players of 21 or younger.
    var target: Int
    /// 1...3: how much the board cares.
    var weight: Int
    var descriptionKey: String
    var arguments: [String]
    var status: ObjectiveStatus

    init(id: Int, kind: ObjectiveKind, target: Int, weight: Int, descriptionKey: String, arguments: [String] = []) {
        self.id = id
        self.kind = kind
        self.target = target
        self.weight = weight
        self.descriptionKey = descriptionKey
        self.arguments = arguments
        status = .pending
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, 0)
        kind = try c.value(.kind, .leaguePosition)
        target = try c.value(.target, 0)
        weight = try c.value(.weight, 1)
        descriptionKey = try c.value(.descriptionKey, "")
        arguments = try c.value(.arguments, [])
        status = try c.value(.status, .pending)
    }
}

struct Board: Codable, Hashable {
    static let startingConfidence = 55
    /// Days of the season on which the board looks at the table.
    static let checkpoints = [100, 200]

    var objectives: [BoardObjective] = []
    /// 0...100. At zero the manager is dismissed.
    var confidence = Board.startingConfidence
    /// Change brought by the last match or review, for the interface to show an arrow.
    var lastChange = 0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        objectives = try c.value(.objectives, [])
        confidence = try c.value(.confidence, Board.startingConfidence)
        lastChange = try c.value(.lastChange, 0)
    }
}

struct JobOffer: Codable, Hashable, Identifiable {
    var id: Int
    var clubID: Int

    init(id: Int, clubID: Int) {
        self.id = id
        self.clubID = clubID
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, 0)
        clubID = try c.value(.clubID, -1)
    }
}

extension ManagerCareer {
    static let cupWinTarget = 5

    // MARK: Objectives

    /// What the board of this club asks for this season, from where its reputation places it.
    func makeObjectives() -> [BoardObjective] {
        let club = self.club
        var list: [BoardObjective] = []
        let division = world.clubs(inLeague: club.league, division: club.division)
            .sorted { ($0.reputation, -$0.id) > ($1.reputation, -$1.id) }
        let rank = (division.firstIndex { $0.id == club.id } ?? 6) + 1
        let name = world.competitionName(.division(league: club.league, division: club.division))

        // One place of slack below the reputation rank; nobody is asked for more than the title.
        let target = clamp(rank + 1, 1, World.clubsPerDivision - 2)
        if rank == 1 {
            list.append(BoardObjective(id: 0, kind: .leaguePosition, target: 1, weight: 3,
                                       descriptionKey: "mc.objective.league.title", arguments: [name]))
        } else if club.division == 1 && target <= 2 {
            list.append(BoardObjective(id: 0, kind: .leaguePosition, target: 2, weight: 3,
                                       descriptionKey: "mc.objective.league.promotion", arguments: [name]))
        } else if club.division == 0 && target >= World.clubsPerDivision - 2 {
            list.append(BoardObjective(id: 0, kind: .leaguePosition, target: World.clubsPerDivision - 2, weight: 3,
                                       descriptionKey: "mc.objective.league.survive", arguments: [name]))
        } else {
            list.append(BoardObjective(id: 0, kind: .leaguePosition, target: target, weight: 3,
                                       descriptionKey: "mc.objective.league.position", arguments: [String(target), name]))
        }

        let league = world.clubs(inLeague: club.league).sorted { ($0.reputation, -$0.id) > ($1.reputation, -$1.id) }
        let cupRank = league.firstIndex { $0.id == club.id } ?? 12
        let cupName = world.competitionName(.cup(league: club.league))
        let cupTarget: Int
        let cupKey: String
        switch cupRank {
        case 0..<2: cupTarget = 4; cupKey = "mc.objective.cup.final"
        case 2..<5: cupTarget = 3; cupKey = "mc.objective.cup.semi"
        case 5..<12: cupTarget = 2; cupKey = "mc.objective.cup.quarter"
        default: cupTarget = 1; cupKey = "mc.objective.cup.round16"
        }
        list.append(BoardObjective(id: 1, kind: .cupRound, target: cupTarget, weight: 1, descriptionKey: cupKey, arguments: [cupName]))

        // The board wants the season to end without eating much into what there is today.
        let unit = Economy.scale(reputation: club.reputation)
        let floor = club.balance > 0 ? club.balance * 6 / 10 : club.balance - unit / 5
        let rounded = floor / 10_000 * 10_000
        list.append(BoardObjective(id: 2, kind: .finances, target: rounded, weight: 2,
                                   descriptionKey: "mc.objective.finances", arguments: [CareerText.money(rounded)]))

        // Smaller clubs live off their young players and are asked to play them more.
        let minutes = (900 + (100 - club.reputation) * 18) / 100 * 100
        list.append(BoardObjective(id: 3, kind: .youthMinutes, target: minutes, weight: 1,
                                   descriptionKey: "mc.objective.youth", arguments: [String(minutes)]))
        return list
    }

    /// Position of the user's club in its division today, from 1.
    var leaguePosition: Int {
        let club = self.club
        let table = season.competition(.division(league: club.league, division: club.division))?.table() ?? []
        return (table.firstIndex { $0.teamID == clubID } ?? (World.clubsPerDivision - 1)) + 1
    }

    /// Where the club stands on an objective, in the unit of its target.
    func progress(of objective: BoardObjective) -> Int {
        switch objective.kind {
        case .leaguePosition: return leaguePosition
        case .cupRound:
            let cup = season.competition(.cup(league: club.league))
            if cup?.championID == clubID { return ManagerCareer.cupWinTarget }
            return record.cupRoundReached
        case .finances: return club.balance
        case .youthMinutes: return record.youthMinutes
        }
    }

    func isMet(_ objective: BoardObjective) -> Bool {
        let value = progress(of: objective)
        return objective.kind == .leaguePosition ? value <= objective.target : value >= objective.target
    }

    // MARK: Confidence

    mutating func changeConfidence(by amount: Int) {
        let before = board.confidence
        board.confidence = clamp(before + amount, 0, 100)
        board.lastChange = board.confidence - before
    }

    /// How a result moves the board: beating a bigger club counts for more, losing to a smaller one hurts more.
    func confidenceChange(outcome: Int, margin: Int, opponentID: Int, atHome: Bool, weight: Double) -> Int {
        let own = Double(club.reputation)
        let other = Double(world.club(opponentID)?.reputation ?? club.reputation)
        let gap = (other - own + (atHome ? -4 : 4)) / 8
        var change: Double
        switch outcome {
        case 1: change = 2 + clamp(gap, -1, 3)
        case 0: change = clamp(gap, -2, 1.5)
        default: change = -3 + clamp(gap, -2, 2)
        }
        if abs(margin) >= 3 { change += margin > 0 ? 1 : -1 }
        return Int((change * weight).rounded())
    }

    /// The board compares the table with what it asked for.
    mutating func reviewCheckpoint() {
        guard let objective = board.objectives.first(where: { $0.kind == .leaguePosition }) else { return }
        let position = leaguePosition
        if position <= objective.target {
            changeConfidence(by: 5)
            post(.board, title: "mc.inbox.board.review.good.title", body: "mc.inbox.board.review.good.body",
                 [String(position), String(objective.target)])
        } else {
            changeConfidence(by: -min(10, 2 * (position - objective.target)))
            post(.board, title: "mc.inbox.board.review.bad.title", body: "mc.inbox.board.review.bad.body",
                 [String(position), String(objective.target)])
        }
    }

    /// Season's end: every objective is settled and weighs on the confidence.
    mutating func evaluateObjectives() {
        var met = 0
        var change = 0
        for i in board.objectives.indices {
            let ok = isMet(board.objectives[i])
            board.objectives[i].status = ok ? .met : .failed
            if ok { met += 1 }
            change += (ok ? 5 : -7) * board.objectives[i].weight
        }
        changeConfidence(by: change)
        let arguments = [String(met), String(board.objectives.count)]
        if change >= 0 {
            post(.board, title: "mc.inbox.board.season.good.title", body: "mc.inbox.board.season.good.body", arguments)
        } else {
            post(.board, title: "mc.inbox.board.season.bad.title", body: "mc.inbox.board.season.bad.body", arguments)
        }
    }

    // MARK: Dismissal and new jobs

    mutating func dismiss() {
        guard status == .employed else { return }
        status = .sacked
        board.confidence = 0
        pendingPress = nil
        market.negotiations.removeAll()
        market.offers.removeAll()
        post(.board, title: "mc.inbox.board.sacked.title", body: "mc.inbox.board.sacked.body", [club.name])

        // Clubs a step or more below the one that let the manager go come calling.
        let own = club.reputation
        var candidates = world.clubs.filter { $0.id != clubID && $0.reputation < own - 2 && $0.reputation >= own - 28 }
        if candidates.count < 3 {
            candidates = world.clubs.filter { $0.id != clubID }
                .sorted { (abs($0.reputation - own + 10), $0.id) < (abs($1.reputation - own + 10), $1.id) }
            candidates = Array(candidates.prefix(6))
        }
        random.shuffle(&candidates)
        jobOffers = []
        for other in candidates.prefix(random.int(2...3)) {
            let offer = JobOffer(id: market.takeID(), clubID: other.id)
            jobOffers.append(offer)
            post(.board, title: "mc.inbox.job.offer.title", body: "mc.inbox.job.offer.body", [other.name],
                 action: InboxAction(.jobOffer, offer.id))
        }
    }

    /// Takes one of the jobs on the table. The career goes on at that club from today.
    @discardableResult
    mutating func acceptOffer(_ offerID: Int) -> Bool {
        guard status == .sacked, let offer = jobOffers.first(where: { $0.id == offerID }), world.club(offer.clubID) != nil else {
            return false
        }
        clubID = offer.clubID
        status = .employed
        jobOffers = []
        board = Board()
        record = CareerRecord()
        notes = [:]
        settleIntoClub()
        post(.board, title: "mc.inbox.job.start.title", body: "mc.inbox.job.start.body", [club.name, managerName])
        return true
    }
}
