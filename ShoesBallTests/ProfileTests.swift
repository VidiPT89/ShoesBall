import XCTest
@testable import ShoesBallCore

final class ProfileTests: XCTestCase {
    private let when = Date(timeIntervalSince1970: 1_800_000_000)

    /// A result with the goals written out, so that scorers, assists and the order of the goals can be checked.
    private func result(home: Int, away: Int, homeScorers: [Int] = [], minutes: [Int] = []) -> MatchResult {
        var r = MatchResult()
        r.homeGoals = home
        r.awayGoals = away
        var tally: [Int: Int] = [:]
        for i in 0..<home {
            let scorer = homeScorers.indices.contains(i) ? homeScorers[i] : 9
            tally[scorer, default: 0] += 1
            r.goals.append(GoalRecord(team: 0, scorerID: scorer, scorerName: "S\(scorer)", assistID: i % 2 == 0 ? 8 : nil,
                                      minute: minutes.indices.contains(i) ? minutes[i] : 10 + i * 7, ownGoal: false, penalty: false))
        }
        for i in 0..<away {
            r.goals.append(GoalRecord(team: 1, scorerID: 109, scorerName: "R", assistID: nil,
                                      minute: minutes.indices.contains(home + i) ? minutes[home + i] : 50 + i * 9, ownGoal: false,
                                      penalty: false))
        }
        for id in [1, 8, 9, 10, 109] {
            var stats = PlayerMatchStats()
            stats.goals = tally[id] ?? (id == 109 ? away : 0)
            stats.assists = id == 8 ? (home + 1) / 2 : 0
            stats.minutes = 90
            stats.rating = 6.5 + Double(stats.goals)
            r.lines.append(PlayerMatchLine(playerID: id, team: id > 100 ? 1 : 0, name: "P\(id)", position: id == 1 ? .gk : .st,
                                           played: true, stats: stats, yellowCards: 0, sentOff: false, injured: false, conditionLeft: 0.7))
        }
        return r
    }

    private func context(_ mode: MatchMode = .quickMatch, difficulty: Difficulty = .professional) -> MatchContext {
        MatchContext(mode: mode, difficulty: difficulty, date: when, opponentName: "Rivals")
    }

    @discardableResult
    private func play(_ profile: inout Profile, _ home: Int, _ away: Int, boot: Int? = nil, context: MatchContext? = nil) -> ProfileUpdate {
        profile.record(match: result(home: home, away: away), userTeam: 0, userPlayerID: nil, bootID: boot,
                       context: context ?? self.context())
    }

    // MARK: Boots

    func testANewProfileOwnsOnlyTheStarterBoots() {
        let profile = Profile()
        let starters = BootCatalog.all.filter { $0.unlock == .starter }.map(\.id)
        XCTAssertEqual(starters.count, 6)
        XCTAssertEqual(profile.ownedBoots, starters)
        XCTAssertTrue(profile.owns(boot: profile.equippedBoot))
        XCTAssertEqual(profile.level(of: 0), 1)
        var mutable = profile
        XCTAssertFalse(mutable.equip(boot: 1))
        XCTAssertTrue(mutable.equip(boot: 12))
        XCTAssertEqual(mutable.equippedBoot, 12)
    }

    func testBootsUnlockExactlyWhenTheirConditionIsMet() {
        var profile = Profile()
        // Kometa asks for three matches.
        XCTAssertTrue(play(&profile, 0, 1).newBoots.isEmpty)
        XCTAssertTrue(play(&profile, 0, 1).newBoots.isEmpty)
        XCTAssertFalse(profile.owns(boot: 1))
        XCTAssertEqual(play(&profile, 0, 1).newBoots, [1])
        XCTAssertTrue(profile.owns(boot: 1))
        XCTAssertTrue(play(&profile, 0, 1).newBoots.isEmpty, "a pair is handed out once")
        XCTAssertEqual(profile.ownedBoots, profile.ownedBoots.sorted())

        // Every pair of the catalogue: one short of the feat it stays locked, at the feat it arrives.
        for boot in BootCatalog.all where boot.unlock != .starter {
            func profile(reaching amount: Int) -> Profile {
                var p = Profile()
                switch boot.unlock {
                case .starter: break
                case .matches: p.stats.matches = amount
                case .wins: p.stats.wins = amount
                case .goals: p.stats.goals = amount
                case .assists: p.stats.assists = amount
                case .cleanSheets: p.stats.cleanSheets = amount
                case .hatTricks: p.stats.hatTricks = amount
                case .trophies: p.stats.trophies = amount
                case .dailyStreak: p.bestDailyStreak = amount
                case .medals:
                    // Bronze is one medal, silver two, gold three.
                    var left = amount
                    for drill in Challenges.drills where left > 0 {
                        let worth = min(3, left)
                        p.drillBest[drill.id] = [drill.bronze, drill.silver, drill.gold][worth - 1]
                        left -= worth
                    }
                case .shootoutWins: p.stats.shootoutWins = amount
                case .seasons: p.stats.seasonsCompleted = amount
                case .legendWins: p.stats.legendWins = amount
                case .freeKickGoals: p.stats.freeKickGoals = amount
                }
                return p
            }
            let target = Profile().unlockProgress(boot.unlock).target
            XCTAssertGreaterThan(target, 0)
            var short = profile(reaching: target - 1)
            XCTAssertFalse(short.setOverride(PlayerOverride(number: 7), forPlayer: 1, date: when).newBoots.contains(boot.id), boot.name)
            XCTAssertFalse(short.owns(boot: boot.id), boot.name)
            var there = profile(reaching: target)
            XCTAssertTrue(there.setOverride(PlayerOverride(number: 7), forPlayer: 1, date: when).newBoots.contains(boot.id), boot.name)
            XCTAssertTrue(there.owns(boot: boot.id), boot.name)
            XCTAssertEqual(Profile.unlockText(boot.unlock).arguments, [.number(target)])
        }
    }

    func testBootsUnlockFromPlay() {
        var profile = Profile()
        var legend = context(difficulty: .legend)
        legend.userFreeKickGoals = 1
        let update = profile.record(match: result(home: 5, away: 0, homeScorers: [9, 9, 9, 10, 10]), userTeam: 0, userPlayerID: nil,
                                    bootID: 0, context: legend)
        // Five goals, a hat-trick, a free kick and a win on the hardest level in one afternoon.
        let names = Set(update.newBoots.map { BootCatalog.model($0).name })
        XCTAssertEqual(names, ["Martelo", "Brisa Nove", "Raio Fino", "Vulcano"])
        XCTAssertEqual(profile.stats.goals, 5)
        XCTAssertEqual(profile.stats.assists, 3)
        XCTAssertEqual(profile.stats.hatTricks, 1)
        XCTAssertEqual(profile.stats.cleanSheets, 1)
        XCTAssertEqual(profile.stats.bigWins, 1)
        XCTAssertEqual(profile.usage(of: 0).goals, 5)

        var keeper = Profile()
        for _ in 0..<3 { play(&keeper, 1, 0) }
        XCTAssertTrue(keeper.owns(boot: BootCatalog.all.first { $0.name == "Raiz" }!.id))
        XCTAssertTrue(keeper.recordSeasonCompleted(bootID: 24, seasonYear: 2026, date: when).newBoots
            .contains(BootCatalog.all.first { $0.name == "Trilho" }!.id))
        XCTAssertEqual(keeper.usage(of: 24).seasons, [2026])
        keeper.recordSeasonCompleted(bootID: 24, seasonYear: 2026, date: when)
        XCTAssertEqual(keeper.usage(of: 24).seasons, [2026])
        XCTAssertTrue(keeper.recordTrophy(bootID: 24, date: when).newBoots.contains(BootCatalog.all.first { $0.name == "Fio de Prumo" }!.id))
        XCTAssertEqual(keeper.usage(of: 24).trophies, 1)
    }

    func testBootLevelsRiseWithMatchesAndStopAtFive() {
        var profile = Profile()
        var ups: [BootLevelUp] = []
        var levels: [Int: Int] = [:]
        for match in 1...100 {
            ups += play(&profile, 1, 1, boot: 6).bootLevelUps
            levels[match] = profile.level(of: 6)
        }
        XCTAssertEqual(ups, [BootLevelUp(bootID: 6, level: 2), BootLevelUp(bootID: 6, level: 3), BootLevelUp(bootID: 6, level: 4),
                             BootLevelUp(bootID: 6, level: 5)])
        XCTAssertEqual(levels[4], 1)
        XCTAssertEqual(levels[5], 2)
        XCTAssertEqual(levels[14], 2)
        XCTAssertEqual(levels[15], 3)
        XCTAssertEqual(levels[35], 4)
        XCTAssertEqual(levels[69], 4)
        XCTAssertEqual(levels[70], 5)
        XCTAssertEqual(levels[100], BootCatalog.maxLevel)
        XCTAssertEqual(profile.usage(of: 6).matches, 100)
        XCTAssertEqual(profile.level(of: 7), 1)
        XCTAssertEqual(profile.value(of: .bootsAtMaxLevel), 1)
    }

    // MARK: Statistics, records, achievements

    func testAchievementsAreManyUniqueAndUnlockOnce() {
        let catalogue = AchievementCatalog.all
        XCTAssertGreaterThanOrEqual(catalogue.count, 40)
        XCTAssertEqual(Set(catalogue.map(\.id)).count, catalogue.count)
        XCTAssertTrue(catalogue.allSatisfy { $0.target > 0 })
        XCTAssertEqual(Set(catalogue.map(\.metric)).count, ProfileMetric.allCases.count, "every metric earns something")

        var profile = Profile()
        XCTAssertTrue(profile.achievements.allSatisfy { !$0.isUnlocked && $0.current < $0.target })
        let first = play(&profile, 2, 1)
        XCTAssertEqual(Set(first.newAchievements), ["pf.ach.firstWhistle", "pf.ach.firstWin", "pf.ach.offTheMark"])
        let second = play(&profile, 2, 1)
        XCTAssertTrue(second.newAchievements.isEmpty, "nothing is announced twice")
        let shown = profile.achievements
        XCTAssertEqual(shown.count, catalogue.count)
        XCTAssertEqual(shown.first { $0.id == "pf.ach.firstWin" }?.unlockedAt, when)
        let regular = shown.first { $0.id == "pf.ach.regular" }
        XCTAssertEqual(regular?.current, 2)
        XCTAssertEqual(regular?.target, 10)
        XCTAssertEqual(regular?.isUnlocked, false)
        var announced = first.newAchievements
        for _ in 0..<60 { announced += play(&profile, 3, 0).newAchievements }
        XCTAssertEqual(Set(announced).count, announced.count)
        XCTAssertTrue(announced.contains("pf.ach.seasoned"))
        XCTAssertTrue(announced.contains("pf.ach.brickWall"))
        XCTAssertTrue(announced.contains("pf.ach.steamroller"))
        XCTAssertTrue(announced.contains("pf.ach.unbeatable"))
        XCTAssertEqual(profile.unlockedAchievements.count, announced.count)
    }

    func testAchievementsFromOtherSourcesThanMatches() {
        var profile = Profile()
        var earned: [String] = []
        for step in Tutorial.steps { earned += profile.completeTutorialStep(step.id, date: when).newAchievements }
        XCTAssertTrue(profile.tutorialCompleted)
        XCTAssertEqual(earned, ["pf.ach.lessonLearned"])
        XCTAssertTrue(profile.completeTutorialStep("move", date: when).isEmpty)
        for drill in Challenges.drills { earned += profile.recordDrill(drill.id, score: drill.bronze, date: when).newAchievements }
        XCTAssertTrue(earned.contains("pf.ach.onThePodium"))
        for drill in Challenges.drills { earned += profile.recordDrill(drill.id, score: drill.gold, date: when).newAchievements }
        XCTAssertTrue(earned.contains("pf.ach.goldStandard"))
        XCTAssertEqual(profile.medalCount, 21)
        profile.recordDrill("passing", score: 1, date: when)
        XCTAssertEqual(profile.bestScore(drill: "passing"), Challenges.drill("passing")?.gold, "a worse score does not replace the best")
        XCTAssertEqual(profile.medal(drill: "passing"), .gold)
        XCTAssertTrue(profile.owns(boot: BootCatalog.all.first { $0.name == "Orvalho" }!.id))
        earned += profile.setOverride(ClubOverride(name: "Atlético da Ribeira"), forClub: 3, date: when).newAchievements
        XCTAssertTrue(earned.contains("pf.ach.tailor"))
        XCTAssertEqual(Set(earned).count, earned.count)
    }

    func testRecordsOnlyMoveForward() {
        var profile = Profile()
        XCTAssertEqual(Set(play(&profile, 3, 1).brokenRecords),
                       [.biggestWin, .mostGoalsInMatch, .mostGoalsByPlayer, .mostAssistsInMatch, .longestUnbeatenRun, .longestWinningRun])
        XCTAssertEqual(profile.record(.biggestWin)?.value, 2)
        XCTAssertEqual(profile.record(.biggestWin)?.score, "3-1")
        XCTAssertEqual(profile.record(.biggestWin)?.opponent, "Rivals")
        XCTAssertEqual(profile.record(.biggestWin)?.date, when)
        XCTAssertEqual(Set(play(&profile, 2, 1).brokenRecords), [.longestUnbeatenRun, .longestWinningRun])
        XCTAssertEqual(profile.record(.biggestWin)?.score, "3-1")
        XCTAssertTrue(play(&profile, 6, 0).brokenRecords.contains(.biggestWin))
        XCTAssertEqual(profile.record(.biggestWin)?.value, 6)
        XCTAssertEqual(profile.record(.mostGoalsInMatch)?.value, 6)
        XCTAssertEqual(profile.record(.longestCleanSheetRun)?.value, 1)
        XCTAssertEqual(play(&profile, 1, 1).brokenRecords, [.longestUnbeatenRun])
        XCTAssertEqual(profile.record(.longestWinningRun)?.value, 3)
        XCTAssertTrue(play(&profile, 0, 2).brokenRecords.isEmpty)
        XCTAssertEqual(profile.stats.currentUnbeatenRun, 0)
        XCTAssertEqual(profile.record(.longestUnbeatenRun)?.value, 4)
        XCTAssertEqual(profile.stats.matches, 5)
        XCTAssertEqual(profile.stats.wins, 3)
        XCTAssertEqual(profile.stats.draws, 1)
        XCTAssertEqual(profile.stats.losses, 1)
        XCTAssertEqual(profile.stats.goals, 12)
        XCTAssertEqual(profile.stats.goalsAgainst, 5)
        XCTAssertEqual(profile.statLines.first, ProfileStatLine(key: "pf.stat.matches", value: 5))
    }

    func testComebacksLateWinnersAndScenarios() {
        var profile = Profile()
        // 0-1 down, then two goals, the winner in the 88th minute.
        let comeback = result(home: 2, away: 1, minutes: [60, 88, 20])
        let update = profile.record(match: comeback, userTeam: 0, userPlayerID: nil, bootID: nil, context: context())
        XCTAssertEqual(profile.stats.comebacks, 1)
        XCTAssertEqual(profile.stats.lateWinners, 1)
        XCTAssertTrue(update.newAchievements.contains("pf.ach.neverSayDie"))
        XCTAssertTrue(update.newAchievements.contains("pf.ach.atTheDeath"))
        XCTAssertEqual(profile.record(.biggestComeback)?.value, 1)
        // Ahead all the way: no comeback.
        profile.record(match: result(home: 2, away: 1, minutes: [10, 30, 80]), userTeam: 0, userPlayerID: nil, bootID: nil, context: context())
        XCTAssertEqual(profile.stats.comebacks, 1)
        XCTAssertEqual(profile.stats.lateWinners, 1)

        // A daily scenario that starts two down: the goals it began with are nobody's.
        var daily = context(.dailyChallenge)
        daily.scenario = MatchScenario(homeGoals: 2, awayGoals: 0, minute: 55)
        var late = MatchResult()
        late.homeGoals = 2
        late.awayGoals = 3
        late.goals = (0..<3).map { GoalRecord(team: 1, scorerID: 109, scorerName: "R", assistID: nil, minute: 60 + $0 * 10, ownGoal: false, penalty: $0 == 0) }
        let goalsBefore = profile.stats.goals
        profile.record(match: late, userTeam: 1, userPlayerID: nil, bootID: nil, context: daily)
        XCTAssertEqual(profile.stats.goals, goalsBefore + 3)
        XCTAssertEqual(profile.stats.comebacks, 2)
        XCTAssertEqual(profile.record(.biggestComeback)?.value, 2)
        XCTAssertEqual(profile.stats.penaltyGoals, 1)
        XCTAssertEqual(profile.stats.cleanSheets, 0, "a scenario under way is no clean sheet")
        XCTAssertEqual(profile.stats.matchesByMode["dailyChallenge"], 1)
        XCTAssertEqual(Profile.deepestDeficit(late, team: 1, scenario: daily.scenario), 2)
    }

    func testShootoutsFinalsAndWatchedMatches() {
        var profile = Profile()
        var kicks = MatchResult()
        kicks.homeShootout = 3
        kicks.awayShootout = 4
        let shootout = MatchContext(mode: .shootout, date: when, scenario: MatchScenario(minute: 120, startWithShootout: true))
        let update = profile.record(match: kicks, userTeam: 1, userPlayerID: nil, bootID: 0, context: shootout)
        XCTAssertEqual(profile.stats.shootoutWins, 1)
        XCTAssertEqual(profile.stats.shootoutsPlayed, 1)
        XCTAssertEqual(profile.stats.matches, 0, "a shootout on its own is not a match")
        XCTAssertEqual(profile.usage(of: 0).matches, 0)
        XCTAssertTrue(update.newAchievements.contains("pf.ach.nervesOfSteel"))
        XCTAssertTrue(update.newBoots.contains(BootCatalog.all.first { $0.name == "Ventosa" }!.id))

        var final = result(home: 1, away: 1)
        final.homeShootout = 5
        final.awayShootout = 4
        final.wentToExtraTime = true
        final.homeStats.redCards = 1
        var cup = context(.managerCareer)
        cup.isFinal = true
        cup.trophyWon = true
        profile.record(match: final, userTeam: 0, userPlayerID: nil, bootID: 12, context: cup)
        XCTAssertEqual(profile.stats.wins, 1)
        XCTAssertEqual(profile.stats.shootoutWins, 2)
        XCTAssertEqual(profile.stats.finalsWon, 1)
        XCTAssertEqual(profile.stats.trophies, 1)
        XCTAssertEqual(profile.stats.extraTimeWins, 1)
        XCTAssertEqual(profile.stats.tenMenWins, 1)
        XCTAssertEqual(profile.usage(of: 12).trophies, 1)
        XCTAssertEqual(profile.value(of: .managerCareerWins), 1)
        XCTAssertNil(profile.record(.biggestWin), "a win on penalties has no margin")

        let before = profile.stats
        XCTAssertTrue(profile.record(match: result(home: 4, away: 0), userTeam: nil, userPlayerID: nil, bootID: nil, context: context()).isEmpty)
        XCTAssertEqual(profile.stats.matchesWatched, 1)
        XCTAssertEqual(profile.stats.matches, before.matches)
        XCTAssertEqual(profile.stats.goals, before.goals)
    }

    func testLockedFootballerGetsHisOwnNumbers() {
        var profile = Profile()
        var match = result(home: 4, away: 0, homeScorers: [10, 10, 10, 9])
        match.playerOfTheMatchID = 10
        profile.record(match: match, userTeam: 0, userPlayerID: 10, bootID: 18, context: context(.playerCareer))
        XCTAssertEqual(profile.stats.goals, 3)
        XCTAssertEqual(profile.stats.assists, 0)
        XCTAssertEqual(profile.stats.hatTricks, 1)
        XCTAssertEqual(profile.stats.playerOfTheMatch, 1)
        XCTAssertEqual(profile.stats.playerCareerGoals, 3)
        XCTAssertEqual(profile.record(.highestRating)?.value, 95)
        XCTAssertEqual(profile.usage(of: 18).goals, 3)
        XCTAssertNotNil(profile.unlockedAchievements["pf.ach.professionalDebut"])
        // The team's other scorers are not his.
        profile.record(match: result(home: 2, away: 0, homeScorers: [9, 9]), userTeam: 0, userPlayerID: 10, bootID: 18, context: context(.playerCareer))
        XCTAssertEqual(profile.stats.goals, 3)
        XCTAssertEqual(profile.record(.mostGoalsByPlayer)?.value, 3)
    }

    // MARK: Daily streak

    func testDailyStreak() {
        var profile = Profile()
        func day(_ month: Int, _ day: Int, year: Int = 2027) -> DateComponents { DateComponents(year: year, month: month, day: day) }
        XCTAssertEqual(profile.currentDailyStreak(on: day(2, 26)), 0)
        XCTAssertEqual(profile.completeDaily(date: day(2, 26), at: when).newAchievements, ["pf.ach.dailyBread"])
        XCTAssertEqual(profile.dailyStreak, 1)
        XCTAssertTrue(profile.hasCompletedDaily(on: day(2, 26)))
        // The same day twice counts once.
        XCTAssertTrue(profile.completeDaily(date: day(2, 26), at: when).isEmpty)
        XCTAssertEqual(profile.dailyStreak, 1)
        XCTAssertEqual(profile.stats.dailyCompleted, 1)
        profile.completeDaily(date: day(2, 27), at: when)
        profile.completeDaily(date: day(2, 28), at: when)
        // Across the end of the month.
        let fourth = profile.completeDaily(date: day(3, 1), at: when)
        XCTAssertEqual(profile.dailyStreak, 4)
        XCTAssertEqual(profile.bestDailyStreak, 4)
        XCTAssertEqual(fourth.brokenRecords, [.bestDailyStreak])
        XCTAssertNotNil(profile.unlockedAchievements["pf.ach.threeInARow"])
        XCTAssertEqual(profile.currentDailyStreak(on: day(3, 1)), 4)
        XCTAssertEqual(profile.currentDailyStreak(on: day(3, 2)), 4, "today's challenge is still to play")
        XCTAssertEqual(profile.currentDailyStreak(on: day(3, 3)), 0)
        // A missed day starts again; the best stays.
        let after = profile.completeDaily(date: day(3, 3), at: when)
        XCTAssertEqual(profile.dailyStreak, 1)
        XCTAssertEqual(profile.bestDailyStreak, 4)
        XCTAssertTrue(after.brokenRecords.isEmpty)
        // A clock set back changes nothing.
        profile.completeDaily(date: day(3, 2), at: when)
        XCTAssertEqual(profile.dailyStreak, 1)
        XCTAssertEqual(profile.stats.dailyCompleted, 5)
        profile.completeDaily(date: day(3, 4), at: when)
        profile.completeDaily(date: day(3, 5), at: when)
        profile.completeDaily(date: day(3, 6), at: when)
        let fifth = profile.completeDaily(date: day(3, 7), at: when)
        XCTAssertEqual(profile.dailyStreak, 5)
        XCTAssertEqual(fifth.newBoots.map { BootCatalog.model($0).name }, ["Metrónomo"])
        // New year's eve into new year's day.
        var other = Profile()
        other.completeDaily(date: day(12, 31, year: 2027), at: when)
        other.completeDaily(date: day(1, 1, year: 2028), at: when)
        XCTAssertEqual(other.dailyStreak, 2)
    }

    // MARK: Editor

    func testOverridesApplyToAWorld() throws {
        var world = World.generate()
        let club = world.clubs[5]
        let player = try XCTUnwrap(world.players(of: club.id).first)
        var profile = Profile()
        let kit = Kit(pattern: .hoops, primary: RGB(0x112233), secondary: RGB(0xFFEEDD), shorts: RGB(0x112233), socks: RGB(0xFFEEDD))
        let crest = Crest(shape: 3, division: 2, symbol: 9, primary: RGB(0x112233), secondary: RGB(0xFFEEDD), accent: RGB(0xABCDEF))
        profile.setOverride(ClubOverride(name: "Moinhos de Valbom", shortName: "MVB", homeKit: kit, crest: crest), forClub: club.id, date: when)
        profile.setOverride(PlayerOverride(firstName: "Belmiro", lastName: "Quintela", number: 77,
                                           appearance: Appearance(skinTone: 2, hairStyle: 4, hairColour: 1, heightCm: 191, build: 2)),
                            forPlayer: player.id, date: when)
        profile.setOverride(ClubOverride(name: "Nowhere"), forClub: 9_999, date: when)
        profile.apply(to: &world)
        let edited = try XCTUnwrap(world.club(club.id))
        XCTAssertEqual(edited.name, "Moinhos de Valbom")
        XCTAssertEqual(edited.shortName, "MVB")
        XCTAssertEqual(edited.homeKit, kit)
        XCTAssertEqual(edited.awayKit, club.awayKit, "what was not edited stays")
        XCTAssertEqual(edited.crest, crest)
        XCTAssertEqual(edited.city, club.city)
        let footballer = try XCTUnwrap(world.player(player.id))
        XCTAssertEqual(footballer.fullName, "Belmiro Quintela")
        XCTAssertEqual(footballer.number, 77)
        XCTAssertEqual(footballer.appearance.heightCm, 191)
        XCTAssertEqual(footballer.attributes, player.attributes)
        XCTAssertEqual(world.matchTeam(for: club.id).name, "Moinhos de Valbom")
        XCTAssertEqual(world.clubs.count, 96)
        // An empty override removes the edit.
        profile.setOverride(ClubOverride(), forClub: club.id, date: when)
        XCTAssertNil(profile.clubOverrides[club.id])
    }

    // MARK: Saves

    func testProfileRoundTripAndTolerantDecoding() throws {
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent("shoesball-profile-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: directory) }
        var profile = Profile()
        for _ in 0..<6 { play(&profile, 3, 1, boot: 6) }
        profile.completeDaily(date: DateComponents(year: 2027, month: 4, day: 2), at: when)
        profile.recordDrill("slalom", score: 72, date: when)
        profile.setOverride(ClubOverride(name: "Moinhos de Valbom"), forClub: 4, date: when)
        profile.setOverride(PlayerOverride(number: 10), forPlayer: 321, date: when)
        let store = SaveStore(directory: directory, currentVersion: Profile.saveVersion)
        try store.save(profile, kind: Profile.saveKind, slot: 0)
        guard case .loaded(let loaded, _) = store.load(Profile.self, kind: Profile.saveKind, slot: 0) else {
            return XCTFail("the profile did not load")
        }
        XCTAssertEqual(loaded.ownedBoots, profile.ownedBoots)
        XCTAssertEqual(loaded.bootUsage, profile.bootUsage)
        XCTAssertEqual(loaded.stats, profile.stats)
        XCTAssertEqual(loaded.records, profile.records)
        XCTAssertEqual(loaded.unlockedAchievements, profile.unlockedAchievements)
        XCTAssertEqual(loaded.clubOverrides, profile.clubOverrides)
        XCTAssertEqual(loaded.playerOverrides, profile.playerOverrides)
        XCTAssertEqual(loaded.drillBest, profile.drillBest)
        XCTAssertEqual(loaded.lastDaily, profile.lastDaily)
        XCTAssertEqual(loaded.dailyStreak, 1)
        XCTAssertEqual(loaded.level(of: 6), 2)

        // An older file: fields that did not exist yet, and one from the future.
        let encoded = try JSONEncoder().encode(profile)
        var object = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        for key in ["records", "drillBest", "clubOverrides", "tutorialSteps", "bestDailyStreak", "equippedBoot"] {
            XCTAssertNotNil(object.removeValue(forKey: key), key)
        }
        var stats = try XCTUnwrap(object["stats"] as? [String: Any])
        stats.removeValue(forKey: "comebacks")
        object["stats"] = stats
        object["somethingNew"] = true
        let old = try JSONDecoder().decode(Profile.self, from: JSONSerialization.data(withJSONObject: object))
        XCTAssertEqual(old.stats.matches, 6)
        XCTAssertEqual(old.stats.comebacks, 0)
        XCTAssertTrue(old.records.isEmpty)
        XCTAssertEqual(old.ownedBoots, profile.ownedBoots)
        XCTAssertTrue(old.owns(boot: old.equippedBoot))
        XCTAssertEqual(old.unlockedAchievements, profile.unlockedAchievements)
        let empty = try JSONDecoder().decode(Profile.self, from: Data("{}".utf8))
        XCTAssertEqual(empty.ownedBoots, Profile().ownedBoots)
        XCTAssertEqual(empty.stats, AllTimeStats())
    }

    func testWeeklyObjectivesAreTheSameForAWeekAndCountOnce() {
        let monday = DailyDate(year: 2027, month: 1, day: 4), sunday = DailyDate(year: 2027, month: 1, day: 10)
        XCTAssertEqual(WeeklyObjectives.week(of: monday), WeeklyObjectives.week(of: sunday))
        XCTAssertEqual(WeeklyObjectives.week(of: DailyDate(year: 2027, month: 1, day: 11)), WeeklyObjectives.week(of: monday) + 1)
        XCTAssertEqual(WeeklyObjectives.week(of: DailyDate(year: 2027, month: 1, day: 3)), WeeklyObjectives.week(of: monday) - 1)

        var profile = Profile()
        profile.refreshWeekly(on: monday)
        let first = profile.weekly
        XCTAssertEqual(first?.objectives.count, 3)
        XCTAssertEqual(Set(first?.objectives.map(\.metric) ?? []).count, 3)
        profile.refreshWeekly(on: sunday)
        XCTAssertEqual(profile.weekly, first, "the same week keeps its objectives and their progress")
        XCTAssertFalse(profile.weeklyAllDone)

        // Every objective reached: the week counts, and counts once.
        var reached = first?.objectives ?? []
        for index in reached.indices {
            XCTAssertEqual(profile.progress(of: reached[index]), 0)
            reached[index].baseline = -reached[index].target
        }
        profile.weekly?.objectives = reached
        XCTAssertTrue(profile.weeklyAllDone)
        profile.settleWeekly()
        profile.settleWeekly()
        XCTAssertEqual(profile.weeksCompleted, 1)

        // A clock set back does not start an older week; the next week starts afresh.
        profile.refreshWeekly(on: DailyDate(year: 2026, month: 12, day: 1))
        XCTAssertEqual(profile.weekly?.week, first?.week)
        profile.refreshWeekly(on: DailyDate(year: 2027, month: 1, day: 11))
        XCTAssertEqual(profile.weekly?.counted, false)
        XCTAssertEqual(profile.weekly?.week, (first?.week ?? 0) + 1)

        // A profile saved before the objectives existed still opens.
        XCTAssertNil((try? JSONDecoder().decode(Profile.self, from: Data("{}".utf8)))?.weekly)
    }
}
