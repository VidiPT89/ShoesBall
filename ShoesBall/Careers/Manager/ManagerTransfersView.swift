import SwiftUI

/// A filter that is either on or off.
private struct FilterChip: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            Label(label, systemImage: isOn ? "checkmark.circle.fill" : "circle")
                .font(Tokens.body(.subheadline, weight: .semibold))
                .foregroundStyle(isOn ? Tokens.onAccent : Tokens.text)
                .padding(.horizontal, Tokens.Space.m)
                .frame(minHeight: 44)
                .background {
                    if isOn { Capsule().fill(Tokens.brandGradient) } else { Capsule().fill(Tokens.surfaceStrong) }
                }
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The market: who can be signed, who wants the user's players, the talks under way and what the world has been doing.
struct ManagerTransfersView: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private var career: ManagerCareer { session.career }
    private static let resultLimit = 60

    var body: some View {
        @Bindable var session = session
        ManagerPage {
            statusCard
            ScrollView(.horizontal, showsIndicators: false) {
                ChoiceBar(options: TransferTab.allCases.map { ($0, tabLabel($0)) }, selection: $session.transferTab, identifier: "mgr.transfers.tab")
            }
            switch session.transferTab {
            case .search: search
            case .offers: offers
            case .talks: talks
            case .history: history
            }
        }
    }

    private func tabLabel(_ tab: TransferTab) -> String {
        let count: Int
        switch tab {
        case .offers: count = career.market.offers.count
        case .talks: count = career.openNegotiations.count
        case .search, .history: count = 0
        }
        let name = lang.t("mgr.transfers.tab." + tab.rawValue)
        return count > 0 ? "\(name) (\(count))" : name
    }

    private var windowDetail: String {
        let day = career.season.day
        for window in [TransferWindow.summer, TransferWindow.winter] {
            if window.contains(day) { return lang.t("mgr.transfers.closesIn", window.upperBound - day + 1) }
            if day < window.lowerBound { return lang.t("mgr.transfers.opensIn", window.lowerBound - day) }
        }
        return lang.t("mgr.transfers.opensNextSeason")
    }

    private var statusCard: some View {
        Card(padding: Tokens.Space.m) {
            HStack(spacing: Tokens.Space.l) {
                VStack(alignment: .leading, spacing: 2) {
                    Label(lang.t(career.isTransferWindowOpen ? "mgr.transfers.window.open" : "mgr.transfers.window.closed"),
                          systemImage: career.isTransferWindowOpen ? "lock.open.fill" : "lock.fill")
                        .font(Tokens.body(.subheadline, weight: .bold))
                        .foregroundStyle(career.isTransferWindowOpen ? Tokens.accent : Tokens.text)
                    Text(windowDetail)
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .accessibilityElement(children: .combine)
                FigureView(label: lang.t("mgr.transfers.budget"), value: lang.money(career.transferBudget))
                FigureView(label: lang.t("mgr.transfers.wageRoom"), value: lang.weeklyWage(career.remainingWageBudget),
                           tint: career.remainingWageBudget < 0 ? Tokens.danger : Tokens.text)
                FigureView(label: lang.t("mgr.transfers.squad"), value: "\(career.squad.count) / \(ManagerCareer.squadMaximum)")
            }
        }
        .accessibilityIdentifier("mgr.transfers.status")
    }

    // MARK: Search

    private struct Candidate: Identifiable {
        let player: Player
        let level: Int
        let overall: ClosedRange<Int>?
        var id: Int { player.id }
    }

    private func candidates() -> (shown: [Candidate], total: Int) {
        let filter = session.marketFilter
        let needle = filter.text.trimmingCharacters(in: .whitespaces).lowercased()
        var found: [Candidate] = []
        for p in career.world.players where p.clubID != career.clubID {
            if filter.freeAgents && p.clubID >= 0 { continue }
            if filter.listed && !p.transferListed { continue }
            if let position = filter.position, p.position != position { continue }
            if let age = filter.maxAge, p.age > age { continue }
            if let league = filter.league, career.world.club(p.clubID)?.league != league { continue }
            if !needle.isEmpty && !p.fullName.lowercased().contains(needle) { continue }
            // Only what the scouts believe can rule a player out; an unknown one stays in the list.
            if let limit = filter.maxValue, let value = career.knownValue(for: p.id), value.lowerBound > limit { continue }
            found.append(Candidate(player: p, level: career.knowledgeLevel(of: p.id), overall: career.knownOverall(for: p.id)))
        }
        found.sort {
            ($0.level > 0 ? 1 : 0, $0.overall?.upperBound ?? 0, -$0.player.age, -$0.player.id) > ($1.level > 0 ? 1 : 0, $1.overall?.upperBound ?? 0, -$1.player.age, -$1.player.id)
        }
        return (Array(found.prefix(ManagerTransfersView.resultLimit)), found.count)
    }

    @ViewBuilder
    private var search: some View {
        @Bindable var session = session
        let result = candidates()
        Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                HStack(spacing: Tokens.Space.s) {
                    Image(systemName: "magnifyingglass").foregroundStyle(Tokens.textSecondary)
                    TextField(lang.t("mgr.transfers.search"), text: $session.marketFilter.text)
                        .textFieldStyle(.plain)
                        .font(Tokens.body(.body))
                        .foregroundStyle(Tokens.text)
                        .autocorrectionDisabled()
                        .accessibilityIdentifier("mgr.transfers.search")
                }
                .padding(.horizontal, Tokens.Space.m)
                .frame(minHeight: 44)
                .background(Tokens.surfaceStrong, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: Tokens.Space.s, alignment: .leading)], alignment: .leading, spacing: Tokens.Space.xs) {
                    menu(lang.t("mgr.transfers.filter.position"), selection: $session.marketFilter.position,
                         options: Position.allCases.map { ($0, lang.position($0)) })
                    menu(lang.t("mgr.transfers.filter.age"), selection: $session.marketFilter.maxAge,
                         options: [21, 23, 26, 30].map { ($0, lang.t("mgr.transfers.filter.age.max", $0)) })
                    menu(lang.t("mgr.transfers.filter.value"), selection: $session.marketFilter.maxValue,
                         options: [250_000, 1_000_000, 5_000_000, 20_000_000].map { ($0, lang.t("mgr.transfers.filter.value.max", lang.money($0))) })
                    menu(lang.t("mgr.transfers.filter.league"), selection: $session.marketFilter.league,
                         options: career.world.leagues.map { ($0.id, $0.name) })
                    FilterChip(label: lang.t("mgr.transfers.filter.free"), isOn: $session.marketFilter.freeAgents)
                        .accessibilityIdentifier("mgr.transfers.filter.free")
                    FilterChip(label: lang.t("mgr.transfers.filter.listed"), isOn: $session.marketFilter.listed)
                        .accessibilityIdentifier("mgr.transfers.filter.listed")
                }
            }
        }
        Text(lang.t("mgr.transfers.results", result.shown.count, result.total))
            .font(Tokens.body(.caption))
            .foregroundStyle(Tokens.textSecondary)
        if result.shown.isEmpty {
            EmptyStateCard(icon: "person.fill.questionmark", text: lang.t("mgr.transfers.noResults"))
        } else {
            Card(padding: Tokens.Space.m) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(result.shown.enumerated()), id: \.element.id) { index, candidate in
                        if index > 0 { Divider().overlay(Tokens.stroke) }
                        candidateRow(candidate)
                    }
                }
            }
        }
    }

    private func menu<Value: Hashable>(_ title: String, selection: Binding<Value?>, options: [(Value, String)]) -> some View {
        HStack(spacing: Tokens.Space.xs) {
            Text(title)
                .font(Tokens.body(.caption, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
                .lineLimit(1)
            Picker("", selection: selection) {
                Text(lang.t("mgr.transfers.filter.any")).tag(Value?.none)
                ForEach(options, id: \.0) { option in Text(verbatim: option.1).tag(Optional(option.0)) }
            }
            .labelsHidden()
            .pickerStyle(.menu)
            .lineLimit(1)
            .fixedSize()
            .accessibilityLabel(title)
        }
        .frame(minHeight: 44)
    }

    private func candidateRow(_ candidate: Candidate) -> some View {
        let p = candidate.player
        let club = career.world.club(p.clubID)
        return Button {
            model.audio.play(.uiTap)
            session.sheet = .target(p.id)
        } label: {
            HStack(spacing: Tokens.Space.s) {
                PositionBadge(position: p.position)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: Tokens.Space.xs) {
                        Text(verbatim: p.fullName)
                            .font(Tokens.body(.subheadline, weight: .semibold))
                            .foregroundStyle(Tokens.text)
                            .lineLimit(1)
                        if p.transferListed {
                            Image(systemName: "tag.fill").font(.caption2).foregroundStyle(Tokens.info).accessibilityLabel(lang.t("mgr.squad.listed"))
                        }
                    }
                    Text(verbatim: "\(lang.t("mgr.player.age", p.age)) · \(club?.name ?? lang.t("mgr.transfers.freeAgent"))")
                        .font(Tokens.body(.caption2))
                        .foregroundStyle(Tokens.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: Tokens.Space.s)
                column(lang.t("mgr.overall"), lang.range(candidate.overall), width: 58)
                column(lang.t("mgr.potential"), lang.range(career.knownPotential(for: p.id)), width: 58)
                column(lang.t("mgr.player.value"), lang.moneyRange(career.knownValue(for: p.id)), width: 132)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Tokens.textFaint)
            }
            .frame(minHeight: 48)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("mgr.transfers.player.\(p.id)")
    }

    private func column(_ label: String, _ value: String, width: CGFloat) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(verbatim: value)
                .font(Tokens.number(.caption, weight: .bold))
                .foregroundStyle(value == "?" ? Tokens.textFaint : Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(label).font(Tokens.body(.caption2)).foregroundStyle(Tokens.textSecondary).lineLimit(1)
        }
        .frame(width: width, alignment: .trailing)
        .accessibilityElement(children: .combine)
    }

    // MARK: Offers, talks, history

    @ViewBuilder
    private var offers: some View {
        if career.market.offers.isEmpty {
            EmptyStateCard(icon: "envelope.open", text: lang.t("mgr.transfers.offers.empty"))
        } else {
            Card(padding: Tokens.Space.m) {
                VStack(spacing: 0) {
                    ForEach(Array(career.market.offers.enumerated()), id: \.element.id) { index, offer in
                        if index > 0 { Divider().overlay(Tokens.stroke) }
                        Button {
                            session.sheet = .offer(offer.id)
                        } label: {
                            HStack(spacing: Tokens.Space.m) {
                                if let club = career.world.club(offer.fromClubID) { CrestView(crest: club.crest).frame(width: 30, height: 30) }
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: career.world.player(offer.playerID)?.fullName ?? "")
                                        .font(Tokens.body(.subheadline, weight: .semibold))
                                        .foregroundStyle(Tokens.text)
                                    Text(lang.t("mgr.offer.from", career.world.club(offer.fromClubID)?.name ?? "", max(0, offer.expiresOn - career.today)))
                                        .font(Tokens.body(.caption2))
                                        .foregroundStyle(Tokens.textSecondary)
                                }
                                Spacer(minLength: 0)
                                Text(verbatim: lang.money(offer.fee)).font(Tokens.number(.headline, weight: .bold)).foregroundStyle(Tokens.text)
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Tokens.textFaint)
                            }
                            .frame(minHeight: 50)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("mgr.transfers.offer.\(offer.id)")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var talks: some View {
        let list = Array(career.market.negotiations.reversed())
        if list.isEmpty {
            EmptyStateCard(icon: "bubble.left.and.bubble.right", text: lang.t("mgr.transfers.talks.empty"))
        } else {
            Card(padding: Tokens.Space.m) {
                VStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { index, item in
                        if index > 0 { Divider().overlay(Tokens.stroke) }
                        Button {
                            session.sheet = .negotiation(item.id)
                        } label: {
                            HStack(spacing: Tokens.Space.m) {
                                Image(systemName: item.isOpen ? "bubble.left.and.bubble.right.fill" : (item.stage == .completed ? "checkmark.seal.fill" : "xmark.seal"))
                                    .foregroundStyle(item.isOpen ? Tokens.accent : Tokens.textFaint)
                                    .frame(width: 30)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: career.world.player(item.playerID)?.fullName ?? "")
                                        .font(Tokens.body(.subheadline, weight: .semibold))
                                        .foregroundStyle(Tokens.text)
                                    Text(lang.t("mgr.nego.kind." + item.kind.rawValue))
                                        .font(Tokens.body(.caption2))
                                        .foregroundStyle(Tokens.textSecondary)
                                }
                                Spacer(minLength: 0)
                                Text(lang.t("mgr.nego.stage." + item.stage.rawValue))
                                    .font(Tokens.body(.caption, weight: .bold))
                                    .foregroundStyle(item.isOpen ? Tokens.text : Tokens.textSecondary)
                                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(Tokens.textFaint)
                            }
                            .frame(minHeight: 50)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("mgr.transfers.talks.\(item.id)")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private var history: some View {
        let list = career.market.history.prefix(80)
        if list.isEmpty {
            EmptyStateCard(icon: "clock.arrow.circlepath", text: lang.t("mgr.transfers.history.empty"))
        } else {
            Card(padding: Tokens.Space.m) {
                LazyVStack(spacing: 0) {
                    ForEach(Array(list.enumerated()), id: \.element.id) { index, record in
                        if index > 0 { Divider().overlay(Tokens.stroke) }
                        HStack(spacing: Tokens.Space.m) {
                            Text(verbatim: lang.seasonDate(year: record.seasonYear, day: min(record.day, SeasonState.length - 1)))
                                .font(Tokens.number(.caption2, weight: .regular))
                                .foregroundStyle(Tokens.textSecondary)
                                .frame(width: 92, alignment: .leading)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(verbatim: record.playerName)
                                    .font(Tokens.body(.subheadline, weight: .semibold))
                                    .foregroundStyle(record.fromClubID == career.clubID || record.toClubID == career.clubID ? Tokens.accent : Tokens.text)
                                    .lineLimit(1)
                                Text(verbatim: route(record))
                                    .font(Tokens.body(.caption2))
                                    .foregroundStyle(Tokens.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                            Text(record.kind == .transfer && record.fee > 0 ? lang.money(record.fee) : lang.t("mgr.transfers.kind." + record.kind.rawValue))
                                .font(Tokens.number(.caption, weight: .bold))
                                .foregroundStyle(Tokens.text)
                        }
                        .frame(minHeight: 44)
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    private func route(_ record: TransferRecord) -> String {
        let from = career.world.club(record.fromClubID)?.name ?? lang.t("mgr.transfers.freeAgent")
        let to = career.world.club(record.toClubID)?.name ?? lang.t("mgr.transfers.freeAgent")
        return record.kind == .renewal ? from : "\(from) → \(to)"
    }
}
