import Foundation

/// Where a scout is sent: the clubs of one league, or the footballers of one nation wherever they play.
struct ScoutingScope: Codable, Hashable {
    enum Kind: String, Codable {
        case league, nation
    }

    var kind: Kind
    /// League index or nation id.
    var index: Int

    static func league(_ index: Int) -> ScoutingScope { ScoutingScope(kind: .league, index: index) }
    static func nation(_ id: Int) -> ScoutingScope { ScoutingScope(kind: .nation, index: id) }

    init(kind: Kind, index: Int) {
        self.kind = kind
        self.index = index
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = try c.value(.kind, .league)
        index = try c.value(.index, 0)
    }
}

struct ScoutAssignment: Codable, Hashable {
    var scope: ScoutingScope
    /// Line of the pitch to look at, nil for any.
    var line: PitchLine?
    var daysLeft: Int
    /// A scout on a standing order starts again when the report is in.
    var repeats: Bool

    init(scope: ScoutingScope, line: PitchLine?, daysLeft: Int, repeats: Bool) {
        self.scope = scope
        self.line = line
        self.daysLeft = daysLeft
        self.repeats = repeats
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        scope = try c.value(.scope, .league(0))
        line = try c.decodeIfPresent(PitchLine.self, forKey: .line)
        daysLeft = try c.value(.daysLeft, 0)
        repeats = try c.value(.repeats, false)
    }
}

struct Scout: Codable, Hashable, Identifiable {
    var id: Int
    var firstName: String
    var lastName: String
    /// 1...3. Better scouts work faster and bring back more names.
    var ability: Int
    var assignment: ScoutAssignment?

    var fullName: String { "\(firstName) \(lastName)" }

    init(id: Int, firstName: String, lastName: String, ability: Int) {
        self.id = id
        self.firstName = firstName
        self.lastName = lastName
        self.ability = ability
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, 0)
        firstName = try c.value(.firstName, "")
        lastName = try c.value(.lastName, "")
        ability = try c.value(.ability, 1)
        assignment = try c.decodeIfPresent(ScoutAssignment.self, forKey: .assignment)
    }
}

struct ScoutReport: Codable, Hashable, Identifiable {
    var id: Int
    var scoutID: Int
    var seasonYear: Int
    var day: Int
    var scope: ScoutingScope
    var playerIDs: [Int]

    init(id: Int, scoutID: Int, seasonYear: Int, day: Int, scope: ScoutingScope, playerIDs: [Int]) {
        self.id = id
        self.scoutID = scoutID
        self.seasonYear = seasonYear
        self.day = day
        self.scope = scope
        self.playerIDs = playerIDs
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.value(.id, 0)
        scoutID = try c.value(.scoutID, 0)
        seasonYear = try c.value(.seasonYear, World.firstSeasonYear)
        day = try c.value(.day, 0)
        scope = try c.value(.scope, .league(0))
        playerIDs = try c.value(.playerIDs, [])
    }
}

struct Scouting: Codable, Hashable {
    static let maximumScouts = 3
    static let reportLimit = 40

    var scouts: [Scout] = []
    /// How well each player is known, by id: 1...3. Players that are missing are unknown.
    var knowledge: [Int: Int] = [:]
    var reports: [ScoutReport] = []
    var nextID = 1

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        scouts = try c.value(.scouts, [])
        knowledge = try c.value(.knowledge, [:])
        reports = try c.value(.reports, [])
        nextID = try c.value(.nextID, (scouts.map(\.id) + reports.map(\.id)).max().map { $0 + 1 } ?? 1)
    }
}

extension ManagerCareer {
    // MARK: Staff

    mutating func makeScout() -> Scout {
        // Scouts are named from the pools of the club's country; the draw depends only on the seed and their number.
        var rng = SeededRandom(seed: seed ^ 0x5C0_07).fork(UInt64(scouting.nextID))
        var names = NameGenerator()
        let nation = Nations.all[club.league % Nations.count]
        let name = names.next(nation: nation, rng: &rng)
        scouting.nextID += 1
        return Scout(id: scouting.nextID - 1, firstName: name.first, lastName: name.last, ability: rng.int(1...3))
    }

    /// What taking on one more scout costs today.
    var scoutHiringCost: Int { Economy.scale(reputation: club.reputation) / 40 }

    /// Hires a scout, up to three. Returns nil when the staff is full or the club cannot pay.
    @discardableResult
    mutating func hireScout() -> Scout? {
        guard status == .employed, scouting.scouts.count < Scouting.maximumScouts, club.balance >= scoutHiringCost else { return nil }
        let cost = scoutHiringCost
        let scout = makeScout()
        scouting.scouts.append(scout)
        world.updateClub(clubID) { $0.balance -= cost }
        return scout
    }

    mutating func dismissScout(_ scoutID: Int) {
        scouting.scouts.removeAll { $0.id == scoutID }
    }

    static func assignmentDays(ability: Int) -> Int { 16 - 2 * clamp(ability, 1, 3) }

    /// Sends a scout out. The report arrives when the days are up.
    @discardableResult
    mutating func assignScout(_ scoutID: Int, to scope: ScoutingScope, line: PitchLine? = nil, repeats: Bool = true) -> Bool {
        guard let i = scouting.scouts.firstIndex(where: { $0.id == scoutID }) else { return false }
        switch scope.kind {
        case .league: guard world.leagues.indices.contains(scope.index) else { return false }
        case .nation: guard world.nation(scope.index) != nil else { return false }
        }
        let days = ManagerCareer.assignmentDays(ability: scouting.scouts[i].ability)
        scouting.scouts[i].assignment = ScoutAssignment(scope: scope, line: line, daysLeft: days, repeats: repeats)
        return true
    }

    mutating func recallScout(_ scoutID: Int) {
        guard let i = scouting.scouts.firstIndex(where: { $0.id == scoutID }) else { return }
        scouting.scouts[i].assignment = nil
    }

    mutating func runScoutingDay() {
        for i in scouting.scouts.indices {
            guard var assignment = scouting.scouts[i].assignment else { continue }
            assignment.daysLeft -= 1
            if assignment.daysLeft > 0 {
                scouting.scouts[i].assignment = assignment
                continue
            }
            let scout = scouting.scouts[i]
            fileReport(from: scout, assignment: assignment)
            if assignment.repeats {
                assignment.daysLeft = ManagerCareer.assignmentDays(ability: scout.ability)
                scouting.scouts[i].assignment = assignment
            } else {
                scouting.scouts[i].assignment = nil
            }
        }
    }

    private mutating func fileReport(from scout: Scout, assignment: ScoutAssignment) {
        let scope = assignment.scope
        var pool: [Player]
        switch scope.kind {
        case .league:
            pool = world.clubs(inLeague: scope.index).filter { $0.id != clubID }.flatMap { world.players(of: $0.id) }
        case .nation:
            pool = world.players.filter { $0.nation == scope.index && $0.clubID != clubID }
        }
        if let line = assignment.line { pool = pool.filter { $0.position.line == line } }
        pool = pool.filter { knowledgeLevel(of: $0.id) < 3 }
        guard !pool.isEmpty else { return }

        // A scout looks first at who could play for the club, and returns to players already on file.
        let level = Economy.squadLevel(reputation: club.reputation)
        var weights: [Double] = pool.map { p in
            let fit = 1 / (1 + abs(Double(p.overall) - (level + 2)) / 4)
            let young = p.age <= 23 ? 1.5 : (p.age >= 31 ? 0.5 : 1)
            let onFile = scouting.knowledge[p.id] != nil ? 2.5 : 1
            return fit * young * onFile
        }
        var chosen: [Int] = []
        let count = min(pool.count, 5 + scout.ability)
        for _ in 0..<count {
            let pick = random.weightedIndex(weights)
            guard weights[pick] > 0 else { break }
            weights[pick] = 0
            chosen.append(pool[pick].id)
        }
        for id in chosen { scouting.knowledge[id] = min(3, (scouting.knowledge[id] ?? 0) + 1) }

        let report = ScoutReport(id: scouting.nextID, scoutID: scout.id, seasonYear: season.year, day: season.day,
                                 scope: scope, playerIDs: chosen)
        scouting.nextID += 1
        scouting.reports.insert(report, at: 0)
        if scouting.reports.count > Scouting.reportLimit { scouting.reports.removeLast(scouting.reports.count - Scouting.reportLimit) }
        let place = scope.kind == .league ? (world.leagues.indices.contains(scope.index) ? world.leagues[scope.index].name : "")
            : (world.nation(scope.index)?.name ?? "")
        post(.scouting, title: "mc.inbox.scout.report.title", body: "mc.inbox.scout.report.body",
             [scout.fullName, place, String(chosen.count)], action: InboxAction(.scoutReport, report.id))
    }

    // MARK: What the manager may see

    /// 0: name, age and position only. 1: attributes within sixteen points. 2: within six, and a range
    /// for the potential. 3: everything. The manager's own players are always fully known.
    func knowledgeLevel(of playerID: Int) -> Int {
        if let p = world.player(playerID), p.clubID == clubID { return 3 }
        if academy.contains(where: { $0.id == playerID }) { return 2 }
        return clamp(scouting.knowledge[playerID] ?? 0, 0, 3)
    }

    /// A number in 0...limit that is always the same for this player and purpose, and tells nothing about him.
    private func blur(_ playerID: Int, _ salt: UInt64, limit: Int) -> Int {
        var rng = SeededRandom(seed: seed ^ (UInt64(truncatingIfNeeded: playerID) &* 0x9E37_79B9) ^ (salt &* 0xC2B2_AE3D_27D4_EB4F))
        return rng.int(0...limit)
    }

    /// The band each attribute is known to lie in. Nil when nothing is known beyond name, age and position.
    /// A better report always gives a band inside the previous one.
    func knownAttributes(for playerID: Int) -> (low: Attributes, high: Attributes)? {
        guard let p = world.player(playerID) ?? academy.first(where: { $0.id == playerID }) else { return nil }
        let level = knowledgeLevel(of: playerID)
        guard level > 0 else { return nil }
        if level >= 3 { return (p.attributes, p.attributes) }
        var low = p.attributes
        var high = p.attributes
        for (index, key) in Attributes.Key.allCases.enumerated() {
            let value = p.attributes[key]
            let wide = blur(playerID, UInt64(index + 1), limit: 16)
            let below = level == 1 ? wide : wide * 6 / 16
            let width = level == 1 ? 16 : 6
            low[key] = clamp(value - below, 1, 99)
            high[key] = clamp(value - below + width, 1, 99)
        }
        return (low, high)
    }

    /// The band the overall rating is known to lie in, from `knownAttributes`.
    func knownOverall(for playerID: Int) -> ClosedRange<Int>? {
        guard let p = world.player(playerID) ?? academy.first(where: { $0.id == playerID }),
              let band = knownAttributes(for: playerID) else { return nil }
        return band.low.overall(for: p.position)...band.high.overall(for: p.position)
    }

    /// The band the potential is known to lie in: nil below level 2, exact at level 3.
    func knownPotential(for playerID: Int) -> ClosedRange<Int>? {
        guard let p = world.player(playerID) ?? academy.first(where: { $0.id == playerID }) else { return nil }
        let level = knowledgeLevel(of: playerID)
        guard level >= 2 else { return nil }
        if level >= 3 { return p.potential...p.potential }
        let below = blur(playerID, 99, limit: 10)
        return clamp(p.potential - below, 1, 99)...clamp(p.potential - below + 10, 1, 99)
    }
}
