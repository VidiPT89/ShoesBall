import XCTest
@testable import ShoesBallCore

enum CareerDriver {
    /// The most and the least reputed clubs of the first world.
    static let world = World.generate()
    static var biggestClub: Int { world.clubs.max { ($0.reputation, -$0.id) < ($1.reputation, -$1.id) }!.id }
    static var smallestClub: Int { world.clubs.min { ($0.reputation, $0.id) < ($1.reputation, $1.id) }!.id }
    static var middleClub: Int { world.clubs(inLeague: 1, division: 0).sorted { $0.reputation > $1.reputation }[6].id }

    /// Plays the user's match the quick way and records it.
    @discardableResult
    static func playPending(_ career: inout ManagerCareer) -> MatchResult? {
        guard let result = career.simulatePendingFixture() else { return nil }
        let accepted = career.recordPendingResult(result)
        XCTAssertTrue(accepted, "the simulated result was refused")
        return result
    }

    /// Advances until the season's day reaches `day`, playing the user's matches on the way.
    static func advance(_ career: inout ManagerCareer, toDay day: Int) {
        var guardCount = 0
        while career.season.day < day && career.status == .employed && guardCount < 1_000 {
            guardCount += 1
            if career.pendingFixture != nil {
                playPending(&career)
            } else {
                career.advanceDay()
            }
        }
    }

    /// Runs the season under way to its end and into the next one. A sacked manager takes the first job offered.
    @discardableResult
    static func playSeason(_ career: inout ManagerCareer, each: (inout ManagerCareer) -> Void = { _ in }) -> SeasonSummary? {
        for _ in 0..<2_000 {
            let step = career.advanceToNextMatch()
            each(&career)
            switch step.stop {
            case .matchDay:
                playPending(&career)
                each(&career)
            case .seasonEnded:
                return step.summary
            case .sacked:
                guard let offer = career.jobOffers.first, career.acceptOffer(offer.id) else {
                    XCTFail("a sacked manager had no job to take")
                    return nil
                }
                if let summary = step.summary { return summary }
            case .dayAdvanced:
                continue
            }
        }
        XCTFail("the season never ended")
        return nil
    }

    /// The same result with the user's club beaten by three goals.
    static func heavyDefeat(_ result: MatchResult, userIsHome: Bool) -> MatchResult {
        var lost = result
        lost.homeGoals = userIsHome ? 0 : 3
        lost.awayGoals = userIsHome ? 3 : 0
        lost.homeShootout = nil
        lost.awayShootout = nil
        return lost
    }

    static func encoded(_ career: ManagerCareer) throws -> Data {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        return try encoder.encode(career)
    }
}
