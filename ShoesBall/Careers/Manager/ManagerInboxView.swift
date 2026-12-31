import SwiftUI

/// The manager's mail: a list on one side, the message on the other.
struct ManagerInboxView: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @State private var acceptingJob: Int?

    private var career: ManagerCareer { session.career }

    private var messages: [InboxMessage] {
        session.inboxFilter.map { career.messages(in: $0) } ?? career.inbox
    }

    static func icon(for category: InboxCategory) -> String {
        switch category {
        case .news: return "newspaper.fill"
        case .board: return "person.2.badge.gearshape.fill"
        case .player: return "person.fill"
        case .transfer: return "arrow.left.arrow.right"
        case .scouting: return "binoculars.fill"
        case .press: return "mic.fill"
        case .medical: return "cross.case.fill"
        case .academy: return "graduationcap.fill"
        }
    }

    var body: some View {
        @Bindable var session = session
        let list = messages
        let selected = list.first { $0.id == session.selectedMessage }
        VStack(spacing: Tokens.Space.s) {
            HStack(spacing: Tokens.Space.s) {
                ScrollView(.horizontal, showsIndicators: false) {
                    ChoiceBar(options: [(InboxCategory?.none, lang.t("mgr.inbox.all"))] + InboxCategory.allCases.map { (Optional($0), lang.t("mgr.inbox.cat." + $0.rawValue)) },
                              selection: $session.inboxFilter)
                }
                Button {
                    session.change { $0.markAllRead() }
                } label: {
                    Label(lang.t("mgr.inbox.markAll"), systemImage: "envelope.open.fill")
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .disabled(career.unreadCount == 0)
                .accessibilityIdentifier("mgr.inbox.markAll")
            }
            .padding(.horizontal, Tokens.Space.xl)
            HStack(alignment: .top, spacing: Tokens.Space.l) {
                ScrollView {
                    LazyVStack(spacing: Tokens.Space.xs) {
                        if list.isEmpty {
                            EmptyStateCard(icon: "tray", text: lang.t("mgr.inbox.empty"))
                        }
                        ForEach(list) { message in row(message, selected: message.id == selected?.id) }
                    }
                    .padding(.bottom, Tokens.Space.l)
                }
                .frame(minWidth: 260, idealWidth: 340, maxWidth: 400)
                ScrollView {
                    if let selected {
                        detail(selected)
                    } else {
                        EmptyStateCard(icon: "envelope", text: lang.t("mgr.inbox.pick"))
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal, Tokens.Space.xl)
        }
        .padding(.top, Tokens.Space.s)
        .confirmationDialog(lang.t("mgr.sacked.accept.confirm", jobClubName(acceptingJob)),
                            isPresented: Binding(get: { acceptingJob != nil }, set: { if !$0 { acceptingJob = nil } }), titleVisibility: .visible,
                            presenting: acceptingJob) { id in
            Button(lang.t("mgr.sacked.accept")) {
                session.change { _ = $0.acceptOffer(id) }
                session.editingPlan = session.career.activePlan
                session.tab = .home
            }
            Button(lang.t("common.cancel"), role: .cancel) {}
        }
    }

    private func jobClubName(_ offerID: Int?) -> String {
        career.jobOffers.first { $0.id == offerID }.flatMap { career.world.club($0.clubID)?.name } ?? ""
    }

    private func date(_ message: InboxMessage) -> String {
        lang.seasonDate(year: message.seasonYear, day: min(message.day, SeasonState.length - 1))
    }

    private func row(_ message: InboxMessage, selected: Bool) -> some View {
        Button {
            model.audio.play(.uiTap)
            session.selectedMessage = message.id
            if !message.isRead { session.change { $0.markRead(messageID: message.id) } }
        } label: {
            HStack(spacing: Tokens.Space.s) {
                Circle()
                    .fill(message.isRead ? Color.clear : Tokens.orange)
                    .frame(width: 8, height: 8)
                Image(systemName: ManagerInboxView.icon(for: message.category))
                    .font(.footnote)
                    .foregroundStyle(Tokens.textSecondary)
                    .frame(width: 22)
                VStack(alignment: .leading, spacing: 1) {
                    Text(lang.career(message.titleKey, message.arguments))
                        .font(Tokens.body(.subheadline, weight: message.isRead ? .regular : .bold))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                    Text(verbatim: date(message))
                        .font(Tokens.body(.caption2))
                        .foregroundStyle(Tokens.textSecondary)
                }
                Spacer(minLength: 0)
                if message.action != nil {
                    Image(systemName: "chevron.right.circle.fill").font(.footnote).foregroundStyle(Tokens.accent)
                }
            }
            .padding(.horizontal, Tokens.Space.s)
            .frame(minHeight: 48)
            .background(selected ? Tokens.amber.opacity(0.18) : Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(selected ? Tokens.amber : Tokens.stroke))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(lang.t(message.isRead ? "mgr.inbox.read" : "mgr.inbox.unread"))
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("mgr.inbox.message.\(message.id)")
    }

    private func detail(_ message: InboxMessage) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                Label(lang.t("mgr.inbox.cat." + message.category.rawValue), systemImage: ManagerInboxView.icon(for: message.category))
                    .font(Tokens.body(.caption, weight: .bold))
                    .foregroundStyle(Tokens.accent)
                Text(lang.career(message.titleKey, message.arguments))
                    .font(Tokens.title(.title3))
                    .foregroundStyle(Tokens.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(verbatim: date(message))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                Text(lang.career(message.bodyKey, message.arguments))
                    .font(Tokens.body(.body))
                    .foregroundStyle(Tokens.text)
                    .fixedSize(horizontal: false, vertical: true)
                HStack(spacing: Tokens.Space.s) {
                    if let action = message.action {
                        if let run = handler(for: action) {
                            Button(lang.t("mgr.inbox.action." + action.kind.rawValue)) {
                                model.audio.play(.uiConfirm)
                                run()
                            }
                            .buttonStyle(PrimaryButtonStyle(compact: true))
                            .accessibilityIdentifier("mgr.inbox.action")
                        } else {
                            Text(lang.t("mgr.inbox.action.gone"))
                                .font(Tokens.body(.caption))
                                .foregroundStyle(Tokens.textFaint)
                        }
                    }
                    Spacer(minLength: 0)
                    Button {
                        session.selectedMessage = nil
                        session.change { $0.deleteMessage(id: message.id) }
                    } label: {
                        Label(lang.t("common.delete"), systemImage: "trash")
                    }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .accessibilityIdentifier("mgr.inbox.delete")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.bottom, Tokens.Space.l)
    }

    /// What the message's button does, or nil when the thing it pointed at is gone.
    private func handler(for action: InboxAction) -> (() -> Void)? {
        let id = action.targetID
        let employed = career.status == .employed
        switch action.kind {
        case .transferOffer:
            return employed && career.offer(id) != nil ? { session.sheet = .offer(id) } : nil
        case .playerRequest, .contract:
            return employed && career.world.player(id)?.clubID == career.clubID ? { session.sheet = .player(id) } : nil
        case .negotiation:
            return employed && career.negotiation(id) != nil ? { session.sheet = .negotiation(id) } : nil
        case .scoutReport:
            return career.scouting.reports.contains { $0.id == id } ? { session.sheet = .scoutReport(id) } : nil
        case .pressConference:
            return career.pendingPress?.id == id ? { session.sheet = .press } : nil
        case .jobOffer:
            return career.status == .sacked && career.jobOffers.contains { $0.id == id } ? { acceptingJob = id } : nil
        case .youth:
            return employed && career.youth(id) != nil ? { session.sheet = .youth(id) } : nil
        }
    }
}
