import SwiftUI

/// The way into the manager career: the hub when a career is open, the three saves otherwise.
struct ManagerCareerView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let session = model.managerSession {
            ManagerHubView()
                .environment(session)
        } else {
            ManagerSavesView()
        }
    }
}

private struct SlotBox: Identifiable {
    let slot: Int
    var id: Int { slot }
}

/// Three saves: continue, start or delete.
struct ManagerSavesView: View {
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @State private var creating: SlotBox?
    @State private var deleting: SlotBox?

    private var shelf: ManagerSaveShelf { model.managerShelf }

    var body: some View {
        if let target = creating {
            NewManagerCareerView(slot: target.slot) { creating = nil }
        } else {
            ScreenScaffold(title: lang.t("menu.manager")) {
                VStack(alignment: .leading, spacing: Tokens.Space.l) {
                    Text(lang.t("mgr.saves.intro"))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                    if let problem = shelf.problem { problemCard(problem) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: Tokens.Space.l, alignment: .top)], spacing: Tokens.Space.l) {
                        ForEach(shelf.slots) { entry in
                            slotCard(entry)
                        }
                    }
                    if shelf.slots.isEmpty {
                        ProgressView().controlSize(.large).tint(Tokens.orange).frame(maxWidth: .infinity)
                    }
                }
            }
            .task { await shelf.refresh() }
            .onAppear { model.audio.setMusic(.career) }
            .confirmationDialog(lang.t("mgr.saves.delete.confirm"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                                titleVisibility: .visible, presenting: deleting) { target in
                Button(lang.t("common.delete"), role: .destructive) { shelf.delete(target.slot, model: model) }
                Button(lang.t("common.cancel"), role: .cancel) {}
            }
        }
    }

    private func problemCard(_ problem: ManagerSaveShelf.Problem) -> some View {
        let key: String
        switch problem {
        case .unreadable: key = "mgr.saves.problem.unreadable"
        case .newerVersion: key = "mgr.saves.problem.newer"
        case .startFailed: key = "mgr.saves.problem.start"
        case .saveFailed: key = "mgr.saves.problem.save"
        }
        return Card {
            HStack(alignment: .top, spacing: Tokens.Space.m) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Tokens.danger)
                Text(lang.t(key))
                    .font(Tokens.body(.subheadline))
                    .foregroundStyle(Tokens.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(lang.t("common.ok")) { shelf.problem = nil }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
            }
        }
        .accessibilityIdentifier("mgr.saves.problem")
    }

    @ViewBuilder
    private func slotCard(_ entry: SlotSummary) -> some View {
        let working = shelf.workingSlot != nil
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("mgr.saves.slot", entry.slot + 1))
                switch entry.state {
                case .empty:
                    Label(lang.t("mgr.saves.empty"), systemImage: "plus.circle")
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 96, alignment: .leading)
                    Button(lang.t("mgr.saves.new")) {
                        model.audio.play(.uiConfirm)
                        creating = SlotBox(slot: entry.slot)
                    }
                    .buttonStyle(PrimaryButtonStyle(compact: true))
                    .accessibilityIdentifier("mgr.slot.\(entry.slot)")
                case .ready(let header):
                    summary(header)
                    actions(entry, canOpen: true)
                case .recoverable(let header):
                    summary(header)
                    warning("mgr.saves.recoverable")
                    actions(entry, canOpen: true)
                case .unreadable:
                    warning("mgr.saves.unreadable")
                        .frame(minHeight: 96, alignment: .top)
                    actions(entry, canOpen: false)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .overlay {
            if shelf.workingSlot == entry.slot {
                ZStack {
                    RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).fill(Tokens.scrim)
                    ProgressView().controlSize(.large).tint(Tokens.orange)
                }
            }
        }
        .disabled(working)
    }

    private func warning(_ key: String) -> some View {
        Label(lang.t(key), systemImage: "exclamationmark.triangle.fill")
            .font(Tokens.body(.caption))
            .foregroundStyle(Tokens.text)
            .fixedSize(horizontal: false, vertical: true)
    }

    private func summary(_ header: SaveHeader) -> some View {
        let info = header.summary
        return VStack(alignment: .leading, spacing: Tokens.Space.s) {
            HStack(spacing: Tokens.Space.m) {
                if let crest = ManagerSession.crest(from: info) {
                    CrestView(crest: crest).frame(width: 52, height: 52)
                }
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: info["club"] ?? "")
                        .font(Tokens.title(.title3))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    Text(verbatim: info["manager"] ?? "")
                        .font(Tokens.body(.subheadline, weight: .semibold))
                        .foregroundStyle(Tokens.textSecondary)
                        .lineLimit(1)
                }
            }
            if info["status"] == CareerStatus.sacked.rawValue {
                Text(lang.t("mgr.saves.sacked"))
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.danger)
            } else if let year = info["season"].flatMap(Int.init), let position = info["position"].flatMap(Int.init) {
                Text(lang.t("mgr.saves.season", lang.seasonName(year), position, info["division"] ?? ""))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Text(lang.t("mgr.saves.savedAt", lang.savedDate(header.savedAt)))
                .font(Tokens.body(.caption2))
                .foregroundStyle(Tokens.textFaint)
        }
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    private func actions(_ entry: SlotSummary, canOpen: Bool) -> some View {
        HStack(spacing: Tokens.Space.s) {
            if canOpen {
                Button(lang.t("common.continue")) {
                    model.audio.play(.uiConfirm)
                    shelf.open(entry.slot, model: model)
                }
                .buttonStyle(PrimaryButtonStyle(compact: true))
                .accessibilityIdentifier("mgr.slot.\(entry.slot)")
            }
            Spacer(minLength: 0)
            Button {
                deleting = SlotBox(slot: entry.slot)
            } label: {
                Label(lang.t("common.delete"), systemImage: "trash")
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .accessibilityIdentifier("mgr.slot.\(entry.slot).delete")
        }
    }
}
