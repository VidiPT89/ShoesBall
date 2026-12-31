import Foundation
@testable import ShoesBallCore

enum TestSquads {
    /// A balanced squad whose players all rate close to `level`.
    static func team(name: String, level: Int, seed: UInt64, formation: Formation = .f442, idBase: Int = 0) -> MatchTeamSetup {
        var rng = SeededRandom(seed: seed)
        var setup = MatchTeamSetup()
        setup.name = name
        setup.shortName = String(name.prefix(3)).uppercased()
        setup.tactic = Tactic(formation: formation)
        setup.kit = Kit(pattern: .plain, primary: idBase == 0 ? RGB(0xDD7400) : RGB(0x1D4ED8), secondary: RGB(0xF7F3EA),
                        shorts: RGB(0x0A0A0F), socks: RGB(0xF7F3EA))
        let slots = formation.slots
        var id = idBase
        func make(_ position: Position) -> Player {
            id += 1
            var p = Player(id: id, firstName: "P", lastName: "\(name)\(id)", nation: 0, age: 26, position: position)
            p.attributes = attributes(for: position, level: level, rng: &rng)
            p.number = id - idBase
            return p
        }
        setup.starters = slots.map { make($0.position) }
        setup.bench = [Position.gk, .cb, .lb, .cm, .cm, .rw, .st].map { make($0) }
        return setup
    }

    static func attributes(for position: Position, level: Int, rng: inout SeededRandom) -> Attributes {
        var a = Attributes()
        let weights = Dictionary(uniqueKeysWithValues: Attributes.weights(for: position).map { ($0.0, $0.1) })
        for key in Attributes.Key.allCases {
            let important = weights[key] != nil
            let isKeeperKey = Attributes.Key.goalkeeping.contains(key)
            var base: Int
            if position == .gk {
                base = isKeeperKey ? level : (important ? level : level - 30)
            } else {
                base = isKeeperKey ? 12 : (important ? level : level - 12)
            }
            a[key] = base + rng.int(-4...4)
        }
        return a
    }

    static func match(home: Int = 70, away: Int = 70, seed: UInt64 = 7, halfMinutes: Int = 6,
                      difficulty: Difficulty = .professional) -> MatchSetup {
        var setup = MatchSetup()
        setup.home = team(name: "Home", level: home, seed: seed &* 3 &+ 1, idBase: 0)
        setup.away = team(name: "Away", level: away, seed: seed &* 5 &+ 2, formation: .f433, idBase: 100)
        setup.rules.halfMinutes = halfMinutes
        setup.difficulty = difficulty
        setup.seed = seed
        return setup
    }
}
