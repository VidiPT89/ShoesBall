import XCTest
@testable import ShoesBallCore

final class WorldTests: XCTestCase {
    static let world = World.generate()

    private func json(_ world: World) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(world)
    }

    func testWorldHasNinetySixClubsAndAboutTwoThousandFourHundredPlayers() {
        let world = WorldTests.world
        XCTAssertEqual(world.clubs.count, 96)
        XCTAssertTrue((2_300...2_500).contains(world.players.count))
        XCTAssertEqual(world.leagues.count, 4)
        for league in 0..<4 {
            for division in 0..<2 {
                XCTAssertEqual(world.clubs(inLeague: league, division: division).count, 12)
            }
        }
        XCTAssertEqual(Set(world.players.map(\.id)).count, world.players.count)
        XCTAssertEqual(world.continentalEntrants.count, 16)
    }

    func testSameSeedGivesTheSameBytes() throws {
        let first = try json(World.generate(seed: 42))
        let second = try json(World.generate(seed: 42))
        XCTAssertEqual(first, second)
        XCTAssertNotEqual(first, try json(World.generate(seed: 43)))
    }

    func testWorldSurvivesARoundTrip() throws {
        let data = try json(WorldTests.world)
        let decoded = try JSONDecoder().decode(World.self, from: data)
        XCTAssertEqual(try json(decoded), data)
        let club = decoded.clubs[17]
        XCTAssertEqual(decoded.players(of: club.id).map(\.id), WorldTests.world.players(of: club.id).map(\.id))
        XCTAssertEqual(decoded.club(club.id)?.name, club.name)
    }

    func testClubsAreCompleteAndDistinct() {
        let world = WorldTests.world
        XCTAssertEqual(Set(world.clubs.map(\.shortName)).count, 96)
        XCTAssertEqual(Set(world.clubs.map(\.name)).count, 96)
        XCTAssertEqual(Set(world.clubs.map(\.stadium.name)).count, 96)
        for club in world.clubs {
            XCTAssertEqual(club.shortName.count, 3)
            XCTAssertFalse(club.nickname.isEmpty)
            XCTAssertFalse(club.city.isEmpty)
            XCTAssertTrue((4_000...70_000).contains(club.stadium.capacity), club.name)
            XCTAssertTrue((1...5).contains(club.stadium.atmosphere))
            XCTAssertTrue(club.division == 0 ? (55...90).contains(club.reputation) : (30...60).contains(club.reputation))
            XCTAssertGreaterThan(club.transferBudget, 0)
            XCTAssertGreaterThan(club.balance, 0)
            let wages = world.players(of: club.id).reduce(0) { $0 + $1.weeklyWage }
            XCTAssertGreaterThanOrEqual(club.wageBudget, wages)
            let rival = world.club(club.rivalID)
            XCTAssertEqual(rival?.league, club.league)
            XCTAssertEqual(rival?.rivalID, club.id)
            XCTAssertTrue(WorldGenerator.formations(for: club.style).contains(club.tactic.formation))
        }
    }

    func testEverySquadHasAValidLineup() {
        let world = WorldTests.world
        for club in world.clubs {
            let squad = world.players(of: club.id)
            XCTAssertEqual(squad.count, 25)
            XCTAssertEqual(squad.filter { $0.position == .gk }.count, 3)
            XCTAssertEqual(squad.filter { $0.position.line == .defence }.count, 8)
            XCTAssertEqual(squad.filter { $0.position.line == .midfield }.count, 8)
            XCTAssertEqual(squad.filter { $0.position.line == .attack }.count, 6)
            XCTAssertEqual(Set(squad.map(\.number)).count, 25, "\(club.name) repeats a shirt number")
            XCTAssertEqual(club.lineup.count, 11)
            XCTAssertEqual(Set(club.lineup + club.bench).count, 18)
            XCTAssertEqual(club.bench.count, 7)
            let starters = club.lineup.compactMap { world.player($0) }
            XCTAssertEqual(starters.count, 11)
            XCTAssertTrue(starters.allSatisfy { $0.clubID == club.id && $0.isAvailable })
            XCTAssertEqual(starters.first?.position, .gk)
            XCTAssertEqual(starters.first?.number, 1)
            XCTAssertTrue(club.bench.contains { world.player($0)?.position == .gk })
            for (slot, player) in zip(club.tactic.formation.slots, starters) {
                XCTAssertEqual(player.position.line, slot.position.line, "\(club.name): \(player.position) at \(slot.position)")
            }
        }
    }

    func testPlayersAreBelievable() {
        let world = WorldTests.world
        var feet: [Foot: Int] = [:]
        for player in world.players {
            XCTAssertTrue((17...36).contains(player.age))
            XCTAssertGreaterThanOrEqual(player.potential, player.overall)
            XCTAssertTrue((1...20).contains(player.personality.ambition))
            XCTAssertTrue((1...20).contains(player.personality.loyalty))
            XCTAssertTrue((1...20).contains(player.personality.temperament))
            XCTAssertGreaterThan(player.weeklyWage, 0)
            XCTAssertGreaterThan(player.contractEndYear, world.seasonYear)
            XCTAssertGreaterThan(player.releaseClause, 0)
            XCTAssertGreaterThan(world.marketValue(of: player), 0)
            XCTAssertTrue(BootCatalog.all.indices.contains(player.boot))
            if player.position == .gk {
                XCTAssertLessThan(player.attributes.finishing, player.attributes.reflexes)
            } else {
                XCTAssertLessThan(player.attributes.reflexes, 25)
            }
            feet[player.foot, default: 0] += 1
        }
        let total = Double(world.players.count)
        XCTAssertEqual(Double(feet[.right] ?? 0) / total, 0.72, accuracy: 0.05)
        XCTAssertEqual(Double(feet[.left] ?? 0) / total, 0.22, accuracy: 0.05)
        XCTAssertEqual(Double(feet[.both] ?? 0) / total, 0.06, accuracy: 0.03)

        let young = world.players.filter { $0.age <= 20 }
        let prime = world.players.filter { (25...29).contains($0.age) }
        func room(_ list: [Player]) -> Double { Double(list.reduce(0) { $0 + $1.potential - $1.overall }) / Double(list.count) }
        XCTAssertGreaterThan(room(young), room(prime) + 5)
        XCTAssertGreaterThan(Double(prime.count) / total, 0.3)
        XCTAssertGreaterThan(Double(young.count) / total, 0.1)
    }

    func testTopDivisionsAreStrongerAndSquadsHaveStarsAndYoungsters() {
        let world = WorldTests.world
        func level(_ club: Club) -> Double {
            let starters = club.lineup.compactMap { world.player($0) }
            return Double(starters.reduce(0) { $0 + $1.overall }) / 11
        }
        for league in 0..<4 {
            let top = world.clubs(inLeague: league, division: 0).map(level).reduce(0, +) / 12
            let second = world.clubs(inLeague: league, division: 1).map(level).reduce(0, +) / 12
            XCTAssertGreaterThan(top, second + 8)
        }
        for club in world.clubs {
            let squad = world.players(of: club.id)
            let best = squad.map(\.overall).max() ?? 0
            XCTAssertGreaterThan(Double(best), level(club) + 2, "\(club.name) has no star")
            XCTAssertGreaterThanOrEqual(squad.filter { $0.role == .prospect && $0.age <= 20 }.count, 4)
        }
    }

    func testAwayKitsSettleEveryClashInADivision() {
        let world = WorldTests.world
        for league in 0..<4 {
            let clubs = world.clubs(inLeague: league)
            for home in clubs {
                XCTAssertFalse(home.homeKit.clashes(with: home.awayKit))
                for away in clubs where away.id != home.id && home.homeKit.clashes(with: away.homeKit) {
                    XCTAssertFalse(home.homeKit.clashes(with: away.awayKit), "\(home.name) v \(away.name)")
                    let teams = world.matchTeams(home: home.id, away: away.id)
                    XCTAssertFalse(teams.home.kit.clashes(with: teams.away.kit))
                }
            }
        }
    }

    func testNationalSquadsAreComplete() {
        let world = WorldTests.world
        for nation in world.nations {
            let squad = world.nationalSquad(nationID: nation.id)
            XCTAssertEqual(squad.count, 23, nation.name)
            XCTAssertTrue(squad.allSatisfy { $0.nation == nation.id })
            XCTAssertGreaterThanOrEqual(squad.filter { $0.position == .gk }.count, 2, nation.name)
            let team = world.nationalTeam(nationID: nation.id)
            XCTAssertEqual(team.starters.count, 11)
            XCTAssertEqual(team.starters.first?.position, .gk)
            XCTAssertEqual(Set(team.starters.map(\.number) + team.bench.map(\.number)).count, 18)
        }
    }

    func testLineupSkipsInjuredAndSuspendedPlayers() {
        var world = WorldTests.world
        let club = world.clubs[5]
        let keeper = club.lineup[0], striker = club.lineup[10]
        world.updatePlayer(keeper) { $0.injuryDays = 12 }
        world.updatePlayer(striker) { $0.suspendedMatches = 1 }
        let team = world.matchTeam(for: club.id)
        XCTAssertEqual(team.starters.count, 11)
        XCTAssertFalse(team.starters.contains { $0.id == keeper || $0.id == striker })
        XCTAssertEqual(team.starters[0].position, .gk)
        XCTAssertEqual(Array(team.starters[1...9].map(\.id)), Array(club.lineup[1...9]))
        world.autoSelectLineup(clubID: club.id)
        let updated = world.club(club.id)!
        XCTAssertFalse(updated.lineup.contains(keeper))
        XCTAssertFalse(updated.lineup.contains(striker))
        XCTAssertFalse(updated.bench.contains(keeper))
        XCTAssertEqual(updated.lineup.count, 11)
    }

    func testTransferAndReleaseKeepTheRostersRight() {
        var world = WorldTests.world
        let seller = world.clubs[0], buyer = world.clubs[30]
        let id = seller.lineup[9]
        let before = buyer.balance
        world.transfer(playerID: id, to: buyer.id, fee: 100_000, wage: 2_000, years: 3)
        XCTAssertEqual(world.player(id)?.clubID, buyer.id)
        XCTAssertEqual(world.player(id)?.contractEndYear, world.seasonYear + 3)
        XCTAssertTrue(world.playerIDs(of: buyer.id).contains(id))
        XCTAssertFalse(world.playerIDs(of: seller.id).contains(id))
        XCTAssertFalse(world.club(seller.id)!.lineup.contains(id))
        XCTAssertEqual(world.club(buyer.id)!.balance, before - 100_000)
        XCTAssertEqual(world.club(seller.id)!.balance, seller.balance + 100_000)
        XCTAssertEqual(Set(world.players(of: buyer.id).map(\.number)).count, 26)
        world.release(playerID: id)
        XCTAssertEqual(world.player(id)?.clubID, -1)
        XCTAssertEqual(world.freeAgents.map(\.id), [id])
        XCTAssertEqual(world.playerIDs(of: buyer.id).count, 25)
    }

    func testGenerationIsFast() {
        let start = Date()
        _ = World.generate(seed: 7)
        XCTAssertLessThan(Date().timeIntervalSince(start), 1.0)
    }

    func testPrintSample() {
        let world = WorldTests.world
        for club in world.clubs where club.id % 6 == 0 {
            let squad = world.players(of: club.id)
            let avg = Double(club.lineup.compactMap { world.player($0)?.overall }.reduce(0, +)) / 11
            print("\(club.shortName) \(club.name) | \(club.nickname) | \(club.stadium.name) \(club.stadium.capacity) | rep \(club.reputation) \(club.tactic.formation.label) \(club.style) XI \(String(format: "%.1f", avg)) best \(squad.map(\.overall).max()!) wages \(squad.reduce(0) { $0 + $1.weeklyWage })/\(club.wageBudget) bal \(club.balance)")
        }
        for p in world.players(of: 0) {
            print("  \(p.number) \(p.fullName) \(world.nation(p.nation)!.code) \(p.age) \(p.position) \(p.overall)/\(p.potential) \(p.foot) \(p.role) wage \(p.weeklyWage) value \(world.marketValue(of: p))")
        }
        for nation in world.nations {
            let squad = world.nationalSquad(nationID: nation.id)
            print("\(nation.name): \(world.players.filter { $0.nation == nation.id }.count) players, squad avg \(squad.reduce(0) { $0 + $1.overall } / 23)")
        }
    }
}
