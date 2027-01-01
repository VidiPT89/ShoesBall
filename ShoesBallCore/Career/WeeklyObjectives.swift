import Foundation

/// One of the week's targets: a count kept by the profile has to grow by a given amount before the week is out.
struct WeeklyObjective: Codable, Hashable, Identifiable {
    var metric: String
    /// What the count stood at when the week began.
    var baseline: Int
    var target: Int

    var id: String { metric }
    var text: KeyedText { KeyedText("weekly.goal." + metric, [.number(target)]) }
}

/// Three targets for one calendar week, the same for everybody, chosen from the number of the week alone.
struct WeeklyObjectives: Codable, Hashable {
    var week: Int
    var objectives: [WeeklyObjective]
    /// True once the finished week has been counted.
    var counted = false

    /// What a week can ask for, with a target an evening or two of play reaches.
    static let pool: [(metric: ProfileMetric, targets: [Int])] = [
        (.matches, [4, 6, 8]), (.wins, [2, 3, 4]), (.goals, [5, 8, 10]), (.assists, [3, 4, 5]),
        (.cleanSheets, [1, 2]), (.dailyCompleted, [2, 3, 4]),
    ]

    static let allKeys = pool.map { "weekly.goal." + $0.metric.rawValue }

    /// Weeks run from Monday: day 0 of the day count was a Thursday.
    static func week(of date: DailyDate) -> Int {
        let shifted = date.dayNumber + 3
        return shifted >= 0 ? shifted / 7 : (shifted - 6) / 7
    }

    static func make(week: Int, profile: Profile) -> WeeklyObjectives {
        var rng = SeededRandom(seed: stableHash("weekly-objectives-\(week)"))
        var choices = pool
        rng.shuffle(&choices)
        let objectives = choices.prefix(3).map { choice in
            WeeklyObjective(metric: choice.metric.rawValue, baseline: profile.value(of: choice.metric), target: rng.pick(choice.targets))
        }
        return WeeklyObjectives(week: week, objectives: objectives)
    }
}

extension Profile {
    /// How far an objective has come, never past its target.
    func progress(of objective: WeeklyObjective) -> Int {
        guard let metric = ProfileMetric(rawValue: objective.metric) else { return 0 }
        return min(objective.target, max(0, value(of: metric) - objective.baseline))
    }

    var weeklyAllDone: Bool {
        guard let weekly, !weekly.objectives.isEmpty else { return false }
        return weekly.objectives.allSatisfy { progress(of: $0) >= $0.target }
    }

    /// Starts the objectives of the week a date falls in, when they are not already the ones running.
    mutating func refreshWeekly(on date: DailyDate) {
        let week = WeeklyObjectives.week(of: date)
        // A clock set back does not hand out the same week twice.
        guard week > (weekly?.week ?? Int.min) else { return }
        weekly = WeeklyObjectives.make(week: week, profile: self)
    }

    /// Objectives written by an earlier version may ask for something that no longer exists: they are dealt again.
    mutating func repairWeekly() {
        guard let current = weekly else { return }
        let known = Set(WeeklyObjectives.pool.map(\.metric.rawValue))
        if !current.objectives.allSatisfy({ known.contains($0.metric) }) {
            weekly = WeeklyObjectives.make(week: current.week, profile: self)
        }
    }

    /// Counts the week once, the moment its last objective is met.
    mutating func settleWeekly() {
        guard weeklyAllDone, weekly?.counted == false else { return }
        weekly?.counted = true
        weeksCompleted += 1
    }
}
