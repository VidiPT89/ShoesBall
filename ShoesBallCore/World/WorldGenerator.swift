import Foundation

extension World {
    /// Builds the starting world. The same seed gives the same world on every device.
    static func generate(seed: UInt64 = World.defaultSeed) -> World {
        var generator = WorldGenerator(seed: seed)
        return generator.build()
    }
}

struct WorldGenerator {
    let seed: UInt64
    private let root: SeededRandom
    private var names = NameGenerator()
    private var clubs: [Club] = []
    private var players: [Player] = []
    private var usedShortNames: Set<String> = []
    private var nextPlayerID = 1

    init(seed: UInt64) {
        self.seed = seed
        root = SeededRandom(seed: seed)
    }

    mutating func build() -> World {
        var leagues: [LeagueInfo] = []
        for league in 0..<World.leagueCount {
            let naming = ClubNames.naming(forLeague: league)
            leagues.append(LeagueInfo(id: league, nationID: league, name: naming.leagueName,
                                      divisionNames: naming.divisionNames, cupName: naming.cupName))
            buildLeague(league, naming: naming)
        }
        var world = World(seed: seed, seasonYear: World.firstSeasonYear, nations: Nations.all, leagues: leagues,
                          clubs: clubs, players: players)
        for club in clubs {
            world.autoSelectLineup(clubID: club.id)
            assignNumbers(clubID: club.id, in: &world)
        }
        // Nobody has played yet, so the first continental field is the four most reputed clubs of each league.
        world.continentalEntrants = (0..<World.leagueCount).flatMap { league in
            world.clubs(inLeague: league, division: 0)
                .sorted { ($0.reputation, -$0.id) > ($1.reputation, -$1.id) }
                .prefix(4).map(\.id)
        }
        return world
    }

    // MARK: Clubs

    private mutating func buildLeague(_ league: Int, naming: LeagueNaming) {
        var rng = root.fork(UInt64(1_000 + league))
        let perLeague = World.clubsPerDivision * World.divisionsPerLeague
        var towns = naming.towns
        var identities = naming.identities
        var stadiums = naming.stadiums
        rng.shuffle(&towns)
        rng.shuffle(&identities)
        rng.shuffle(&stadiums)

        var reputations: [(division: Int, value: Int)] = []
        for division in 0..<World.divisionsPerLeague {
            for rank in 0..<World.clubsPerDivision {
                let t = Double(rank) / Double(World.clubsPerDivision - 1)
                let base = division == 0 ? lerp(88, 57, t) : lerp(59, 32, t)
                reputations.append((division, clamp(Int((base + rng.gaussian() * 1.5).rounded()), division == 0 ? 55 : 30,
                                                    division == 0 ? 90 : 60)))
            }
        }

        var palette = KitDesigner()
        let firstID = clubs.count
        for i in 0..<perLeague {
            let id = firstID + i
            var clubRandom = root.fork(UInt64(5_000 + id))
            let identity = identities[i % identities.count]
            let town = towns[i % towns.count]
            var club = Club(id: id, name: naming.compose(identity, town), shortName: shortName(for: town),
                            nickname: identity.nickname, city: town, league: league, division: reputations[i].division)
            club.reputation = reputations[i].value
            let kits = palette.design(rng: &clubRandom)
            club.homeKit = kits.home
            club.awayKit = kits.away
            club.crest = Crest(shape: clubRandom.int(0...(Crest.shapeCount - 1)),
                               division: clubRandom.int(0...(Crest.divisionCount - 1)),
                               symbol: clubRandom.int(0...(Crest.symbolCount - 1)),
                               primary: kits.home.primary, secondary: kits.home.secondary, accent: kits.accent)
            club.stadium = stadium(named: stadiums[i % stadiums.count], reputation: club.reputation, rng: &clubRandom)
            club.style = clubRandom.pick(PlayStyle.allCases)
            club.tactic = Tactic.preset(for: club.style, formation: clubRandom.pick(WorldGenerator.formations(for: club.style)))
            let scale = Economy.scale(reputation: club.reputation)
            club.transferBudget = scale
            club.balance = scale * 2
            clubs.append(club)
            buildSquad(clubIndex: clubs.count - 1, rng: &clubRandom)
        }
        pairRivals(firstID: firstID, count: perLeague, rng: &rng)
    }

    static func formations(for style: PlayStyle) -> [Formation] {
        switch style {
        case .possession: return [.f433, .f4231, .f41212]
        case .counter: return [.f4411, .f4231, .f541, .f451]
        case .direct: return [.f442, .f4222, .f352]
        case .pressing: return [.f433, .f4231, .f343]
        case .cautious: return [.f541, .f532, .f451, .f4141]
        case .wings: return [.f442, .f433, .f343, .f352]
        }
    }

    private mutating func shortName(for town: String) -> String {
        let letters = Array(NameBlocklist.normalise(town).uppercased().filter { $0 >= "A" && $0 <= "Z" })
        var candidates: [String] = []
        if letters.count >= 3 {
            candidates.append(String(letters[0...2]))
            for third in 3..<letters.count { candidates.append(String([letters[0], letters[1], letters[third]])) }
            for second in 2..<(letters.count - 1) {
                for third in (second + 1)..<letters.count { candidates.append(String([letters[0], letters[second], letters[third]])) }
            }
        }
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        for extra in alphabet { candidates.append(String(letters.prefix(2)) + String(extra)) }
        let chosen = candidates.first { $0.count == 3 && !usedShortNames.contains($0) } ?? "C\(clubs.count)"
        usedShortNames.insert(chosen)
        return chosen
    }

    private func stadium(named name: String, reputation: Int, rng: inout SeededRandom) -> Stadium {
        let raw = 4_000 + pow(Double(reputation) / 100, 2.2) * 66_000 * rng.double(0.85, 1.15)
        let capacity = clamp(Int((raw / 100).rounded()) * 100, 4_000, 70_000)
        let atmosphere = clamp(Int((1 + Double(reputation) / 25 + rng.gaussian() * 0.8).rounded()), 1, 5)
        return Stadium(name: name, capacity: capacity, atmosphere: atmosphere)
    }

    /// Neighbours in reputation become each other's rival, so every rivalry is mutual.
    private mutating func pairRivals(firstID: Int, count: Int, rng: inout SeededRandom) {
        var order = (firstID..<(firstID + count)).sorted {
            (clubs[$0].reputation + rng.int(-6...6), -$0) > (clubs[$1].reputation + rng.int(-6...6), -$1)
        }
        if order.count % 2 == 1 { order.removeLast() }
        for pair in stride(from: 0, to: order.count, by: 2) {
            clubs[order[pair]].rivalID = order[pair + 1]
            clubs[order[pair + 1]].rivalID = order[pair]
        }
    }

    // MARK: Squads

    /// Positions of a 25-man squad: 3 goalkeepers, 8 defenders, 8 midfielders and 6 forwards,
    /// with the formation's own positions covered twice before anything else is added.
    static func squadPositions(for formation: Formation) -> [(position: Position, firstChoice: Bool)] {
        var result: [(Position, Bool)] = [(.gk, true), (.gk, false), (.gk, false)]
        let slots = formation.slots.map(\.position)
        let plan: [(PitchLine, Int, [Position])] = [
            (.defence, 8, [.cb, .lb, .rb, .cb]),
            (.midfield, 8, [.cm, .dm, .am, .lm, .rm, .cm]),
            (.attack, 6, [.st, .lw, .rw, .st]),
        ]
        for (line, size, fillers) in plan {
            let wanted = slots.filter { $0.line == line }
            var chosen: [(Position, Bool)] = wanted.prefix(size).map { ($0, true) }
            var cover: [Position] = []
            for position in wanted where !cover.contains(position) { cover.append(position) }
            for position in cover where chosen.count < size { chosen.append((position, false)) }
            var next = 0
            while chosen.count < size {
                chosen.append((fillers[next % fillers.count], false))
                next += 1
            }
            result += chosen
        }
        return result
    }

    private mutating func buildSquad(clubIndex: Int, rng: inout SeededRandom) {
        let club = clubs[clubIndex]
        let level = Economy.squadLevel(reputation: club.reputation)
        let positions = WorldGenerator.squadPositions(for: club.tactic.formation)
        let firstChoices = positions.indices.filter { positions[$0].firstChoice }
        let reserves = positions.indices.filter { !positions[$0].firstChoice }

        var stars: Set<Int> = []
        var starPool = firstChoices
        rng.shuffle(&starPool)
        for index in starPool.prefix(rng.int(2...3)) { stars.insert(index) }
        var prospects: Set<Int> = [2]
        var prospectPool = reserves.filter { positions[$0].position != .gk }
        rng.shuffle(&prospectPool)
        for index in prospectPool.prefix(4) { prospects.insert(index) }

        var wages = 0
        for (index, entry) in positions.enumerated() {
            let role: SquadRole
            let age: Int
            var target: Double
            if prospects.contains(index) {
                role = .prospect
                age = rng.int(17...20)
                target = level - 8 - Double(21 - age) * 1.4 + rng.gaussian() * 2.5
            } else if entry.firstChoice {
                role = .starter
                age = clamp(Int((27 + rng.gaussian() * 3.3).rounded()), 21, 34)
                target = level + rng.gaussian() * 2.4 + (stars.contains(index) ? rng.double(4.5, 8.5) : 0)
            } else {
                role = .rotation
                let band = rng.unit()
                age = band < 0.45 ? rng.int(20...24) : (band < 0.78 ? rng.int(25...30) : rng.int(31...36))
                target = level - 5 + rng.gaussian() * 2.4
            }
            let nation = nationality(hostLeague: club.league, rng: &rng)
            // Players signed from abroad are there because they are worth the trouble.
            if nation.id != club.league { target += 2.5 }
            let player = PlayerFactory.make(id: nextPlayerID, name: names.next(nation: nation, rng: &rng), nation: nation,
                                            age: age, position: entry.position, overall: Int(target.rounded()),
                                            clubID: club.id, reputation: club.reputation,
                                            seasonYear: World.firstSeasonYear, role: role, rng: &rng)
            nextPlayerID += 1
            wages += player.weeklyWage
            players.append(player)
        }
        clubs[clubIndex].wageBudget = max(Economy.wageBudget(reputation: club.reputation), wages * 108 / 100)
    }

    /// Most of a squad is local; the rest comes from all over, the twelve nations without a league included.
    private func nationality(hostLeague: Int, rng: inout SeededRandom) -> Nation {
        let roll = rng.unit()
        if roll < 0.6 { return Nations.all[hostLeague] }
        if roll < 0.65 {
            let others = (0..<World.leagueCount).filter { $0 != hostLeague }
            return Nations.all[rng.pick(others)]
        }
        return Nations.all[rng.int(World.leagueCount...(Nations.count - 1))]
    }

    /// The first-choice goalkeeper wears 1, the eleven get the classic numbers of their positions where free.
    private func assignNumbers(clubID: Int, in world: inout World) {
        guard let club = world.club(clubID) else { return }
        var rng = root.fork(UInt64(9_000 + clubID))
        var taken: Set<Int> = []
        var numbers: [Int: Int] = [:]
        let slots = club.tactic.formation.slots
        for (slot, id) in club.lineup.enumerated() {
            let wanted = slot == 0 ? [1] : WorldGenerator.classicNumbers(for: slots[slot].position)
            let number = wanted.first { !taken.contains($0) } ?? (2...11).first { !taken.contains($0) } ?? 0
            numbers[id] = number
            taken.insert(number)
        }
        var spare = Array(12...39)
        rng.shuffle(&spare)
        for id in world.playerIDs(of: clubID) where numbers[id] == nil {
            let isKeeper = world.player(id)?.position == .gk
            let number = (isKeeper ? [12, 13, 22, 31].first { !taken.contains($0) } : nil)
                ?? spare.first { !taken.contains($0) } ?? 99
            numbers[id] = number
            taken.insert(number)
        }
        for id in world.playerIDs(of: clubID) {
            if let number = numbers[id] { world.updatePlayer(id) { $0.number = number } }
        }
    }

    static func classicNumbers(for position: Position) -> [Int] {
        switch position {
        case .gk: return [1]
        case .rb: return [2]
        case .lb: return [3]
        case .cb: return [4, 5, 6]
        case .dm: return [6, 8, 4]
        case .cm: return [8, 6, 10]
        case .am: return [10, 8]
        case .rm, .rw: return [7, 11]
        case .lm, .lw: return [11, 7]
        case .st: return [9, 10, 11]
        }
    }
}

/// Chooses kit colours so that a league is varied and an away kit always settles a clash.
struct KitDesigner {
    static let palette: [RGB] = [
        RGB(0xDD7400), RGB(0xB91C1C), RGB(0x1D4ED8), RGB(0x15803D), RGB(0xFCBB00), RGB(0xF7F3EA), RGB(0x0A0A0F),
        RGB(0x6D28D9), RGB(0x0EA5E9), RGB(0x7C2D12), RGB(0x1E3A8A), RGB(0x0F766E), RGB(0xDB2777), RGB(0x84CC16),
        RGB(0x7F1D1D), RGB(0x64748B), RGB(0xEA580C), RGB(0x14532D),
    ]
    /// Two kits further apart than this cannot both clash with the same third kit.
    static let awayDistance = 0.46

    private var uses = Array(repeating: 0, count: KitDesigner.palette.count)

    mutating func design(rng: inout SeededRandom) -> (home: Kit, away: Kit, accent: RGB) {
        let palette = KitDesigner.palette
        let least = uses.min() ?? 0
        let fresh = palette.indices.filter { uses[$0] == least }
        let primaryIndex = rng.pick(fresh)
        uses[primaryIndex] += 1
        let primary = palette[primaryIndex]

        let contrasting = palette.filter { $0.distance(to: primary) >= 0.3 }
        let secondary = rng.pick(contrasting)
        let pattern = KitPattern.allCases[rng.weightedIndex([0.4, 0.22, 0.14, 0.08, 0.16])]
        let shorts = rng.pick([secondary, primary, RGB(0xF7F3EA), RGB(0x0A0A0F)])
        let home = Kit(pattern: pattern, primary: primary, secondary: secondary, shorts: shorts,
                       socks: rng.chance(0.6) ? primary : secondary)

        let white = RGB(0xF7F3EA), black = RGB(0x0A0A0F)
        var awayOptions = palette.filter { $0.distance(to: primary) >= KitDesigner.awayDistance }
        if awayOptions.isEmpty {
            awayOptions = [white.distance(to: primary) >= black.distance(to: primary) ? white : black]
        }
        let awayPrimary = rng.pick(awayOptions)
        let awaySecondary = awayPrimary.distance(to: primary) >= 0.3 && rng.chance(0.5)
            ? primary : rng.pick(palette.filter { $0.distance(to: awayPrimary) >= 0.3 })
        let away = Kit(pattern: KitPattern.allCases[rng.weightedIndex([0.55, 0.12, 0.1, 0.05, 0.18])],
                       primary: awayPrimary, secondary: awaySecondary,
                       shorts: rng.chance(0.5) ? awayPrimary : awaySecondary, socks: awayPrimary)

        let accents = [RGB(0xFCBB00), white, black].filter { $0.distance(to: primary) >= 0.25 && $0.distance(to: secondary) >= 0.2 }
        return (home, away, accents.first ?? white)
    }
}
