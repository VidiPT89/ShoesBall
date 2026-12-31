import XCTest
@testable import ShoesBallCore

final class OriginalityTests: XCTestCase {
    /// Words and phrases that belong to real clubs, competitions and grounds.
    static let realNames = [
        "real", "united", "city", "sporting", "benfica", "porto", "barcelona", "madrid", "bayern", "borussia",
        "juventus", "milan", "inter", "arsenal", "chelsea", "liverpool", "manchester", "tottenham", "hotspur", "ajax",
        "celtic", "rangers", "roma", "lazio", "napoli", "sevilla", "valencia", "atletico", "athletic", "dortmund",
        "schalke", "leipzig", "paris", "lyon", "marseille", "monaco", "boca", "river plate", "flamengo", "santos",
        "palmeiras", "corinthians", "galatasaray", "fenerbahce", "olympiacos", "braga", "villarreal", "everton",
        "newcastle", "aston villa", "west ham", "leeds", "wanderers", "rovers", "albion", "eintracht", "hertha",
        "werder", "fiorentina", "atalanta", "torino", "sampdoria", "genoa", "premier league", "bundesliga", "la liga",
        "laliga", "serie a", "ligue 1", "primeira liga", "eredivisie", "champions league", "europa league",
        "libertadores", "world cup", "wembley", "camp nou", "bernabeu", "san siro", "old trafford", "anfield",
        "maracana", "allianz",
    ]

    func testBlocklistIsLargeAndNormalised() {
        XCTAssertGreaterThanOrEqual(Set(NameBlocklist.entries).count, 300)
        for entry in NameBlocklist.entries {
            XCTAssertEqual(entry, NameBlocklist.normalise(entry), "\(entry) is not normalised")
            XCTAssertTrue(entry.contains(" "), "\(entry) is not a first name and a surname")
        }
    }

    func testEveryNationHasEnoughNames() {
        XCTAssertEqual(Nations.all.count, 16)
        XCTAssertEqual(Set(Nations.all.map(\.name)).count, 16)
        XCTAssertEqual(Set(Nations.all.map(\.code)).count, 16)
        XCTAssertEqual(Nations.all.filter { $0.league >= 0 }.map(\.league), [0, 1, 2, 3])
        for nation in Nations.all {
            XCTAssertGreaterThanOrEqual(Set(nation.firstNames).count, 60, nation.name)
            XCTAssertGreaterThanOrEqual(Set(nation.surnames).count, 90, nation.name)
            XCTAssertTrue((2...3).contains(nation.flagColours.count))
            XCTAssertTrue((0..<Nation.flagLayoutCount).contains(nation.flagLayout))
        }
        for flavour in NameFlavour.allCases {
            let first = NamePools.firstNames(flavour), last = NamePools.surnames(flavour)
            XCTAssertEqual(first.count, Set(first).count, "\(flavour) repeats a first name")
            XCTAssertEqual(last.count, Set(last).count, "\(flavour) repeats a surname")
        }
    }

    func testGeneratorNeverReturnsABlockedName() {
        var generator = NameGenerator()
        var rng = SeededRandom(seed: 99)
        for nation in Nations.all {
            for _ in 0..<4_000 {
                let name = generator.next(nation: nation, rng: &rng)
                XCTAssertFalse(NameBlocklist.contains("\(name.first) \(name.last)"), "\(name.first) \(name.last)")
            }
        }
    }

    func testBlocklistRecognisesAccentedSpellings() {
        XCTAssertTrue(NameBlocklist.contains("Thomas Müller"))
        XCTAssertTrue(NameBlocklist.contains("Rúben Dias"))
        XCTAssertFalse(NameBlocklist.contains("Zeferino Abrantes"))
    }

    func testNoGeneratedPlayerSharesAFamousName() {
        let world = World.generate()
        for player in world.players {
            XCTAssertFalse(NameBlocklist.contains(player.fullName), player.fullName)
        }
    }

    func testNoClubStadiumOrCompetitionUsesARealName() {
        let world = World.generate()
        var texts: [String] = [world.continentalName, world.nationsCupName]
        for league in world.leagues { texts += [league.name, league.cupName] + league.divisionNames }
        for club in world.clubs { texts += [club.name, club.nickname, club.city, club.stadium.name] }
        texts += world.nations.map(\.name)
        for text in texts {
            let padded = " " + NameBlocklist.normalise(text) + " "
            for real in OriginalityTests.realNames {
                XCTAssertFalse(padded.contains(" \(real) "), "\"\(text)\" uses \"\(real)\"")
            }
        }
    }
}
