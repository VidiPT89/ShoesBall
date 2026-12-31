import Foundation

struct Vec2: Codable, Hashable {
    var x: Double
    var y: Double

    static let zero = Vec2(x: 0, y: 0)

    init(x: Double, y: Double) {
        self.x = x
        self.y = y
    }

    init(_ x: Double, _ y: Double) {
        self.x = x
        self.y = y
    }

    init(angle: Double, length: Double = 1) {
        self.x = cos(angle) * length
        self.y = sin(angle) * length
    }

    var length: Double { (x * x + y * y).squareRoot() }
    var lengthSquared: Double { x * x + y * y }
    var angle: Double { atan2(y, x) }
    var perpendicular: Vec2 { Vec2(-y, x) }

    var normalized: Vec2 {
        let l = length
        return l > 1e-9 ? Vec2(x / l, y / l) : .zero
    }

    func dot(_ o: Vec2) -> Double { x * o.x + y * o.y }
    func cross(_ o: Vec2) -> Double { x * o.y - y * o.x }
    func distance(to o: Vec2) -> Double { (self - o).length }

    func clamped(maxLength: Double) -> Vec2 {
        let l = length
        return l > maxLength && l > 1e-9 ? self * (maxLength / l) : self
    }

    func rotated(by a: Double) -> Vec2 {
        let c = cos(a), s = sin(a)
        return Vec2(x * c - y * s, x * s + y * c)
    }

    func lerp(to o: Vec2, _ t: Double) -> Vec2 {
        Vec2(x + (o.x - x) * t, y + (o.y - y) * t)
    }

    static func + (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x + b.x, a.y + b.y) }
    static func - (a: Vec2, b: Vec2) -> Vec2 { Vec2(a.x - b.x, a.y - b.y) }
    static func * (a: Vec2, s: Double) -> Vec2 { Vec2(a.x * s, a.y * s) }
    static func / (a: Vec2, s: Double) -> Vec2 { Vec2(a.x / s, a.y / s) }
    static prefix func - (a: Vec2) -> Vec2 { Vec2(-a.x, -a.y) }
    static func += (a: inout Vec2, b: Vec2) { a = a + b }
    static func -= (a: inout Vec2, b: Vec2) { a = a - b }
    static func *= (a: inout Vec2, s: Double) { a = a * s }
}

struct Vec3: Codable, Hashable {
    var x: Double
    var y: Double
    var z: Double

    static let zero = Vec3(x: 0, y: 0, z: 0)

    init(x: Double, y: Double, z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    init(_ x: Double, _ y: Double, _ z: Double) {
        self.x = x
        self.y = y
        self.z = z
    }

    init(_ v: Vec2, _ z: Double = 0) {
        self.x = v.x
        self.y = v.y
        self.z = z
    }

    var xy: Vec2 {
        get { Vec2(x, y) }
        set { x = newValue.x; y = newValue.y }
    }

    var length: Double { (x * x + y * y + z * z).squareRoot() }

    static func + (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: Vec3, b: Vec3) -> Vec3 { Vec3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: Vec3, s: Double) -> Vec3 { Vec3(a.x * s, a.y * s, a.z * s) }
    static func += (a: inout Vec3, b: Vec3) { a = a + b }
}

@inline(__always) func clamp<T: Comparable>(_ v: T, _ lo: T, _ hi: T) -> T { min(max(v, lo), hi) }
@inline(__always) func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

/// Maps `v` from [a, b] to [0, 1], clamped.
@inline(__always) func unlerp(_ a: Double, _ b: Double, _ v: Double) -> Double {
    a == b ? 0 : clamp((v - a) / (b - a), 0, 1)
}

/// Shortest signed difference between two angles, in (-pi, pi].
func angleDelta(_ from: Double, _ to: Double) -> Double {
    var d = (to - from).truncatingRemainder(dividingBy: 2 * .pi)
    if d > .pi { d -= 2 * .pi }
    if d <= -.pi { d += 2 * .pi }
    return d
}

/// Distance from point `p` to the segment `a`-`b`, and the position along it (0...1).
func distanceToSegment(_ p: Vec2, _ a: Vec2, _ b: Vec2) -> (distance: Double, t: Double) {
    let ab = b - a
    let l2 = ab.lengthSquared
    guard l2 > 1e-12 else { return (p.distance(to: a), 0) }
    let t = clamp((p - a).dot(ab) / l2, 0, 1)
    return (p.distance(to: a + ab * t), t)
}

/// Deterministic generator (SplitMix64). The same seed always gives the same sequence,
/// which is what makes matches and worlds reproducible on every device.
struct SeededRandom: Codable, Hashable {
    private(set) var state: UInt64

    init(seed: UInt64) {
        state = seed &+ 0x9E37_79B9_7F4A_7C15
    }

    mutating func nextUInt64() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// Uniform in [0, 1).
    mutating func unit() -> Double {
        Double(nextUInt64() >> 11) * (1.0 / 9_007_199_254_740_992.0)
    }

    mutating func double(_ lo: Double, _ hi: Double) -> Double {
        lo + (hi - lo) * unit()
    }

    /// Uniform integer in the closed range.
    mutating func int(_ range: ClosedRange<Int>) -> Int {
        let span = UInt64(range.upperBound - range.lowerBound + 1)
        return range.lowerBound + Int(nextUInt64() % span)
    }

    mutating func chance(_ p: Double) -> Bool { unit() < p }

    /// Standard normal value (Box-Muller).
    mutating func gaussian() -> Double {
        let u1 = max(unit(), 1e-12)
        let u2 = unit()
        return (-2 * log(u1)).squareRoot() * cos(2 * .pi * u2)
    }

    mutating func gaussian(mean: Double, deviation: Double) -> Double {
        mean + gaussian() * deviation
    }

    mutating func pick<T>(_ items: [T]) -> T {
        items[int(0...(items.count - 1))]
    }

    mutating func weightedIndex(_ weights: [Double]) -> Int {
        let total = weights.reduce(0, +)
        guard total > 0 else { return 0 }
        var r = unit() * total
        for (i, w) in weights.enumerated() {
            r -= w
            if r < 0 { return i }
        }
        return weights.count - 1
    }

    mutating func shuffle<T>(_ items: inout [T]) {
        guard items.count > 1 else { return }
        for i in stride(from: items.count - 1, to: 0, by: -1) {
            let j = int(0...i)
            if i != j { items.swapAt(i, j) }
        }
    }

    /// Poisson-distributed count (Knuth), fine for the small means used here.
    mutating func poisson(_ mean: Double) -> Int {
        let limit = exp(-max(mean, 0))
        var k = 0
        var p = 1.0
        repeat {
            k += 1
            p *= unit()
        } while p > limit
        return k - 1
    }

    /// Independent generator derived from this one and a label, so that adding a consumer
    /// somewhere does not shift every other sequence.
    func fork(_ label: UInt64) -> SeededRandom {
        var copy = SeededRandom(seed: state ^ (label &* 0xD6E8_FEB8_6659_FD93))
        _ = copy.nextUInt64()
        return copy
    }
}

/// Stable hash for strings (FNV-1a), used to turn dates and names into seeds.
func stableHash(_ text: String) -> UInt64 {
    var h: UInt64 = 0xCBF2_9CE4_8422_2325
    for b in text.utf8 {
        h ^= UInt64(b)
        h = h &* 0x0000_0100_0000_01B3
    }
    return h
}
