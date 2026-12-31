import Foundation

/// The two periods of the season in which clubs may trade players, as days of the season calendar.
enum TransferWindow {
    static let summer = 0...40
    static let winter = 147...175

    static func isOpen(day: Int) -> Bool {
        summer.contains(day) || winter.contains(day)
    }
}

enum TransferError: String, Error, Codable, CaseIterable {
    case notEmployed, windowClosed, playerUnavailable, transferBudget, wageBudget, balance, squadFull, squadTooSmall,
         sellerRefuses, cooldown, notNegotiating, invalidOffer

    static var allKeys: [String] { allCases.map(\.key) }

    /// Catalogue key of the sentence that explains the refusal.
    var key: String {
        switch self {
        case .notEmployed: return "mc.error.notEmployed"
        case .windowClosed: return "mc.error.windowClosed"
        case .playerUnavailable: return "mc.error.playerUnavailable"
        case .transferBudget: return "mc.error.transferBudget"
        case .wageBudget: return "mc.error.wageBudget"
        case .balance: return "mc.error.balance"
        case .squadFull: return "mc.error.squadFull"
        case .squadTooSmall: return "mc.error.squadTooSmall"
        case .sellerRefuses: return "mc.error.sellerRefuses"
        case .cooldown: return "mc.error.cooldown"
        case .notNegotiating: return "mc.error.notNegotiating"
        case .invalidOffer: return "mc.error.invalidOffer"
        }
    }
}

enum NegotiationKind: String, Codable {
    case purchase, loan, freeAgent, renewal
}

enum NegotiationStage: String, Codable {
    /// Talking to the club that owns the player.
    case club
    /// The clubs agree; now the player's terms.
    case player
    case completed
    case collapsed
}

enum NegotiationVerdict: String, Codable {
    case accepted, countered, rejected, completed
}

/// What a player is offered.
struct ContractOffer: Codable, Hashable {
    var weeklyWage: Int
    var years: Int
    var signingBonus: Int
    /// Paid for every goal scored for the club.
    var goalBonus: Int
    /// 0 for the clause the club would set by itself.
    var releaseClause: Int
    var role: SquadRole

    init(weeklyWage: Int, years: Int, signingBonus: Int = 0, goalBonus: Int = 0, releaseClause: Int = 0, role: SquadRole = .rotation) {
        self.weeklyWage = weeklyWage
        self.years = years
        self.signingBonus = signingBonus
        self.goalBonus = goalBonus
        self.releaseClause = releaseClause
        self.role = role
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        weeklyWage = try c.value(.weeklyWage, 0)
        years = try c.value(.years, 1)
        signingBonus = try c.value(.signingBonus, 0)
        goalBonus = try c.value(.goalBonus, 0)
        releaseClause = try c.value(.releaseClause, 0)
        role = try c.value(.role, .rotation)
    }
}

/// The other side's answer to an offer.
struct NegotiationReply: Codable, Hashable {
    var verdict: NegotiationVerdict
    var text: LocalisedText
    var counterFee: Int?
    var counterWageShare: Int?
    var counterContract: ContractOffer?

    init(_ verdict: NegotiationVerdict, _ key: String, _ arguments: [String] = []) {
        self.verdict = verdict
        text = LocalisedText(key, arguments)
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        verdict = try c.value(.verdict, .rejected)
        text = try c.value(.text, LocalisedText(""))
        counterFee = try c.decodeIfPresent(Int.self, forKey: .counterFee)
        counterWageShare = try c.decodeIfPresent(Int.self, forKey: .counterWageShare)
        counterContract = try c.decodeIfPresent(ContractOffer.self, forKey: .counterContract)
    }
}

/// Talks over one player, round by round: first with his club, then with him.
/// `askingFee`, `askingWageShare`, `demandedWage` and the patience counters are what the other side
/// keeps to itself; the interface shows `lastReply` only.
struct TransferNegotiation: Codable, Hashable, Identifiable {
    var id: Int
    var playerID: Int
    var kind: NegotiationKind
    /// The club that owns the player; -1 for a free agent.
    var otherClubID: Int
    var stage: NegotiationStage
    var askingFee = 0
    var askingWageShare = 100
    var demandedWage = 0
    var clubPatience = 3
    var playerPatience = 3
    var agreedFee = 0
    var sellOnPercent = 0
    var lastReply: NegotiationReply?

    var isOpen: Bool { stage == .club || stage == .player }

    init(id: Int, playerID: Int, kind: NegotiationKind, otherClubID: Int, stage: NegotiationStage) {
        self.id = id
        self.playerID = playerID
        self.kind = kind
        self.otherClubID = otherClubID
        self.stage = stage
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, 0)
        playerID = try c.value(.playerID, -1)
        kind = try c.value(.kind, .purchase)
        otherClubID = try c.value(.otherClubID, -1)
        stage = try c.value(.stage, .collapsed)
        askingFee = try c.value(.askingFee, 0)
        askingWageShare = try c.value(.askingWageShare, 100)
        demandedWage = try c.value(.demandedWage, 0)
        clubPatience = try c.value(.clubPatience, 3)
        playerPatience = try c.value(.playerPatience, 3)
        agreedFee = try c.value(.agreedFee, 0)
        sellOnPercent = try c.value(.sellOnPercent, 0)
        lastReply = try c.decodeIfPresent(NegotiationReply.self, forKey: .lastReply)
    }
}

enum TransferKind: String, Codable {
    case transfer, loan, free, renewal, release
}

/// A deal that was done, anywhere in the world. The market screen lists these as news.
struct TransferRecord: Codable, Hashable, Identifiable {
    var id: Int
    var seasonYear: Int
    var day: Int
    var kind: TransferKind
    var playerID: Int
    var playerName: String
    /// -1 when the player had no club.
    var fromClubID: Int
    /// -1 when the player was released.
    var toClubID: Int
    var fee: Int

    init(id: Int, seasonYear: Int, day: Int, kind: TransferKind, playerID: Int, playerName: String, fromClubID: Int, toClubID: Int, fee: Int) {
        self.id = id
        self.seasonYear = seasonYear
        self.day = day
        self.kind = kind
        self.playerID = playerID
        self.playerName = playerName
        self.fromClubID = fromClubID
        self.toClubID = toClubID
        self.fee = fee
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, 0)
        seasonYear = try c.value(.seasonYear, World.firstSeasonYear)
        day = try c.value(.day, 0)
        kind = try c.value(.kind, .transfer)
        playerID = try c.value(.playerID, -1)
        playerName = try c.value(.playerName, "")
        fromClubID = try c.value(.fromClubID, -1)
        toClubID = try c.value(.toClubID, -1)
        fee = try c.value(.fee, 0)
    }
}

/// Another club's bid for one of the user's players.
struct IncomingOffer: Codable, Hashable, Identifiable {
    var id: Int
    var playerID: Int
    var fromClubID: Int
    var fee: Int
    /// The most the bidder will pay. Not for the interface.
    var ceiling: Int
    /// Last day (see `ManagerCareer.today`) on which it can be answered.
    var expiresOn: Int
    var roundsLeft: Int

    init(id: Int, playerID: Int, fromClubID: Int, fee: Int, ceiling: Int, expiresOn: Int, roundsLeft: Int = 2) {
        self.id = id
        self.playerID = playerID
        self.fromClubID = fromClubID
        self.fee = fee
        self.ceiling = ceiling
        self.expiresOn = expiresOn
        self.roundsLeft = roundsLeft
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, 0)
        playerID = try c.value(.playerID, -1)
        fromClubID = try c.value(.fromClubID, -1)
        fee = try c.value(.fee, 0)
        ceiling = try c.value(.ceiling, fee)
        expiresOn = try c.value(.expiresOn, 0)
        roundsLeft = try c.value(.roundsLeft, 0)
    }
}

enum OfferResponse: Hashable {
    case accept
    case reject
    case counter(fee: Int)
}

struct LoanDeal: Codable, Hashable {
    var playerID: Int
    var fromClubID: Int
    var toClubID: Int
    /// Share of the wage the borrowing club pays, 0...100.
    var wageSharePercent: Int

    init(playerID: Int, fromClubID: Int, toClubID: Int, wageSharePercent: Int) {
        self.playerID = playerID
        self.fromClubID = fromClubID
        self.toClubID = toClubID
        self.wageSharePercent = wageSharePercent
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        playerID = try c.value(.playerID, -1)
        fromClubID = try c.value(.fromClubID, -1)
        toClubID = try c.value(.toClubID, -1)
        wageSharePercent = try c.value(.wageSharePercent, 100)
    }
}

struct SellOnClause: Codable, Hashable {
    var clubID: Int
    var percent: Int

    init(clubID: Int, percent: Int) {
        self.clubID = clubID
        self.percent = percent
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        clubID = try c.value(.clubID, -1)
        percent = try c.value(.percent, 0)
    }
}

struct TransferMarket: Codable, Hashable {
    static let historyLimit = 300

    var negotiations: [TransferNegotiation] = []
    var offers: [IncomingOffer] = []
    var loans: [LoanDeal] = []
    /// Newest first.
    var history: [TransferRecord] = []
    /// Share of a future sale owed to the club a player was bought from, by player id.
    var sellOn: [Int: SellOnClause] = [:]
    var goalBonuses: [Int: Int] = [:]
    /// Day (see `ManagerCareer.today`) until which a player's club will not talk again, by player id.
    var cooldowns: [Int: Int] = [:]
    /// Players who changed clubs in the current window; they do not move twice.
    var movedThisWindow: [Int] = []
    var nextID = 1

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        negotiations = try c.value(.negotiations, [])
        offers = try c.value(.offers, [])
        loans = try c.value(.loans, [])
        history = try c.value(.history, [])
        sellOn = try c.value(.sellOn, [:])
        goalBonuses = try c.value(.goalBonuses, [:])
        cooldowns = try c.value(.cooldowns, [:])
        movedThisWindow = try c.value(.movedThisWindow, [])
        nextID = try c.value(.nextID, 1)
    }

    mutating func takeID() -> Int {
        nextID += 1
        return nextID - 1
    }
}

extension ManagerCareer {
    static let negotiationCooldownDays = 30
    static let maximumSellOn = 30

    var isTransferWindowOpen: Bool { TransferWindow.isOpen(day: season.day) }

    func negotiation(_ id: Int) -> TransferNegotiation? {
        market.negotiations.first { $0.id == id }
    }

    var openNegotiations: [TransferNegotiation] { market.negotiations.filter(\.isOpen) }

    /// Adds a deal to the market's history.
    mutating func log(_ kind: TransferKind, player: Player, from: Int, to: Int, fee: Int) {
        let entry = TransferRecord(id: market.takeID(), seasonYear: season.year, day: season.day, kind: kind, playerID: player.id,
                                   playerName: player.fullName, fromClubID: from, toClubID: to, fee: fee)
        market.history.insert(entry, at: 0)
        if market.history.count > TransferMarket.historyLimit {
            market.history.removeLast(market.history.count - TransferMarket.historyLimit)
        }
        if kind != .renewal && kind != .release { market.movedThisWindow.append(player.id) }
    }

    private func roundedUp(_ value: Double, to step: Int) -> Int {
        Int((value / Double(step)).rounded(.up)) * step
    }

    // MARK: Opening talks

    /// Starts talks over a player: a purchase or a loan from his club, a free agent's contract, or a
    /// new contract for one of the user's own players. Talks already open for him are returned as they are.
    @discardableResult
    mutating func openNegotiation(playerID: Int, loan: Bool = false) -> Result<TransferNegotiation, TransferError> {
        guard status == .employed else { return .failure(.notEmployed) }
        guard let p = world.player(playerID) else { return .failure(.playerUnavailable) }
        if let existing = market.negotiations.first(where: { $0.playerID == playerID && $0.isOpen }) { return .success(existing) }
        let own = club

        if p.clubID == clubID {
            guard !loan, p.loanedFromClubID < 0 else { return .failure(.playerUnavailable) }
            var talks = TransferNegotiation(id: market.takeID(), playerID: playerID, kind: .renewal, otherClubID: clubID, stage: .player)
            talks.demandedWage = wageDemand(of: p, kind: .renewal)
            market.negotiations.append(talks)
            return .success(talks)
        }
        guard squad.count < ManagerCareer.squadMaximum else { return .failure(.squadFull) }
        if p.clubID < 0 {
            guard !loan else { return .failure(.playerUnavailable) }
            var talks = TransferNegotiation(id: market.takeID(), playerID: playerID, kind: .freeAgent, otherClubID: -1, stage: .player)
            talks.demandedWage = wageDemand(of: p, kind: .freeAgent)
            market.negotiations.append(talks)
            return .success(talks)
        }

        guard isTransferWindowOpen else { return .failure(.windowClosed) }
        guard p.loanedFromClubID < 0, !market.movedThisWindow.contains(playerID) else { return .failure(.playerUnavailable) }
        if let until = market.cooldowns[playerID], until > today { return .failure(.cooldown) }
        guard let seller = world.club(p.clubID) else { return .failure(.playerUnavailable) }
        let theirs = world.players(of: seller.id)
        guard ManagerCareer.canSpare(p, from: theirs) else { return .failure(.sellerRefuses) }
        let rank = theirs.filter { ($0.overall, -$0.id) > (p.overall, -p.id) }.count

        var talks = TransferNegotiation(id: market.takeID(), playerID: playerID, kind: loan ? .loan : .purchase,
                                        otherClubID: seller.id, stage: .club)
        talks.clubPatience = random.int(3...4)
        if loan {
            // Nobody lends out the players the team is built on.
            guard rank >= 11 || p.transferListed else { return .failure(.sellerRefuses) }
            let base = rank < 16 ? 80 : (p.age <= 21 ? 40 : 60)
            talks.askingWageShare = clamp((base + random.int(-10...10)) / 5 * 5, 0, 100)
        } else {
            var multiple = rank < 3 ? 1.6 : (rank < 11 ? 1.3 : 1.0)
            if p.transferListed { multiple *= 0.8 }
            if seller.balance < 0 { multiple *= 0.88 }
            // A club with money in the bank is in no hurry to sell.
            if seller.balance > Economy.scale(reputation: seller.reputation) * 3 { multiple *= 1.08 }
            if seller.rivalID == own.id { multiple *= 1.15 }
            talks.askingFee = roundedUp(Double(world.marketValue(of: p)) * multiple * random.double(1.0, 1.18), to: 1_000)
            talks.demandedWage = wageDemand(of: p, kind: .purchase)
        }
        market.negotiations.append(talks)
        return .success(talks)
    }

    /// The weekly wage the player has in mind before roles and bonuses are discussed.
    private mutating func wageDemand(of p: Player, kind: NegotiationKind) -> Int {
        let own = club
        let fair = Economy.weeklyWage(overall: p.overall, age: p.age, reputation: own.reputation)
        var wage = Double(max(fair, kind == .renewal ? p.weeklyWage : p.weeklyWage * 11 / 10))
        wage *= 1 + Double(p.personality.ambition - 10) * 0.012
        switch kind {
        case .renewal:
            wage *= 1 - Double(p.personality.loyalty - 10) * 0.01
            if p.morale < 40 || note(for: p.id).wantsToLeave { wage *= 1.2 }
        case .freeAgent:
            wage *= 0.95
        case .purchase, .loan:
            // Moving down a step has to be paid for.
            let gap = (world.club(p.clubID)?.reputation ?? own.reputation) - own.reputation
            if gap > 0 { wage *= 1 + min(0.4, Double(gap) * 0.012) }
        }
        wage *= random.double(0.97, 1.08)
        return max(50, Int((wage / 10).rounded()) * 10)
    }

    private mutating func store(_ talks: TransferNegotiation) {
        guard let i = market.negotiations.firstIndex(where: { $0.id == talks.id }) else { return }
        market.negotiations[i] = talks
        // Finished talks are kept for a while so the interface can show how they ended.
        let closed = market.negotiations.filter { !$0.isOpen }
        if closed.count > 20, let oldest = closed.first { market.negotiations.removeAll { $0.id == oldest.id } }
    }

    private mutating func collapse(_ talks: inout TransferNegotiation, _ key: String, _ arguments: [String]) -> NegotiationReply {
        talks.stage = .collapsed
        market.cooldowns[talks.playerID] = today + ManagerCareer.negotiationCooldownDays
        let reply = NegotiationReply(.rejected, key, arguments)
        talks.lastReply = reply
        return reply
    }

    mutating func withdraw(negotiationID: Int) {
        guard var talks = negotiation(negotiationID), talks.isOpen else { return }
        talks.stage = .collapsed
        store(talks)
    }

    // MARK: With the club

    /// Offers the selling club a fee, with an optional share of a future sale (0...30 per cent).
    @discardableResult
    mutating func offerFee(negotiationID: Int, fee: Int, sellOnPercent: Int = 0) -> Result<NegotiationReply, TransferError> {
        guard status == .employed else { return .failure(.notEmployed) }
        guard var talks = negotiation(negotiationID), talks.stage == .club, talks.kind == .purchase,
              let p = world.player(talks.playerID), let seller = world.club(talks.otherClubID), p.clubID == seller.id else {
            return .failure(.notNegotiating)
        }
        guard isTransferWindowOpen else { return .failure(.windowClosed) }
        guard fee >= 0, (0...ManagerCareer.maximumSellOn).contains(sellOnPercent) else { return .failure(.invalidOffer) }
        guard fee <= club.transferBudget else { return .failure(.transferBudget) }

        let names = [seller.name, p.fullName]
        let worth = Double(fee) * (1 + Double(sellOnPercent) * 0.005)
        let ratio = worth / Double(max(1, talks.askingFee))
        var reply: NegotiationReply
        if ratio >= 1 || (p.releaseClause > 0 && fee >= p.releaseClause) {
            talks.stage = .player
            talks.agreedFee = fee
            talks.sellOnPercent = sellOnPercent
            reply = NegotiationReply(.accepted, "mc.nego.club.accept", names + [CareerText.money(fee)])
        } else if ratio < 0.5 {
            reply = collapse(&talks, "mc.nego.club.lowball", names)
        } else {
            talks.clubPatience -= ratio < 0.75 ? 2 : 1
            if talks.clubPatience <= 0 {
                reply = collapse(&talks, "mc.nego.club.walkaway", names)
            } else {
                // The first answers leave room above the real price; the last one names it.
                let counter = roundedUp(Double(talks.askingFee) * (1 + 0.04 * Double(talks.clubPatience - 1)), to: 1_000)
                reply = NegotiationReply(.countered, "mc.nego.club.counter", names + [CareerText.money(counter)])
                reply.counterFee = counter
            }
        }
        talks.lastReply = reply
        store(talks)
        return .success(reply)
    }

    /// Offers to take the player on loan until the end of the season, paying this share of his wage.
    @discardableResult
    mutating func offerLoan(negotiationID: Int, wageSharePercent: Int) -> Result<NegotiationReply, TransferError> {
        guard status == .employed else { return .failure(.notEmployed) }
        guard var talks = negotiation(negotiationID), talks.stage == .club, talks.kind == .loan,
              let p = world.player(talks.playerID), let seller = world.club(talks.otherClubID), p.clubID == seller.id else {
            return .failure(.notNegotiating)
        }
        guard isTransferWindowOpen else { return .failure(.windowClosed) }
        guard (0...100).contains(wageSharePercent) else { return .failure(.invalidOffer) }
        guard squad.count < ManagerCareer.squadMaximum else { return .failure(.squadFull) }
        guard wageBill + p.weeklyWage * wageSharePercent / 100 <= club.wageBudget else { return .failure(.wageBudget) }

        let names = [seller.name, p.fullName]
        var reply: NegotiationReply
        if wageSharePercent >= talks.askingWageShare {
            talks.stage = .completed
            startLoan(playerID: p.id, from: seller.id, to: clubID, wageSharePercent: wageSharePercent)
            reply = NegotiationReply(.completed, "mc.nego.loan.accept", names)
            post(.transfer, title: "mc.inbox.loan.in.title", body: "mc.inbox.loan.in.body", [p.fullName, seller.name])
        } else {
            talks.clubPatience -= 1
            if talks.clubPatience <= 0 {
                reply = collapse(&talks, "mc.nego.club.walkaway", names)
            } else {
                reply = NegotiationReply(.countered, "mc.nego.loan.counter", names + [String(talks.askingWageShare)])
                reply.counterWageShare = talks.askingWageShare
            }
        }
        talks.lastReply = reply
        store(talks)
        return .success(reply)
    }

    // MARK: With the player

    /// Goals a season a player in this position may be expected to score; what a goal bonus is weighed with.
    private static func expectedGoals(for position: Position) -> Double {
        switch position {
        case .st: return 12
        case .lw, .rw, .am: return 7
        case .cm, .lm, .rm: return 4
        case .gk: return 0
        default: return 1.5
        }
    }

    /// A contract the player would probably listen to, built from what the manager can see.
    func suggestedContract(for playerID: Int, role: SquadRole = .rotation) -> ContractOffer {
        guard let p = world.player(playerID) else { return ContractOffer(weeklyWage: 0, years: 1, role: role) }
        let fair = Economy.weeklyWage(overall: p.overall, age: p.age, reputation: club.reputation)
        let wage = max(fair, p.weeklyWage * 105 / 100)
        return ContractOffer(weeklyWage: wage, years: p.age >= 31 ? 1 : 3, role: role)
    }

    /// Puts a contract to the player. When he accepts, the deal is done on the spot.
    @discardableResult
    mutating func offerContract(negotiationID: Int, _ offer: ContractOffer) -> Result<NegotiationReply, TransferError> {
        guard status == .employed else { return .failure(.notEmployed) }
        guard var talks = negotiation(negotiationID), talks.stage == .player, let p = world.player(talks.playerID) else {
            return .failure(.notNegotiating)
        }
        let own = club
        guard offer.weeklyWage > 0, (1...5).contains(offer.years), offer.signingBonus >= 0, offer.goalBonus >= 0,
              offer.releaseClause >= 0 else { return .failure(.invalidOffer) }
        switch talks.kind {
        case .renewal:
            guard p.clubID == clubID else { return .failure(.notNegotiating) }
        case .freeAgent:
            guard p.clubID < 0 else { return .failure(.playerUnavailable) }
        case .purchase, .loan:
            guard p.clubID == talks.otherClubID else { return .failure(.playerUnavailable) }
            guard isTransferWindowOpen else { return .failure(.windowClosed) }
            guard talks.agreedFee <= own.transferBudget else { return .failure(.transferBudget) }
        }
        if talks.kind != .renewal {
            guard squad.count < ManagerCareer.squadMaximum else { return .failure(.squadFull) }
        }
        let currentWage = talks.kind == .renewal ? p.weeklyWage : 0
        guard wageBill - currentWage + offer.weeklyWage <= own.wageBudget else { return .failure(.wageBudget) }
        guard offer.signingBonus <= max(0, own.balance - (talks.kind == .purchase ? talks.agreedFee : 0)) else { return .failure(.balance) }

        let name = [p.fullName]
        var reply: NegotiationReply
        let sellerReputation = world.club(p.clubID)?.reputation ?? 0
        if talks.kind == .renewal && note(for: p.id).wantsToLeave && p.personality.loyalty < 12 {
            reply = collapse(&talks, "mc.nego.player.wantsOut", name)
        } else if talks.kind == .purchase && sellerReputation - own.reputation > 18 && p.personality.ambition >= 12 {
            reply = collapse(&talks, "mc.nego.player.ambition", name + [own.name])
        } else {
            // The promised role is part of the price: a starter's shirt is worth a pay cut.
            var demand = Double(talks.demandedWage)
            switch offer.role {
            case .starter: demand *= 0.93
            case .rotation: break
            case .prospect: demand *= p.age <= 21 ? 1.0 : 1.12
            }
            if p.age >= 30 && offer.years >= 2 { demand *= 0.96 }
            if p.age <= 24 && offer.years >= 4 && p.personality.ambition >= 13 { demand *= 1.05 }
            let value = world.marketValue(of: p)
            if offer.releaseClause > 0 && offer.releaseClause <= value * 2 { demand *= 0.95 }
            let weeks = Double(Economy.weeksPerSeason)
            let worth = Double(offer.weeklyWage) + Double(offer.signingBonus) / (weeks * Double(offer.years))
                + Double(offer.goalBonus) * ManagerCareer.expectedGoals(for: p.position) / weeks
            let ratio = worth / max(1, demand)
            if ratio >= 1 {
                complete(&talks, player: p, offer: offer)
                reply = NegotiationReply(.completed, "mc.nego.player.accept", name)
            } else {
                talks.playerPatience -= ratio < 0.85 ? 2 : 1
                if talks.playerPatience <= 0 {
                    reply = collapse(&talks, "mc.nego.player.walkaway", name)
                } else {
                    var counter = offer
                    let bonuses = worth - Double(offer.weeklyWage)
                    counter.weeklyWage = roundedUp(demand - bonuses, to: 10)
                    reply = NegotiationReply(.countered, ratio < 0.85 ? "mc.nego.player.insulted" : "mc.nego.player.counter",
                                             name + [CareerText.money(counter.weeklyWage)])
                    reply.counterContract = counter
                }
            }
        }
        talks.lastReply = reply
        store(talks)
        return .success(reply)
    }

    private mutating func complete(_ talks: inout TransferNegotiation, player p: Player, offer: ContractOffer) {
        talks.stage = .completed
        let own = club
        let from = p.clubID
        switch talks.kind {
        case .renewal:
            let year = world.seasonYear
            world.updatePlayer(p.id) {
                $0.weeklyWage = offer.weeklyWage
                $0.contractEndYear = year + offer.years
                $0.morale = clamp($0.morale + 6, 0, 100)
            }
            log(.renewal, player: p, from: clubID, to: clubID, fee: 0)
            post(.transfer, title: "mc.inbox.renewal.title", body: "mc.inbox.renewal.body", [p.fullName, String(offer.years)])
        case .freeAgent, .purchase, .loan:
            world.transfer(playerID: p.id, to: clubID, fee: talks.agreedFee, wage: offer.weeklyWage, years: offer.years)
            world.updatePlayer(p.id) { $0.morale = max($0.morale, 75) }
            if talks.sellOnPercent > 0 { market.sellOn[p.id] = SellOnClause(clubID: from, percent: talks.sellOnPercent) }
            log(talks.kind == .freeAgent ? .free : .transfer, player: p, from: from, to: clubID, fee: talks.agreedFee)
            if talks.kind == .freeAgent {
                post(.transfer, title: "mc.inbox.signing.free.title", body: "mc.inbox.signing.free.body", [p.fullName])
            } else {
                post(.transfer, title: "mc.inbox.signing.title", body: "mc.inbox.signing.body",
                     [p.fullName, world.club(from)?.name ?? "", CareerText.money(talks.agreedFee)])
            }
        }
        let value = world.player(p.id).map { world.marketValue(of: $0) } ?? 0
        world.updatePlayer(p.id) {
            $0.role = offer.role
            $0.releaseClause = offer.releaseClause > 0 ? offer.releaseClause : Economy.releaseClause(value: value, reputation: own.reputation)
        }
        if offer.signingBonus > 0 { world.updateClub(clubID) { $0.balance -= offer.signingBonus } }
        market.goalBonuses[p.id] = offer.goalBonus > 0 ? offer.goalBonus : nil
        var note = notes[p.id] ?? PlayerNote()
        if talks.kind != .renewal { note = PlayerNote(share: PlayerNote.expectedShare(for: offer.role)) }
        note.wantsToLeave = false
        note.weeksUnhappy = 0
        notes[p.id] = note
        market.offers.removeAll { $0.playerID == p.id }
    }
}
