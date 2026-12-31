import Foundation

enum AchievementTier: String, Codable, CaseIterable {
    case bronze, silver, gold

    var key: String { "pf.tier.\(rawValue)" }
}

/// Something the profile can count. Achievements are thresholds on these counts.
enum ProfileMetric: String, CaseIterable {
    case matches, wins, goals, assists, cleanSheets, hatTricks, comebacks, shootoutWins, lateWinners, bigWins,
         legendWins, tenMenWins, extraTimeWins, finalsWon, trophies, seasonsCompleted, dailyCompleted, bestDailyStreak,
         bootsOwned, bootsAtMaxLevel, medals, goldMedals, penaltyGoals, freeKickGoals, tutorialCompleted,
         playerCareerMatches, playerCareerGoals, managerCareerWins, competitionWins, playerOfTheMatch,
         bestUnbeatenRun, bestWinningRun, edits
}

struct AchievementDefinition: Hashable, Identifiable {
    var name: String
    var tier: AchievementTier
    var metric: ProfileMetric
    var target: Int

    var id: String { "pf.ach.\(name)" }
    var titleKey: String { id }
    var descriptionKey: String { "\(id).body" }
}

/// An achievement as the locker room shows it: how far along it is and when it was earned.
struct Achievement: Hashable, Identifiable {
    var id: String
    var titleKey: String
    var descriptionKey: String
    var tier: AchievementTier
    var current: Int
    var target: Int
    var unlockedAt: Date?

    var isUnlocked: Bool { unlockedAt != nil }
    var progress: Double { target > 0 ? min(1, Double(current) / Double(target)) : 1 }
}

enum AchievementCatalog {
    static let all: [AchievementDefinition] = {
        func a(_ name: String, _ tier: AchievementTier, _ metric: ProfileMetric, _ target: Int) -> AchievementDefinition {
            AchievementDefinition(name: name, tier: tier, metric: metric, target: target)
        }
        return [
            a("firstWhistle", .bronze, .matches, 1),
            a("regular", .bronze, .matches, 10),
            a("seasoned", .silver, .matches, 50),
            a("institution", .gold, .matches, 150),
            a("firstWin", .bronze, .wins, 1),
            a("winningHabit", .bronze, .wins, 10),
            a("serialWinner", .silver, .wins, 50),
            a("centurion", .gold, .wins, 100),
            a("offTheMark", .bronze, .goals, 1),
            a("goalGetter", .bronze, .goals, 25),
            a("centuryOfGoals", .silver, .goals, 100),
            a("goalLegend", .gold, .goals, 250),
            a("unselfish", .bronze, .assists, 10),
            a("architect", .silver, .assists, 50),
            a("lockedDoor", .bronze, .cleanSheets, 1),
            a("brickWall", .silver, .cleanSheets, 10),
            a("fortress", .gold, .cleanSheets, 30),
            a("matchBall", .bronze, .hatTricks, 1),
            a("hatTrickHero", .gold, .hatTricks, 5),
            a("neverSayDie", .bronze, .comebacks, 1),
            a("comebackKings", .silver, .comebacks, 5),
            a("nervesOfSteel", .bronze, .shootoutWins, 1),
            a("spotKickMaster", .silver, .shootoutWins, 5),
            a("atTheDeath", .bronze, .lateWinners, 1),
            a("statement", .bronze, .bigWins, 1),
            a("steamroller", .silver, .bigWins, 10),
            a("legendSlayer", .silver, .legendWins, 1),
            a("legendTamer", .gold, .legendWins, 10),
            a("shortHanded", .silver, .tenMenWins, 1),
            a("theLongRoad", .bronze, .extraTimeWins, 1),
            a("cupFinalDay", .silver, .finalsWon, 1),
            a("silverware", .silver, .trophies, 1),
            a("trophyCabinet", .gold, .trophies, 5),
            a("fullSeason", .bronze, .seasonsCompleted, 1),
            a("longHaul", .gold, .seasonsCompleted, 10),
            a("dailyBread", .bronze, .dailyCompleted, 1),
            a("dailyDevotee", .silver, .dailyCompleted, 10),
            a("threeInARow", .bronze, .bestDailyStreak, 3),
            a("fullWeek", .silver, .bestDailyStreak, 7),
            a("wholeMonth", .gold, .bestDailyStreak, 30),
            a("bootRoom", .bronze, .bootsOwned, 12),
            a("collector", .silver, .bootsOwned, 24),
            a("fullRack", .gold, .bootsOwned, 36),
            a("brokenIn", .silver, .bootsAtMaxLevel, 1),
            a("wellWorn", .gold, .bootsAtMaxLevel, 6),
            a("onThePodium", .bronze, .medals, 7),
            a("goldStandard", .gold, .goldMedals, 7),
            a("deadBall", .bronze, .freeKickGoals, 1),
            a("fromTheSpot", .bronze, .penaltyGoals, 5),
            a("lessonLearned", .bronze, .tutorialCompleted, 1),
            a("professionalDebut", .bronze, .playerCareerMatches, 1),
            a("careerScorer", .silver, .playerCareerGoals, 50),
            a("gaffer", .silver, .managerCareerWins, 25),
            a("tournamentPlayer", .bronze, .competitionWins, 5),
            a("starMan", .silver, .playerOfTheMatch, 10),
            a("unbeatable", .silver, .bestUnbeatenRun, 10),
            a("onARoll", .silver, .bestWinningRun, 5),
            a("tailor", .bronze, .edits, 1),
        ]
    }()
}
