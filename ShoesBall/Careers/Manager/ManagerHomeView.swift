import SwiftUI

extension LanguageManager {
    /// A game plan's name: the manager's own, or the default one in the language in use.
    func planName(_ plan: GamePlan) -> String {
        plan.customName ?? t(plan.nameKey)
    }
}

/// A titled card of the home screen.
private struct HomeCard<Content: View>: View {
    let title: String
    let icon: String
    @ViewBuilder var content: Content

    var body: some View {
        Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                Label(title.uppercased(), systemImage: icon)
                    .font(Tokens.body(.caption, weight: .bold))
                    .foregroundStyle(Tokens.accent)
                    .accessibilityAddTraits(.isHeader)
                content
            }
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
        }
    }
}

/// What matters today: the next match and how to get to it, and the state of the club at a glance.
struct ManagerHomeView: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private var career: ManagerCareer { session.career }

    var body: some View {
        ManagerPage {
            fixtureCard
            if career.pendingPress != nil { pressCard }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: Tokens.Space.m, alignment: .top)], spacing: Tokens.Space.m) {
                positionCard
                boardCard
                objectivesCard
                lastResultCard
                inboxCard
                trainingCard
            }
        }
    }

    // MARK: Next fixture

    private func team(_ id: Int, trailing: Bool) -> some View {
        let club = career.world.club(id)
        return HStack(spacing: Tokens.Space.m) {
            if trailing { Spacer(minLength: 0) }
            if !trailing, let club { CrestView(crest: club.crest).frame(width: 46, height: 46) }
            VStack(alignment: trailing ? .trailing : .leading, spacing: 2) {
                Text(verbatim: club?.name ?? "")
                    .font(Tokens.title(.headline))
                    .foregroundStyle(id == career.clubID ? Tokens.accent : Tokens.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                RatingStars(rating: TeamInfo.rating(career.world.matchTeam(for: id).starters))
            }
            if trailing, let club { CrestView(crest: club.crest).frame(width: 46, height: 46) }
            if !trailing { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var fixtureCard: some View {
        let pending = career.pendingFixture
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                if let next = pending ?? career.nextFixture {
                    let away = next.fixture.away == career.clubID
                    HStack(spacing: Tokens.Space.s) {
                        SectionHeader(text: lang.t(pending != nil ? "mgr.home.matchDay" : "mgr.home.next"))
                        Text(verbatim: career.world.competitionName(next.slot))
                            .font(Tokens.body(.caption, weight: .bold))
                            .foregroundStyle(Tokens.text)
                            .lineLimit(1)
                        Text(verbatim: "·").foregroundStyle(Tokens.textFaint)
                        Text(lang.t(next.fixture.neutral ? "mgr.home.neutral" : (away ? "quick.away" : "quick.home")))
                            .font(Tokens.body(.caption, weight: .semibold))
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    HStack(spacing: Tokens.Space.m) {
                        team(next.fixture.home, trailing: true)
                        VStack(spacing: 2) {
                            Text(verbatim: lang.seasonDate(year: career.season.year, day: next.day))
                                .font(Tokens.number(.subheadline, weight: .bold))
                                .foregroundStyle(Tokens.text)
                            Text(pending != nil ? lang.t("mgr.home.today") : lang.t("mgr.home.inDays", next.day - career.season.day))
                                .font(Tokens.body(.caption2, weight: .semibold))
                                .foregroundStyle(Tokens.textSecondary)
                        }
                        .frame(minWidth: 96)
                        team(next.fixture.away, trailing: false)
                    }
                } else {
                    SectionHeader(text: lang.t("mgr.home.next"))
                    Text(lang.t(career.isSeasonOver ? "mgr.home.seasonOver" : "mgr.home.noFixtures"))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if pending != nil {
                    lineupWarning
                    matchChoices
                } else {
                    calendarButtons
                }
            }
        }
        .accessibilityIdentifier("mgr.home.fixture")
    }

    @ViewBuilder
    private var lineupWarning: some View {
        let byID = Dictionary(uniqueKeysWithValues: career.squad.map { ($0.id, $0) })
        let eleven = career.currentPlan.lineup
        let missing = 11 - eleven.count + eleven.filter { byID[$0]?.isAvailable == false }.count
        if missing > 0 {
            Button {
                session.tab = .tactics
            } label: {
                Label(lang.t("mgr.home.lineupWarning", missing), systemImage: "exclamationmark.triangle.fill")
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.text)
                    .frame(minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("mgr.home.lineupWarning")
        }
    }

    private var matchChoices: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: Tokens.Space.s)], alignment: .leading, spacing: Tokens.Space.s) {
            if session.hasInterruptedMatch {
                Button {
                    model.audio.play(.uiConfirm)
                    session.resumeInterruptedMatch()
                } label: {
                    Label(lang.t("menu.continue.match"), systemImage: "play.circle.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.play")
            } else {
                Button {
                    model.audio.play(.uiConfirm)
                    session.play(keyMoments: false)
                } label: {
                    Label(lang.t("mgr.home.play"), systemImage: "gamecontroller.fill").frame(maxWidth: .infinity)
                }
                .buttonStyle(PrimaryButtonStyle(compact: true))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("mgr.play")
                Button {
                    model.audio.play(.uiConfirm)
                    session.play(keyMoments: true)
                } label: {
                    Label(lang.t("mgr.home.keyMoments"), systemImage: "timer").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityHint(lang.t("mgr.home.keyMoments.hint"))
                .accessibilityIdentifier("mgr.keyMoments")
            }
            Button {
                model.audio.play(.uiTap)
                session.sheet = .quickViewSetup
            } label: {
                Label(lang.t("mgr.home.quickView"), systemImage: "text.line.first.and.arrowtriangle.forward").frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .accessibilityIdentifier("mgr.quickView")
            Button {
                model.audio.play(.uiConfirm)
                session.simulate()
            } label: {
                Label(lang.t("mgr.home.simulate"), systemImage: "forward.end.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .accessibilityIdentifier("mgr.simulate")
        }
    }

    private var calendarButtons: some View {
        HStack(spacing: Tokens.Space.s) {
            if career.isSeasonOver {
                Button {
                    model.audio.play(.uiConfirm)
                    session.advance(untilMatch: false)
                } label: {
                    Label(lang.t("mgr.home.closeSeason"), systemImage: "flag.checkered")
                }
                .buttonStyle(PrimaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.advance")
            } else {
                Button {
                    model.audio.play(.uiTap)
                    session.advance(untilMatch: false)
                } label: {
                    Label(lang.t("mgr.home.advanceDay"), systemImage: "calendar.badge.plus")
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.advance")
                Button {
                    model.audio.play(.uiConfirm)
                    session.advance(untilMatch: true)
                } label: {
                    Label(lang.t(career.nextFixture == nil ? "mgr.home.advanceEnd" : "mgr.home.advanceMatch"), systemImage: "forward.fill")
                }
                .buttonStyle(PrimaryButtonStyle(compact: true))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("mgr.advanceMatch")
            }
            Spacer(minLength: 0)
        }
    }

    private var pressCard: some View {
        Card(padding: Tokens.Space.m) {
            HStack(spacing: Tokens.Space.m) {
                Image(systemName: "mic.fill").font(.title3).foregroundStyle(Tokens.accent)
                Text(lang.t("mgr.home.press"))
                    .font(Tokens.body(.subheadline, weight: .semibold))
                    .foregroundStyle(Tokens.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(lang.t("mgr.home.press.answer")) { session.sheet = .press }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .accessibilityIdentifier("mgr.press")
            }
        }
    }

    // MARK: At a glance

    private var positionCard: some View {
        let club = career.club
        let record = career.record
        return HomeCard(title: lang.t("mgr.home.position"), icon: "list.number") {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
                Text(lang.t("mgr.ordinal", career.leaguePosition))
                    .font(Tokens.display(34))
                    .foregroundStyle(Tokens.text)
                Text(verbatim: career.world.competitionName(.division(league: club.league, division: club.division)))
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.textSecondary)
                    .lineLimit(2)
            }
            Text(lang.t("mgr.home.record", record.won, record.drawn, record.lost))
                .font(Tokens.number(.caption))
                .foregroundStyle(Tokens.textSecondary)
            HStack(spacing: 4) {
                ForEach(Array(record.recent.suffix(6).enumerated()), id: \.offset) { _, outcome in
                    // A letter as well as a colour for each result.
                    Text(lang.t(outcome > 0 ? "table.won" : (outcome == 0 ? "table.drawn" : "table.lost")))
                        .font(Tokens.body(.caption2, weight: .bold))
                        .foregroundStyle(Tokens.onAccent)
                        .frame(width: 20, height: 20)
                        .background(outcome > 0 ? Tokens.success : (outcome == 0 ? Tokens.amber : Tokens.danger), in: RoundedRectangle(cornerRadius: 5))
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("mgr.home.position")
    }

    private var boardCard: some View {
        let board = career.board
        return HomeCard(title: lang.t("mgr.home.board"), icon: "person.2.badge.gearshape.fill") {
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
                Text(verbatim: "\(board.confidence)")
                    .font(Tokens.display(34))
                    .foregroundStyle(Tokens.text)
                    .contentTransition(.numericText())
                Text(verbatim: "/ 100").font(Tokens.number(.caption)).foregroundStyle(Tokens.textSecondary)
                if board.lastChange != 0 {
                    Label {
                        Text(verbatim: board.lastChange > 0 ? "+\(board.lastChange)" : "\(board.lastChange)")
                    } icon: {
                        Image(systemName: board.lastChange > 0 ? "arrow.up.right" : "arrow.down.right")
                    }
                    .font(Tokens.number(.caption, weight: .bold))
                    .foregroundStyle(board.lastChange > 0 ? Tokens.success : Tokens.danger)
                }
            }
            MeterBar(value: Double(board.confidence) / 100, tint: CareerStyle.tone(board.confidence + 10), height: 8)
            Text(lang.t(board.confidence >= 70 ? "mgr.home.board.high" : (board.confidence >= 35 ? "mgr.home.board.fair" : "mgr.home.board.low")))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("mgr.home.board")
    }

    private var objectivesCard: some View {
        HomeCard(title: lang.t("mgr.home.objectives"), icon: "target") {
            ForEach(career.board.objectives) { objective in
                let met = career.isMet(objective)
                HStack(alignment: .top, spacing: Tokens.Space.s) {
                    Image(systemName: met ? "checkmark.circle.fill" : "circle.dashed")
                        .foregroundStyle(met ? Tokens.success : Tokens.textFaint)
                        .accessibilityLabel(lang.t(met ? "mgr.objective.onTrack" : "mgr.objective.behind"))
                    Text(lang.career(objective.descriptionKey, objective.arguments))
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Button(lang.t("mgr.home.details")) {
                session.clubTab = .board
                session.tab = .club
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
        }
    }

    private var inboxCard: some View {
        HomeCard(title: lang.t("mgr.tab.inbox"), icon: "tray.full.fill") {
            Text(lang.t("mgr.hub.unread", career.unreadCount))
                .font(Tokens.title(.title3))
                .foregroundStyle(Tokens.text)
            if let newest = career.inbox.first {
                Text(lang.career(newest.titleKey, newest.arguments))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    .lineLimit(2)
            }
            Button(lang.t("mgr.home.openInbox")) { session.tab = .inbox }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.home.inbox")
        }
    }

    private var lastResultCard: some View {
        let last = career.season.fixtures(ofClub: career.clubID).last { $0.fixture.isPlayed }
        return HomeCard(title: lang.t("mgr.home.lastResult"), icon: "soccerball") {
            if let last, let score = last.fixture.score {
                let home = career.world.club(last.fixture.home), away = career.world.club(last.fixture.away)
                let spoken = [home?.name ?? "", String(score.home) + ",", away?.name ?? "", String(score.away)].joined(separator: " ")
                Text(verbatim: "\(home?.shortName ?? "") \(score.home) - \(score.away) \(away?.shortName ?? "")")
                    .font(Tokens.number(.title3, weight: .heavy))
                    .foregroundStyle(Tokens.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityLabel(spoken)
                if let h = score.homeShootout, let a = score.awayShootout {
                    Text(lang.t("comp.pens", h, a)).font(Tokens.body(.caption2)).foregroundStyle(Tokens.textSecondary)
                }
                Text(verbatim: "\(career.world.competitionName(last.slot)) · \(lang.seasonDate(year: career.season.year, day: last.day))")
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    .lineLimit(2)
                if session.lastPlayed != nil {
                    Button(lang.t("mgr.home.report")) { session.sheet = .result }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                        .accessibilityIdentifier("mgr.home.report")
                }
            } else {
                Text(lang.t("mgr.home.noResult"))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
            }
        }
    }

    private var trainingCard: some View {
        HomeCard(title: lang.t("mgr.tab.training"), icon: "figure.run") {
            Text(lang.t("mgr.training.intensity." + career.training.intensity.rawValue))
                .font(Tokens.title(.title3))
                .foregroundStyle(Tokens.text)
            Text(lang.t("mgr.training.drillsLeft", career.drillsLeftThisWeek, ManagerCareer.drillsPerWeek))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
            Label(lang.t(career.isTransferWindowOpen ? "mgr.transfers.window.open" : "mgr.transfers.window.closed"),
                  systemImage: career.isTransferWindowOpen ? "lock.open.fill" : "lock.fill")
                .font(Tokens.body(.caption, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
            Button(lang.t("mgr.home.openTraining")) { session.tab = .training }
                .buttonStyle(SecondaryButtonStyle(compact: true))
        }
    }
}

/// Out of a job: why, and the clubs that would have the manager.
struct ManagerSackedView: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @State private var accepting: JobOffer?

    private var career: ManagerCareer { session.career }

    var body: some View {
        ManagerPage {
            Card {
                HStack(alignment: .top, spacing: Tokens.Space.l) {
                    Image(systemName: "door.right.hand.open")
                        .font(.system(size: 40))
                        .foregroundStyle(Tokens.danger)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: Tokens.Space.s) {
                        Text(lang.t("mgr.sacked.title"))
                            .font(Tokens.title(.title2))
                            .foregroundStyle(Tokens.text)
                        Text(lang.t("mgr.sacked.body", career.club.name))
                            .font(Tokens.body(.subheadline))
                            .foregroundStyle(Tokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
            }
            .accessibilityIdentifier("mgr.sacked")
            SectionHeader(text: lang.t("mgr.sacked.offers"))
            if career.jobOffers.isEmpty {
                EmptyStateCard(icon: "envelope.open", text: lang.t("mgr.sacked.noOffers"))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 280), spacing: Tokens.Space.m, alignment: .top)], spacing: Tokens.Space.m) {
                ForEach(career.jobOffers) { offer in
                    if let club = career.world.club(offer.clubID) {
                        Card(padding: Tokens.Space.m) {
                            HStack(spacing: Tokens.Space.m) {
                                CrestView(crest: club.crest).frame(width: 52, height: 52)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(verbatim: club.name)
                                        .font(Tokens.title(.headline))
                                        .foregroundStyle(Tokens.text)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                    Text(verbatim: career.world.competitionName(.division(league: club.league, division: club.division)))
                                        .font(Tokens.body(.caption))
                                        .foregroundStyle(Tokens.textSecondary)
                                    RatingStars(rating: TeamInfo.rating(career.world.matchTeam(for: club.id).starters))
                                }
                                Spacer(minLength: 0)
                                Button(lang.t("mgr.sacked.accept")) { accepting = offer }
                                    .buttonStyle(PrimaryButtonStyle(compact: true))
                                    .accessibilityIdentifier("mgr.job.\(offer.id)")
                            }
                        }
                    }
                }
            }
        }
        .confirmationDialog(lang.t("mgr.sacked.accept.confirm", accepting.flatMap { career.world.club($0.clubID)?.name } ?? ""),
                            isPresented: Binding(get: { accepting != nil }, set: { if !$0 { accepting = nil } }), titleVisibility: .visible,
                            presenting: accepting) { offer in
            Button(lang.t("mgr.sacked.accept")) {
                model.audio.play(.uiConfirm)
                session.change { _ = $0.acceptOffer(offer.id) }
                session.editingPlan = session.career.activePlan
            }
            Button(lang.t("common.cancel"), role: .cancel) {}
        }
    }
}
