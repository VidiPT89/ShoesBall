import SwiftUI

extension ManagerCareer {
    /// The band a player's market value is believed to lie in, from what is known of his qualities.
    /// Nil while nothing is known: the true value would give his rating away.
    func knownValue(for playerID: Int) -> ClosedRange<Int>? {
        guard let p = world.player(playerID), let band = knownAttributes(for: playerID) else { return nil }
        let ceiling = knownPotential(for: playerID)
        var low = p, high = p
        low.attributes = band.low
        high.attributes = band.high
        low.potential = ceiling?.lowerBound ?? low.overall
        high.potential = ceiling?.upperBound ?? min(99, high.overall + (p.age <= 23 ? 10 : 0))
        let a = world.marketValue(of: low), b = world.marketValue(of: high)
        return min(a, b)...max(a, b)
    }
}

extension LanguageManager {
    func moneyRange(_ band: ClosedRange<Int>?) -> String {
        guard let band else { return "?" }
        let low = money(band.lowerBound), high = money(band.upperBound)
        return low == high ? low : "\(low) - \(high)"
    }
}

/// The squad as a table that can be sorted by any column. A row opens the player's file.
struct ManagerSquadView: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private var career: ManagerCareer { session.career }

    private struct Column {
        let sort: SquadSort?
        let key: String
        let width: CGFloat?
    }

    private let columns: [Column] = [
        Column(sort: .position, key: "mgr.squad.col.position", width: 44),
        Column(sort: .name, key: "mgr.squad.col.name", width: nil),
        Column(sort: .age, key: "mgr.squad.col.age", width: 40),
        Column(sort: .overall, key: "mgr.squad.col.overall", width: 44),
        Column(sort: .potential, key: "mgr.squad.col.potential", width: 52),
        Column(sort: .morale, key: "mgr.squad.col.morale", width: 62),
        Column(sort: .form, key: "mgr.squad.col.form", width: 62),
        Column(sort: .fitness, key: "mgr.squad.col.fitness", width: 62),
        Column(sort: nil, key: "mgr.squad.col.status", width: 76),
        Column(sort: .role, key: "mgr.squad.col.role", width: 86),
        Column(sort: .contract, key: "mgr.squad.col.contract", width: 58),
        Column(sort: .wage, key: "mgr.squad.col.wage", width: 88),
    ]

    private var sorted: [Player] {
        let order = Dictionary(uniqueKeysWithValues: Position.allCases.enumerated().map { ($0.element, $0.offset) })
        func rank(_ role: SquadRole) -> Int { role == .starter ? 0 : (role == .rotation ? 1 : 2) }
        func key(_ p: Player) -> (Double, String) {
            switch session.squadSort {
            case .position: return (Double(order[p.position] ?? 0) * 100 - Double(p.overall), p.lastName)
            case .name: return (0, p.lastName + p.firstName)
            case .age: return (Double(p.age), p.lastName)
            case .overall: return (Double(p.overall), p.lastName)
            case .potential: return (Double(p.potential), p.lastName)
            case .morale: return (Double(p.morale), p.lastName)
            case .form: return (Double(p.form), p.lastName)
            case .fitness: return (Double(p.fitness), p.lastName)
            case .role: return (Double(rank(p.role)), p.lastName)
            case .contract: return (Double(p.contractEndYear), p.lastName)
            case .wage: return (Double(p.weeklyWage), p.lastName)
            }
        }
        let list = career.squad.sorted { key($0) < key($1) }
        return session.squadAscending ? list : list.reversed()
    }

    var body: some View {
        let players = sorted
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            HStack(spacing: Tokens.Space.l) {
                Text(lang.t("mgr.squad.size", players.count, ManagerCareer.squadMaximum))
                Text(lang.t("mgr.squad.wages", lang.weeklyWage(career.wageBill), lang.weeklyWage(career.wageBudget)))
                Spacer(minLength: 0)
            }
            .font(Tokens.body(.caption, weight: .semibold))
            .foregroundStyle(Tokens.textSecondary)
            .padding(.horizontal, Tokens.Space.xl)
            GeometryReader { geo in
                ScrollView(.horizontal, showsIndicators: false) {
                    VStack(spacing: 0) {
                        header
                        ScrollView {
                            LazyVStack(spacing: 0) {
                                ForEach(players) { player in
                                    row(player)
                                    Divider().overlay(Tokens.stroke)
                                }
                            }
                            .padding(.bottom, Tokens.Space.l)
                        }
                    }
                    .padding(.horizontal, Tokens.Space.xl)
                    .frame(width: max(geo.size.width, 940))
                }
            }
        }
        .padding(.top, Tokens.Space.s)
    }

    private var header: some View {
        HStack(spacing: Tokens.Space.s) {
            ForEach(columns, id: \.key) { column in
                let active = column.sort != nil && column.sort == session.squadSort
                Button {
                    guard let sort = column.sort else { return }
                    model.audio.play(.uiToggle)
                    if active {
                        session.squadAscending.toggle()
                    } else {
                        session.squadSort = sort
                        // Names, positions and contracts read best from the top; figures from the highest.
                        session.squadAscending = [.position, .name, .age, .role, .contract].contains(sort)
                    }
                } label: {
                    HStack(spacing: 2) {
                        Text(lang.t(column.key)).lineLimit(1).minimumScaleFactor(0.7)
                        if active {
                            Image(systemName: session.squadAscending ? "chevron.up" : "chevron.down").font(.system(size: 8, weight: .bold))
                        }
                    }
                    .font(Tokens.body(.caption2, weight: .bold))
                    .foregroundStyle(active ? Tokens.accent : Tokens.textSecondary)
                    .frame(width: column.width, alignment: .leading)
                    .frame(maxWidth: column.width == nil ? .infinity : nil, minHeight: 44, alignment: .leading)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(column.sort == nil)
                .accessibilityAddTraits(active ? .isSelected : [])
                .accessibilityIdentifier("mgr.squad.sort.\(column.sort?.rawValue ?? "status")")
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(Tokens.stroke).frame(height: 1) }
    }

    private func meter(_ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "\(value)").font(Tokens.number(.caption))
            MeterBar(value: Double(value) / 100, tint: CareerStyle.tone(value), height: 4)
        }
        .frame(width: 62, alignment: .leading)
    }

    private func row(_ p: Player) -> some View {
        let note = career.note(for: p.id)
        return Button {
            model.audio.play(.uiTap)
            session.sheet = .player(p.id)
        } label: {
            HStack(spacing: Tokens.Space.s) {
                PositionBadge(position: p.position).frame(width: 44, alignment: .leading)
                HStack(spacing: Tokens.Space.xs) {
                    Text(verbatim: p.number > 0 ? "\(p.number)" : "")
                        .font(Tokens.number(.caption2, weight: .regular))
                        .foregroundStyle(Tokens.textFaint)
                        .frame(width: 20, alignment: .trailing)
                    Text(verbatim: p.fullName)
                        .font(Tokens.body(.subheadline, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: "\(p.age)").font(Tokens.number(.caption)).frame(width: 40, alignment: .leading)
                Text(verbatim: "\(p.overall)").font(Tokens.number(.subheadline, weight: .bold)).frame(width: 44, alignment: .leading)
                Text(verbatim: lang.range(career.knownPotential(for: p.id))).font(Tokens.number(.caption)).frame(width: 52, alignment: .leading)
                meter(p.morale)
                meter(p.form)
                meter(p.fitness)
                status(p, note: note).frame(width: 76, alignment: .leading)
                Text(lang.t("mgr.role." + p.role.rawValue)).font(Tokens.body(.caption)).lineLimit(1).minimumScaleFactor(0.7).frame(width: 86, alignment: .leading)
                Text(verbatim: "\(p.contractEndYear)").font(Tokens.number(.caption)).frame(width: 58, alignment: .leading)
                Text(verbatim: lang.money(p.weeklyWage)).font(Tokens.number(.caption)).frame(width: 88, alignment: .leading)
            }
            .foregroundStyle(Tokens.text)
            .frame(minHeight: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("mgr.squad.player.\(p.id)")
    }

    private func status(_ p: Player, note: PlayerNote) -> some View {
        HStack(spacing: 4) {
            if p.injuryDays > 0 {
                Label { Text(verbatim: "\(p.injuryDays)") } icon: { Image(systemName: "cross.case.fill") }
                    .foregroundStyle(Tokens.danger)
                    .accessibilityLabel(lang.t("mgr.squad.injured", p.injuryDays))
            }
            if p.suspendedMatches > 0 {
                Label { Text(verbatim: "\(p.suspendedMatches)") } icon: { Image(systemName: "rectangle.portrait.fill") }
                    .foregroundStyle(Tokens.danger)
                    .accessibilityLabel(lang.t("mgr.squad.suspended", p.suspendedMatches))
            }
            if p.transferListed {
                Image(systemName: "tag.fill").foregroundStyle(Tokens.info).accessibilityLabel(lang.t("mgr.squad.listed"))
            }
            if p.loanedFromClubID >= 0 {
                Image(systemName: "arrow.triangle.swap").foregroundStyle(Tokens.info).accessibilityLabel(lang.t("mgr.squad.onLoan"))
            }
            if note.wantsToLeave {
                Image(systemName: "figure.walk").foregroundStyle(Tokens.amber).accessibilityLabel(lang.t("mgr.squad.wantsOut"))
            }
        }
        .font(Tokens.number(.caption2, weight: .bold))
        .labelStyle(.titleAndIcon)
    }
}

/// One of the user's players: everything known about him and everything the manager can do with him.
struct ManagerPlayerSheet: View {
    let playerID: Int
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private struct Feedback {
        var text: String
        var tone: VerdictLine.Tone
    }

    @State private var feedback: Feedback?
    @State private var confirmingRelease = false

    private var career: ManagerCareer { session.career }

    var body: some View {
        let player = career.world.player(playerID).flatMap { $0.clubID == career.clubID ? $0 : nil }
        SheetScaffold(title: player?.fullName ?? lang.t("mgr.player.gone.title")) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                if let feedback { VerdictLine(text: feedback.text, tone: feedback.tone).accessibilityIdentifier("mgr.player.feedback") }
                if let p = player {
                    PlayerHeaderCard(player: p, nation: career.world.nation(p.nation), overall: p.overall...p.overall,
                                     potential: career.knownPotential(for: p.id))
                    condition(p)
                    Card(padding: Tokens.Space.m) { PlayerTallyRow(tally: p.season) }
                    contract(p)
                    role(p)
                    talks(p)
                    actions(p)
                    SectionHeader(text: lang.t("mgr.player.attributes"))
                    PlayerAttributesCard(position: p.position, known: career.knownAttributes(for: p.id))
                } else if feedback == nil {
                    EmptyStateCard(icon: "person.fill.xmark", text: lang.t("mgr.player.gone"))
                }
            }
        }
        .confirmationDialog(lang.t("mgr.player.release.confirm", player?.fullName ?? "", lang.money(career.releaseCost(playerID: playerID))),
                            isPresented: $confirmingRelease, titleVisibility: .visible) {
            Button(lang.t("mgr.player.release"), role: .destructive) { release() }
            Button(lang.t("common.cancel"), role: .cancel) {}
        }
    }

    private func condition(_ p: Player) -> some View {
        let note = career.note(for: p.id)
        return Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                HStack(spacing: Tokens.Space.l) {
                    gauge(lang.t("mgr.squad.col.morale"), p.morale)
                    gauge(lang.t("mgr.squad.col.form"), p.form)
                    gauge(lang.t("mgr.squad.col.fitness"), p.fitness)
                }
                if p.injuryDays > 0 {
                    Label(lang.t("mgr.squad.injured", p.injuryDays), systemImage: "cross.case.fill").foregroundStyle(Tokens.danger)
                }
                if p.suspendedMatches > 0 {
                    Label(lang.t("mgr.squad.suspended", p.suspendedMatches), systemImage: "rectangle.portrait.fill").foregroundStyle(Tokens.danger)
                }
                if note.wantsToLeave {
                    Label(lang.t("mgr.squad.wantsOut"), systemImage: "figure.walk").foregroundStyle(Tokens.text)
                }
                if note.promiseDeadline >= 0 {
                    Label(lang.t("mgr.player.promise", max(0, note.promiseDeadline - career.today)), systemImage: "hand.raised.fill").foregroundStyle(Tokens.text)
                }
                if p.loanedFromClubID >= 0, let owner = career.world.club(p.loanedFromClubID) {
                    Label(lang.t("mgr.player.loanedFrom", owner.name), systemImage: "arrow.triangle.swap").foregroundStyle(Tokens.text)
                }
            }
            .font(Tokens.body(.caption, weight: .semibold))
        }
    }

    private func gauge(_ label: String, _ value: Int) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label).font(Tokens.body(.caption, weight: .semibold)).foregroundStyle(Tokens.textSecondary)
                Spacer(minLength: 0)
                Text(verbatim: "\(value)").font(Tokens.number(.subheadline, weight: .bold)).foregroundStyle(Tokens.text)
            }
            MeterBar(value: Double(value) / 100, tint: CareerStyle.tone(value))
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func contract(_ p: Player) -> some View {
        Card(padding: Tokens.Space.m) {
            HStack(spacing: Tokens.Space.m) {
                FigureView(label: lang.t("mgr.player.wage"), value: lang.weeklyWage(p.weeklyWage))
                FigureView(label: lang.t("mgr.player.contractEnd"), value: "\(p.contractEndYear)")
                FigureView(label: lang.t("mgr.player.value"), value: lang.money(career.world.marketValue(of: p)))
                FigureView(label: lang.t("mgr.player.clause"), value: p.releaseClause > 0 ? lang.money(p.releaseClause) : "-")
            }
        }
    }

    private func role(_ p: Player) -> some View {
        Card(padding: Tokens.Space.m) {
            SettingRow(title: lang.t("mgr.player.role"), detail: lang.t("mgr.player.role.detail")) {
                ChoiceBar(options: SquadRole.allCases.map { ($0, lang.t("mgr.role." + $0.rawValue)) },
                          selection: Binding(get: { p.role }, set: { role in session.change { $0.setRole(role, for: p.id) } }),
                          identifier: "mgr.player.role")
            }
        }
    }

    private func talks(_ p: Player) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            SectionHeader(text: lang.t("mgr.player.talks"))
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: Tokens.Space.s)], alignment: .leading, spacing: Tokens.Space.s) {
                ForEach(TalkTopic.allCases, id: \.self) { topic in
                    let wait = career.talkCooldown(with: p.id, topic: topic)
                    Button {
                        model.audio.play(.uiConfirm)
                        if let outcome = session.change({ $0.talk(to: p.id, topic: topic) }) {
                            let text = lang.career(outcome.text) + " " + lang.t("mgr.player.talk.morale", outcome.moraleChange >= 0 ? "+\(outcome.moraleChange)" : "\(outcome.moraleChange)")
                            feedback = Feedback(text: text, tone: outcome.wentWell ? .good : .bad)
                        }
                    } label: {
                        VStack(spacing: 1) {
                            Text(lang.t("mgr.talk." + topic.rawValue))
                            if wait > 0 {
                                Text(lang.t("mgr.talk.cooldown", wait)).font(Tokens.body(.caption2)).foregroundStyle(Tokens.textSecondary)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .disabled(wait > 0)
                    .accessibilityIdentifier("mgr.talk.\(topic.rawValue)")
                }
            }
        }
    }

    private func actions(_ p: Player) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            SectionHeader(text: lang.t("mgr.player.decisions"))
            Card(padding: Tokens.Space.m) {
                SettingRow(title: lang.t("mgr.player.list"), detail: lang.t("mgr.player.list.detail")) {
                    Toggle("", isOn: Binding(get: { p.transferListed }, set: { listed in session.change { $0.setTransferListed(listed, playerID: p.id) } }))
                        .labelsHidden()
                        .tint(Tokens.orange)
                        .disabled(p.loanedFromClubID >= 0)
                        .accessibilityLabel(lang.t("mgr.player.list"))
                        .accessibilityIdentifier("mgr.player.list")
                }
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 200), spacing: Tokens.Space.s)], alignment: .leading, spacing: Tokens.Space.s) {
                Button {
                    if let error = session.negotiate(playerID: p.id) { feedback = Feedback(text: lang.t(error.key), tone: .bad) }
                } label: {
                    Label(lang.t("mgr.player.renew"), systemImage: "signature").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.player.renew")
                Button {
                    loanOut(p)
                } label: {
                    Label(lang.t("mgr.player.loanOut"), systemImage: "arrow.up.forward.app").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.player.loanOut")
                Button {
                    confirmingRelease = true
                } label: {
                    Label(lang.t("mgr.player.release"), systemImage: "person.fill.xmark").frame(maxWidth: .infinity)
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.player.release")
            }
        }
    }

    private func loanOut(_ p: Player) {
        switch session.change({ $0.loanOut(playerID: p.id) }) {
        case .success(let clubID):
            feedback = Feedback(text: lang.t("mgr.player.loaned", p.fullName, career.world.club(clubID)?.name ?? ""), tone: .good)
        case .failure(let error):
            feedback = Feedback(text: lang.t(error.key), tone: .bad)
        }
    }

    private func release() {
        let name = career.world.player(playerID)?.fullName ?? ""
        switch session.change({ $0.releasePlayer(playerID) }) {
        case .success(let cost):
            feedback = Feedback(text: lang.t("mgr.player.released", name, lang.money(cost)), tone: .neutral)
        case .failure(let error):
            feedback = Feedback(text: lang.t(error.key), tone: .bad)
        }
    }
}

/// A footballer of another club, or one without a club, as far as the scouts know him.
struct ManagerTargetSheet: View {
    let playerID: Int
    @Environment(ManagerSession.self) private var session
    @Environment(LanguageManager.self) private var lang
    @State private var error: TransferError?

    private var career: ManagerCareer { session.career }

    var body: some View {
        if let p = career.world.player(playerID), p.clubID == career.clubID {
            ManagerPlayerSheet(playerID: playerID)
        } else {
            let player = career.world.player(playerID)
            SheetScaffold(title: player?.fullName ?? lang.t("mgr.player.gone.title")) {
                VStack(alignment: .leading, spacing: Tokens.Space.l) {
                    if let error { VerdictLine(text: lang.t(error.key), tone: .bad).accessibilityIdentifier("mgr.target.error") }
                    if let p = player {
                        let level = career.knowledgeLevel(of: p.id)
                        PlayerHeaderCard(player: p, nation: career.world.nation(p.nation), club: career.world.club(p.clubID),
                                         overall: career.knownOverall(for: p.id), potential: career.knownPotential(for: p.id))
                        Card(padding: Tokens.Space.m) {
                            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                                Label(lang.t("mgr.scout.level.\(level)"), systemImage: "binoculars.fill")
                                    .font(Tokens.body(.caption, weight: .bold))
                                    .foregroundStyle(Tokens.accent)
                                HStack(spacing: Tokens.Space.m) {
                                    FigureView(label: lang.t("mgr.player.valueEstimate"), value: lang.moneyRange(career.knownValue(for: p.id)))
                                    FigureView(label: lang.t("mgr.player.wage"), value: p.clubID >= 0 ? lang.weeklyWage(p.weeklyWage) : "-")
                                    FigureView(label: lang.t("mgr.player.contractEnd"), value: p.clubID >= 0 ? "\(p.contractEndYear)" : "-")
                                    FigureView(label: lang.t("mgr.player.clause"), value: p.releaseClause > 0 ? lang.money(p.releaseClause) : "-")
                                }
                                if p.transferListed {
                                    Label(lang.t("mgr.squad.listed"), systemImage: "tag.fill")
                                        .font(Tokens.body(.caption, weight: .semibold))
                                        .foregroundStyle(Tokens.text)
                                }
                            }
                        }
                        Card(padding: Tokens.Space.m) { PlayerTallyRow(tally: p.season) }
                        HStack(spacing: Tokens.Space.s) {
                            if p.clubID >= 0 {
                                Button(lang.t("mgr.target.buy")) { error = session.negotiate(playerID: p.id) }
                                    .buttonStyle(PrimaryButtonStyle(compact: true))
                                    .accessibilityIdentifier("mgr.target.buy")
                                Button(lang.t("mgr.target.loan")) { error = session.negotiate(playerID: p.id, loan: true) }
                                    .buttonStyle(SecondaryButtonStyle(compact: true))
                                    .accessibilityIdentifier("mgr.target.loan")
                            } else {
                                Button(lang.t("mgr.target.sign")) { error = session.negotiate(playerID: p.id) }
                                    .buttonStyle(PrimaryButtonStyle(compact: true))
                                    .accessibilityIdentifier("mgr.target.sign")
                            }
                            Spacer(minLength: 0)
                            if !career.isTransferWindowOpen && p.clubID >= 0 {
                                Label(lang.t("mgr.transfers.window.closed"), systemImage: "lock.fill")
                                    .font(Tokens.body(.caption, weight: .semibold))
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                        }
                        SectionHeader(text: lang.t("mgr.player.attributes"))
                        PlayerAttributesCard(position: p.position, known: career.knownAttributes(for: p.id))
                    } else {
                        EmptyStateCard(icon: "person.fill.xmark", text: lang.t("mgr.player.gone"))
                    }
                }
            }
        }
    }
}
