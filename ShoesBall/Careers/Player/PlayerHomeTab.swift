import SwiftUI

/// A club's crest or a nation's flag, whichever the fixture is between.
struct TeamBadge: View {
    let world: World
    let id: Int
    let international: Bool

    var body: some View {
        if international, let nation = world.nation(id) {
            FlagView(colours: nation.flagColours, layout: nation.flagLayout)
        } else if let club = world.club(id) {
            CrestView(crest: club.crest)
        }
    }
}

/// The first screen of the hub: who the footballer is, what comes next and how the last match went.
struct PlayerHomeTab: View {
    let session: PlayerSession
    let wide: Bool
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(AppSettings.self) private var settings

    private var career: PlayerCareer { session.career }

    var body: some View {
        if wide {
            HStack(alignment: .top, spacing: Tokens.Space.l) {
                VStack(spacing: Tokens.Space.l) {
                    footballer
                    standing
                }
                .frame(maxWidth: .infinity)
                VStack(spacing: Tokens.Space.l) {
                    next
                    report
                }
                .frame(maxWidth: .infinity)
            }
        } else {
            VStack(spacing: Tokens.Space.l) {
                footballer
                next
                standing
                report
            }
        }
    }

    private func teamName(_ id: Int, international: Bool) -> String {
        international ? (career.world.nation(id)?.name ?? "") : session.clubName(id)
    }

    // MARK: The footballer

    @ViewBuilder
    private var footballer: some View {
        if let p = career.player {
            let boot = BootCatalog.model(p.boot)
            Card {
                HStack(alignment: .top, spacing: Tokens.Space.l) {
                    PlayerFigureView(appearance: p.appearance, kit: career.club?.homeKit ?? Kit(), number: p.number, boot: boot)
                        .frame(width: 70, height: 140)
                    VStack(alignment: .leading, spacing: Tokens.Space.s) {
                        Text(verbatim: p.fullName)
                            .font(Tokens.title(.title3))
                            .foregroundStyle(Tokens.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.6)
                        HStack(spacing: Tokens.Space.s) {
                            if let club = career.club { CrestView(crest: club.crest).frame(width: 26, height: 26) }
                            Text(verbatim: career.club?.name ?? "")
                                .font(Tokens.body(.subheadline, weight: .semibold))
                                .foregroundStyle(Tokens.textSecondary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        HStack(spacing: Tokens.Space.xs) {
                            StatBlock(value: "\(p.overall)", caption: lang.t("plr.overall"))
                            StatBlock(value: "\(p.age)", caption: lang.t("plr.age"))
                            StatBlock(value: lang.t("pos.\(p.position.rawValue)"), caption: lang.t("plr.position"))
                            StatBlock(value: "\(p.number)", caption: lang.t("plr.number"))
                        }
                        HStack(spacing: Tokens.Space.s) {
                            BootView(model: boot).frame(width: 34)
                            Text(verbatim: boot.name)
                                .font(Tokens.body(.caption, weight: .semibold))
                                .foregroundStyle(Tokens.textSecondary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                            Text(lang.t("plr.xp", career.xp))
                                .font(Tokens.number(.caption, weight: .bold))
                                .foregroundStyle(Tokens.accent)
                        }
                        tags(p)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("plr.card")
        }
    }

    @ViewBuilder
    private func tags(_ p: Player) -> some View {
        let list: [(String, Color)] = [
            career.retired ? (lang.t("plr.tag.retired"), Tokens.textSecondary) : nil,
            career.isCaptain ? (lang.t("plr.tag.captain"), Tokens.accent) : nil,
            career.isOnLoan ? (lang.t("plr.tag.loan"), Tokens.accent) : nil,
            career.calledUp ? (lang.t("plr.tag.calledUp"), Tokens.positive) : nil,
            p.injuryDays > 0 ? (lang.t("plr.tag.injured", p.injuryDays), Tokens.negative) : nil,
            p.suspendedMatches > 0 ? (lang.t("plr.tag.suspended", p.suspendedMatches), Tokens.negative) : nil,
        ].compactMap { $0 }
        if !list.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Space.xs) {
                    ForEach(list, id: \.0) { TagLabel(text: $0.0, tint: $0.1) }
                }
            }
        }
    }

    // MARK: Confidence and relationships

    private var standing: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("plr.confidence"))
                VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                    MeterBar(value: career.coachConfidence / 100, marks: [PlayerCareer.benchConfidence / 100, PlayerCareer.starterConfidence / 100], height: 10)
                    HStack {
                        Text(verbatim: "\(Int(career.coachConfidence.rounded()))")
                            .font(Tokens.number(.subheadline, weight: .heavy))
                            .foregroundStyle(Tokens.text)
                        Spacer()
                        Text(lang.t("plr.confidence.detail", Int(PlayerCareer.benchConfidence), Int(PlayerCareer.starterConfidence)))
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.textSecondary)
                            .multilineTextAlignment(.trailing)
                    }
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(lang.t("plr.confidence"))
                .accessibilityValue(Text(verbatim: "\(Int(career.coachConfidence.rounded()))"))
                .accessibilityIdentifier("plr.confidence")
                SectionHeader(text: lang.t("plr.relations"))
                relation("plr.relations.teammates", career.relationships.teammates)
                relation("plr.relations.fans", career.relationships.fans)
                relation("plr.relations.coach", career.relationships.coach)
            }
        }
    }

    private func relation(_ key: String, _ value: Int) -> some View {
        HStack(spacing: Tokens.Space.m) {
            Text(lang.t(key))
                .font(Tokens.body(.footnote, weight: .semibold))
                .foregroundStyle(Tokens.text)
                .frame(width: 96, alignment: .leading)
            MeterBar(value: Double(value) / 100, tint: Tokens.amber, height: 10)
            Text(verbatim: "\(value)")
                .font(Tokens.number(.footnote))
                .foregroundStyle(Tokens.textSecondary)
                .frame(width: 30, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lang.t(key))
        .accessibilityValue(Text(verbatim: "\(value)"))
    }

    // MARK: Next match

    private var next: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                if career.retired {
                    retired
                } else if let pending = career.pending {
                    matchDay(pending)
                } else {
                    between
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    @ViewBuilder
    private var retired: some View {
        SectionHeader(text: lang.t("plr.tag.retired"))
        Text(lang.t("plr.home.retired"))
            .font(Tokens.body(.subheadline))
            .foregroundStyle(Tokens.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        Button(lang.t("plr.retire.retrospective")) { session.showsRetrospective = true }
            .buttonStyle(PrimaryButtonStyle(compact: true))
            .accessibilityIdentifier("plr.retrospective")
    }

    private func fixtureLine(home: Int, away: Int, international: Bool) -> some View {
        HStack(spacing: Tokens.Space.s) {
            TeamBadge(world: career.world, id: home, international: international).frame(width: 30, height: 30)
            Text(verbatim: teamName(home, international: international))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(verbatim: "-").foregroundStyle(Tokens.textFaint)
            Text(verbatim: teamName(away, international: international))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            TeamBadge(world: career.world, id: away, international: international).frame(width: 30, height: 30)
        }
        .font(Tokens.title(.subheadline))
        .foregroundStyle(Tokens.text)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private func matchDay(_ pending: PendingMatch) -> some View {
        let setup = session.matchSetup(settings: settings.data)
        let resumable = model.hasInterruptedPlayerMatch(slot: session.slot)
        HStack {
            SectionHeader(text: lang.t("plr.home.matchDay"))
            if pending.isFinal { TagLabel(text: lang.t("plr.home.final")) }
        }
        Text(verbatim: pending.competition)
            .font(Tokens.body(.caption, weight: .semibold))
            .foregroundStyle(Tokens.textSecondary)
        fixtureLine(home: pending.homeID, away: pending.awayID, international: pending.isInternational)
        HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
            TagLabel(text: lang.t(pending.status.key), tint: pending.status == .starter ? Tokens.positive : (pending.status == .bench ? Tokens.accent : Tokens.negative))
            if pending.status != .starter || pending.reason != .confidence {
                Text(lang.t(pending.reason.key))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityIdentifier("plr.selection")
        if !pending.objectives.isEmpty {
            VStack(alignment: .leading, spacing: 3) {
                Text(lang.t("plr.objectives"))
                    .font(Tokens.body(.caption, weight: .bold))
                    .foregroundStyle(Tokens.textSecondary)
                ForEach(pending.objectives, id: \.self) { objective in
                    Label(lang.t(objective.text), systemImage: "scope")
                        .font(Tokens.body(.footnote))
                        .foregroundStyle(Tokens.text)
                }
            }
        }
        if setup == nil {
            Text(lang.t("plr.home.simulateOnly"))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        } else if pending.status == .bench {
            Text(lang.t("plr.home.benchNote"))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        HStack(spacing: Tokens.Space.m) {
            if let setup {
                Button(lang.t(resumable ? "menu.continue.match" : "quick.play")) {
                    model.audio.play(.uiConfirm)
                    if resumable {
                        model.resumeInterruptedMatch()
                    } else {
                        model.play(setup, context: .player(slot: session.slot), canAbandon: false)
                    }
                }
                .buttonStyle(PrimaryButtonStyle(compact: true))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("plr.play")
            }
            Button(lang.t("plr.home.simulate")) {
                model.audio.play(.uiTap)
                // A half-played snapshot of this fixture must not be picked up after the result is in.
                if resumable { model.clearInterruptedMatch() }
                session.simulateMatch()
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .accessibilityIdentifier("plr.simulate")
        }
    }

    @ViewBuilder
    private var between: some View {
        let season = career.season
        SectionHeader(text: lang.t("plr.home.next"))
        Text(lang.t("plr.date", lang.seasonName(season.year), season.day + 1))
            .font(Tokens.body(.caption, weight: .semibold))
            .foregroundStyle(Tokens.textSecondary)
        if season.isOver {
            Text(lang.t("plr.home.seasonOver"))
                .font(Tokens.body(.subheadline))
                .foregroundStyle(Tokens.text)
                .fixedSize(horizontal: false, vertical: true)
        } else if let fixture = season.nextFixture(forClub: career.clubID) {
            fixtureLine(home: fixture.fixture.home, away: fixture.fixture.away, international: false)
            Text(verbatim: "\(career.world.competitionName(fixture.slot)), \(lang.t("plr.home.inDays", max(0, fixture.day - season.day)))")
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
        } else {
            Text(lang.t("plr.home.noFixture"))
                .font(Tokens.body(.subheadline))
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        HStack(spacing: Tokens.Space.m) {
            Button(lang.t(season.isOver ? "plr.home.closeSeason" : "plr.home.advance")) {
                model.audio.play(.uiConfirm)
                session.advance(toNextMatch: true)
            }
            .buttonStyle(PrimaryButtonStyle(compact: true))
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("plr.advance")
            if !season.isOver {
                Button(lang.t("plr.home.advanceDay")) {
                    model.audio.play(.uiTap)
                    session.advance(toNextMatch: false)
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("plr.advanceDay")
            }
        }
    }

    // MARK: Last match

    @ViewBuilder
    private var report: some View {
        if let report = career.lastReport {
            Card {
                VStack(alignment: .leading, spacing: Tokens.Space.m) {
                    HStack {
                        SectionHeader(text: lang.t("plr.report"))
                        TagLabel(text: lang.t("plr.report.\(report.outcome.rawValue)"),
                                 tint: report.outcome == .won ? Tokens.positive : (report.outcome == .lost ? Tokens.negative : Tokens.textSecondary))
                        Text(verbatim: "\(report.goalsFor) - \(report.goalsAgainst)")
                            .font(Tokens.number(.headline, weight: .heavy))
                            .foregroundStyle(Tokens.text)
                    }
                    if report.played {
                        HStack(spacing: Tokens.Space.xs) {
                            StatBlock(value: String(format: "%.1f", report.rating), caption: lang.t("plr.rating"))
                            StatBlock(value: "\(report.minutes)", caption: lang.t("plr.report.minutes"))
                            StatBlock(value: "\(report.goals)", caption: lang.t("pf.stat.goals"))
                            StatBlock(value: "\(report.assists)", caption: lang.t("pf.stat.assists"))
                            StatBlock(value: "+\(report.xpGained)", caption: lang.t("plr.report.xp"))
                        }
                        ForEach(report.objectives, id: \.self) { result in
                            Label(lang.t(result.objective.text), systemImage: result.met ? "checkmark.circle.fill" : "xmark.circle")
                                .font(Tokens.body(.footnote))
                                .foregroundStyle(result.met ? Tokens.positive : Tokens.textSecondary)
                                .accessibilityValue(lang.t(result.met ? "plr.objective.met" : "plr.objective.missed"))
                        }
                    } else {
                        Text(lang.t("plr.report.notPlayed"))
                            .font(Tokens.body(.subheadline))
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    if !report.international {
                        let change = report.confidenceChange
                        Label(lang.t("plr.report.confidence", String(format: "%+.1f", change)),
                              systemImage: change >= 0 ? "arrow.up.right" : "arrow.down.right")
                            .font(Tokens.body(.footnote, weight: .semibold))
                            .foregroundStyle(change >= 0 ? Tokens.positive : Tokens.negative)
                    }
                    ForEach(report.newTraits, id: \.self) { trait in
                        Label(lang.t("plr.report.trait", lang.t(trait.nameKey)), systemImage: "sparkles")
                            .font(Tokens.body(.footnote, weight: .semibold))
                            .foregroundStyle(Tokens.accent)
                    }
                    if report.injuryDays > 0 {
                        Label(lang.t("plr.tag.injured", report.injuryDays), systemImage: "cross.case.fill")
                            .font(Tokens.body(.footnote, weight: .semibold))
                            .foregroundStyle(Tokens.negative)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .accessibilityIdentifier("plr.report")
        }
    }
}
