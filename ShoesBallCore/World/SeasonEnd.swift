import Foundation

extension SeasonRunner {
    static let squadTargets: [(line: PitchLine, count: Int)] = [(.goalkeeper, 3), (.defence, 8), (.midfield, 8), (.attack, 6)]
    static let squadTarget = 25
    static let squadMaximum = 27
    static let youthPerClub = 2

    /// Closes the season: prizes and honours, promotion and relegation, awards, money, ageing,
    /// retirements, contracts and the youth intake. The world is left in the following season's year;
    /// build its competitions with `world.makeSeason()`.
    ///
    /// Clubs in `userClubs` are left to their manager: no renewals, releases or signings are made for them.
    /// Players in `protectedPlayers` are never retired or released (a user's own footballer, for instance).
    @discardableResult
    static func endSeason(world: inout World, season: SeasonState, userClubs: Set<Int> = [],
                          protectedPlayers: Set<Int> = []) -> SeasonSummary {
        var summary = SeasonSummary(year: season.year)
        var rng = SeededRandom(seed: season.seed ^ 0x5EA5_0E0D)

        var positions: [Int: (division: Int, position: Int)] = [:]
        for league in world.leagues.indices {
            var entry = LeagueSeasonSummary(league: league)
            for division in 0..<World.divisionsPerLeague {
                let table = season.competition(.division(league: league, division: division))?.table() ?? []
                entry.finalTables.append(table.map(\.teamID))
                for (position, row) in table.enumerated() { positions[row.teamID] = (division, position) }
            }
            if entry.finalTables.count == 2, entry.finalTables.allSatisfy({ $0.count >= 4 }) {
                entry.championID = entry.finalTables[0][0]
                entry.secondDivisionChampionID = entry.finalTables[1][0]
                entry.promoted = Array(entry.finalTables[1].prefix(2))
                entry.relegated = Array(entry.finalTables[0].suffix(2))
            }
            entry.cupWinnerID = season.competition(.cup(league: league))?.championID ?? -1
            awards(for: &entry, world: world)
            summary.leagues.append(entry)
        }
        summary.continentalWinnerID = season.competition(.continental)?.championID ?? -1
        summary.nationsCupWinnerID = season.competition(.nations)?.championID ?? -1

        recordHonours(summary, world: &world)
        settleMoney(summary, positions: positions, world: &world)
        updateReputations(positions: positions, world: &world)
        world.continentalEntrants = summary.leagues.flatMap { $0.finalTables.first?.prefix(4) ?? [] }
        for entry in summary.leagues {
            for id in entry.promoted { world.updateClub(id) { $0.division = 0 } }
            for id in entry.relegated { world.updateClub(id) { $0.division = 1 } }
        }

        world.seasonYear = season.year + 1
        developPlayers(world: &world, seed: season.seed)
        retirePlayers(world: &world, protected: protectedPlayers, summary: &summary, rng: &rng)
        settleContracts(world: &world, userClubs: userClubs, protected: protectedPlayers, summary: &summary, rng: &rng)
        var names = NameGenerator(existing: world.players)
        for club in world.clubs where !userClubs.contains(club.id) {
            summary.youthIntakeIDs += rebuildSquad(clubID: club.id, world: &world, protected: protectedPlayers, names: &names, rng: &rng)
        }
        clearFreeAgents(world: &world, protected: protectedPlayers)
        startAfresh(world: &world, userClubs: userClubs)
        world.history.append(summary)
        return summary
    }

    // MARK: Prizes

    private static func awards(for entry: inout LeagueSeasonSummary, world: World) {
        let players = world.clubs(inLeague: entry.league).flatMap { world.players(of: $0.id) }
        func award(_ p: Player, _ value: Double) -> SeasonAward {
            SeasonAward(playerID: p.id, playerName: p.fullName, clubID: p.clubID, value: value)
        }
        if let scorer = players.filter({ $0.season.goals > 0 })
            .max(by: { ($0.season.goals, -$0.season.appearances, -$0.id) < ($1.season.goals, -$1.season.appearances, -$1.id) }) {
            entry.topScorer = award(scorer, Double(scorer.season.goals))
        }
        func best(_ candidates: [Player]) -> SeasonAward? {
            candidates.max { ($0.season.averageRating, -$0.id) < ($1.season.averageRating, -$1.id) }
                .map { award($0, ($0.season.averageRating * 100).rounded() / 100) }
        }
        entry.bestPlayer = best(players.filter { $0.season.appearances >= 15 })
        entry.bestYoungPlayer = best(players.filter { $0.age <= 21 && $0.season.appearances >= 8 })
    }

    private static func recordHonours(_ summary: SeasonSummary, world: inout World) {
        func add(_ kind: HonourKind, _ holder: Int, _ slot: SeasonSlot) {
            guard holder >= 0 else { return }
            world.honours.append(Honour(year: summary.year, kind: kind, holderID: holder, competition: world.competitionName(slot)))
        }
        for entry in summary.leagues {
            add(.leagueTitle, entry.championID, .division(league: entry.league, division: 0))
            add(.secondDivisionTitle, entry.secondDivisionChampionID, .division(league: entry.league, division: 1))
            for id in entry.promoted { add(.promotion, id, .division(league: entry.league, division: 1)) }
            add(.cup, entry.cupWinnerID, .cup(league: entry.league))
        }
        add(.continental, summary.continentalWinnerID, .continental)
        add(.nationsCup, summary.nationsCupWinnerID, .nations)
    }

    private static func settleMoney(_ summary: SeasonSummary, positions: [Int: (division: Int, position: Int)], world: inout World) {
        let cupWinners = Set(summary.leagues.map(\.cupWinnerID))
        for club in world.clubs {
            var prize = 0
            if let place = positions[club.id] {
                prize += Economy.leaguePrize(position: place.position, division: place.division, reputation: club.reputation)
            }
            let unit = Economy.scale(reputation: club.reputation)
            if cupWinners.contains(club.id) { prize += unit / 5 }
            if club.id == summary.continentalWinnerID { prize += unit / 2 }
            world.updateClub(club.id) { $0.balance += prize }
        }
    }

    /// Reputation follows results slowly: a couple of points a season at most.
    private static func updateReputations(positions: [Int: (division: Int, position: Int)], world: inout World) {
        for club in world.clubs {
            guard let place = positions[club.id] else { continue }
            let t = Double(place.position) / Double(World.clubsPerDivision - 1)
            let deserved = place.division == 0 ? lerp(88, 55, t) : lerp(60, 32, t)
            let step = clamp(Int(((deserved - Double(club.reputation)) * 0.15).rounded()), -2, 2)
            world.updateClub(club.id) { $0.reputation = clamp($0.reputation + step, 1, 100) }
        }
    }

    // MARK: Players

    /// One more year for everybody: the young grow towards their ceiling, faster when they played,
    /// and legs start to go after 31.
    private static func developPlayers(world: inout World, seed: UInt64) {
        let base = SeededRandom(seed: seed ^ 0xDE7E_10)
        world.updateAllPlayers { p in
            var rng = base.fork(UInt64(p.id))
            let overall = p.overall
            let rate: Double
            switch p.age {
            case ..<21: rate = 0.34
            case 21...23: rate = 0.26
            case 24...26: rate = 0.16
            case 27...29: rate = 0.08
            default: rate = 0
            }
            if rate > 0 && p.potential > overall {
                let minutes = 0.7 + 0.6 * min(1, Double(p.season.appearances) / 25)
                let gain = min(p.potential - overall, Int(Double(p.potential - overall) * rate * minutes + rng.unit()))
                if gain > 0 { grow(&p, by: gain, rng: &rng) }
            }
            if p.age >= 31 { decline(&p, rng: &rng) }
            p.age += 1
            if p.age >= 30 { p.potential = p.overall }
            p.potential = max(p.potential, p.overall)
        }
    }

    private static func grow(_ p: inout Player, by gain: Int, rng: inout SeededRandom) {
        let target = p.overall + gain
        let weighted = Set(Attributes.weights(for: p.position).map { $0.0 })
        let keys = p.position == .gk ? Attributes.Key.allCases : Attributes.Key.outfield
        for key in keys {
            let step = weighted.contains(key) ? gain + rng.int(-1...1) : (gain + rng.int(0...1)) / 2
            p.attributes[key] = p.attributes[key] + max(0, step)
        }
        PlayerFactory.settle(&p.attributes, position: p.position, target: target)
    }

    private static func decline(_ p: inout Player, rng: inout SeededRandom) {
        // Goalkeepers last about three years longer than everyone else.
        let age = p.position == .gk ? p.age - 3 : p.age
        guard age >= 31 else { return }
        let heavy = age >= 34
        // In declaration order: a set is walked in a different order on every launch, and the draws must not be.
        for key in Attributes.Key.allCases where Attributes.Key.physical.contains(key) {
            p.attributes[key] = p.attributes[key] - rng.int(heavy ? 2...4 : 1...3)
        }
        if p.position == .gk {
            p.attributes[.reflexes] = p.attributes.reflexes - rng.int(heavy ? 1...3 : 0...2)
            p.attributes[.rushing] = p.attributes.rushing - rng.int(0...2)
        }
        if age >= 33 {
            for (key, _) in Attributes.weights(for: p.position) where !Attributes.Key.physical.contains(key) {
                p.attributes[key] = p.attributes[key] - rng.int(0...2)
            }
        }
    }

    private static func retirePlayers(world: inout World, protected: Set<Int>, summary: inout SeasonSummary, rng: inout SeededRandom) {
        var leaving: Set<Int> = []
        for p in world.players where !protected.contains(p.id) {
            let age = p.position == .gk ? p.age - 2 : p.age
            var chance = 0.0
            if age >= 38 {
                chance = 1
            } else if age >= 34 {
                chance = 0.28 + Double(age - 34) * 0.2
            } else if age >= 32 {
                chance = 0.04
            }
            if chance > 0 && chance < 1 {
                let level = world.club(p.clubID).map { Economy.squadLevel(reputation: $0.reputation) } ?? 99
                if Double(p.overall) < level - 6 { chance += 0.25 }
                if p.clubID < 0 { chance += 0.4 }
            }
            if chance > 0 && rng.chance(chance) {
                leaving.insert(p.id)
                summary.retiredPlayerNames.append(p.fullName)
            }
        }
        world.removePlayers(leaving)
    }

    /// Clubs run by the game renew whoever still earns a place and let the rest go.
    private static func settleContracts(world: inout World, userClubs: Set<Int>, protected: Set<Int>,
                                        summary: inout SeasonSummary, rng: inout SeededRandom) {
        let year = world.seasonYear
        for club in world.clubs {
            let squad = world.players(of: club.id)
            let expiring = squad.filter { $0.contractEndYear <= year }
            guard !expiring.isEmpty else { continue }
            if userClubs.contains(club.id) {
                summary.expiredUserContracts += expiring.map(\.id)
                continue
            }
            let ranked = squad.sorted { ($0.overall, -$0.id) > ($1.overall, -$1.id) }.map(\.id)
            let level = Economy.squadLevel(reputation: club.reputation)
            for p in expiring {
                let rank = ranked.firstIndex(of: p.id) ?? ranked.count
                let promising = p.age <= 23 && Double(p.potential) >= level - 2
                let wanted = (rank < 19 || promising) && (p.age < 35 || rank < 11)
                if wanted || protected.contains(p.id) {
                    let years = p.age >= 32 ? 1 : (p.age >= 29 ? rng.int(1...2) : rng.int(2...4))
                    let wage = Economy.weeklyWage(overall: p.overall, age: p.age, reputation: club.reputation,
                                                  variation: rng.double(0.9, 1.15))
                    world.updatePlayer(p.id) {
                        $0.contractEndYear = year + years
                        $0.weeklyWage = max(wage, $0.weeklyWage * 9 / 10)
                        $0.releaseClause = Economy.releaseClause(value: Economy.marketValue(of: $0, seasonYear: year),
                                                                 reputation: club.reputation)
                    }
                } else {
                    world.release(playerID: p.id)
                }
            }
        }
    }

    // MARK: Squads

    /// Brings a club back to a full, balanced squad: the academy's graduates join, gaps are filled
    /// from the free agents or from below, and the surplus is released. Returns the ids of the new players.
    @discardableResult
    static func rebuildSquad(clubID: Int, world: inout World, protected: Set<Int> = [], names: inout NameGenerator,
                             rng: inout SeededRandom) -> [Int] {
        guard let club = world.club(clubID) else { return [] }
        var created: [Int] = []
        func count(_ line: PitchLine) -> Int {
            world.players(of: clubID).filter { $0.position.line == line }.count
        }
        for _ in 0..<youthPerClub {
            let line = squadTargets.min { Double(count($0.line)) / Double($0.count) < Double(count($1.line)) / Double($1.count) }?.line ?? .midfield
            created.append(addYouth(to: club, line: line, world: &world, names: &names, rng: &rng))
        }
        for target in squadTargets {
            var missing = target.count - count(target.line)
            while missing > 0 {
                if !sign(freeAgentFor: club, line: target.line, world: &world, rng: &rng) {
                    created.append(rng.chance(0.5)
                                   ? addYouth(to: club, line: target.line, world: &world, names: &names, rng: &rng)
                                   : addRecruit(to: club, line: target.line, world: &world, names: &names, rng: &rng))
                }
                missing -= 1
            }
        }
        trim(clubID: clubID, world: &world, protected: protected)
        return created.filter { world.player($0)?.clubID == clubID }
    }

    private static func position(in line: PitchLine, for club: Club, world: World, rng: inout SeededRandom) -> Position {
        guard line != .goalkeeper else { return .gk }
        // The position of that line the squad is shortest of, counting what the formation asks for.
        let wanted = club.tactic.formation.slots.map(\.position).filter { $0.line == line }
        let options = Position.allCases.filter { $0.line == line }
        let squad = world.players(of: club.id)
        func need(_ position: Position) -> Double {
            let have = Double(squad.filter { $0.position == position }.count)
            let asked = Double(wanted.filter { $0 == position }.count)
            return (asked * 2 + 0.5) - have
        }
        let best = options.map(need).max() ?? 0
        return rng.pick(options.filter { need($0) >= best - 0.01 })
    }

    private static func nation(for club: Club, rng: inout SeededRandom) -> Nation {
        if rng.chance(0.62) { return Nations.all[club.league % Nations.count] }
        return Nations.all[rng.int(0...(Nations.count - 1))]
    }

    private static func addYouth(to club: Club, line: PitchLine, world: inout World, names: inout NameGenerator,
                                 rng: inout SeededRandom) -> Int {
        let age = rng.int(17...19)
        let level = Economy.squadLevel(reputation: club.reputation)
        let overall = Int((level - 15 + Double(age - 17) * 1.5 + rng.gaussian() * 3).rounded())
        return add(to: club, line: line, age: age, overall: overall, role: .prospect, world: &world, names: &names, rng: &rng)
    }

    /// A player in his twenties from outside the two divisions, good enough to make the squad.
    private static func addRecruit(to club: Club, line: PitchLine, world: inout World, names: inout NameGenerator,
                                   rng: inout SeededRandom) -> Int {
        let level = Economy.squadLevel(reputation: club.reputation)
        let overall = Int((level - 3 + rng.gaussian() * 2.5).rounded())
        return add(to: club, line: line, age: rng.int(21...27), overall: overall, role: .rotation, world: &world, names: &names, rng: &rng)
    }

    private static func add(to club: Club, line: PitchLine, age: Int, overall: Int, role: SquadRole, world: inout World,
                            names: inout NameGenerator, rng: inout SeededRandom) -> Int {
        let nation = nation(for: club, rng: &rng)
        let position = position(in: line, for: club, world: world, rng: &rng)
        var player = PlayerFactory.make(id: world.nextPlayerID, name: names.next(nation: nation, rng: &rng), nation: nation,
                                        age: age, position: position, overall: overall, clubID: club.id,
                                        reputation: club.reputation, seasonYear: world.seasonYear, role: role, rng: &rng)
        player.number = world.freeNumber(in: club.id, preferred: 0)
        return world.addPlayer(player)
    }

    private static func sign(freeAgentFor club: Club, line: PitchLine, world: inout World, rng: inout SeededRandom) -> Bool {
        let level = Economy.squadLevel(reputation: club.reputation)
        let candidates = world.freeAgents.filter {
            $0.position.line == line && $0.age <= 31 && Double($0.overall) >= level - 6 && Double($0.overall) <= level + 5
        }
        guard let best = candidates.max(by: { ($0.overall, -$0.id) < ($1.overall, -$1.id) }) else { return false }
        let wage = Economy.weeklyWage(overall: best.overall, age: best.age, reputation: club.reputation, variation: rng.double(0.9, 1.1))
        world.transfer(playerID: best.id, to: club.id, fee: 0, wage: wage, years: best.age >= 29 ? 1 : 2)
        return true
    }

    /// Releases the weakest players of the lines that are over strength until the squad fits.
    private static func trim(clubID: Int, world: inout World, protected: Set<Int>) {
        while world.playerIDs(of: clubID).count > squadMaximum {
            let squad = world.players(of: clubID)
            func surplus(_ line: PitchLine) -> Int {
                squad.filter { $0.position.line == line }.count - (squadTargets.first { $0.line == line }?.count ?? 0)
            }
            // A young player is judged on what he may become.
            func worth(_ p: Player) -> Int { p.age <= 22 ? (p.overall + p.potential) / 2 : p.overall }
            let candidates = squad.filter { !protected.contains($0.id) && surplus($0.position.line) > 0 }
            guard let weakest = candidates.min(by: { (worth($0), $0.id) < (worth($1), $1.id) }) else { return }
            world.release(playerID: weakest.id)
        }
    }

    /// Free agents nobody wanted for a whole season, and those past their best, leave the game.
    private static func clearFreeAgents(world: inout World, protected: Set<Int>) {
        let year = world.seasonYear
        let gone = world.freeAgents.filter {
            !protected.contains($0.id) && ($0.age >= 33 || $0.overall < 50 || $0.contractEndYear < year)
        }
        world.removePlayers(Set(gone.map(\.id)))
    }

    /// Clean slate for the new season: tallies move to the career totals, bans and bookings are wiped,
    /// everybody is rested, and budgets and squad roles are set again.
    private static func startAfresh(world: inout World, userClubs: Set<Int>) {
        world.updateAllPlayers { p in
            p.career.add(p.season)
            p.season = SeasonTally()
            p.yellowsAccumulated = 0
            p.suspendedMatches = 0
            p.injuryDays = max(0, p.injuryDays - 65)
            p.fitness = 100
            p.form = (p.form + 50) / 2
            p.morale = (p.morale + 70) / 2
        }
        for club in world.clubs {
            let squad = world.players(of: club.id)
            let wages = squad.reduce(0) { $0 + $1.weeklyWage }
            let bounds = Economy.balanceBounds(reputation: club.reputation)
            world.updateClub(club.id) {
                $0.balance = clamp($0.balance, bounds.lowerBound, bounds.upperBound)
                $0.transferBudget = Economy.transferBudget(balance: $0.balance, reputation: $0.reputation)
                $0.wageBudget = max(Economy.wageBudget(reputation: $0.reputation), wages * 105 / 100)
            }
            guard !userClubs.contains(club.id) else { continue }
            let ranked = squad.sorted { ($0.overall, -$0.id) > ($1.overall, -$1.id) }
            for (rank, p) in ranked.enumerated() {
                let role: SquadRole = rank < 11 ? .starter : (p.age <= 21 ? .prospect : .rotation)
                if role != p.role { world.updatePlayer(p.id) { $0.role = role } }
            }
            world.autoSelectLineup(clubID: club.id)
            // The shirt of a goalkeeper who left goes to the new first choice.
            if !squad.contains(where: { $0.number == 1 }), let keeper = world.club(club.id)?.lineup.first {
                world.updatePlayer(keeper) { $0.number = 1 }
            }
        }
    }
}
