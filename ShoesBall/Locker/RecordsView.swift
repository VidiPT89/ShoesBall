import SwiftUI

/// All-time numbers and the best marks set so far.
struct RecordsView: View {
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    /// How the statistic lines are grouped, by the last part of their key. A line the core adds later
    /// and that is not listed here lands in the last group, so nothing is ever left out.
    private static let groups: [(name: String, stats: [String])] = [
        ("results", ["matches", "wins", "draws", "losses"]),
        ("goals", ["goals", "goalsAgainst", "assists", "hatTricks", "penaltyGoals", "freeKickGoals"]),
        ("discipline", ["yellowCards", "redCards"]),
        ("feats", ["cleanSheets", "comebacks", "shootoutWins", "trophies", "seasonsCompleted", "dailyCompleted"]),
    ]

    var body: some View {
        let profile = model.profile.profile
        ScreenScaffold(title: lang.t("menu.records")) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                SectionHeader(text: lang.t("lk.records.allTime"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: Tokens.Space.m, alignment: .top)], spacing: Tokens.Space.m) {
                    ForEach(RecordsView.groups, id: \.name) { group in
                        statCard(group.name, lines: lines(of: group.name, in: profile), ratios: ratios(of: group.name, stats: profile.stats))
                    }
                }
                SectionHeader(text: lang.t("lk.records.best"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: Tokens.Space.m, alignment: .top)], spacing: Tokens.Space.m) {
                    ForEach(RecordKind.allCases, id: \.self) { kind in
                        recordCard(kind, record: profile.record(kind))
                    }
                }
            }
        }
    }

    // MARK: - Statistics

    private func lines(of group: String, in profile: Profile) -> [ProfileStatLine] {
        let listed = Set(RecordsView.groups.flatMap(\.stats))
        let wanted = RecordsView.groups.first { $0.name == group }?.stats ?? []
        let isLast = group == RecordsView.groups.last?.name
        return profile.statLines.filter { line in
            let stat = line.key.split(separator: ".").last.map(String.init) ?? line.key
            return wanted.contains(stat) || (isLast && !listed.contains(stat))
        }
    }

    /// The averages that go with a group. Without a match played there is nothing to divide by.
    private func ratios(of group: String, stats: AllTimeStats) -> [(label: String, value: String)] {
        let played = stats.matches
        func perMatch(_ total: Int) -> String {
            guard played > 0 else { return "-" }
            return (Double(total) / Double(played)).formatted(.number.precision(.fractionLength(2)).locale(lang.locale))
        }
        func share(_ part: Int, of whole: Int) -> String {
            guard whole > 0 else { return "-" }
            return (Double(part) / Double(whole)).formatted(.percent.precision(.fractionLength(0)).locale(lang.locale))
        }
        switch group {
        case "results": return [(lang.t("lk.records.winRate"), share(stats.wins, of: played))]
        case "goals": return [(lang.t("lk.records.goalsPerMatch"), perMatch(stats.goals)),
                              (lang.t("lk.records.concededPerMatch"), perMatch(stats.goalsAgainst))]
        case "discipline": return [(lang.t("lk.records.cardsPerMatch"), perMatch(stats.yellowCards + stats.redCards))]
        default: return [(lang.t("lk.records.shootoutRate"), share(stats.shootoutWins, of: stats.shootoutsPlayed))]
        }
    }

    private func statCard(_ group: String, lines: [ProfileStatLine], ratios: [(label: String, value: String)]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                Text(lang.t("lk.records.group.\(group)"))
                    .font(Tokens.title(.headline))
                    .foregroundStyle(Tokens.text)
                    .accessibilityAddTraits(.isHeader)
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 92), spacing: Tokens.Space.s, alignment: .top)], spacing: Tokens.Space.s) {
                    ForEach(lines, id: \.key) { line in
                        LockerFigure(value: line.value.formatted(.number.locale(lang.locale)), label: lang.t(line.key))
                    }
                }
                ForEach(ratios, id: \.label) { ratio in
                    HStack {
                        Text(ratio.label)
                            .font(Tokens.body(.subheadline))
                            .foregroundStyle(Tokens.textSecondary)
                        Spacer(minLength: Tokens.Space.m)
                        Text(verbatim: ratio.value)
                            .font(Tokens.number(.subheadline))
                            .foregroundStyle(Tokens.text)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("lk.records.group.\(group)")
    }

    // MARK: - Records

    private static func icon(_ kind: RecordKind) -> String {
        switch kind {
        case .biggestWin: return "flag.checkered"
        case .mostGoalsInMatch: return "soccerball"
        case .mostGoalsByPlayer: return "figure.soccer"
        case .mostAssistsInMatch: return "arrow.triangle.branch"
        case .biggestComeback: return "arrow.uturn.up"
        case .highestRating: return "star.fill"
        case .longestUnbeatenRun: return "shield.fill"
        case .longestWinningRun: return "bolt.fill"
        case .longestCleanSheetRun: return "lock.fill"
        case .bestDailyStreak: return "calendar"
        }
    }

    /// What the number of a record counts.
    private static func unit(_ kind: RecordKind) -> String {
        switch kind {
        case .biggestWin: return "margin"
        case .mostGoalsInMatch, .mostGoalsByPlayer: return "goals"
        case .mostAssistsInMatch: return "assists"
        case .biggestComeback: return "deficit"
        case .highestRating: return "rating"
        case .longestUnbeatenRun, .longestWinningRun, .longestCleanSheetRun: return "matches"
        case .bestDailyStreak: return "days"
        }
    }

    private func value(_ record: ProfileRecord) -> String {
        // Ratings are stored in tenths of a point.
        record.kind == .highestRating
            ? (Double(record.value) / 10).formatted(.number.precision(.fractionLength(1)).locale(lang.locale))
            : record.value.formatted(.number.locale(lang.locale))
    }

    private func recordCard(_ kind: RecordKind, record: ProfileRecord?) -> some View {
        Card(padding: Tokens.Space.m) {
            HStack(alignment: .top, spacing: Tokens.Space.m) {
                Image(systemName: RecordsView.icon(kind))
                    .font(.headline.weight(.bold))
                    .foregroundStyle(record == nil ? Tokens.textFaint : Tokens.onAccent)
                    .frame(width: 44, height: 44)
                    .background {
                        if record == nil { Circle().fill(Tokens.surfaceStrong) } else { Circle().fill(Tokens.brandGradient) }
                    }
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(lang.t(kind.key))
                        .font(Tokens.body(.subheadline, weight: .semibold))
                        .foregroundStyle(Tokens.text)
                        .fixedSize(horizontal: false, vertical: true)
                    if let record {
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text(verbatim: value(record))
                                .font(Tokens.number(.title2, weight: .heavy))
                                .foregroundStyle(Tokens.accent)
                            Text(lang.t("lk.unit.\(RecordsView.unit(kind))"))
                                .font(Tokens.body(.caption))
                                .foregroundStyle(Tokens.textSecondary)
                        }
                        if !record.score.isEmpty {
                            Text(verbatim: record.opponent.isEmpty ? record.score : lang.t("lk.records.against", record.score, record.opponent))
                                .font(Tokens.body(.caption, weight: .semibold))
                                .foregroundStyle(Tokens.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        if let date = record.date {
                            Text(verbatim: lang.day(date))
                                .font(Tokens.body(.caption))
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    } else {
                        Text(lang.t("lk.records.empty"))
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, minHeight: 76, alignment: .topLeading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("lk.record.\(kind.rawValue)")
    }
}
