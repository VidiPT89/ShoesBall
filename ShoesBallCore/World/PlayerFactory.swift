import Foundation

extension Position {
    var ordinal: Int {
        switch self {
        case .gk: return 0
        case .cb: return 1
        case .lb: return 2
        case .rb: return 3
        case .dm: return 4
        case .cm: return 5
        case .am: return 6
        case .lm: return 7
        case .rm: return 8
        case .lw: return 9
        case .rw: return 10
        case .st: return 11
        }
    }

    /// `familiarity(with:)` for every pair, worked out once: squad selection asks for it thousands of times a day.
    static let familiarityTable: [[Double]] = Position.allCases.map { from in
        Position.allCases.map { from.familiarity(with: $0) }
    }
}

extension Player {
    /// Same value as `overall(at:)`, without rebuilding the familiarity tables.
    func rating(at slot: Position) -> Int {
        if slot == position { return attributes.overall(for: slot) }
        let raw = Double(attributes.overall(for: slot))
        return clamp(Int((raw * Position.familiarityTable[position.ordinal][slot.ordinal]).rounded()), 1, 99)
    }
}

/// Builds footballers: used for the first world and for every youth intake after it.
enum PlayerFactory {
    static func attributes(position: Position, overall target: Int, age: Int, rng: inout SeededRandom) -> Attributes {
        let target = clamp(target, 25, 97)
        var a = Attributes()
        let weighted = Set(Attributes.weights(for: position).map { $0.0 })
        let level = Double(target)
        for key in Attributes.Key.outfield {
            var value: Double
            if weighted.contains(key) {
                value = level + rng.gaussian() * 4.5
            } else if position == .gk {
                value = Attributes.Key.physical.contains(key) ? level - 16 + rng.gaussian() * 5 : level * 0.45 + rng.gaussian() * 5
            } else {
                value = level - 13 + rng.gaussian() * 6
            }
            if Attributes.Key.physical.contains(key) {
                if age <= 19 && (key == .strength || key == .stamina) { value -= 4 }
                if age >= 32 && (key == .pace || key == .acceleration) { value -= Double(age - 31) * 1.6 }
            }
            a[key] = clamp(Int(value.rounded()), 12, 99)
        }
        for key in Attributes.Key.goalkeeping {
            let value = position == .gk ? level + rng.gaussian() * 4.5 : 6 + rng.unit() * 12
            a[key] = clamp(Int(value.rounded()), 3, 99)
        }
        settle(&a, position: position, target: target)
        return a
    }

    /// Nudges the attributes that count for the position until the rating is exactly the one asked for.
    static func settle(_ a: inout Attributes, position: Position, target: Int) {
        let keys = Attributes.weights(for: position).map { $0.0 }
        var guardCount = 0
        while guardCount < 60 {
            let diff = target - a.overall(for: position)
            if diff == 0 { return }
            if abs(diff) > 1 {
                for key in keys { a[key] = a[key] + diff }
            } else {
                // One point at a time on a rotating attribute settles the rounding.
                let key = keys[guardCount % keys.count]
                a[key] = a[key] + diff
            }
            guardCount += 1
        }
    }

    static func potential(overall: Int, age: Int, rng: inout SeededRandom) -> Int {
        let room: Int
        switch age {
        case ..<20: room = 8 + Int(rng.unit() * rng.unit() * 20)
        case 20...22: room = 4 + Int(rng.unit() * rng.unit() * 14)
        case 23...25: room = 1 + Int(rng.unit() * 6)
        case 26...28: room = Int(rng.unit() * 3)
        default: room = 0
        }
        return clamp(overall + room, overall, 97)
    }

    static func foot(for position: Position, rng: inout SeededRandom) -> Foot {
        let leftChance: Double
        switch position {
        case .lb, .lm: leftChance = 0.68
        case .lw: leftChance = 0.5
        case .rb, .rm: leftChance = 0.04
        case .rw: leftChance = 0.2
        default: leftChance = 0.17
        }
        let roll = rng.unit()
        if roll < 0.06 { return .both }
        return roll < 0.06 + leftChance * 0.94 ? .left : .right
    }

    static func appearance(position: Position, attributes: Attributes, nation: Nation, rng: inout SeededRandom) -> Appearance {
        var look = Appearance()
        // Every nation has all tones; the flavour only tilts the odds.
        let tilt: [Double]
        switch nation.flavour {
        case .nordic, .slavic, .germanic: tilt = [5, 4, 2, 1, 1, 1]
        case .anglo, .gallic: tilt = [4, 3, 2, 2, 2, 2]
        case .lusitan, .iberic, .italic: tilt = [2, 4, 4, 2, 2, 1]
        }
        look.skinTone = rng.weightedIndex(tilt)
        look.hairStyle = rng.int(0...5)
        look.hairColour = rng.int(0...5)
        let baseHeight: Double
        switch position {
        case .gk: baseHeight = 189
        case .cb: baseHeight = 186
        case .st, .dm: baseHeight = 182
        default: baseHeight = 177
        }
        look.heightCm = clamp(Int((baseHeight + rng.gaussian() * 5).rounded()), 162, 203)
        look.build = attributes.strength >= 72 ? 2 : (attributes.strength <= 52 ? 0 : 1)
        if rng.chance(0.2) { look.build = rng.int(0...2) }
        return look
    }

    static func personality(rng: inout SeededRandom) -> Personality {
        func axis(_ rng: inout SeededRandom) -> Int { clamp(Int((10.5 + rng.gaussian() * 4).rounded()), 1, 20) }
        return Personality(ambition: axis(&rng), loyalty: axis(&rng), temperament: axis(&rng))
    }

    static func make(id: Int, name: (first: String, last: String), nation: Nation, age: Int, position: Position,
                     overall: Int, clubID: Int, reputation: Int, seasonYear: Int, role: SquadRole,
                     rng: inout SeededRandom) -> Player {
        var p = Player(id: id, firstName: name.first, lastName: name.last, nation: nation.id, age: age, position: position)
        p.attributes = attributes(position: position, overall: overall, age: age, rng: &rng)
        p.potential = potential(overall: p.overall, age: age, rng: &rng)
        p.foot = foot(for: position, rng: &rng)
        p.personality = personality(rng: &rng)
        p.appearance = appearance(position: position, attributes: p.attributes, nation: nation, rng: &rng)
        p.boot = BootCatalog.defaultBoot(for: position, seed: rng.int(0...9_999))
        p.clubID = clubID
        p.role = role
        p.weeklyWage = Economy.weeklyWage(overall: p.overall, age: age, reputation: reputation, variation: rng.double(0.85, 1.2))
        let years: Int
        switch role {
        case .prospect: years = rng.int(2...4)
        default: years = age >= 32 ? rng.int(1...2) : rng.int(1...4)
        }
        p.contractEndYear = seasonYear + years
        p.releaseClause = Economy.releaseClause(value: Economy.marketValue(of: p, seasonYear: seasonYear), reputation: reputation)
        p.morale = clamp(70 + rng.int(-8...8), 0, 100)
        p.form = clamp(50 + rng.int(-10...10), 0, 100)
        return p
    }
}
