import Foundation

extension PracticeEngine {
    /// Opponents get better with the level; the user's helpers are as good as he is.
    static func rivalLevel(_ difficulty: Difficulty) -> Int {
        [52, 60, 68, 76, 84][difficulty.rawValue]
    }

    /// Two small squads: a keeper, the user and two helpers against a keeper and five opponents.
    /// The order is fixed so the cast can be found again by index.
    static func makeSetup(kind: PracticeKind, player: Player, team: MatchTeamSetup, seed: UInt64,
                          difficulty: Difficulty, controls: ControllerSetup) -> (setup: MatchSetup, cast: PracticeCast) {
        var rng = SeededRandom(seed: seed).fork(0x5EED)
        var names = NameGenerator()
        let nation = Nations.all[clamp(player.nation, 0, Nations.all.count - 1)]
        let slots = Formation.f442.slots
        var nextID = 9_100_000

        func generated(_ position: Position, overall: Int) -> Player {
            nextID += 1
            let name = names.next(nation: nation, rng: &rng)
            var p = Player(id: nextID, firstName: name.first, lastName: name.last, nation: nation.id,
                           age: rng.int(19...31), position: position)
            p.attributes = PlayerFactory.attributes(position: position, overall: overall, age: p.age, rng: &rng)
            p.foot = PlayerFactory.foot(for: position, rng: &rng)
            p.appearance = PlayerFactory.appearance(position: position, attributes: p.attributes, nation: nation, rng: &rng)
            p.number = nextID - 9_100_000 + 1
            // Level mood: nothing but the attributes asked for decides how a helper plays.
            p.morale = 60
            p.form = 50
            return p
        }

        var me = player
        if kind == .goalkeeping, player.position != .gk {
            // An outfield player in goal borrows a keeper's hands, so the drill tests his reading of the shot.
            for key in Attributes.Key.goalkeeping { me.attributes[key] = max(me.attributes[key], 62) }
        }

        // Real team-mates when the caller brought a squad, otherwise helpers of the user's own standard.
        let level = clamp(player.overall, 50, 88)
        let squad = (team.starters + team.bench).filter { $0.id != player.id }
        let keeper = squad.first { $0.position == .gk } ?? generated(.gk, overall: level)
        var outfield = squad.filter { $0.position != .gk }.enumerated()
            .sorted { ($0.element.position.line.rawValue, -$0.offset) > ($1.element.position.line.rawValue, -$1.offset) }
            .map { $0.element }
        while outfield.count < 2 { outfield.append(generated(outfield.isEmpty ? .st : .cm, overall: level)) }

        var home = team
        home.tactic = Tactic(formation: .f442)
        home.starters = [keeper, me, outfield[0], outfield[1]]
        home.bench = []

        let rival = rivalLevel(difficulty)
        var away = MatchTeamSetup()
        away.tactic = Tactic(formation: .f442)
        // Plain training bibs; the engine swaps them if they clash with the user's kit.
        away.kit = Kit(pattern: .plain, primary: RGB(0xC9CED6), secondary: RGB(0x30343B), shorts: RGB(0x30343B), socks: RGB(0xC9CED6))
        var shooter = generated(.st, overall: rival)
        if kind == .goalkeeping {
            // The keeper is the one being tested: the shots have to arrive where they are meant to.
            shooter.attributes.shooting = 94
            shooter.attributes.finishing = 94
            shooter.attributes.composure = 94
        }
        away.starters = [generated(.gk, overall: rival), shooter] + (0..<4).map { _ in generated(.cb, overall: rival) }

        // The engine marks down players who are out of position. Here the slots are only bookkeeping,
        // so everyone is entered as a natural for the slot he is listed in.
        for i in home.starters.indices { home.starters[i].position = slots[i].position }
        for i in away.starters.indices { away.starters[i].position = slots[i].position }

        var setup = MatchSetup()
        setup.home = home
        setup.away = away
        setup.rules.offside = false
        setup.rules.injuries = false
        setup.rules.substitutions = 0
        setup.difficulty = difficulty
        setup.timeOfDay = .afternoon
        setup.seed = seed
        var controller = controls
        controller.team = 0
        controller.lockedPlayerID = me.id
        setup.controllers = [controller]

        let cast = PracticeCast(user: 1, homeKeeper: 0, mates: [2, 3], awayKeeper: 4, rivals: [5, 6, 7, 8, 9])
        return (setup, cast)
    }
}
