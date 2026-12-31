import SwiftUI

/// Both sides and the score of a match, as the result card and the quick view show it.
private struct ScoreHeader: View {
    let match: PlayedMatch
    let world: World
    let homeGoals: Int
    let awayGoals: Int
    var centre: String?

    var body: some View {
        HStack(spacing: Tokens.Space.m) {
            side(match.homeID, trailing: true)
            VStack(spacing: 0) {
                Text(verbatim: "\(homeGoals) - \(awayGoals)")
                    .font(Tokens.display(38))
                    .foregroundStyle(Tokens.text)
                    .contentTransition(.numericText())
                if let centre {
                    Text(verbatim: centre)
                        .font(Tokens.number(.caption, weight: .bold))
                        .foregroundStyle(Tokens.accent)
                }
            }
            .frame(minWidth: 120)
            side(match.awayID, trailing: false)
        }
        .accessibilityElement(children: .combine)
    }

    private func side(_ id: Int, trailing: Bool) -> some View {
        let club = world.club(id)
        return HStack(spacing: Tokens.Space.s) {
            if trailing { Spacer(minLength: 0) }
            if !trailing, let club { CrestView(crest: club.crest).frame(width: 40, height: 40) }
            Text(verbatim: club?.name ?? "")
                .font(Tokens.title(.headline))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            if trailing, let club { CrestView(crest: club.crest).frame(width: 40, height: 40) }
            if !trailing { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity)
    }
}

/// The match that has just been recorded: score, scorers and how the user's players did.
struct ManagerResultSheet: View {
    @Environment(ManagerSession.self) private var session
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        SheetScaffold(title: lang.t("mgr.result.title")) {
            if let match = session.lastPlayed {
                let result = match.result
                VStack(alignment: .leading, spacing: Tokens.Space.l) {
                    Card {
                        VStack(spacing: Tokens.Space.s) {
                            Text(verbatim: match.competition)
                                .font(Tokens.body(.caption, weight: .bold))
                                .foregroundStyle(Tokens.accent)
                            ScoreHeader(match: match, world: session.career.world, homeGoals: result.homeGoals, awayGoals: result.awayGoals)
                            if let h = result.homeShootout, let a = result.awayShootout {
                                Text(lang.t("comp.pens", h, a)).font(Tokens.body(.caption, weight: .semibold)).foregroundStyle(Tokens.textSecondary)
                            } else if result.wentToExtraTime {
                                Text(lang.t("comp.aet")).font(Tokens.body(.caption, weight: .semibold)).foregroundStyle(Tokens.textSecondary)
                            }
                            if !result.goals.isEmpty {
                                Divider().overlay(Tokens.stroke)
                                HStack(alignment: .top, spacing: Tokens.Space.l) {
                                    scorers(result, team: 0, alignment: .trailing)
                                    Image(systemName: "soccerball").foregroundStyle(Tokens.textFaint).accessibilityHidden(true)
                                    scorers(result, team: 1, alignment: .leading)
                                }
                            }
                        }
                    }
                    .accessibilityIdentifier("mgr.result.score")
                    stats(result)
                    SectionHeader(text: lang.t("mgr.result.ratings"))
                    ratings(match)
                }
            } else {
                EmptyStateCard(icon: "soccerball", text: lang.t("mgr.home.noResult"))
            }
        }
    }

    private func scorers(_ result: MatchResult, team: Int, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 2) {
            ForEach(Array(result.goals.enumerated()).filter { $0.element.team == team }, id: \.offset) { _, goal in
                HStack(spacing: 4) {
                    Text(goal.ownGoal ? lang.t("match.goal.own", goal.scorerName, goal.minute) : lang.t("match.goal.by", goal.scorerName, goal.minute))
                    if goal.penalty { Text(lang.t("match.penalty.short")) }
                }
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            }
        }
        .frame(maxWidth: .infinity, alignment: alignment == .trailing ? .trailing : .leading)
    }

    private func stats(_ result: MatchResult) -> some View {
        let rows: [(String, String, String)] = [
            ("stats.possession", "\(Int((result.possession(of: 0) * 100).rounded()))%", "\(Int((result.possession(of: 1) * 100).rounded()))%"),
            ("stats.shots", "\(result.homeStats.shots)", "\(result.awayStats.shots)"),
            ("stats.onTarget", "\(result.homeStats.shotsOnTarget)", "\(result.awayStats.shotsOnTarget)"),
            ("stats.corners", "\(result.homeStats.corners)", "\(result.awayStats.corners)"),
            ("stats.fouls", "\(result.homeStats.fouls)", "\(result.awayStats.fouls)"),
        ]
        return Card(padding: Tokens.Space.m) {
            VStack(spacing: 0) {
                ForEach(rows, id: \.0) { row in
                    HStack {
                        Text(verbatim: row.1).font(Tokens.number(.subheadline)).frame(width: 60, alignment: .leading)
                        Text(lang.t(row.0)).font(Tokens.body(.caption)).foregroundStyle(Tokens.textSecondary).frame(maxWidth: .infinity)
                        Text(verbatim: row.2).font(Tokens.number(.subheadline)).frame(width: 60, alignment: .trailing)
                    }
                    .foregroundStyle(Tokens.text)
                    .frame(minHeight: 26)
                    .accessibilityElement(children: .combine)
                }
            }
        }
    }

    private func ratings(_ match: PlayedMatch) -> some View {
        let lines = match.result.lines.filter { $0.team == match.userTeam && $0.played }
            .sorted { ($0.stats.rating, -$0.playerID) > ($1.stats.rating, -$1.playerID) }
        return Card(padding: Tokens.Space.m) {
            VStack(spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.element.playerID) { index, line in
                    if index > 0 { Divider().overlay(Tokens.stroke) }
                    HStack(spacing: Tokens.Space.s) {
                        PositionBadge(position: line.position)
                        Text(verbatim: line.name)
                            .font(Tokens.body(.subheadline, weight: .semibold))
                            .foregroundStyle(Tokens.text)
                            .lineLimit(1)
                        if line.playerID == match.result.playerOfTheMatchID {
                            Image(systemName: "star.circle.fill").foregroundStyle(Tokens.amber).accessibilityLabel(lang.t("match.playerOfTheMatch"))
                        }
                        if line.stats.goals > 0 {
                            Label { Text(verbatim: "\(line.stats.goals)") } icon: { Image(systemName: "soccerball") }
                                .font(Tokens.number(.caption))
                                .foregroundStyle(Tokens.textSecondary)
                                .accessibilityLabel(lang.t("mgr.tally.goals") + " \(line.stats.goals)")
                        }
                        if line.yellowCards > 0 || line.sentOff {
                            Image(systemName: "rectangle.portrait.fill")
                                .font(.caption)
                                .foregroundStyle(line.sentOff ? Tokens.danger : Tokens.yellowCard)
                                .accessibilityLabel(lang.t(line.sentOff ? "match.card.red" : "match.card.yellow"))
                        }
                        if line.injured {
                            Image(systemName: "cross.case.fill").font(.caption).foregroundStyle(Tokens.danger).accessibilityLabel(lang.t("match.injury"))
                        }
                        Spacer(minLength: 0)
                        Text(verbatim: "\(Int(line.stats.minutes.rounded()))'")
                            .font(Tokens.number(.caption, weight: .regular))
                            .foregroundStyle(Tokens.textSecondary)
                        Text(verbatim: line.stats.rating.formatted(.number.precision(.fractionLength(1)).locale(lang.locale)))
                            .font(Tokens.number(.subheadline, weight: .bold))
                            .foregroundStyle(Tokens.onAccent)
                            .frame(width: 44, height: 26)
                            .background(line.stats.rating >= 7 ? Tokens.success : (line.stats.rating >= 6 ? Tokens.amber : Tokens.danger),
                                        in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    }
                    .frame(minHeight: 40)
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .accessibilityIdentifier("mgr.result.ratings")
    }
}

/// The one tactical call the quick view allows: which plan and mentality the team starts and ends the match with.
struct ManagerQuickViewSetupSheet: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private var career: ManagerCareer { session.career }

    var body: some View {
        SheetScaffold(title: lang.t("mgr.quick.title")) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                Label(lang.t("mgr.quick.note"), systemImage: "info.circle.fill")
                    .font(Tokens.body(.subheadline))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Card {
                    VStack(alignment: .leading, spacing: Tokens.Space.m) {
                        SectionHeader(text: lang.t("mgr.quick.plan"))
                        ScrollView(.horizontal, showsIndicators: false) {
                            ChoiceBar(options: career.plans.indices.map { ($0, lang.planName(career.plans[$0])) },
                                      selection: Binding(get: { career.activePlan }, set: { index in
                                          session.change { $0.setActivePlan(index) }
                                          session.editingPlan = index
                                      }), identifier: "mgr.quick.plan")
                        }
                        SectionHeader(text: lang.t("tactic.mentality"))
                        ScrollView(.horizontal, showsIndicators: false) {
                            ChoiceBar(options: Mentality.allCases.map { ($0, lang.t("mentality.\($0.rawValue)")) },
                                      selection: Binding(get: { career.currentPlan.tactic.mentality }, set: { mentality in
                                          session.change { career in
                                              var tactic = career.currentPlan.tactic
                                              tactic.mentality = mentality
                                              career.setTactic(tactic, plan: career.activePlan)
                                          }
                                      }))
                        }
                        Text(verbatim: career.currentPlan.tactic.formation.label)
                            .font(Tokens.number(.subheadline, weight: .bold))
                            .foregroundStyle(Tokens.textSecondary)
                    }
                }
                Button {
                    model.audio.play(.uiConfirm)
                    session.sheet = nil
                    session.startLive()
                } label: {
                    Label(lang.t("mgr.quick.start"), systemImage: "play.fill")
                }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("mgr.quick.start")
            }
        }
    }
}

/// A simulated match told minute by minute. The result already exists; this only decides how fast it is revealed.
struct QuickViewScreen: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private struct Event: Identifiable {
        enum Kind { case marker, goal, saved, wide }

        let id: Int
        let minute: Int
        let kind: Kind
        let team: Int
        let text: String
    }

    /// Milliseconds a match minute takes at normal speed: ninety of them in about thirty-six seconds.
    private static let minuteDuration = 400

    var body: some View {
        if let live = session.live {
            let result = live.match.result
            let total = result.wentToExtraTime ? 120 : 90
            let finished = live.minute >= total
            let shown = events(live.match, total: total).filter { $0.minute <= live.minute }
            let goals = result.goals.filter { finished || $0.minute <= live.minute }
            ZStack {
                ScreenBackground()
                VStack(spacing: Tokens.Space.m) {
                    Card(padding: Tokens.Space.m) {
                        VStack(spacing: Tokens.Space.xs) {
                            Text(verbatim: live.match.competition)
                                .font(Tokens.body(.caption, weight: .bold))
                                .foregroundStyle(Tokens.accent)
                            ScoreHeader(match: live.match, world: session.career.world,
                                        homeGoals: finished ? result.homeGoals : goals.filter { $0.team == 0 }.count,
                                        awayGoals: finished ? result.awayGoals : goals.filter { $0.team == 1 }.count,
                                        centre: finished ? lang.t("match.fullTime") : "\(live.minute)'")
                            if finished, let h = result.homeShootout, let a = result.awayShootout {
                                Text(lang.t("comp.pens", h, a)).font(Tokens.body(.caption, weight: .semibold)).foregroundStyle(Tokens.textSecondary)
                            }
                            MeterBar(value: Double(live.minute) / Double(total), tint: Tokens.pitch, height: 4)
                        }
                    }
                    .animation(reduceMotion ? nil : Tokens.snappy, value: goals.count)
                    controls(live, finished: finished, total: total)
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: Tokens.Space.xs) {
                            ForEach(shown.reversed()) { event in row(event) }
                        }
                    }
                    .accessibilityIdentifier("mgr.live.events")
                }
                .padding(.horizontal, Tokens.Space.xl)
                .padding(.vertical, Tokens.Space.m)
            }
            .task { await run(total: total) }
        }
    }

    private func controls(_ live: LiveSimulation, finished: Bool, total: Int) -> some View {
        HStack(spacing: Tokens.Space.m) {
            Text(lang.t("mgr.live.simulated"))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
                .lineLimit(2)
            Spacer(minLength: 0)
            if finished {
                Button(lang.t("common.continue")) {
                    model.audio.play(.uiConfirm)
                    session.finishLive()
                }
                .buttonStyle(PrimaryButtonStyle(compact: true))
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("mgr.live.finish")
            } else {
                ChoiceBar(options: [(1, "1x"), (2, "2x"), (4, "4x")],
                          selection: Binding(get: { live.speed }, set: { session.live?.speed = $0 }), identifier: "mgr.live.speed")
                    .accessibilityLabel(lang.t("mgr.live.speed"))
                Button {
                    session.live?.paused.toggle()
                } label: {
                    Label(lang.t(live.paused ? "match.resume" : "match.pause"), systemImage: live.paused ? "play.fill" : "pause.fill")
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.live.pause")
                Button {
                    session.live?.minute = total
                } label: {
                    Label(lang.t("match.replay.skip"), systemImage: "forward.end.fill")
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.live.skip")
            }
        }
    }

    private func row(_ event: Event) -> some View {
        let icon: String
        let tint: Color
        switch event.kind {
        case .marker: icon = "flag.fill"; tint = Tokens.textFaint
        case .goal: icon = "soccerball"; tint = Tokens.accent
        case .saved: icon = "hand.raised.fill"; tint = Tokens.info
        case .wide: icon = "arrow.up.right"; tint = Tokens.textFaint
        }
        return HStack(spacing: Tokens.Space.m) {
            Text(verbatim: "\(event.minute)'")
                .font(Tokens.number(.caption, weight: .bold))
                .foregroundStyle(Tokens.textSecondary)
                .frame(width: 36, alignment: .trailing)
            Image(systemName: icon).foregroundStyle(tint).frame(width: 22)
            Text(verbatim: event.text)
                .font(Tokens.body(.subheadline, weight: event.kind == .goal ? .bold : .regular))
                .foregroundStyle(Tokens.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, Tokens.Space.m)
        .frame(minHeight: 36)
        .background(event.kind == .goal ? Tokens.amber.opacity(0.16) : Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    /// Everything the result says happened, in the order it happened.
    private func events(_ match: PlayedMatch, total: Int) -> [Event] {
        let result = match.result
        let world = session.career.world
        func club(_ team: Int) -> String { world.club(team == 0 ? match.homeID : match.awayID)?.name ?? "" }
        let names = Dictionary(result.lines.map { ($0.playerID, $0.name) }, uniquingKeysWith: { first, _ in first })
        var list: [(minute: Int, order: Int, kind: Event.Kind, team: Int, text: String)] = []
        list.append((0, 0, .marker, 0, lang.t("mgr.live.kickOff")))
        list.append((45, 3, .marker, 0, lang.t("match.halfTime")))
        if result.wentToExtraTime { list.append((90, 3, .marker, 0, lang.t("match.extraTime.next"))) }
        for goal in result.goals {
            let key = goal.ownGoal ? "mgr.live.ownGoal" : (goal.penalty ? "mgr.live.penaltyGoal" : "mgr.live.goal")
            list.append((min(goal.minute, total), 2, .goal, goal.team, lang.t(key, goal.scorerName, club(goal.team))))
        }
        for shot in result.shots where !shot.goal {
            let name = names[shot.player] ?? club(shot.team)
            list.append((min(shot.minute, total), 1, shot.onTarget ? .saved : .wide, shot.team,
                         lang.t(shot.onTarget ? "mgr.live.saved" : "mgr.live.wide", name, club(shot.team))))
        }
        if let h = result.homeShootout, let a = result.awayShootout {
            list.append((total, 4, .marker, 0, lang.t("match.shootout.score", h, a)))
        }
        list.append((total, 5, .marker, 0, lang.t("match.fullTime")))
        return list.sorted { ($0.minute, $0.order) < ($1.minute, $1.order) }.enumerated().map {
            Event(id: $0.offset, minute: $0.element.minute, kind: $0.element.kind, team: $0.element.team, text: $0.element.text)
        }
    }

    /// Moves the clock on while the screen is up.
    private func run(total: Int) async {
        while !Task.isCancelled {
            guard let live = session.live, live.minute < total else { return }
            try? await Task.sleep(for: .milliseconds(QuickViewScreen.minuteDuration / max(1, live.speed)))
            guard var now = session.live, !Task.isCancelled else { return }
            if !now.paused && now.minute < total {
                now.minute += 1
                let scored = now.match.result.goals.contains { $0.minute == now.minute }
                session.live = now
                if scored {
                    model.audio.play(.uiConfirm)
                    model.haptics.play(.goal)
                }
            }
        }
    }
}
