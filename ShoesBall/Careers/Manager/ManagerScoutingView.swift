import SwiftUI

extension ManagerCareer {
    /// The league or the nation a scout was sent to, by name.
    func scopeName(_ scope: ScoutingScope) -> String {
        switch scope.kind {
        case .league: return world.leagues.indices.contains(scope.index) ? world.leagues[scope.index].name : ""
        case .nation: return world.nation(scope.index)?.name ?? ""
        }
    }
}

/// How well a player is known, as filled dots out of three.
private struct KnowledgeDots: View {
    let level: Int
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...3, id: \.self) { step in
                Image(systemName: step <= level ? "circle.fill" : "circle")
                    .font(.system(size: 8))
                    .foregroundStyle(step <= level ? Tokens.accent : Tokens.textFaint)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lang.t("mgr.scout.level.\(clamp(level, 0, 3))"))
    }
}

/// The scouts, where they are and what they have brought back.
struct ManagerScoutingView: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @State private var dismissing: Scout?

    private var career: ManagerCareer { session.career }

    var body: some View {
        let scouting = career.scouting
        ManagerPage {
            HStack {
                SectionHeader(text: lang.t("mgr.scouting.staff", scouting.scouts.count, Scouting.maximumScouts))
                Button {
                    model.audio.play(.uiConfirm)
                    session.change { _ = $0.hireScout() }
                } label: {
                    Label(lang.t("mgr.scouting.hire", lang.money(career.scoutHiringCost)), systemImage: "person.badge.plus")
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .disabled(scouting.scouts.count >= Scouting.maximumScouts || career.club.balance < career.scoutHiringCost)
                .accessibilityIdentifier("mgr.scouting.hire")
            }
            if scouting.scouts.isEmpty {
                EmptyStateCard(icon: "binoculars", text: lang.t("mgr.scouting.noScouts"))
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: Tokens.Space.m, alignment: .top)], spacing: Tokens.Space.m) {
                ForEach(scouting.scouts) { scout in scoutCard(scout) }
            }
            SectionHeader(text: lang.t("mgr.scouting.reports"))
            if scouting.reports.isEmpty {
                EmptyStateCard(icon: "doc.text.magnifyingglass", text: lang.t("mgr.scouting.noReports"))
            } else {
                Card(padding: Tokens.Space.m) {
                    VStack(spacing: 0) {
                        ForEach(Array(scouting.reports.enumerated()), id: \.element.id) { index, report in
                            if index > 0 { Divider().overlay(Tokens.stroke) }
                            Button {
                                session.sheet = .scoutReport(report.id)
                            } label: {
                                HStack(spacing: Tokens.Space.m) {
                                    Image(systemName: "doc.text.fill").foregroundStyle(Tokens.accent).frame(width: 26)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(verbatim: career.scopeName(report.scope))
                                            .font(Tokens.body(.subheadline, weight: .semibold))
                                            .foregroundStyle(Tokens.text)
                                        Text(verbatim: "\(lang.seasonDate(year: report.seasonYear, day: min(report.day, SeasonState.length - 1))) · \(scouting.scouts.first { $0.id == report.scoutID }?.fullName ?? "")")
                                            .font(Tokens.body(.caption2))
                                            .foregroundStyle(Tokens.textSecondary)
                                    }
                                    Spacer(minLength: 0)
                                    Text(lang.t("mgr.scouting.players", report.playerIDs.count))
                                        .font(Tokens.body(.caption, weight: .semibold))
                                        .foregroundStyle(Tokens.textSecondary)
                                    Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Tokens.textFaint)
                                }
                                .frame(minHeight: 48)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("mgr.scouting.report.\(report.id)")
                        }
                    }
                }
            }
        }
        .confirmationDialog(lang.t("mgr.scouting.dismiss.confirm", dismissing?.fullName ?? ""),
                            isPresented: Binding(get: { dismissing != nil }, set: { if !$0 { dismissing = nil } }), titleVisibility: .visible,
                            presenting: dismissing) { scout in
            Button(lang.t("mgr.scouting.dismiss"), role: .destructive) { session.change { $0.dismissScout(scout.id) } }
            Button(lang.t("common.cancel"), role: .cancel) {}
        }
    }

    private func scoutCard(_ scout: Scout) -> some View {
        Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                HStack(spacing: Tokens.Space.s) {
                    Image(systemName: "binoculars.fill").foregroundStyle(Tokens.accent)
                    Text(verbatim: scout.fullName)
                        .font(Tokens.title(.headline))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    HStack(spacing: 1) {
                        ForEach(1...3, id: \.self) { step in
                            Image(systemName: step <= scout.ability ? "star.fill" : "star")
                        }
                    }
                    .font(.caption2)
                    .foregroundStyle(Tokens.amber)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(lang.t("mgr.scouting.ability", scout.ability))
                }
                if let assignment = scout.assignment {
                    Text(lang.t("mgr.scouting.assigned", career.scopeName(assignment.scope),
                                assignment.line.map { lang.t("mgr.line.\($0.rawValue)") } ?? lang.t("mgr.scouting.anyLine")))
                        .font(Tokens.body(.subheadline, weight: .semibold))
                        .foregroundStyle(Tokens.text)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(lang.t(assignment.repeats ? "mgr.scouting.daysLeft.repeats" : "mgr.scouting.daysLeft", assignment.daysLeft))
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                } else {
                    Text(lang.t("mgr.scouting.idle"))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                }
                HStack(spacing: Tokens.Space.s) {
                    Button(lang.t("mgr.scouting.assign")) { session.sheet = .assignScout(scout.id) }
                        .buttonStyle(PrimaryButtonStyle(compact: true))
                        .accessibilityIdentifier("mgr.scouting.assign.\(scout.id)")
                    if scout.assignment != nil {
                        Button(lang.t("mgr.scouting.recall")) { session.change { $0.recallScout(scout.id) } }
                            .buttonStyle(SecondaryButtonStyle(compact: true))
                    }
                    Spacer(minLength: 0)
                    IconButton(icon: "person.fill.xmark", label: lang.t("mgr.scouting.dismiss")) { dismissing = scout }
                }
            }
        }
    }
}

/// Where to send a scout and what to look for.
struct ManagerScoutAssignmentSheet: View {
    let scoutID: Int
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    @State private var kind = ScoutingScope.Kind.league
    @State private var index = 0
    @State private var line: PitchLine?
    @State private var repeats = true

    private var career: ManagerCareer { session.career }

    var body: some View {
        let scout = career.scouting.scouts.first { $0.id == scoutID }
        SheetScaffold(title: lang.t("mgr.scouting.assign.title", scout?.fullName ?? "")) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                ChoiceBar(options: [(ScoutingScope.Kind.league, lang.t("mgr.scouting.kind.league")), (ScoutingScope.Kind.nation, lang.t("mgr.scouting.kind.nation"))],
                          selection: $kind, identifier: "mgr.scouting.kind")
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: Tokens.Space.s)], spacing: Tokens.Space.s) {
                    if kind == .league {
                        ForEach(career.world.leagues) { league in
                            place(league.name, id: league.id, flag: career.world.nation(league.nationID))
                        }
                    } else {
                        ForEach(career.world.nations) { nation in
                            place(nation.name, id: nation.id, flag: nation)
                        }
                    }
                }
                Card(padding: Tokens.Space.m) {
                    VStack(spacing: 0) {
                        SettingRow(title: lang.t("mgr.scouting.line")) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                ChoiceBar(options: [(PitchLine?.none, lang.t("mgr.scouting.anyLine"))] + PitchLine.allCases.map { (Optional($0), lang.t("mgr.line.\($0.rawValue)")) },
                                          selection: $line)
                            }
                            .frame(maxWidth: 460)
                        }
                        Divider().overlay(Tokens.stroke)
                        SettingRow(title: lang.t("mgr.scouting.repeat"), detail: lang.t("mgr.scouting.repeat.detail")) {
                            Toggle("", isOn: $repeats).labelsHidden().tint(Tokens.orange).accessibilityLabel(lang.t("mgr.scouting.repeat"))
                        }
                    }
                }
                HStack(spacing: Tokens.Space.m) {
                    Button(lang.t("mgr.scouting.send")) {
                        model.audio.play(.uiConfirm)
                        let scope = ScoutingScope(kind: kind, index: index)
                        session.change { _ = $0.assignScout(scoutID, to: scope, line: line, repeats: repeats) }
                        session.sheet = nil
                    }
                    .buttonStyle(PrimaryButtonStyle(compact: true))
                    .disabled(scout == nil)
                    .accessibilityIdentifier("mgr.scouting.send")
                    if let scout {
                        Text(lang.t("mgr.scouting.duration", ManagerCareer.assignmentDays(ability: scout.ability)))
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.textSecondary)
                    }
                }
            }
        }
        .onAppear {
            if let current = scout?.assignment {
                kind = current.scope.kind
                index = current.scope.index
                line = current.line
                repeats = current.repeats
            } else {
                index = career.club.league
            }
        }
        .onChange(of: kind) { _, new in
            index = new == .league ? career.club.league : (career.world.nations.first?.id ?? 0)
        }
    }

    private func place(_ name: String, id: Int, flag: Nation?) -> some View {
        let selected = id == index
        return Button {
            model.audio.play(.uiToggle)
            index = id
        } label: {
            HStack(spacing: Tokens.Space.s) {
                if let flag {
                    FlagView(colours: flag.flagColours, layout: flag.flagLayout).frame(width: 30, height: 20).clipShape(RoundedRectangle(cornerRadius: 3))
                }
                Text(verbatim: name)
                    .font(Tokens.body(.subheadline, weight: .semibold))
                    .foregroundStyle(Tokens.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 0)
                if selected { Image(systemName: "checkmark.circle.fill").foregroundStyle(Tokens.accent) }
            }
            .padding(.horizontal, Tokens.Space.m)
            .frame(minHeight: 48)
            .background(selected ? Tokens.amber.opacity(0.2) : Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(selected ? Tokens.amber : Tokens.stroke))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("mgr.scouting.place.\(id)")
    }
}

/// A scout's report: the players he watched and how much is now known about each.
struct ManagerScoutReportSheet: View {
    let reportID: Int
    @Environment(ManagerSession.self) private var session
    @Environment(LanguageManager.self) private var lang

    private var career: ManagerCareer { session.career }

    var body: some View {
        let report = career.scouting.reports.first { $0.id == reportID }
        SheetScaffold(title: lang.t("mgr.scouting.report.title", report.map { career.scopeName($0.scope) } ?? "")) {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                if let report {
                    Text(lang.t("mgr.scouting.report.intro"))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Card(padding: Tokens.Space.m) {
                        VStack(spacing: 0) {
                            ForEach(Array(report.playerIDs.enumerated()), id: \.element) { index, id in
                                if index > 0 { Divider().overlay(Tokens.stroke) }
                                if let p = career.world.player(id) {
                                    Button {
                                        session.sheet = .target(id)
                                    } label: {
                                        HStack(spacing: Tokens.Space.s) {
                                            PositionBadge(position: p.position)
                                            VStack(alignment: .leading, spacing: 1) {
                                                Text(verbatim: p.fullName)
                                                    .font(Tokens.body(.subheadline, weight: .semibold))
                                                    .foregroundStyle(Tokens.text)
                                                    .lineLimit(1)
                                                Text(verbatim: "\(lang.t("mgr.player.age", p.age)) · \(career.world.club(p.clubID)?.name ?? lang.t("mgr.transfers.freeAgent"))")
                                                    .font(Tokens.body(.caption2))
                                                    .foregroundStyle(Tokens.textSecondary)
                                                    .lineLimit(1)
                                            }
                                            Spacer(minLength: Tokens.Space.s)
                                            KnowledgeDots(level: career.knowledgeLevel(of: id))
                                            figure(lang.t("mgr.overall"), lang.range(career.knownOverall(for: id)))
                                            figure(lang.t("mgr.potential"), lang.range(career.knownPotential(for: id)))
                                            Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Tokens.textFaint)
                                        }
                                        .frame(minHeight: 48)
                                        .contentShape(Rectangle())
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityIdentifier("mgr.scouting.player.\(id)")
                                } else {
                                    Text(lang.t("mgr.scouting.retired"))
                                        .font(Tokens.body(.caption))
                                        .foregroundStyle(Tokens.textFaint)
                                        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                                }
                            }
                        }
                    }
                } else {
                    EmptyStateCard(icon: "doc.text.magnifyingglass", text: lang.t("mgr.inbox.action.gone"))
                }
            }
        }
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(verbatim: value).font(Tokens.number(.caption, weight: .bold)).foregroundStyle(Tokens.text)
            Text(label).font(Tokens.body(.caption2)).foregroundStyle(Tokens.textSecondary)
        }
        .frame(width: 62, alignment: .trailing)
        .accessibilityElement(children: .combine)
    }
}

/// The youth list: who is coming through, how good they may become, and who gets a first-team contract.
struct ManagerAcademyView: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @State private var error: TransferError?
    @State private var releasing: Player?

    private var career: ManagerCareer { session.career }

    var body: some View {
        let youths = career.academy.sorted { ($0.potential, -$0.id) > ($1.potential, -$1.id) }
        ManagerPage {
            Text(lang.t("mgr.academy.intro", ManagerCareer.academyLeavingAge))
                .font(Tokens.body(.subheadline))
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let error { VerdictLine(text: lang.t(error.key), tone: .bad).accessibilityIdentifier("mgr.academy.error") }
            if youths.isEmpty {
                EmptyStateCard(icon: "graduationcap", text: lang.t("mgr.academy.empty"))
            } else {
                Card(padding: Tokens.Space.m) {
                    VStack(spacing: 0) {
                        ForEach(Array(youths.enumerated()), id: \.element.id) { index, p in
                            if index > 0 { Divider().overlay(Tokens.stroke) }
                            row(p)
                        }
                    }
                }
            }
        }
        .confirmationDialog(lang.t("mgr.academy.release.confirm", releasing?.fullName ?? ""),
                            isPresented: Binding(get: { releasing != nil }, set: { if !$0 { releasing = nil } }), titleVisibility: .visible,
                            presenting: releasing) { p in
            Button(lang.t("mgr.player.release"), role: .destructive) { session.change { $0.releaseYouth(p.id) } }
            Button(lang.t("common.cancel"), role: .cancel) {}
        }
    }

    private func figure(_ label: String, _ value: String) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(verbatim: value).font(Tokens.number(.caption, weight: .bold)).foregroundStyle(Tokens.text)
            Text(label).font(Tokens.body(.caption2)).foregroundStyle(Tokens.textSecondary)
        }
        .frame(width: 62, alignment: .trailing)
        .accessibilityElement(children: .combine)
    }

    private func row(_ p: Player) -> some View {
        HStack(spacing: Tokens.Space.s) {
            Button {
                session.sheet = .youth(p.id)
            } label: {
                HStack(spacing: Tokens.Space.s) {
                    PositionBadge(position: p.position)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: p.fullName)
                            .font(Tokens.body(.subheadline, weight: .semibold))
                            .foregroundStyle(Tokens.text)
                            .lineLimit(1)
                        Text(lang.t("mgr.player.age", p.age))
                            .font(Tokens.body(.caption2))
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    Spacer(minLength: Tokens.Space.s)
                    figure(lang.t("mgr.overall"), lang.range(career.knownOverall(for: p.id)))
                    figure(lang.t("mgr.potential"), lang.range(career.knownPotential(for: p.id)))
                }
                .frame(minHeight: 50)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("mgr.academy.player.\(p.id)")
            Button(lang.t("mgr.academy.promote")) { promote(p) }
                .buttonStyle(PrimaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.academy.promote.\(p.id)")
            IconButton(icon: "person.fill.xmark", label: lang.t("mgr.player.release")) { releasing = p }
        }
    }

    private func promote(_ p: Player) {
        model.audio.play(.uiConfirm)
        switch session.change({ $0.promoteYouth(p.id) }) {
        case .success: error = nil
        case .failure(let refusal): error = refusal
        }
    }
}

/// One of the academy's players in detail.
struct ManagerYouthSheet: View {
    let playerID: Int
    @Environment(ManagerSession.self) private var session
    @Environment(LanguageManager.self) private var lang
    @State private var error: TransferError?

    private var career: ManagerCareer { session.career }

    var body: some View {
        let youth = career.youth(playerID)
        SheetScaffold(title: youth?.fullName ?? lang.t("mgr.tab.academy")) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                if let error { VerdictLine(text: lang.t(error.key), tone: .bad) }
                if let p = youth {
                    PlayerHeaderCard(player: p, nation: career.world.nation(p.nation), overall: career.knownOverall(for: p.id),
                                     potential: career.knownPotential(for: p.id))
                    Text(lang.t("mgr.academy.bands"))
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Button(lang.t("mgr.academy.promote")) {
                        switch session.change({ $0.promoteYouth(p.id) }) {
                        case .success(let id): session.sheet = .player(id)
                        case .failure(let refusal): error = refusal
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(compact: true))
                    .accessibilityIdentifier("mgr.youth.promote")
                    PlayerAttributesCard(position: p.position, known: career.knownAttributes(for: p.id))
                } else {
                    EmptyStateCard(icon: "graduationcap", text: lang.t("mgr.academy.gone"))
                }
            }
        }
    }
}
