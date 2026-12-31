import Foundation

enum BootFamily: String, Codable, CaseIterable {
    case speed, touch, power, control, grip, leather
}

/// What has to be achieved by playing before a pair shows up in the locker room.
enum BootUnlock: Codable, Hashable {
    case starter
    case matches(Int)
    case wins(Int)
    case goals(Int)
    case assists(Int)
    case cleanSheets(Int)
    case hatTricks(Int)
    case trophies(Int)
    case dailyStreak(Int)
    case medals(Int)
    case shootoutWins(Int)
    case seasons(Int)
    case legendWins(Int)
    case freeKickGoals(Int)
}

struct BootModel: Codable, Hashable, Identifiable {
    var id: Int
    var family: BootFamily
    /// Model names are proper names and read the same in every language.
    var name: String
    var effects: BootEffects
    var primary: RGB
    var secondary: RGB
    var trail: RGB
    /// 0..<4: which of the drawn patterns the upper carries.
    var pattern: Int
    var unlock: BootUnlock
}

enum BootCatalog {
    static let maxLevel = 5
    /// Matches a pair needs to have been worn in to reach each level.
    static let levelThresholds = [0, 5, 15, 35, 70]

    static func level(forMatches matches: Int) -> Int {
        var level = 1
        for (i, needed) in levelThresholds.enumerated() where matches >= needed { level = i + 1 }
        return min(level, maxLevel)
    }

    static func model(_ id: Int) -> BootModel {
        all.indices.contains(id) ? all[id] : all[0]
    }

    static func effects(for id: Int) -> BootEffects {
        model(id).effects
    }

    static func models(in family: BootFamily) -> [BootModel] {
        all.filter { $0.family == family }
    }

    /// Boots every generated footballer may wear from day one, spread by position.
    static func defaultBoot(for position: Position, seed: Int) -> Int {
        let family: BootFamily
        switch position {
        case .gk: family = .grip
        case .cb, .dm: family = seed % 2 == 0 ? .leather : .grip
        case .lb, .rb, .lw, .rw: family = .speed
        case .cm: family = seed % 2 == 0 ? .control : .touch
        case .am, .lm, .rm: family = .touch
        case .st: family = seed % 2 == 0 ? .power : .speed
        }
        let options = models(in: family)
        return options[abs(seed / 2) % options.count].id
    }

    static let all: [BootModel] = {
        var list: [BootModel] = []
        func add(_ family: BootFamily, _ name: String, _ effects: BootEffects, _ primary: UInt32, _ secondary: UInt32,
                 _ trail: UInt32, _ unlock: BootUnlock) {
            list.append(BootModel(id: list.count, family: family, name: name, effects: effects, primary: RGB(primary),
                                  secondary: RGB(secondary), trail: RGB(trail), pattern: list.count % 4, unlock: unlock))
        }
        func fx(_ changes: (WritableKeyPath<BootEffects, Double>, Double)...) -> BootEffects {
            var effects = BootEffects()
            for (path, value) in changes { effects[keyPath: path] = value }
            return effects
        }

        // Speed: quicker off the mark, a little less sure in what follows.
        add(.speed, "Zefira", fx((\.acceleration, 0.02), (\.longPassing, -0.01)), 0xF99C00, 0x0A0A0F, 0xFCBB00, .starter)
        add(.speed, "Kometa", fx((\.pace, 0.015), (\.firstTouch, -0.01)), 0x38BDF8, 0xF7F3EA, 0x7DD3FC, .matches(3))
        add(.speed, "Lumeo", fx((\.pace, 0.01), (\.acceleration, 0.01), (\.tackling, -0.015)), 0xF43F5E, 0x0A0A0F, 0xFDA4AF, .goals(10))
        add(.speed, "Vortis", fx((\.acceleration, 0.025), (\.shotAccuracy, -0.015)), 0xA3E635, 0x12121F, 0xD9F99D, .wins(10))
        add(.speed, "Brisa Nove", fx((\.pace, 0.02), (\.shotPower, -0.015)), 0xF7F3EA, 0x38BDF8, 0xBAE6FD, .hatTricks(1))
        add(.speed, "Raio Fino", fx((\.pace, 0.015), (\.acceleration, 0.015), (\.shortPassing, -0.01), (\.grip, -0.01)), 0xFCBB00, 0xDD7400, 0xFDE68A, .legendWins(1))

        // Touch: the ball sticks, the legs pay for it.
        add(.touch, "Seda", fx((\.firstTouch, 0.03), (\.shotPower, -0.01)), 0xF7F3EA, 0xDD7400, 0xFED7AA, .starter)
        add(.touch, "Pluma", fx((\.firstTouch, 0.02), (\.dribbling, 0.015), (\.tackling, -0.015)), 0xC084FC, 0x0A0A0F, 0xE9D5FF, .assists(5))
        add(.touch, "Veludo", fx((\.shortPassing, 0.02), (\.firstTouch, 0.02), (\.pace, -0.01)), 0x7C2D12, 0xFCBB00, 0xFDBA74, .matches(10))
        add(.touch, "Orvalho", fx((\.dribbling, 0.03), (\.shotPower, -0.015)), 0x5EEAD4, 0x12121F, 0x99F6E4, .medals(6))
        add(.touch, "Nimbo", fx((\.firstTouch, 0.035), (\.longPassing, -0.015)), 0xE2E8F0, 0x94A3B8, 0xF1F5F9, .assists(25))
        add(.touch, "Aura Lisa", fx((\.firstTouch, 0.025), (\.dribbling, 0.02), (\.acceleration, -0.01), (\.shotPower, -0.01)), 0xFDA4AF, 0xF7F3EA, 0xFECDD3, .seasons(3))

        // Power: more behind the ball, less finesse.
        add(.power, "Trovoada", fx((\.shotPower, 0.03), (\.firstTouch, -0.01)), 0x0A0A0F, 0xF99C00, 0xF99C00, .starter)
        add(.power, "Martelo", fx((\.shotPower, 0.035), (\.shotAccuracy, -0.015)), 0xEF4444, 0x0A0A0F, 0xFCA5A5, .goals(5))
        add(.power, "Bigorna", fx((\.shotPower, 0.025), (\.longPassing, 0.015), (\.acceleration, -0.015)), 0x475569, 0xF99C00, 0xCBD5E1, .goals(25))
        add(.power, "Vulcano", fx((\.shotPower, 0.04), (\.dribbling, -0.02)), 0xDD7400, 0xEF4444, 0xFDBA74, .freeKickGoals(1))
        add(.power, "Estrondo", fx((\.shotPower, 0.03), (\.tackling, 0.01), (\.pace, -0.012)), 0x1D4ED8, 0xFCBB00, 0x93C5FD, .goals(60))
        add(.power, "Canhoneira", fx((\.shotPower, 0.045), (\.firstTouch, -0.015), (\.shortPassing, -0.01)), 0x0A0A0F, 0xEF4444, 0xFCA5A5, .trophies(2))

        // Control: passes arrive, shots are placed.
        add(.control, "Compasso", fx((\.shortPassing, 0.03), (\.pace, -0.01)), 0x22C55E, 0xF7F3EA, 0x86EFAC, .starter)
        add(.control, "Bússola", fx((\.longPassing, 0.03), (\.acceleration, -0.01)), 0x0EA5E9, 0x0A0A0F, 0x7DD3FC, .matches(6))
        add(.control, "Prumo", fx((\.shotAccuracy, 0.03), (\.shotPower, -0.015)), 0xF7F3EA, 0x22C55E, 0xBBF7D0, .wins(5))
        add(.control, "Régua", fx((\.shortPassing, 0.02), (\.longPassing, 0.02), (\.dribbling, -0.015)), 0xFCBB00, 0x0A0A0F, 0xFEF08A, .assists(12))
        add(.control, "Metrónomo", fx((\.shortPassing, 0.035), (\.tackling, -0.015)), 0x6366F1, 0xF7F3EA, 0xC7D2FE, .dailyStreak(5))
        add(.control, "Fio de Prumo", fx((\.shotAccuracy, 0.025), (\.shortPassing, 0.02), (\.pace, -0.01), (\.acceleration, -0.01)), 0x0F766E, 0xFCBB00, 0x5EEAD4, .trophies(1))

        // Grip: sure footing and a firmer tackle.
        add(.grip, "Garra", fx((\.grip, 0.04), (\.pace, -0.008)), 0x15803D, 0x0A0A0F, 0x4ADE80, .starter)
        add(.grip, "Raiz", fx((\.grip, 0.03), (\.tackling, 0.02), (\.dribbling, -0.015)), 0x78350F, 0x22C55E, 0xD6D3D1, .cleanSheets(3))
        add(.grip, "Âncora", fx((\.tackling, 0.035), (\.acceleration, -0.012)), 0x1E3A8A, 0xF7F3EA, 0x93C5FD, .cleanSheets(10))
        add(.grip, "Lagarto", fx((\.grip, 0.05), (\.shotPower, -0.015)), 0x84CC16, 0x365314, 0xBEF264, .matches(20))
        add(.grip, "Ventosa", fx((\.grip, 0.03), (\.firstTouch, 0.015), (\.pace, -0.012)), 0xF59E0B, 0x0A0A0F, 0xFCD34D, .shootoutWins(1))
        add(.grip, "Trilho", fx((\.grip, 0.035), (\.tackling, 0.02), (\.shortPassing, -0.012), (\.shotAccuracy, -0.01)), 0x44403C, 0xF99C00, 0xD6D3D1, .seasons(1))

        // Classic leather: a bit of everything, nothing in excess.
        add(.leather, "Curtume", fx((\.firstTouch, 0.012), (\.shortPassing, 0.012), (\.pace, -0.008)), 0x0A0A0F, 0xF7F3EA, 0xE7E5E4, .starter)
        add(.leather, "Oficina 58", fx((\.firstTouch, 0.015), (\.tackling, 0.012), (\.acceleration, -0.01)), 0x292524, 0xDD7400, 0xFDBA74, .matches(15))
        add(.leather, "Sapateiro", fx((\.shortPassing, 0.015), (\.longPassing, 0.015), (\.pace, -0.01)), 0x7C2D12, 0xF7F3EA, 0xFED7AA, .wins(20))
        add(.leather, "Velha Guarda", fx((\.tackling, 0.02), (\.firstTouch, 0.015), (\.acceleration, -0.012)), 0x1C1917, 0xFCBB00, 0xFDE68A, .matches(50))
        add(.leather, "Engraxado", fx((\.shotAccuracy, 0.015), (\.firstTouch, 0.015), (\.shotPower, -0.01)), 0x0A0A0F, 0x94A3B8, 0xE2E8F0, .wins(40))
        add(.leather, "Domingo", fx((\.firstTouch, 0.02), (\.shortPassing, 0.015), (\.longPassing, 0.01), (\.pace, -0.012), (\.acceleration, -0.008)), 0xF7F3EA, 0x0A0A0F, 0xFCBB00, .trophies(4))
        return list
    }()
}
