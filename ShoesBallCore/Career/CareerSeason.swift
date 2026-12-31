import Foundation

extension ManagerCareer {
    /// Closes the season that has run its 300 days and opens the next one: objectives are judged,
    /// loans end, the world moves on a year, contracts are settled and the academy brings in a new intake.
    @discardableResult
    mutating func finishSeason() -> SeasonSummary {
        let closing = club
        var entry = CareerSeason()
        entry.year = season.year
        entry.clubID = clubID
        entry.clubName = closing.name
        entry.division = closing.division
        entry.position = leaguePosition
        entry.record = record

        evaluateObjectives()
        entry.objectivesMet = board.objectives.filter { $0.status == .met }.count
        entry.objectivesTotal = board.objectives.count
        entry.confidence = board.confidence
        if board.confidence <= 0 { dismiss() }

        returnLoans()
        let before = squad
        // A manager without a club protects nobody: his old club is run by the game again.
        let summary = SeasonRunner.endSeason(world: &world, season: season, userClubs: status == .employed ? [clubID] : [])
        entry.trophies = world.honours(of: clubID).filter { $0.year == entry.year }.map(\.kind)
        seasons.append(entry)
        lastSummary = summary

        for p in before where world.player(p.id) == nil {
            forget(p.id)
            post(.news, title: "mc.inbox.retired.title", body: "mc.inbox.retired.body", [p.fullName, String(p.age)])
        }
        announceAwards(summary, league: closing.league)
        announceHonours(year: entry.year)

        market.negotiations.removeAll()
        market.offers.removeAll()
        market.movedThisWindow = []
        market.cooldowns = [:]
        ageAcademy()
        if status == .employed {
            settleExpiredContracts(summary.expiredUserContracts)
            completeSquad()
        }

        season = world.makeSeason()
        record = CareerRecord()
        pendingPress = nil
        drillsThisWeek = 0
        let own = Set(world.playerIDs(of: clubID))
        notes = notes.filter { own.contains($0.key) }
        for p in squad {
            var note = notes[p.id] ?? PlayerNote()
            note.minutes = 0
            note.minutesAtPromise = 0
            note.share = PlayerNote.expectedShare(for: p.role)
            note.weeksUnhappy = 0
            notes[p.id] = note
        }
        market.goalBonuses = market.goalBonuses.filter { own.contains($0.key) }
        market.sellOn = market.sellOn.filter { own.contains($0.key) }
        scouting.knowledge = scouting.knowledge.filter { world.player($0.key) != nil }

        if status == .employed {
            board.objectives = makeObjectives()
            runAcademyIntake()
            syncClubWithActivePlan()
            for i in plans.indices where plans[i].lineup.count < 11 { autoPickLineup(plan: i) }
            post(.board, title: "mc.inbox.season.start.title", body: "mc.inbox.season.start.body",
                 [String(season.year), world.competitionName(.division(league: club.league, division: club.division))])
        }
        return summary
    }

    private mutating func announceAwards(_ summary: SeasonSummary, league: Int) {
        guard let entry = summary.leagues.first(where: { $0.league == league }) else { return }
        let name = world.leagues.indices.contains(league) ? world.leagues[league].name : ""
        if let champion = world.club(entry.championID) {
            post(.news, title: "mc.inbox.champion.title", body: "mc.inbox.champion.body", [champion.name, name])
        }
        if let award = entry.bestPlayer {
            post(.news, title: "mc.inbox.award.best.title", body: "mc.inbox.award.best.body",
                 [award.playerName, world.club(award.clubID)?.name ?? "", name])
        }
        if let award = entry.topScorer {
            post(.news, title: "mc.inbox.award.scorer.title", body: "mc.inbox.award.scorer.body",
                 [award.playerName, String(Int(award.value)), name])
        }
        if let award = entry.bestYoungPlayer {
            post(.news, title: "mc.inbox.award.young.title", body: "mc.inbox.award.young.body",
                 [award.playerName, world.club(award.clubID)?.name ?? "", name])
        }
    }

    private mutating func announceHonours(year: Int) {
        for honour in world.honours(of: clubID) where honour.year == year {
            switch honour.kind {
            case .promotion, .secondDivisionTitle:
                post(.board, title: "mc.inbox.promoted.title", body: "mc.inbox.promoted.body", [club.name])
            case .leagueTitle, .cup, .continental:
                post(.board, title: "mc.inbox.honour.title", body: "mc.inbox.honour.body", [club.name, honour.competition])
            case .nationsCup:
                break
            }
        }
        if let last = seasons.last, last.division == 0, club.division == 1 {
            post(.board, title: "mc.inbox.relegated.title", body: "mc.inbox.relegated.body", [club.name])
        }
    }

    /// Contracts the manager let run out: the staff renew those worth keeping when that is delegated
    /// to them, and everybody else leaves as a free agent.
    private mutating func settleExpiredContracts(_ ids: [Int]) {
        let own = club
        let year = world.seasonYear
        let ranked = squad.sorted { ($0.overall, -$0.id) > ($1.overall, -$1.id) }.map(\.id)
        let level = Economy.squadLevel(reputation: own.reputation)
        for id in ids {
            guard let p = world.player(id), p.clubID == clubID, p.contractEndYear <= year else { continue }
            let rank = ranked.firstIndex(of: id) ?? ranked.count
            let promising = p.age <= 23 && Double(p.potential) >= level - 2
            let wanted = (rank < 20 || promising) && p.age < 35 && !note(for: id).wantsToLeave
            if delegateRenewals && wanted {
                let years = p.age >= 32 ? 1 : 2
                let wage = max(p.weeklyWage, Economy.weeklyWage(overall: p.overall, age: p.age, reputation: own.reputation))
                world.updatePlayer(id) {
                    $0.contractEndYear = year + years
                    $0.weeklyWage = wage
                    $0.releaseClause = Economy.releaseClause(value: Economy.marketValue(of: $0, seasonYear: year), reputation: own.reputation)
                }
                log(.renewal, player: p, from: clubID, to: clubID, fee: 0)
                post(.player, title: "mc.inbox.contract.staff.title", body: "mc.inbox.contract.staff.body", [p.fullName, String(years)])
            } else {
                world.release(playerID: id)
                forget(id)
                log(.release, player: p, from: clubID, to: -1, fee: 0)
                post(.player, title: "mc.inbox.contract.expired.title", body: "mc.inbox.contract.expired.body", [p.fullName])
            }
        }
    }

    /// A squad that could not field a team is filled up: first from the academy, then with free
    /// agents, and as a last resort with players from the lower leagues.
    private mutating func completeSquad() {
        let own = club
        let level = Economy.squadLevel(reputation: own.reputation)
        var added = 0
        func missingLine() -> PitchLine? {
            let squad = self.squad
            for minimum in ManagerCareer.lineMinimums where squad.filter({ $0.position.line == minimum.line }).count < minimum.count {
                return minimum.line
            }
            guard squad.count < ManagerCareer.squadMinimum else { return nil }
            // Short overall but covered everywhere: add where the squad is furthest from a normal one.
            func fill(_ target: (line: PitchLine, count: Int)) -> Double {
                Double(squad.filter { $0.position.line == target.line }.count) / Double(target.count)
            }
            return ManagerCareer.lineTargets.min { fill($0) < fill($1) }?.line
        }
        while let line = missingLine(), added < ManagerCareer.squadMinimum {
            added += 1
            if let youth = academy.filter({ $0.position.line == line && $0.age >= 17 }).max(by: { ($0.overall, -$0.id) < ($1.overall, -$1.id) }),
               case .success = promoteYouth(youth.id) {
                continue
            }
            let free = world.freeAgents.filter {
                $0.position.line == line && $0.age <= 32 && Double($0.overall) >= level - 9 && Double($0.overall) <= level + 3
            }
            if let signing = free.max(by: { ($0.overall, -$0.id) < ($1.overall, -$1.id) }) {
                let wage = Economy.weeklyWage(overall: signing.overall, age: signing.age, reputation: own.reputation)
                world.transfer(playerID: signing.id, to: clubID, fee: 0, wage: wage, years: 1)
                notes[signing.id] = PlayerNote(share: PlayerNote.expectedShare(for: signing.role))
                log(.free, player: signing, from: -1, to: clubID, fee: 0)
                continue
            }
            var names = NameGenerator(existing: world.players)
            let nation = Nations.all[own.league % Nations.count]
            let position = line == .goalkeeper ? Position.gk : random.pick(Position.allCases.filter { $0.line == line })
            var recruit = PlayerFactory.make(id: world.nextPlayerID, name: names.next(nation: nation, rng: &random), nation: nation,
                                             age: random.int(21...27), position: position,
                                             overall: Int((level - 5 + random.gaussian() * 2).rounded()), clubID: clubID,
                                             reputation: own.reputation, seasonYear: world.seasonYear, role: .rotation, rng: &random)
            recruit.number = world.freeNumber(in: clubID, preferred: 0)
            let id = world.addPlayer(recruit)
            notes[id] = PlayerNote(share: PlayerNote.expectedShare(for: .rotation))
        }
        if added > 0 {
            post(.board, title: "mc.inbox.squad.filled.title", body: "mc.inbox.squad.filled.body", [String(added)])
        }
    }
}
