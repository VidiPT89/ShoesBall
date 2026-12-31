import Foundation

/// Light match model for every game nobody watches. It turns two line-ups into expected goals,
/// samples the score from them and fills in the same result the full engine returns.
enum QuickSim {
    /// Every number the model can be calibrated with.
    struct Tuning: Hashable {
        /// Goals one side scores against an equal one on neutral ground.
        var baseGoals = 1.3
        /// Multiplier on the home side's goals; the visitors get its inverse.
        var homeAdvantage = 1.12
        /// Growth of expected goals per rating point of attack over defence.
        var strengthExponent = 0.054
        var minExpectedGoals = 0.12
        var maxExpectedGoals = 5.0

        /// Shares of each line in a side's attacking and defensive strength.
        var attackFromAttack = 0.5
        var attackFromMidfield = 0.35
        var attackFromDefence = 0.15
        var defenceFromDefence = 0.45
        var defenceFromKeeper = 0.25
        var defenceFromMidfield = 0.3

        /// Indexed by `Mentality.rawValue`: what it does to goals scored and to goals conceded.
        var mentalityScored = [0.86, 0.93, 1.0, 1.06, 1.12]
        var mentalityConceded = [0.87, 0.94, 1.0, 1.07, 1.15]
        /// Effect of full pressing (100) against none (0) on goals scored and conceded.
        var pressingScored = 0.05
        var pressingConceded = 0.03

        /// How far form (0...100), morale and fitness move a player's rating.
        var formWeight = 0.03
        var moraleWeight = 0.02
        var fitnessWeight = 0.12

        /// Extra time is a third of a match played on tired legs.
        var extraTimeFactor = 0.3
        var penaltyConversion = 0.76

        var shotsBase = 5.0
        var shotsPerExpectedGoal = 4.2
        var onTargetShare = 0.27
        var penaltyGoalShare = 0.09
        var ownGoalShare = 0.025
        var assistedShare = 0.72

        var yellowsPerTeam = 1.85
        var straightRedChance = 0.035
        /// A booked player who offends again usually gets away with it.
        var secondYellowChance = 0.4
        var injuryChancePerTeam = 0.055
        var foulsPerTeam = 11.5

        var ratingBase = 6.2
        var ratingNoise = 0.45
        var ratingPerGoal = 0.9
        var ratingPerAssist = 0.55

        static let standard = Tuning()
    }

    static func simulate(home: MatchTeamSetup, away: MatchTeamSetup, rules: MatchRules, seed: UInt64,
                         neutralVenue: Bool = false, aggregate: (home: Int, away: Int)? = nil,
                         tuning: Tuning = .standard) -> MatchResult {
        var rng = SeededRandom(seed: seed)
        var sides = [Side(home, team: 0, tuning: tuning), Side(away, team: 1, tuning: tuning)]
        let expected = expectedGoals(home: sides[0], away: sides[1], neutralVenue: neutralVenue, tuning: tuning)

        for t in 0..<2 {
            sides[t].planDiscipline(rules: rules, tuning: tuning, rng: &rng)
            sides[t].planSubstitutions(rules: rules, rng: &rng)
        }

        var result = MatchResult()
        var goals = [rng.poisson(expected.home), rng.poisson(expected.away)]
        var records: [GoalRecord] = []
        for t in 0..<2 {
            for _ in 0..<goals[t] {
                records.append(makeGoal(team: t, minute: 1 + Int(pow(rng.unit(), 0.92) * 90), sides: &sides, tuning: tuning, rng: &rng))
            }
        }

        var playedMinutes = 90
        let levelOnAggregate = aggregate.map { goals[0] + $0.home == goals[1] + $0.away }
        let needsWinner = levelOnAggregate ?? ((rules.extraTime || rules.shootout) && goals[0] == goals[1])
        if needsWinner && (rules.extraTime || aggregate != nil) {
            result.wentToExtraTime = true
            playedMinutes = 120
            for t in 0..<2 {
                let extra = rng.poisson((t == 0 ? expected.home : expected.away) * tuning.extraTimeFactor)
                goals[t] += extra
                for _ in 0..<extra {
                    records.append(makeGoal(team: t, minute: 91 + rng.int(0...29), sides: &sides, tuning: tuning, rng: &rng))
                }
            }
        }
        let stillLevel = aggregate.map { goals[0] + $0.home == goals[1] + $0.away } ?? (goals[0] == goals[1])
        if needsWinner && stillLevel && (rules.shootout || aggregate != nil) {
            let kicks = shootout(sides: sides, tuning: tuning, rng: &rng)
            result.homeShootout = kicks.home
            result.awayShootout = kicks.away
        }

        records.sort { ($0.minute, $0.team) < ($1.minute, $1.team) }
        result.homeGoals = goals[0]
        result.awayGoals = goals[1]
        result.goals = records

        let share = possessionShare(sides: sides, rng: &rng)
        var stats = [TeamMatchStats(), TeamMatchStats()]
        let lengthFactor = Double(playedMinutes) / 90
        for t in 0..<2 {
            let lambda = (t == 0 ? expected.home : expected.away) * lengthFactor
            stats[t] = teamStats(side: &sides[t], goals: goals[t], expected: lambda, share: t == 0 ? share : 1 - share,
                                 rules: rules, lengthFactor: lengthFactor, tuning: tuning, rng: &rng)
        }
        for t in 0..<2 {
            stats[t].saves = max(0, stats[1 - t].shotsOnTarget - goals[1 - t])
            sides[t].creditKeeper(saves: stats[t].saves)
        }
        result.homeStats = stats[0]
        result.awayStats = stats[1]
        result.shots = shotRecords(sides: sides, stats: stats, goals: records, rng: &rng)

        let average = (sides[0].averageRating + sides[1].averageRating) / 2
        for t in 0..<2 {
            sides[t].finish(minutes: playedMinutes, scored: goals[t], conceded: goals[1 - t], matchAverage: average,
                            tuning: tuning, rng: &rng)
        }
        var best = -1
        var bestRating = -1.0
        for side in sides {
            for man in side.men {
                result.lines.append(man.line(team: side.team))
                if man.played && man.stats.rating > bestRating {
                    bestRating = man.stats.rating
                    best = man.id
                }
            }
        }
        result.playerOfTheMatchID = best
        return result
    }

    /// Expected goals of each side over ninety minutes.
    static func expectedGoals(home: MatchTeamSetup, away: MatchTeamSetup, neutralVenue: Bool = false,
                              tuning: Tuning = .standard) -> (home: Double, away: Double) {
        expectedGoals(home: Side(home, team: 0, tuning: tuning), away: Side(away, team: 1, tuning: tuning),
                      neutralVenue: neutralVenue, tuning: tuning)
    }

    private static func expectedGoals(home: Side, away: Side, neutralVenue: Bool, tuning: Tuning) -> (home: Double, away: Double) {
        func lambda(_ attacker: Side, _ defender: Side, venue: Double) -> Double {
            var value = tuning.baseGoals * venue * exp(tuning.strengthExponent * (attacker.attack - defender.defence))
            value *= tuning.mentalityScored[attacker.mentality] * tuning.mentalityConceded[defender.mentality]
            value *= 1 + (attacker.pressing - 0.5) * tuning.pressingScored
            value *= 1 + (defender.pressing - 0.5) * tuning.pressingConceded
            return clamp(value, tuning.minExpectedGoals, tuning.maxExpectedGoals)
        }
        let edge = neutralVenue ? 1 : tuning.homeAdvantage
        return (lambda(home, away, venue: edge), lambda(away, home, venue: 1 / edge))
    }

    private static func makeGoal(team: Int, minute: Int, sides: inout [Side], tuning: Tuning, rng: inout SeededRandom) -> GoalRecord {
        if rng.chance(tuning.ownGoalShare), let culprit = sides[1 - team].pick(at: minute, weight: \.ownGoalWeight, excluding: -1, rng: &rng) {
            let man = sides[1 - team].men[culprit]
            return GoalRecord(team: team, scorerID: man.id, scorerName: man.name, assistID: nil, minute: minute, ownGoal: true, penalty: false)
        }
        guard let scorer = sides[team].pick(at: minute, weight: \.scoreWeight, excluding: -1, rng: &rng) else {
            return GoalRecord(team: team, scorerID: -1, scorerName: "", assistID: nil, minute: minute, ownGoal: false, penalty: false)
        }
        let penalty = rng.chance(tuning.penaltyGoalShare)
        var assistID: Int?
        if !penalty && rng.chance(tuning.assistedShare),
           let helper = sides[team].pick(at: minute, weight: \.assistWeight, excluding: scorer, rng: &rng) {
            sides[team].men[helper].stats.assists += 1
            sides[team].men[helper].stats.keyPasses += 1
            assistID = sides[team].men[helper].id
        }
        sides[team].men[scorer].stats.goals += 1
        let man = sides[team].men[scorer]
        return GoalRecord(team: team, scorerID: man.id, scorerName: man.name, assistID: assistID, minute: minute,
                          ownGoal: false, penalty: penalty)
    }

    private static func shootout(sides: [Side], tuning: Tuning, rng: inout SeededRandom) -> (home: Int, away: Int) {
        func chance(_ kicker: Side, _ keeper: Side) -> Double {
            clamp(tuning.penaltyConversion + (kicker.finishing - keeper.keeperRating) * 0.002, 0.6, 0.9)
        }
        let p = [chance(sides[0], sides[1]), chance(sides[1], sides[0])]
        var scored = [0, 0]
        for round in 0..<5 {
            for t in 0..<2 {
                if rng.chance(p[t]) { scored[t] += 1 }
                // Stop as soon as the side behind cannot catch up any more.
                let left = [4 - round, t == 0 ? 5 - round : 4 - round]
                if scored[0] > scored[1] + left[1] || scored[1] > scored[0] + left[0] { return (scored[0], scored[1]) }
            }
        }
        while scored[0] == scored[1] {
            if rng.chance(p[0]) { scored[0] += 1 }
            if rng.chance(p[1]) { scored[1] += 1 }
        }
        return (scored[0], scored[1])
    }

    private static func possessionShare(sides: [Side], rng: inout SeededRandom) -> Double {
        let quality = (sides[0].midfield - sides[1].midfield) * 0.008
        return clamp(0.5 + quality + sides[0].possessionBias - sides[1].possessionBias + rng.gaussian() * 0.035, 0.3, 0.7)
    }

    private static func teamStats(side: inout Side, goals: Int, expected: Double, share: Double, rules: MatchRules,
                                  lengthFactor: Double, tuning: Tuning, rng: inout SeededRandom) -> TeamMatchStats {
        var s = TeamMatchStats()
        s.goals = goals
        let misses = rng.poisson(tuning.shotsBase * lengthFactor + expected * tuning.shotsPerExpectedGoal)
        s.shots = goals + misses
        var onTarget = goals
        for _ in 0..<misses where rng.chance(tuning.onTargetShare) { onTarget += 1 }
        s.shotsOnTarget = onTarget
        s.xg = expected * rng.double(0.85, 1.15)
        let passes = max(120, (780 + rng.gaussian() * 60) * share * (0.8 + side.midfield / 350) * lengthFactor)
        s.passes = Int(passes)
        s.passesCompleted = Int(passes * clamp(0.6 + side.passing / 400 + share * 0.12, 0.6, 0.93))
        s.fouls = rng.poisson(tuning.foulsPerTeam * side.aggression * lengthFactor) + side.yellowCards + side.redCards
        s.corners = rng.poisson(1.8 + Double(s.shots) * 0.28)
        s.offsides = rules.offside ? rng.poisson(1.9 * lengthFactor) : 0
        s.yellowCards = side.yellowCards
        s.redCards = side.redCards
        // The engine counts sixty ticks a second while a side has the ball; about three fifths of the clock.
        s.possessionTicks = Int(rules.halfSeconds * 2 * 60 * 0.62 * lengthFactor * share)
        s.tackles = rng.poisson(17 * lengthFactor)
        side.spread(stats: s, minutes: Int(90 * lengthFactor), rng: &rng)
        return s
    }

    private static func shotRecords(sides: [Side], stats: [TeamMatchStats], goals: [GoalRecord],
                                    rng: inout SeededRandom) -> [ShotRecord] {
        var shots: [ShotRecord] = []
        // The home side attacks towards +x for the whole chart, as a shot map is drawn.
        func spot(_ team: Int, close: Bool, rng: inout SeededRandom) -> Vec2 {
            let distance = close ? rng.double(3, 15) : rng.double(8, 30)
            let direction = team == 0 ? 1.0 : -1.0
            return Vec2((Pitch.halfLength - distance) * direction, rng.gaussian() * (close ? 6 : 11))
        }
        for goal in goals where !goal.ownGoal {
            shots.append(ShotRecord(team: goal.team, player: goal.scorerID, position: goal.penalty
                                    ? Vec2((Pitch.halfLength - Pitch.penaltySpotDistance) * (goal.team == 0 ? 1 : -1), 0)
                                    : spot(goal.team, close: true, rng: &rng),
                                    xg: goal.penalty ? 0.76 : rng.double(0.12, 0.6), onTarget: true, goal: true, minute: goal.minute))
        }
        for t in 0..<2 {
            let scored = goals.filter { $0.team == t && !$0.ownGoal }.count
            let misses = max(0, stats[t].shots - scored)
            var onTargetLeft = max(0, stats[t].shotsOnTarget - scored)
            for _ in 0..<misses {
                let minute = rng.int(1...90)
                guard let shooter = sides[t].pick(at: minute, weight: \.scoreWeight, excluding: -1, rng: &rng) else { continue }
                let onTarget = onTargetLeft > 0
                if onTarget { onTargetLeft -= 1 }
                shots.append(ShotRecord(team: t, player: sides[t].men[shooter].id, position: spot(t, close: false, rng: &rng),
                                        xg: rng.double(0.02, 0.16), onTarget: onTarget, goal: false, minute: minute))
            }
        }
        shots.sort { ($0.minute, $0.team) < ($1.minute, $1.team) }
        return shots
    }
}

// MARK: - One side of a quick match

private struct Man {
    var id: Int
    var name: String
    var position: Position
    var line: PitchLine
    var isKeeper = false
    /// Rating at the slot played, after form, morale and fitness.
    var rating = 0.0
    var scoreWeight = 0.0
    var assistWeight = 0.0
    var ownGoalWeight = 0.0
    var cardWeight = 0.0
    var passWeight = 0.0
    var stamina = 60.0
    var startCondition = 1.0
    /// Minutes between which the player is on the pitch; `on` is -1 for an unused substitute.
    var on = -1
    var off = 1_000
    var yellowCards = 0
    var sentOff = false
    var injured = false
    var stats = PlayerMatchStats()

    var played: Bool { on >= 0 }

    func isOn(at minute: Int) -> Bool { on >= 0 && on <= minute && minute < off }

    func line(team: Int) -> PlayerMatchLine {
        PlayerMatchLine(playerID: id, team: team, name: name, position: position, played: played, stats: stats,
                        yellowCards: yellowCards, sentOff: sentOff, injured: injured,
                        conditionLeft: played ? clamp(startCondition * (1 - stats.minutes / 90 * (0.42 - stamina * 0.0022)), 0.2, 1) : startCondition)
    }
}

private struct Side {
    var team: Int
    var men: [Man] = []
    var attack = 0.0
    var defence = 0.0
    var midfield = 0.0
    var keeperRating = 0.0
    var finishing = 0.0
    var passing = 0.0
    var aggression = 1.0
    var averageRating = 0.0
    var mentality = 2
    var pressing = 0.5
    var possessionBias = 0.0
    var substitutionsLeft = 0
    var yellowCards = 0
    var redCards = 0

    init(_ setup: MatchTeamSetup, team: Int, tuning: QuickSim.Tuning) {
        self.team = team
        let slots = setup.tactic.formation.slots
        var sums = [0.0, 0.0, 0.0, 0.0]
        var counts = [0.0, 0.0, 0.0, 0.0]
        var finishingSum = 0.0, passingSum = 0.0, aggressionSum = 0.0, total = 0.0
        for (i, p) in setup.starters.prefix(11).enumerated() {
            let slot = i < slots.count ? slots[i].position : p.position
            var man = Side.man(p, at: slot, tuning: tuning)
            man.isKeeper = i == 0
            man.on = 0
            men.append(man)
            sums[slot.line.rawValue] += man.rating
            counts[slot.line.rawValue] += 1
            total += man.rating
            if i > 0 {
                finishingSum += Double(p.attributes.finishing + p.attributes.composure) / 2
                passingSum += Double(p.attributes.shortPassing)
                aggressionSum += Double(p.attributes.aggression)
            }
        }
        for p in setup.bench {
            men.append(Side.man(p, at: p.position, tuning: tuning))
        }
        func average(_ line: PitchLine, fallback: Double) -> Double {
            counts[line.rawValue] > 0 ? sums[line.rawValue] / counts[line.rawValue] : fallback
        }
        let starters = Double(max(1, min(11, setup.starters.count)))
        averageRating = total / starters
        let outfield = max(1, starters - 1)
        keeperRating = average(.goalkeeper, fallback: averageRating * 0.5)
        let back = average(.defence, fallback: averageRating)
        midfield = average(.midfield, fallback: averageRating)
        let front = average(.attack, fallback: averageRating)
        // A side short of players is weaker everywhere.
        let shortfall = (11 - starters) * 2.5
        attack = tuning.attackFromAttack * front + tuning.attackFromMidfield * midfield + tuning.attackFromDefence * back - shortfall
        defence = tuning.defenceFromDefence * back + tuning.defenceFromKeeper * keeperRating + tuning.defenceFromMidfield * midfield - shortfall
        finishing = finishingSum / outfield
        passing = passingSum / outfield
        aggression = clamp(aggressionSum / outfield / 60, 0.6, 1.5)
        mentality = setup.tactic.mentality.rawValue
        pressing = Double(setup.tactic.pressing) / 100
        possessionBias = Double(50 - setup.tactic.tempo) / 50 * 0.04 + (pressing - 0.5) * 0.04
    }

    private static func man(_ p: Player, at slot: Position, tuning: QuickSim.Tuning) -> Man {
        let a = p.attributes
        var man = Man(id: p.id, name: p.shirtName, position: p.position, line: slot.line)
        let mood = 1 + Double(p.form - 50) / 50 * tuning.formWeight + Double(p.morale - 60) / 40 * tuning.moraleWeight
        let legs = 1 - tuning.fitnessWeight + tuning.fitnessWeight * Double(p.fitness) / 100
        man.rating = Double(p.rating(at: slot)) * mood * legs
        man.stamina = Double(a.stamina)
        man.startCondition = clamp(0.55 + Double(p.fitness) / 100 * 0.45, 0.55, 1)
        let shooting = Double(a.finishing + a.shooting) / 140
        let creating = Double(a.vision + a.shortPassing) / 140
        switch slot.line {
        case .goalkeeper:
            man.scoreWeight = 0
            man.assistWeight = 0.02
            man.ownGoalWeight = 0.6
            man.cardWeight = 0.15
            man.passWeight = 0.5
        case .defence:
            man.scoreWeight = 0.1 * shooting * shooting + Double(a.heading) / 2_000
            man.assistWeight = (slot.isWide ? 0.55 : 0.25) * creating * creating
            man.ownGoalWeight = 1.6
            man.cardWeight = 1.2
            man.passWeight = 1.0
        case .midfield:
            man.scoreWeight = (slot == .am ? 0.62 : (slot == .dm ? 0.22 : 0.42)) * shooting * shooting
            man.assistWeight = (slot == .dm ? 0.6 : 1.0) * creating * creating
            man.ownGoalWeight = 0.6
            man.cardWeight = slot == .dm ? 1.3 : 1.0
            man.passWeight = 1.3
        case .attack:
            man.scoreWeight = (slot == .st ? 1.25 : 0.85) * shooting * shooting
            man.assistWeight = (slot == .st ? 0.55 : 0.9) * creating * creating
            man.ownGoalWeight = 0.15
            man.cardWeight = 0.7
            man.passWeight = 0.75
        }
        man.cardWeight *= 0.5 + Double(a.aggression) / 100 + Double(20 - p.personality.temperament) / 40
        return man
    }

    /// Index of a player on the pitch at that minute, drawn with the given weights.
    func pick(at minute: Int, weight: KeyPath<Man, Double>, excluding: Int, rng: inout SeededRandom) -> Int? {
        var total = 0.0
        for (i, man) in men.enumerated() where i != excluding && man.isOn(at: minute) { total += man[keyPath: weight] }
        guard total > 0 else { return nil }
        var r = rng.unit() * total
        var last: Int?
        for (i, man) in men.enumerated() where i != excluding && man.isOn(at: minute) {
            r -= man[keyPath: weight]
            last = i
            if r < 0 { return i }
        }
        return last
    }

    /// Cards and injuries are settled before the goals, so that nobody scores after leaving the pitch.
    mutating func planDiscipline(rules: MatchRules, tuning: QuickSim.Tuning, rng: inout SeededRandom) {
        substitutionsLeft = max(0, rules.substitutions)
        // Bookings are dealt in the order they happen, so that a dismissed player collects nothing more.
        var bookings: [(minute: Int, red: Bool)] = (0..<rng.poisson(tuning.yellowsPerTeam * aggression)).map { _ in
            (rng.int(8...90), false)
        }
        if rng.chance(tuning.straightRedChance * aggression) { bookings.append((rng.int(15...90), true)) }
        bookings.sort { $0.minute < $1.minute }
        for booking in bookings {
            guard let i = pick(at: booking.minute, weight: \.cardWeight, excluding: -1, rng: &rng) else { continue }
            if booking.red {
                sendOff(i, at: booking.minute)
            } else if men[i].yellowCards == 0 || rng.chance(tuning.secondYellowChance) {
                men[i].yellowCards += 1
                yellowCards += 1
                if men[i].yellowCards == 2 { sendOff(i, at: booking.minute) }
            }
        }
        if rules.injuries && rng.chance(tuning.injuryChancePerTeam) {
            let minute = rng.int(5...88)
            if let i = pick(at: minute, weight: \.passWeight, excluding: -1, rng: &rng) {
                men[i].injured = true
                men[i].off = minute
                bringOn(for: i, at: minute)
            }
        }
    }

    private mutating func sendOff(_ i: Int, at minute: Int) {
        men[i].sentOff = true
        men[i].off = min(men[i].off, minute)
        redCards += 1
    }

    /// Three changes in the last half hour, the most tired legs first.
    mutating func planSubstitutions(rules: MatchRules, rng: inout SeededRandom) {
        for _ in 0..<min(3, substitutionsLeft) {
            let minute = rng.int(58...84)
            var tired = -1
            var worst = Double.infinity
            for (i, man) in men.enumerated() where man.isOn(at: minute) && !man.isKeeper && man.on == 0 {
                let legs = man.startCondition * 100 + man.stamina * 0.4 + rng.unit() * 25
                if legs < worst {
                    worst = legs
                    tired = i
                }
            }
            guard tired >= 0 else { return }
            if bringOn(for: tired, at: minute) { men[tired].off = minute }
        }
    }

    @discardableResult
    private mutating func bringOn(for leaving: Int, at minute: Int) -> Bool {
        guard substitutionsLeft > 0 else { return false }
        let wantsKeeper = men[leaving].isKeeper
        var chosen = -1
        var best = -Double.infinity
        for (i, man) in men.enumerated() where i >= 11 && !man.played && (man.position == .gk) == wantsKeeper {
            let value = man.rating + (man.position.line == men[leaving].line ? 12 : 0)
            if value > best {
                best = value
                chosen = i
            }
        }
        guard chosen >= 0 else { return false }
        men[chosen].on = minute
        men[chosen].line = men[leaving].line
        men[chosen].isKeeper = wantsKeeper
        men[chosen].scoreWeight = men[leaving].scoreWeight
        men[chosen].assistWeight = men[leaving].assistWeight
        men[chosen].cardWeight *= 0.6
        substitutionsLeft -= 1
        return true
    }

    /// Hands the team totals out to the players who were on the pitch.
    mutating func spread(stats: TeamMatchStats, minutes: Int, rng: inout SeededRandom) {
        var passTotal = 0.0, shotTotal = 0.0
        for i in men.indices where men[i].played {
            let time = Double(min(men[i].off, minutes) - men[i].on) / 90
            men[i].stats.minutes = Double(min(men[i].off, minutes) - men[i].on)
            passTotal += men[i].passWeight * time
            shotTotal += men[i].scoreWeight * time
        }
        let accuracy = stats.passes > 0 ? Double(stats.passesCompleted) / Double(stats.passes) : 0.8
        for i in men.indices where men[i].played {
            let time = men[i].stats.minutes / 90
            let passShare = passTotal > 0 ? men[i].passWeight * time / passTotal : 0
            let shotShare = shotTotal > 0 ? men[i].scoreWeight * time / shotTotal : 0
            var s = men[i].stats
            s.passes = Int((Double(stats.passes) * passShare).rounded())
            s.passesCompleted = min(s.passes, Int((Double(s.passes) * clamp(accuracy + rng.gaussian() * 0.04, 0.4, 1)).rounded()))
            s.shots = max(s.goals, Int((Double(stats.shots) * shotShare).rounded()))
            s.shotsOnTarget = max(s.goals, min(s.shots, Int((Double(stats.shotsOnTarget) * shotShare).rounded())))
            let defending = men[i].line == .defence || men[i].position == .dm ? 1.5 : (men[i].line == .attack ? 0.4 : 1.0)
            s.tackles = men[i].isKeeper ? 0 : Int((Double(stats.tackles) / 10 * defending * time + rng.unit() * 0.8).rounded(.down))
            s.tacklesWon = Int((Double(s.tackles) * 0.62).rounded())
            s.interceptions = men[i].isKeeper ? 0 : Int((defending * 1.4 * time + rng.unit() * 0.9).rounded(.down))
            s.fouls = men[i].yellowCards + (men[i].sentOff ? 1 : 0)
            s.touches = Int(Double(s.passes) * 1.25) + s.shots + s.tackles
            s.turnovers = max(0, s.passes - s.passesCompleted)
            s.distance = time * (men[i].isKeeper ? 4_200 : 9_300 + men[i].stamina * 22)
            men[i].stats = s
        }
    }

    mutating func creditKeeper(saves: Int) {
        // With a change of goalkeeper the saves go to whoever finished the match.
        if let keeper = men.lastIndex(where: { $0.isKeeper && $0.played }) { men[keeper].stats.saves = saves }
    }

    mutating func finish(minutes: Int, scored: Int, conceded: Int, matchAverage: Double, tuning: QuickSim.Tuning,
                         rng: inout SeededRandom) {
        let margin = Double(clamp(scored - conceded, -3, 3))
        for i in men.indices where men[i].played {
            let man = men[i]
            var rating = tuning.ratingBase + margin * 0.18 + (man.rating - matchAverage) * 0.025 + rng.gaussian() * tuning.ratingNoise
            rating += Double(man.stats.goals) * tuning.ratingPerGoal + Double(man.stats.assists) * tuning.ratingPerAssist
            if man.isKeeper || man.line == .defence {
                rating += conceded == 0 ? 0.5 : -Double(min(conceded, 5)) * (man.isKeeper ? 0.16 : 0.12)
            }
            rating += Double(man.stats.saves) * 0.13
            rating -= Double(man.yellowCards) * 0.3 + (man.sentOff ? 1.4 : 0)
            // Short appearances leave little to judge.
            if man.stats.minutes < 25 { rating = 6 + (rating - 6) * 0.5 }
            men[i].stats.rating = clamp((rating * 10).rounded() / 10, 3, 10)
        }
    }
}
