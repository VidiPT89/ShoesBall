import XCTest
@testable import ShoesBallCore

final class ManagerHandoverTests: XCTestCase {
    func testRetiredFootballerTakesOverHisLastClubInTheSameWorld() throws {
        var career = CareerFixtures.career()
        // A few weeks of football first, so that the season handed over is one already under way.
        for _ in 0..<4 {
            guard case .match = career.advanceToNextMatch(), let result = career.simulatePendingFixture() else { break }
            career.recordPendingResult(result)
        }
        let footballer = try XCTUnwrap(career.player)
        career.retire()
        let handover = try XCTUnwrap(career.becomeManagerPayload())

        var manager = try XCTUnwrap(ManagerCareer.start(from: handover, seed: 99))
        XCTAssertEqual(manager.clubID, footballer.clubID)
        XCTAssertEqual(manager.managerName, footballer.fullName)
        XCTAssertEqual(manager.status, .employed)
        XCTAssertEqual(manager.season, career.season, "the season goes on from where the footballer left it")
        XCTAssertEqual(manager.world.seasonYear, career.world.seasonYear)
        XCTAssertNil(manager.world.player(footballer.id), "the footballer is no longer in the squad")
        XCTAssertEqual(manager.world.players.count, career.world.players.count - 1)
        XCTAssertEqual(manager.world.club(manager.clubID)?.lineup.count, 11)
        XCTAssertFalse(manager.board.objectives.isEmpty)
        XCTAssertEqual(manager.scouting.scouts.count, 1)

        // The career is a working one: it reaches its next fixture, plays it and survives a save.
        XCTAssertEqual(manager.advanceToNextMatch().stop, .matchDay)
        XCTAssertNotNil(CareerDriver.playPending(&manager))
        let data = try CareerDriver.encoded(manager)
        let loaded = try JSONDecoder().decode(ManagerCareer.self, from: data)
        XCTAssertEqual(try CareerDriver.encoded(loaded), data)

        // A club that is not in the world cannot be taken over.
        var broken = handover
        broken.clubID = -5
        XCTAssertNil(ManagerCareer.start(from: broken))
    }
}
