import SwiftUI

/// Everything behind the "Player career" entry of the menu: the slots, the creation of a footballer, the hub.
/// They replace one another here, driven by the model, because a match in between rebuilds the whole screen.
struct PlayerCareerRoot: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let session = model.playerSession {
            PlayerHubView(session: session)
        } else if let draft = model.playerDraft {
            PlayerCreationView(draft: draft)
        } else {
            PlayerSavesView()
        }
    }
}

/// The three save slots of the player career.
struct PlayerSavesView: View {
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @State private var deleting: SlotSummary?
    @State private var opening: Int?
    @State private var failed: Int?

    var body: some View {
        ScreenScaffold(title: lang.t("menu.player")) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                Text(lang.t("plr.saves.intro"))
                    .font(Tokens.body(.subheadline))
                    .foregroundStyle(Tokens.textSecondary)
                if !model.playerSlots.isLoaded {
                    ProgressView().tint(Tokens.orange).frame(maxWidth: .infinity, minHeight: 120)
                } else {
                    HStack(alignment: .top, spacing: Tokens.Space.l) { slots }
                }
            }
        }
        .confirmationDialog(lang.t("plr.saves.delete.confirm"), isPresented: Binding(get: { deleting != nil }, set: { if !$0 { deleting = nil } }),
                            titleVisibility: .visible, presenting: deleting) { slot in
            Button(lang.t("common.delete"), role: .destructive) {
                if model.hasInterruptedPlayerMatch(slot: slot.slot) { model.clearInterruptedMatch() }
                model.playerSlots.delete(slot: slot.slot)
            }
            Button(lang.t("common.cancel"), role: .cancel) {}
        } message: { _ in
            Text(lang.t("plr.saves.delete.detail"))
        }
        .alert(lang.t("plr.saves.unreadable"), isPresented: Binding(get: { failed != nil }, set: { if !$0 { failed = nil } }), presenting: failed) { _ in
            Button(lang.t("common.ok"), role: .cancel) {}
        } message: { _ in
            Text(lang.t("plr.saves.unreadable.detail"))
        }
        .onAppear {
            model.audio.setMusic(.career)
            model.playerSlots.refresh()
            if let slot = model.playerSlots.openOnArrival {
                model.playerSlots.openOnArrival = nil
                open(slot)
            }
        }
    }

    @ViewBuilder
    private var slots: some View {
        ForEach(model.playerSlots.slots) { slot in
            card(slot)
        }
    }

    private func card(_ slot: SlotSummary) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("plr.saves.slot", slot.slot + 1))
                switch slot.state {
                case .empty:
                    Text(lang.t("plr.saves.empty"))
                        .font(Tokens.body(.body))
                        .foregroundStyle(Tokens.textSecondary)
                        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
                    Button(lang.t("plr.saves.new")) { create(slot.slot) }
                        .buttonStyle(PrimaryButtonStyle(compact: true))
                        .accessibilityIdentifier(slot.slot == 0 ? "plr.new" : "plr.new.\(slot.slot)")
                case .ready(let header), .recoverable(let header):
                    summary(header, damaged: slot.state == .recoverable(header))
                    HStack(spacing: Tokens.Space.s) {
                        Button(lang.t("common.continue")) {
                            model.audio.play(.uiConfirm)
                            open(slot.slot)
                        }
                            .buttonStyle(PrimaryButtonStyle(compact: true))
                            .disabled(opening != nil)
                            .accessibilityIdentifier("plr.slot.\(slot.slot)")
                        if opening == slot.slot { ProgressView().tint(Tokens.orange) }
                        Spacer(minLength: 0)
                        deleteButton(slot)
                    }
                case .unreadable:
                    Label(lang.t("plr.saves.unreadable"), systemImage: "exclamationmark.triangle.fill")
                        .font(Tokens.body(.body, weight: .semibold))
                        .foregroundStyle(Tokens.negative)
                    Text(lang.t("plr.saves.unreadable.detail"))
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack {
                        Spacer(minLength: 0)
                        deleteButton(slot)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func summary(_ header: SaveHeader, damaged: Bool) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: header.summary["name"] ?? "")
                .font(Tokens.title(.title3))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(verbatim: header.summary["club"] ?? "")
                .font(Tokens.body(.subheadline, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
                .lineLimit(1)
            Text(lang.t("plr.saves.summary", header.summary["season"] ?? "", header.summary["age"] ?? ""))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
            Text(lang.t("plr.saves.savedAt", header.savedAt.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened).locale(lang.locale))))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textFaint)
            if damaged {
                Text(lang.t("plr.saves.recoverable"))
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.negative)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 74, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }

    private func deleteButton(_ slot: SlotSummary) -> some View {
        Button {
            deleting = slot
        } label: {
            Image(systemName: "trash")
                .font(.headline)
                .foregroundStyle(Tokens.negative)
                .frame(width: 44, height: 44)
                .background(Tokens.surfaceStrong, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(lang.t("common.delete"))
        .accessibilityIdentifier("plr.delete.\(slot.slot)")
    }

    private func create(_ slot: Int) {
        guard let world = model.world else { return }
        model.audio.play(.uiConfirm)
        model.playerDraft = PlayerDraft(slot: slot, world: world)
    }

    /// Loads the career away from the main thread: the file holds a whole world.
    private func open(_ slot: Int) {
        guard opening == nil else { return }
        opening = slot
        let saves = model.saves
        Task.detached(priority: .userInitiated) {
            let outcome = saves.load(PlayerCareer.self, kind: PlayerCareer.saveKind, slot: slot)
            await MainActor.run {
                opening = nil
                switch outcome {
                case .loaded(let career, _):
                    model.playerSession = PlayerSession(career: career, slot: slot, model: model)
                case .recoveredFromBackup(let career, _):
                    model.playerSession = PlayerSession(career: career, slot: slot, model: model, recovered: true)
                case .missing, .unreadable:
                    // Nothing is written over a file that could not be read; the user decides what happens to it.
                    failed = slot
                    model.playerSlots.refresh()
                }
            }
        }
    }
}
