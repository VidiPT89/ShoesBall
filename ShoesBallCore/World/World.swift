import Foundation

struct LeagueInfo: Codable, Identifiable, Hashable {
    var id: Int
    var nationID: Int
    var name: String
    /// Top division first.
    var divisionNames: [String]
    var cupName: String

    init(id: Int, nationID: Int, name: String, divisionNames: [String], cupName: String) {
        self.id = id
        self.nationID = nationID
        self.name = name
        self.divisionNames = divisionNames
        self.cupName = cupName
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(Int.self, forKey: .id)
        nationID = try c.decodeIfPresent(Int.self, forKey: .nationID) ?? id
        name = try c.decodeIfPresent(String.self, forKey: .name) ?? ""
        divisionNames = try c.decodeIfPresent([String].self, forKey: .divisionNames) ?? ["", ""]
        cupName = try c.decodeIfPresent(String.self, forKey: .cupName) ?? ""
    }
}

enum HonourKind: String, Codable, CaseIterable {
    case leagueTitle, secondDivisionTitle, promotion, cup, continental, nationsCup
}

/// One line of a club's (or, for the nations tournament, a nation's) museum.
struct Honour: Codable, Hashable {
    var year: Int
    var kind: HonourKind
    /// Club id, or nation id for `nationsCup`.
    var holderID: Int
    var competition: String

    init(year: Int, kind: HonourKind, holderID: Int, competition: String) {
        self.year = year
        self.kind = kind
        self.holderID = holderID
        self.competition = competition
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        year = try c.decodeIfPresent(Int.self, forKey: .year) ?? 0
        kind = try c.decodeIfPresent(HonourKind.self, forKey: .kind) ?? .leagueTitle
        holderID = try c.decodeIfPresent(Int.self, forKey: .holderID) ?? -1
        competition = try c.decodeIfPresent(String.self, forKey: .competition) ?? ""
    }
}

/// The whole game world: nations, clubs and every footballer.
/// Clubs and players are changed through the `update…` functions so that the lookup tables stay right.
struct World: Codable {
    static let defaultSeed: UInt64 = 0x5B0E_5BA1_1202_6001
    static let firstSeasonYear = 2026
    static let leagueCount = 4
    static let divisionsPerLeague = 2
    static let clubsPerDivision = 12
    static let nationalSquadSize = 23

    var seed: UInt64
    /// Year in which the current season started.
    var seasonYear: Int
    var nations: [Nation]
    var leagues: [LeagueInfo]
    private(set) var clubs: [Club]
    private(set) var players: [Player]
    var nextPlayerID: Int
    var continentalName: String
    var nationsCupName: String
    /// The sixteen clubs entered in the continental competition of the current season, four per league.
    var continentalEntrants: [Int]
    var honours: [Honour]
    var history: [SeasonSummary]

    private var clubIndex: [Int: Int] = [:]
    private var playerIndex: [Int: Int] = [:]
    private var rosters: [Int: [Int]] = [:]

    enum CodingKeys: String, CodingKey {
        case seed, seasonYear, nations, leagues, clubs, players, nextPlayerID, continentalName, nationsCupName,
             continentalEntrants, honours, history
    }

    init(seed: UInt64, seasonYear: Int, nations: [Nation], leagues: [LeagueInfo], clubs: [Club], players: [Player]) {
        self.seed = seed
        self.seasonYear = seasonYear
        self.nations = nations
        self.leagues = leagues
        self.clubs = clubs
        self.players = players
        nextPlayerID = (players.map(\.id).max() ?? 0) + 1
        continentalName = ClubNames.continentalName
        nationsCupName = ClubNames.nationsCupName
        continentalEntrants = []
        honours = []
        history = []
        rebuildIndexes()
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        seed = try c.decodeIfPresent(UInt64.self, forKey: .seed) ?? World.defaultSeed
        seasonYear = try c.decodeIfPresent(Int.self, forKey: .seasonYear) ?? World.firstSeasonYear
        nations = try c.decodeIfPresent([Nation].self, forKey: .nations) ?? Nations.all
        leagues = try c.decodeIfPresent([LeagueInfo].self, forKey: .leagues) ?? []
        clubs = try c.decodeIfPresent([Club].self, forKey: .clubs) ?? []
        players = try c.decodeIfPresent([Player].self, forKey: .players) ?? []
        nextPlayerID = try c.decodeIfPresent(Int.self, forKey: .nextPlayerID) ?? ((players.map(\.id).max() ?? 0) + 1)
        continentalName = try c.decodeIfPresent(String.self, forKey: .continentalName) ?? ClubNames.continentalName
        nationsCupName = try c.decodeIfPresent(String.self, forKey: .nationsCupName) ?? ClubNames.nationsCupName
        continentalEntrants = try c.decodeIfPresent([Int].self, forKey: .continentalEntrants) ?? []
        honours = try c.decodeIfPresent([Honour].self, forKey: .honours) ?? []
        history = try c.decodeIfPresent([SeasonSummary].self, forKey: .history) ?? []
        rebuildIndexes()
    }

    private mutating func rebuildIndexes() {
        clubIndex = [:]
        playerIndex = [:]
        rosters = [:]
        clubIndex.reserveCapacity(clubs.count)
        playerIndex.reserveCapacity(players.count)
        for (i, club) in clubs.enumerated() { clubIndex[club.id] = i }
        for (i, p) in players.enumerated() {
            playerIndex[p.id] = i
            rosters[p.clubID, default: []].append(p.id)
        }
        // Rosters are kept in id order so that a loaded save iterates exactly like the session that wrote it.
        for key in rosters.keys { rosters[key]?.sort() }
    }

    private mutating func insertIntoRoster(_ id: Int, clubID: Int) {
        var list = rosters[clubID] ?? []
        let at = list.firstIndex { $0 > id } ?? list.count
        list.insert(id, at: at)
        rosters[clubID] = list
    }

    // MARK: Lookup

    func club(_ id: Int) -> Club? {
        clubIndex[id].map { clubs[$0] }
    }

    func player(_ id: Int) -> Player? {
        playerIndex[id].map { players[$0] }
    }

    func nation(_ id: Int) -> Nation? {
        nations.first { $0.id == id }
    }

    /// Ids of the club's players, in a stable order. Club id -1 lists the free agents.
    func playerIDs(of clubID: Int) -> [Int] {
        rosters[clubID] ?? []
    }

    func players(of clubID: Int) -> [Player] {
        playerIDs(of: clubID).compactMap { player($0) }
    }

    var freeAgents: [Player] { players(of: -1) }

    func clubs(inLeague league: Int, division: Int) -> [Club] {
        clubs.filter { $0.league == league && $0.division == division }
    }

    func clubs(inLeague league: Int) -> [Club] {
        clubs.filter { $0.league == league }
    }

    func honours(of clubID: Int) -> [Honour] {
        honours.filter { $0.holderID == clubID && $0.kind != .nationsCup }
    }

    // MARK: Mutation

    mutating func updateClub(_ id: Int, _ body: (inout Club) -> Void) {
        guard let i = clubIndex[id] else { return }
        body(&clubs[i])
        // The id is what every table is keyed by; it is not allowed to change.
        clubs[i].id = id
    }

    mutating func updatePlayer(_ id: Int, _ body: (inout Player) -> Void) {
        guard let i = playerIndex[id] else { return }
        let oldClub = players[i].clubID
        body(&players[i])
        players[i].id = id
        let newClub = players[i].clubID
        if newClub != oldClub {
            rosters[oldClub]?.removeAll { $0 == id }
            insertIntoRoster(id, clubID: newClub)
        }
    }

    /// Applies a change to every footballer in one pass (daily recovery, end of season).
    mutating func updateAllPlayers(_ body: (inout Player) -> Void) {
        var moved = false
        for i in players.indices {
            let id = players[i].id, club = players[i].clubID
            body(&players[i])
            players[i].id = id
            if players[i].clubID != club { moved = true }
        }
        if moved { rebuildIndexes() }
    }

    /// Adds a footballer and returns the id he was given.
    @discardableResult
    mutating func addPlayer(_ player: Player) -> Int {
        var p = player
        if p.id < 0 || playerIndex[p.id] != nil {
            p.id = nextPlayerID
        }
        nextPlayerID = max(nextPlayerID, p.id + 1)
        playerIndex[p.id] = players.count
        players.append(p)
        insertIntoRoster(p.id, clubID: p.clubID)
        return p.id
    }

    /// Takes footballers out of the world for good (retirement).
    mutating func removePlayers(_ ids: Set<Int>) {
        guard !ids.isEmpty else { return }
        players.removeAll { ids.contains($0.id) }
        for i in clubs.indices {
            clubs[i].lineup.removeAll { ids.contains($0) }
            clubs[i].bench.removeAll { ids.contains($0) }
        }
        rebuildIndexes()
    }

    /// Moves a player to another club. The fee leaves the buyer's balance and transfer budget and reaches the seller.
    mutating func transfer(playerID: Int, to clubID: Int, fee: Int, wage: Int, years: Int) {
        guard let p = player(playerID), club(clubID) != nil, p.clubID != clubID else { return }
        let from = p.clubID
        removeFromSelection(playerID: playerID, clubID: from)
        if fee > 0 {
            updateClub(clubID) {
                $0.balance -= fee
                $0.transferBudget = max(0, $0.transferBudget - fee)
            }
            updateClub(from) {
                $0.balance += fee
                $0.transferBudget += fee / 2
            }
        }
        let number = freeNumber(in: clubID, preferred: p.number)
        let reputation = club(clubID)?.reputation ?? 50
        let year = seasonYear
        updatePlayer(playerID) {
            $0.clubID = clubID
            $0.weeklyWage = wage
            $0.contractEndYear = year + max(1, years)
            $0.number = number
            $0.transferListed = false
            $0.loanedFromClubID = -1
            $0.releaseClause = Economy.releaseClause(value: Economy.marketValue(of: $0, seasonYear: year), reputation: reputation)
        }
    }

    /// Ends a player's contract; he stays in the world as a free agent.
    mutating func release(playerID: Int) {
        guard let p = player(playerID), p.clubID >= 0 else { return }
        removeFromSelection(playerID: playerID, clubID: p.clubID)
        updatePlayer(playerID) {
            $0.clubID = -1
            $0.weeklyWage = 0
            $0.releaseClause = 0
            $0.transferListed = false
            $0.loanedFromClubID = -1
        }
    }

    private mutating func removeFromSelection(playerID: Int, clubID: Int) {
        updateClub(clubID) {
            $0.lineup.removeAll { $0 == playerID }
            $0.bench.removeAll { $0 == playerID }
        }
    }

    /// The shirt number asked for when nobody at the club wears it, otherwise the lowest free one.
    func freeNumber(in clubID: Int, preferred: Int) -> Int {
        let taken = Set(players(of: clubID).map(\.number))
        if preferred > 0 && !taken.contains(preferred) { return preferred }
        return (2...99).first { !taken.contains($0) } ?? 99
    }

    func marketValue(of player: Player) -> Int {
        Economy.marketValue(of: player, seasonYear: seasonYear)
    }
}
