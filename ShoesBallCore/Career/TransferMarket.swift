import Foundation

extension ManagerCareer {
    static let offerDays = 5
    /// Squad a club run by the game builds towards, line by line.
    static let lineTargets = SeasonRunner.squadTargets

    // MARK: Loans

    mutating func startLoan(playerID: Int, from: Int, to: Int, wageSharePercent: Int) {
        guard let p = world.player(playerID) else { return }
        world.updateClub(from) {
            $0.lineup.removeAll { $0 == playerID }
            $0.bench.removeAll { $0 == playerID }
        }
        let number = world.freeNumber(in: to, preferred: p.number)
        world.updatePlayer(playerID) {
            $0.clubID = to
            $0.loanedFromClubID = from
            $0.number = number
            $0.transferListed = false
        }
        market.loans.append(LoanDeal(playerID: playerID, fromClubID: from, toClubID: to, wageSharePercent: wageSharePercent))
        market.offers.removeAll { $0.playerID == playerID }
        log(.loan, player: p, from: from, to: to, fee: 0)
        if to == clubID { notes[playerID] = PlayerNote(share: PlayerNote.expectedShare(for: p.role)) }
    }

    /// Finds one of the user's players a club to spend the rest of the season at.
    /// Returns the id of the club that takes him.
    @discardableResult
    mutating func loanOut(playerID: Int) -> Result<Int, TransferError> {
        guard status == .employed else { return .failure(.notEmployed) }
        guard isTransferWindowOpen else { return .failure(.windowClosed) }
        guard let p = world.player(playerID), p.clubID == clubID, p.loanedFromClubID < 0 else { return .failure(.playerUnavailable) }
        guard canLeaveSquad(p) else { return .failure(.squadTooSmall) }
        // He goes where he would play: a club whose squad he is not far below, as big as possible.
        let takers = world.clubs.filter { other in
            other.id != clubID && world.playerIDs(of: other.id).count < ManagerCareer.squadMaximum - 2
                && Double(p.overall) >= Economy.squadLevel(reputation: other.reputation) - 5
                && other.reputation <= club.reputation + 5
        }.sorted { ($0.reputation, -$0.id) > ($1.reputation, -$1.id) }
        guard !takers.isEmpty else { return .failure(.sellerRefuses) }
        let taker = takers[random.int(0...min(2, takers.count - 1))]
        let share = Double(p.overall) >= Economy.squadLevel(reputation: taker.reputation) - 1 ? 100 : 60
        startLoan(playerID: playerID, from: clubID, to: taker.id, wageSharePercent: share)
        post(.transfer, title: "mc.inbox.loan.out.title", body: "mc.inbox.loan.out.body", [p.fullName, taker.name])
        return .success(taker.id)
    }

    /// The borrowing club pays the whole wage with its squad; the owner returns the part it kept.
    mutating func settleLoanWages() {
        for deal in market.loans {
            guard let p = world.player(deal.playerID), p.clubID == deal.toClubID else { continue }
            let owed = p.weeklyWage * (100 - deal.wageSharePercent) / 100
            guard owed > 0 else { continue }
            world.updateClub(deal.fromClubID) { $0.balance -= owed }
            world.updateClub(deal.toClubID) { $0.balance += owed }
        }
    }

    /// Season's end: everybody on loan goes home.
    mutating func returnLoans() {
        for deal in market.loans {
            guard let p = world.player(deal.playerID), p.clubID == deal.toClubID, world.club(deal.fromClubID) != nil else { continue }
            world.updateClub(deal.toClubID) {
                $0.lineup.removeAll { $0 == deal.playerID }
                $0.bench.removeAll { $0 == deal.playerID }
            }
            let number = world.freeNumber(in: deal.fromClubID, preferred: p.number)
            world.updatePlayer(deal.playerID) {
                $0.clubID = deal.fromClubID
                $0.loanedFromClubID = -1
                $0.number = number
            }
            if deal.fromClubID == clubID {
                notes[p.id] = PlayerNote(share: PlayerNote.expectedShare(for: p.role))
                post(.transfer, title: "mc.inbox.loan.back.title", body: "mc.inbox.loan.back.body", [p.fullName])
            }
        }
        market.loans = []
    }

    // MARK: Selling and releasing

    mutating func setTransferListed(_ listed: Bool, playerID: Int) {
        guard let p = world.player(playerID), p.clubID == clubID, p.loanedFromClubID < 0, p.transferListed != listed else { return }
        world.updatePlayer(playerID) {
            $0.transferListed = listed
            // Being put up for sale stings those who thought they were part of the plans.
            if listed && $0.role == .starter { $0.morale = clamp($0.morale - 6, 0, 100) }
        }
    }

    /// What ending this player's contract today would cost.
    func releaseCost(playerID: Int) -> Int {
        guard let p = world.player(playerID) else { return 0 }
        let weeks = max(0, p.contractEndYear - world.seasonYear) * Economy.weeksPerSeason - season.day / 7
        return p.weeklyWage * clamp(weeks, 4, 30) / 2
    }

    /// Ends a player's contract. He is paid off and becomes a free agent. Returns what it cost.
    @discardableResult
    mutating func releasePlayer(_ playerID: Int) -> Result<Int, TransferError> {
        guard status == .employed else { return .failure(.notEmployed) }
        guard let p = world.player(playerID), p.clubID == clubID, p.loanedFromClubID < 0 else { return .failure(.playerUnavailable) }
        guard canLeaveSquad(p) else { return .failure(.squadTooSmall) }
        let cost = releaseCost(playerID: playerID)
        world.updateClub(clubID) { $0.balance -= cost }
        world.release(playerID: playerID)
        forget(playerID)
        log(.release, player: p, from: clubID, to: -1, fee: 0)
        post(.transfer, title: "mc.inbox.release.title", body: "mc.inbox.release.body", [p.fullName, CareerText.money(cost)])
        return .success(cost)
    }

    /// Clears what the career kept about a player who is no longer the user's.
    mutating func forget(_ playerID: Int) {
        notes[playerID] = nil
        market.goalBonuses[playerID] = nil
        market.offers.removeAll { $0.playerID == playerID }
        market.negotiations.removeAll { $0.playerID == playerID && $0.kind == .renewal && $0.isOpen }
    }

    func offer(_ id: Int) -> IncomingOffer? {
        market.offers.first { $0.id == id }
    }

    /// Answers a bid for one of the user's players. Accepting, or a counter the bidder can meet, sells him on the spot.
    @discardableResult
    mutating func respondToOffer(_ offerID: Int, _ response: OfferResponse) -> Result<NegotiationReply, TransferError> {
        guard status == .employed else { return .failure(.notEmployed) }
        guard let index = market.offers.firstIndex(where: { $0.id == offerID }) else { return .failure(.notNegotiating) }
        var bid = market.offers[index]
        guard let p = world.player(bid.playerID), p.clubID == clubID, p.loanedFromClubID < 0, let buyer = world.club(bid.fromClubID) else {
            market.offers.remove(at: index)
            return .failure(.playerUnavailable)
        }
        let names = [buyer.name, p.fullName]
        switch response {
        case .reject:
            market.offers.remove(at: index)
            return .success(NegotiationReply(.rejected, "mc.nego.offer.rejected", names))
        case .accept:
            guard isTransferWindowOpen else { return .failure(.windowClosed) }
            guard canLeaveSquad(p) else { return .failure(.squadTooSmall) }
            sell(p, to: buyer, fee: bid.fee)
            return .success(NegotiationReply(.completed, "mc.nego.offer.sold", names + [CareerText.money(bid.fee)]))
        case .counter(let fee):
            guard isTransferWindowOpen else { return .failure(.windowClosed) }
            guard fee > bid.fee else { return .failure(.invalidOffer) }
            guard canLeaveSquad(p) else { return .failure(.squadTooSmall) }
            if fee <= bid.ceiling {
                sell(p, to: buyer, fee: fee)
                return .success(NegotiationReply(.completed, "mc.nego.offer.sold", names + [CareerText.money(fee)]))
            }
            bid.roundsLeft -= 1
            if bid.roundsLeft <= 0 {
                market.offers.remove(at: index)
                return .success(NegotiationReply(.rejected, "mc.nego.offer.withdrawn", names))
            }
            // The bidder comes half of the way to its limit.
            bid.fee = min(bid.ceiling, (bid.fee + bid.ceiling + 1) / 2 / 1_000 * 1_000)
            bid.expiresOn = today + ManagerCareer.offerDays
            market.offers[index] = bid
            var reply = NegotiationReply(.countered, "mc.nego.offer.improved", names + [CareerText.money(bid.fee)])
            reply.counterFee = bid.fee
            return .success(reply)
        }
    }

    private mutating func sell(_ p: Player, to buyer: Club, fee: Int) {
        let wage = max(p.weeklyWage, Economy.weeklyWage(overall: p.overall, age: p.age, reputation: buyer.reputation))
        world.transfer(playerID: p.id, to: buyer.id, fee: fee, wage: wage, years: p.age >= 30 ? 2 : 3)
        if let clause = market.sellOn[p.id] {
            let share = fee * clause.percent / 100
            world.updateClub(clubID) { $0.balance -= share }
            world.updateClub(clause.clubID) { $0.balance += share }
            market.sellOn[p.id] = nil
        }
        forget(p.id)
        log(.transfer, player: p, from: clubID, to: buyer.id, fee: fee)
        post(.transfer, title: "mc.inbox.sale.title", body: "mc.inbox.sale.body", [p.fullName, buyer.name, CareerText.money(fee)])
    }

    // MARK: The market, day by day

    mutating func runMarketDay() {
        let day = season.day
        let now = today
        market.offers.removeAll { $0.expiresOn < now }
        if day == TransferWindow.summer.lowerBound || day == TransferWindow.winter.lowerBound {
            market.movedThisWindow = []
            market.cooldowns = [:]
            listSurplusPlayers()
            post(.transfer, title: "mc.inbox.window.open.title", body: "mc.inbox.window.open.body")
        }
        guard TransferWindow.isOpen(day: day) else {
            if day == TransferWindow.summer.upperBound + 1 || day == TransferWindow.winter.upperBound + 1 {
                closeWindow()
            }
            return
        }
        if day == TransferWindow.summer.upperBound - 3 || day == TransferWindow.winter.upperBound - 3 {
            post(.transfer, title: "mc.inbox.window.closing.title", body: "mc.inbox.window.closing.body")
        }
        let others = world.clubs.filter { $0.id != clubID }
        guard !others.isEmpty else { return }
        for _ in 0..<5 { attemptPurchase(by: random.pick(others)) }
        if TransferWindow.winter.contains(day) {
            for _ in 0..<4 { attemptRenewal(at: random.pick(others)) }
        }
        if status == .employed { bidForUserPlayers(others) }
    }

    private mutating func closeWindow() {
        market.offers = []
        for i in market.negotiations.indices where market.negotiations[i].isOpen
            && (market.negotiations[i].kind == .purchase || market.negotiations[i].kind == .loan) {
            market.negotiations[i].stage = .collapsed
        }
        post(.transfer, title: "mc.inbox.window.closed.title", body: "mc.inbox.window.closed.body")
    }

    /// Clubs with more players than they need put the weakest of the crowded lines up for sale.
    private mutating func listSurplusPlayers() {
        for other in world.clubs where other.id != clubID {
            let squad = world.players(of: other.id)
            guard squad.count > SeasonRunner.squadTarget else { continue }
            for target in ManagerCareer.lineTargets {
                let line = squad.filter { $0.position.line == target.line && $0.loanedFromClubID < 0 }
                guard line.count > target.count, let weakest = line.min(by: { ($0.overall, $0.id) < ($1.overall, $1.id) }) else { continue }
                world.updatePlayer(weakest.id) { $0.transferListed = true }
            }
        }
    }

    private func lineCount(_ line: PitchLine, in squad: [Player]) -> Int {
        squad.filter { $0.position.line == line }.count
    }

    /// One club looks for one player: for a line it is short in, or for somebody better than what it has.
    private mutating func attemptPurchase(by buyer: Club) {
        let squad = world.players(of: buyer.id)
        guard squad.count < ManagerCareer.squadMaximum - 2 else { return }
        let level = Economy.squadLevel(reputation: buyer.reputation)
        let short = ManagerCareer.lineTargets.first { lineCount($0.line, in: squad) < $0.count }
        let line: PitchLine
        let range: ClosedRange<Double>
        if let short {
            line = short.line
            range = (level - 6)...(level + 5)
        } else {
            guard squad.count < SeasonRunner.squadMaximum else { return }
            line = [PitchLine.goalkeeper, .defence, .midfield, .attack][random.weightedIndex([0.6, 3, 3.4, 3])]
            range = (level + 1)...(level + 8)
        }
        let wages = squad.reduce(0) { $0 + $1.weeklyWage }
        // Read in place: a copy of the list would have to be duplicated as soon as somebody moves.
        let total = world.players.count
        guard total > 0 else { return }

        var best: Player?
        var bestFee = 0
        for _ in 0..<40 {
            let p = world.players[random.int(0...(total - 1))]
            guard p.position.line == line, p.clubID != buyer.id, p.clubID != clubID, p.loanedFromClubID < 0, p.age <= 31,
                  range.contains(Double(p.overall)), !market.movedThisWindow.contains(p.id) else { continue }
            var fee = 0
            if p.clubID >= 0 {
                guard let seller = world.club(p.clubID), p.transferListed || seller.reputation <= buyer.reputation + 3 else { continue }
                let theirs = world.players(of: seller.id)
                // A seller keeps a squad it can play with: twenty players and cover in every line.
                guard theirs.count > 20, lineCount(line, in: theirs) > (ManagerCareer.lineMinimums.first { $0.line == line }?.count ?? 0) + 1 else { continue }
                let rank = theirs.filter { $0.overall > p.overall }.count
                let multiple = p.transferListed ? 0.9 : (rank < 3 ? 1.5 : (rank < 11 ? 1.25 : 1.05))
                fee = Int(Double(world.marketValue(of: p)) * multiple / 1_000) * 1_000
                guard fee <= buyer.transferBudget else { continue }
            }
            let wage = Economy.weeklyWage(overall: p.overall, age: p.age, reputation: buyer.reputation)
            guard wages + wage <= buyer.wageBudget else { continue }
            if best == nil || (p.overall, -p.id) > (best?.overall ?? 0, -(best?.id ?? 0)) {
                best = p
                bestFee = fee
            }
        }
        guard let target = best else { return }
        let from = target.clubID
        let wage = Economy.weeklyWage(overall: target.overall, age: target.age, reputation: buyer.reputation,
                                      variation: random.double(0.95, 1.12))
        world.transfer(playerID: target.id, to: buyer.id, fee: bestFee, wage: max(wage, from >= 0 ? target.weeklyWage : 0),
                       years: target.age >= 30 ? 1 : random.int(2...4))
        log(from >= 0 ? .transfer : .free, player: target, from: from, to: buyer.id, fee: bestFee)
        announce(target, from: from, to: buyer, fee: bestFee)
    }

    /// Deals between other clubs reach the inbox when they touch the user's own division.
    private mutating func announce(_ p: Player, from: Int, to buyer: Club, fee: Int) {
        let own = club
        let seller = world.club(from)
        func near(_ other: Club?) -> Bool { other.map { $0.league == own.league && $0.division == own.division } ?? false }
        guard near(buyer) || near(seller) else { return }
        if let seller {
            post(.news, title: "mc.inbox.market.deal.title", body: "mc.inbox.market.deal.body",
                 [p.fullName, seller.name, buyer.name, CareerText.money(fee)])
        } else {
            post(.news, title: "mc.inbox.market.free.title", body: "mc.inbox.market.free.body", [p.fullName, buyer.name])
        }
    }

    /// In winter, clubs tie down the players they want to keep before their contracts run out.
    private mutating func attemptRenewal(at other: Club) {
        let squad = world.players(of: other.id).sorted { ($0.overall, -$0.id) > ($1.overall, -$1.id) }
        let year = world.seasonYear
        guard let p = squad.prefix(16).first(where: { $0.contractEndYear <= year + 1 && $0.age < 34 && $0.loanedFromClubID < 0 }) else { return }
        let wage = Economy.weeklyWage(overall: p.overall, age: p.age, reputation: other.reputation, variation: random.double(0.95, 1.15))
        let years = p.age >= 31 ? 1 : random.int(2...4)
        world.updatePlayer(p.id) {
            $0.contractEndYear = year + 1 + years
            $0.weeklyWage = max(wage, $0.weeklyWage)
            $0.releaseClause = Economy.releaseClause(value: Economy.marketValue(of: $0, seasonYear: year), reputation: other.reputation)
        }
        log(.renewal, player: p, from: other.id, to: other.id, fee: 0)
        if other.league == club.league && other.division == club.division && p.overall >= squad[min(4, squad.count - 1)].overall {
            post(.news, title: "mc.inbox.market.renewal.title", body: "mc.inbox.market.renewal.body", [p.fullName, other.name])
        }
    }

    /// Other clubs bid for the players the user has listed and, now and then, for one who is not for sale.
    private mutating func bidForUserPlayers(_ others: [Club]) {
        let own = squad.filter { $0.loanedFromClubID < 0 }
        var targets: [(player: Player, unsolicited: Bool)] = []
        for p in own where p.transferListed && !market.offers.contains(where: { $0.playerID == p.id }) && random.chance(0.18) {
            targets.append((p, false))
        }
        if random.chance(0.03) {
            let wanted = own.filter { !$0.transferListed && $0.age <= 30 }.sorted { ($0.overall, -$0.id) > ($1.overall, -$1.id) }.prefix(8)
            if !wanted.isEmpty { targets.append((wanted[random.int(0...(wanted.count - 1))], true)) }
        }
        for target in targets {
            let p = target.player
            guard !market.offers.contains(where: { $0.playerID == p.id }) else { continue }
            let value = world.marketValue(of: p)
            var bidder: Club?
            for _ in 0..<14 {
                let other = random.pick(others)
                let level = Economy.squadLevel(reputation: other.reputation)
                guard Double(p.overall) >= level - (target.unsolicited ? 1 : 6), Double(p.overall) <= level + 12,
                      other.transferBudget >= value * 7 / 10,
                      world.playerIDs(of: other.id).count < ManagerCareer.squadMaximum - 1 else { continue }
                if target.unsolicited && other.reputation < club.reputation - 4 { continue }
                bidder = other
                break
            }
            guard let bidder else { continue }
            let opening = Double(value) * (target.unsolicited ? random.double(1.05, 1.35) : random.double(0.75, 1.05))
            let limit = min(Double(bidder.transferBudget), opening * random.double(1.05, 1.3))
            let fee = Int(min(opening, limit) / 1_000) * 1_000
            let ceiling = max(fee, Int(limit / 1_000) * 1_000)
            guard fee > 0 else { continue }
            let bid = IncomingOffer(id: market.takeID(), playerID: p.id, fromClubID: bidder.id, fee: fee, ceiling: ceiling,
                                    expiresOn: today + ManagerCareer.offerDays)
            market.offers.append(bid)
            post(.transfer, title: "mc.inbox.offer.title", body: "mc.inbox.offer.body",
                 [bidder.name, p.fullName, CareerText.money(fee)], action: InboxAction(.transferOffer, bid.id))
        }
    }
}
