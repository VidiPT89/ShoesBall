import SwiftUI

/// The career book: one page per season, and the totals.
struct PlayerBookTab: View {
    let session: PlayerSession
    @Environment(LanguageManager.self) private var lang

    private var career: PlayerCareer { session.career }

    /// Finished seasons, plus the one under way while the footballer is still playing.
    private var pages: [(entry: CareerBookEntry, current: Bool)] {
        var out = career.book.map { (entry: $0, current: false) }
        if !career.retired, let now = career.currentSeasonEntry { out.append((entry: now, current: true)) }
        return out.reversed()
    }

    var body: some View {
        let pages = self.pages
        totals(pages.map(\.entry))
        SectionHeader(text: lang.t("plr.book.timeline"))
        ForEach(pages, id: \.entry.seasonYear) { page in
            PlayerBookRow(entry: page.entry, current: page.current, world: career.world)
        }
    }

    private func totals(_ entries: [CareerBookEntry]) -> some View {
        let appearances = entries.reduce(0) { $0 + $1.appearances }
        let rated = entries.reduce(0.0) { $0 + $1.averageRating * Double($1.appearances) }
        return Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("plr.book.totals"))
                HStack(spacing: Tokens.Space.xs) {
                    StatBlock(value: "\(entries.count)", caption: lang.t("plr.book.seasons"))
                    StatBlock(value: "\(appearances)", caption: lang.t("plr.book.apps"))
                    StatBlock(value: "\(entries.reduce(0) { $0 + $1.goals })", caption: lang.t("pf.stat.goals"))
                    StatBlock(value: "\(entries.reduce(0) { $0 + $1.assists })", caption: lang.t("pf.stat.assists"))
                    StatBlock(value: appearances > 0 ? String(format: "%.2f", rated / Double(appearances)) : "-", caption: lang.t("plr.rating"))
                    StatBlock(value: "\(entries.reduce(0) { $0 + $1.caps })", caption: lang.t("plr.national.caps"))
                    StatBlock(value: "\(entries.reduce(0) { $0 + $1.trophies.count })", caption: lang.t("pf.stat.trophies"))
                }
            }
        }
        .accessibilityIdentifier("plr.book.totals")
    }
}

/// One season of the book. Also used by the season review and the retrospective.
struct PlayerBookRow: View {
    let entry: CareerBookEntry
    var current = false
    let world: World
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        let boot = BootCatalog.model(entry.bootID)
        Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                HStack(spacing: Tokens.Space.m) {
                    Text(verbatim: "\(entry.seasonYear)")
                        .font(Tokens.number(.title3, weight: .heavy))
                        .foregroundStyle(Tokens.accent)
                    if let club = world.club(entry.clubID) { CrestView(crest: club.crest).frame(width: 30, height: 30) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: entry.clubName)
                            .font(Tokens.body(.subheadline, weight: .bold))
                            .foregroundStyle(Tokens.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(lang.t("plr.book.line", entry.shirtNumber, entry.age, entry.overall))
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    if current { TagLabel(text: lang.t("plr.book.current")) }
                    if entry.onLoan { TagLabel(text: lang.t("plr.tag.loan")) }
                }
                HStack(spacing: Tokens.Space.xs) {
                    StatBlock(value: "\(entry.appearances)", caption: lang.t("plr.book.apps"))
                    StatBlock(value: "\(entry.goals)", caption: lang.t("pf.stat.goals"))
                    StatBlock(value: "\(entry.assists)", caption: lang.t("pf.stat.assists"))
                    StatBlock(value: entry.appearances > 0 ? String(format: "%.2f", entry.averageRating) : "-", caption: lang.t("plr.rating"))
                    VStack(spacing: 2) {
                        BootView(model: boot).frame(width: 36)
                        Text(verbatim: boot.name)
                            .font(Tokens.body(.caption2, weight: .semibold))
                            .foregroundStyle(Tokens.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text(verbatim: "\(lang.t("menu.boots")): \(boot.name)"))
                }
                ForEach(entry.awards, id: \.self) { award in
                    Label(lang.t("plr.award." + award.rawValue), systemImage: "medal.fill")
                        .font(Tokens.body(.footnote, weight: .semibold))
                        .foregroundStyle(Tokens.amber)
                }
                ForEach(entry.trophies, id: \.self) { trophy in
                    Label {
                        Text(verbatim: "\(lang.t("pc.trophy.\(trophy.kind.rawValue)")): \(trophy.competition)")
                    } icon: {
                        Image(systemName: "trophy.fill")
                    }
                    .font(Tokens.body(.footnote, weight: .semibold))
                    .foregroundStyle(Tokens.accent)
                }
            }
        }
        .accessibilityIdentifier("plr.book.\(entry.seasonYear)")
    }
}

/// The footballer's club: its table, its fixtures and its squad.
struct PlayerClubTab: View {
    let session: PlayerSession
    @Environment(LanguageManager.self) private var lang
    @State private var section = Section.table

    enum Section: String, CaseIterable { case table, fixtures, squad }

    private var career: PlayerCareer { session.career }

    var body: some View {
        HStack(spacing: Tokens.Space.m) {
            if let club = career.club {
                CrestView(crest: club.crest).frame(width: 36, height: 36)
                Text(verbatim: club.name)
                    .font(Tokens.title(.headline))
                    .foregroundStyle(Tokens.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
            ChoiceBar(options: Section.allCases.map { ($0, lang.t("plr.club.\($0.rawValue)")) }, selection: $section, identifier: "plr.club")
        }
        switch section {
        case .table: table
        case .fixtures: fixtures
        case .squad: squad
        }
    }

    @ViewBuilder
    private var table: some View {
        if let club = career.club {
            let slot = SeasonSlot.division(league: club.league, division: club.division)
            Text(verbatim: career.world.competitionName(slot))
                .font(Tokens.body(.caption, weight: .bold))
                .foregroundStyle(Tokens.textSecondary)
            StandingsTable(rows: career.season.competition(slot)?.table() ?? [], highlight: [club.id],
                           promoted: club.division > 0 ? 2 : 0, relegated: club.division == 0 ? 2 : 0) { session.clubName($0) }
        }
    }

    private var fixtures: some View {
        let list = career.season.fixtures(ofClub: career.clubID).sorted { ($0.day, $0.fixture.id) < ($1.day, $1.fixture.id) }
        return Card(padding: Tokens.Space.m) {
            VStack(spacing: 0) {
                if list.isEmpty {
                    Text(lang.t("plr.home.noFixture"))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(list) { item in
                    fixtureRow(item)
                }
            }
        }
    }

    private func fixtureRow(_ item: SeasonFixture) -> some View {
        let home = item.fixture.home == career.clubID
        let opponent = home ? item.fixture.away : item.fixture.home
        return HStack(spacing: Tokens.Space.m) {
            Text(lang.t("plr.club.day", item.day + 1))
                .font(Tokens.number(.caption))
                .foregroundStyle(Tokens.textFaint)
                .frame(width: 62, alignment: .leading)
            Text(lang.t(home ? "plr.club.homeShort" : "plr.club.awayShort"))
                .font(Tokens.number(.caption, weight: .bold))
                .foregroundStyle(Tokens.textSecondary)
                .frame(width: 18)
                .accessibilityLabel(lang.t(home ? "quick.home" : "quick.away"))
            if let club = career.world.club(opponent) { CrestView(crest: club.crest).frame(width: 22, height: 22) }
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: career.world.club(opponent)?.name ?? lang.t("comp.tbd"))
                    .font(Tokens.body(.footnote, weight: .semibold))
                    .foregroundStyle(Tokens.text)
                    .lineLimit(1)
                Text(verbatim: career.world.competitionName(item.slot))
                    .font(Tokens.body(.caption2))
                    .foregroundStyle(Tokens.textSecondary)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            if let score = item.fixture.score {
                let mine = home ? score.home : score.away, theirs = home ? score.away : score.home
                Text(verbatim: "\(score.home) - \(score.away)")
                    .font(Tokens.number(.subheadline, weight: .bold))
                    .foregroundStyle(mine > theirs ? Tokens.positive : (mine < theirs ? Tokens.negative : Tokens.text))
            } else {
                Text(verbatim: "-").font(Tokens.number(.subheadline)).foregroundStyle(Tokens.textFaint)
            }
        }
        .frame(minHeight: 36)
        .accessibilityElement(children: .combine)
    }

    private var squad: some View {
        let order = Position.allCases
        let players = career.world.players(of: career.clubID).sorted {
            (order.firstIndex(of: $0.position) ?? 0, -$0.overall, $0.id) < (order.firstIndex(of: $1.position) ?? 0, -$1.overall, $1.id)
        }
        return Card(padding: Tokens.Space.m) {
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text(verbatim: "#").frame(width: 34, alignment: .leading)
                    Text(lang.t("plr.club.player")).frame(maxWidth: .infinity, alignment: .leading)
                    Text(lang.t("plr.position")).frame(width: 62)
                    Text(lang.t("plr.age")).frame(width: 50)
                    Text(lang.t("plr.overall")).frame(width: 62)
                }
                .font(Tokens.body(.caption2, weight: .bold))
                .foregroundStyle(Tokens.textSecondary)
                .padding(.bottom, Tokens.Space.xs)
                ForEach(players) { p in
                    let mine = p.id == career.playerID
                    HStack(spacing: 0) {
                        Text(verbatim: "\(p.number)").frame(width: 34, alignment: .leading)
                        HStack(spacing: Tokens.Space.xs) {
                            Text(verbatim: p.fullName)
                                .fontWeight(mine ? .bold : .regular)
                                .foregroundStyle(mine ? Tokens.accent : Tokens.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            if p.injuryDays > 0 { Image(systemName: "cross.case.fill").font(.caption2).foregroundStyle(Tokens.negative) }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        Text(lang.t("pos.\(p.position.rawValue)")).frame(width: 62)
                        Text(verbatim: "\(p.age)").frame(width: 50)
                        Text(verbatim: "\(p.overall)").fontWeight(.bold).frame(width: 62)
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

/// The pairs the user owns, and which of them the footballer wears.
struct PlayerBootsTab: View {
    let session: PlayerSession
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        let profile = model.profile.profile
        let worn = session.player?.boot ?? -1
        // The pair on his feet is always listed, even if it came with a save from another profile.
        let owned = Set(profile.ownedBoots).union(worn >= 0 ? [worn] : []).sorted()
        SectionHeader(text: lang.t("plr.boots.title"))
        Text(lang.t("plr.boots.detail"))
            .font(Tokens.body(.caption))
            .foregroundStyle(Tokens.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: Tokens.Space.m)], spacing: Tokens.Space.m) {
            ForEach(owned.map(BootCatalog.model)) { boot in
                let usage = profile.usage(of: boot.id)
                Card(padding: Tokens.Space.m) {
                    VStack(alignment: .leading, spacing: Tokens.Space.s) {
                        HStack(alignment: .top, spacing: Tokens.Space.m) {
                            BootView(model: boot).frame(width: 64)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: boot.name)
                                    .font(Tokens.title(.headline))
                                    .foregroundStyle(Tokens.text)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                Text(lang.t("pf.family.\(boot.family.rawValue)"))
                                    .font(Tokens.body(.caption))
                                    .foregroundStyle(Tokens.textSecondary)
                                Text(lang.t("plr.boots.level", usage.level, BootCatalog.maxLevel, usage.matches))
                                    .font(Tokens.number(.caption))
                                    .foregroundStyle(Tokens.accent)
                            }
                            Spacer(minLength: 0)
                        }
                        BootEffectsList(effects: boot.effects, compact: true)
                            .frame(minHeight: 48, alignment: .topLeading)
                        if boot.id == worn {
                            Label(lang.t("plr.boots.wearing"), systemImage: "checkmark.circle.fill")
                                .font(Tokens.body(.subheadline, weight: .bold))
                                .foregroundStyle(Tokens.positive)
                                .frame(minHeight: 44)
                        } else {
                            Button(lang.t("plr.boots.wear")) {
                                model.audio.play(.uiConfirm)
                                model.haptics.play(.selection)
                                session.equipBoot(boot.id)
                            }
                            .buttonStyle(SecondaryButtonStyle(compact: true))
                            .disabled(session.career.retired)
                            .accessibilityIdentifier("plr.boots.wear.\(boot.id)")
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }
}
