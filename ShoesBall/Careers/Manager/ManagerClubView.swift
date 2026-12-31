import SwiftUI

/// The club beyond the squad: what the board wants, the money, every competition, the calendar and the past.
struct ManagerClubView: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private var career: ManagerCareer { session.career }

    var body: some View {
        @Bindable var session = session
        ManagerPage {
            ScrollView(.horizontal, showsIndicators: false) {
                ChoiceBar(options: ClubTab.allCases.map { ($0, lang.t("mgr.club.tab." + $0.rawValue)) }, selection: $session.clubTab, identifier: "mgr.club.tab")
            }
            switch session.clubTab {
            case .board:
                boardCard
                financesCard
            case .competitions: competitions
            case .calendar: calendar
            case .history: history
            }
        }
    }

    // MARK: Board and money

    private func progressText(_ objective: BoardObjective) -> String {
        let value = career.progress(of: objective)
        switch objective.kind {
        case .leaguePosition: return lang.t("mgr.objective.progress.leaguePosition", value)
        case .cupRound: return lang.t("mgr.objective.progress.cupRound", max(0, value + 1))
        case .finances: return lang.t("mgr.objective.progress.finances", lang.money(value))
        case .youthMinutes: return lang.t("mgr.objective.progress.youthMinutes", value, objective.target)
        }
    }

    private var boardCard: some View {
        let board = career.board
        return Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                HStack {
                    SectionHeader(text: lang.t("mgr.club.confidence"))
                    Spacer(minLength: 0)
                    if board.lastChange != 0 {
                        Label {
                            Text(verbatim: board.lastChange > 0 ? "+\(board.lastChange)" : "\(board.lastChange)")
                        } icon: {
                            Image(systemName: board.lastChange > 0 ? "arrow.up.right" : "arrow.down.right")
                        }
                        .font(Tokens.number(.caption, weight: .bold))
                        .foregroundStyle(Tokens.text)
                        .accessibilityLabel(lang.t("mgr.club.confidence.change", board.lastChange > 0 ? "+\(board.lastChange)" : "\(board.lastChange)"))
                    }
                    Text(verbatim: "\(board.confidence)").font(Tokens.number(.title3, weight: .bold)).foregroundStyle(Tokens.text)
                }
                MeterBar(value: Double(board.confidence) / 100, tint: CareerStyle.tone(board.confidence), height: 8)
                Text(lang.t("mgr.club.confidence.detail"))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Divider().overlay(Tokens.stroke)
                SectionHeader(text: lang.t("mgr.home.objectives"))
                ForEach(board.objectives) { objective in
                    let met = objective.status == .pending ? career.isMet(objective) : objective.status == .met
                    HStack(alignment: .top, spacing: Tokens.Space.s) {
                        Image(systemName: met ? "checkmark.circle.fill" : "exclamationmark.circle")
                            .foregroundStyle(met ? Tokens.success : Tokens.amber)
                            .accessibilityLabel(lang.t(met ? "mgr.objective.onTrack" : "mgr.objective.behind"))
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lang.career(objective.descriptionKey, objective.arguments))
                                .font(Tokens.body(.subheadline, weight: .semibold))
                                .foregroundStyle(Tokens.text)
                                .fixedSize(horizontal: false, vertical: true)
                            Text(progressText(objective))
                                .font(Tokens.body(.caption))
                                .foregroundStyle(Tokens.textSecondary)
                        }
                        Spacer(minLength: Tokens.Space.s)
                        HStack(spacing: 1) {
                            ForEach(1...3, id: \.self) { step in
                                Image(systemName: step <= objective.weight ? "circle.fill" : "circle").font(.system(size: 7))
                            }
                        }
                        .foregroundStyle(Tokens.textSecondary)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(lang.t("mgr.objective.weight", objective.weight))
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .accessibilityIdentifier("mgr.club.board")
    }

    private var financesCard: some View {
        let club = career.club
        return Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("mgr.club.finances"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: Tokens.Space.m, alignment: .top)], alignment: .leading, spacing: Tokens.Space.m) {
                    FigureView(label: lang.t("mgr.club.balance"), value: lang.money(club.balance), tint: club.balance < 0 ? Tokens.danger : Tokens.text)
                    FigureView(label: lang.t("mgr.transfers.budget"), value: lang.money(club.transferBudget))
                    FigureView(label: lang.t("mgr.club.wageBudget"), value: lang.weeklyWage(club.wageBudget))
                    FigureView(label: lang.t("mgr.club.wageBill"), value: lang.weeklyWage(career.wageBill),
                               tint: career.remainingWageBudget < 0 ? Tokens.danger : Tokens.text)
                    FigureView(label: lang.t("mgr.club.weeklyIncome"), value: lang.weeklyWage(Economy.weeklyIncome(reputation: club.reputation)))
                    FigureView(label: lang.t("mgr.club.gate"), value: lang.money(Economy.gateReceipts(for: club)))
                }
                Text(lang.t("mgr.club.finances.detail", club.stadium.name))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityIdentifier("mgr.club.finances")
    }

    // MARK: Competitions

    /// The club's own competitions first, then the rest of the world.
    private var slots: [SeasonSlot] {
        let club = career.club
        let own: [SeasonSlot] = [.division(league: club.league, division: club.division), .cup(league: club.league), .continental, .nations]
        let all = career.season.entries.map(\.slot)
        return own.filter { all.contains($0) } + all.filter { !own.contains($0) }
    }

    private func teamName(_ slot: SeasonSlot) -> (Int) -> String {
        let world = career.world
        return slot.isInternational ? { world.nation($0)?.name ?? "" } : { world.club($0)?.name ?? "" }
    }

    @ViewBuilder
    private var competitions: some View {
        let list = slots
        let shown = session.shownCompetition.flatMap { list.contains($0) ? $0 : nil } ?? list.first
        HStack(spacing: Tokens.Space.s) {
            Text(lang.t("mgr.club.competition"))
                .font(Tokens.body(.subheadline, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
            Picker("", selection: Binding(get: { shown }, set: { session.shownCompetition = $0 })) {
                ForEach(list, id: \.self) { slot in
                    Text(verbatim: career.world.competitionName(slot)).tag(Optional(slot))
                }
            }
            .labelsHidden()
            .frame(minHeight: 44)
            .accessibilityLabel(lang.t("mgr.club.competition"))
            .accessibilityIdentifier("mgr.club.competition")
            Spacer(minLength: 0)
        }
        if let slot = shown, let competition = career.season.competition(slot) {
            let name = teamName(slot)
            let highlight: Set<Int> = slot.isInternational ? [] : [career.clubID]
            Text(verbatim: career.world.competitionName(slot)).font(Tokens.title(.title3)).foregroundStyle(Tokens.text)
            switch competition.format {
            case .league:
                StandingsTable(rows: competition.table(), highlight: highlight, promoted: marks(slot).top, relegated: marks(slot).bottom, name: name)
                if case .division = slot {
                    Text(lang.t("mgr.club.table.legend"))
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            case .cup:
                bracket(competition, slot: slot, highlight: highlight, name: name)
            case .groupsAndKnockout:
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 380), spacing: Tokens.Space.m, alignment: .top)], spacing: Tokens.Space.m) {
                    ForEach(competition.groups.indices, id: \.self) { group in
                        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                            SectionHeader(text: lang.t("mgr.club.group", group + 1))
                            StandingsTable(rows: competition.table(group: group), highlight: highlight,
                                           promoted: competition.settings.qualifiersPerGroup, name: name)
                        }
                    }
                }
                bracket(competition, slot: slot, highlight: highlight, name: name)
            }
        } else {
            EmptyStateCard(icon: "trophy", text: lang.t("mgr.club.noCompetition"))
        }
    }

    /// Two go up and two go down; the top division marks its champion instead.
    private func marks(_ slot: SeasonSlot) -> (top: Int, bottom: Int) {
        guard case .division(let league, let division) = slot, career.world.leagues.indices.contains(league) else { return (0, 0) }
        let last = career.world.leagues[league].divisionNames.count - 1
        return (division == 0 ? 1 : 2, division < last ? 2 : 0)
    }

    @ViewBuilder
    private func bracket(_ competition: Competition, slot: SeasonSlot, highlight: Set<Int>, name: @escaping (Int) -> String) -> some View {
        if competition.bracket.isEmpty {
            EmptyStateCard(icon: "trophy", text: lang.t("mgr.club.bracket.pending"))
        } else {
            let world = career.world
            SectionHeader(text: lang.t("mgr.club.bracket"))
            BracketView(competition: competition, highlight: highlight, name: name,
                        crest: { slot.isInternational ? nil : world.club($0)?.crest })
        }
    }

    // MARK: Calendar

    private func scoreText(_ score: FixtureScore) -> String {
        var text = "\(score.home) - \(score.away)"
        if let home = score.homeShootout, let away = score.awayShootout { text += " (\(home)-\(away))" }
        return text
    }

    @ViewBuilder
    private var calendar: some View {
        let fixtures = career.season.fixtures(ofClub: career.clubID)
        let year = career.season.year
        Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                Label(lang.t("mgr.club.today", lang.seasonDate(year: year, day: min(career.season.day, SeasonState.length - 1))), systemImage: "calendar")
                    .font(Tokens.body(.subheadline, weight: .bold))
                    .foregroundStyle(Tokens.text)
                Text(lang.t("mgr.club.windows", lang.seasonDate(year: year, day: TransferWindow.summer.lowerBound), lang.seasonDate(year: year, day: TransferWindow.summer.upperBound),
                            lang.seasonDate(year: year, day: TransferWindow.winter.lowerBound), lang.seasonDate(year: year, day: TransferWindow.winter.upperBound)))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        if fixtures.isEmpty {
            EmptyStateCard(icon: "calendar", text: lang.t("mgr.club.noFixtures"))
        } else {
            let next = fixtures.first { !$0.fixture.isPlayed }?.id
            Card(padding: Tokens.Space.m) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(fixtures.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider().overlay(Tokens.stroke) }
                        fixtureRow(item, year: year, isNext: item.id == next)
                    }
                }
            }
        }
    }

    private func fixtureRow(_ item: SeasonFixture, year: Int, isNext: Bool) -> some View {
        let home = item.fixture.home == career.clubID
        let opponent = career.world.club(home ? item.fixture.away : item.fixture.home)
        let outcome: Int? = item.fixture.score.map { score in
            let mine = home ? score.home : score.away, theirs = home ? score.away : score.home
            if mine != theirs { return mine > theirs ? 1 : -1 }
            guard let a = score.homeShootout, let b = score.awayShootout else { return 0 }
            return (home ? a > b : b > a) ? 1 : -1
        }
        return HStack(spacing: Tokens.Space.s) {
            Text(verbatim: lang.seasonDate(year: year, day: item.day))
                .font(Tokens.number(.caption2, weight: .regular))
                .foregroundStyle(Tokens.textSecondary)
                .frame(width: 92, alignment: .leading)
            Text(lang.t(item.fixture.neutral ? "mgr.club.venue.neutral" : (home ? "mgr.club.venue.home" : "mgr.club.venue.away")))
                .font(Tokens.body(.caption2, weight: .bold))
                .foregroundStyle(Tokens.textSecondary)
                .frame(width: 22)
            if let opponent { CrestView(crest: opponent.crest).frame(width: 24, height: 24) }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: opponent?.name ?? "")
                    .font(Tokens.body(.subheadline, weight: isNext ? .bold : .semibold))
                    .foregroundStyle(isNext ? Tokens.accent : Tokens.text)
                    .lineLimit(1)
                Text(verbatim: career.world.competitionName(item.slot))
                    .font(Tokens.body(.caption2))
                    .foregroundStyle(Tokens.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: Tokens.Space.s)
            if let score = item.fixture.score, let outcome {
                Image(systemName: outcome > 0 ? "checkmark.circle.fill" : (outcome < 0 ? "xmark.circle.fill" : "equal.circle.fill"))
                    .font(.caption)
                    .foregroundStyle(outcome > 0 ? Tokens.success : (outcome < 0 ? Tokens.danger : Tokens.textSecondary))
                    .accessibilityLabel(lang.t(outcome > 0 ? "mgr.club.result.win" : (outcome < 0 ? "mgr.club.result.loss" : "mgr.club.result.draw")))
                Text(verbatim: scoreText(score))
                    .font(Tokens.number(.subheadline, weight: .bold))
                    .foregroundStyle(Tokens.text)
            } else if isNext {
                Text(lang.t("mgr.club.next"))
                    .font(Tokens.body(.caption, weight: .bold))
                    .foregroundStyle(Tokens.accent)
            }
        }
        .frame(minHeight: 44)
        .accessibilityElement(children: .combine)
    }

    // MARK: Museum and past seasons

    @ViewBuilder
    private var history: some View {
        if career.lastSummary != nil {
            Button {
                model.audio.play(.uiTap)
                session.sheet = .seasonSummary
            } label: {
                Label(lang.t("mgr.club.lastSeason"), systemImage: "rosette")
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .accessibilityIdentifier("mgr.club.lastSeason")
        }
        SectionHeader(text: lang.t("mgr.club.museum"))
        let honours = career.museum.sorted { ($0.year, $0.kind.rawValue) > ($1.year, $1.kind.rawValue) }
        if honours.isEmpty {
            EmptyStateCard(icon: "trophy", text: lang.t("mgr.club.museum.empty"))
        } else {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: Tokens.Space.m, alignment: .top)], spacing: Tokens.Space.m) {
                ForEach(Array(honours.enumerated()), id: \.offset) { _, honour in
                    Card(padding: Tokens.Space.m) {
                        HStack(spacing: Tokens.Space.m) {
                            Image(systemName: honour.kind == .promotion ? "arrow.up.circle.fill" : "trophy.fill")
                                .font(.title2)
                                .foregroundStyle(Tokens.amber)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(lang.t("mgr.honour." + honour.kind.rawValue))
                                    .font(Tokens.body(.subheadline, weight: .bold))
                                    .foregroundStyle(Tokens.text)
                                Text(verbatim: "\(honour.competition) · \(lang.seasonName(honour.year))")
                                    .font(Tokens.body(.caption))
                                    .foregroundStyle(Tokens.textSecondary)
                                    .lineLimit(2)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        SectionHeader(text: lang.t("mgr.club.pastSeasons"))
        if career.seasons.isEmpty {
            EmptyStateCard(icon: "book.closed", text: lang.t("mgr.club.pastSeasons.empty"))
        } else {
            Card(padding: Tokens.Space.m) {
                VStack(spacing: 0) {
                    ForEach(Array(career.seasons.reversed().enumerated()), id: \.offset) { index, past in
                        if index > 0 { Divider().overlay(Tokens.stroke) }
                        HStack(spacing: Tokens.Space.m) {
                            Text(verbatim: lang.seasonName(past.year))
                                .font(Tokens.number(.subheadline, weight: .bold))
                                .foregroundStyle(Tokens.text)
                                .frame(width: 76, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: past.clubName)
                                    .font(Tokens.body(.subheadline, weight: .semibold))
                                    .foregroundStyle(Tokens.text)
                                    .lineLimit(1)
                                Text(lang.t("mgr.club.past.detail", past.position, past.division + 1, past.record.won, past.record.drawn, past.record.lost))
                                    .font(Tokens.body(.caption2))
                                    .foregroundStyle(Tokens.textSecondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            }
                            Spacer(minLength: Tokens.Space.s)
                            if !past.trophies.isEmpty {
                                Label {
                                    Text(verbatim: "\(past.trophies.count)")
                                } icon: {
                                    Image(systemName: "trophy.fill")
                                }
                                .font(Tokens.number(.caption, weight: .bold))
                                .foregroundStyle(Tokens.text)
                                .accessibilityLabel(lang.t("mgr.club.past.trophies", past.trophies.count))
                            }
                            Text(lang.t("mgr.club.past.objectives", past.objectivesMet, past.objectivesTotal))
                                .font(Tokens.body(.caption, weight: .semibold))
                                .foregroundStyle(Tokens.textSecondary)
                        }
                        .frame(minHeight: 48)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }
}
