import Foundation

enum TrainingIntensity: String, Codable, CaseIterable {
    case light, normal, hard

    /// Fitness a day of training takes away; a night's rest gives back `SeasonRunner.dailyRecovery`.
    var fitnessCost: Int {
        switch self {
        case .light: return 0
        case .normal: return 1
        case .hard: return 3
        }
    }

    var growth: Double {
        switch self {
        case .light: return 0.6
        case .normal: return 1
        case .hard: return 1.45
        }
    }

    /// Chance that a fresh player in his prime picks up an injury in one day's session.
    var injuryRisk: Double {
        switch self {
        case .light: return 0.0003
        case .normal: return 0.0009
        case .hard: return 0.0026
        }
    }
}

enum TrainingFocus: String, Codable, CaseIterable {
    case physical, technical, tactical, rest

    func attributes(goalkeeper: Bool) -> [Attributes.Key] {
        switch self {
        case .physical: return [.pace, .acceleration, .stamina, .strength]
        case .technical:
            return goalkeeper ? [.reflexes, .handling, .kicking]
                : [.dribbling, .firstTouch, .shortPassing, .longPassing, .shooting, .finishing, .heading, .tackling]
        case .tactical:
            return goalkeeper ? [.gkPositioning, .rushing, .composure] : [.vision, .positioning, .marking, .composure]
        case .rest: return []
        }
    }
}

/// The week's work: how hard, and what each line of the team works on.
struct TrainingPlan: Codable, Hashable {
    var intensity: TrainingIntensity = .normal
    var goalkeepers: TrainingFocus = .technical
    var defence: TrainingFocus = .tactical
    var midfield: TrainingFocus = .technical
    var attack: TrainingFocus = .technical

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        intensity = try c.value(.intensity, .normal)
        goalkeepers = try c.value(.goalkeepers, .technical)
        defence = try c.value(.defence, .tactical)
        midfield = try c.value(.midfield, .technical)
        attack = try c.value(.attack, .technical)
    }

    func focus(for line: PitchLine) -> TrainingFocus {
        switch line {
        case .goalkeeper: return goalkeepers
        case .defence: return defence
        case .midfield: return midfield
        case .attack: return attack
        }
    }

    mutating func setFocus(_ focus: TrainingFocus, for line: PitchLine) {
        switch line {
        case .goalkeeper: goalkeepers = focus
        case .defence: defence = focus
        case .midfield: midfield = focus
        case .attack: attack = focus
        }
    }
}

/// One point gained by one player.
struct TrainingGain: Hashable {
    var playerID: Int
    var attribute: Attributes.Key
}

extension ManagerCareer {
    static let drillsPerWeek = 3
    static let drillSquadLimit = 6

    mutating func setTraining(_ plan: TrainingPlan) {
        training = plan
    }

    /// Chance that a week of normal work adds a point, from age and the room left to grow.
    static func weeklyGrowthChance(for p: Player) -> Double {
        let base: Double
        switch p.age {
        case ..<21: base = 0.3
        case 21...23: base = 0.22
        case 24...26: base = 0.12
        case 27...29: base = 0.06
        default: base = 0.02
        }
        let room = Double(p.potential - p.overall)
        guard room > 0 else { return 0 }
        return base * min(1, room / 8 + 0.15)
    }

    /// The daily session: it tires the players and, now and then, hurts one.
    /// Nobody trains on the day of a match.
    mutating func runTrainingDay() {
        guard pendingFixture == nil else { return }
        let intensity = training.intensity
        for p in squad where p.injuryDays == 0 {
            let resting = training.focus(for: p.position.line) == .rest
            let cost = resting ? 0 : intensity.fitnessCost
            // Tired and older legs break more easily under the same load.
            var risk = resting ? 0 : intensity.injuryRisk
            risk *= 1 + Double(100 - p.fitness) / 40
            if p.age >= 31 { risk *= 1.4 }
            let hurt = risk > 0 && random.chance(risk)
            let days = hurt ? random.int(3...21) : 0
            guard cost > 0 || hurt else { continue }
            world.updatePlayer(p.id) {
                $0.fitness = max(30, $0.fitness - cost)
                if hurt { $0.injuryDays = days }
            }
            if hurt {
                post(.medical, title: "mc.inbox.training.injury.title", body: "mc.inbox.training.injury.body",
                     [p.fullName, String(days)])
            }
        }
    }

    /// The week's work shows: some players gain a point in what their line trained.
    mutating func runTrainingWeek() {
        for p in squad where p.injuryDays == 0 {
            let focus = training.focus(for: p.position.line)
            let keys = focus.attributes(goalkeeper: p.position == .gk)
            guard !keys.isEmpty else { continue }
            let chance = ManagerCareer.weeklyGrowthChance(for: p) * training.intensity.growth
            guard chance > 0, random.chance(chance) else { continue }
            improve(p.id, among: keys)
        }
    }

    @discardableResult
    private mutating func improve(_ playerID: Int, among keys: [Attributes.Key]) -> Attributes.Key? {
        guard let p = world.player(playerID) else { return nil }
        let open = keys.filter { p.attributes[$0] < 99 }
        guard !open.isEmpty else { return nil }
        let key = random.pick(open)
        world.updatePlayer(playerID) { $0.attributes[key] = $0.attributes[key] + 1 }
        return key
    }

    /// Reward for a drill the user played: the better the score (0...1), the likelier each player
    /// who took part gains a point where his position needs it. Counts `drillsPerWeek` times a week.
    @discardableResult
    mutating func applyDrillBonus(playerIDs: [Int], score: Double) -> [TrainingGain] {
        guard status == .employed, drillsThisWeek < ManagerCareer.drillsPerWeek else { return [] }
        drillsThisWeek += 1
        var gains: [TrainingGain] = []
        let level = clamp(score, 0, 1)
        var seen: Set<Int> = []
        for id in playerIDs where seen.count < ManagerCareer.drillSquadLimit {
            guard let p = world.player(id), p.clubID == clubID, p.injuryDays == 0, seen.insert(id).inserted else { continue }
            guard p.overall < p.potential, random.chance(level * 0.45) else { continue }
            let keys = Attributes.weights(for: p.position).map { $0.0 }
            if let key = improve(id, among: keys) { gains.append(TrainingGain(playerID: id, attribute: key)) }
        }
        return gains
    }

    var drillsLeftThisWeek: Int { max(0, ManagerCareer.drillsPerWeek - drillsThisWeek) }
}
