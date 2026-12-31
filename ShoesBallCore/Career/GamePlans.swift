import Foundation

/// One of the manager's three ways of setting the team up: a tactic and who plays in it.
struct GamePlan: Codable, Hashable {
    /// Catalogue key of the default name. `customName` replaces it once the manager renames the plan.
    var nameKey: String
    var customName: String?
    var tactic: Tactic
    /// Eleven ids in formation slot order, then the bench.
    var lineup: [Int]
    var bench: [Int]

    init(nameKey: String, tactic: Tactic, lineup: [Int], bench: [Int]) {
        self.nameKey = nameKey
        self.tactic = tactic
        self.lineup = lineup
        self.bench = bench
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        nameKey = try c.value(.nameKey, "mc.plan.balanced")
        customName = try c.decodeIfPresent(String.self, forKey: .customName)
        tactic = try c.value(.tactic, Tactic())
        lineup = try c.value(.lineup, [])
        bench = try c.value(.bench, [])
    }
}

/// Player ids, -1 for "whoever is best on the day".
struct SetPieceTakers: Codable, Hashable {
    var penalties = -1
    var freeKicks = -1
    var cornersLeft = -1
    var cornersRight = -1
    var captain = -1

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        penalties = try c.value(.penalties, -1)
        freeKicks = try c.value(.freeKicks, -1)
        cornersLeft = try c.value(.cornersLeft, -1)
        cornersRight = try c.value(.cornersRight, -1)
        captain = try c.value(.captain, -1)
    }
}

extension ManagerCareer {
    static let planCount = 3

    /// Three starting plans around the club's own tactic: as it is, more careful and more daring.
    mutating func rebuildPlans() {
        let club = self.club
        let selection = club.lineup.count == 11 ? SquadSelection(lineup: club.lineup, bench: club.bench) : world.bestSelection(clubID: clubID)
        var careful = club.tactic
        careful.mentality = .defensive
        careful.lineDepth = max(20, careful.lineDepth - 15)
        careful.pressing = max(20, careful.pressing - 12)
        var daring = club.tactic
        daring.mentality = .attacking
        daring.lineDepth = min(85, daring.lineDepth + 12)
        daring.pressing = min(90, daring.pressing + 15)
        daring.tempo = min(90, daring.tempo + 10)
        plans = [
            GamePlan(nameKey: "mc.plan.balanced", tactic: club.tactic, lineup: selection.lineup, bench: selection.bench),
            GamePlan(nameKey: "mc.plan.careful", tactic: careful, lineup: selection.lineup, bench: selection.bench),
            GamePlan(nameKey: "mc.plan.daring", tactic: daring, lineup: selection.lineup, bench: selection.bench),
        ]
        activePlan = 0
    }

    var currentPlan: GamePlan {
        plans.indices.contains(activePlan) ? plans[activePlan] : GamePlan(nameKey: "mc.plan.balanced", tactic: club.tactic, lineup: [], bench: [])
    }

    mutating func setActivePlan(_ index: Int) {
        guard plans.indices.contains(index) else { return }
        activePlan = index
        syncClubWithActivePlan()
    }

    mutating func renamePlan(_ index: Int, to name: String) {
        guard plans.indices.contains(index) else { return }
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        plans[index].customName = trimmed.isEmpty ? nil : trimmed
    }

    mutating func setTactic(_ tactic: Tactic, plan index: Int) {
        guard plans.indices.contains(index) else { return }
        plans[index].tactic = tactic
        syncClubWithActivePlan()
    }

    /// Sets who plays in a plan. Ids that are not in the squad are dropped; nobody appears twice.
    mutating func setLineup(_ lineup: [Int], bench: [Int], plan index: Int) {
        guard plans.indices.contains(index) else { return }
        let own = Set(world.playerIDs(of: clubID))
        var seen: Set<Int> = []
        let eleven = lineup.prefix(11).filter { own.contains($0) && seen.insert($0).inserted }
        let seats = bench.filter { own.contains($0) && seen.insert($0).inserted }.prefix(SquadPicker.benchSize)
        plans[index].lineup = Array(eleven)
        plans[index].bench = Array(seats)
        syncClubWithActivePlan()
    }

    /// Lets the staff pick the best eleven and bench available for a plan's formation.
    mutating func autoPickLineup(plan index: Int) {
        guard plans.indices.contains(index) else { return }
        let selection = SquadPicker.select(from: squad, formation: plans[index].tactic.formation)
        plans[index].lineup = selection.lineup
        plans[index].bench = selection.bench
        syncClubWithActivePlan()
    }

    mutating func setSetPieceTakers(_ takers: SetPieceTakers) {
        setPieces = takers
    }

    /// The takers that will really be used: the manager's choices where those players are in the
    /// eleven, otherwise the best of those on the pitch.
    var effectiveSetPieceTakers: SetPieceTakers {
        let byID = Dictionary(uniqueKeysWithValues: squad.map { ($0.id, $0) })
        let eleven = world.matchTeam(for: clubID).starters
        let outfield = eleven.filter { $0.position != .gk }
        func choose(_ wanted: Int, _ score: (Player) -> Int) -> Int {
            if eleven.contains(where: { $0.id == wanted }) { return wanted }
            return outfield.max { (score($0), -$0.id) < (score($1), -$1.id) }?.id ?? -1
        }
        var takers = SetPieceTakers()
        takers.penalties = choose(setPieces.penalties) { $0.attributes.finishing + $0.attributes.composure }
        takers.freeKicks = choose(setPieces.freeKicks) { $0.attributes.shooting + $0.attributes.longPassing }
        takers.cornersLeft = choose(setPieces.cornersLeft) { $0.attributes.longPassing + ($0.foot == .right ? 0 : 6) }
        takers.cornersRight = choose(setPieces.cornersRight) { $0.attributes.longPassing + ($0.foot == .left ? 0 : 6) }
        if let captain = byID[setPieces.captain], eleven.contains(where: { $0.id == captain.id }) {
            takers.captain = captain.id
        } else {
            takers.captain = eleven.max { ($0.age * 2 + $0.personality.loyalty, -$0.id) < ($1.age * 2 + $1.personality.loyalty, -$1.id) }?.id ?? -1
        }
        return takers
    }

    /// Writes the active plan into the club, which is where the match set-up reads tactic and line-up from.
    mutating func syncClubWithActivePlan() {
        guard world.club(clubID) != nil else { return }
        if plans.count < ManagerCareer.planCount { rebuildPlans() }
        let own = Set(world.playerIDs(of: clubID))
        for i in plans.indices {
            if plans[i].lineup.contains(where: { !own.contains($0) }) { plans[i].lineup.removeAll { !own.contains($0) } }
            if plans[i].bench.contains(where: { !own.contains($0) }) { plans[i].bench.removeAll { !own.contains($0) } }
        }
        activePlan = clamp(activePlan, 0, plans.count - 1)
        let plan = plans[activePlan]
        let club = self.club
        if club.tactic != plan.tactic || club.lineup != plan.lineup || club.bench != plan.bench {
            world.updateClub(clubID) {
                $0.tactic = plan.tactic
                $0.lineup = plan.lineup
                $0.bench = plan.bench
            }
        }
    }
}
