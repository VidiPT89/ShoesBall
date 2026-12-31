import XCTest
@testable import ShoesBallCore

final class PhysicsTests: XCTestCase {
    private func run(_ ball: inout Ball, seconds: Double, weather: Weather = .clear) -> [BallContact] {
        var contacts: [BallContact] = []
        for _ in 0..<Int(seconds * 60) {
            BallPhysics.step(&ball, dt: 1.0 / 60, weather: weather, contacts: &contacts)
        }
        return contacts
    }

    func testDroppedBallBouncesLowerEachTimeAndComesToRest() {
        var ball = Ball(pos: Vec3(0, 0, 3), vel: .zero)
        var peaks: [Double] = []
        var rising = false
        var last = ball.pos.z
        for _ in 0..<(60 * 12) {
            var contacts: [BallContact] = []
            BallPhysics.step(&ball, dt: 1.0 / 60, weather: .clear, contacts: &contacts)
            if ball.pos.z > last { rising = true } else if rising {
                peaks.append(last)
                rising = false
            }
            last = ball.pos.z
        }
        XCTAssertGreaterThanOrEqual(peaks.count, 3)
        for (a, b) in zip(peaks, peaks.dropFirst()) { XCTAssertLessThan(b, a) }
        XCTAssertLessThan(peaks[0], 3)
        XCTAssertEqual(ball.pos.z, Pitch.ballRadius, accuracy: 0.02)
        XCTAssertLessThan(ball.speed, 0.05)
    }

    func testRollingBallStopsAndWetGrassIsQuicker() {
        func distance(_ weather: Weather) -> Double {
            var ball = Ball(pos: Vec3(-30, 0, Pitch.ballRadius), vel: Vec3(12, 0, 0))
            _ = run(&ball, seconds: 20, weather: weather)
            XCTAssertLessThan(ball.speed, 0.01)
            return ball.pos.x + 30
        }
        let dry = distance(.clear), wet = distance(.rain), snow = distance(.snow)
        XCTAssertGreaterThan(wet, dry)
        XCTAssertLessThan(snow, dry)
        XCTAssertGreaterThan(dry, 25)
        XCTAssertLessThan(dry, 60)
    }

    func testSpinCurlsTheBall() {
        var straight = Ball(pos: Vec3(-20, 0, 0.5), vel: Vec3(22, 0, 6))
        var curled = straight
        curled.spin = 1
        _ = run(&straight, seconds: 1)
        _ = run(&curled, seconds: 1)
        XCTAssertEqual(straight.pos.y, 0, accuracy: 0.01)
        // Positive spin bends to the left of the direction of travel.
        XCTAssertGreaterThan(curled.pos.y, 1)
    }

    func testBallThroughTheMiddleOfTheGoalIsAGoalAndStaysInTheNet() {
        var ball = Ball(pos: Vec3(45, 0, 0.5), vel: Vec3(25, 0, 2))
        let contacts = run(&ball, seconds: 1.5)
        XCTAssertTrue(BallPhysics.isInsideGoal(ball.pos))
        XCTAssertTrue(contacts.contains(.net))
        XCTAssertLessThan(ball.pos.x, Pitch.halfLength + Pitch.goalDepth + 0.3)
    }

    func testBallAgainstThePostComesBack() {
        var ball = Ball(pos: Vec3(48, Pitch.goalHalfWidth, 0.6), vel: Vec3(20, 0, 0))
        var hitPost = false
        for _ in 0..<60 {
            var contacts: [BallContact] = []
            BallPhysics.step(&ball, dt: 1.0 / 60, weather: .clear, contacts: &contacts)
            if contacts.contains(where: { if case .post = $0 { return true } else { return false } }) { hitPost = true }
        }
        XCTAssertTrue(hitPost)
        XCTAssertFalse(BallPhysics.isInsideGoal(ball.pos))
        XCTAssertLessThan(ball.pos.x, Pitch.halfLength)
    }

    func testBallOverTheBarIsNotAGoal() {
        var ball = Ball(pos: Vec3(50, 0, 3.2), vel: Vec3(20, 0, 1))
        for _ in 0..<30 {
            var contacts: [BallContact] = []
            BallPhysics.step(&ball, dt: 1.0 / 60, weather: .clear, contacts: &contacts)
            XCTAssertFalse(BallPhysics.isInsideGoal(ball.pos))
        }
    }

    func testPredictionMatchesSimulation() {
        let start = Ball(pos: Vec3(0, 0, 0.3), vel: Vec3(14, 5, 7), spin: 0.4)
        var simulated = start
        _ = run(&simulated, seconds: 1.5)
        let predicted = BallPhysics.predict(start, time: 1.5, weather: .clear, step: 1.0 / 60)
        XCTAssertEqual(predicted.pos.x, simulated.pos.x, accuracy: 0.2)
        XCTAssertEqual(predicted.pos.y, simulated.pos.y, accuracy: 0.2)
    }
}
