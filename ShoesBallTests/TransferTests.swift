import XCTest
@testable import ShoesBallCore

final class TransferTests: XCTestCase {
    private func career(clubID: Int = CareerDriver.biggestClub, seed: UInt64 = 13) throws -> ManagerCareer {
        try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: clubID, seed: seed))
    }

    /// A squad player of a smaller club that the user can afford and his club can spare.
    private static func target(for career: ManagerCareer, maxValueShare: Double = 0.3) -> Player {
        let budget = Double(career.transferBudget)
        for club in career.world.clubs.sorted(by: { $0.reputation < $1.reputation }) where club.id != career.clubID {
            let squad = career.world.players(of: club.id).sorted { $0.overall > $1.overall }
            for p in squad.dropFirst(12) where ManagerCareer.canSpare(p, from: squad)
                && Double(career.world.marketValue(of: p)) * 1.2 < budget * maxValueShare && !p.transferListed {
                return p
            }
        }
        fatalError("no affordable player in the world")
    }

    /// Buys `target` at the asking price and on the wage he has in mind. Returns the replies of both stages.
    private static func buy(_ target: Player, career: inout ManagerCareer, role: SquadRole = .rotation)
        -> (talks: TransferNegotiation, club: NegotiationReply, player: NegotiationReply)? {
        guard case .success(let talks) = career.openNegotiation(playerID: target.id),
              case .success(let club) = career.offerFee(negotiationID: talks.id, fee: talks.askingFee),
              case .success(let player) = career.offerContract(negotiationID: talks.id,
                                                                ContractOffer(weeklyWage: talks.demandedWage + 20, years: 3, role: role)) else {
            return nil
        }
        return (career.negotiation(talks.id) ?? talks, club, player)
    }

    // MARK: Buying

    func testSuccessfulNegotiationMovesPlayerMoneyAndWage() throws {
        var career = try career()
        let target = TransferTests.target(for: career)
        let seller = try XCTUnwrap(career.world.club(target.clubID))
        let before = career.club
        let size = career.squad.count
        guard case .success(let talks) = career.openNegotiation(playerID: target.id) else { return XCTFail("talks refused") }
        XCTAssertEqual(talks.kind, .purchase)
        XCTAssertEqual(talks.stage, .club)
        XCTAssertGreaterThanOrEqual(talks.askingFee, career.world.marketValue(of: target))

        // A fair first offer is answered with a counter; meeting the price closes the first stage.
        let fair = talks.askingFee * 85 / 100
        guard case .success(let counter) = career.offerFee(negotiationID: talks.id, fee: fair) else { return XCTFail("offer refused") }
        XCTAssertEqual(counter.verdict, .countered)
        XCTAssertGreaterThanOrEqual(try XCTUnwrap(counter.counterFee), talks.askingFee)
        XCTAssertEqual(career.world.player(target.id)?.clubID, seller.id)
        guard case .success(let agreed) = career.offerFee(negotiationID: talks.id, fee: talks.askingFee) else { return XCTFail("offer refused") }
        XCTAssertEqual(agreed.verdict, .accepted)
        XCTAssertEqual(career.negotiation(talks.id)?.stage, .player)
        XCTAssertEqual(career.club.balance, before.balance, "money moved before the player agreed")

        // The player wants more than a token wage, then signs for what he asked.
        let low = ContractOffer(weeklyWage: talks.demandedWage * 9 / 10, years: 3, role: .rotation)
        guard case .success(let haggle) = career.offerContract(negotiationID: talks.id, low) else { return XCTFail("contract refused") }
        XCTAssertEqual(haggle.verdict, .countered)
        let asked = try XCTUnwrap(haggle.counterContract)
        XCTAssertGreaterThan(asked.weeklyWage, low.weeklyWage)
        var final = asked
        final.releaseClause = 0
        final.role = .starter
        guard case .success(let signed) = career.offerContract(negotiationID: talks.id, final) else { return XCTFail("contract refused") }
        XCTAssertEqual(signed.verdict, .completed)

        let moved = try XCTUnwrap(career.world.player(target.id))
        XCTAssertEqual(moved.clubID, career.clubID)
        XCTAssertEqual(moved.weeklyWage, final.weeklyWage)
        XCTAssertEqual(moved.contractEndYear, career.world.seasonYear + 3)
        XCTAssertEqual(moved.role, .starter)
        XCTAssertGreaterThan(moved.releaseClause, 0)
        XCTAssertEqual(career.squad.count, size + 1)
        XCTAssertEqual(career.club.balance, before.balance - talks.askingFee)
        XCTAssertEqual(career.club.transferBudget, before.transferBudget - talks.askingFee)
        XCTAssertEqual(career.world.club(seller.id)?.balance, seller.balance + talks.askingFee)
        XCTAssertFalse(career.world.playerIDs(of: seller.id).contains(target.id))
        XCTAssertEqual(career.negotiation(talks.id)?.stage, .completed)
        XCTAssertEqual(career.knowledgeLevel(of: target.id), 3)
        XCTAssertNotNil(career.notes[target.id])
        let entry = try XCTUnwrap(career.market.history.first)
        XCTAssertEqual(entry.kind, .transfer)
        XCTAssertEqual(entry.playerID, target.id)
        XCTAssertEqual(entry.fromClubID, seller.id)
        XCTAssertEqual(entry.toClubID, career.clubID)
        XCTAssertEqual(entry.fee, talks.askingFee)
        XCTAssertTrue(career.inbox.contains { $0.titleKey == "mc.inbox.signing.title" && $0.arguments.first == target.fullName })
        // He does not move again in the same window.
        XCTAssertEqual(career.openNegotiation(playerID: target.id).map(\.kind), .success(.renewal))
    }

    func testLowballOfferIsRejectedAndTalksCoolDown() throws {
        var career = try career()
        let target = TransferTests.target(for: career)
        guard case .success(let talks) = career.openNegotiation(playerID: target.id) else { return XCTFail("talks refused") }
        guard case .success(let reply) = career.offerFee(negotiationID: talks.id, fee: talks.askingFee * 3 / 10) else {
            return XCTFail("offer not answered")
        }
        XCTAssertEqual(reply.verdict, .rejected)
        XCTAssertEqual(reply.text.key, "mc.nego.club.lowball")
        XCTAssertEqual(career.negotiation(talks.id)?.stage, .collapsed)
        XCTAssertEqual(career.world.player(target.id)?.clubID, target.clubID)
        XCTAssertEqual(career.club.balance, try self.career().club.balance)
        XCTAssertEqual(career.offerFee(negotiationID: talks.id, fee: talks.askingFee), .failure(.notNegotiating))
        XCTAssertEqual(career.openNegotiation(playerID: target.id).map(\.id), .failure(.cooldown))
    }

    func testPatienceRunsOut() throws {
        var career = try career()
        let target = TransferTests.target(for: career)
        guard case .success(let talks) = career.openNegotiation(playerID: target.id) else { return XCTFail("talks refused") }
        var verdicts: [NegotiationVerdict] = []
        for _ in 0..<6 {
            guard case .success(let reply) = career.offerFee(negotiationID: talks.id, fee: talks.askingFee * 9 / 10) else { break }
            verdicts.append(reply.verdict)
        }
        XCTAssertEqual(verdicts.last, .rejected)
        XCTAssertTrue((3...4).contains(verdicts.count), "\(verdicts)")
        XCTAssertTrue(verdicts.dropLast().allSatisfy { $0 == .countered })
        XCTAssertEqual(career.world.player(target.id)?.clubID, target.clubID)
    }

    func testBudgetLimitsAreEnforced() throws {
        var career = try career(clubID: CareerDriver.smallestClub)
        let star = career.world.players(of: CareerDriver.biggestClub).sorted { $0.overall > $1.overall }[14]
        XCTAssertGreaterThan(career.world.marketValue(of: star), career.transferBudget)
        guard case .success(let talks) = career.openNegotiation(playerID: star.id) else { return XCTFail("talks refused") }
        XCTAssertEqual(career.offerFee(negotiationID: talks.id, fee: career.transferBudget + 1_000), .failure(.transferBudget))
        XCTAssertEqual(career.negotiation(talks.id)?.clubPatience, talks.clubPatience, "a refused offer cost patience")
        XCTAssertEqual(career.offerFee(negotiationID: talks.id, fee: -1), .failure(.invalidOffer))
        XCTAssertEqual(career.offerFee(negotiationID: talks.id, fee: 1_000, sellOnPercent: 80), .failure(.invalidOffer))

        // The wage budget stops a contract the club could not pay, for a free agent too.
        var rich = try self.career()
        let target = TransferTests.target(for: rich)
        guard case .success(let deal) = rich.openNegotiation(playerID: target.id),
              case .success = rich.offerFee(negotiationID: deal.id, fee: deal.askingFee) else { return XCTFail("talks refused") }
        let tooMuch = ContractOffer(weeklyWage: rich.remainingWageBudget + 10, years: 3)
        XCTAssertEqual(rich.offerContract(negotiationID: deal.id, tooMuch), .failure(.wageBudget))
        XCTAssertEqual(rich.offerContract(negotiationID: deal.id, ContractOffer(weeklyWage: 500, years: 9)), .failure(.invalidOffer))
        let bonus = ContractOffer(weeklyWage: deal.demandedWage, years: 3, signingBonus: rich.club.balance)
        XCTAssertEqual(rich.offerContract(negotiationID: deal.id, bonus), .failure(.balance))
        XCTAssertEqual(rich.world.player(target.id)?.clubID, target.clubID)
        XCTAssertEqual(rich.club.balance, try self.career().club.balance)

        // No room for a thirty-first player.
        var full = try self.career()
        var names = NameGenerator(existing: full.world.players)
        var rng = SeededRandom(seed: 5)
        while full.squad.count < ManagerCareer.squadMaximum {
            var extra = PlayerFactory.make(id: full.world.nextPlayerID, name: names.next(nation: Nations.all[0], rng: &rng),
                                           nation: Nations.all[0], age: 22, position: .cm, overall: 60, clubID: full.clubID,
                                           reputation: 50, seasonYear: full.world.seasonYear, role: .rotation, rng: &rng)
            extra.weeklyWage = 0
            full.world.addPlayer(extra)
        }
        XCTAssertEqual(full.openNegotiation(playerID: target.id).map(\.id), .failure(.squadFull))
        XCTAssertEqual(full.promoteYouth(full.academy[0].id), .failure(.squadFull))
    }

    func testTransfersOutsideTheWindowAreRefused() throws {
        var career = try career()
        let target = TransferTests.target(for: career)
        XCTAssertTrue(career.isTransferWindowOpen)
        guard case .success(let talks) = career.openNegotiation(playerID: target.id) else { return XCTFail("talks refused") }
        career.setTransferListed(true, playerID: career.squad[22].id)
        CareerDriver.advance(&career, toDay: TransferWindow.summer.upperBound + 2)
        XCTAssertFalse(career.isTransferWindowOpen)
        XCTAssertEqual(career.negotiation(talks.id)?.stage, .collapsed, "talks survived the deadline")
        XCTAssertEqual(career.offerFee(negotiationID: talks.id, fee: talks.askingFee), .failure(.notNegotiating))
        XCTAssertTrue(career.market.offers.isEmpty)
        XCTAssertTrue(career.inbox.contains { $0.titleKey == "mc.inbox.window.closed.title" })

        let other = TransferTests.target(for: career)
        XCTAssertEqual(career.openNegotiation(playerID: other.id).map(\.id), .failure(.windowClosed))
        XCTAssertEqual(career.openNegotiation(playerID: other.id, loan: true).map(\.id), .failure(.windowClosed))
        XCTAssertEqual(career.loanOut(playerID: career.squad[20].id), .failure(.windowClosed))
        XCTAssertEqual(career.world.player(other.id)?.clubID, other.clubID)

        // Contracts for the club's own players are not bound to the window.
        let own = career.squad[5]
        guard case .success(let renewal) = career.openNegotiation(playerID: own.id) else { return XCTFail("renewal refused") }
        XCTAssertEqual(renewal.kind, .renewal)
        XCTAssertEqual(renewal.stage, .player)

        CareerDriver.advance(&career, toDay: TransferWindow.winter.lowerBound + 1)
        XCTAssertTrue(career.isTransferWindowOpen)
        XCTAssertNotNil(try? career.openNegotiation(playerID: TransferTests.target(for: career).id).get())
    }

    // MARK: Free agents, renewals, loans

    func testFreeAgentSignsWithoutAFee() throws {
        var career = try career()
        let victim = career.world.players(of: 50)[8]
        career.world.release(playerID: victim.id)
        let balance = career.club.balance
        guard case .success(let talks) = career.openNegotiation(playerID: victim.id) else { return XCTFail("talks refused") }
        XCTAssertEqual(talks.kind, .freeAgent)
        XCTAssertEqual(talks.stage, .player)
        XCTAssertEqual(career.offerFee(negotiationID: talks.id, fee: 1_000), .failure(.notNegotiating))
        let offer = ContractOffer(weeklyWage: talks.demandedWage, years: 2, signingBonus: 5_000, goalBonus: 100)
        guard case .success(let reply) = career.offerContract(negotiationID: talks.id, offer) else { return XCTFail("contract refused") }
        XCTAssertEqual(reply.verdict, .completed)
        XCTAssertEqual(career.world.player(victim.id)?.clubID, career.clubID)
        XCTAssertEqual(career.club.balance, balance - 5_000)
        XCTAssertEqual(career.market.goalBonuses[victim.id], 100)
        XCTAssertEqual(career.market.history.first?.kind, .free)
    }

    func testRenewalAndRelease() throws {
        var career = try career()
        let player = career.squad.sorted { $0.overall > $1.overall }[8]
        guard case .success(let talks) = career.openNegotiation(playerID: player.id) else { return XCTFail("talks refused") }
        XCTAssertEqual(talks.kind, .renewal)
        let insult = ContractOffer(weeklyWage: max(10, talks.demandedWage / 2), years: 2)
        guard case .success(let first) = career.offerContract(negotiationID: talks.id, insult) else { return XCTFail("contract refused") }
        XCTAssertEqual(first.verdict, .countered)
        XCTAssertEqual(first.text.key, "mc.nego.player.insulted")
        guard case .success(let second) = career.offerContract(negotiationID: talks.id, insult) else { return XCTFail("contract refused") }
        XCTAssertEqual(second.verdict, .rejected)
        XCTAssertEqual(career.world.player(player.id)?.weeklyWage, player.weeklyWage)

        let other = career.squad.sorted { $0.overall > $1.overall }[9]
        guard case .success(let again) = career.openNegotiation(playerID: other.id) else { return XCTFail("talks refused") }
        let good = ContractOffer(weeklyWage: again.demandedWage, years: 4, releaseClause: 9_000_000, role: other.role)
        guard case .success(let done) = career.offerContract(negotiationID: again.id, good) else { return XCTFail("contract refused") }
        XCTAssertEqual(done.verdict, .completed)
        let renewed = try XCTUnwrap(career.world.player(other.id))
        XCTAssertEqual(renewed.clubID, career.clubID)
        XCTAssertEqual(renewed.contractEndYear, career.world.seasonYear + 4)
        XCTAssertEqual(renewed.weeklyWage, again.demandedWage)
        XCTAssertEqual(renewed.releaseClause, 9_000_000)

        let spare = career.squad.sorted { $0.overall < $1.overall }.first { career.canLeaveSquad($0) }!
        let balance = career.club.balance
        let cost = career.releaseCost(playerID: spare.id)
        XCTAssertGreaterThan(cost, 0)
        XCTAssertEqual(career.releasePlayer(spare.id), .success(cost))
        XCTAssertEqual(career.world.player(spare.id)?.clubID, -1)
        XCTAssertEqual(career.club.balance, balance - cost)
        XCTAssertNil(career.notes[spare.id])
        XCTAssertEqual(career.releasePlayer(spare.id), .failure(.playerUnavailable))
    }

    func testSquadCannotBeEmptiedBelowTheMinimum() throws {
        var career = try career()
        var released = 0
        for p in career.squad.sorted(by: { $0.overall < $1.overall }) {
            if case .success = career.releasePlayer(p.id) { released += 1 }
        }
        XCTAssertGreaterThan(released, 0)
        XCTAssertEqual(career.squad.count, ManagerCareer.squadMinimum)
        for minimum in ManagerCareer.lineMinimums {
            XCTAssertGreaterThanOrEqual(career.squad.filter { $0.position.line == minimum.line }.count, minimum.count)
        }
        XCTAssertEqual(career.releasePlayer(career.squad[0].id), .failure(.squadTooSmall))
        XCTAssertEqual(career.loanOut(playerID: career.squad[0].id), .failure(.squadTooSmall))
    }

    func testLoansInAndOutEndWithTheSeason() throws {
        var career = try career()
        let wanted = TransferTests.target(for: career)
        let owner = wanted.clubID
        guard case .success(let talks) = career.openNegotiation(playerID: wanted.id, loan: true) else { return XCTFail("loan talks refused") }
        XCTAssertEqual(talks.kind, .loan)
        if talks.askingWageShare > 0 {
            guard case .success(let low) = career.offerLoan(negotiationID: talks.id, wageSharePercent: talks.askingWageShare - 5) else {
                return XCTFail("loan offer refused")
            }
            XCTAssertEqual(low.verdict, .countered)
            XCTAssertEqual(low.counterWageShare, talks.askingWageShare)
        }
        guard case .success(let reply) = career.offerLoan(negotiationID: talks.id, wageSharePercent: talks.askingWageShare) else {
            return XCTFail("loan offer refused")
        }
        XCTAssertEqual(reply.verdict, .completed)
        let borrowed = try XCTUnwrap(career.world.player(wanted.id))
        XCTAssertEqual(borrowed.clubID, career.clubID)
        XCTAssertEqual(borrowed.loanedFromClubID, owner)
        XCTAssertEqual(borrowed.weeklyWage, wanted.weeklyWage)
        XCTAssertEqual(career.releasePlayer(wanted.id), .failure(.playerUnavailable))

        let sent = career.squad.sorted { $0.overall < $1.overall }.first { career.canLeaveSquad($0) && $0.id != wanted.id }!
        guard case .success(let taker) = career.loanOut(playerID: sent.id) else { return XCTFail("nobody took the loan") }
        XCTAssertNotEqual(taker, career.clubID)
        XCTAssertEqual(career.world.player(sent.id)?.clubID, taker)
        XCTAssertEqual(career.world.player(sent.id)?.loanedFromClubID, career.clubID)
        XCTAssertEqual(career.market.loans.count, 2)

        let userClub = career.clubID
        CareerDriver.playSeason(&career)
        XCTAssertTrue(career.market.loans.isEmpty)
        XCTAssertTrue(career.world.players.allSatisfy { $0.loanedFromClubID < 0 })
        if let back = career.world.player(sent.id), career.clubID == userClub {
            XCTAssertTrue(back.clubID == userClub || back.clubID == -1, "the loaned player ended at club \(back.clubID)")
        }
        if let home = career.world.player(wanted.id) { XCTAssertNotEqual(home.clubID, userClub) }
    }

    // MARK: Selling

    func testListedPlayersAttractOffersThatCanBeNegotiated() throws {
        var career = try career(clubID: CareerDriver.middleClub)
        let listed = career.squad.sorted { $0.overall > $1.overall }[12...15].map { $0 }
        for p in listed { career.setTransferListed(true, playerID: p.id) }
        XCTAssertTrue(listed.allSatisfy { career.world.player($0.id)?.transferListed == true })
        var sold: IncomingOffer?
        var rejected = false
        var improved = false
        while career.season.day < TransferWindow.summer.upperBound - 1 && sold == nil {
            if career.pendingFixture != nil { CareerDriver.playPending(&career) } else { career.advanceDay() }
            guard let bid = career.market.offers.first else { continue }
            XCTAssertTrue(career.inbox.contains { $0.action == InboxAction(.transferOffer, bid.id) })
            XCTAssertGreaterThanOrEqual(bid.ceiling, bid.fee)
            if !rejected {
                rejected = true
                XCTAssertEqual(try career.respondToOffer(bid.id, .reject).get().verdict, .rejected)
                XCTAssertNil(career.offer(bid.id))
                continue
            }
            if !improved && bid.ceiling > bid.fee + 2_000 {
                let reply = try career.respondToOffer(bid.id, .counter(fee: bid.ceiling * 3)).get()
                if reply.verdict == .countered {
                    improved = true
                    XCTAssertGreaterThan(try XCTUnwrap(reply.counterFee), bid.fee)
                    XCTAssertEqual(career.offer(bid.id)?.fee, reply.counterFee)
                    continue
                }
            }
            let current = try XCTUnwrap(career.offer(bid.id))
            let buyer = try XCTUnwrap(career.world.club(current.fromClubID))
            let balance = career.club.balance
            XCTAssertEqual(career.respondToOffer(bid.id, .counter(fee: current.fee)), .failure(.invalidOffer))
            XCTAssertEqual(try career.respondToOffer(bid.id, .accept).get().verdict, .completed)
            XCTAssertEqual(career.world.player(current.playerID)?.clubID, buyer.id)
            XCTAssertEqual(career.world.player(current.playerID)?.transferListed, false)
            XCTAssertEqual(career.club.balance, balance + current.fee)
            XCTAssertEqual(career.world.club(buyer.id)?.balance, buyer.balance - current.fee)
            XCTAssertNil(career.offer(bid.id))
            XCTAssertNil(career.notes[current.playerID])
            sold = current
        }
        XCTAssertNotNil(sold, "nobody bid for four listed players in a whole window")
        XCTAssertEqual(career.respondToOffer(12_345, .accept), .failure(.notNegotiating))
    }

    func testSellOnClauseIsPaidWhenThePlayerIsSold() throws {
        var career = try career()
        let target = TransferTests.target(for: career)
        let seller = target.clubID
        guard case .success(let talks) = career.openNegotiation(playerID: target.id) else { return XCTFail("talks refused") }
        // A share of the next sale makes a lower fee acceptable.
        let fee = Int((Double(talks.askingFee) / 1.12 / 1_000).rounded(.up)) * 1_000
        XCTAssertEqual(try career.offerFee(negotiationID: talks.id, fee: fee, sellOnPercent: 30).get().verdict, .accepted)
        XCTAssertEqual(try career.offerContract(negotiationID: talks.id, ContractOffer(weeklyWage: talks.demandedWage, years: 2)).get().verdict, .completed)
        XCTAssertEqual(career.market.sellOn[target.id], SellOnClause(clubID: seller, percent: 30))

        let bidder = career.world.clubs.first { $0.id != seller && $0.id != career.clubID && $0.transferBudget > 400_000 }!
        career.market.offers.append(IncomingOffer(id: 9_001, playerID: target.id, fromClubID: bidder.id, fee: 200_000, ceiling: 200_000,
                                                  expiresOn: career.today + 3))
        let balance = career.club.balance
        let sellerBalance = career.world.club(seller)!.balance
        XCTAssertEqual(try career.respondToOffer(9_001, .accept).get().verdict, .completed)
        XCTAssertEqual(career.club.balance, balance + 200_000 - 60_000)
        XCTAssertEqual(career.world.club(seller)!.balance, sellerBalance + 60_000)
        XCTAssertNil(career.market.sellOn[target.id])
    }

    // MARK: The rest of the world

    func testOtherClubsTradeDuringTheWindow() throws {
        var career = try career(clubID: CareerDriver.middleClub)
        let before = career.world
        CareerDriver.advance(&career, toDay: TransferWindow.summer.upperBound + 2)
        let deals = career.market.history.filter { $0.kind == .transfer && $0.fromClubID != career.clubID && $0.toClubID != career.clubID }
        XCTAssertGreaterThan(deals.count, 10, "only \(deals.count) deals between other clubs")
        XCTAssertLessThan(deals.count, 250)
        for deal in deals.prefix(40) {
            XCTAssertNotEqual(before.player(deal.playerID)?.clubID, deal.toClubID)
            XCTAssertEqual(before.player(deal.playerID)?.clubID, deal.fromClubID)
            XCTAssertGreaterThan(deal.fee, 0)
            XCTAssertFalse(deal.playerName.isEmpty)
        }
        XCTAssertEqual(Set(deals.map(\.playerID)).count, deals.count, "a player moved twice in one window")
        // Nobody touched the user's squad, and no club was left unable to field a team.
        XCTAssertEqual(Set(career.world.playerIDs(of: career.clubID)), Set(before.playerIDs(of: career.clubID)))
        for club in career.world.clubs {
            let squad = career.world.players(of: club.id)
            XCTAssertTrue((ManagerCareer.squadMinimum...ManagerCareer.squadMaximum).contains(squad.count), "\(club.name): \(squad.count)")
            XCTAssertGreaterThanOrEqual(squad.filter { $0.position == .gk }.count, 2)
            XCTAssertGreaterThanOrEqual(club.transferBudget, 0)
        }
        XCTAssertTrue(career.inbox.contains { $0.titleKey == "mc.inbox.market.deal.title" } || deals.count < 20)
        let dealsAfterDeadline = career.market.history.count
        CareerDriver.advance(&career, toDay: TransferWindow.summer.upperBound + 30)
        XCTAssertEqual(career.market.history.filter { $0.kind == .transfer }.count,
                       career.market.history.prefix(dealsAfterDeadline + 50).filter { $0.kind == .transfer }.count)
        XCTAssertEqual(career.market.history.filter { $0.kind == .transfer && $0.day > TransferWindow.summer.upperBound }.count, 0)

        CareerDriver.advance(&career, toDay: TransferWindow.winter.upperBound + 2)
        XCTAssertTrue(career.market.history.contains { $0.kind == .renewal && $0.fromClubID != career.clubID })
        XCTAssertTrue(career.market.history.contains { $0.kind == .transfer && TransferWindow.winter.contains($0.day) })
    }

    // MARK: Keys

    /// Every reply and message key the market can produce in these scenarios, for the catalogue test.
    static func emittedKeys() -> Set<String> {
        var keys: Set<String> = []
        guard var career = ManagerCareer.start(managerName: "Ilda Quaresma", clubID: CareerDriver.biggestClub, seed: 13) else { return keys }
        func note(_ result: Result<NegotiationReply, TransferError>) {
            if case .success(let reply) = result { keys.insert(reply.text.key) }
        }
        let first = target(for: career)
        if case .success(let talks) = career.openNegotiation(playerID: first.id) {
            note(career.offerFee(negotiationID: talks.id, fee: talks.askingFee * 9 / 10))
            note(career.offerFee(negotiationID: talks.id, fee: talks.askingFee))
            note(career.offerContract(negotiationID: talks.id, ContractOffer(weeklyWage: talks.demandedWage * 9 / 10, years: 3)))
            note(career.offerContract(negotiationID: talks.id, ContractOffer(weeklyWage: talks.demandedWage / 2, years: 3)))
            note(career.offerContract(negotiationID: talks.id, ContractOffer(weeklyWage: talks.demandedWage / 2, years: 3)))
        }
        let second = target(for: career, maxValueShare: 0.2)
        if case .success(let talks) = career.openNegotiation(playerID: second.id) {
            note(career.offerFee(negotiationID: talks.id, fee: talks.askingFee / 4))
        }
        if let bought = buy(target(for: career, maxValueShare: 0.1), career: &career) {
            keys.insert(bought.club.text.key)
            keys.insert(bought.player.text.key)
        }
        for topic in TalkTopic.allCases {
            for p in career.squad.prefix(12) {
                if let outcome = career.talk(to: p.id, topic: topic) { keys.insert(outcome.text.key) }
            }
        }
        for message in career.inbox {
            keys.insert(message.titleKey)
            keys.insert(message.bodyKey)
        }
        return keys
    }
}
