import Foundation

extension PlayerCareer {
    // MARK: Training

    private var currentWeek: Int { season.year * 100 + season.day / 7 }

    var trainingSessionsLeft: Int {
        trainingWeek == currentWeek ? max(0, PlayerCareer.trainingSessionsPerWeek - trainingSessions) : PlayerCareer.trainingSessionsPerWeek
    }

    private mutating func useTrainingSession() -> Bool {
        guard !retired, let p = player, p.injuryDays == 0, trainingSessionsLeft > 0 else { return false }
        if trainingWeek != currentWeek {
            trainingWeek = currentWeek
            trainingSessions = 0
        }
        trainingSessions += 1
        // Work on the training ground is tiring, and coaches notice who puts it in.
        world.updatePlayer(playerID) { $0.fitness = max(30, $0.fitness - 5) }
        relationships.change(coach: 1)
        coachConfidence = clamp(coachConfidence + 0.6, 0, 100)
        return true
    }

    /// One session between matches. Up to three a week, none while injured; returns nil when it cannot be held.
    /// Every fourth session with the same focus raises one of its attributes by a point.
    @discardableResult
    mutating func train(_ focus: PlayerTrainingFocus) -> PlayerTrainingResult? {
        guard let p = player, (focus == .goalkeeping) == (p.position == .gk) || focus == .physical, useTrainingSession() else { return nil }
        let earned = 18 + random.int(0...8)
        gainXP(earned)
        let count = (trainingCounts[focus.rawValue] ?? 0) + 1
        trainingCounts[focus.rawValue] = count
        var raised: Attributes.Key?
        if count % 4 == 0 {
            let key = focus.attributes[(count / 4 - 1) % focus.attributes.count]
            // Past thirty the legs no longer answer to training.
            if !(p.age >= 31 && Attributes.Key.physical.contains(key)) {
                apply([PlayerSkillEffect(attribute: key, amount: 1)])
                raised = key
            }
        }
        return PlayerTrainingResult(xp: earned, raised: raised, sessionsLeftThisWeek: trainingSessionsLeft)
    }

    /// The score of a playable drill, in place of an ordinary session: the better the medal, the more experience.
    @discardableResult
    mutating func applyDrillResult(score: Int, drillID: String = "") -> PlayerTrainingResult? {
        guard useTrainingSession() else { return nil }
        let medal = Challenges.drill(drillID)?.medal(for: score) ?? Challenges.genericMedal(for: score)
        let earned = [12, 22, 34, 48][medal.rawValue]
        gainXP(earned)
        return PlayerTrainingResult(xp: earned, raised: nil, sessionsLeftThisWeek: trainingSessionsLeft)
    }

    // MARK: Agent and offers

    static func transferWindow(day: Int) -> ClosedRange<Int>? {
        if summerWindow.contains(day) { return summerWindow }
        if winterWindow.contains(day) { return winterWindow }
        return nil
    }

    var isTransferWindowOpen: Bool { PlayerCareer.transferWindow(day: season.day) != nil }

    /// The agent's round of the clubs at the start of a window. Who calls depends on how good the footballer is,
    /// on his form and on how he has been playing.
    mutating func generateOffers(summer: Bool) {
        guard !retired, let p = player, p.loanedFromClubID < 0, let current = club else { return }
        let rating = p.season.appearances > 0 ? p.season.averageRating
            : (book.last.map { $0.appearances > 0 ? $0.averageRating : 6.5 } ?? 6.5)
        let promise = p.age <= 21 ? Double(p.potential - p.overall) * 0.25 : 0
        let appeal = Double(p.overall) + Double(p.form - 50) / 10 + (rating - 6.5) * 4 + promise
        let wantsLoan = p.age <= 23 && coachConfidence < 60

        var buyers: [Club] = []
        var borrowers: [Club] = []
        for other in world.clubs where other.id != current.id {
            let level = Economy.squadLevel(reputation: other.reputation)
            if level <= appeal + 8 && level >= appeal - 6 && other.reputation >= current.reputation - 5 { buyers.append(other) }
            if wantsLoan && level <= Double(p.overall) + 4 && level >= Double(p.overall) - 10 { borrowers.append(other) }
        }
        var count = summer ? 1 : (random.chance(0.5) ? 1 : 0)
        if rating >= 7 { count += 1 }
        if summer && random.chance(0.4) { count += 1 }

        let window = summer ? PlayerCareer.summerWindow : PlayerCareer.winterWindow
        var taken: Set<Int> = []
        for _ in 0..<count {
            let loan = !borrowers.isEmpty && (buyers.isEmpty || random.chance(0.4))
            let pool = (loan ? borrowers : buyers).filter { !taken.contains($0.id) }
            guard !pool.isEmpty else { continue }
            let bidder = random.pick(pool)
            taken.insert(bidder.id)
            let level = Economy.squadLevel(reputation: bidder.reputation)
            let role: SquadRole = Double(p.overall) >= level - 1 ? .starter : (Double(p.overall) >= level - 6 ? .rotation : .prospect)
            var offer = PlayerCareerOffer(id: nextOfferID, kind: loan ? .loan : .transfer, clubID: bidder.id, weeklyWage: p.weeklyWage,
                                          years: 1, role: role, fee: 0, seasonYear: season.year, expiresDay: window.upperBound)
            if !loan {
                let wage = Economy.weeklyWage(overall: p.overall, age: p.age, reputation: bidder.reputation,
                                              variation: random.double(1.0, 1.25))
                offer.weeklyWage = max(wage, p.weeklyWage * 105 / 100)
                offer.years = p.age >= 31 ? random.int(1...2) : random.int(2...4)
                let value = world.marketValue(of: p) * 11 / 10
                offer.fee = p.releaseClause > 0 ? min(value, p.releaseClause) : value
            }
            nextOfferID += 1
            offers.append(offer)
            log("pc.event.offerReceived", [.text(bidder.name), .key(offer.kind.key)])
        }
    }

    /// Asks the bidding club for a better wage, once. It may raise it, hold its terms or walk away.
    @discardableResult
    mutating func askForMore(_ offerID: Int) -> PlayerOfferReply {
        guard let i = offers.firstIndex(where: { $0.id == offerID }) else { return .notFound }
        guard !offers[i].negotiated, offers[i].kind == .transfer else {
            offers[i].negotiated = true
            return .finalTerms
        }
        offers[i].negotiated = true
        let roll = random.unit()
        if roll < 0.55 {
            let raise = random.double(1.08, 1.2)
            offers[i].weeklyWage = Int((Double(offers[i].weeklyWage) * raise / 10).rounded()) * 10
            return .improved(weeklyWage: offers[i].weeklyWage)
        }
        if roll < 0.8 { return .finalTerms }
        let name = world.club(offers[i].clubID)?.name ?? ""
        offers.remove(at: i)
        log("pc.event.offerWithdrawn", [.text(name)])
        return .withdrawn
    }

    mutating func rejectOffer(_ offerID: Int) {
        offers.removeAll { $0.id == offerID }
    }

    /// Takes the move. A fixture of the old club that was waiting is no longer the footballer's to play.
    @discardableResult
    mutating func acceptOffer(_ offerID: Int) -> Bool {
        guard !retired, let offer = offers.first(where: { $0.id == offerID }), offer.seasonYear == season.year,
              season.day <= offer.expiresDay, let p = player, let destination = world.club(offer.clubID),
              p.clubID != offer.clubID else { return false }
        let old = p.clubID
        switch offer.kind {
        case .transfer:
            world.transfer(playerID: playerID, to: offer.clubID, fee: offer.fee, wage: offer.weeklyWage, years: offer.years)
            log("pc.event.transferCompleted", [.text(destination.name)])
        case .loan:
            let number = world.freeNumber(in: offer.clubID, preferred: p.number)
            world.updatePlayer(playerID) {
                $0.clubID = offer.clubID
                $0.loanedFromClubID = old
                $0.number = number
            }
            log("pc.event.loanStarted", [.text(destination.name)])
        }
        world.autoSelectLineup(clubID: old)
        world.autoSelectLineup(clubID: offer.clubID)
        pending = nil
        offers = []
        isCaptain = false
        captaincyOffered = false
        seasonsAtClub = 0
        // A new dressing room and a new coach: trust starts from the role he was signed for.
        switch offer.role {
        case .starter: coachConfidence = 70
        case .rotation: coachConfidence = 52
        case .prospect: coachConfidence = 40
        }
        relationships = PlayerRelationships(teammates: 45, fans: offer.role == .starter ? 50 : 40, coach: 50)
        syncRole()
        addMoment(offer.kind == .transfer ? .firstTransfer : .firstLoan, [.text(destination.name)])
        return true
    }

    // MARK: Captaincy

    /// The armband goes to someone the dressing room and the coach both follow, and who has been around.
    private var deservesArmband: Bool {
        !isCaptain && !isOnLoan && seasonsAtClub >= 3 && relationships.teammates >= 70 && relationships.coach >= 60
            && coachConfidence >= PlayerCareer.starterConfidence
    }

    mutating func respondToCaptaincy(accept: Bool) {
        guard captaincyOffered else { return }
        captaincyOffered = false
        if accept {
            isCaptain = true
            relationships.change(teammates: 5, fans: 3)
            log("pc.event.captaincyAccepted")
            addMoment(.captaincy, [.text(club?.name ?? "")])
        } else {
            log("pc.event.captaincyDeclined")
        }
    }

    // MARK: End of season

    private func bookEntry(for p: Player, trophies: [CareerTrophy]) -> CareerBookEntry {
        var entry = CareerBookEntry()
        let club = world.club(p.clubID)
        entry.seasonYear = season.year
        entry.clubID = p.clubID
        entry.clubName = club?.name ?? ""
        entry.division = club?.division ?? 0
        entry.shirtNumber = p.number
        entry.age = p.age
        entry.overall = p.overall
        entry.appearances = p.season.appearances
        entry.goals = p.season.goals
        entry.assists = p.season.assists
        entry.averageRating = (p.season.averageRating * 100).rounded() / 100
        entry.caps = seasonCaps
        entry.trophies = trophies
        entry.bootID = p.boot
        entry.onLoan = p.loanedFromClubID >= 0
        return entry
    }

    /// The season that is being played, as it would enter the book today.
    var currentSeasonEntry: CareerBookEntry? {
        player.map { bookEntry(for: $0, trophies: []) }
    }

    /// Closes the season in the world, writes the page of the book and opens the next season.
    mutating func finishSeason() -> PlayerSeasonReview {
        guard let before = player, let clubBefore = world.club(before.clubID) else {
            season = world.makeSeason()
            return PlayerSeasonReview(entry: CareerBookEntry(), promoted: false, relegated: false, xpBonus: 0,
                                      contractRenewed: false, loanEnded: false, captaincyOffered: false, newAge: age)
        }
        let year = season.year
        let finished = season
        var entry = bookEntry(for: before, trophies: [])
        let summary = SeasonRunner.endSeason(world: &world, season: finished, protectedPlayers: [playerID])

        var trophies: [CareerTrophy] = []
        var promoted = false, relegated = false
        func add(_ kind: HonourKind, _ slot: SeasonSlot) {
            trophies.append(CareerTrophy(kind: kind, competition: world.competitionName(slot), year: year))
        }
        if let league = summary.leagues.first(where: { $0.league == clubBefore.league }) {
            if league.championID == clubBefore.id { add(.leagueTitle, .division(league: league.league, division: 0)) }
            if league.secondDivisionChampionID == clubBefore.id { add(.secondDivisionTitle, .division(league: league.league, division: 1)) }
            if league.cupWinnerID == clubBefore.id { add(.cup, .cup(league: league.league)) }
            promoted = league.promoted.contains(clubBefore.id)
            relegated = league.relegated.contains(clubBefore.id)
        }
        if summary.continentalWinnerID == clubBefore.id { add(.continental, .continental) }
        if calledUp && summary.nationsCupWinnerID == before.nation { add(.nationsCup, .nations) }
        entry.trophies = trophies
        // The league's individual prizes, when one of them is his.
        var awards: [PlayerAward] = []
        if let league = summary.leagues.first(where: { $0.league == clubBefore.league }) {
            if league.topScorer?.playerID == playerID { awards.append(.topScorer) }
            if league.bestPlayer?.playerID == playerID { awards.append(.bestPlayer) }
            if league.bestYoungPlayer?.playerID == playerID { awards.append(.bestYoungPlayer) }
        }
        entry.awards = awards
        book.append(entry)

        feats.bestSeasonGoals = max(feats.bestSeasonGoals, before.season.goals)
        feats.bestSeasonAssists = max(feats.bestSeasonAssists, before.season.assists)
        feats.trophies += trophies.count
        let bonus = 50 + before.season.appearances * 2 + trophies.count * 100 + awards.count * 120
        gainXP(bonus)

        season = world.makeSeason()
        log("pc.event.seasonEnded", [.text(clubBefore.name), .number(entry.appearances), .number(entry.goals)])
        for trophy in trophies { log("pc.event.trophy", [.text(trophy.competition)]) }
        for award in awards { log("pc.event.award." + award.rawValue) }
        if !awards.isEmpty { relationships.change(teammates: 2, fans: 5) }
        if let first = trophies.first { addMoment(.firstTrophy, [.text(first.competition), .text(clubBefore.name)]) }
        if promoted {
            log("pc.event.promoted", [.text(clubBefore.name)])
            addMoment(.promotion, [.text(clubBefore.name)])
        }
        if relegated { log("pc.event.relegated", [.text(clubBefore.name)]) }
        if !trophies.isEmpty || promoted { relationships.change(teammates: 4, fans: 6) }

        var loanEnded = false
        if before.loanedFromClubID >= 0, world.club(before.loanedFromClubID) != nil {
            let parent = before.loanedFromClubID
            let number = world.freeNumber(in: parent, preferred: before.number)
            world.updatePlayer(playerID) {
                $0.clubID = parent
                $0.loanedFromClubID = -1
                $0.number = number
            }
            world.autoSelectLineup(clubID: before.clubID)
            world.autoSelectLineup(clubID: parent)
            loanEnded = true
            seasonsAtClub = 0
            // The parent club's coach judges him on what he did while away.
            coachConfidence = clamp(40 + (entry.averageRating - 6.5) * 20 + Double(min(entry.appearances, 20)), 30, 75)
            relationships = PlayerRelationships(teammates: 50, fans: 45, coach: 50)
            log("pc.event.loanEnded", [.text(world.club(parent)?.name ?? "")])
        } else {
            seasonsAtClub += 1
        }

        let after = player ?? before
        let renewed = !loanEnded && after.contractEndYear != before.contractEndYear
        if renewed {
            log("pc.event.contractRenewed", [.number(max(1, after.contractEndYear - world.seasonYear)), .number(after.weeklyWage)])
        }
        if before.age == 31 { log("pc.event.decline") }

        coachConfidence = clamp(coachConfidence + (meritConfidence() - coachConfidence) * 0.3, 0, 100)
        syncRole()
        calledUp = false
        callUpChecked = false
        seasonCaps = 0
        offers = []
        lastWindowKey = season.year * 2
        generateOffers(summer: true)
        if deservesArmband {
            captaincyOffered = true
            log("pc.event.captaincyOffered", [.text(club?.name ?? "")])
        }
        awardTraits()
        return PlayerSeasonReview(entry: entry, promoted: promoted, relegated: relegated, xpBonus: bonus, contractRenewed: renewed,
                                  loanEnded: loanEnded, captaincyOffered: captaincyOffered, newAge: after.age)
    }

    // MARK: Retirement

    /// Ends the playing career, whenever the user chooses. The season under way goes into the book as it stands.
    @discardableResult
    mutating func retire() -> CareerMoment? {
        guard !retired, let p = player else { return nil }
        if p.season.appearances > 0 || book.isEmpty { book.append(bookEntry(for: p, trophies: [])) }
        // A player on loan hangs up his boots at the club that owns him.
        if p.loanedFromClubID >= 0, world.club(p.loanedFromClubID) != nil {
            let parent = p.loanedFromClubID
            world.updatePlayer(playerID) {
                $0.clubID = parent
                $0.loanedFromClubID = -1
            }
        }
        retired = true
        pending = nil
        offers = []
        captaincyOffered = false
        log("pc.event.retired")
        let appearances = p.career.appearances + p.season.appearances
        let goals = p.career.goals + p.season.goals
        return addMoment(.retirement, [.number(appearances), .number(goals)])
    }

    /// What a manager career needs to carry on in this world from the dugout of the footballer's last club.
    /// Nil until he has retired. The footballer himself leaves the squad.
    func becomeManagerPayload() -> ManagerHandover? {
        guard retired, let p = player, world.club(p.clubID) != nil else { return nil }
        var next = world
        next.removePlayers([playerID])
        next.autoSelectLineup(clubID: p.clubID)
        return ManagerHandover(world: next, season: season, clubID: p.clubID, firstName: p.firstName, lastName: p.lastName,
                               nationID: p.nation, age: p.age)
    }

    // MARK: Texts

    /// Every localisation key the career can hand to the interface.
    static var allTextKeys: [String] {
        var keys: [String] = []
        keys += PlayerArchetype.allCases.flatMap { [$0.nameKey, $0.descriptionKey] }
        keys += SelectionStatus.allCases.map(\.key) + SelectionReason.allCases.map(\.key)
        keys += CoachObjective.Kind.allCases.map { "pc.objective.\($0.rawValue)" }
        keys += CareerMomentKind.allCases.flatMap { [$0.titleKey, $0.bodyKey] }
        keys += PlayerSkillBranch.allCases.map(\.nameKey) + PlayerSkillTree.nodes.map(\.nameKey)
        keys += PlayerTrait.allCases.flatMap { [$0.nameKey, $0.featKey] }
        keys += PlayerOfferKind.allCases.map(\.key) + SquadRole.allCases.map { "pc.role.\($0.rawValue)" }
        keys += PlayerTrainingFocus.allCases.map(\.key)
        keys += Attributes.Key.allCases.map { "pc.attr.\($0.rawValue)" }
        keys += HonourKind.allCases.map { "pc.trophy.\($0.rawValue)" }
        keys += eventKeys
        return keys
    }

    static let eventKeys = [
        "pc.event.signed", "pc.event.traitEarned", "pc.event.skillUnlocked", "pc.event.calledUp", "pc.event.injured",
        "pc.event.suspended", "pc.event.offerReceived", "pc.event.offerWithdrawn", "pc.event.transferCompleted",
        "pc.event.loanStarted", "pc.event.loanEnded", "pc.event.captaincyOffered", "pc.event.captaincyAccepted",
        "pc.event.captaincyDeclined", "pc.event.seasonEnded", "pc.event.trophy", "pc.event.award.topScorer", "pc.event.award.bestPlayer",
        "pc.event.award.bestYoungPlayer", "pc.event.promoted", "pc.event.relegated",
        "pc.event.contractRenewed", "pc.event.decline", "pc.event.retired",
    ]
}
