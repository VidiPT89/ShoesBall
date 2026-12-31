import Foundation

extension PlayerCareer {
    // MARK: Calendar

    /// Moves the calendar on until a fixture of the footballer's club (or of his nation, when called up)
    /// has to be played, or until the season closes. With a fixture already waiting it changes nothing.
    @discardableResult
    mutating func advanceToNextMatch() -> PlayerCareerAdvance {
        while true {
            let step = advanceDay()
            if step != .dayPassed { return step }
        }
    }

    /// One day of the calendar. Stops, like `advanceToNextMatch`, at a fixture or at the end of the season.
    @discardableResult
    mutating func advanceDay() -> PlayerCareerAdvance {
        guard !retired else { return .retired }
        if let pending { return .match(pending) }
        if season.isOver { return .seasonEnded(finishSeason()) }
        startDay()
        let nations: Set<Int> = calledUp ? [player?.nation ?? -1] : []
        let report = SeasonRunner.simulateDay(world: &world, season: &season, userClubs: [clubID], userNations: nations)
        if let item = report.pending.first {
            let match = prepare(item)
            pending = match
            return .match(match)
        }
        return .dayPassed
    }

    /// The fixture the calendar is waiting for, as the season stores it.
    var pendingFixture: SeasonFixture? {
        guard let pending, let fixture = season.competition(pending.slot)?.fixture(pending.fixtureID) else { return nil }
        return SeasonFixture(slot: pending.slot, day: pending.day, fixture: fixture)
    }

    private mutating func startDay() {
        if let p = player {
            if p.injuryDays > 0 {
                injuredDaysRun += 1
            } else if injuredDaysRun > 0 {
                // Only a real lay-off is worth a card on the day he plays again.
                if injuredDaysRun >= 10 { returningAfterDays = injuredDaysRun }
                injuredDaysRun = 0
            }
        }
        let year = season.year, today = season.day
        offers.removeAll { $0.seasonYear != year || today > $0.expiresDay }
        if PlayerCareer.winterWindow.contains(season.day), lastWindowKey != season.year * 2 + 1 {
            lastWindowKey = season.year * 2 + 1
            generateOffers(summer: false)
        }
        if season.hasNationsCup, !callUpChecked, season.day >= PlayerCareer.callUpDay {
            callUpChecked = true
            if let p = player, p.isAvailable, world.nationalSquad(nationID: p.nation).contains(where: { $0.id == p.id }) {
                calledUp = true
                let nation = world.nation(p.nation)?.name ?? ""
                log("pc.event.calledUp", [.text(nation)])
                addMoment(.firstCallUp, [.text(nation)])
            }
        }
    }

    // MARK: Before the match

    private func isFinal(_ item: SeasonFixture) -> Bool {
        guard item.fixture.tie >= 0, let last = season.competition(item.slot)?.bracket.last else { return false }
        return last.contains { $0.id == item.fixture.tie }
    }

    private func teamName(_ id: Int, international: Bool) -> String {
        international ? (world.nation(id)?.name ?? "") : (world.club(id)?.name ?? "")
    }

    private mutating func prepare(_ item: SeasonFixture) -> PendingMatch {
        let international = item.slot.isInternational
        let userSide = international ? (player?.nation ?? -1) : clubID
        var match = PendingMatch(slot: item.slot, day: item.day, fixtureID: item.fixture.id, homeID: item.fixture.home,
                                 awayID: item.fixture.away, userTeam: item.fixture.home == userSide ? 0 : 1,
                                 status: .notInSquad, reason: .confidence, objectives: [], isFinal: isFinal(item),
                                 competition: world.competitionName(item.slot))
        guard let p = player else { return match }

        if international {
            // The national coach picks on ability alone; a called-up player is at least on the bench.
            if p.isAvailable {
                let eleven = SquadPicker.select(from: nationalSquad(with: p), formation: .f433)
                match.status = eleven.lineup.contains(p.id) ? .starter : .bench
                match.reason = .national
            } else {
                match.reason = p.injuryDays > 0 ? .injured : .suspended
            }
        } else {
            world.autoSelectLineup(clubID: item.fixture.home)
            world.autoSelectLineup(clubID: item.fixture.away)
            match.status = PlayerCareer.selectionStatus(confidence: coachConfidence, fitness: p.fitness, available: p.isAvailable)
            if p.injuryDays > 0 {
                match.reason = .injured
            } else if p.suspendedMatches > 0 {
                match.reason = .suspended
            } else if p.fitness < 50 && coachConfidence >= PlayerCareer.benchConfidence {
                match.reason = .tired
            } else if p.position == .gk, match.status == .bench, case .cup = item.slot {
                // The second goalkeeper gets the cup, as second goalkeepers do.
                match.status = .starter
                match.reason = .cupKeeper
            }
            if let club {
                let chosen = PlayerCareer.selection(from: world.players(of: club.id),
                                                    formation: club.tactic.formation, user: p, status: match.status)
                world.updateClub(club.id) {
                    $0.lineup = chosen.lineup
                    $0.bench = chosen.bench
                }
            }
        }

        if match.status != .notInSquad {
            var pool = CoachObjective.pool(for: p.position)
            random.shuffle(&pool)
            match.objectives = Array(pool.prefix(random.int(2...3)))
            if match.isFinal {
                addMoment(.firstFinal, [.text(match.competition), .text(teamName(match.opponentID, international: international))])
            }
        }
        return match
    }

    /// The nation's twenty-three with the footballer among them, numbered as a tournament squad.
    private func nationalSquad(with p: Player) -> [Player] {
        var squad = world.nationalSquad(nationID: p.nation)
        if !squad.contains(where: { $0.id == p.id }) {
            let keeper = p.position == .gk
            if let i = squad.lastIndex(where: { ($0.position == .gk) == keeper }) { squad[i] = p } else { squad.append(p) }
        }
        for i in squad.indices { squad[i].number = i + 1 }
        return squad
    }

    /// Both sides as they will line up, with the rules the competition imposes. No controller yet.
    private func baseSetup(_ match: PendingMatch, _ item: SeasonFixture) -> MatchSetup {
        var setup = SeasonRunner.matchSetup(for: item, world: world, season: season)
        guard match.isInternational, let p = player else { return setup }
        var team = match.userTeam == 0 ? setup.home : setup.away
        let squad = nationalSquad(with: p)
        guard let user = squad.first(where: { $0.id == p.id }) else { return setup }
        let chosen = PlayerCareer.selection(from: squad, formation: team.tactic.formation, user: user, status: match.status)
        let byID = Dictionary(uniqueKeysWithValues: squad.map { ($0.id, $0) })
        team.starters = chosen.lineup.compactMap { byID[$0] }
        team.bench = chosen.bench.compactMap { byID[$0] }
        if match.userTeam == 0 { setup.home = team } else { setup.away = team }
        return setup
    }

    /// The waiting fixture ready for the match engine: one controller, locked to the footballer,
    /// who is among the starters or on the bench as the coach decided. When he is not in the squad
    /// there is no controller and the match can only be watched or simulated.
    func matchSetupForPendingFixture(halfMinutes: Int = 6, difficulty: Difficulty = .professional) -> MatchSetup? {
        guard let pending, let item = pendingFixture else { return nil }
        var setup = baseSetup(pending, item)
        setup.rules.halfMinutes = halfMinutes
        setup.difficulty = difficulty
        if pending.status != .notInSquad {
            setup.controllers = [ControllerSetup(team: pending.userTeam, lockedPlayerID: playerID)]
        }
        return setup
    }

    /// Goals of the first leg, as this fixture's home and away sides scored them, when the waiting
    /// fixture is a second leg. A played second leg that ends level on aggregate needs extra time.
    var pendingAggregate: (home: Int, away: Int)? {
        guard let item = pendingFixture, let competition = season.competition(item.slot),
              case .aggregate(let home, let away) = competition.decider(for: item.fixture) else { return nil }
        return (home, away)
    }

    // MARK: Quick simulation

    /// Plays the waiting fixture with the quick model. Nothing is recorded: pass the result to `recordPendingResult`.
    func simulatePendingFixture() -> MatchResult? {
        guard let pending, let item = pendingFixture else { return nil }
        let setup = baseSetup(pending, item)
        var result = QuickSim.simulate(home: setup.home, away: setup.away, rules: setup.rules, seed: setup.seed,
                                       neutralVenue: item.fixture.neutral, aggregate: pendingAggregate)
        guard pending.status == .bench, let p = player, p.position != .gk else { return result }
        guard let mine = result.lines.firstIndex(where: { $0.playerID == playerID && $0.team == pending.userTeam }),
              !result.lines[mine].played else { return result }
        // The quick model sends on the strongest substitutes, which a youngster rarely is. A coach who
        // half trusts him gives him minutes anyway: he takes the place of one of the substitutes used.
        var rng = SeededRandom(seed: setup.seed ^ 0xCA3E_0B17)
        let chance = 0.25 + unlerp(PlayerCareer.benchConfidence, PlayerCareer.starterConfidence, coachConfidence) * 0.45
        guard rng.chance(chance) else { return result }
        let bench = Set((pending.userTeam == 0 ? setup.home : setup.away).bench.map(\.id))
        let used = result.lines.indices.filter {
            let line = result.lines[$0]
            return line.team == pending.userTeam && line.played && bench.contains(line.playerID) && line.position != .gk
        }
        guard let other = used.first(where: { result.lines[$0].position.line == p.position.line }) ?? used.first else { return result }
        PlayerCareer.swapIdentities(mine, other, in: &result)
        return result
    }

    /// Makes two players of a result trade places: everything one did is now the other's.
    private static func swapIdentities(_ a: Int, _ b: Int, in result: inout MatchResult) {
        let first = result.lines[a], second = result.lines[b]
        result.lines[a].playerID = second.playerID
        result.lines[a].name = second.name
        result.lines[a].position = second.position
        result.lines[b].playerID = first.playerID
        result.lines[b].name = first.name
        result.lines[b].position = first.position
        func other(_ id: Int) -> Int { id == first.playerID ? second.playerID : (id == second.playerID ? first.playerID : id) }
        for i in result.goals.indices {
            let scorer = result.goals[i].scorerID
            if scorer == first.playerID || scorer == second.playerID {
                result.goals[i].scorerID = other(scorer)
                result.goals[i].scorerName = scorer == first.playerID ? second.name : first.name
            }
            if let assist = result.goals[i].assistID { result.goals[i].assistID = other(assist) }
        }
        for i in result.shots.indices { result.shots[i].player = other(result.shots[i].player) }
        result.playerOfTheMatchID = other(result.playerOfTheMatchID)
    }

    // MARK: After the match

    /// Experience one match is worth.
    static func matchXP(minutes: Double, rating: Double, goals: Int, assists: Int, objectivesMet: Int, won: Bool) -> Int {
        var xp = 15 + min(minutes, 90) * 0.4
        xp += max(0, rating - 6) * 25
        xp += Double(goals * 30 + assists * 20 + objectivesMet * 25)
        if won { xp += 10 }
        return Int(xp.rounded())
    }

    /// Stores the result of the waiting fixture, played or simulated, in the world and in the career.
    /// A knockout result that leaves the tie level without a shootout is settled by one.
    /// Returns nil when there is no fixture waiting or the competition refuses the result.
    @discardableResult
    mutating func recordPendingResult(_ result: MatchResult) -> PlayerMatchReport? {
        guard let match = pending, let item = pendingFixture else { return nil }
        var result = result
        let before = player
        var accepted = SeasonRunner.record(result, for: item, world: &world, season: &season)
        if !accepted && result.homeShootout == nil {
            let homeWins = random.chance(0.5)
            result.homeShootout = homeWins ? 5 : 4
            result.awayShootout = homeWins ? 4 : 5
            result.wentToExtraTime = true
            accepted = SeasonRunner.record(result, for: item, world: &world, season: &season)
        }
        guard accepted else { return nil }
        pending = nil

        var report = PlayerMatchReport()
        report.international = match.isInternational
        report.status = match.status
        report.goalsFor = match.userTeam == 0 ? result.homeGoals : result.awayGoals
        report.goalsAgainst = match.userTeam == 0 ? result.awayGoals : result.homeGoals
        report.outcome = result.winner == nil ? .drawn : (result.winner == match.userTeam ? .won : .lost)
        let momentsBefore = moments.count
        let confidenceBefore = coachConfidence
        let opponent = teamName(match.opponentID, international: match.isInternational)

        if let line = result.lines.first(where: { $0.playerID == playerID && $0.team == match.userTeam }), line.played {
            let stats = line.stats
            report.played = true
            report.minutes = Int(stats.minutes.rounded())
            report.rating = stats.rating
            report.goals = stats.goals
            report.assists = stats.assists
            report.objectives = match.objectives.map {
                CoachObjectiveResult(objective: $0, met: $0.isMet(stats: stats, conceded: report.goalsAgainst))
            }
            let met = report.objectives.filter(\.met).count
            report.xpGained = PlayerCareer.matchXP(minutes: stats.minutes, rating: stats.rating, goals: stats.goals,
                                                   assists: stats.assists, objectivesMet: met, won: report.outcome == .won)
            gainXP(report.xpGained)
            note(line, in: result, match: match, report: report, opponent: opponent)
            if !match.isInternational {
                let failed = report.objectives.count - met
                let change = (stats.rating - 6.5) * 5 + Double(met) * 1.5 - Double(failed) * 0.75
                    + Double(stats.goals) * 1.5 + Double(stats.assists)
                coachConfidence = clamp(coachConfidence + clamp(change, -10, 10), 0, 100)
                relationships.change(teammates: stats.assists + (report.outcome == .won ? 1 : 0) - (line.sentOff ? 3 : 0),
                                     fans: stats.goals + (stats.rating >= 7.5 ? 2 : (stats.rating < 5.5 ? -2 : 0)),
                                     coach: met * 2 - failed)
            } else {
                relationships.change(fans: 1 + stats.goals)
            }
        }

        if !match.isInternational {
            // Whatever happened today, the coach's view drifts towards what the footballer's ability deserves.
            coachConfidence = clamp(coachConfidence + (meritConfidence() - coachConfidence) * 0.06, 0, 100)
            syncRole()
            if let after = player, let before {
                feats.bestSeasonGoals = max(feats.bestSeasonGoals, after.season.goals)
                feats.bestSeasonAssists = max(feats.bestSeasonAssists, after.season.assists)
                if after.injuryDays > before.injuryDays {
                    report.injuryDays = after.injuryDays
                    log("pc.event.injured", [.number(after.injuryDays)])
                }
                if after.suspendedMatches > before.suspendedMatches { log("pc.event.suspended", [.number(after.suspendedMatches)]) }
            }
        }
        report.newTraits = awardTraits()
        report.confidenceChange = coachConfidence - confidenceBefore
        report.newMoments = Array(moments.dropFirst(momentsBefore))
        lastReport = report
        return report
    }

    /// Counts what the footballer did towards his feats and marks the firsts of his career.
    private mutating func note(_ line: PlayerMatchLine, in result: MatchResult, match: PendingMatch, report: PlayerMatchReport,
                               opponent: String) {
        let stats = line.stats
        let clubName = club?.name ?? ""
        feats.goals += stats.goals
        feats.assists += stats.assists
        if stats.goals >= 3 { feats.hatTricks += 1 }
        if stats.rating >= 8 { feats.matchesRatedEight += 1 }
        if result.playerOfTheMatchID == playerID { feats.playerOfTheMatch += 1 }
        feats.tacklesWon += stats.tacklesWon
        feats.interceptions += stats.interceptions
        feats.saves += stats.saves
        if stats.passes >= 15 && stats.passesCompleted * 10 >= stats.passes * 9 { feats.tidyPassingMatches += 1 }
        feats.matchesWithoutCard = line.yellowCards > 0 || line.sentOff ? 0 : feats.matchesWithoutCard + 1
        let defensive = line.position.line.rawValue <= PitchLine.defence.rawValue || line.position == .dm
        if defensive && report.goalsAgainst == 0 && stats.minutes >= 60 { feats.cleanSheets += 1 }
        if match.isFinal { feats.finals += 1 }

        if match.isInternational {
            feats.caps += 1
            feats.internationalGoals += stats.goals
            seasonCaps += 1
            addMoment(.firstCap, [.text(world.nation(player?.nation ?? -1)?.name ?? ""), .text(opponent)])
            if stats.goals > 0 { addMoment(.firstInternationalGoal, [.text(opponent)]) }
        } else {
            feats.appearances += 1
            if match.status == .starter { feats.starts += 1 } else { feats.goalsFromTheBench += stats.goals }
            if isCaptain { feats.matchesAsCaptain += 1 }
            addMoment(.debut, [.text(clubName), .text(opponent)])
            if match.status == .starter { addMoment(.firstStart, [.text(clubName), .text(opponent)]) }
            if stats.goals > 0 { addMoment(.firstGoal, [.text(opponent)]) }
            if feats.appearances >= 100 { addMoment(.hundredAppearances, [.number(feats.goals)]) }
            if returningAfterDays > 0 {
                addMoment(.returnFromInjury, [.number(returningAfterDays)])
                returningAfterDays = 0
            }
        }
        if stats.assists > 0 { addMoment(.firstAssist, [.text(opponent)]) }
        if stats.goals >= 3 { addMoment(.firstHatTrick, [.text(opponent)]) }
        if result.playerOfTheMatchID == playerID {
            addMoment(.firstPlayerOfTheMatch, [.text(opponent), .text(String(format: "%.1f", stats.rating))])
        }
    }
}
