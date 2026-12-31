import Foundation

// MARK: - Skill tree

enum PlayerSkillBranch: String, Codable, CaseIterable {
    case finisher, creator, engine, wall, shotStopper, sweeper

    var isGoalkeeping: Bool { self == .shotStopper || self == .sweeper }
    var nameKey: String { "pc.branch.\(rawValue)" }

    /// Goalkeepers and outfield players grow along different branches.
    static func available(for position: Position) -> [PlayerSkillBranch] {
        allCases.filter { $0.isGoalkeeping == (position == .gk) }
    }
}

struct PlayerSkillEffect: Hashable {
    var attribute: Attributes.Key
    var amount: Int
}

struct PlayerSkillNode: Hashable, Identifiable {
    /// Stable identifier, stored in saves: branch name and step, as in `finisher.3`.
    var id: String
    var branch: PlayerSkillBranch
    /// 1...6 within the branch.
    var step: Int
    var cost: Int
    var prerequisites: [String]
    var effects: [PlayerSkillEffect]

    var nameKey: String { "pc.skill.\(id)" }
}

enum PlayerSkillState: Hashable {
    case unlocked
    case available
    case wrongPosition
    case missingPrerequisites([String])
    case notEnoughXP(missing: Int)
}

enum PlayerSkillTree {
    static let stepsPerBranch = 6
    /// Experience each step of a branch costs. A first step is within reach of a youngster's first season;
    /// a whole branch is about a season of regular first-team football.
    static let costs = [300, 450, 650, 650, 950, 1_350]

    /// Every branch has the same shape: an opening step, two paths that split and meet again, and a capstone.
    private static let shape: [[Int]] = [[], [1], [1], [2], [3, 4], [5]]

    static let nodes: [PlayerSkillNode] = {
        func fx(_ pairs: (Attributes.Key, Int)...) -> [PlayerSkillEffect] {
            pairs.map { PlayerSkillEffect(attribute: $0.0, amount: $0.1) }
        }
        let effects: [PlayerSkillBranch: [[PlayerSkillEffect]]] = [
            .finisher: [
                fx((.finishing, 3), (.composure, 1)),
                fx((.shooting, 3), (.shotPower, 2)),
                fx((.heading, 3), (.positioning, 2)),
                fx((.shotPower, 3), (.shooting, 2)),
                fx((.composure, 4), (.finishing, 2)),
                fx((.finishing, 4), (.shooting, 2), (.acceleration, 1)),
            ],
            .creator: [
                fx((.shortPassing, 3), (.firstTouch, 1)),
                fx((.vision, 3), (.longPassing, 2)),
                fx((.dribbling, 3), (.firstTouch, 2)),
                fx((.longPassing, 3), (.vision, 2)),
                fx((.dribbling, 3), (.composure, 3)),
                fx((.vision, 4), (.shortPassing, 3), (.firstTouch, 1)),
            ],
            .engine: [
                fx((.stamina, 4)),
                fx((.acceleration, 3), (.pace, 1)),
                fx((.strength, 3), (.aggression, 2)),
                fx((.pace, 3), (.acceleration, 1)),
                fx((.stamina, 4), (.strength, 2)),
                fx((.pace, 3), (.stamina, 3), (.acceleration, 2)),
            ],
            .wall: [
                fx((.tackling, 3), (.aggression, 1)),
                fx((.marking, 3), (.positioning, 2)),
                fx((.heading, 3), (.strength, 2)),
                fx((.positioning, 3), (.marking, 2)),
                fx((.tackling, 4), (.composure, 2)),
                fx((.tackling, 3), (.marking, 3), (.positioning, 2)),
            ],
            .shotStopper: [
                fx((.reflexes, 3), (.composure, 1)),
                fx((.handling, 3), (.gkPositioning, 1)),
                fx((.gkPositioning, 3), (.reflexes, 1)),
                fx((.handling, 3), (.strength, 2)),
                fx((.reflexes, 4), (.composure, 2)),
                fx((.reflexes, 3), (.handling, 3), (.gkPositioning, 2)),
            ],
            .sweeper: [
                fx((.rushing, 3), (.acceleration, 1)),
                fx((.kicking, 4)),
                fx((.rushing, 3), (.pace, 2)),
                fx((.kicking, 3), (.shortPassing, 3)),
                fx((.rushing, 3), (.composure, 3)),
                fx((.kicking, 3), (.rushing, 3), (.longPassing, 3)),
            ],
        ]
        var list: [PlayerSkillNode] = []
        for branch in PlayerSkillBranch.allCases {
            for step in 1...stepsPerBranch {
                list.append(PlayerSkillNode(id: "\(branch.rawValue).\(step)", branch: branch, step: step, cost: costs[step - 1],
                                            prerequisites: shape[step - 1].map { "\(branch.rawValue).\($0)" },
                                            effects: effects[branch]?[step - 1] ?? []))
            }
        }
        return list
    }()

    static func node(_ id: String) -> PlayerSkillNode? {
        nodes.first { $0.id == id }
    }

    static func nodes(in branch: PlayerSkillBranch) -> [PlayerSkillNode] {
        nodes.filter { $0.branch == branch }
    }
}

// MARK: - Traits

/// What the footballer has done on the pitch so far. Traits are earned from these counts alone,
/// all of which come from match results.
struct CareerFeats: Codable, Hashable {
    var appearances = 0
    var starts = 0
    var goals = 0
    var assists = 0
    var hatTricks = 0
    var cleanSheets = 0
    var matchesRatedEight = 0
    var playerOfTheMatch = 0
    var tacklesWon = 0
    var interceptions = 0
    var saves = 0
    /// Matches with at least fifteen passes and nine in ten of them completed.
    var tidyPassingMatches = 0
    var goalsFromTheBench = 0
    var matchesAsCaptain = 0
    var matchesWithoutCard = 0
    var bestSeasonGoals = 0
    var bestSeasonAssists = 0
    var caps = 0
    var internationalGoals = 0
    var finals = 0
    var trophies = 0

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        appearances = c.lenient(.appearances, or: 0)
        starts = c.lenient(.starts, or: 0)
        goals = c.lenient(.goals, or: 0)
        assists = c.lenient(.assists, or: 0)
        hatTricks = c.lenient(.hatTricks, or: 0)
        cleanSheets = c.lenient(.cleanSheets, or: 0)
        matchesRatedEight = c.lenient(.matchesRatedEight, or: 0)
        playerOfTheMatch = c.lenient(.playerOfTheMatch, or: 0)
        tacklesWon = c.lenient(.tacklesWon, or: 0)
        interceptions = c.lenient(.interceptions, or: 0)
        saves = c.lenient(.saves, or: 0)
        tidyPassingMatches = c.lenient(.tidyPassingMatches, or: 0)
        goalsFromTheBench = c.lenient(.goalsFromTheBench, or: 0)
        matchesAsCaptain = c.lenient(.matchesAsCaptain, or: 0)
        matchesWithoutCard = c.lenient(.matchesWithoutCard, or: 0)
        bestSeasonGoals = c.lenient(.bestSeasonGoals, or: 0)
        bestSeasonAssists = c.lenient(.bestSeasonAssists, or: 0)
        caps = c.lenient(.caps, or: 0)
        internationalGoals = c.lenient(.internationalGoals, or: 0)
        finals = c.lenient(.finals, or: 0)
        trophies = c.lenient(.trophies, or: 0)
    }
}

/// A small permanent edge earned by a feat on the pitch.
enum PlayerTrait: String, Codable, CaseIterable {
    case clinical, provider, guardian, bigStage, goalMachine, ironLegs, ballWinner, metronome,
         sharpshooter, reader, safeHands, superSub, talisman, leader, gentleman, international

    var nameKey: String { "pc.trait.\(rawValue)" }
    var featKey: String { "pc.trait.\(rawValue).feat" }

    /// How far the feat has to go, and how far it has come.
    func progress(_ feats: CareerFeats) -> (current: Int, target: Int) {
        switch self {
        case .clinical: return (feats.hatTricks, 1)
        case .provider: return (feats.bestSeasonAssists, 5)
        case .guardian: return (feats.cleanSheets, 10)
        case .bigStage: return (feats.matchesRatedEight, 20)
        case .goalMachine: return (feats.bestSeasonGoals, 10)
        case .ironLegs: return (feats.appearances, 50)
        case .ballWinner: return (feats.tacklesWon, 100)
        case .metronome: return (feats.tidyPassingMatches, 10)
        case .sharpshooter: return (feats.goals, 25)
        case .reader: return (feats.interceptions, 60)
        case .safeHands: return (feats.saves, 60)
        case .superSub: return (feats.goalsFromTheBench, 3)
        case .talisman: return (feats.playerOfTheMatch, 5)
        case .leader: return (feats.matchesAsCaptain, 20)
        case .gentleman: return (feats.matchesWithoutCard, 25)
        case .international: return (feats.caps, 10)
        }
    }

    func isEarned(_ feats: CareerFeats) -> Bool {
        let p = progress(feats)
        return p.current >= p.target
    }

    func effects(for position: Position) -> [PlayerSkillEffect] {
        func fx(_ pairs: (Attributes.Key, Int)...) -> [PlayerSkillEffect] {
            pairs.map { PlayerSkillEffect(attribute: $0.0, amount: $0.1) }
        }
        switch self {
        case .clinical: return fx((.finishing, 2))
        case .provider: return fx((.vision, 2))
        case .guardian: return position == .gk ? fx((.gkPositioning, 2)) : fx((.positioning, 2))
        case .bigStage: return fx((.composure, 2))
        case .goalMachine: return fx((.shooting, 1), (.finishing, 1))
        case .ironLegs: return fx((.stamina, 2))
        case .ballWinner: return fx((.tackling, 2))
        case .metronome: return fx((.shortPassing, 2))
        case .sharpshooter: return fx((.shotPower, 2))
        case .reader: return fx((.marking, 2))
        case .safeHands: return fx((.handling, 2))
        case .superSub: return fx((.acceleration, 2))
        case .talisman: return fx((.composure, 1), (.vision, 1))
        case .leader: return fx((.positioning, 1), (.aggression, 1))
        case .gentleman: return fx((.composure, 1), (.tackling, 1))
        case .international: return fx((.composure, 1), (.firstTouch, 1))
        }
    }
}
