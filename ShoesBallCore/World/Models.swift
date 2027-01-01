import Foundation

// MARK: - Positions

enum PitchLine: Int, Codable, CaseIterable {
    case goalkeeper, defence, midfield, attack
}

enum Position: String, Codable, CaseIterable, Hashable {
    case gk, cb, lb, rb, dm, cm, am, lm, rm, lw, rw, st

    var line: PitchLine {
        switch self {
        case .gk: return .goalkeeper
        case .cb, .lb, .rb: return .defence
        case .dm, .cm, .am, .lm, .rm: return .midfield
        case .lw, .rw, .st: return .attack
        }
    }

    var isWide: Bool {
        switch self {
        case .lb, .rb, .lm, .rm, .lw, .rw: return true
        default: return false
        }
    }

    /// How well a player of this position copes in another one (1 = natural).
    func familiarity(with other: Position) -> Double {
        if self == other { return 1 }
        if self == .gk || other == .gk { return 0.3 }
        let mirrored: [Position: Position] = [.lb: .rb, .rb: .lb, .lm: .rm, .rm: .lm, .lw: .rw, .rw: .lw]
        if mirrored[self] == other { return 0.94 }
        let near: [Position: Set<Position>] = [
            .cb: [.dm, .lb, .rb], .lb: [.lm, .cb], .rb: [.rm, .cb],
            .dm: [.cm, .cb], .cm: [.dm, .am, .lm, .rm], .am: [.cm, .st, .lw, .rw],
            .lm: [.lw, .lb, .cm], .rm: [.rw, .rb, .cm],
            .lw: [.lm, .st, .am], .rw: [.rm, .st, .am], .st: [.am, .lw, .rw],
        ]
        if near[self]?.contains(other) == true { return 0.9 }
        return line == other.line ? 0.84 : 0.74
    }
}

enum Foot: String, Codable, CaseIterable {
    case left, right, both
}

// MARK: - Attributes

struct Attributes: Codable, Hashable {
    var pace = 50
    var acceleration = 50
    var stamina = 50
    var strength = 50
    var dribbling = 50
    var firstTouch = 50
    var shortPassing = 50
    var longPassing = 50
    var vision = 50
    var shooting = 50
    var shotPower = 50
    var finishing = 50
    var heading = 50
    var tackling = 50
    var marking = 50
    var positioning = 50
    var composure = 50
    var aggression = 50
    // Goalkeeper
    var reflexes = 20
    var handling = 20
    var rushing = 20
    var gkPositioning = 20
    var kicking = 20

    enum Key: String, CaseIterable, Codable {
        case pace, acceleration, stamina, strength, dribbling, firstTouch, shortPassing, longPassing,
             vision, shooting, shotPower, finishing, heading, tackling, marking, positioning,
             composure, aggression, reflexes, handling, rushing, gkPositioning, kicking

        static let outfield: [Key] = [.pace, .acceleration, .stamina, .strength, .dribbling, .firstTouch,
                                      .shortPassing, .longPassing, .vision, .shooting, .shotPower,
                                      .finishing, .heading, .tackling, .marking, .positioning,
                                      .composure, .aggression]
        static let goalkeeping: [Key] = [.reflexes, .handling, .rushing, .gkPositioning, .kicking]
        static let physical: Set<Key> = [.pace, .acceleration, .stamina, .strength]
    }

    subscript(key: Key) -> Int {
        get {
            switch key {
            case .pace: return pace
            case .acceleration: return acceleration
            case .stamina: return stamina
            case .strength: return strength
            case .dribbling: return dribbling
            case .firstTouch: return firstTouch
            case .shortPassing: return shortPassing
            case .longPassing: return longPassing
            case .vision: return vision
            case .shooting: return shooting
            case .shotPower: return shotPower
            case .finishing: return finishing
            case .heading: return heading
            case .tackling: return tackling
            case .marking: return marking
            case .positioning: return positioning
            case .composure: return composure
            case .aggression: return aggression
            case .reflexes: return reflexes
            case .handling: return handling
            case .rushing: return rushing
            case .gkPositioning: return gkPositioning
            case .kicking: return kicking
            }
        }
        set {
            let v = clamp(newValue, 1, 99)
            switch key {
            case .pace: pace = v
            case .acceleration: acceleration = v
            case .stamina: stamina = v
            case .strength: strength = v
            case .dribbling: dribbling = v
            case .firstTouch: firstTouch = v
            case .shortPassing: shortPassing = v
            case .longPassing: longPassing = v
            case .vision: vision = v
            case .shooting: shooting = v
            case .shotPower: shotPower = v
            case .finishing: finishing = v
            case .heading: heading = v
            case .tackling: tackling = v
            case .marking: marking = v
            case .positioning: positioning = v
            case .composure: composure = v
            case .aggression: aggression = v
            case .reflexes: reflexes = v
            case .handling: handling = v
            case .rushing: rushing = v
            case .gkPositioning: gkPositioning = v
            case .kicking: kicking = v
            }
        }
    }

    /// Weights of each attribute in the rating for a position. They add up to 1.
    static func weights(for position: Position) -> [(Key, Double)] {
        switch position {
        case .gk:
            return [(.reflexes, 0.28), (.handling, 0.22), (.gkPositioning, 0.22), (.rushing, 0.12),
                    (.kicking, 0.08), (.composure, 0.08)]
        case .cb:
            return [(.tackling, 0.2), (.marking, 0.2), (.positioning, 0.14), (.strength, 0.12),
                    (.heading, 0.12), (.pace, 0.08), (.composure, 0.06), (.shortPassing, 0.05),
                    (.aggression, 0.03)]
        case .lb, .rb:
            return [(.tackling, 0.15), (.marking, 0.13), (.pace, 0.14), (.stamina, 0.12),
                    (.positioning, 0.1), (.shortPassing, 0.1), (.longPassing, 0.08),
                    (.acceleration, 0.08), (.dribbling, 0.06), (.strength, 0.04)]
        case .dm:
            return [(.tackling, 0.17), (.positioning, 0.15), (.marking, 0.12), (.shortPassing, 0.14),
                    (.stamina, 0.1), (.strength, 0.1), (.composure, 0.08), (.vision, 0.08),
                    (.longPassing, 0.06)]
        case .cm:
            return [(.shortPassing, 0.17), (.vision, 0.13), (.firstTouch, 0.11), (.stamina, 0.11),
                    (.longPassing, 0.09), (.dribbling, 0.08), (.tackling, 0.08), (.composure, 0.08),
                    (.positioning, 0.08), (.shooting, 0.07)]
        case .am:
            return [(.vision, 0.17), (.shortPassing, 0.15), (.dribbling, 0.14), (.firstTouch, 0.13),
                    (.shooting, 0.1), (.composure, 0.1), (.finishing, 0.08), (.acceleration, 0.07),
                    (.longPassing, 0.06)]
        case .lm, .rm:
            return [(.pace, 0.14), (.dribbling, 0.14), (.longPassing, 0.13), (.stamina, 0.12),
                    (.shortPassing, 0.12), (.acceleration, 0.1), (.firstTouch, 0.09), (.vision, 0.08),
                    (.shooting, 0.05), (.tackling, 0.03)]
        case .lw, .rw:
            return [(.pace, 0.17), (.dribbling, 0.17), (.acceleration, 0.13), (.finishing, 0.11),
                    (.firstTouch, 0.1), (.longPassing, 0.09), (.shooting, 0.09), (.shortPassing, 0.07),
                    (.composure, 0.07)]
        case .st:
            return [(.finishing, 0.22), (.shooting, 0.13), (.composure, 0.11), (.pace, 0.1),
                    (.heading, 0.1), (.firstTouch, 0.09), (.shotPower, 0.08), (.strength, 0.07),
                    (.acceleration, 0.06), (.dribbling, 0.04)]
        }
    }

    func overall(for position: Position) -> Int {
        var total = 0.0
        for (key, weight) in Attributes.weights(for: position) {
            total += Double(self[key]) * weight
        }
        return clamp(Int(total.rounded()), 1, 99)
    }
}

// MARK: - Player

struct Personality: Codable, Hashable {
    /// Each axis runs from 1 to 20.
    var ambition = 10
    var loyalty = 10
    var temperament = 10
}

struct Appearance: Codable, Hashable {
    var skinTone = 0        // 0..<6
    var hairStyle = 0       // 0..<6
    var hairColour = 0      // 0..<6
    var heightCm = 180
    var build = 1           // 0 slim, 1 medium, 2 strong
}

enum SquadRole: String, Codable, CaseIterable {
    case starter, rotation, prospect
}

struct SeasonTally: Codable, Hashable {
    var appearances = 0
    var goals = 0
    var assists = 0
    var yellowCards = 0
    var redCards = 0
    var cleanSheets = 0
    var ratingTotal = 0.0

    var averageRating: Double { appearances > 0 ? ratingTotal / Double(appearances) : 0 }

    mutating func add(_ other: SeasonTally) {
        appearances += other.appearances
        goals += other.goals
        assists += other.assists
        yellowCards += other.yellowCards
        redCards += other.redCards
        cleanSheets += other.cleanSheets
        ratingTotal += other.ratingTotal
    }
}

struct Player: Codable, Identifiable, Hashable {
    var id: Int
    var firstName: String
    var lastName: String
    var nation: Int
    var age: Int
    var position: Position
    var foot: Foot = .right
    var attributes = Attributes()
    /// Ceiling of the player's overall rating. Hidden from the user until scouted.
    var potential = 60
    var personality = Personality()
    var appearance = Appearance()
    var number = 0
    /// Identifier of the boot model the player wears.
    var boot = 0

    var clubID = -1
    var weeklyWage = 0
    var contractEndYear = 0
    var releaseClause = 0
    var role: SquadRole = .rotation

    var morale = 70          // 0...100
    var form = 50            // 0...100
    var fitness = 100        // 0...100, carried between matches
    var injuryDays = 0
    var suspendedMatches = 0
    var yellowsAccumulated = 0
    var transferListed = false
    var loanedFromClubID = -1

    var season = SeasonTally()
    var career = SeasonTally()

    var fullName: String { "\(firstName) \(lastName)" }
    var shirtName: String { lastName }
    var overall: Int { attributes.overall(for: position) }
    var isAvailable: Bool { injuryDays == 0 && suspendedMatches == 0 }

    func overall(at other: Position) -> Int {
        let raw = Double(attributes.overall(for: other))
        return clamp(Int((raw * position.familiarity(with: other)).rounded()), 1, 99)
    }

    init(id: Int, firstName: String, lastName: String, nation: Int, age: Int, position: Position) {
        self.id = id
        self.firstName = firstName
        self.lastName = lastName
        self.nation = nation
        self.age = age
        self.position = position
    }

    // Saves stay readable when a field is added later.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        firstName = try c.decode(String.self, forKey: .firstName)
        lastName = try c.decode(String.self, forKey: .lastName)
        nation = try c.decodeIfPresent(Int.self, forKey: .nation) ?? 0
        age = try c.decodeIfPresent(Int.self, forKey: .age) ?? 24
        position = try c.decodeIfPresent(Position.self, forKey: .position) ?? .cm
        foot = try c.decodeIfPresent(Foot.self, forKey: .foot) ?? .right
        attributes = try c.decodeIfPresent(Attributes.self, forKey: .attributes) ?? Attributes()
        potential = try c.decodeIfPresent(Int.self, forKey: .potential) ?? 60
        personality = try c.decodeIfPresent(Personality.self, forKey: .personality) ?? Personality()
        appearance = try c.decodeIfPresent(Appearance.self, forKey: .appearance) ?? Appearance()
        number = try c.decodeIfPresent(Int.self, forKey: .number) ?? 0
        boot = try c.decodeIfPresent(Int.self, forKey: .boot) ?? 0
        clubID = try c.decodeIfPresent(Int.self, forKey: .clubID) ?? -1
        weeklyWage = try c.decodeIfPresent(Int.self, forKey: .weeklyWage) ?? 0
        contractEndYear = try c.decodeIfPresent(Int.self, forKey: .contractEndYear) ?? 0
        releaseClause = try c.decodeIfPresent(Int.self, forKey: .releaseClause) ?? 0
        role = try c.decodeIfPresent(SquadRole.self, forKey: .role) ?? .rotation
        morale = try c.decodeIfPresent(Int.self, forKey: .morale) ?? 70
        form = try c.decodeIfPresent(Int.self, forKey: .form) ?? 50
        fitness = try c.decodeIfPresent(Int.self, forKey: .fitness) ?? 100
        injuryDays = try c.decodeIfPresent(Int.self, forKey: .injuryDays) ?? 0
        suspendedMatches = try c.decodeIfPresent(Int.self, forKey: .suspendedMatches) ?? 0
        yellowsAccumulated = try c.decodeIfPresent(Int.self, forKey: .yellowsAccumulated) ?? 0
        transferListed = try c.decodeIfPresent(Bool.self, forKey: .transferListed) ?? false
        loanedFromClubID = try c.decodeIfPresent(Int.self, forKey: .loanedFromClubID) ?? -1
        season = try c.decodeIfPresent(SeasonTally.self, forKey: .season) ?? SeasonTally()
        career = try c.decodeIfPresent(SeasonTally.self, forKey: .career) ?? SeasonTally()
    }
}

// MARK: - Club identity

struct RGB: Codable, Hashable {
    var r: UInt8
    var g: UInt8
    var b: UInt8

    init(r: UInt8, g: UInt8, b: UInt8) {
        self.r = r
        self.g = g
        self.b = b
    }

    init(_ hex: UInt32) {
        r = UInt8((hex >> 16) & 0xFF)
        g = UInt8((hex >> 8) & 0xFF)
        b = UInt8(hex & 0xFF)
    }

    var hex: UInt32 { (UInt32(r) << 16) | (UInt32(g) << 8) | UInt32(b) }

    /// Perceived brightness, 0...1.
    var luminance: Double {
        (0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b)) / 255
    }

    /// This colour moved a fraction `t` of the way towards another.
    func mixed(with other: RGB, _ t: Double) -> RGB {
        func mix(_ a: UInt8, _ b: UInt8) -> UInt8 { UInt8(clamp(Double(a) + (Double(b) - Double(a)) * t, 0, 255)) }
        return RGB(r: mix(r, other.r), g: mix(g, other.g), b: mix(b, other.b))
    }

    func distance(to o: RGB) -> Double {
        let dr = Double(r) - Double(o.r), dg = Double(g) - Double(o.g), db = Double(b) - Double(o.b)
        return (dr * dr * 0.3 + dg * dg * 0.59 + db * db * 0.11).squareRoot() / 255
    }
}

enum KitPattern: String, Codable, CaseIterable {
    case plain, stripes, hoops, quarters, sash
}

struct Kit: Codable, Hashable {
    var pattern: KitPattern = .plain
    var primary = RGB(0xDD7400)
    var secondary = RGB(0x0A0A0F)
    var shorts = RGB(0x0A0A0F)
    var socks = RGB(0xDD7400)

    /// True when two kits would be hard to tell apart on the pitch.
    func clashes(with other: Kit) -> Bool {
        primary.distance(to: other.primary) < 0.22
    }

    /// The single colour the shirt reads as from the stands: a striped shirt blends its two colours.
    var look: RGB {
        switch pattern {
        case .plain: return primary
        case .sash: return primary.mixed(with: secondary, 0.2)
        case .stripes, .hoops, .quarters: return primary.mixed(with: secondary, 0.5)
        }
    }

    /// Stricter than `clashes`: true when two sides on the same grass would be mistaken for one another at a
    /// glance, which is what matters once the match is on.
    func isHardToTell(from other: Kit) -> Bool {
        clashes(with: other) || look.distance(to: other.look) < 0.3
    }

    /// A plain change strip that stands well clear of `other` and of the grass.
    func changeStrip(against other: Kit) -> Kit {
        let grass = RGB(0x2C9A47)
        let options = [secondary, primary, RGB(0xF7F3EA), RGB(0xFCBB00), RGB(0x0EA5E9), RGB(0x0A0A0F), RGB(0xDB2777), RGB(0xB91C1C)]
        func clear(_ c: RGB) -> Double {
            min(c.distance(to: other.look), c.distance(to: other.primary), c.distance(to: grass) * 1.15)
        }
        // The club's own colours are kept when they do the job; otherwise the clearest neutral one.
        let own = [secondary, primary].first { clear($0) >= 0.36 }
        let shirt = own ?? options.max { clear($0) < clear($1) } ?? RGB(0xF7F3EA)
        let trim = shirt.luminance > 0.5 ? RGB(0x0A0A0F) : RGB(0xF7F3EA)
        let shortsColour = shirt.distance(to: other.shorts) > 0.25 ? shirt : trim
        return Kit(pattern: .plain, primary: shirt, secondary: trim, shorts: shortsColour, socks: shirt)
    }
}

struct Crest: Codable, Hashable {
    var shape = 0       // 0..<6: shield, round, diamond, pennant, hexagon, square
    var division = 0    // 0..<6: none, halves, stripes, chevron, cross, band
    var symbol = 0      // 0..<16
    var primary = RGB(0xDD7400)
    var secondary = RGB(0x0A0A0F)
    var accent = RGB(0xFCBB00)

    static let shapeCount = 6
    static let divisionCount = 6
    static let symbolCount = 16
}

struct Stadium: Codable, Hashable {
    var name = ""
    var capacity = 12_000
    /// 1 (quiet) to 5 (cauldron).
    var atmosphere = 3
}

enum PlayStyle: String, Codable, CaseIterable {
    case possession, counter, direct, pressing, cautious, wings
}

// MARK: - Tactics

enum Mentality: Int, Codable, CaseIterable {
    case veryDefensive, defensive, balanced, attacking, veryAttacking
}

enum PlayerInstruction: String, Codable, CaseIterable {
    case none, stayBack, getForward, cutInside, stayWide, pressMore, holdPosition, freeRole
}

struct FormationSlot: Codable, Hashable {
    var position: Position
    /// 0 = own goal line, 1 = opposition goal line, for a team in a neutral block.
    var depth: Double
    /// -1 = right touchline, +1 = left touchline, as seen by the team.
    var side: Double
}

enum Formation: String, Codable, CaseIterable {
    case f442, f433, f4231, f4141, f451, f4411, f41212, f4222, f352, f343, f532, f541

    var label: String {
        switch self {
        case .f442: return "4-4-2"
        case .f433: return "4-3-3"
        case .f4231: return "4-2-3-1"
        case .f4141: return "4-1-4-1"
        case .f451: return "4-5-1"
        case .f4411: return "4-4-1-1"
        case .f41212: return "4-1-2-1-2"
        case .f4222: return "4-2-2-2"
        case .f352: return "3-5-2"
        case .f343: return "3-4-3"
        case .f532: return "5-3-2"
        case .f541: return "5-4-1"
        }
    }

    var slots: [FormationSlot] {
        func s(_ p: Position, _ d: Double, _ y: Double) -> FormationSlot { FormationSlot(position: p, depth: d, side: y) }
        let gk = s(.gk, 0.04, 0)
        let back4 = [s(.lb, 0.24, 0.72), s(.cb, 0.2, 0.24), s(.cb, 0.2, -0.24), s(.rb, 0.24, -0.72)]
        let back3 = [s(.cb, 0.21, 0.42), s(.cb, 0.19, 0), s(.cb, 0.21, -0.42)]
        let back5 = [s(.lb, 0.27, 0.8), s(.cb, 0.21, 0.4), s(.cb, 0.19, 0), s(.cb, 0.21, -0.4), s(.rb, 0.27, -0.8)]
        switch self {
        case .f442:
            return [gk] + back4 + [s(.lm, 0.47, 0.74), s(.cm, 0.43, 0.22), s(.cm, 0.43, -0.22), s(.rm, 0.47, -0.74),
                                   s(.st, 0.7, 0.2), s(.st, 0.7, -0.2)]
        case .f433:
            return [gk] + back4 + [s(.cm, 0.45, 0.34), s(.dm, 0.37, 0), s(.cm, 0.45, -0.34),
                                   s(.lw, 0.68, 0.7), s(.st, 0.73, 0), s(.rw, 0.68, -0.7)]
        case .f4231:
            return [gk] + back4 + [s(.dm, 0.38, 0.22), s(.dm, 0.38, -0.22),
                                   s(.lm, 0.58, 0.7), s(.am, 0.58, 0), s(.rm, 0.58, -0.7), s(.st, 0.74, 0)]
        case .f4141:
            return [gk] + back4 + [s(.dm, 0.35, 0), s(.lm, 0.5, 0.74), s(.cm, 0.48, 0.24), s(.cm, 0.48, -0.24),
                                   s(.rm, 0.5, -0.74), s(.st, 0.73, 0)]
        case .f451:
            return [gk] + back4 + [s(.lm, 0.5, 0.76), s(.cm, 0.44, 0.36), s(.cm, 0.42, 0), s(.cm, 0.44, -0.36),
                                   s(.rm, 0.5, -0.76), s(.st, 0.72, 0)]
        case .f4411:
            return [gk] + back4 + [s(.lm, 0.47, 0.74), s(.cm, 0.42, 0.22), s(.cm, 0.42, -0.22), s(.rm, 0.47, -0.74),
                                   s(.am, 0.6, 0), s(.st, 0.74, 0)]
        case .f41212:
            return [gk] + back4 + [s(.dm, 0.35, 0), s(.cm, 0.46, 0.38), s(.cm, 0.46, -0.38), s(.am, 0.58, 0),
                                   s(.st, 0.72, 0.22), s(.st, 0.72, -0.22)]
        case .f4222:
            return [gk] + back4 + [s(.dm, 0.38, 0.22), s(.dm, 0.38, -0.22), s(.am, 0.57, 0.42), s(.am, 0.57, -0.42),
                                   s(.st, 0.72, 0.2), s(.st, 0.72, -0.2)]
        case .f352:
            return [gk] + back3 + [s(.lm, 0.46, 0.82), s(.cm, 0.44, 0.3), s(.dm, 0.37, 0), s(.cm, 0.44, -0.3),
                                   s(.rm, 0.46, -0.82), s(.st, 0.71, 0.2), s(.st, 0.71, -0.2)]
        case .f343:
            return [gk] + back3 + [s(.lm, 0.45, 0.8), s(.cm, 0.42, 0.22), s(.cm, 0.42, -0.22), s(.rm, 0.45, -0.8),
                                   s(.lw, 0.68, 0.6), s(.st, 0.73, 0), s(.rw, 0.68, -0.6)]
        case .f532:
            return [gk] + back5 + [s(.cm, 0.45, 0.36), s(.cm, 0.42, 0), s(.cm, 0.45, -0.36),
                                   s(.st, 0.7, 0.2), s(.st, 0.7, -0.2)]
        case .f541:
            return [gk] + back5 + [s(.lm, 0.47, 0.66), s(.cm, 0.42, 0.22), s(.cm, 0.42, -0.22), s(.rm, 0.47, -0.66),
                                   s(.st, 0.71, 0)]
        }
    }
}

struct Tactic: Codable, Hashable {
    var formation: Formation = .f442
    var mentality: Mentality = .balanced
    /// All sliders run from 0 to 100.
    var width = 50
    var lineDepth = 50
    var pressing = 50
    var tempo = 50
    /// One instruction per formation slot.
    var instructions: [PlayerInstruction] = Array(repeating: .none, count: 11)

    func instruction(for slot: Int) -> PlayerInstruction {
        instructions.indices.contains(slot) ? instructions[slot] : .none
    }

    static func preset(for style: PlayStyle, formation: Formation) -> Tactic {
        var t = Tactic(formation: formation)
        switch style {
        case .possession: t.width = 58; t.lineDepth = 60; t.pressing = 55; t.tempo = 38
        case .counter: t.mentality = .defensive; t.width = 46; t.lineDepth = 36; t.pressing = 40; t.tempo = 78
        case .direct: t.width = 54; t.lineDepth = 48; t.pressing = 50; t.tempo = 80
        case .pressing: t.mentality = .attacking; t.width = 52; t.lineDepth = 70; t.pressing = 82; t.tempo = 64
        case .cautious: t.mentality = .defensive; t.width = 40; t.lineDepth = 30; t.pressing = 32; t.tempo = 44
        case .wings: t.width = 76; t.lineDepth = 54; t.pressing = 52; t.tempo = 60
        }
        return t
    }
}

// MARK: - Club

struct Club: Codable, Identifiable, Hashable {
    var id: Int
    var name: String
    var shortName: String
    var nickname: String
    var city: String
    /// Index of the league (country) the club belongs to, and its division (0 = top).
    var league: Int
    var division: Int
    var homeKit = Kit()
    var awayKit = Kit()
    var crest = Crest()
    var stadium = Stadium()
    var rivalID = -1
    var style: PlayStyle = .possession
    /// 1...100. Drives budgets, squad quality at generation and transfer pull.
    var reputation = 50
    var transferBudget = 0
    var wageBudget = 0
    var balance = 0
    var tactic = Tactic()
    /// Player ids of the preferred starting eleven, in formation slot order, then the bench.
    var lineup: [Int] = []
    var bench: [Int] = []
    var isUserCreated = false
}

// MARK: - Boots

/// Fractional changes a pair of boots applies in a match (0.02 = +2%).
/// The values are small on purpose: boots flavour a player, they never decide a match.
struct BootEffects: Codable, Hashable {
    var pace = 0.0
    var acceleration = 0.0
    var shotPower = 0.0
    var shotAccuracy = 0.0
    var shortPassing = 0.0
    var longPassing = 0.0
    var firstTouch = 0.0
    var dribbling = 0.0
    var grip = 0.0
    var tackling = 0.0

    static let neutral = BootEffects()
}
