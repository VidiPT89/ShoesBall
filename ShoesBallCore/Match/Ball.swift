import Foundation

struct Ball: Codable, Hashable {
    var pos = Vec3(0, 0, Pitch.ballRadius)
    var vel = Vec3.zero
    /// Side spin, -1...1. Positive curls the ball to the left of its direction of travel.
    var spin = 0.0

    var isAirborne: Bool { pos.z > Pitch.ballRadius + 0.02 || abs(vel.z) > 0.3 }
    var speed: Double { vel.length }
    var groundSpeed: Double { vel.xy.length }
}

enum BallContact: Codable, Hashable {
    case bounce(speed: Double)
    case post(speed: Double)
    case net
}

enum BallPhysics {
    static let gravity = 9.81
    static let airDrag = 0.012
    /// Lateral acceleration per unit of spin and per m/s of speed. At full spin a 30 m shot
    /// struck at 25 m/s drifts about 4 m sideways.
    static let magnus = 0.19
    static let postRestitution = 0.7

    /// Advances the ball by `dt`. Returns the contacts that happened, for sound and commentary.
    static func step(_ ball: inout Ball, dt: Double, weather: Weather, contacts: inout [BallContact]) {
        let speed = ball.vel.length
        // Sub-steps near the goals so a hard shot cannot skip through a post.
        var steps = 1
        if abs(ball.pos.x) > Pitch.halfLength - 4, speed > 4 {
            steps = clamp(Int((speed * dt / 0.07).rounded(.up)), 1, 10)
        }
        let h = dt / Double(steps)
        for _ in 0..<steps {
            integrate(&ball, dt: h, weather: weather, contacts: &contacts)
        }
    }

    private static func integrate(_ ball: inout Ball, dt: Double, weather: Weather, contacts: inout [BallContact]) {
        let r = Pitch.ballRadius
        let wasInGoalMouth = isInsideGoal(ball.pos)
        let previous = ball.pos

        if ball.pos.z > r + 1e-4 || ball.vel.z > 0 {
            // Flight: gravity, drag proportional to v², and the sideways push of the spin.
            let v = ball.vel
            let speed = v.length
            var acc = Vec3(0, 0, -gravity)
            acc += v * (-airDrag * speed)
            let h = v.xy
            if abs(ball.spin) > 1e-3, h.lengthSquared > 1 {
                let side = h.perpendicular.normalized * (ball.spin * magnus * h.length)
                acc += Vec3(side, 0)
            }
            ball.vel += acc * dt
            ball.pos += ball.vel * dt
            ball.spin *= (1 - 0.25 * dt)

            if ball.pos.z <= r {
                ball.pos.z = r
                if ball.vel.z < 0 {
                    let impact = -ball.vel.z
                    if impact > 1.1 {
                        ball.vel.z = impact * weather.restitution
                        let keep = 1 - weather.bounceDrag
                        ball.vel.x *= keep
                        ball.vel.y *= keep
                        ball.spin *= 0.6
                        contacts.append(.bounce(speed: impact))
                    } else {
                        ball.vel.z = 0
                    }
                }
            }
        } else {
            // Rolling: constant deceleration from the grass plus a little drag.
            ball.pos.z = r
            ball.vel.z = 0
            var h = ball.vel.xy
            let speed = h.length
            if speed > 1e-4 {
                let drop = (weather.rollingDeceleration + airDrag * speed * speed) * dt
                let next = max(0, speed - drop)
                // A rolling ball with spin still bends a touch.
                if abs(ball.spin) > 1e-3, speed > 3 {
                    h += h.perpendicular.normalized * (ball.spin * magnus * 0.35 * speed * dt)
                }
                h = h.normalized * next
                ball.vel.x = h.x
                ball.vel.y = h.y
                ball.pos.x += h.x * dt
                ball.pos.y += h.y * dt
                ball.spin *= (1 - 1.2 * dt)
            } else {
                ball.vel = .zero
                ball.spin = 0
            }
        }

        collideWithGoalFrame(&ball, contacts: &contacts)
        containInNet(&ball, previous: previous, wasInside: wasInGoalMouth, contacts: &contacts)
    }

    /// True when the ball is wholly over the goal line between the posts and under the bar.
    static func isInsideGoal(_ p: Vec3) -> Bool {
        abs(p.x) > Pitch.halfLength + Pitch.ballRadius
            && abs(p.x) < Pitch.halfLength + Pitch.goalDepth + 0.6
            && abs(p.y) < Pitch.goalHalfWidth
            && p.z < Pitch.goalHeight
    }

    private static func collideWithGoalFrame(_ ball: inout Ball, contacts: inout [BallContact]) {
        guard abs(ball.pos.x) > Pitch.halfLength - 1.5, abs(ball.pos.x) < Pitch.halfLength + 1.5 else { return }
        let reach = Pitch.ballRadius + Pitch.postRadius
        let gx = ball.pos.x > 0 ? Pitch.halfLength : -Pitch.halfLength

        // Posts: vertical cylinders.
        if ball.pos.z <= Pitch.goalHeight + Pitch.postRadius {
            for sy in [-1.0, 1.0] {
                let post = Vec2(gx, Pitch.goalHalfWidth * sy)
                let d = ball.pos.xy - post
                let dist = d.length
                if dist < reach, dist > 1e-6 {
                    let n = d / dist
                    let vn = ball.vel.xy.dot(n)
                    if vn < 0 {
                        let impact = -vn
                        let reflected = ball.vel.xy - n * ((1 + postRestitution) * vn)
                        ball.vel.x = reflected.x
                        ball.vel.y = reflected.y
                        ball.pos.xy = post + n * reach
                        ball.spin *= 0.3
                        contacts.append(.post(speed: impact))
                    }
                }
            }
        }
        // Crossbar: a horizontal cylinder along y at the top of the posts.
        if abs(ball.pos.y) <= Pitch.goalHalfWidth + Pitch.postRadius {
            let dx = ball.pos.x - gx
            let dz = ball.pos.z - Pitch.goalHeight
            let dist = (dx * dx + dz * dz).squareRoot()
            if dist < reach, dist > 1e-6 {
                let nx = dx / dist, nz = dz / dist
                let vn = ball.vel.x * nx + ball.vel.z * nz
                if vn < 0 {
                    ball.vel.x -= (1 + postRestitution) * vn * nx
                    ball.vel.z -= (1 + postRestitution) * vn * nz
                    ball.pos.x = gx + nx * reach
                    ball.pos.z = Pitch.goalHeight + nz * reach
                    ball.spin *= 0.3
                    contacts.append(.post(speed: -vn))
                }
            }
        }
    }

    /// The net swallows a ball that went in and keeps out one that arrives from behind or from the side.
    private static func containInNet(_ ball: inout Ball, previous: Vec3, wasInside: Bool, contacts: inout [BallContact]) {
        let inside = isInsideGoal(ball.pos)
        if inside {
            let side: Double = ball.pos.x > 0 ? 1 : -1
            let back = Pitch.halfLength + Pitch.goalDepth
            var touched = false
            if abs(ball.pos.x) > back - Pitch.ballRadius {
                ball.pos.x = side * (back - Pitch.ballRadius)
                ball.vel.x *= -0.08
                touched = true
            }
            if abs(ball.pos.y) > Pitch.goalHalfWidth - Pitch.ballRadius {
                ball.pos.y = (ball.pos.y > 0 ? 1 : -1) * (Pitch.goalHalfWidth - Pitch.ballRadius)
                ball.vel.y *= -0.08
                touched = true
            }
            if ball.pos.z > Pitch.goalHeight - Pitch.ballRadius {
                ball.pos.z = Pitch.goalHeight - Pitch.ballRadius
                ball.vel.z = min(ball.vel.z, 0) * 0.1
                touched = true
            }
            if touched {
                if ball.vel.length > 2.5 { contacts.append(.net) }
                ball.vel = ball.vel * 0.3
                ball.spin = 0
            }
        } else if !wasInside {
            // Coming from outside into the side or the roof of the net: stop it there.
            let beyondLine = abs(ball.pos.x) > Pitch.halfLength + Pitch.ballRadius
            let prevBeyond = abs(previous.x) > Pitch.halfLength + Pitch.ballRadius
            if beyondLine, prevBeyond, abs(ball.pos.x) < Pitch.halfLength + Pitch.goalDepth {
                let crossedSide = (abs(previous.y) >= Pitch.goalHalfWidth) != (abs(ball.pos.y) >= Pitch.goalHalfWidth)
                if crossedSide, ball.pos.z < Pitch.goalHeight {
                    ball.pos.y = previous.y
                    ball.vel.y *= -0.1
                    ball.vel = ball.vel * 0.4
                }
            }
        }
    }

    // MARK: - Prediction

    /// Where the ball will be after `time` seconds if nobody touches it. Used by the AI and the aiming aids.
    static func predict(_ ball: Ball, time: Double, weather: Weather, step: Double = 0.05) -> Ball {
        var copy = ball
        var contacts: [BallContact] = []
        var t = 0.0
        while t < time {
            let h = min(step, time - t)
            self.step(&copy, dt: h, weather: weather, contacts: &contacts)
            t += h
            if copy.vel.length < 0.05, !copy.isAirborne { break }
        }
        return copy
    }

    /// Samples of the free path of the ball every `interval` seconds.
    static func path(_ ball: Ball, duration: Double, interval: Double, weather: Weather) -> [Ball] {
        var copy = ball
        var contacts: [BallContact] = []
        var samples: [Ball] = [copy]
        let count = Int((duration / interval).rounded())
        samples.reserveCapacity(count + 1)
        for _ in 0..<count {
            step(&copy, dt: interval * 0.5, weather: weather, contacts: &contacts)
            step(&copy, dt: interval * 0.5, weather: weather, contacts: &contacts)
            samples.append(copy)
        }
        return samples
    }

    /// Initial speed a ground pass needs to cover `distance` and still arrive at `arrivalSpeed`.
    static func groundSpeed(forDistance distance: Double, arrivalSpeed: Double, weather: Weather) -> Double {
        (arrivalSpeed * arrivalSpeed + 2 * weather.rollingDeceleration * distance * 1.12).squareRoot()
    }

    /// Launch velocity that lands a lofted ball `distance` metres away when struck at `elevation` radians.
    /// Solved numerically against the same drag the flight uses.
    static func loftSpeed(forDistance distance: Double, elevation: Double, weather: Weather) -> Double {
        var lo = 4.0, hi = 42.0
        for _ in 0..<14 {
            let mid = (lo + hi) / 2
            if carry(speed: mid, elevation: elevation) < distance { lo = mid } else { hi = mid }
        }
        return (lo + hi) / 2
    }

    /// Horizontal distance a ball covers before first touching the ground.
    static func carry(speed: Double, elevation: Double) -> Double {
        var x = 0.0, z = Pitch.ballRadius
        var vx = cos(elevation) * speed, vz = sin(elevation) * speed
        let dt = 0.02
        var guardSteps = 0
        while guardSteps < 600 {
            let v = (vx * vx + vz * vz).squareRoot()
            vx += -airDrag * v * vx * dt
            vz += (-gravity - airDrag * v * vz) * dt
            x += vx * dt
            z += vz * dt
            if z <= Pitch.ballRadius, vz < 0 { break }
            guardSteps += 1
        }
        return x
    }
}
