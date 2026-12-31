import Foundation

/// An individual prize. The name is kept because the player may have retired by the time it is read.
struct SeasonAward: Codable, Hashable {
    var playerID: Int
    var playerName: String
    var clubID: Int
    /// Goals for the top scorer, average rating for the other prizes.
    var value: Double

    init(playerID: Int, playerName: String, clubID: Int, value: Double) {
        self.playerID = playerID
        self.playerName = playerName
        self.clubID = clubID
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        playerID = try c.decodeIfPresent(Int.self, forKey: .playerID) ?? -1
        playerName = try c.decodeIfPresent(String.self, forKey: .playerName) ?? ""
        clubID = try c.decodeIfPresent(Int.self, forKey: .clubID) ?? -1
        value = try c.decodeIfPresent(Double.self, forKey: .value) ?? 0
    }
}

struct LeagueSeasonSummary: Codable, Hashable {
    var league = 0
    /// Club ids in finishing order, top division first.
    var finalTables: [[Int]] = []
    var championID = -1
    var secondDivisionChampionID = -1
    var promoted: [Int] = []
    var relegated: [Int] = []
    var cupWinnerID = -1
    var topScorer: SeasonAward?
    var bestPlayer: SeasonAward?
    var bestYoungPlayer: SeasonAward?

    init(league: Int) {
        self.league = league
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        league = try c.decodeIfPresent(Int.self, forKey: .league) ?? 0
        finalTables = try c.decodeIfPresent([[Int]].self, forKey: .finalTables) ?? []
        championID = try c.decodeIfPresent(Int.self, forKey: .championID) ?? -1
        secondDivisionChampionID = try c.decodeIfPresent(Int.self, forKey: .secondDivisionChampionID) ?? -1
        promoted = try c.decodeIfPresent([Int].self, forKey: .promoted) ?? []
        relegated = try c.decodeIfPresent([Int].self, forKey: .relegated) ?? []
        cupWinnerID = try c.decodeIfPresent(Int.self, forKey: .cupWinnerID) ?? -1
        topScorer = try c.decodeIfPresent(SeasonAward.self, forKey: .topScorer)
        bestPlayer = try c.decodeIfPresent(SeasonAward.self, forKey: .bestPlayer)
        bestYoungPlayer = try c.decodeIfPresent(SeasonAward.self, forKey: .bestYoungPlayer)
    }
}

/// What a finished season left behind. Kept in `World.history`.
struct SeasonSummary: Codable, Hashable {
    var year = 0
    var leagues: [LeagueSeasonSummary] = []
    var continentalWinnerID = -1
    /// Nation id, or -1 in the seasons without the tournament.
    var nationsCupWinnerID = -1
    var retiredPlayerNames: [String] = []
    var youthIntakeIDs: [Int] = []
    /// Players of user-controlled clubs whose contracts ran out; the career decides what happens to them.
    var expiredUserContracts: [Int] = []

    init(year: Int) {
        self.year = year
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        year = try c.decodeIfPresent(Int.self, forKey: .year) ?? 0
        leagues = try c.decodeIfPresent([LeagueSeasonSummary].self, forKey: .leagues) ?? []
        continentalWinnerID = try c.decodeIfPresent(Int.self, forKey: .continentalWinnerID) ?? -1
        nationsCupWinnerID = try c.decodeIfPresent(Int.self, forKey: .nationsCupWinnerID) ?? -1
        retiredPlayerNames = try c.decodeIfPresent([String].self, forKey: .retiredPlayerNames) ?? []
        youthIntakeIDs = try c.decodeIfPresent([Int].self, forKey: .youthIntakeIDs) ?? []
        expiredUserContracts = try c.decodeIfPresent([Int].self, forKey: .expiredUserContracts) ?? []
    }
}
