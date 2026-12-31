import XCTest
@testable import ShoesBallCore

enum CareerFixtures {
    static let world = World.generate()

    static func creation(_ position: Position = .st, _ archetype: PlayerArchetype = .allRounder) -> PlayerCreation {
        PlayerCreation(firstName: "Tomé", lastName: "Calisto", nationID: 0, foot: .left, position: position, heightCm: 183,
                       archetype: archetype, shirtNumber: 37, bootID: 12)
    }

    static func career(_ position: Position = .st, _ archetype: PlayerArchetype = .allRounder, seed: UInt64 = 11,
                       trialRating: Double? = nil) -> PlayerCareer {
        PlayerCareer.start(creation(position, archetype), seed: seed, league: 1, trialRating: trialRating, world: world)
    }

    /// Simulates and records every fixture until the season closes.
    @discardableResult
    static func playSeason(_ career: inout PlayerCareer, onMatch: (inout PlayerCareer, PendingMatch) -> Void = { _, _ in }) -> PlayerSeasonReview? {
        for _ in 0..<400 {
            switch career.advanceToNextMatch() {
            case .match(let match):
                onMatch(&career, match)
                guard career.pending != nil else { continue }
                guard let result = career.simulatePendingFixture(), career.recordPendingResult(result) != nil else { return nil }
            case .seasonEnded(let review):
                return review
            case .dayPassed:
                continue
            case .retired:
                return nil
            }
        }
        return nil
    }

    static func json(_ career: PlayerCareer) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(career)
    }

    /// A career after one full simulated season, shared by the tests that only copy it.
    static let afterOneSeason: PlayerCareer = {
        var career = CareerFixtures.career()
        playSeason(&career)
        return career
    }()
}

final class PlayerCareerTests: XCTestCase {
    // MARK: Creation

    func testCreationGivesSeventeenYearOldAtModestClub() throws {
        let career = CareerFixtures.career()
        let player = try XCTUnwrap(career.player)
        let club = try XCTUnwrap(career.club)
        XCTAssertEqual(player.age, 17)
        XCTAssertEqual(player.firstName, "Tomé")
        XCTAssertEqual(player.foot, .left)
        XCTAssertEqual(player.appearance.heightCm, 183)
        XCTAssertEqual(player.boot, 12)
        XCTAssertEqual(player.role, .prospect)
        XCTAssertEqual(club.league, 1)
        XCTAssertEqual(club.division, 1)
        let second = CareerFixtures.world.clubs(inLeague: 1, division: 1).map(\.reputation).sorted()
        XCTAssertLessThanOrEqual(club.reputation, second[3], "the club is among the most modest of the division")
        XCTAssertLessThan(Double(player.overall), Economy.squadLevel(reputation: club.reputation))
        XCTAssertGreaterThan(player.potential, player.overall + 10)
        XCTAssertEqual(career.contract?.yearsLeft, 3)
        XCTAssertGreaterThan(career.contract?.weeklyWage ?? 0, 0)
        XCTAssertEqual(career.world.players(of: club.id).filter { $0.number == player.number }.count, 1)
        XCTAssertEqual(career.season.day, 0)
        XCTAssertEqual(career.events.first?.text.key, "pc.event.signed")
        // A boot that is not a starter model is replaced by one that is.
        var creation = CareerFixtures.creation()
        creation.bootID = 5
        let other = PlayerCareer.start(creation, seed: 3, world: CareerFixtures.world)
        XCTAssertEqual(BootCatalog.model(other.player?.boot ?? -1).unlock, .starter)
    }

    func testArchetypeAndPositionShapeAttributes() throws {
        let quick = try XCTUnwrap(CareerFixtures.career(.cm, .speedster).player)
        let anchor = try XCTUnwrap(CareerFixtures.career(.cm, .anchor).player)
        XCTAssertEqual(quick.overall, anchor.overall)
        XCTAssertGreaterThan(quick.attributes.pace, anchor.attributes.pace)
        XCTAssertGreaterThan(quick.attributes.acceleration, anchor.attributes.acceleration)
        XCTAssertGreaterThan(anchor.attributes.tackling, quick.attributes.tackling)
        XCTAssertGreaterThan(anchor.attributes.marking, quick.attributes.marking)

        let striker = try XCTUnwrap(CareerFixtures.career(.st, .poacher).player)
        let back = try XCTUnwrap(CareerFixtures.career(.cb, .poacher).player)
        XCTAssertGreaterThan(striker.attributes.finishing, back.attributes.finishing)
        XCTAssertLessThan(striker.attributes.reflexes, 30)

        let keeper = try XCTUnwrap(CareerFixtures.career(.gk, .poacher).player)
        let calm = try XCTUnwrap(CareerFixtures.career(.gk, .anchor).player)
        XCTAssertEqual(keeper.position, .gk)
        XCTAssertGreaterThan(keeper.attributes.reflexes, 40)
        XCTAssertGreaterThan(keeper.attributes.reflexes, calm.attributes.reflexes)
        XCTAssertGreaterThan(calm.attributes.gkPositioning, keeper.attributes.gkPositioning)
        XCTAssertGreaterThan(keeper.overall, keeper.overall(at: .st))
    }

    func testTrialIsPlayableAndEarnsBetterClub() throws {
        let creation = CareerFixtures.creation(.am, .technician)
        let setup = PlayerCareer.trialSetup(creation, seed: 5, league: 1, world: CareerFixtures.world)
        let locked = try XCTUnwrap(setup.controllers.first?.lockedPlayerID)
        XCTAssertEqual(setup.controllers.count, 1)
        XCTAssertEqual(setup.home.starters.count, 11)
        XCTAssertEqual(setup.away.starters.count, 11)
        XCTAssertTrue(setup.home.starters.contains { $0.id == locked && $0.lastName == "Calisto" })
        XCTAssertEqual(setup.home.starters.first?.position, .gk)
        XCTAssertEqual(setup.scenario?.minute, 45)
        let result = QuickSim.simulate(home: setup.home, away: setup.away, rules: setup.rules, seed: setup.seed)
        XCTAssertNotNil(PlayerCareer.trialRating(in: result, setup: setup))

        let plain = CareerFixtures.career(seed: 5)
        let poor = CareerFixtures.career(seed: 5, trialRating: 5.4)
        let good = CareerFixtures.career(seed: 5, trialRating: 6.9)
        let great = CareerFixtures.career(seed: 5, trialRating: 8.3)
        XCTAssertEqual(plain.clubID, poor.clubID)
        XCTAssertGreaterThan(good.club!.reputation, plain.club!.reputation)
        XCTAssertGreaterThan(great.club!.reputation, good.club!.reputation)
        XCTAssertEqual(great.club?.division, 1)
        XCTAssertGreaterThan(great.coachConfidence, plain.coachConfidence)
    }

    // MARK: Seasons

    func testSeasonCompletesAndTheNextOneStarts() throws {
        var career = CareerFixtures.career()
        let club = career.clubID
        var matches = 0
        var league = 0
        let review = try XCTUnwrap(CareerFixtures.playSeason(&career) { career, match in
            matches += 1
            if case .division = match.slot { league += 1 }
            XCTAssertTrue(match.homeID == career.clubID || match.awayID == career.clubID)
        })
        XCTAssertEqual(league, SeasonState.leagueRounds)
        XCTAssertGreaterThan(matches, league)
        XCTAssertEqual(review.entry.seasonYear, World.firstSeasonYear)
        XCTAssertEqual(review.entry.clubID, club)
        XCTAssertEqual(review.newAge, 18)
        XCTAssertEqual(career.age, 18)
        XCTAssertEqual(career.season.year, World.firstSeasonYear + 1)
        XCTAssertEqual(career.world.seasonYear, World.firstSeasonYear + 1)
        XCTAssertEqual(career.season.day, 0)
        XCTAssertNil(career.pending)
        XCTAssertEqual(career.book.count, 1)
        XCTAssertEqual(career.player?.season.appearances, 0)
        XCTAssertGreaterThan(career.totalXP, 0)
        // The new season runs like the first.
        guard case .match(let next) = career.advanceToNextMatch() else { return XCTFail("no fixture in the new season") }
        XCTAssertEqual(next.day, SeasonCalendar.leagueDays[0])
    }

    func testTenSeasonsAgeingDeclineAndBook() throws {
        var career = CareerFixtures.career(.cm, .allRounder, seed: 23)
        func legs(_ career: PlayerCareer) -> Int {
            Attributes.Key.physical.reduce(0) { $0 + (career.player?.attributes[$1] ?? 0) }
        }
        var legsByAge: [Int: Int] = [:]
        for season in 1...10 {
            XCTAssertNotNil(CareerFixtures.playSeason(&career), "season \(season) did not finish")
            if season == 5 {
                XCTAssertEqual(career.age, 22)
                XCTAssertGreaterThan(career.player!.overall, CareerFixtures.career(.cm, .allRounder, seed: 23).player!.overall)
                // The later years of a career, without playing ten more seasons to reach them.
                career.world.updatePlayer(career.playerID) { $0.age = 29 }
            }
            legsByAge[career.age] = legs(career)
        }
        XCTAssertEqual(career.age, 34)
        XCTAssertNotNil(career.player, "the footballer is never retired by the world")
        XCTAssertLessThan(try XCTUnwrap(legsByAge[32]), try XCTUnwrap(legsByAge[31]))
        XCTAssertLessThan(try XCTUnwrap(legsByAge[34]), try XCTUnwrap(legsByAge[32]))
        XCTAssertEqual(career.book.count, 10)
        XCTAssertEqual(career.book.map(\.seasonYear), Array(World.firstSeasonYear..<(World.firstSeasonYear + 10)))
        XCTAssertTrue(career.book.allSatisfy { !$0.clubName.isEmpty && $0.shirtNumber > 0 && BootCatalog.all.indices.contains($0.bootID) })
        XCTAssertGreaterThan(career.book.reduce(0) { $0 + $1.appearances }, 50)
        XCTAssertEqual(career.book.reduce(0) { $0 + $1.appearances }, career.feats.appearances)
        XCTAssertEqual(career.player?.career.appearances, career.feats.appearances)
        XCTAssertEqual(career.season.year, World.firstSeasonYear + 10)
        XCTAssertTrue(career.events.contains { $0.text.key == "pc.event.decline" })

        // Every moment happens once.
        let kinds = career.moments.map(\.kind)
        XCTAssertEqual(kinds.count, Set(kinds).count)
        XCTAssertTrue(kinds.contains(.debut))
        XCTAssertTrue(kinds.contains(.firstStart))
        XCTAssertTrue(kinds.contains(.firstGoal))
        XCTAssertEqual(career.takeNewMoments().count, kinds.count)
        XCTAssertTrue(career.takeNewMoments().isEmpty)
    }

    // MARK: Selection and objectives

    func testCoachConfidenceDrivesSelection() throws {
        XCTAssertEqual(PlayerCareer.selectionStatus(confidence: 80, fitness: 100, available: true), .starter)
        XCTAssertEqual(PlayerCareer.selectionStatus(confidence: 65, fitness: 100, available: true), .starter)
        XCTAssertEqual(PlayerCareer.selectionStatus(confidence: 64, fitness: 100, available: true), .bench)
        XCTAssertEqual(PlayerCareer.selectionStatus(confidence: 35, fitness: 100, available: true), .bench)
        XCTAssertEqual(PlayerCareer.selectionStatus(confidence: 34, fitness: 100, available: true), .notInSquad)
        XCTAssertEqual(PlayerCareer.selectionStatus(confidence: 90, fitness: 45, available: true), .bench)
        XCTAssertEqual(PlayerCareer.selectionStatus(confidence: 90, fitness: 30, available: true), .notInSquad)
        XCTAssertEqual(PlayerCareer.selectionStatus(confidence: 90, fitness: 100, available: false), .notInSquad)

        for (confidence, expected) in [(90.0, SelectionStatus.starter), (50, .bench), (10, .notInSquad)] {
            var career = CareerFixtures.career()
            career.coachConfidence = confidence
            guard case .match(let match) = career.advanceToNextMatch() else { return XCTFail("no fixture") }
            XCTAssertEqual(match.status, expected)
            let setup = try XCTUnwrap(career.matchSetupForPendingFixture())
            let team = match.userTeam == 0 ? setup.home : setup.away
            XCTAssertEqual(team.clubID, career.clubID)
            XCTAssertEqual(team.starters.count, 11)
            XCTAssertEqual(team.starters.contains { $0.id == career.playerID }, expected == .starter)
            XCTAssertEqual(team.bench.contains { $0.id == career.playerID }, expected == .bench)
            XCTAssertEqual(Set((team.starters + team.bench).map(\.id)).count, team.starters.count + team.bench.count)
            XCTAssertEqual(match.objectives.isEmpty, expected == .notInSquad)
            XCTAssertEqual(setup.controllers.isEmpty, expected == .notInSquad)
            let result = try XCTUnwrap(career.simulatePendingFixture())
            let report = try XCTUnwrap(career.recordPendingResult(result))
            if expected == .starter { XCTAssertTrue(report.played) }
            if expected == .notInSquad { XCTAssertFalse(report.played) }
        }
    }

    func testInjuredFootballerIsLeftOutAndHisReturnIsMarked() throws {
        var career = CareerFixtures.career()
        career.coachConfidence = 95
        career.world.updatePlayer(career.playerID) { $0.injuryDays = 30 }
        guard case .match(let match) = career.advanceToNextMatch() else { return XCTFail("no fixture") }
        XCTAssertEqual(match.status, .notInSquad)
        XCTAssertEqual(match.reason, .injured)
        XCTAssertNil(career.train(.finishing))
        CareerFixtures.playSeason(&career) { career, _ in career.coachConfidence = 95 }
        let moment = try XCTUnwrap(career.moments.first { $0.kind == .returnFromInjury })
        XCTAssertEqual(moment.text.key, "pc.moment.returnFromInjury.body")
        XCTAssertEqual(career.moments.filter { $0.kind == .returnFromInjury }.count, 1)
    }

    func testMatchSetupForPendingFixtureLocksTheController() throws {
        var career = CareerFixtures.career()
        XCTAssertNil(career.matchSetupForPendingFixture())
        guard case .match(let match) = career.advanceToNextMatch() else { return XCTFail("no fixture") }
        XCTAssertEqual(career.advanceToNextMatch(), .match(match), "the calendar waits for the result")
        let setup = try XCTUnwrap(career.matchSetupForPendingFixture(halfMinutes: 4, difficulty: .legend))
        XCTAssertEqual(setup.controllers.count, 1)
        XCTAssertEqual(setup.controllers[0].lockedPlayerID, career.playerID)
        XCTAssertEqual(setup.controllers[0].team, match.userTeam)
        let team = match.userTeam == 0 ? setup.home : setup.away
        XCTAssertTrue((team.starters + team.bench).contains { $0.id == career.playerID })
        XCTAssertEqual(setup.rules.halfMinutes, 4)
        XCTAssertEqual(setup.difficulty, .legend)
        XCTAssertEqual(setup.home.clubID, match.homeID)
        XCTAssertEqual(setup.away.clubID, match.awayID)
        XCTAssertFalse(setup.competition.isEmpty)
        XCTAssertTrue((2...3).contains(match.objectives.count))
        let pool = CoachObjective.pool(for: .st)
        XCTAssertTrue(match.objectives.allSatisfy { pool.contains($0) })
        XCTAssertEqual(Set(match.objectives).count, match.objectives.count)
    }

    func testObjectivesAreJudgedFromTheStats() {
        var stats = PlayerMatchStats()
        stats.passes = 20
        stats.passesCompleted = 15
        XCTAssertTrue(CoachObjective(.passAccuracy, 75).isMet(stats: stats, conceded: 0))
        stats.passesCompleted = 14
        XCTAssertFalse(CoachObjective(.passAccuracy, 75).isMet(stats: stats, conceded: 0))
        stats.shotsOnTarget = 2
        XCTAssertTrue(CoachObjective(.shotsOnTarget, 2).isMet(stats: stats, conceded: 0))
        XCTAssertFalse(CoachObjective(.shotsOnTarget, 3).isMet(stats: stats, conceded: 0))
        stats.tacklesWon = 3
        XCTAssertTrue(CoachObjective(.tacklesWon, 3).isMet(stats: stats, conceded: 0))
        XCTAssertFalse(CoachObjective(.tacklesWon, 4).isMet(stats: stats, conceded: 0))
        XCTAssertTrue(CoachObjective(.cleanSheet).isMet(stats: stats, conceded: 0))
        XCTAssertFalse(CoachObjective(.cleanSheet).isMet(stats: stats, conceded: 1))
        stats.rating = 7.0
        XCTAssertTrue(CoachObjective(.rating, 70).isMet(stats: stats, conceded: 0))
        stats.rating = 6.9
        XCTAssertFalse(CoachObjective(.rating, 70).isMet(stats: stats, conceded: 0))
        XCTAssertFalse(CoachObjective(.scoreGoal).isMet(stats: stats, conceded: 0))
        stats.goals = 1
        XCTAssertTrue(CoachObjective(.scoreGoal).isMet(stats: stats, conceded: 0))
        XCTAssertFalse(CoachObjective(.assist).isMet(stats: stats, conceded: 0))
        XCTAssertFalse(CoachObjective(.chancesCreated, 1).isMet(stats: stats, conceded: 0))
        stats.assists = 1
        XCTAssertTrue(CoachObjective(.assist).isMet(stats: stats, conceded: 0))
        XCTAssertTrue(CoachObjective(.chancesCreated, 1).isMet(stats: stats, conceded: 0))
        stats.interceptions = 2
        stats.saves = 3
        XCTAssertFalse(CoachObjective(.interceptions, 3).isMet(stats: stats, conceded: 0))
        XCTAssertTrue(CoachObjective(.saves, 3).isMet(stats: stats, conceded: 0))
        XCTAssertTrue(CoachObjective(.concedeAtMost, 1).isMet(stats: stats, conceded: 1))
        XCTAssertFalse(CoachObjective(.concedeAtMost, 1).isMet(stats: stats, conceded: 2))
        stats.fouls = 2
        stats.turnovers = 6
        XCTAssertFalse(CoachObjective(.fewFouls, 1).isMet(stats: stats, conceded: 0))
        XCTAssertTrue(CoachObjective(.fewTurnovers, 6).isMet(stats: stats, conceded: 0))
        for position in Position.allCases {
            XCTAssertGreaterThanOrEqual(CoachObjective.pool(for: position).count, 5)
        }
        XCTAssertEqual(CoachObjective(.rating, 70).text, KeyedText("pc.objective.rating", [.text("7.0")]))
        XCTAssertEqual(CoachObjective(.passAccuracy, 75).text.arguments, [.number(75)])
    }

    func testObjectivesXPAndConfidenceFollowThePerformance() throws {
        var career = CareerFixtures.career()
        career.coachConfidence = 70
        guard case .match(let match) = career.advanceToNextMatch() else { return XCTFail("no fixture") }
        var result = try XCTUnwrap(career.simulatePendingFixture())
        let index = try XCTUnwrap(result.lines.firstIndex { $0.playerID == career.playerID })
        result.lines[index].stats.rating = 9.1
        result.lines[index].stats.goals = 3
        result.lines[index].stats.shotsOnTarget = 4
        result.lines[index].stats.passes = 20
        result.lines[index].stats.passesCompleted = 19
        result.playerOfTheMatchID = career.playerID
        let finishing = career.player!.attributes.finishing
        let report = try XCTUnwrap(career.recordPendingResult(result))
        XCTAssertTrue(report.played)
        XCTAssertEqual(report.goals, 3)
        XCTAssertEqual(report.objectives.map(\.objective), match.objectives)
        for item in report.objectives {
            XCTAssertEqual(item.met, item.objective.isMet(stats: result.lines[index].stats, conceded: report.goalsAgainst))
        }
        XCTAssertEqual(report.xpGained, PlayerCareer.matchXP(minutes: result.lines[index].stats.minutes, rating: 9.1, goals: 3,
                                                           assists: result.lines[index].stats.assists,
                                                           objectivesMet: report.objectives.filter(\.met).count,
                                                           won: report.outcome == .won))
        XCTAssertEqual(career.xp, report.xpGained)
        XCTAssertGreaterThan(report.confidenceChange, 0)
        XCTAssertGreaterThan(career.coachConfidence, 70)
        // The hat-trick is a feat: the trait arrives with its permanent effect, once.
        XCTAssertEqual(report.newTraits, [.clinical])
        XCTAssertEqual(career.player?.attributes.finishing, finishing + 2)
        XCTAssertTrue(career.awardTraits().isEmpty)
        let kinds = Set(report.newMoments.map(\.kind))
        XCTAssertTrue(kinds.isSuperset(of: [.debut, .firstStart, .firstGoal, .firstHatTrick, .firstPlayerOfTheMatch]))
        XCTAssertEqual(career.player?.season.goals, 3)
        XCTAssertEqual(career.lastReport, report)
        XCTAssertNil(career.recordPendingResult(result), "nothing is waiting any more")
    }

    func testLevelKnockoutResultIsSettledByAShootout() throws {
        var career = CareerFixtures.career()
        while true {
            guard case .match(let match) = career.advanceToNextMatch() else { return XCTFail("no cup fixture") }
            if case .cup = match.slot {
                var level = MatchResult()
                level.homeGoals = 1
                level.awayGoals = 1
                XCTAssertNotNil(career.recordPendingResult(level))
                let fixture = try XCTUnwrap(career.season.competition(match.slot)?.fixture(match.fixtureID))
                XCTAssertNotNil(fixture.score?.shootoutWinner)
                return
            }
            let result = try XCTUnwrap(career.simulatePendingFixture())
            career.recordPendingResult(result)
        }
    }

    // MARK: Progression

    func testSkillTreeShape() {
        XCTAssertGreaterThanOrEqual(PlayerSkillBranch.allCases.filter(\.isGoalkeeping).count, 2)
        XCTAssertEqual(Set(PlayerSkillTree.nodes.map(\.id)).count, PlayerSkillTree.nodes.count)
        for branch in PlayerSkillBranch.allCases {
            let nodes = PlayerSkillTree.nodes(in: branch)
            XCTAssertGreaterThanOrEqual(nodes.count, 6)
            XCTAssertTrue(nodes[0].prerequisites.isEmpty)
            for node in nodes {
                XCTAssertGreaterThan(node.cost, 0)
                XCTAssertFalse(node.effects.isEmpty)
                XCTAssertTrue(node.effects.allSatisfy { $0.amount > 0 })
                XCTAssertTrue(node.prerequisites.allSatisfy { id in nodes.contains { $0.id == id && $0.step < node.step } })
            }
        }
        XCTAssertEqual(PlayerSkillBranch.available(for: .gk), [.shotStopper, .sweeper])
        XCTAssertEqual(PlayerSkillBranch.available(for: .st), [.finisher, .creator, .engine, .wall])
    }

    func testExperienceIsSpentOnlyWhenPrerequisitesAndCostAreMet() throws {
        var career = CareerFixtures.career()
        let before = try XCTUnwrap(career.player).attributes
        XCTAssertEqual(career.skillState("finisher.1"), .notEnoughXP(missing: 300))
        XCTAssertFalse(career.unlockSkill("finisher.1"))
        career.gainXP(780)
        XCTAssertEqual(career.skillState("finisher.2"), .missingPrerequisites(["finisher.1"]))
        XCTAssertFalse(career.unlockSkill("finisher.2"))
        XCTAssertEqual(career.skillState("shotStopper.1"), .wrongPosition)
        XCTAssertFalse(career.unlockSkill("shotStopper.1"))
        XCTAssertNil(career.skillState("finisher.99"))
        XCTAssertEqual(career.player?.attributes, before)
        XCTAssertEqual(career.xp, 780)

        XCTAssertTrue(career.unlockSkill("finisher.1"))
        XCTAssertEqual(career.xp, 480)
        XCTAssertEqual(career.totalXP, 780)
        XCTAssertEqual(career.player?.attributes.finishing, before.finishing + 3)
        XCTAssertEqual(career.player?.attributes.composure, before.composure + 1)
        XCTAssertEqual(career.skillState("finisher.1"), .unlocked)
        XCTAssertFalse(career.unlockSkill("finisher.1"))
        XCTAssertTrue(career.unlockSkill("finisher.2"))
        XCTAssertEqual(career.xp, 30)
        XCTAssertEqual(career.player?.attributes.shooting, before.shooting + 3)
        XCTAssertEqual(career.skillState("finisher.5"), .missingPrerequisites(["finisher.3", "finisher.4"]))
        XCTAssertEqual(career.skillState("finisher.3"), .notEnoughXP(missing: 620))
        XCTAssertEqual(career.unlockedSkills, ["finisher.1", "finisher.2"])

        var keeper = CareerFixtures.career(.gk)
        keeper.gainXP(300)
        let reflexes = keeper.player!.attributes.reflexes
        XCTAssertEqual(keeper.skillState("finisher.1"), .wrongPosition)
        XCTAssertTrue(keeper.unlockSkill("shotStopper.1"))
        XCTAssertEqual(keeper.player?.attributes.reflexes, reflexes + 3)
    }

    func testTraitsUnlockFromTheirFeats() throws {
        XCTAssertGreaterThanOrEqual(PlayerTrait.allCases.count, 12)
        for trait in PlayerTrait.allCases {
            XCTAssertFalse(trait.isEarned(CareerFeats()), "\(trait)")
            XCTAssertFalse(trait.effects(for: .cm).isEmpty)
            XCTAssertFalse(trait.effects(for: .gk).isEmpty)
        }
        var feats = CareerFeats()
        feats.bestSeasonAssists = 4
        XCTAssertFalse(PlayerTrait.provider.isEarned(feats))
        feats.bestSeasonAssists = 5
        XCTAssertTrue(PlayerTrait.provider.isEarned(feats))
        feats.cleanSheets = 10
        feats.matchesRatedEight = 20
        feats.hatTricks = 1
        XCTAssertTrue(PlayerTrait.guardian.isEarned(feats))
        XCTAssertTrue(PlayerTrait.bigStage.isEarned(feats))
        XCTAssertEqual(PlayerTrait.bigStage.progress(feats).target, 20)

        var career = CareerFixtures.career(.cb)
        let before = career.player!.attributes
        career.feats = feats
        XCTAssertEqual(Set(career.awardTraits()), [.clinical, .provider, .guardian, .bigStage])
        XCTAssertEqual(career.player?.attributes.vision, before.vision + 2)
        XCTAssertEqual(career.player?.attributes.positioning, before.positioning + 2)
        XCTAssertEqual(career.player?.attributes.composure, before.composure + 2)
        XCTAssertTrue(career.awardTraits().isEmpty)
        XCTAssertEqual(career.traits.count, 4)
    }

    func testTrainingHasAWeeklyLimitAndGivesExperience() throws {
        var career = CareerFixtures.career()
        let fitness = career.player!.fitness
        XCTAssertEqual(career.trainingSessionsLeft, 3)
        XCTAssertNil(career.train(.goalkeeping), "an outfield player does not train in goal")
        var earned = 0
        for left in [2, 1, 0] {
            let session = try XCTUnwrap(career.train(.finishing))
            XCTAssertEqual(session.sessionsLeftThisWeek, left)
            XCTAssertGreaterThan(session.xp, 0)
            earned += session.xp
        }
        XCTAssertNil(career.train(.finishing))
        XCTAssertNil(career.applyDrillResult(score: 30, drillID: "shooting"))
        XCTAssertEqual(career.xp, earned)
        XCTAssertLessThan(career.player!.fitness, fitness)
        for _ in 0..<7 { career.advanceDay() }
        XCTAssertEqual(career.trainingSessionsLeft, 3)
        let finishing = career.player!.attributes.finishing
        let fourth = try XCTUnwrap(career.train(.finishing))
        XCTAssertEqual(fourth.raised, .finishing)
        XCTAssertEqual(career.player?.attributes.finishing, finishing + 1)
        let gold = try XCTUnwrap(career.applyDrillResult(score: 25, drillID: "shooting"))
        let none = try XCTUnwrap(career.applyDrillResult(score: 0, drillID: "shooting"))
        XCTAssertGreaterThan(gold.xp, none.xp)
        XCTAssertEqual(career.trainingSessionsLeft, 0)
    }

    // MARK: Life off the pitch

    func testOffersAppearInWindowsAndAcceptingMovesThePlayer() throws {
        var career = CareerFixtures.afterOneSeason
        XCTAssertTrue(career.isTransferWindowOpen)
        XCTAssertFalse(career.offers.isEmpty, "the agent brings at least one offer in the summer")
        XCTAssertEqual(Set(career.offers.map(\.id)).count, career.offers.count)
        XCTAssertTrue(career.offers.allSatisfy { $0.clubID != career.clubID && $0.weeklyWage > 0 && $0.expiresDay == 20 })
        XCTAssertTrue(career.events.contains { $0.text.key == "pc.event.offerReceived" })
        XCTAssertFalse(career.acceptOffer(9_999))

        // Offers lapse when the window closes.
        var waiting = career
        while waiting.season.day <= 20 {
            if case .match = waiting.advanceDay() { waiting.recordPendingResult(waiting.simulatePendingFixture()!) }
        }
        waiting.advanceDay()
        XCTAssertTrue(waiting.offers.isEmpty)
        XCTAssertFalse(waiting.isTransferWindowOpen)

        // Asking for more is answered once.
        var haggling = career
        let asked = haggling.offers[0]
        switch haggling.askForMore(asked.id) {
        case .improved(let wage):
            XCTAssertGreaterThan(wage, asked.weeklyWage)
            XCTAssertEqual(haggling.offers.first { $0.id == asked.id }?.weeklyWage, wage)
            XCTAssertEqual(haggling.askForMore(asked.id), .finalTerms)
        case .finalTerms:
            XCTAssertEqual(haggling.offers.first { $0.id == asked.id }?.weeklyWage, asked.weeklyWage)
        case .withdrawn:
            XCTAssertNil(haggling.offers.first { $0.id == asked.id })
        case .notFound:
            XCTFail("the offer exists")
        }
        XCTAssertEqual(haggling.askForMore(9_999), .notFound)
        haggling.rejectOffer(asked.id)
        XCTAssertNil(haggling.offers.first { $0.id == asked.id })

        // A transfer.
        var offer = career.offers[0]
        offer.kind = .transfer
        offer.years = 3
        offer.fee = 50_000
        offer.role = .starter
        career.offers[0] = offer
        let old = career.clubID
        XCTAssertTrue(career.acceptOffer(offer.id))
        XCTAssertEqual(career.clubID, offer.clubID)
        XCTAssertNotEqual(career.clubID, old)
        XCTAssertEqual(career.player?.weeklyWage, offer.weeklyWage)
        XCTAssertEqual(career.contract?.yearsLeft, 3)
        XCTAssertFalse(career.world.playerIDs(of: old).contains(career.playerID))
        XCTAssertTrue(career.world.playerIDs(of: offer.clubID).contains(career.playerID))
        XCTAssertTrue(career.offers.isEmpty)
        XCTAssertEqual(career.coachConfidence, 70)
        XCTAssertTrue(career.moments.contains { $0.kind == .firstTransfer })
        guard case .match(let match) = career.advanceToNextMatch() else { return XCTFail("no fixture at the new club") }
        XCTAssertTrue(match.homeID == offer.clubID || match.awayID == offer.clubID)
        XCTAssertEqual(match.status, .starter)
    }

    func testLoanRunsToTheEndOfTheSeason() throws {
        var career = CareerFixtures.afterOneSeason
        let parent = career.clubID
        let host = try XCTUnwrap(career.world.clubs.first { $0.id != parent && $0.division == 1 })
        career.offers = [PlayerCareerOffer(id: 77, kind: .loan, clubID: host.id, weeklyWage: career.player!.weeklyWage, years: 1,
                                           role: .rotation, fee: 0, seasonYear: career.season.year, expiresDay: 20)]
        XCTAssertTrue(career.acceptOffer(77))
        XCTAssertEqual(career.clubID, host.id)
        XCTAssertTrue(career.isOnLoan)
        XCTAssertEqual(career.contract?.parentClubID, parent)
        XCTAssertTrue(career.moments.contains { $0.kind == .firstLoan })
        let review = try XCTUnwrap(CareerFixtures.playSeason(&career) { career, match in
            XCTAssertTrue(match.homeID == host.id || match.awayID == host.id)
            XCTAssertTrue(career.offers.isEmpty, "no offers while out on loan")
        })
        XCTAssertTrue(review.loanEnded)
        XCTAssertTrue(review.entry.onLoan)
        XCTAssertEqual(review.entry.clubID, host.id)
        XCTAssertEqual(career.clubID, parent)
        XCTAssertFalse(career.isOnLoan)
    }

    func testCaptaincyIsOfferedToARespectedSeniorPlayer() throws {
        var career = CareerFixtures.career()
        career.seasonsAtClub = 4
        let review = try XCTUnwrap(CareerFixtures.playSeason(&career) { career, _ in
            career.coachConfidence = 90
            career.relationships = PlayerRelationships(teammates: 90, fans: 80, coach: 90)
        })
        XCTAssertTrue(review.captaincyOffered)
        XCTAssertTrue(career.captaincyOffered)
        XCTAssertFalse(career.isCaptain)
        var declined = career
        declined.respondToCaptaincy(accept: false)
        XCTAssertFalse(declined.isCaptain)
        XCTAssertFalse(declined.captaincyOffered)
        career.respondToCaptaincy(accept: true)
        XCTAssertTrue(career.isCaptain)
        XCTAssertTrue(career.moments.contains { $0.kind == .captaincy })
        // A newcomer is not asked.
        XCTAssertFalse(CareerFixtures.afterOneSeason.captaincyOffered)
    }

    func testNationalCallUpBringsInternationalMatches() throws {
        var career = CareerFixtures.career(.st)
        // Good enough for any national coach.
        career.world.updatePlayer(career.playerID) { p in
            for key in Attributes.Key.outfield { p.attributes[key] = 95 }
            p.potential = 97
        }
        var internationals = 0
        for _ in 0..<4 {
            let hasTournament = career.season.hasNationsCup
            CareerFixtures.playSeason(&career) { career, match in
                guard match.isInternational else { return }
                internationals += 1
                XCTAssertTrue(hasTournament)
                XCTAssertTrue(match.homeID == 0 || match.awayID == 0, "his nation plays")
                XCTAssertNotEqual(match.status, .notInSquad)
                let setup = career.matchSetupForPendingFixture()
                let team = match.userTeam == 0 ? setup?.home : setup?.away
                XCTAssertEqual(team?.starters.count, 11)
                XCTAssertEqual(setup?.controllers.first?.lockedPlayerID, career.playerID)
                XCTAssertTrue(((team?.starters ?? []) + (team?.bench ?? [])).contains { $0.id == career.playerID })
            }
        }
        XCTAssertGreaterThanOrEqual(internationals, 3, "at least the group stage")
        XCTAssertGreaterThanOrEqual(career.feats.caps, 1)
        XCTAssertTrue(career.moments.contains { $0.kind == .firstCallUp })
        XCTAssertTrue(career.moments.contains { $0.kind == .firstCap })
        XCTAssertEqual(career.book.last?.caps, career.feats.caps)
        XCTAssertEqual(career.book.dropLast().reduce(0) { $0 + $1.caps }, 0)
        XCTAssertFalse(career.calledUp)
    }

    func testRetirementAndManagerHandover() throws {
        var career = CareerFixtures.afterOneSeason
        XCTAssertNil(career.becomeManagerPayload())
        guard case .match = career.advanceToNextMatch() else { return XCTFail("no fixture") }
        career.recordPendingResult(career.simulatePendingFixture()!)
        let club = career.clubID
        let moment = try XCTUnwrap(career.retire())
        XCTAssertEqual(moment.kind, .retirement)
        XCTAssertTrue(career.retired)
        XCTAssertNil(career.retire())
        XCTAssertEqual(career.advanceToNextMatch(), .retired)
        XCTAssertNil(career.train(.finishing))
        XCTAssertFalse(career.unlockSkill("finisher.1"))
        XCTAssertEqual(career.book.count, 2)
        XCTAssertEqual(career.book.last?.seasonYear, career.season.year)

        let handover = try XCTUnwrap(career.becomeManagerPayload())
        XCTAssertEqual(handover.clubID, club)
        XCTAssertEqual(handover.firstName, "Tomé")
        XCTAssertEqual(handover.lastName, "Calisto")
        XCTAssertEqual(handover.nationID, 0)
        XCTAssertEqual(handover.season.year, career.season.year)
        XCTAssertEqual(handover.season.day, career.season.day)
        XCTAssertNil(handover.world.player(career.playerID))
        XCTAssertNotNil(career.world.player(career.playerID), "the career keeps its footballer for the book")
        XCTAssertEqual(handover.world.seasonYear, career.world.seasonYear)
        // The world carries on from the dugout.
        var world = handover.world
        var season = handover.season
        let report = SeasonRunner.simulateDay(world: &world, season: &season, userClubs: [handover.clubID])
        XCTAssertEqual(report.day, career.season.day)
    }

    // MARK: Saves and determinism

    func testSaveLoadRoundTrip() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("shoesball-career-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        let store = SaveStore(directory: directory, currentVersion: PlayerCareer.saveVersion)
        var career = CareerFixtures.afterOneSeason
        career.gainXP(500)
        career.unlockSkill("creator.1")
        career.train(.passing)
        guard case .match = career.advanceToNextMatch() else { return XCTFail("no fixture") }
        try store.save(career, kind: PlayerCareer.saveKind, slot: 0, summary: career.saveSummary)
        guard case .loaded(var loaded, let header) = store.load(PlayerCareer.self, kind: PlayerCareer.saveKind, slot: 0) else {
            return XCTFail("the save did not load")
        }
        XCTAssertEqual(header.summary["name"], "Tomé Calisto")
        XCTAssertEqual(try CareerFixtures.json(loaded), try CareerFixtures.json(career))
        XCTAssertEqual(loaded.pending, career.pending)
        // Both copies live the same weeks from here.
        for _ in 0..<6 {
            for index in 0..<2 {
                var copy = index == 0 ? career : loaded
                if case .match = copy.advanceToNextMatch() { copy.recordPendingResult(copy.simulatePendingFixture()!) }
                if index == 0 { career = copy } else { loaded = copy }
            }
        }
        XCTAssertEqual(try CareerFixtures.json(loaded), try CareerFixtures.json(career))
    }

    func testSaveMissingNewerFieldsStillLoads() throws {
        var career = CareerFixtures.afterOneSeason
        career.gainXP(320)
        career.unlockSkill("finisher.1")
        let data = try CareerFixtures.json(career)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        for key in ["traits", "relationships", "feats", "shownMoments", "trainingCounts", "offers", "seasonsAtClub",
                    "coachConfidence", "lastReport", "book", "events", "returningAfterDays", "lastWindowKey"] {
            XCTAssertNotNil(object.removeValue(forKey: key) ?? (key == "lastReport" ? 0 : nil), key)
        }
        object["unknownFutureField"] = ["a": 1]
        let loaded = try JSONDecoder().decode(PlayerCareer.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(loaded.playerID, career.playerID)
        XCTAssertEqual(loaded.player?.fullName, "Tomé Calisto")
        XCTAssertEqual(loaded.xp, career.xp)
        XCTAssertEqual(loaded.unlockedSkills, ["finisher.1"])
        XCTAssertEqual(loaded.season.year, career.season.year)
        XCTAssertEqual(loaded.relationships, PlayerRelationships())
        XCTAssertEqual(loaded.feats, CareerFeats())
        XCTAssertEqual(loaded.coachConfidence, 42)
        XCTAssertTrue(loaded.book.isEmpty)
        XCTAssertEqual(loaded.shownMoments, loaded.moments.count)
        var playable = loaded
        guard case .match = playable.advanceToNextMatch() else { return XCTFail("the loaded career does not advance") }
    }

    func testSameSeedAndActionsGiveTheSameCareer() throws {
        func run(seed: UInt64) throws -> Data {
            var career = CareerFixtures.career(.rw, .speedster, seed: seed)
            for step in 0..<12 {
                guard case .match = career.advanceToNextMatch() else { break }
                if step % 3 == 0 { career.train(.dribbling) }
                career.recordPendingResult(career.simulatePendingFixture()!)
                if career.skillState("engine.1") == .available { career.unlockSkill("engine.1") }
            }
            return try CareerFixtures.json(career)
        }
        let first = try run(seed: 404)
        XCTAssertEqual(first, try run(seed: 404))
        XCTAssertNotEqual(first, try run(seed: 405))
    }

    // MARK: Texts

    func testEveryTextKeyIsInTheStringsFile() throws {
        // The table of new strings is handed over outside the repository; point this variable at it to check it.
        guard let path = ProcessInfo.processInfo.environment["SHOESBALL_PLAYER_STRINGS"],
              let text = try? String(contentsOfFile: path, encoding: .utf8) else {
            throw XCTSkip("no strings table to check against")
        }
        var table: [String: (en: String, pt: String)] = [:]
        for line in text.split(separator: "\n") {
            let fields = line.split(separator: "|", omittingEmptySubsequences: false).map(String.init)
            XCTAssertEqual(fields.count, 3, String(line))
            guard fields.count == 3 else { continue }
            XCTAssertNil(table[fields[0]], "duplicate \(fields[0])")
            table[fields[0]] = (fields[1], fields[2])
        }
        var keys = Set(PlayerCareer.allTextKeys + Profile.allTextKeys + Challenges.allTextKeys)
        var career = CareerFixtures.afterOneSeason
        career.retire()
        keys.formUnion(career.events.flatMap(\.text.keys))
        keys.formUnion(career.moments.flatMap { [$0.titleKey] + $0.text.keys })
        keys.formUnion(Position.allCases.flatMap { CoachObjective.pool(for: $0).map(\.text.key) })
        keys.formUnion(BootCatalog.all.map { Profile.unlockText($0.unlock).key })
        for key in keys.sorted() {
            XCTAssertNotNil(table[key], "missing \(key)")
        }
        XCTAssertTrue(Set(table.keys).subtracting(keys).isEmpty, "unused: \(Set(table.keys).subtracting(keys).sorted())")

        func specifiers(_ text: String) -> [String] {
            let pattern = try! NSRegularExpression(pattern: "%(\\d+\\$)?(@|d)")
            return pattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { String(text[Range($0.range, in: text)!]) }
        }
        let banned = try NSRegularExpression(pattern: "\\b(time|times|gol|gols|goleiro|torcida|tela|usuário|salvar|chute|chutes)\\b",
                                             options: [.caseInsensitive])
        for (key, entry) in table {
            XCTAssertFalse(entry.en.isEmpty || entry.pt.isEmpty, key)
            XCTAssertEqual(specifiers(entry.en), specifiers(entry.pt), key)
            XCTAssertFalse((entry.en + entry.pt).contains("\u{2014}"), key)
            XCTAssertEqual(banned.numberOfMatches(in: entry.pt, range: NSRange(entry.pt.startIndex..., in: entry.pt)), 0, key)
        }
        // What the career actually emits takes as many arguments as its sentence has places.
        for text in career.events.map(\.text) + career.moments.map(\.text) {
            XCTAssertEqual(specifiers(table[text.key]?.en ?? "").count, text.arguments.count, text.key)
        }
    }
}
