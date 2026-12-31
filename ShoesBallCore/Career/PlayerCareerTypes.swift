import Foundation

// MARK: - Creation

/// The kind of footballer the user wants to be. It tilts the starting attributes, never the overall level.
enum PlayerArchetype: String, Codable, CaseIterable {
    case speedster, technician, powerhouse, poacher, anchor, allRounder

    var nameKey: String { "pc.archetype.\(rawValue)" }
    var descriptionKey: String { "pc.archetype.\(rawValue).body" }

    func adjustments(for position: Position) -> [(Attributes.Key, Int)] {
        if position == .gk {
            switch self {
            case .speedster: return [(.rushing, 6), (.pace, 4), (.acceleration, 4), (.handling, -4)]
            case .technician: return [(.kicking, 7), (.shortPassing, 5), (.reflexes, -3)]
            case .powerhouse: return [(.handling, 6), (.strength, 5), (.rushing, -4)]
            case .poacher: return [(.reflexes, 7), (.gkPositioning, -3)]
            case .anchor: return [(.gkPositioning, 6), (.composure, 4), (.rushing, -4)]
            case .allRounder: return []
            }
        }
        switch self {
        case .speedster: return [(.pace, 7), (.acceleration, 7), (.dribbling, 2), (.strength, -5), (.heading, -4), (.longPassing, -3)]
        case .technician: return [(.firstTouch, 6), (.dribbling, 5), (.shortPassing, 4), (.vision, 3), (.strength, -5), (.tackling, -4), (.heading, -4)]
        case .powerhouse: return [(.strength, 8), (.heading, 6), (.shotPower, 5), (.acceleration, -5), (.dribbling, -4), (.firstTouch, -3)]
        case .poacher: return [(.finishing, 7), (.positioning, 5), (.composure, 4), (.longPassing, -5), (.tackling, -5), (.stamina, -3)]
        case .anchor: return [(.tackling, 6), (.marking, 6), (.positioning, 4), (.stamina, 2), (.finishing, -6), (.dribbling, -4), (.shooting, -4)]
        case .allRounder: return []
        }
    }
}

struct PlayerCreation: Codable, Hashable {
    var firstName: String
    var lastName: String
    var nationID: Int
    var appearance = Appearance()
    var foot: Foot = .right
    var position: Position = .st
    var heightCm = 180
    var archetype: PlayerArchetype = .allRounder
    var shirtNumber = 0
    /// One of the starter boots; anything else falls back to a starter pair that suits the position.
    var bootID = 0

    init(firstName: String, lastName: String, nationID: Int, appearance: Appearance = Appearance(), foot: Foot = .right,
         position: Position = .st, heightCm: Int = 180, archetype: PlayerArchetype = .allRounder, shirtNumber: Int = 0,
         bootID: Int = 0) {
        self.firstName = firstName
        self.lastName = lastName
        self.nationID = nationID
        self.appearance = appearance
        self.foot = foot
        self.position = position
        self.heightCm = heightCm
        self.archetype = archetype
        self.shirtNumber = shirtNumber
        self.bootID = bootID
    }

    static var starterBoots: [BootModel] { BootCatalog.all.filter { $0.unlock == .starter } }
}

// MARK: - Selection and objectives

enum SelectionStatus: String, Codable, CaseIterable {
    case starter, bench, notInSquad

    var key: String { "pc.selection.\(rawValue)" }
}

enum SelectionReason: String, Codable, CaseIterable {
    case confidence, injured, suspended, tired, cupKeeper, national

    var key: String { "pc.selection.reason.\(rawValue)" }
}

/// Something the coach asks of the footballer in one match.
struct CoachObjective: Codable, Hashable {
    enum Kind: String, Codable, CaseIterable {
        case passAccuracy, shotsOnTarget, tacklesWon, cleanSheet, rating, scoreGoal, assist, chancesCreated,
             interceptions, saves, concedeAtMost, fewFouls, fewTurnovers
    }

    var kind: Kind
    /// A count, a percentage, or tenths of a rating point for `rating`.
    var target: Int

    init(_ kind: Kind, _ target: Int = 1) {
        self.kind = kind
        self.target = target
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        kind = c.lenient(.kind, or: .rating)
        target = c.lenient(.target, or: 70)
    }

    var text: KeyedText {
        switch kind {
        case .cleanSheet, .scoreGoal, .assist: return KeyedText("pc.objective.\(kind.rawValue)")
        case .rating: return KeyedText("pc.objective.rating", [.text(String(format: "%.1f", Double(target) / 10))])
        default: return KeyedText("pc.objective.\(kind.rawValue)", [.number(target)])
        }
    }

    /// Judged from the footballer's own numbers and the goals his team let in.
    func isMet(stats: PlayerMatchStats, conceded: Int) -> Bool {
        switch kind {
        case .passAccuracy: return stats.passes >= 5 && stats.passesCompleted * 100 >= target * stats.passes
        case .shotsOnTarget: return stats.shotsOnTarget >= target
        case .tacklesWon: return stats.tacklesWon >= target
        case .cleanSheet: return conceded == 0
        case .rating: return stats.rating * 10 >= Double(target) - 0.0001
        case .scoreGoal: return stats.goals >= target
        case .assist: return stats.assists >= target
        case .chancesCreated: return stats.keyPasses + stats.assists >= target
        case .interceptions: return stats.interceptions >= target
        case .saves: return stats.saves >= target
        case .concedeAtMost: return conceded <= target
        case .fewFouls: return stats.fouls <= target
        case .fewTurnovers: return stats.turnovers <= target
        }
    }

    /// What a coach may ask of a player of this position.
    static func pool(for position: Position) -> [CoachObjective] {
        switch position.line {
        case .goalkeeper:
            return [CoachObjective(.cleanSheet), CoachObjective(.saves, 3), CoachObjective(.concedeAtMost, 1),
                    CoachObjective(.passAccuracy, 60), CoachObjective(.rating, 70)]
        case .defence:
            return [CoachObjective(.tacklesWon, 3), CoachObjective(.cleanSheet), CoachObjective(.interceptions, 3),
                    CoachObjective(.passAccuracy, 75), CoachObjective(.rating, 70), CoachObjective(.fewFouls, 1),
                    CoachObjective(.concedeAtMost, 1)]
        case .midfield:
            return [CoachObjective(.passAccuracy, 80), CoachObjective(.chancesCreated, 1), CoachObjective(.rating, 70),
                    CoachObjective(.tacklesWon, 2), CoachObjective(.assist), CoachObjective(.shotsOnTarget, 1),
                    CoachObjective(.fewTurnovers, 6)]
        case .attack:
            return [CoachObjective(.shotsOnTarget, 2), CoachObjective(.scoreGoal), CoachObjective(.rating, 70),
                    CoachObjective(.passAccuracy, 70), CoachObjective(.chancesCreated, 1), CoachObjective(.fewTurnovers, 5)]
        }
    }
}

struct CoachObjectiveResult: Codable, Hashable {
    var objective: CoachObjective
    var met: Bool
}

/// The fixture the calendar has stopped at.
struct PendingMatch: Codable, Hashable {
    var slot: SeasonSlot
    var day: Int
    var fixtureID: Int
    /// Club ids, or nation ids for an international.
    var homeID: Int
    var awayID: Int
    /// 0 when the footballer's side is at home, 1 when away.
    var userTeam: Int
    var status: SelectionStatus
    var reason: SelectionReason
    var objectives: [CoachObjective]
    var isFinal: Bool
    var competition: String

    var isInternational: Bool { slot.isInternational }
    var opponentID: Int { userTeam == 0 ? awayID : homeID }
}

// MARK: - Moments, news and the book

enum CareerMomentKind: String, Codable, CaseIterable {
    case debut, firstStart, firstGoal, firstAssist, firstHatTrick, firstPlayerOfTheMatch, firstFinal, firstTrophy,
         returnFromInjury, firstCallUp, firstCap, firstInternationalGoal, firstTransfer, firstLoan, captaincy,
         hundredAppearances, promotion, retirement

    var titleKey: String { "pc.moment.\(rawValue)" }
    var bodyKey: String { "pc.moment.\(rawValue).body" }
}

/// A milestone worth a card of its own. Each kind happens once in a career.
struct CareerMoment: Codable, Hashable {
    var kind: CareerMomentKind
    var seasonYear: Int
    var day: Int
    var clubID: Int
    /// The card's sentence: key and arguments.
    var text: KeyedText

    var titleKey: String { kind.titleKey }
}

/// A line of the career's news feed.
struct PlayerCareerEvent: Codable, Hashable {
    var seasonYear: Int
    var day: Int
    var text: KeyedText
}

struct CareerTrophy: Codable, Hashable {
    var kind: HonourKind
    var competition: String
    var year: Int
}

/// One season of the career book.
/// An individual prize of the league the footballer played in.
enum PlayerAward: String, Codable, Hashable, CaseIterable {
    case topScorer, bestPlayer, bestYoungPlayer
}

struct CareerBookEntry: Codable, Hashable {
    var seasonYear = 0
    var clubID = -1
    /// Kept as text because the club may be renamed in the editor later.
    var clubName = ""
    var division = 0
    var shirtNumber = 0
    var age = 0
    var overall = 0
    var appearances = 0
    var goals = 0
    var assists = 0
    var averageRating = 0.0
    var caps = 0
    var trophies: [CareerTrophy] = []
    var awards: [PlayerAward] = []
    var bootID = 0
    var onLoan = false

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seasonYear = c.lenient(.seasonYear, or: 0)
        clubID = c.lenient(.clubID, or: -1)
        clubName = c.lenient(.clubName, or: "")
        division = c.lenient(.division, or: 0)
        shirtNumber = c.lenient(.shirtNumber, or: 0)
        age = c.lenient(.age, or: 0)
        overall = c.lenient(.overall, or: 0)
        appearances = c.lenient(.appearances, or: 0)
        goals = c.lenient(.goals, or: 0)
        assists = c.lenient(.assists, or: 0)
        averageRating = c.lenient(.averageRating, or: 0)
        caps = c.lenient(.caps, or: 0)
        trophies = c.lenient(.trophies, or: [])
        awards = c.lenient(.awards, or: [])
        bootID = c.lenient(.bootID, or: 0)
        onLoan = c.lenient(.onLoan, or: false)
    }
}

// MARK: - Life off the pitch

/// How the footballer stands with the people around him, each from 0 to 100.
struct PlayerRelationships: Codable, Hashable {
    var teammates = 50
    var fans = 40
    var coach = 50

    init(teammates: Int = 50, fans: Int = 40, coach: Int = 50) {
        self.teammates = teammates
        self.fans = fans
        self.coach = coach
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        teammates = c.lenient(.teammates, or: 50)
        fans = c.lenient(.fans, or: 40)
        coach = c.lenient(.coach, or: 50)
    }

    mutating func change(teammates: Int = 0, fans: Int = 0, coach: Int = 0) {
        self.teammates = clamp(self.teammates + teammates, 0, 100)
        self.fans = clamp(self.fans + fans, 0, 100)
        self.coach = clamp(self.coach + coach, 0, 100)
    }
}

struct PlayerContract: Hashable {
    var clubID: Int
    var weeklyWage: Int
    var endYear: Int
    var yearsLeft: Int
    var releaseClause: Int
    /// The club that owns the registration while the footballer is out on loan, otherwise -1.
    var parentClubID: Int
}

enum PlayerOfferKind: String, Codable, CaseIterable {
    case transfer, loan

    var key: String { "pc.offer.\(rawValue)" }
}

/// A move the agent has brought to the table.
struct PlayerCareerOffer: Codable, Hashable, Identifiable {
    var id: Int
    var kind: PlayerOfferKind
    var clubID: Int
    var weeklyWage: Int
    /// Contract length for a transfer; a loan always runs to the end of the season.
    var years: Int
    var role: SquadRole
    var fee: Int
    var seasonYear: Int
    /// Last day of the season on which the offer can be accepted.
    var expiresDay: Int
    /// The club has already answered a request for better terms.
    var negotiated = false

    var roleKey: String { "pc.role.\(role.rawValue)" }
}

enum PlayerOfferReply: Hashable {
    /// The club raised the wage to this figure.
    case improved(weeklyWage: Int)
    /// The terms on the table are final.
    case finalTerms
    /// The club walked away; the offer is gone.
    case withdrawn
    case notFound
}

// MARK: - Training

enum PlayerTrainingFocus: String, Codable, CaseIterable {
    case finishing, passing, dribbling, defending, physical, goalkeeping

    var key: String { "pc.training.\(rawValue)" }

    /// Attributes a run of sessions with this focus sharpens, in turn.
    var attributes: [Attributes.Key] {
        switch self {
        case .finishing: return [.finishing, .shooting, .shotPower]
        case .passing: return [.shortPassing, .longPassing, .vision]
        case .dribbling: return [.dribbling, .firstTouch, .composure]
        case .defending: return [.tackling, .marking, .positioning]
        case .physical: return [.stamina, .strength, .acceleration, .pace]
        case .goalkeeping: return [.reflexes, .handling, .gkPositioning, .rushing, .kicking]
        }
    }
}

struct PlayerTrainingResult: Hashable {
    var xp: Int
    /// Set when this session completed a run and an attribute went up by one.
    var raised: Attributes.Key?
    var sessionsLeftThisWeek: Int
}

// MARK: - Reports

enum PlayerMatchOutcome: String, Codable {
    case won, drawn, lost
}

/// What one match meant for the footballer.
struct PlayerMatchReport: Codable, Hashable {
    var international = false
    var status: SelectionStatus = .notInSquad
    var played = false
    var minutes = 0
    var rating = 0.0
    var goals = 0
    var assists = 0
    var goalsFor = 0
    var goalsAgainst = 0
    var outcome: PlayerMatchOutcome = .drawn
    var objectives: [CoachObjectiveResult] = []
    var xpGained = 0
    var confidenceChange = 0.0
    var newTraits: [PlayerTrait] = []
    var newMoments: [CareerMoment] = []
    var injuryDays = 0
}

struct PlayerSeasonReview: Hashable {
    var entry: CareerBookEntry
    var promoted: Bool
    var relegated: Bool
    var xpBonus: Int
    var contractRenewed: Bool
    var loanEnded: Bool
    var captaincyOffered: Bool
    var newAge: Int
}

enum PlayerCareerAdvance: Hashable {
    /// The calendar stopped at a fixture of the footballer's club or nation.
    case match(PendingMatch)
    case dayPassed
    /// The season was closed and the next one is ready.
    case seasonEnded(PlayerSeasonReview)
    case retired
}

/// Everything another career needs to carry on in the same world from the bench of the footballer's last club.
struct ManagerHandover: Codable {
    var world: World
    var season: SeasonState
    var clubID: Int
    var firstName: String
    var lastName: String
    var nationID: Int
    var age: Int
}
