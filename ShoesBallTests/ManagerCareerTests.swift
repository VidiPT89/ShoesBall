import XCTest
@testable import ShoesBallCore

final class ManagerCareerTests: XCTestCase {
    /// One season played from start to finish, shared by the tests that only read it.
    private static let played: (start: ManagerCareer, end: ManagerCareer, summary: SeasonSummary?, keys: Set<String>) = {
        let start = ManagerCareer.start(managerName: "Zeferino Abrantes", clubID: CareerDriver.middleClub, seed: 11)!
        var career = start
        var keys: Set<String> = []
        var lastSeen = 0
        let summary = CareerDriver.playSeason(&career) { career in
            for message in career.inbox where message.id > lastSeen {
                keys.insert(message.titleKey)
                keys.insert(message.bodyKey)
            }
            lastSeen = career.inbox.first?.id ?? lastSeen
            for objective in career.board.objectives { keys.insert(objective.descriptionKey) }
            if let press = career.pendingPress {
                keys.insert(press.questionKey)
                press.answers.forEach { keys.insert($0.key) }
                career.answerPress(career.season.day % 3)
            }
        }
        return (start, career, summary, keys)
    }()

    // MARK: Starting

    func testStartAtExistingClub() throws {
        for clubID in [0, 37, 95] {
            let career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: clubID, seed: 5))
            XCTAssertEqual(career.clubID, clubID)
            XCTAssertEqual(career.managerName, "Ilda Quaresma")
            XCTAssertEqual(career.status, .employed)
            XCTAssertEqual(career.season.day, 0)
            XCTAssertEqual(career.plans.count, 3)
            XCTAssertTrue(career.plans.allSatisfy { $0.lineup.count == 11 && $0.bench.count == 7 })
            XCTAssertEqual(Set(career.board.objectives.map(\.kind)), Set(ObjectiveKind.allCases))
            XCTAssertTrue((1...99).contains(career.board.confidence))
            XCTAssertTrue((5...8).contains(career.academy.count))
            XCTAssertTrue(career.academy.allSatisfy { (16...18).contains($0.age) && $0.potential >= $0.overall })
            XCTAssertEqual(career.scouting.scouts.count, 1)
            XCTAssertFalse(career.inbox.isEmpty)
            XCTAssertNil(career.pendingFixture)
            XCTAssertNotNil(career.nextFixture)
        }
        XCTAssertNil(ManagerCareer.start(managerName: "Nobody", clubID: 96))
    }

    func testStartWithCreatedClub() throws {
        let kit = Kit(pattern: .hoops, primary: RGB(0x7C3AED), secondary: RGB(0xF7F3EA), shorts: RGB(0xF7F3EA), socks: RGB(0x7C3AED))
        let away = Kit(pattern: .plain, primary: RGB(0xF7F3EA), secondary: RGB(0x7C3AED), shorts: RGB(0x7C3AED), socks: RGB(0xF7F3EA))
        let crest = Crest(shape: 2, division: 3, symbol: 5, primary: RGB(0x7C3AED), secondary: RGB(0xF7F3EA), accent: RGB(0xFCBB00))
        let before = World.generate()
        let weakest = before.clubs(inLeague: 2, division: 1).min { ($0.reputation, $0.id) < ($1.reputation, $1.id) }!
        let career = try XCTUnwrap(ManagerCareer.startWithNewClub(managerName: "Ilda Quaresma", clubName: "Lanternas de Vau Fundo",
                                                                   shortName: "lvf", kit: kit, awayKit: away, crest: crest,
                                                                   stadiumName: "Campo das Lanternas", leagueIndex: 2, seed: 9))
        let club = career.club
        XCTAssertEqual(club.id, weakest.id)
        XCTAssertEqual(club.name, "Lanternas de Vau Fundo")
        XCTAssertEqual(club.shortName, "LVF")
        XCTAssertEqual(club.homeKit, kit)
        XCTAssertEqual(club.awayKit, away)
        XCTAssertEqual(club.crest, crest)
        XCTAssertEqual(club.stadium.name, "Campo das Lanternas")
        XCTAssertTrue(club.isUserCreated)
        XCTAssertEqual(club.league, 2)
        XCTAssertEqual(club.division, 1)
        XCTAssertEqual(career.world.clubs.count, 96)
        XCTAssertFalse(career.world.clubs.contains { $0.name == weakest.name })

        let squad = career.squad
        XCTAssertTrue((ManagerCareer.squadMinimum...ManagerCareer.squadMaximum).contains(squad.count))
        XCTAssertGreaterThanOrEqual(squad.filter { $0.position == .gk }.count, 2)
        XCTAssertTrue(Set(squad.map(\.id)).isDisjoint(with: before.playerIDs(of: weakest.id)))
        XCTAssertEqual(Set(squad.map(\.number)).count, squad.count)
        // A second-division squad: around the level of the others in that division.
        let level = Double(squad.map(\.overall).reduce(0, +)) / Double(squad.count)
        let others = before.clubs(inLeague: 2, division: 1).flatMap { before.players(of: $0.id) }
        let divisionLevel = Double(others.map(\.overall).reduce(0, +)) / Double(others.count)
        XCTAssertEqual(level, divisionLevel, accuracy: 4)
        XCTAssertEqual(career.world.matchTeam(for: club.id).starters.count, 11)
        XCTAssertNil(ManagerCareer.startWithNewClub(managerName: "x", clubName: "y", shortName: "y", kit: kit, awayKit: away,
                                                    crest: crest, stadiumName: "z", leagueIndex: 7))
    }

    // MARK: Seasons

    func testFullSeasonEndsWithChampionAndNewSeason() throws {
        let (start, career, summary, _) = ManagerCareerTests.played
        let finished = try XCTUnwrap(summary)
        XCTAssertEqual(finished.year, start.season.year)
        XCTAssertEqual(finished.leagues.count, 4)
        XCTAssertTrue(finished.leagues.allSatisfy { $0.championID >= 0 && $0.cupWinnerID >= 0 })
        XCTAssertTrue(finished.leagues.allSatisfy { $0.topScorer != nil && $0.bestPlayer != nil && $0.bestYoungPlayer != nil })
        XCTAssertGreaterThanOrEqual(finished.continentalWinnerID, 0)
        XCTAssertEqual(career.season.year, start.season.year + 1)
        XCTAssertEqual(career.season.day, 0)
        XCTAssertEqual(career.world.seasonYear, start.world.seasonYear + 1)
        XCTAssertEqual(career.seasons.count, 1)
        XCTAssertEqual(career.lastSummary, finished)

        let entry = career.seasons[0]
        XCTAssertGreaterThanOrEqual(entry.record.played, 22 + 1)
        XCTAssertEqual(entry.record.won + entry.record.drawn + entry.record.lost, entry.record.played)
        XCTAssertTrue((1...12).contains(entry.position))
        XCTAssertEqual(entry.objectivesTotal, 4)
        XCTAssertEqual(career.record.played, 0)
        XCTAssertTrue(career.board.objectives.allSatisfy { $0.status == .pending })
        XCTAssertNotNil(career.nextFixture)
        // The user's own players took part: they have career appearances and the minutes were counted.
        XCTAssertGreaterThan(career.squad.map(\.career.appearances).reduce(0, +), 200)
        XCTAssertGreaterThan(entry.record.youthMinutes, 0)
        XCTAssertEqual(career.museum, career.world.honours(of: career.clubID))
    }

    func testUserMatchesStopTheCalendar() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: 20, seed: 3))
        let step = career.advanceToNextMatch()
        XCTAssertEqual(step.stop, .matchDay)
        let fixture = try XCTUnwrap(career.pendingFixture)
        XCTAssertEqual(step.pendingFixture, fixture)
        XCTAssertTrue(fixture.fixture.involves(20))
        XCTAssertEqual(fixture.day, career.season.day)
        let day = career.season.day
        XCTAssertEqual(career.advanceDay().stop, .matchDay)
        XCTAssertEqual(career.season.day, day, "the day closed with the user's match still to play")

        let setup = try XCTUnwrap(career.matchSetupForPendingFixture(halfMinutes: 4, difficulty: .worldClass))
        XCTAssertEqual(setup.rules.halfMinutes, 4)
        XCTAssertEqual(setup.difficulty, .worldClass)
        XCTAssertEqual(setup.controllers.count, 1)
        let userTeam = fixture.fixture.home == 20 ? setup.home : setup.away
        XCTAssertEqual(setup.controllers[0].team, fixture.fixture.home == 20 ? 0 : 1)
        XCTAssertEqual(userTeam.clubID, 20)
        XCTAssertEqual(userTeam.starters.count, 11)

        let result = try XCTUnwrap(career.simulatePendingFixture())
        XCTAssertEqual(career.season.day, day)
        XCTAssertTrue(career.recordPendingResult(result))
        XCTAssertEqual(career.season.day, day + 1)
        XCTAssertNil(career.pendingFixture)
        XCTAssertEqual(career.record.played, 1)
        XCTAssertFalse(career.recordPendingResult(result))
        XCTAssertTrue(career.inbox.contains { $0.titleKey.hasPrefix("mc.inbox.match.") })
        // Everybody else played that day too.
        let table = career.season.competition(.division(league: career.club.league, division: career.club.division))!.table()
        XCTAssertTrue(table.allSatisfy { $0.played == 1 })
    }

    func testActivePlanIsWhatTheTeamPlays() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: 20, seed: 3))
        var tactic = Tactic.preset(for: .pressing, formation: .f343)
        tactic.instructions[9] = .cutInside
        career.setTactic(tactic, plan: 2)
        career.autoPickLineup(plan: 2)
        career.renamePlan(2, to: "  Chasing the game ")
        career.setActivePlan(2)
        XCTAssertEqual(career.currentPlan.customName, "Chasing the game")
        let team = career.world.matchTeam(for: 20)
        XCTAssertEqual(team.tactic, tactic)
        XCTAssertEqual(team.starters.map(\.id), career.plans[2].lineup)

        // A manager's own choice is respected, strange as it may be.
        var lineup = career.plans[0].lineup
        lineup.swapAt(3, 9)
        career.setLineup(lineup + [999_999], bench: career.plans[0].bench + lineup, plan: 0)
        career.setActivePlan(0)
        XCTAssertEqual(career.plans[0].lineup, lineup)
        XCTAssertEqual(career.plans[0].bench.count, 7)
        XCTAssertEqual(career.world.matchTeam(for: 20).starters.map(\.id), lineup)

        var takers = SetPieceTakers()
        takers.penalties = lineup[10]
        takers.captain = lineup[1]
        career.setSetPieceTakers(takers)
        let used = career.effectiveSetPieceTakers
        XCTAssertEqual(used.penalties, lineup[10])
        XCTAssertEqual(used.captain, lineup[1])
        XCTAssertTrue(lineup.contains(used.freeKicks))
        XCTAssertTrue(lineup.contains(used.cornersLeft))
        XCTAssertTrue(lineup.contains(used.cornersRight))
    }

    func testFiveSeasonsKeepSquadsAndFinancesSane() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: CareerDriver.smallestClub, seed: 21))
        let started = Date()
        for round in 1...5 {
            var academyBefore = Set(career.academy.map(\.id))
            let clubBefore = career.clubID
            let summary = try XCTUnwrap(CareerDriver.playSeason(&career))
            XCTAssertTrue(summary.leagues.allSatisfy { $0.championID >= 0 })
            XCTAssertEqual(career.seasons.count, round)
            XCTAssertEqual(career.world.clubs.count, 96)
            for club in career.world.clubs {
                let squad = career.world.players(of: club.id)
                XCTAssertTrue((ManagerCareer.squadMinimum...ManagerCareer.squadMaximum).contains(squad.count),
                              "\(club.name) has \(squad.count) players after season \(round)")
                XCTAssertGreaterThanOrEqual(squad.filter { $0.position == .gk }.count, 2, "\(club.name) is short of goalkeepers")
                let bounds = Economy.balanceBounds(reputation: club.reputation)
                XCTAssertTrue(bounds.contains(club.balance), "\(club.name) has a balance of \(club.balance)")
                XCTAssertGreaterThan(club.wageBudget, 0)
                XCTAssertEqual(career.world.matchTeam(for: club.id).starters.count, 11)
                XCTAssertTrue(squad.allSatisfy { $0.loanedFromClubID < 0 }, "a loan outlived the season")
            }
            // The academy brought in a new intake.
            academyBefore.formIntersection(career.academy.map(\.id))
            let fresh = career.academy.filter { !academyBefore.contains($0.id) }
            if career.clubID == clubBefore {
                XCTAssertTrue((5...8).contains(fresh.count), "intake of \(fresh.count)")
                XCTAssertTrue(career.inbox.contains { $0.titleKey == "mc.inbox.academy.intake.title" && $0.seasonYear == career.season.year })
            } else {
                // A manager who changed clubs found another academy there.
                XCTAssertGreaterThanOrEqual(fresh.count, 5)
            }
            XCTAssertTrue(career.academy.allSatisfy { $0.age < ManagerCareer.academyLeavingAge })
            XCTAssertLessThanOrEqual(career.inbox.count, ManagerCareer.inboxLimit)
            XCTAssertEqual(career.status, .employed)
            XCTAssertEqual(career.squad.count, Set(career.notes.keys).intersection(career.squad.map(\.id)).count)
        }
        XCTAssertEqual(career.world.seasonYear, World.firstSeasonYear + 5)
        XCTAssertEqual(career.world.history.count, 5)
        let players = career.world.players.count
        XCTAssertTrue((2_100...3_000).contains(players), "\(players) players after five seasons")
        let elapsed = Date().timeIntervalSince(started)
        print(String(format: "five managed seasons in %.2f s", elapsed))
        XCTAssertLessThan(elapsed, 10)
    }

    // MARK: Board

    func testConfidenceFallsWithDefeatsUntilTheSack() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: CareerDriver.biggestClub, seed: 4))
        let oldClub = career.clubID
        var history = [career.board.confidence]
        var matches = 0
        while career.status == .employed && matches < 60 {
            guard career.advanceToNextMatch().stop == .matchDay, let fixture = career.pendingFixture,
                  let result = career.simulatePendingFixture() else { break }
            let lost = CareerDriver.heavyDefeat(result, userIsHome: fixture.fixture.home == oldClub)
            XCTAssertTrue(career.recordPendingResult(lost))
            history.append(career.board.confidence)
            matches += 1
        }
        XCTAssertLessThan(history[5], history[0])
        XCTAssertEqual(history, history.sorted(by: >).map { $0 }, "confidence rose after a defeat")
        XCTAssertEqual(career.status, .sacked, "still in the job after \(matches) defeats")
        XCTAssertEqual(career.board.confidence, 0)
        XCTAssertTrue((2...3).contains(career.jobOffers.count))
        XCTAssertEqual(Set(career.jobOffers.map(\.clubID)).count, career.jobOffers.count)
        XCTAssertFalse(career.jobOffers.contains { $0.clubID == oldClub })
        XCTAssertTrue(career.inbox.contains { $0.titleKey == "mc.inbox.board.sacked.title" })
        XCTAssertEqual(career.inbox.filter { $0.action?.kind == .jobOffer }.count, career.jobOffers.count)

        // Nothing moves until a job is taken.
        let day = career.season.day
        XCTAssertEqual(career.advanceToNextMatch().stop, .sacked)
        XCTAssertEqual(career.season.day, day)
        XCTAssertNil(career.pendingFixture)
        XCTAssertFalse(career.acceptOffer(-5))

        let offer = career.jobOffers[0]
        XCTAssertTrue(career.acceptOffer(offer.id))
        XCTAssertEqual(career.clubID, offer.clubID)
        XCTAssertEqual(career.status, .employed)
        XCTAssertTrue(career.jobOffers.isEmpty)
        XCTAssertEqual(career.board.confidence, Board.startingConfidence)
        XCTAssertEqual(career.plans[0].lineup.count, 11)
        XCTAssertTrue(career.plans[0].lineup.allSatisfy { career.world.player($0)?.clubID == offer.clubID })
        XCTAssertNotNil(CareerDriver.playSeason(&career))
        XCTAssertEqual(career.season.day, 0)
        XCTAssertEqual(career.seasons.count, 1)
    }

    func testWinsRaiseConfidenceAndObjectivesAreJudged() throws {
        let (start, career, _, _) = ManagerCareerTests.played
        XCTAssertEqual(start.board.objectives.count, 4)
        let league = start.board.objectives.first { $0.kind == .leaguePosition }!
        XCTAssertTrue((1...10).contains(league.target))
        XCTAssertFalse(league.descriptionKey.isEmpty)
        XCTAssertTrue(career.inbox.contains { $0.titleKey.hasPrefix("mc.inbox.board.season.") } || career.inbox.count == ManagerCareer.inboxLimit)

        var winning = start
        XCTAssertEqual(winning.advanceToNextMatch().stop, .matchDay)
        let fixture = winning.pendingFixture!
        var result = winning.simulatePendingFixture()!
        result.homeGoals = fixture.fixture.home == winning.clubID ? 2 : 0
        result.awayGoals = fixture.fixture.home == winning.clubID ? 0 : 2
        XCTAssertTrue(winning.recordPendingResult(result))
        XCTAssertGreaterThan(winning.board.confidence, start.board.confidence)
        XCTAssertGreaterThan(winning.board.lastChange, 0)
    }

    // MARK: Squad

    func testTalksHaveConsequencesAndCooldowns() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: 20, seed: 3))
        let player = career.squad[4]
        career.world.updatePlayer(player.id) { $0.form = 80; $0.morale = 60 }
        let praise = try XCTUnwrap(career.talk(to: player.id, topic: .praise))
        XCTAssertTrue(praise.wentWell)
        XCTAssertGreaterThan(praise.moraleChange, 0)
        XCTAssertEqual(career.world.player(player.id)?.morale, 60 + praise.moraleChange)
        XCTAssertEqual(praise.text.arguments, [player.fullName])
        XCTAssertNil(career.talk(to: player.id, topic: .praise), "the same talk twice in a day")
        XCTAssertEqual(career.talkCooldown(with: player.id, topic: .praise), ManagerCareer.talkCooldownDays)

        let unfair = try XCTUnwrap(career.talk(to: player.id, topic: .criticise))
        XCTAssertFalse(unfair.wentWell)
        XCTAssertLessThan(unfair.moraleChange, 0)

        let promise = try XCTUnwrap(career.talk(to: player.id, topic: .promiseMinutes))
        XCTAssertTrue(promise.wentWell)
        XCTAssertGreaterThanOrEqual(career.note(for: player.id).promiseDeadline, 0)
        XCTAssertNil(career.talk(to: 999_999, topic: .praise))
        let stranger = career.world.players(of: 21)[0]
        XCTAssertNil(career.talk(to: stranger.id, topic: .praise))

        CareerDriver.advance(&career, toDay: ManagerCareer.talkCooldownDays + 1)
        XCTAssertEqual(career.talkCooldown(with: player.id, topic: .praise), 0)
        XCTAssertNotNil(career.talk(to: player.id, topic: .praise))
    }

    func testBrokenPromiseAndLackOfMinutesHurtMorale() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: 20, seed: 3))
        // A starter who never plays: left out of every plan.
        let plan = career.plans[0]
        let benched = career.squad.first { $0.role == .starter && plan.lineup.contains($0.id) && $0.position != .gk }!
        let replacement = career.squad.first { !plan.lineup.contains($0.id) && $0.position.line == benched.position.line }!
        let lineup = plan.lineup.map { $0 == benched.id ? replacement.id : $0 }
        // The bench is full of others, so that nobody fills an empty seat with him.
        let bench = career.squad.filter { !lineup.contains($0.id) && $0.id != benched.id }
            .sorted { ($0.position == .gk ? 1 : 0, $0.overall) > ($1.position == .gk ? 1 : 0, $1.overall) }.prefix(7).map(\.id)
        for index in 0..<3 { career.setLineup(lineup, bench: bench, plan: index) }
        XCTAssertNotNil(career.talk(to: benched.id, topic: .promiseMinutes))
        let moraleAfterPromise = career.world.player(benched.id)!.morale
        CareerDriver.advance(&career, toDay: 60)
        let now = career.world.player(benched.id)!
        // He may have covered for an injury, but never for the two matches' worth he was promised.
        XCTAssertLessThan(career.note(for: benched.id).minutes, ManagerCareer.promiseMinutes)
        XCTAssertLessThanOrEqual(now.morale, moraleAfterPromise - 10)
        XCTAssertTrue(career.note(for: benched.id).wantsToLeave)
        XCTAssertTrue(career.inbox.contains { $0.titleKey == "mc.inbox.promise.broken.title" && $0.action == InboxAction(.playerRequest, benched.id) })
        XCTAssertGreaterThan(career.note(for: replacement.id).minutes, 300)
    }

    // MARK: Training, scouting, academy

    func testHardTrainingInjuresMoreThanLight() throws {
        func injuries(_ intensity: TrainingIntensity) throws -> (injuries: Int, growth: Int) {
            var career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: 30, seed: 8))
            var plan = TrainingPlan()
            plan.intensity = intensity
            plan.setFocus(.physical, for: .defence)
            career.setTraining(plan)
            let before = career.squad.map { $0.attributes }
            let ids = career.squad.map(\.id)
            var count = 0
            var lastSeen = career.inbox.first?.id ?? 0
            while career.season.day < 280 && career.status == .employed {
                if career.pendingFixture != nil { CareerDriver.playPending(&career) } else { career.advanceDay() }
                count += career.inbox.filter { $0.id > lastSeen && $0.titleKey == "mc.inbox.training.injury.title" }.count
                lastSeen = career.inbox.first?.id ?? lastSeen
            }
            var points = 0
            for (index, id) in ids.enumerated() {
                guard let p = career.world.player(id) else { continue }
                for key in Attributes.Key.allCases { points += p.attributes[key] - before[index][key] }
            }
            return (count, points)
        }
        let light = try injuries(.light)
        let hard = try injuries(.hard)
        XCTAssertGreaterThan(hard.injuries, light.injuries * 2, "hard \(hard.injuries), light \(light.injuries)")
        XCTAssertGreaterThan(hard.injuries, 5)
        XCTAssertGreaterThan(hard.growth, light.growth)
        XCTAssertGreaterThan(light.growth, 0)
    }

    func testDrillBonusIsLimitedPerWeek() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: 30, seed: 8))
        let young = career.squad.filter { $0.overall < $0.potential }.prefix(6).map(\.id)
        var gains = 0
        for _ in 0..<ManagerCareer.drillsPerWeek { gains += career.applyDrillBonus(playerIDs: Array(young), score: 1).count }
        XCTAssertGreaterThan(gains, 0)
        XCTAssertEqual(career.drillsLeftThisWeek, 0)
        let frozen = career.squad
        XCTAssertTrue(career.applyDrillBonus(playerIDs: Array(young), score: 1).isEmpty)
        XCTAssertEqual(career.squad, frozen)
        CareerDriver.advance(&career, toDay: 8)
        XCTAssertEqual(career.drillsLeftThisWeek, ManagerCareer.drillsPerWeek)
    }

    func testScoutingRaisesKnowledgeAndNarrowsRanges() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: 30, seed: 8))
        let target = career.world.players(of: 70)[3]
        XCTAssertEqual(career.knowledgeLevel(of: target.id), 0)
        XCTAssertNil(career.knownAttributes(for: target.id))
        XCTAssertNil(career.knownPotential(for: target.id))
        XCTAssertEqual(career.knowledgeLevel(of: career.squad[0].id), 3)
        let ownBand = try XCTUnwrap(career.knownAttributes(for: career.squad[0].id))
        XCTAssertEqual(ownBand.low, career.squad[0].attributes)
        XCTAssertEqual(ownBand.high, career.squad[0].attributes)

        while career.scouting.scouts.count < Scouting.maximumScouts { XCTAssertNotNil(career.hireScout()) }
        XCTAssertNil(career.hireScout())
        let league = career.world.club(70)!.league
        XCTAssertTrue(career.assignScout(career.scouting.scouts[0].id, to: .league(league)))
        XCTAssertTrue(career.assignScout(career.scouting.scouts[1].id, to: .nation(9), line: .attack))
        XCTAssertFalse(career.assignScout(career.scouting.scouts[2].id, to: .league(9)))
        XCTAssertFalse(career.assignScout(77, to: .league(0)))
        CareerDriver.advance(&career, toDay: 20)
        XCTAssertGreaterThanOrEqual(career.scouting.reports.count, 2)
        XCTAssertTrue(career.inbox.contains { $0.category == .scouting && $0.action?.kind == .scoutReport })
        let attackers = career.scouting.reports.first { $0.scope == .nation(9) }!
        XCTAssertTrue(attackers.playerIDs.allSatisfy { career.world.player($0)?.nation == 9 && career.world.player($0)?.position.line == .attack })
        let seen = try XCTUnwrap(career.scouting.reports.first { $0.scope == .league(league) }?.playerIDs.first)
        XCTAssertGreaterThanOrEqual(career.knowledgeLevel(of: seen), 1)

        // Standing orders keep the reports coming and deepen what is known.
        CareerDriver.advance(&career, toDay: 150)
        XCTAssertTrue(career.scouting.knowledge.values.contains { $0 >= 2 })
        XCTAssertTrue(career.scouting.knowledge.values.allSatisfy { (1...3).contains($0) })

        var widths: [Int] = []
        var previous: (low: Attributes, high: Attributes)?
        for level in 1...3 {
            career.scouting.knowledge[target.id] = level
            let band = try XCTUnwrap(career.knownAttributes(for: target.id))
            var widest = 0
            for key in Attributes.Key.allCases {
                XCTAssertLessThanOrEqual(band.low[key], target.attributes[key])
                XCTAssertGreaterThanOrEqual(band.high[key], target.attributes[key])
                widest = max(widest, band.high[key] - band.low[key])
                if let previous {
                    XCTAssertGreaterThanOrEqual(band.low[key], previous.low[key])
                    XCTAssertLessThanOrEqual(band.high[key], previous.high[key])
                }
            }
            widths.append(widest)
            previous = band
            let overall = try XCTUnwrap(career.knownOverall(for: target.id))
            XCTAssertTrue(overall.contains(target.overall))
            if level == 1 {
                XCTAssertNil(career.knownPotential(for: target.id))
            } else {
                XCTAssertTrue(try XCTUnwrap(career.knownPotential(for: target.id)).contains(target.potential))
            }
        }
        XCTAssertEqual(widths, [16, 6, 0])
        XCTAssertEqual(career.knownPotential(for: target.id), target.potential...target.potential)
    }

    func testAcademyPromotionAndRelease() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: 30, seed: 8))
        let youths = career.academy
        XCTAssertTrue(youths.allSatisfy { career.world.player($0.id) == nil })
        XCTAssertEqual(career.knowledgeLevel(of: youths[0].id), 2)
        let band = try XCTUnwrap(career.knownPotential(for: youths[0].id))
        XCTAssertTrue(band.contains(youths[0].potential))
        XCTAssertEqual(band.count, 11)

        let size = career.squad.count
        guard case .success(let id) = career.promoteYouth(youths[0].id) else { return XCTFail("promotion refused") }
        XCTAssertEqual(id, youths[0].id)
        let promoted = try XCTUnwrap(career.world.player(id))
        XCTAssertEqual(promoted.clubID, career.clubID)
        XCTAssertEqual(promoted.role, .prospect)
        XCTAssertGreaterThan(promoted.weeklyWage, 0)
        XCTAssertGreaterThan(promoted.contractEndYear, career.world.seasonYear)
        XCTAssertEqual(career.squad.count, size + 1)
        XCTAssertEqual(career.academy.count, youths.count - 1)
        XCTAssertEqual(career.knowledgeLevel(of: id), 3)
        career.releaseYouth(youths[1].id)
        XCTAssertEqual(career.academy.count, youths.count - 2)
        XCTAssertEqual(career.promoteYouth(youths[1].id), .failure(.playerUnavailable))
    }

    // MARK: Inbox and press

    func testInboxMessagesCarryKeysNotText() throws {
        let (_, career, _, keys) = ManagerCareerTests.played
        XCTAssertGreaterThan(keys.count, 30)
        XCTAssertTrue(keys.allSatisfy { $0.hasPrefix("mc.") && !$0.contains(" ") }, "\(keys.filter { !$0.hasPrefix("mc.") })")
        XCTAssertEqual(Set(career.inbox.map(\.id)).count, career.inbox.count)
        let categories = Set(career.inbox.map(\.category))
        XCTAssertTrue(categories.isSuperset(of: [.news, .board, .academy]))

        var copy = career
        let first = copy.inbox[0]
        XCTAssertGreaterThan(copy.unreadCount, 0)
        copy.markRead(messageID: first.id)
        XCTAssertTrue(copy.inbox[0].isRead)
        copy.markAllRead()
        XCTAssertEqual(copy.unreadCount, 0)
        copy.deleteMessage(id: first.id)
        XCTAssertFalse(copy.inbox.contains { $0.id == first.id })

        XCTAssertEqual(CareerText.display(["Ana", CareerText.money(1_250_000)]) { "\($0 / 1_000)K" }, ["Ana", "1250K"])
    }

    func testEveryEmittedKeyIsInTheStringsFile() throws {
        // The catalogue of the career's sentences is kept outside the package; the test runs when told where it is.
        guard let path = ProcessInfo.processInfo.environment["MANAGER_STRINGS_FILE"],
              let text = try? String(contentsOfFile: path, encoding: .utf8) else {
            throw XCTSkip("MANAGER_STRINGS_FILE is not set")
        }
        var known: Set<String> = []
        for line in text.split(separator: "\n") {
            let fields = line.split(separator: "|", omittingEmptySubsequences: false)
            XCTAssertEqual(fields.count, 3, "bad line: \(line)")
            XCTAssertFalse(fields.contains { $0.trimmingCharacters(in: .whitespaces).isEmpty }, "empty field: \(line)")
            XCTAssertTrue(known.insert(String(fields[0])).inserted, "repeated key \(fields[0])")
            XCTAssertFalse(line.contains("\u{2014}"), "em dash in \(fields[0])")
        }
        var emitted = ManagerCareerTests.played.keys
        ManagerCareerTests.played.end.plans.forEach { emitted.insert($0.nameKey) }
        TransferError.allKeys.forEach { emitted.insert($0) }
        emitted.formUnion(TransferTests.emittedKeys())
        let missing = emitted.subtracting(known).sorted()
        XCTAssertTrue(missing.isEmpty, "keys without text: \(missing)")
    }

    func testPressConferenceAnswersHaveEffects() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Ilda Quaresma", clubID: 20, seed: 3))
        // Three heavy defeats in a row bring the journalists.
        var seen: PressConference?
        for _ in 0..<12 where seen == nil {
            guard career.advanceToNextMatch().stop == .matchDay, let fixture = career.pendingFixture,
                  let result = career.simulatePendingFixture() else { break }
            XCTAssertTrue(career.recordPendingResult(CareerDriver.heavyDefeat(result, userIsHome: fixture.fixture.home == 20)))
            if let press = career.pendingPress, press.afterMatch { seen = press }
        }
        let press = try XCTUnwrap(seen)
        XCTAssertEqual(press.answers.count, 3)
        XCTAssertEqual(Set(press.answers.map(\.key)).count, 3)
        XCTAssertTrue(career.inbox.contains { $0.category == .press && $0.action == InboxAction(.pressConference, press.id) })
        XCTAssertNil(career.answerPress(7))

        let index = try XCTUnwrap(press.answers.firstIndex { $0.squadMorale != 0 && $0.boardConfidence != 0 })
        let morale = career.squad.map(\.morale)
        let confidence = career.board.confidence
        let answer = try XCTUnwrap(career.answerPress(index))
        XCTAssertNil(career.pendingPress)
        XCTAssertEqual(career.board.confidence, clamp(confidence + answer.boardConfidence, 0, 100))
        for (before, player) in zip(morale, career.squad) {
            XCTAssertEqual(player.morale, clamp(before + answer.squadMorale, 0, 100))
        }
        XCTAssertNil(career.answerPress(0))
    }

    // MARK: Saves and determinism

    func testSaveAndLoadRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("shoesball-career-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SaveStore(directory: directory, currentVersion: 1)

        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Zeferino Abrantes", clubID: 44, seed: 0xFEDC_BA98_7654_3210))
        career.assignScout(career.scouting.scouts[0].id, to: .league(0))
        career.talk(to: career.squad[2].id, topic: .praise)
        CareerDriver.advance(&career, toDay: 60)
        try store.save(career, kind: ManagerCareer.saveKind, slot: 2, summary: ["club": career.club.name])
        guard case .loaded(var loaded, let header) = store.load(ManagerCareer.self, kind: ManagerCareer.saveKind, slot: 2) else {
            return XCTFail("the career did not load")
        }
        XCTAssertEqual(header.summary["club"], career.club.name)
        XCTAssertEqual(loaded.managerName, career.managerName)
        XCTAssertEqual(loaded.clubID, career.clubID)
        XCTAssertEqual(loaded.seed, career.seed)
        XCTAssertEqual(loaded.random, career.random)
        XCTAssertEqual(loaded.world.players, career.world.players)
        XCTAssertEqual(loaded.world.clubs, career.world.clubs)
        XCTAssertEqual(loaded.season, career.season)
        XCTAssertEqual(loaded.board, career.board)
        XCTAssertEqual(loaded.inbox, career.inbox)
        XCTAssertEqual(loaded.plans, career.plans)
        XCTAssertEqual(loaded.notes, career.notes)
        XCTAssertEqual(loaded.training, career.training)
        XCTAssertEqual(loaded.market, career.market)
        XCTAssertEqual(loaded.scouting, career.scouting)
        XCTAssertEqual(loaded.academy, career.academy)
        XCTAssertEqual(loaded.record, career.record)
        XCTAssertEqual(try CareerDriver.encoded(loaded), try CareerDriver.encoded(career))

        // A loaded career goes on exactly as the one that was saved.
        CareerDriver.advance(&career, toDay: 90)
        CareerDriver.advance(&loaded, toDay: 90)
        XCTAssertEqual(try CareerDriver.encoded(loaded), try CareerDriver.encoded(career))
    }

    func testOlderSaveWithoutNewerFieldsStillLoads() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Zeferino Abrantes", clubID: 44, seed: 6))
        CareerDriver.advance(&career, toDay: 30)
        let data = try JSONEncoder().encode(career)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["scouting", "delegateRenewals", "training", "market", "academy", "notes", "plans", "setPieces", "record",
                    "seasons", "jobOffers", "drillsThisWeek", "status", "random", "nextMessageID"] {
            XCTAssertNotNil(object.removeValue(forKey: key), "\(key) is not a field of the save")
        }
        var board = try XCTUnwrap(object["board"] as? [String: Any])
        board.removeValue(forKey: "lastChange")
        board.removeValue(forKey: "objectives")
        object["board"] = board
        var inbox = try XCTUnwrap(object["inbox"] as? [[String: Any]])
        inbox[0].removeValue(forKey: "arguments")
        inbox[0].removeValue(forKey: "isRead")
        object["inbox"] = inbox

        let stripped = try JSONSerialization.data(withJSONObject: object)
        var loaded = try JSONDecoder().decode(ManagerCareer.self, from: stripped)
        XCTAssertEqual(loaded.managerName, "Zeferino Abrantes")
        XCTAssertEqual(loaded.clubID, 44)
        XCTAssertEqual(loaded.season.day, career.season.day)
        XCTAssertEqual(loaded.board.confidence, career.board.confidence)
        XCTAssertEqual(loaded.board.objectives.count, 4)
        XCTAssertEqual(loaded.plans.count, 3)
        XCTAssertEqual(loaded.plans[0].lineup.count, 11)
        XCTAssertEqual(loaded.status, .employed)
        XCTAssertTrue(loaded.delegateRenewals)
        XCTAssertEqual(loaded.training, TrainingPlan())
        XCTAssertEqual(loaded.nextMessageID, (career.inbox.map(\.id).max() ?? 0) + 1)
        XCTAssertEqual(loaded.inbox[0].arguments, [])
        // And it can be played on to the end of the season.
        XCTAssertNotNil(CareerDriver.playSeason(&loaded))
        XCTAssertEqual(loaded.season.year, career.season.year + 1)
    }

    func testSameSeedAndActionsGiveTheSameCareer() throws {
        func run(seed: UInt64) throws -> Data {
            var career = try XCTUnwrap(ManagerCareer.start(managerName: "Zeferino Abrantes", clubID: 61, seed: seed))
            career.assignScout(career.scouting.scouts[0].id, to: .nation(5))
            var plan = TrainingPlan()
            plan.intensity = .hard
            career.setTraining(plan)
            career.talk(to: career.squad[7].id, topic: .criticise)
            career.setTransferListed(true, playerID: career.squad[20].id)
            CareerDriver.advance(&career, toDay: 25)
            career.setActivePlan(1)
            career.applyDrillBonus(playerIDs: career.squad.prefix(5).map(\.id), score: 0.8)
            if let offer = career.market.offers.first { career.respondToOffer(offer.id, .counter(fee: offer.fee * 2)) }
            if let press = career.pendingPress { career.answerPress(press.answers.count - 1) }
            CareerDriver.advance(&career, toDay: 180)
            return try CareerDriver.encoded(career)
        }
        let first = try run(seed: 77)
        XCTAssertEqual(first, try run(seed: 77))
        XCTAssertNotEqual(first, try run(seed: 78))
    }

    func testAdvancingASeasonIsFast() throws {
        var career = try XCTUnwrap(ManagerCareer.start(managerName: "Zeferino Abrantes", clubID: 61, seed: 2))
        let started = Date()
        XCTAssertNotNil(CareerDriver.playSeason(&career))
        let elapsed = Date().timeIntervalSince(started)
        print(String(format: "one managed season in %.2f s", elapsed))
        XCTAssertLessThan(elapsed, 3)
    }
}
