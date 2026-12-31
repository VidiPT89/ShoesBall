import Foundation

struct SquadSelection: Hashable {
    /// Eleven ids in formation slot order.
    var lineup: [Int]
    var bench: [Int]
}

enum SquadPicker {
    static let benchSize = 7

    /// How much a manager wants this player in this slot today.
    static func score(_ p: Player, at slot: Position) -> Double {
        Double(p.rating(at: slot)) * (0.72 + 0.28 * Double(p.fitness) / 100) + Double(p.form) * 0.02
    }

    /// Best eleven for the formation and a bench of seven with a goalkeeper on it.
    /// Unavailable players are only used when there is nobody else.
    static func select(from squad: [Player], formation: Formation) -> SquadSelection {
        var pool = squad.filter(\.isAvailable)
        if pool.count < 11 { pool = squad.filter { $0.suspendedMatches == 0 } }
        if pool.count < 11 { pool = squad }
        let slots = formation.slots
        var lineup = Array(repeating: -1, count: slots.count)
        var taken = Array(repeating: false, count: pool.count)

        if let keeper = bestIndex(in: pool, taken: taken, where: { $0.position == .gk }, slot: .gk)
            ?? bestIndex(in: pool, taken: taken, where: { _ in true }, slot: .gk) {
            lineup[0] = pool[keeper].id
            taken[keeper] = true
        }
        fillOutfield(&lineup, slots: slots, pool: pool, taken: &taken)

        var bench: [Int] = []
        func add(_ index: Int?) {
            guard let index, bench.count < benchSize else { return }
            bench.append(pool[index].id)
            taken[index] = true
        }
        add(bestIndex(in: pool, taken: taken, where: { $0.position == .gk }, slot: .gk))
        for line in [PitchLine.defence, .midfield, .attack] {
            for _ in 0..<2 {
                add(bestIndex(in: pool, taken: taken, where: { $0.position.line == line }, slot: nil))
            }
        }
        while bench.count < benchSize, let index = bestIndex(in: pool, taken: taken, where: { $0.position != .gk }, slot: nil)
                ?? bestIndex(in: pool, taken: taken, where: { _ in true }, slot: nil) {
            add(index)
        }
        return SquadSelection(lineup: lineup.filter { $0 >= 0 }, bench: bench)
    }

    /// Fills the ten outfield slots by always taking the strongest remaining player-slot pairing.
    private static func fillOutfield(_ lineup: inout [Int], slots: [FormationSlot], pool: [Player], taken: inout [Bool]) {
        var scores: [[Double]] = []
        scores.reserveCapacity(slots.count)
        for slot in slots {
            scores.append(pool.map { $0.position == .gk ? -1 : score($0, at: slot.position) })
        }
        for _ in 1..<slots.count {
            var bestSlot = -1, bestPlayer = -1
            var best = -Double.infinity
            for s in 1..<slots.count where lineup[s] < 0 {
                for i in pool.indices where !taken[i] && scores[s][i] > best {
                    best = scores[s][i]
                    bestSlot = s
                    bestPlayer = i
                }
            }
            guard bestSlot >= 0 else { return }
            lineup[bestSlot] = pool[bestPlayer].id
            taken[bestPlayer] = true
        }
    }

    private static func bestIndex(in pool: [Player], taken: [Bool], where accept: (Player) -> Bool, slot: Position?) -> Int? {
        var best: Int?
        var bestScore = -Double.infinity
        for i in pool.indices where !taken[i] && accept(pool[i]) {
            let s = score(pool[i], at: slot ?? pool[i].position)
            if s > bestScore {
                bestScore = s
                best = i
            }
        }
        return best
    }

    /// Keeps a manager's own choices where they still stand and replaces only what cannot play.
    static func repair(lineup: [Int], bench: [Int], squad: [Player], formation: Formation) -> SquadSelection {
        let byID = Dictionary(uniqueKeysWithValues: squad.map { ($0.id, $0) })
        let slots = formation.slots
        var used: Set<Int> = []
        var fixed = Array(repeating: -1, count: slots.count)
        for (i, id) in lineup.prefix(slots.count).enumerated() {
            if let p = byID[id], p.isAvailable, !used.contains(id) {
                fixed[i] = id
                used.insert(id)
            }
        }
        var rest = squad.filter { !used.contains($0.id) && $0.isAvailable }
        if rest.count < fixed.filter({ $0 < 0 }).count {
            rest = squad.filter { !used.contains($0.id) }
        }
        for s in slots.indices where fixed[s] < 0 {
            let wantsKeeper = s == 0
            var best = -1
            var bestScore = -Double.infinity
            for (i, p) in rest.enumerated() {
                var value = score(p, at: slots[s].position)
                if wantsKeeper != (p.position == .gk) { value -= 60 }
                if value > bestScore {
                    bestScore = value
                    best = i
                }
            }
            guard best >= 0 else { continue }
            fixed[s] = rest[best].id
            used.insert(rest[best].id)
            rest.remove(at: best)
        }
        var seats: [Int] = []
        for id in bench where seats.count < benchSize {
            if let p = byID[id], p.isAvailable, !used.contains(id) {
                seats.append(id)
                used.insert(id)
            }
        }
        if seats.count < benchSize {
            let spare = squad.filter { !used.contains($0.id) && $0.isAvailable }
            let needsKeeper = !seats.contains { byID[$0]?.position == .gk }
            var ordered = spare.sorted { ($0.overall, -$0.id) > ($1.overall, -$1.id) }
            if needsKeeper, let k = ordered.firstIndex(where: { $0.position == .gk }) {
                ordered.insert(ordered.remove(at: k), at: 0)
            }
            for p in ordered where seats.count < benchSize { seats.append(p.id) }
        }
        return SquadSelection(lineup: fixed.filter { $0 >= 0 }, bench: seats)
    }
}

extension World {
    static let nationalTeamIDBase = 1_000

    func bestSelection(clubID: Int) -> SquadSelection {
        guard let club = club(clubID) else { return SquadSelection(lineup: [], bench: []) }
        return SquadPicker.select(from: players(of: clubID), formation: club.tactic.formation)
    }

    /// Picks the club's eleven and bench again from whoever is fit and eligible today.
    mutating func autoSelectLineup(clubID: Int) {
        let selection = bestSelection(clubID: clubID)
        updateClub(clubID) {
            $0.lineup = selection.lineup
            $0.bench = selection.bench
        }
    }

    /// The club ready for a match: kit, crest, tactic and the stored line-up, with anyone
    /// injured or suspended replaced by the best alternative.
    func matchTeam(for clubID: Int, awayKit: Bool = false) -> MatchTeamSetup {
        var setup = MatchTeamSetup()
        guard let club = club(clubID) else { return setup }
        let squad = players(of: clubID)
        let selection = SquadPicker.repair(lineup: club.lineup, bench: club.bench, squad: squad, formation: club.tactic.formation)
        let byID = Dictionary(uniqueKeysWithValues: squad.map { ($0.id, $0) })
        setup.clubID = club.id
        setup.name = club.name
        setup.shortName = club.shortName
        setup.kit = awayKit ? club.awayKit : club.homeKit
        setup.keeperKit = World.keeperKit(avoiding: setup.kit)
        setup.crest = club.crest
        setup.tactic = club.tactic
        setup.starters = selection.lineup.compactMap { byID[$0] }
        setup.bench = selection.bench.compactMap { byID[$0] }
        return setup
    }

    /// Both sides of a fixture; the visitors change into their away kit when the home kits clash.
    func matchTeams(home: Int, away: Int) -> (home: MatchTeamSetup, away: MatchTeamSetup) {
        let homeTeam = matchTeam(for: home)
        var awayTeam = matchTeam(for: away)
        if homeTeam.kit.clashes(with: awayTeam.kit), let club = club(away) {
            awayTeam.kit = club.awayKit
            awayTeam.keeperKit = World.keeperKit(avoiding: awayTeam.kit)
        }
        return (homeTeam, awayTeam)
    }

    static func keeperKit(avoiding kit: Kit) -> Kit {
        let options: [UInt32] = [0x2FBF71, 0xFACC15, 0xA855F7, 0x94A3B8, 0x0A0A0F]
        let colour = options.map { RGB($0) }.first { $0.distance(to: kit.primary) > 0.3 } ?? RGB(0x2FBF71)
        return Kit(pattern: .plain, primary: colour, secondary: RGB(0x0A0A0F), shorts: colour, socks: colour)
    }

    // MARK: National teams

    static func nationalTeamID(_ nationID: Int) -> Int { nationalTeamIDBase + nationID }

    /// The nation's best twenty-three, picked on demand: three goalkeepers and cover for every line.
    func nationalSquad(nationID: Int) -> [Player] {
        let eligible = players.filter { $0.nation == nationID }
            .sorted { ($0.overall, -$0.id) > ($1.overall, -$1.id) }
        var squad: [Player] = []
        var chosen: Set<Int> = []
        func take(_ count: Int, _ accept: (Player) -> Bool) {
            var left = count
            for p in eligible where left > 0 && !chosen.contains(p.id) && accept(p) {
                squad.append(p)
                chosen.insert(p.id)
                left -= 1
            }
        }
        take(3) { $0.position == .gk }
        take(7) { $0.position.line == .defence }
        take(7) { $0.position.line == .midfield }
        take(5) { $0.position.line == .attack }
        take(World.nationalSquadSize - squad.count) { $0.position != .gk }
        take(World.nationalSquadSize - squad.count) { _ in true }
        return squad
    }

    func nationalTeam(nationID: Int) -> MatchTeamSetup {
        var setup = MatchTeamSetup()
        guard let nation = nation(nationID) else { return setup }
        var squad = nationalSquad(nationID: nationID)
        for i in squad.indices { squad[i].number = i + 1 }
        let formation = Formation.f433
        let selection = SquadPicker.select(from: squad, formation: formation)
        let byID = Dictionary(uniqueKeysWithValues: squad.map { ($0.id, $0) })
        let colours = nation.flagColours
        let primary = colours.first ?? RGB(0xF7F3EA)
        let secondary = colours.count > 1 ? colours[1] : RGB(0x0A0A0F)
        setup.clubID = World.nationalTeamID(nationID)
        setup.name = nation.name
        setup.shortName = nation.code
        setup.kit = Kit(pattern: .plain, primary: primary, secondary: secondary, shorts: secondary, socks: primary)
        setup.keeperKit = World.keeperKit(avoiding: setup.kit)
        setup.crest = Crest(shape: nationID % Crest.shapeCount, division: nation.flagLayout % Crest.divisionCount,
                            symbol: nationID % Crest.symbolCount, primary: primary, secondary: secondary,
                            accent: colours.last ?? secondary)
        setup.tactic = Tactic.preset(for: .possession, formation: formation)
        setup.starters = selection.lineup.compactMap { byID[$0] }
        setup.bench = selection.bench.compactMap { byID[$0] }
        return setup
    }
}
