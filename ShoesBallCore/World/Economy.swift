import Foundation

/// Money in the world: wages, values and club budgets, all derived from quality and reputation.
enum Economy {
    /// Typical yearly turnover unit of a club of this reputation. Budgets and balances are multiples of it.
    static func scale(reputation: Int) -> Int {
        Int(250_000 * exp(Double(reputation - 30) * 0.05))
    }

    /// Squad level a club of this reputation is built around.
    static func squadLevel(reputation: Int) -> Double {
        40 + Double(reputation) * 0.46
    }

    static func weeklyWage(overall: Int, age: Int, reputation: Int, variation: Double = 1) -> Int {
        var wage = 300 * exp(Double(overall - 50) * 0.11)
        if age <= 20 { wage *= 0.7 }
        if age >= 31 { wage *= 1.1 }
        wage *= 0.85 + Double(reputation) / 100 * 0.3
        return max(50, Int((wage * variation / 10).rounded()) * 10)
    }

    /// Weekly wage bill a club of this reputation can carry.
    static func wageBudget(reputation: Int) -> Int {
        let level = Int(squadLevel(reputation: reputation).rounded()) - 2
        return weeklyWage(overall: level, age: 26, reputation: reputation) * 25 * 12 / 10
    }

    static func marketValue(of player: Player, seasonYear: Int) -> Int {
        let overall = player.overall
        var value = 20_000 * exp(Double(overall - 50) * 0.16)
        let age = player.age
        let ageFactor: Double
        switch age {
        case ..<20: ageFactor = 1.25
        case 20...23: ageFactor = 1.35
        case 24...27: ageFactor = 1.2
        case 28...29: ageFactor = 1.0
        case 30...31: ageFactor = 0.7
        case 32...33: ageFactor = 0.42
        default: ageFactor = 0.2
        }
        value *= ageFactor
        value *= 1 + Double(max(0, player.potential - overall)) * 0.045
        let yearsLeft = player.contractEndYear - seasonYear
        if player.clubID < 0 || yearsLeft <= 0 {
            value *= 0.55
        } else if yearsLeft == 1 {
            value *= 0.8
        }
        if player.position == .gk { value *= 0.8 }
        return max(1_000, Int((value / 1_000).rounded()) * 1_000)
    }

    static func releaseClause(value: Int, reputation: Int) -> Int {
        let multiple = 1.8 + Double(reputation) / 100
        return Int((Double(value) * multiple / 10_000).rounded()) * 10_000
    }
}

extension Economy {
    /// Weeks of income and wages in a season.
    static let weeksPerSeason = SeasonState.length / 7

    /// Broadcasting and sponsorship money a club receives every week.
    static func weeklyIncome(reputation: Int) -> Int {
        wageBudget(reputation: reputation) * 82 / 100
    }

    /// Gate receipts of one home match.
    static func gateReceipts(for club: Club) -> Int {
        let season = Double(wageBudget(reputation: club.reputation) * weeksPerSeason) * 0.2
        return Int(season / 15 * (0.85 + Double(club.stadium.atmosphere) * 0.05))
    }

    /// Prize for a final league position (0 = champion).
    static func leaguePrize(position: Int, division: Int, reputation: Int) -> Int {
        let share = Double(World.clubsPerDivision - position) / Double(World.clubsPerDivision)
        return Int(Double(scale(reputation: reputation)) * share * (division == 0 ? 0.3 : 0.15))
    }

    /// Owners cover the worst losses and take out the largest surpluses, so that no club
    /// drifts out of the range its size justifies.
    static func balanceBounds(reputation: Int) -> ClosedRange<Int> {
        let unit = scale(reputation: reputation)
        return -unit...(unit * 5)
    }

    static func transferBudget(balance: Int, reputation: Int) -> Int {
        let unit = scale(reputation: reputation)
        return clamp(balance * 45 / 100, unit * 15 / 100, unit * 3)
    }
}
