import Foundation

extension ManagerCareer {
    static let academyLimit = 18
    /// A youth who reaches this age without a first-team contract leaves the club.
    static let academyLeavingAge = 20

    /// The year's intake: five to eight boys of 16 to 18. What they may become is only known as a
    /// band (see `knownPotential`) until they are promoted.
    mutating func runAcademyIntake(announce: Bool = true) {
        let club = self.club
        guard club.id >= 0 else { return }
        var names = NameGenerator(existing: world.players + academy)
        let level = Economy.squadLevel(reputation: club.reputation)
        let count = random.int(5...8)
        var best: Player?
        for _ in 0..<count where academy.count < ManagerCareer.academyLimit {
            let age = random.int(16...18)
            let line = [PitchLine.goalkeeper, .defence, .midfield, .attack][random.weightedIndex([1, 3.2, 3.4, 2.4])]
            let position = line == .goalkeeper ? Position.gk : random.pick(Position.allCases.filter { $0.line == line })
            let nation = random.chance(0.8) ? Nations.all[club.league % Nations.count] : Nations.all[random.int(0...(Nations.count - 1))]
            let overall = Int((level - 19 + Double(age - 16) * 1.6 + random.gaussian() * 3.5).rounded())
            var player = PlayerFactory.make(id: world.nextPlayerID, name: names.next(nation: nation, rng: &random), nation: nation,
                                            age: age, position: position, overall: overall, clubID: clubID,
                                            reputation: club.reputation, seasonYear: world.seasonYear, role: .prospect, rng: &random)
            // The id is taken now so that nobody else in the world is ever given it.
            world.nextPlayerID += 1
            // Once in a while the academy produces somebody special.
            if random.chance(0.08) { player.potential = min(95, player.potential + random.int(6...12)) }
            player.weeklyWage = 0
            player.releaseClause = 0
            academy.append(player)
            if best == nil || player.potential > (best?.potential ?? 0) { best = player }
        }
        if announce {
            post(.academy, title: "mc.inbox.academy.intake.title", body: "mc.inbox.academy.intake.body",
                 [String(count)], action: best.map { InboxAction(.youth, $0.id) })
        }
    }

    func youth(_ playerID: Int) -> Player? {
        academy.first { $0.id == playerID }
    }

    /// Gives a youth a first-team contract. Fails when the squad is full.
    @discardableResult
    mutating func promoteYouth(_ playerID: Int) -> Result<Int, TransferError> {
        guard status == .employed else { return .failure(.notEmployed) }
        guard let index = academy.firstIndex(where: { $0.id == playerID }) else { return .failure(.playerUnavailable) }
        guard squad.count < ManagerCareer.squadMaximum else { return .failure(.squadFull) }
        var player = academy.remove(at: index)
        let club = self.club
        player.clubID = clubID
        player.role = .prospect
        player.weeklyWage = Economy.weeklyWage(overall: player.overall, age: player.age, reputation: club.reputation)
        player.contractEndYear = world.seasonYear + 3
        player.releaseClause = Economy.releaseClause(value: world.marketValue(of: player), reputation: club.reputation)
        player.number = world.freeNumber(in: clubID, preferred: 0)
        player.morale = 85
        let id = world.addPlayer(player)
        notes[id] = PlayerNote(share: PlayerNote.expectedShare(for: .prospect))
        return .success(id)
    }

    mutating func releaseYouth(_ playerID: Int) {
        academy.removeAll { $0.id == playerID }
    }

    /// A year passes in the academy: everybody grows towards his ceiling and the oldest move on.
    mutating func ageAcademy() {
        var staying: [Player] = []
        for var p in academy {
            let room = p.potential - p.overall
            let gain = min(room, Int(Double(room) * 0.3 + random.unit() * 2))
            if gain > 0 {
                let target = p.overall + gain
                for (key, _) in Attributes.weights(for: p.position) { p.attributes[key] = p.attributes[key] + gain }
                PlayerFactory.settle(&p.attributes, position: p.position, target: target)
            }
            p.age += 1
            if p.age >= ManagerCareer.academyLeavingAge {
                post(.academy, title: "mc.inbox.academy.left.title", body: "mc.inbox.academy.left.body", [p.fullName])
            } else {
                staying.append(p)
            }
        }
        academy = staying
    }
}
