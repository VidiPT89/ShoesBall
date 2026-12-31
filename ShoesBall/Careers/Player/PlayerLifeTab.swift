import SwiftUI

/// Life off the pitch: the contract, what the agent brings, the armband, the national team and the news.
struct PlayerLifeTab: View {
    let session: PlayerSession
    let wide: Bool
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @State private var accepting: PlayerCareerOffer?
    @State private var confirmingRetire = false

    private var career: PlayerCareer { session.career }

    private func money(_ amount: Int) -> String { Money.compact(amount, locale: lang.locale) }

    var body: some View {
        if career.captaincyOffered { captaincy }
        if wide {
            HStack(alignment: .top, spacing: Tokens.Space.l) {
                VStack(spacing: Tokens.Space.l) {
                    contract
                    national
                }
                .frame(maxWidth: .infinity)
                offers.frame(maxWidth: .infinity)
            }
        } else {
            contract
            offers
            national
        }
        events
    }

    // MARK: Contract

    @ViewBuilder
    private var contract: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("plr.contract"))
                if let contract = career.contract {
                    HStack(spacing: Tokens.Space.s) {
                        if let club = career.club { CrestView(crest: club.crest).frame(width: 32, height: 32) }
                        Text(verbatim: session.clubName(contract.clubID))
                            .font(Tokens.title(.headline))
                            .foregroundStyle(Tokens.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        if career.isCaptain { TagLabel(text: lang.t("plr.tag.captain")) }
                    }
                    HStack(spacing: Tokens.Space.xs) {
                        StatBlock(value: money(contract.weeklyWage), caption: lang.t("plr.contract.wage"))
                        StatBlock(value: "\(contract.endYear)", caption: lang.t("plr.contract.until"))
                        StatBlock(value: contract.releaseClause > 0 ? money(contract.releaseClause) : "-", caption: lang.t("plr.contract.clause"))
                    }
                    if contract.parentClubID >= 0 {
                        Label(lang.t("plr.contract.loan", session.clubName(contract.parentClubID)), systemImage: "arrow.left.arrow.right")
                            .font(Tokens.body(.footnote, weight: .semibold))
                            .foregroundStyle(Tokens.accent)
                            .fixedSize(horizontal: false, vertical: true)
                            .accessibilityIdentifier("plr.loan")
                    }
                }
                if !career.retired {
                    Button(lang.t("plr.retire")) { confirmingRetire = true }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                        .accessibilityIdentifier("plr.retire")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .confirmationDialog(lang.t("plr.retire.confirm"), isPresented: $confirmingRetire, titleVisibility: .visible) {
            Button(lang.t("plr.retire"), role: .destructive) {
                if model.hasInterruptedPlayerMatch(slot: session.slot) { model.clearInterruptedMatch() }
                session.retire()
            }
            Button(lang.t("common.cancel"), role: .cancel) {}
        } message: {
            Text(lang.t("plr.retire.detail"))
        }
    }

    // MARK: Offers

    private var offers: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                HStack {
                    SectionHeader(text: lang.t("plr.offers"))
                    TagLabel(text: lang.t(career.isTransferWindowOpen ? "plr.offers.windowOpen" : "plr.offers.windowClosed"),
                             tint: career.isTransferWindowOpen ? Tokens.positive : Tokens.textSecondary)
                }
                if let answer = session.offerAnswer {
                    Label(text(answer), systemImage: "bubble.left.fill")
                        .font(Tokens.body(.footnote, weight: .semibold))
                        .foregroundStyle(Tokens.text)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(Tokens.Space.m)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Tokens.surfaceStrong, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                        .accessibilityIdentifier("plr.offer.reply")
                }
                if career.offers.isEmpty {
                    Text(lang.t(career.isOnLoan ? "plr.offers.onLoan" : "plr.offers.none"))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(career.offers) { offer in
                    offerRow(offer)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .confirmationDialog(accepting.map { lang.t("plr.offer.accept.confirm", session.clubName($0.clubID)) } ?? "",
                            isPresented: Binding(get: { accepting != nil }, set: { if !$0 { accepting = nil } }),
                            titleVisibility: .visible, presenting: accepting) { offer in
            Button(lang.t("plr.offer.accept")) {
                // The fixture that was waiting belongs to the club he is leaving.
                if model.hasInterruptedPlayerMatch(slot: session.slot) { model.clearInterruptedMatch() }
                if session.accept(offer) { model.audio.play(.uiConfirm) }
            }
            Button(lang.t("common.cancel"), role: .cancel) {}
        } message: { _ in
            Text(lang.t("plr.offer.accept.detail"))
        }
    }

    private func text(_ answer: PlayerOfferAnswer) -> String {
        switch answer.reply {
        case .improved(let wage): return lang.t("plr.offer.reply.improved", answer.club, money(wage))
        case .finalTerms: return lang.t("plr.offer.reply.final", answer.club)
        case .withdrawn: return lang.t("plr.offer.reply.withdrawn", answer.club)
        case .notFound: return lang.t("plr.offer.reply.gone")
        }
    }

    private func offerRow(_ offer: PlayerCareerOffer) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            HStack(spacing: Tokens.Space.s) {
                if let club = career.world.club(offer.clubID) { CrestView(crest: club.crest).frame(width: 30, height: 30) }
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: session.clubName(offer.clubID))
                        .font(Tokens.body(.subheadline, weight: .bold))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                    Text(verbatim: career.world.club(offer.clubID).map { career.world.competitionName(.division(league: $0.league, division: $0.division)) } ?? "")
                        .font(Tokens.body(.caption2))
                        .foregroundStyle(Tokens.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                TagLabel(text: lang.t(offer.kind.key))
            }
            Text(offer.kind == .transfer
                 ? lang.t("plr.offer.terms.transfer", money(offer.weeklyWage), offer.years, lang.t(offer.roleKey), money(offer.fee))
                 : lang.t("plr.offer.terms.loan", lang.t(offer.roleKey)))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Text(lang.t("plr.offer.expires", max(0, offer.expiresDay - career.season.day)))
                .font(Tokens.body(.caption2))
                .foregroundStyle(Tokens.textFaint)
            HStack(spacing: Tokens.Space.s) {
                Button(lang.t("plr.offer.accept")) { accepting = offer }
                    .buttonStyle(PrimaryButtonStyle(compact: true))
                    .accessibilityIdentifier("plr.offer.accept.\(offer.id)")
                if offer.kind == .transfer {
                    Button(lang.t("plr.offer.more")) {
                        model.audio.play(.uiTap)
                        session.askForMore(offer)
                    }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .disabled(offer.negotiated)
                    .accessibilityIdentifier("plr.offer.more.\(offer.id)")
                }
                Button(lang.t("plr.offer.reject")) {
                    model.audio.play(.uiBack)
                    session.reject(offer)
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("plr.offer.reject.\(offer.id)")
            }
        }
        .padding(Tokens.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tokens.surfaceStrong.opacity(0.5), in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(Tokens.stroke))
    }

    // MARK: Armband and national team

    private var captaincy: some View {
        Card {
            HStack(spacing: Tokens.Space.m) {
                Image(systemName: "person.badge.shield.checkmark.fill")
                    .font(.title2)
                    .foregroundStyle(Tokens.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(lang.t("plr.captaincy"))
                        .font(Tokens.title(.headline))
                        .foregroundStyle(Tokens.text)
                    Text(lang.t("plr.captaincy.detail", career.club?.name ?? ""))
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Button(lang.t("plr.captaincy.accept")) {
                    model.audio.play(.uiConfirm)
                    session.respondToCaptaincy(accept: true)
                }
                .buttonStyle(PrimaryButtonStyle(compact: true))
                .accessibilityIdentifier("plr.captaincy.accept")
                Button(lang.t("plr.captaincy.decline")) { session.respondToCaptaincy(accept: false) }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .accessibilityIdentifier("plr.captaincy.decline")
            }
        }
    }

    @ViewBuilder
    private var national: some View {
        if let p = career.player, let nation = career.world.nation(p.nation) {
            Card {
                VStack(alignment: .leading, spacing: Tokens.Space.m) {
                    SectionHeader(text: lang.t("plr.national"))
                    HStack(spacing: Tokens.Space.s) {
                        FlagView(colours: nation.flagColours, layout: nation.flagLayout).frame(width: 36)
                        Text(verbatim: nation.name)
                            .font(Tokens.title(.headline))
                            .foregroundStyle(Tokens.text)
                            .lineLimit(1)
                        Spacer(minLength: 0)
                    }
                    HStack(spacing: Tokens.Space.xs) {
                        StatBlock(value: "\(career.feats.caps)", caption: lang.t("plr.national.caps"))
                        StatBlock(value: "\(career.feats.internationalGoals)", caption: lang.t("pf.stat.goals"))
                    }
                    Text(lang.t(nationalStatus))
                        .font(Tokens.body(.footnote))
                        .foregroundStyle(career.calledUp ? Tokens.positive : Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityIdentifier("plr.national.status")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var nationalStatus: String {
        if career.calledUp { return "plr.national.calledUp" }
        if !career.season.hasNationsCup { return "plr.national.noTournament" }
        return career.callUpChecked ? "plr.national.leftOut" : "plr.national.waiting"
    }

    // MARK: News

    private var events: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                SectionHeader(text: lang.t("plr.events"))
                ForEach(Array(career.events.reversed().prefix(40).enumerated()), id: \.offset) { _, event in
                    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.m) {
                        Text(lang.t("plr.events.when", lang.seasonName(event.seasonYear), event.day + 1))
                            .font(Tokens.number(.caption2))
                            .foregroundStyle(Tokens.textFaint)
                            .frame(width: 92, alignment: .leading)
                        Text(lang.t(event.text))
                            .font(Tokens.body(.footnote))
                            .foregroundStyle(Tokens.text)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .frame(minHeight: 22)
                    .accessibilityElement(children: .combine)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
