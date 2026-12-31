import XCTest
@testable import ShoesBallCore

final class SmokeTests: XCTestCase {
    func testCatalogHasThirtySixBoots() {
        XCTAssertEqual(BootCatalog.all.count, 36)
    }

    func testProbeMatches() {
        var totals = TeamMatchStats()
        var goals = 0
        let n = 16
        for seed in 1...n {
            var engine = MatchEngine(setup: TestSquads.match(seed: UInt64(seed)))
            let start = Date()
            engine.runToEnd()
            let r = engine.result()
            goals += r.homeGoals + r.awayGoals
            for s in [r.homeStats, r.awayStats] {
                totals.shots += s.shots; totals.shotsOnTarget += s.shotsOnTarget; totals.passes += s.passes
                totals.passesCompleted += s.passesCompleted; totals.fouls += s.fouls; totals.corners += s.corners
                totals.offsides += s.offsides; totals.yellowCards += s.yellowCards; totals.redCards += s.redCards
                totals.saves += s.saves; totals.tackles += s.tackles; totals.xg += s.xg
            }
            if seed <= 4 { print("seed \(seed): \(r.homeGoals)-\(r.awayGoals) shots \(r.homeStats.shots)/\(r.awayStats.shots) poss \(Int(r.possession(of: 0) * 100))% ticks \(engine.state.tick) in \(String(format: "%.1f", Date().timeIntervalSince(start)))s") }
        }
        let m = Double(n)
        print(String(format: "AVG per match: goals %.2f shots %.1f onT %.1f xg %.2f passes %.0f (%.0f%%) fouls %.1f corners %.1f offs %.1f yel %.1f red %.2f saves %.1f tackles %.0f",
                     Double(goals) / m, Double(totals.shots) / m, Double(totals.shotsOnTarget) / m, totals.xg / m,
                     Double(totals.passes) / m, 100 * Double(totals.passesCompleted) / Double(max(totals.passes, 1)),
                     Double(totals.fouls) / m, Double(totals.corners) / m, Double(totals.offsides) / m,
                     Double(totals.yellowCards) / m, Double(totals.redCards) / m, Double(totals.saves) / m, Double(totals.tackles) / m))
    }
}
