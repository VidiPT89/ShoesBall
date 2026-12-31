import SwiftUI

/// Steps that suit the size of an amount: small sums move in small steps.
private func moneyStep(for amount: Int) -> Int {
    switch amount {
    case ..<2_000: return 50
    case ..<20_000: return 500
    case ..<100_000: return 5_000
    case ..<1_000_000: return 25_000
    case ..<10_000_000: return 100_000
    default: return 500_000
    }
}

private func stepped(_ amount: Int, by direction: Int) -> Int {
    // Going down uses the step of the amount just below, so that a round figure can be left again.
    let step = moneyStep(for: direction < 0 ? amount - 1 : amount)
    return max(0, (amount / step + direction) * step)
}

private func tone(of reply: NegotiationReply) -> VerdictLine.Tone {
    switch reply.verdict {
    case .accepted, .completed: return .good
    case .countered: return .neutral
    case .rejected: return .bad
    }
}

/// Talks over one player, round by round: first the fee or the loan with his club, then his contract.
struct ManagerNegotiationSheet: View {
    let negotiationID: Int
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    @State private var fee = 0
    @State private var sellOn = 0
    @State private var wageShare = 50
    @State private var contract = ContractOffer(weeklyWage: 0, years: 3)
    @State private var error: TransferError?
    @State private var loaded = false

    private var career: ManagerCareer { session.career }

    var body: some View {
        let talks = career.negotiation(negotiationID)
        let player = talks.flatMap { career.world.player($0.playerID) }
        SheetScaffold(title: player.map { lang.t("mgr.nego.title", $0.fullName) } ?? lang.t("mgr.transfers.tab.talks")) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                if let talks, let p = player {
                    PlayerHeaderCard(player: p, nation: career.world.nation(p.nation), club: career.world.club(p.clubID),
                                     overall: career.knownOverall(for: p.id), potential: career.knownPotential(for: p.id))
                    HStack(spacing: Tokens.Space.s) {
                        Text(lang.t("mgr.nego.kind." + talks.kind.rawValue))
                        Text(verbatim: "·")
                        Text(lang.t("mgr.nego.stage." + talks.stage.rawValue))
                    }
                    .font(Tokens.body(.caption, weight: .bold))
                    .foregroundStyle(Tokens.accent)
                    if let reply = talks.lastReply {
                        VerdictLine(text: lang.career(reply.text), tone: tone(of: reply)).accessibilityIdentifier("mgr.nego.reply")
                    }
                    if let error { VerdictLine(text: lang.t(error.key), tone: .bad).accessibilityIdentifier("mgr.nego.error") }
                    switch talks.stage {
                    case .club:
                        if talks.kind == .loan { loanForm(talks) } else { feeForm(talks) }
                    case .player:
                        contractForm(talks, player: p)
                    case .completed, .collapsed:
                        Button(lang.t("common.close")) { session.sheet = nil }
                            .buttonStyle(PrimaryButtonStyle(compact: true))
                            .accessibilityIdentifier("mgr.nego.done")
                    }
                    if talks.isOpen {
                        Button {
                            session.change { $0.withdraw(negotiationID: negotiationID) }
                            session.sheet = nil
                        } label: {
                            Label(lang.t("mgr.nego.withdraw"), systemImage: "xmark.circle")
                        }
                        .buttonStyle(SecondaryButtonStyle(compact: true))
                        .accessibilityIdentifier("mgr.nego.withdraw")
                    }
                } else {
                    EmptyStateCard(icon: "bubble.left.and.exclamationmark.bubble.right", text: lang.t("mc.error.notNegotiating"))
                }
            }
        }
        .onAppear { prepare() }
    }

    /// First figures on the table: what the manager believes the player is worth and a contract he may listen to.
    private func prepare() {
        guard !loaded, let talks = career.negotiation(negotiationID) else { return }
        loaded = true
        let estimate = career.knownValue(for: talks.playerID)?.upperBound ?? 100_000
        fee = min(career.transferBudget, stepped(estimate, by: 0))
        contract = career.suggestedContract(for: talks.playerID, role: career.world.player(talks.playerID)?.role ?? .rotation)
    }

    private func row<Control: View>(_ title: String, detail: String? = nil, @ViewBuilder control: () -> Control) -> some View {
        SettingRow(title: title, detail: detail, control: control)
    }

    // MARK: With the club

    private func feeForm(_ talks: TransferNegotiation) -> some View {
        Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                row(lang.t("mgr.nego.fee"), detail: lang.t("mgr.nego.fee.detail", lang.money(career.transferBudget))) {
                    StepField(label: lang.t("mgr.nego.fee"), text: lang.money(fee)) { fee = stepped(fee, by: $0) }
                }
                Divider().overlay(Tokens.stroke)
                row(lang.t("mgr.nego.sellOn"), detail: lang.t("mgr.nego.sellOn.detail")) {
                    StepField(label: lang.t("mgr.nego.sellOn"), text: "\(sellOn)%") { sellOn = clamp(sellOn + $0 * 5, 0, ManagerCareer.maximumSellOn) }
                }
                HStack(spacing: Tokens.Space.s) {
                    Button(lang.t("mgr.nego.offer")) {
                        model.audio.play(.uiConfirm)
                        handle(session.change { $0.offerFee(negotiationID: negotiationID, fee: fee, sellOnPercent: sellOn) })
                    }
                    .buttonStyle(PrimaryButtonStyle(compact: true))
                    .accessibilityIdentifier("mgr.nego.offer")
                    if let counter = talks.lastReply?.counterFee {
                        Button(lang.t("mgr.nego.match", lang.money(counter))) { fee = counter }
                            .buttonStyle(SecondaryButtonStyle(compact: true))
                            .accessibilityIdentifier("mgr.nego.match")
                    }
                }
                .padding(.top, Tokens.Space.s)
            }
        }
    }

    private func loanForm(_ talks: TransferNegotiation) -> some View {
        Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                row(lang.t("mgr.nego.wageShare"), detail: lang.t("mgr.nego.wageShare.detail")) {
                    StepField(label: lang.t("mgr.nego.wageShare"), text: "\(wageShare)%") { wageShare = clamp(wageShare + $0 * 5, 0, 100) }
                }
                HStack(spacing: Tokens.Space.s) {
                    Button(lang.t("mgr.nego.offer")) {
                        model.audio.play(.uiConfirm)
                        handle(session.change { $0.offerLoan(negotiationID: negotiationID, wageSharePercent: wageShare) })
                    }
                    .buttonStyle(PrimaryButtonStyle(compact: true))
                    .accessibilityIdentifier("mgr.nego.offer")
                    if let counter = talks.lastReply?.counterWageShare {
                        Button(lang.t("mgr.nego.match", "\(counter)%")) { wageShare = counter }
                            .buttonStyle(SecondaryButtonStyle(compact: true))
                            .accessibilityIdentifier("mgr.nego.match")
                    }
                }
                .padding(.top, Tokens.Space.s)
            }
        }
    }

    // MARK: With the player

    private func contractForm(_ talks: TransferNegotiation, player: Player) -> some View {
        Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: 0) {
                if talks.kind == .purchase {
                    Label(lang.t("mgr.nego.agreedFee", lang.money(talks.agreedFee)), systemImage: "checkmark.seal.fill")
                        .font(Tokens.body(.caption, weight: .bold))
                        .foregroundStyle(Tokens.text)
                        .padding(.bottom, Tokens.Space.xs)
                }
                row(lang.t("mgr.player.wage"), detail: lang.t("mgr.nego.wage.detail", lang.weeklyWage(career.remainingWageBudget))) {
                    StepField(label: lang.t("mgr.player.wage"), text: lang.weeklyWage(contract.weeklyWage)) {
                        contract.weeklyWage = max(10, stepped(contract.weeklyWage, by: $0))
                    }
                }
                Divider().overlay(Tokens.stroke)
                row(lang.t("mgr.nego.years")) {
                    StepField(label: lang.t("mgr.nego.years"), text: "\(contract.years)") { contract.years = clamp(contract.years + $0, 1, 5) }
                }
                Divider().overlay(Tokens.stroke)
                row(lang.t("mgr.player.role"), detail: lang.t("mgr.nego.role.detail")) {
                    ChoiceBar(options: SquadRole.allCases.map { ($0, lang.t("mgr.role." + $0.rawValue)) }, selection: $contract.role, identifier: "mgr.nego.role")
                }
                Divider().overlay(Tokens.stroke)
                row(lang.t("mgr.nego.signingBonus"), detail: lang.t("mgr.nego.signingBonus.detail")) {
                    StepField(label: lang.t("mgr.nego.signingBonus"), text: lang.money(contract.signingBonus)) {
                        contract.signingBonus = stepped(contract.signingBonus, by: $0)
                    }
                }
                Divider().overlay(Tokens.stroke)
                row(lang.t("mgr.nego.goalBonus"), detail: lang.t("mgr.nego.goalBonus.detail")) {
                    StepField(label: lang.t("mgr.nego.goalBonus"), text: lang.money(contract.goalBonus)) {
                        contract.goalBonus = stepped(contract.goalBonus, by: $0)
                    }
                }
                Divider().overlay(Tokens.stroke)
                row(lang.t("mgr.player.clause"), detail: lang.t("mgr.nego.clause.detail")) {
                    StepField(label: lang.t("mgr.player.clause"), text: contract.releaseClause > 0 ? lang.money(contract.releaseClause) : lang.t("mgr.nego.clause.default")) {
                        // The first step up starts from what the player is thought to be worth.
                        let start = stepped(career.knownValue(for: player.id)?.upperBound ?? 100_000, by: 0)
                        contract.releaseClause = contract.releaseClause == 0 && $0 > 0 ? start : stepped(contract.releaseClause, by: $0)
                    }
                }
                HStack(spacing: Tokens.Space.s) {
                    Button(lang.t("mgr.nego.offerContract")) {
                        model.audio.play(.uiConfirm)
                        handle(session.change { $0.offerContract(negotiationID: negotiationID, contract) })
                    }
                    .buttonStyle(PrimaryButtonStyle(compact: true))
                    .accessibilityIdentifier("mgr.nego.offer")
                    if let counter = talks.lastReply?.counterContract {
                        Button(lang.t("mgr.nego.match", lang.weeklyWage(counter.weeklyWage))) { contract = counter }
                            .buttonStyle(SecondaryButtonStyle(compact: true))
                            .accessibilityIdentifier("mgr.nego.match")
                    }
                }
                .padding(.top, Tokens.Space.s)
            }
        }
    }

    private func handle(_ result: Result<NegotiationReply, TransferError>) {
        switch result {
        case .success: error = nil
        case .failure(let refusal): error = refusal
        }
    }
}

/// Another club's bid for one of the user's players.
struct ManagerOfferSheet: View {
    let offerID: Int
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    @State private var counter = 0
    @State private var reply: NegotiationReply?
    @State private var error: TransferError?
    @State private var loaded = false

    private var career: ManagerCareer { session.career }

    var body: some View {
        let offer = career.offer(offerID)
        SheetScaffold(title: lang.t("mgr.offer.title")) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                if let reply { VerdictLine(text: lang.career(reply.text), tone: tone(of: reply)).accessibilityIdentifier("mgr.offer.reply") }
                if let error { VerdictLine(text: lang.t(error.key), tone: .bad).accessibilityIdentifier("mgr.offer.error") }
                if let offer, let p = career.world.player(offer.playerID), let bidder = career.world.club(offer.fromClubID) {
                    PlayerHeaderCard(player: p, nation: career.world.nation(p.nation), overall: p.overall...p.overall, potential: career.knownPotential(for: p.id))
                    Card(padding: Tokens.Space.m) {
                        VStack(alignment: .leading, spacing: Tokens.Space.m) {
                            HStack(spacing: Tokens.Space.m) {
                                CrestView(crest: bidder.crest).frame(width: 44, height: 44)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(verbatim: bidder.name).font(Tokens.title(.headline)).foregroundStyle(Tokens.text)
                                    Text(lang.t("mgr.offer.expires", max(0, offer.expiresOn - career.today)))
                                        .font(Tokens.body(.caption))
                                        .foregroundStyle(Tokens.textSecondary)
                                }
                                Spacer(minLength: 0)
                                FigureView(label: lang.t("mgr.offer.fee"), value: lang.money(offer.fee)).frame(maxWidth: 130)
                                FigureView(label: lang.t("mgr.player.value"), value: lang.money(career.world.marketValue(of: p))).frame(maxWidth: 130)
                            }
                            Divider().overlay(Tokens.stroke)
                            SettingRow(title: lang.t("mgr.offer.counter"), detail: lang.t("mgr.offer.counter.detail", offer.roundsLeft)) {
                                StepField(label: lang.t("mgr.offer.counter"), text: lang.money(counter)) { counter = max(offer.fee, stepped(counter, by: $0)) }
                            }
                            HStack(spacing: Tokens.Space.s) {
                                Button(lang.t("mgr.offer.accept")) { respond(.accept) }
                                    .buttonStyle(PrimaryButtonStyle(compact: true))
                                    .accessibilityIdentifier("mgr.offer.accept")
                                Button(lang.t("mgr.offer.sendCounter")) { respond(.counter(fee: counter)) }
                                    .buttonStyle(SecondaryButtonStyle(compact: true))
                                    .disabled(counter <= offer.fee)
                                    .accessibilityIdentifier("mgr.offer.counter")
                                Button(lang.t("mgr.offer.reject")) { respond(.reject) }
                                    .buttonStyle(SecondaryButtonStyle(compact: true))
                                    .accessibilityIdentifier("mgr.offer.reject")
                            }
                        }
                    }
                    .onAppear {
                        guard !loaded else { return }
                        loaded = true
                        counter = stepped(offer.fee, by: 1)
                    }
                } else {
                    if reply == nil && error == nil {
                        EmptyStateCard(icon: "envelope.open", text: lang.t("mgr.inbox.action.gone"))
                    }
                    Button(lang.t("common.close")) { session.sheet = nil }
                        .buttonStyle(PrimaryButtonStyle(compact: true))
                        .accessibilityIdentifier("mgr.offer.done")
                }
            }
        }
    }

    private func respond(_ response: OfferResponse) {
        model.audio.play(.uiConfirm)
        switch session.change({ $0.respondToOffer(offerID, response) }) {
        case .success(let answer):
            reply = answer
            error = nil
            if let improved = answer.counterFee { counter = max(counter, stepped(improved, by: 1)) }
        case .failure(let refusal):
            error = refusal
        }
    }
}
