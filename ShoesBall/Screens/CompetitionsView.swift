import SwiftUI

/// Set up a league, a cup or a tournament, then play it through.
struct CompetitionsView: View {
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        if let world = model.world {
            if model.competitions.current != nil {
                CompetitionHubView(world: world)
            } else {
                CompetitionSetupView(world: world)
            }
        }
    }
}

// MARK: - Setup

private struct CompetitionSetupView: View {
    let world: World
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(AppSettings.self) private var settings
    @State private var format: CompetitionFormat = .league
    @State private var count = 8
    @State private var doubleRound = true
    @State private var twoLegs = false
    @State private var teams: [Int] = []
    @State private var humans: Set<Int> = []
    @State private var replacing: Int?
    @State private var halfMinutes = 6
    @State private var difficulty: Difficulty = .professional
    @State private var loaded = false

    private var counts: [Int] {
        switch format {
        case .league: return [4, 6, 8, 10, 12, 16, 20, 24, 32]
        case .cup: return [4, 8, 16, 32]
        case .groupsAndKnockout: return [8, 16, 32]
        }
    }

    var body: some View {
        ScreenScaffold(title: lang.t("menu.competitions")) {
            Button(lang.t("comp.start")) { start() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(teams.count != count)
                .accessibilityIdentifier("comp.start")
        } content: {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                if model.competitions.unreadable {
                    Card {
                        Label(lang.t("comp.unreadable"), systemImage: "exclamationmark.triangle.fill")
                            .font(Tokens.body(.subheadline))
                            .foregroundStyle(Tokens.text)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
                Card {
                    VStack(spacing: 0) {
                        SettingRow(title: lang.t("comp.format")) {
                            ChoiceBar(options: CompetitionFormat.allCases.map { ($0, lang.t("comp.format." + $0.rawValue)) }, selection: $format, identifier: "comp.format")
                        }
                        Divider().overlay(Tokens.stroke)
                        SettingRow(title: lang.t("comp.teams")) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                ChoiceBar(options: counts.map { ($0, String($0)) }, selection: $count, identifier: "comp.count")
                            }
                            .frame(maxWidth: 420)
                        }
                        Divider().overlay(Tokens.stroke)
                        if format == .league {
                            SettingRow(title: lang.t("comp.double"), detail: lang.t("comp.double.detail")) {
                                Toggle("", isOn: $doubleRound).labelsHidden().tint(Tokens.orange).accessibilityLabel(lang.t("comp.double"))
                            }
                        } else {
                            SettingRow(title: lang.t("comp.twoLegs"), detail: lang.t("comp.twoLegs.detail")) {
                                Toggle("", isOn: $twoLegs).labelsHidden().tint(Tokens.orange).accessibilityLabel(lang.t("comp.twoLegs"))
                            }
                        }
                        Divider().overlay(Tokens.stroke)
                        SettingRow(title: lang.t("settings.halfLength")) {
                            ChoiceBar(options: SettingsData.halfLengths.map { ($0, lang.t("settings.minutes", $0)) }, selection: $halfMinutes)
                        }
                        Divider().overlay(Tokens.stroke)
                        SettingRow(title: lang.t("settings.difficulty")) {
                            Picker("", selection: $difficulty) {
                                ForEach(Difficulty.allCases, id: \.self) { Text(lang.t("difficulty.\($0.rawValue)")).tag($0) }
                            }
                            .labelsHidden()
                            .accessibilityLabel(lang.t("settings.difficulty"))
                        }
                    }
                }
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        SectionHeader(text: lang.t("comp.entrants"))
                        Text(lang.t("comp.entrants.detail"))
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    Spacer()
                    Button {
                        model.audio.play(.uiToggle)
                        deal(keepHumans: false)
                    } label: {
                        Label(lang.t("comp.shuffle"), systemImage: "shuffle")
                    }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                }
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: Tokens.Space.s)], spacing: Tokens.Space.s) {
                    ForEach(Array(teams.enumerated()), id: \.element) { index, id in
                        entrant(index: index, id: id)
                    }
                }
            }
        }
        .sheet(item: Binding(get: { replacing.map(IndexBox.init) }, set: { replacing = $0?.value })) { box in
            TeamPicker(world: world, national: false, selected: teams.indices.contains(box.value) ? teams[box.value] : -1) { picked in
                replace(at: box.value, with: picked)
                replacing = nil
            }
            .environment(lang)
            .environment(model)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            halfMinutes = settings.data.halfMinutes
            difficulty = settings.data.difficulty
            deal(keepHumans: false)
        }
        .onChange(of: format) { _, _ in
            if !counts.contains(count) { count = counts.first { $0 >= count } ?? counts[counts.count - 1] }
        }
        .onChange(of: count) { _, _ in deal(keepHumans: true) }
    }

    private func entrant(index: Int, id: Int) -> some View {
        let info = TeamInfo(world: world, id: id, national: false)
        let human = humans.contains(id)
        return HStack(spacing: Tokens.Space.s) {
            Button {
                model.audio.play(.uiToggle)
                if human { humans.remove(id) } else { humans.insert(id) }
            } label: {
                HStack(spacing: Tokens.Space.s) {
                    info.emblem.frame(width: 34, height: 34)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(info.name)
                            .font(Tokens.body(.subheadline, weight: .semibold))
                            .foregroundStyle(Tokens.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Label(lang.t(human ? "comp.you" : "comp.cpu"), systemImage: human ? "gamecontroller.fill" : "cpu")
                            .font(Tokens.body(.caption2, weight: .semibold))
                            .foregroundStyle(human ? Tokens.accent : Tokens.textFaint)
                    }
                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("comp.entrant.\(index)")
            .accessibilityValue(lang.t(human ? "comp.you" : "comp.cpu"))
            Button {
                replacing = index
            } label: {
                Image(systemName: "arrow.left.arrow.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Tokens.text)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(lang.t("quick.change"))
        }
        .padding(.leading, Tokens.Space.s)
        .frame(minHeight: 56)
        .background(human ? Tokens.amber.opacity(0.16) : Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(human ? Tokens.amber : Tokens.stroke))
    }

    /// Fills the list with clubs. The ones the user took for themselves stay when the size changes.
    private func deal(keepHumans: Bool) {
        var kept = keepHumans ? teams.filter { humans.contains($0) } : []
        kept = Array(kept.prefix(count))
        var pool = world.clubs.map(\.id).filter { !kept.contains($0) }
        pool.shuffle()
        teams = kept + pool.prefix(count - kept.count)
        humans = humans.intersection(teams)
        if humans.isEmpty, let first = teams.first { humans = [first] }
    }

    private func replace(at index: Int, with id: Int) {
        guard teams.indices.contains(index) else { return }
        let old = teams[index]
        if let other = teams.firstIndex(of: id) { teams[other] = old }
        teams[index] = id
        if humans.remove(old) != nil { humans.insert(id) }
        humans = humans.intersection(teams)
    }

    private func start() {
        let name = lang.t("comp.name." + format.rawValue)
        let chosen = Array(humans)
        let seed = UInt64.random(in: 1...UInt64.max / 2)
        var order = teams
        var rng = SeededRandom(seed: seed)
        rng.shuffle(&order)
        let competition: Competition
        switch format {
        case .league:
            competition = .league(name: name, teams: order, humanTeams: chosen, settings: CompetitionSettings(doubleRoundRobin: doubleRound))
        case .cup:
            competition = .cup(name: name, teams: order, humanTeams: chosen, settings: CompetitionSettings(twoLeggedTies: twoLegs))
        case .groupsAndKnockout:
            competition = .tournament(name: name, teams: order, humanTeams: chosen, settings: CompetitionSettings(doubleRoundRobin: false, twoLeggedTies: twoLegs))
        }
        model.audio.play(.uiConfirm)
        model.clearInterruptedMatch(where: \.isCompetition)
        model.competitions.start(CustomCompetition(competition: competition, halfMinutes: halfMinutes, difficulty: difficulty, seed: seed))
    }
}

private struct IndexBox: Identifiable {
    let value: Int
    var id: Int { value }
}

// MARK: - Hub

private struct CompetitionHubView: View {
    let world: World
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(AppSettings.self) private var settings
    @State private var tab = Tab.fixtures
    @State private var confirmingEnd = false
    @State private var shownRound: Int?

    enum Tab: String, CaseIterable { case fixtures, table, bracket, scorers }

    private var saved: CustomCompetition? { model.competitions.current }

    private var tabs: [Tab] {
        guard let competition = saved?.competition else { return [] }
        var out: [Tab] = [.fixtures]
        if competition.format != .cup { out.append(.table) }
        if competition.format != .league { out.append(.bracket) }
        out.append(.scorers)
        return out
    }

    var body: some View {
        if let saved {
            let competition = saved.competition
            ScreenScaffold(title: competition.name) {
                Button(lang.t(competition.isFinished ? "comp.new" : "comp.end")) {
                    if competition.isFinished { endCompetition() } else { confirmingEnd = true }
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("comp.end")
            } content: {
                VStack(alignment: .leading, spacing: Tokens.Space.l) {
                    if competition.isFinished { champion(competition) }
                    ChoiceBar(options: tabs.map { ($0, lang.t("comp.tab." + $0.rawValue)) }, selection: $tab, identifier: "comp.tab")
                    switch tab {
                    case .fixtures: fixtures(competition)
                    case .table: tables(competition)
                    case .bracket: bracket(competition)
                    case .scorers: scorers(saved)
                    }
                }
            }
            .confirmationDialog(lang.t("comp.end.confirm"), isPresented: $confirmingEnd, titleVisibility: .visible) {
                Button(lang.t("comp.end"), role: .destructive) { endCompetition() }
                Button(lang.t("common.cancel"), role: .cancel) {}
            }
            .onAppear { model.audio.setMusic(.career) }
        }
    }

    /// A match of this competition left half-played must not be resumed into the next one.
    private func endCompetition() {
        model.clearInterruptedMatch(where: \.isCompetition)
        model.competitions.discard()
    }

    private func name(_ id: Int) -> String { world.club(id)?.name ?? lang.t("comp.tbd") }

    private func champion(_ competition: Competition) -> some View {
        Card {
            HStack(spacing: Tokens.Space.l) {
                Image(systemName: "trophy.fill")
                    .font(.system(size: 44))
                    .foregroundStyle(Tokens.brandGradient)
                if let club = world.club(competition.championID) {
                    CrestView(crest: club.crest).frame(width: 56, height: 56)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(lang.t("comp.champion"))
                        .font(Tokens.body(.caption, weight: .bold))
                        .foregroundStyle(Tokens.accent)
                    Text(name(competition.championID))
                        .font(Tokens.title(.title))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("comp.champion")
    }

    // MARK: Fixtures

    private func roundTitle(_ competition: Competition, round: Int) -> String {
        let list = competition.fixtures(inRound: round)
        if let fixture = list.first, fixture.tie >= 0 {
            // Knockout rounds are named after how many teams are left.
            let tiesInRound = Set(list.map(\.tie)).count
            switch tiesInRound {
            case 1: return lang.t("comp.round.final")
            case 2: return lang.t("comp.round.semi")
            case 4: return lang.t("comp.round.quarter")
            default: return lang.t("comp.round.of", tiesInRound * 2)
            }
        }
        return lang.t("comp.round.n", round + 1)
    }

    @ViewBuilder
    private func fixtures(_ competition: Competition) -> some View {
        let current = competition.nextRound ?? max(0, competition.roundCount - 1)
        let round = clamp(shownRound ?? current, 0, max(0, competition.roundCount - 1))
        let list = competition.fixtures(inRound: round)
        HStack(spacing: Tokens.Space.m) {
            Button {
                shownRound = max(0, round - 1)
            } label: {
                Image(systemName: "chevron.left").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(round == 0)
            .accessibilityLabel(lang.t("comp.round.previous"))
            Text(roundTitle(competition, round: round))
                .font(Tokens.title(.title3))
                .foregroundStyle(Tokens.text)
                .frame(minWidth: 180)
            Button {
                shownRound = min(competition.roundCount - 1, round + 1)
            } label: {
                Image(systemName: "chevron.right").frame(width: 44, height: 44).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(round >= competition.roundCount - 1)
            .accessibilityLabel(lang.t("comp.round.next"))
            Spacer()
            if round == current, !competition.isFinished {
                Button(lang.t("comp.simulateRound")) {
                    model.audio.play(.uiConfirm)
                    model.competitions.simulateRound(world: world, includingHuman: true)
                    shownRound = nil
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("comp.simulateRound")
            }
        }
        .foregroundStyle(Tokens.text)
        Card(padding: Tokens.Space.m) {
            VStack(spacing: 0) {
                ForEach(Array(list.enumerated()), id: \.element.id) { index, fixture in
                    if index > 0 { Divider().overlay(Tokens.stroke) }
                    fixtureRow(competition, fixture)
                }
            }
        }
    }

    private func fixtureRow(_ competition: Competition, _ fixture: Fixture) -> some View {
        let human = competition.isHuman(fixture)
        let playable = human && fixture.isReady && !fixture.isPlayed && fixture.round == competition.nextRound
        return HStack(spacing: Tokens.Space.m) {
            teamLabel(fixture.home, competition: competition, trailing: true)
            Group {
                if let score = fixture.score {
                    VStack(spacing: 0) {
                        Text(verbatim: "\(score.home) - \(score.away)")
                            .font(Tokens.number(.headline, weight: .bold))
                        if let h = score.homeShootout, let a = score.awayShootout {
                            Text(lang.t("comp.pens", h, a)).font(Tokens.body(.caption2))
                        } else if score.extraTime {
                            Text(lang.t("comp.aet")).font(Tokens.body(.caption2))
                        }
                    }
                } else {
                    Text(verbatim: "-").font(Tokens.number(.headline))
                }
            }
            .foregroundStyle(Tokens.text)
            .frame(width: 84)
            teamLabel(fixture.away, competition: competition, trailing: false)
            if playable {
                Button(lang.t("comp.play")) { play(fixture) }
                    .buttonStyle(PrimaryButtonStyle(compact: true))
                    .accessibilityIdentifier("comp.play.\(fixture.id)")
            }
        }
        .frame(minHeight: 50)
    }

    private func teamLabel(_ id: Int, competition: Competition, trailing: Bool) -> some View {
        HStack(spacing: Tokens.Space.s) {
            if trailing { Spacer(minLength: 0) }
            if !trailing, let club = world.club(id) { CrestView(crest: club.crest).frame(width: 26, height: 26) }
            Text(name(id))
                .font(Tokens.body(.subheadline, weight: competition.humanTeams.contains(id) ? .bold : .regular))
                .foregroundStyle(competition.humanTeams.contains(id) ? Tokens.accent : Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if trailing, let club = world.club(id) { CrestView(crest: club.crest).frame(width: 26, height: 26) }
            if !trailing { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity)
    }

    private func play(_ fixture: Fixture) {
        guard let setup = model.competitions.matchSetup(for: fixture, world: world, settings: settings.data) else { return }
        shownRound = nil
        model.play(setup, context: .competition(fixture: fixture.id), canAbandon: false)
    }

    // MARK: Tables

    @ViewBuilder
    private func tables(_ competition: Competition) -> some View {
        let groups = competition.hasGroups ? Array(competition.groups.indices) : [0]
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 430), spacing: Tokens.Space.l)], spacing: Tokens.Space.l) {
            ForEach(groups, id: \.self) { group in
                VStack(alignment: .leading, spacing: Tokens.Space.s) {
                    if competition.hasGroups {
                        SectionHeader(text: lang.t("comp.group", String(UnicodeScalar(UInt8(65 + group % 26)))))
                    }
                    StandingsTable(rows: competition.table(group: group), highlight: Set(competition.humanTeams),
                                   promoted: competition.hasGroups ? competition.settings.qualifiersPerGroup : 1, name: name)
                }
            }
        }
    }

    // MARK: Bracket

    private func bracket(_ competition: Competition) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .center, spacing: Tokens.Space.l) {
                ForEach(Array(competition.bracket.enumerated()), id: \.offset) { _, ties in
                    VStack(spacing: Tokens.Space.m) {
                        ForEach(ties) { tie in
                            let total = tie.fixtures.contains { competition.fixture($0)?.isPlayed == true } ? competition.aggregate(ofTie: tie.id) : nil
                            VStack(spacing: 0) {
                                bracketLine(tie.first, goals: total?.first, winner: tie.winner, competition: competition)
                                Divider().overlay(Tokens.stroke)
                                bracketLine(tie.second, goals: total?.second, winner: tie.winner, competition: competition)
                            }
                            .frame(width: 210)
                            .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(Tokens.stroke))
                        }
                    }
                }
            }
            .padding(.vertical, Tokens.Space.s)
        }
    }

    private func bracketLine(_ id: Int, goals: Int?, winner: Int, competition: Competition) -> some View {
        HStack(spacing: Tokens.Space.s) {
            if let club = world.club(id) { CrestView(crest: club.crest).frame(width: 22, height: 22) }
            Text(id >= 0 ? name(id) : lang.t("comp.tbd"))
                .font(Tokens.body(.footnote, weight: winner == id && id >= 0 ? .bold : .regular))
                .foregroundStyle(competition.humanTeams.contains(id) ? Tokens.accent : (id >= 0 ? Tokens.text : Tokens.textFaint))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if let goals, id >= 0 {
                Text(verbatim: "\(goals)").font(Tokens.number(.footnote, weight: .bold)).foregroundStyle(Tokens.text)
            }
        }
        .padding(.horizontal, Tokens.Space.s)
        .frame(height: 36)
        .opacity(winner >= 0 && winner != id ? 0.55 : 1)
    }

    // MARK: Scorers

    private func scorers(_ saved: CustomCompetition) -> some View {
        HStack(alignment: .top, spacing: Tokens.Space.l) {
            ranking(lang.t("comp.scorers.goals"), counts: saved.scorers, saved: saved)
            ranking(lang.t("comp.scorers.assists"), counts: saved.assists, saved: saved)
        }
    }

    private func ranking(_ title: String, counts: [Int: Int], saved: CustomCompetition) -> some View {
        let list = counts.sorted { ($0.value, $1.key) > ($1.value, $0.key) }.prefix(20)
        return VStack(alignment: .leading, spacing: Tokens.Space.s) {
            SectionHeader(text: title)
            Card(padding: Tokens.Space.m) {
                if list.isEmpty {
                    Text(lang.t("comp.scorers.empty"))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else {
                    VStack(spacing: 0) {
                        ForEach(Array(list.enumerated()), id: \.element.key) { index, entry in
                            if index > 0 { Divider().overlay(Tokens.stroke) }
                            HStack(spacing: Tokens.Space.m) {
                                Text(verbatim: "\(index + 1)").font(Tokens.number(.subheadline)).foregroundStyle(Tokens.textSecondary).frame(width: 28)
                                if let club = saved.scorerTeams[entry.key].flatMap(world.club) { CrestView(crest: club.crest).frame(width: 24, height: 24) }
                                Text(saved.scorerNames[entry.key] ?? "").font(Tokens.body(.subheadline, weight: .semibold)).foregroundStyle(Tokens.text).lineLimit(1)
                                Spacer()
                                Text(verbatim: "\(entry.value)").font(Tokens.number(.headline, weight: .bold)).foregroundStyle(Tokens.text)
                            }
                            .frame(minHeight: 40)
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }
}

/// A league table. Used by the competitions mode and by both careers.
struct StandingsTable: View {
    let rows: [TableRow]
    var highlight: Set<Int> = []
    /// How many places at the top are marked (title, promotion or qualification).
    var promoted = 0
    var relegated = 0
    let name: (Int) -> String
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        Card(padding: Tokens.Space.m) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text(verbatim: "#").frame(width: 30, alignment: .leading)
                    Text(lang.t("table.team")).frame(maxWidth: .infinity, alignment: .leading)
                    ForEach(["table.played", "table.won", "table.drawn", "table.lost", "table.diff", "table.points"], id: \.self) { key in
                        Text(lang.t(key)).frame(width: 34)
                    }
                }
                .font(Tokens.body(.caption2, weight: .bold))
                .foregroundStyle(Tokens.textSecondary)
                .padding(.bottom, Tokens.Space.xs)
                ForEach(Array(rows.enumerated()), id: \.element.id) { index, row in
                    let mine = highlight.contains(row.teamID)
                    HStack(spacing: 0) {
                        HStack(spacing: 4) {
                            // Shape as well as colour, so the marking does not depend on telling hues apart.
                            if index < promoted {
                                Image(systemName: "arrowtriangle.up.fill").font(.system(size: 7)).foregroundStyle(Tokens.success)
                            } else if index >= rows.count - relegated {
                                Image(systemName: "arrowtriangle.down.fill").font(.system(size: 7)).foregroundStyle(Tokens.danger)
                            }
                            Text(verbatim: "\(index + 1)")
                        }
                        .frame(width: 30, alignment: .leading)
                        Text(name(row.teamID))
                            .fontWeight(mine ? .bold : .regular)
                            .foregroundStyle(mine ? Tokens.accent : Tokens.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(verbatim: "\(row.played)").frame(width: 34)
                        Text(verbatim: "\(row.won)").frame(width: 34)
                        Text(verbatim: "\(row.drawn)").frame(width: 34)
                        Text(verbatim: "\(row.lost)").frame(width: 34)
                        Text(verbatim: row.goalDifference > 0 ? "+\(row.goalDifference)" : "\(row.goalDifference)").frame(width: 34)
                        Text(verbatim: "\(row.points)").fontWeight(.bold).frame(width: 34)
                    }
                    .font(Tokens.number(.footnote, weight: .regular))
                    .foregroundStyle(Tokens.text)
                    .frame(minHeight: 30)
                    .background(mine ? Tokens.amber.opacity(0.1) : .clear)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }
}
