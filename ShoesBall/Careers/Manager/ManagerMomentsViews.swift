import SwiftUI

/// A press conference: one question, three answers, and what the answer given caused.
struct ManagerPressSheet: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private struct Outcome {
        var answer: PressAnswer
        var arguments: [String]
        var playerName: String?
    }

    @State private var outcome: Outcome?

    var body: some View {
        SheetScaffold(title: lang.t("mgr.press.title")) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                if let outcome {
                    consequences(outcome)
                } else if let conference = session.career.pendingPress {
                    question(conference)
                } else {
                    EmptyStateCard(icon: "mic.slash.fill", text: lang.t("mgr.press.gone"))
                }
            }
        }
    }

    @ViewBuilder
    private func question(_ conference: PressConference) -> some View {
        Card {
            HStack(alignment: .top, spacing: Tokens.Space.m) {
                Image(systemName: "mic.fill").font(.title2).foregroundStyle(Tokens.accent).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                    Text(lang.t(conference.afterMatch ? "mgr.press.after" : "mgr.press.before"))
                        .font(Tokens.body(.caption, weight: .bold))
                        .foregroundStyle(Tokens.accent)
                    Text(lang.career(conference.questionKey, conference.arguments))
                        .font(Tokens.title(.title3))
                        .foregroundStyle(Tokens.text)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
            }
        }
        ForEach(Array(conference.answers.enumerated()), id: \.offset) { index, answer in
            Button {
                model.audio.play(.uiConfirm)
                let name = session.career.world.player(conference.playerID)?.fullName
                if let given = session.change({ $0.answerPress(index) }) {
                    outcome = Outcome(answer: given, arguments: conference.arguments, playerName: name)
                }
            } label: {
                HStack(spacing: Tokens.Space.m) {
                    Image(systemName: "quote.opening").foregroundStyle(Tokens.accent)
                    Text(lang.career(answer.key, conference.arguments))
                        .font(Tokens.body(.subheadline, weight: .semibold))
                        .foregroundStyle(Tokens.text)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    Spacer(minLength: 0)
                }
                .padding(Tokens.Space.m)
                .frame(minHeight: 52)
                .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(Tokens.stroke))
                .contentShape(Rectangle())
            }
            .buttonStyle(TileButtonStyle())
            .accessibilityIdentifier("mgr.press.answer.\(index)")
        }
        Button(lang.t("mgr.press.skip")) {
            session.change { $0.skipPress() }
            session.sheet = nil
        }
        .buttonStyle(SecondaryButtonStyle(compact: true))
        .accessibilityIdentifier("mgr.press.skip")
    }

    @ViewBuilder
    private func consequences(_ outcome: Outcome) -> some View {
        let answer = outcome.answer
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                Text(lang.t("mgr.press.said"))
                    .font(Tokens.body(.caption, weight: .bold))
                    .foregroundStyle(Tokens.accent)
                Text(lang.career(answer.key, outcome.arguments))
                    .font(Tokens.title(.headline))
                    .foregroundStyle(Tokens.text)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        SectionHeader(text: lang.t("mgr.press.effects"))
        if answer.squadMorale == 0 && answer.playerMorale == 0 && answer.boardConfidence == 0 {
            EmptyStateCard(icon: "equal.circle", text: lang.t("mgr.press.noEffect"))
        }
        if answer.squadMorale != 0 { effect(lang.t("mgr.press.effect.squad"), answer.squadMorale) }
        if answer.playerMorale != 0, let name = outcome.playerName { effect(lang.t("mgr.press.effect.player", name), answer.playerMorale) }
        if answer.boardConfidence != 0 { effect(lang.t("mgr.press.effect.board"), answer.boardConfidence) }
        Button(lang.t("common.ok")) { session.sheet = nil }
            .buttonStyle(PrimaryButtonStyle(compact: true))
            .keyboardShortcut(.defaultAction)
            .accessibilityIdentifier("mgr.press.done")
    }

    private func effect(_ label: String, _ change: Int) -> some View {
        HStack(spacing: Tokens.Space.m) {
            Image(systemName: change > 0 ? "arrow.up.circle.fill" : "arrow.down.circle.fill")
                .foregroundStyle(change > 0 ? Tokens.success : Tokens.danger)
            Text(label)
                .font(Tokens.body(.subheadline, weight: .semibold))
                .foregroundStyle(Tokens.text)
            Spacer(minLength: 0)
            Text(verbatim: change > 0 ? "+\(change)" : "\(change)")
                .font(Tokens.number(.headline, weight: .bold))
                .foregroundStyle(change > 0 ? Tokens.success : Tokens.danger)
        }
        .padding(Tokens.Space.m)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// How the season that has just closed ended, for the user's club and everywhere else.
struct ManagerSeasonSummarySheet: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private var career: ManagerCareer { session.career }
    private var world: World { career.world }

    var body: some View {
        SheetScaffold(title: lang.t("mgr.season.title", lang.seasonName(career.lastSummary?.year ?? career.season.year - 1))) {
            if let summary = career.lastSummary {
                VStack(alignment: .leading, spacing: Tokens.Space.l) {
                    if let own = career.seasons.last, own.year == summary.year { ownSeason(own) }
                    if summary.continentalWinnerID >= 0 || summary.nationsCupWinnerID >= 0 {
                        Card(padding: Tokens.Space.m) {
                            VStack(spacing: 0) {
                                if summary.continentalWinnerID >= 0 {
                                    winner(world.continentalName, clubID: summary.continentalWinnerID)
                                }
                                if summary.nationsCupWinnerID >= 0, let nation = world.nation(summary.nationsCupWinnerID) {
                                    HStack(spacing: Tokens.Space.m) {
                                        FlagView(colours: nation.flagColours, layout: nation.flagLayout).frame(width: 30, height: 20).clipShape(RoundedRectangle(cornerRadius: 3))
                                        label(world.nationsCupName, value: nation.name)
                                    }
                                    .frame(minHeight: 40)
                                }
                            }
                        }
                    }
                    // The user's own league comes first.
                    let ownLeague = career.club.league
                    let ordered = summary.leagues.sorted { ($0.league == ownLeague ? 0 : 1, $0.league) < ($1.league == ownLeague ? 0 : 1, $1.league) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 320), spacing: Tokens.Space.l, alignment: .top)], spacing: Tokens.Space.l) {
                        ForEach(ordered, id: \.league) { entry in league(entry) }
                    }
                }
            } else {
                EmptyStateCard(icon: "calendar", text: lang.t("mgr.season.none"))
            }
        }
        .onAppear {
            if career.seasons.last?.trophies.isEmpty == false { model.audio.setMusic(.ceremony) }
        }
        .onDisappear { model.audio.setMusic(.career) }
    }

    private func ownSeason(_ own: CareerSeason) -> some View {
        Card {
            HStack(spacing: Tokens.Space.l) {
                Image(systemName: own.trophies.isEmpty ? "flag.checkered" : "trophy.fill")
                    .font(.system(size: 40))
                    .foregroundStyle(Tokens.brandGradient)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                    Text(verbatim: own.clubName)
                        .font(Tokens.title(.title3))
                        .foregroundStyle(Tokens.text)
                    Text(lang.t("mgr.season.finish", own.position, own.record.won, own.record.drawn, own.record.lost))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                    Text(lang.t("mgr.season.objectives", own.objectivesMet, own.objectivesTotal))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                    ForEach(Array(own.trophies.enumerated()), id: \.offset) { _, kind in
                        Label(lang.t("mgr.honour." + kind.rawValue), systemImage: "rosette")
                            .font(Tokens.body(.subheadline, weight: .bold))
                            .foregroundStyle(Tokens.accent)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("mgr.season.own")
    }

    private func label(_ title: String, value: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(verbatim: title)
                .font(Tokens.body(.caption2, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
                .lineLimit(1)
            Text(verbatim: value)
                .font(Tokens.body(.subheadline, weight: .bold))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func winner(_ title: String, clubID: Int) -> some View {
        HStack(spacing: Tokens.Space.m) {
            if let club = world.club(clubID) { CrestView(crest: club.crest).frame(width: 30, height: 30) }
            label(title, value: world.club(clubID)?.name ?? "")
        }
        .frame(minHeight: 40)
        .accessibilityElement(children: .combine)
    }

    private func award(_ title: String, _ award: SeasonAward?, goals: Bool) -> some View {
        Group {
            if let award {
                HStack(spacing: Tokens.Space.m) {
                    Image(systemName: goals ? "soccerball" : "star.fill").foregroundStyle(Tokens.amber).frame(width: 30)
                    label(title, value: award.playerName)
                    Text(verbatim: goals ? "\(Int(award.value))" : award.value.formatted(.number.precision(.fractionLength(2)).locale(lang.locale)))
                        .font(Tokens.number(.subheadline, weight: .bold))
                        .foregroundStyle(Tokens.text)
                }
                .frame(minHeight: 40)
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func names(_ ids: [Int]) -> String {
        ids.compactMap { world.club($0)?.name }.joined(separator: ", ")
    }

    private func league(_ entry: LeagueSeasonSummary) -> some View {
        let info = world.leagues.indices.contains(entry.league) ? world.leagues[entry.league] : nil
        return VStack(alignment: .leading, spacing: Tokens.Space.s) {
            SectionHeader(text: info?.name ?? "")
            Card(padding: Tokens.Space.m) {
                VStack(alignment: .leading, spacing: 0) {
                    winner(lang.t("comp.champion"), clubID: entry.championID)
                    if entry.cupWinnerID >= 0 { winner(info?.cupName ?? "", clubID: entry.cupWinnerID) }
                    if entry.secondDivisionChampionID >= 0 {
                        winner(info.map { $0.divisionNames.indices.contains(1) ? $0.divisionNames[1] : "" } ?? "", clubID: entry.secondDivisionChampionID)
                    }
                    Divider().overlay(Tokens.stroke).padding(.vertical, Tokens.Space.xs)
                    award(lang.t("mgr.season.topScorer"), entry.topScorer, goals: true)
                    award(lang.t("mgr.season.bestPlayer"), entry.bestPlayer, goals: false)
                    award(lang.t("mgr.season.bestYoung"), entry.bestYoungPlayer, goals: false)
                    if !entry.promoted.isEmpty {
                        Label(lang.t("mgr.season.promoted", names(entry.promoted)), systemImage: "arrowtriangle.up.fill")
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.text)
                            .padding(.top, Tokens.Space.xs)
                    }
                    if !entry.relegated.isEmpty {
                        Label(lang.t("mgr.season.relegated", names(entry.relegated)), systemImage: "arrowtriangle.down.fill")
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.text)
                            .padding(.top, Tokens.Space.xs)
                    }
                }
            }
        }
    }
}
