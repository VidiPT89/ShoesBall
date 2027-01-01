import SwiftUI

/// Rename clubs and players, repaint kits, assemble crests and change how a footballer looks.
struct EditorView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let world = model.world {
            EditorScreen(world: world)
        }
    }
}

private struct EditorScreen: View {
    /// The world with every stored edit already applied.
    let world: World
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @State private var mode = "club"
    @State private var clubID = -1
    @State private var club: ClubDraft?
    @State private var playerID = -1
    @State private var player: PlayerEdit?
    @State private var picking: Picking?
    @State private var prompt: Prompt?
    @State private var justSaved = false
    /// Set when a restored player kept the shirt he wears, because his first one now belongs to a team-mate.
    @State private var keptNumber: Int?

    private enum Picking: String, Identifiable {
        case club, player
        var id: String { rawValue }
    }

    /// A question to answer before something is thrown away.
    private enum Prompt: Hashable {
        case discardThenPick(Picking)
        case discardThenLeave
        case restoreClub, restorePlayer
    }

    private var worldClub: Club? { world.club(clubID) }
    private var worldPlayer: Player? { world.player(playerID) }
    private var squad: [Player] { world.players(of: clubID).sorted { ($0.number, $0.id) < ($1.number, $1.id) } }

    private var clubDirty: Bool { worldClub.map { ClubDraft($0) != club } ?? false }
    private var playerDirty: Bool { worldPlayer.map { PlayerEdit($0) != player } ?? false }

    private var clubIssues: [String] {
        guard let club, let original = worldClub else { return [] }
        return [EditorRules.nameIssue(club.name, original: original.name, lang: lang),
                EditorRules.shortNameIssue(club.shortName, original: original.shortName, lang: lang)].compactMap { $0 }
    }

    private var playerIssues: [String] {
        guard let player, let original = worldPlayer else { return [] }
        return [EditorRules.nameIssue(player.firstName, original: original.firstName, lang: lang),
                EditorRules.nameIssue(player.lastName, original: original.lastName, lang: lang),
                EditorRules.numberIssue(player.number, player: original, squad: squad, lang: lang)].compactMap { $0 }
    }

    private var canSave: Bool { (clubDirty || playerDirty) && clubIssues.isEmpty && playerIssues.isEmpty }

    var body: some View {
        ScreenScaffold(title: lang.t("menu.editor"), canGoBack: {
            guard clubDirty || playerDirty else { return true }
            prompt = .discardThenLeave
            return false
        }, trailing: {
            Button(lang.t("lk.editor.save")) { save() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canSave)
                .keyboardShortcut("s", modifiers: .command)
                .accessibilityIdentifier("lk.editor.save")
        }) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                header
                if mode == "club", let original = worldClub, club != nil {
                    EditorClubForm(draft: Binding(get: { club ?? ClubDraft(original) }, set: { club = $0 }), original: original)
                    restoreButton(.restoreClub, enabled: model.profile.profile.clubOverrides[clubID] != nil)
                } else if mode == "player", let original = worldPlayer, player != nil, let kit = club?.homeKit {
                    playerButton(original)
                    EditorPlayerForm(draft: Binding(get: { player ?? PlayerEdit(original) }, set: { player = $0 }),
                                     original: original, squad: squad, kit: kit)
                    restoreButton(.restorePlayer, enabled: model.profile.profile.playerOverrides[playerID] != nil)
                }
            }
        }
        .onAppear {
            if clubID < 0, let first = world.clubs(inLeague: 0, division: 0).first ?? world.clubs.first { open(club: first.id) }
        }
        // Saving tidies the drafts itself (trimmed names); only a real edit takes the confirmation away.
        .onChange(of: club) { _, _ in
            if clubDirty { justSaved = false }
            model.hasUnsavedEdits = clubDirty || playerDirty
        }
        .onChange(of: player) { _, _ in
            if playerDirty { justSaved = false; keptNumber = nil }
            model.hasUnsavedEdits = clubDirty || playerDirty
        }
        .onChange(of: justSaved) { _, _ in model.hasUnsavedEdits = clubDirty || playerDirty }
        .onDisappear { model.hasUnsavedEdits = false }
        .sheet(item: $picking) { target in
            Group {
                switch target {
                case .club:
                    TeamPicker(world: world, national: false, selected: clubID) { id in
                        picking = nil
                        if id != clubID { open(club: id) }
                    }
                case .player:
                    EditorPlayerPicker(squad: squad, selected: playerID) { id in
                        picking = nil
                        if id != playerID { open(player: id) }
                    }
                }
            }
            .environment(lang)
            .environment(model)
        }
        .confirmationDialog(promptTitle, isPresented: Binding(get: { prompt != nil }, set: { if !$0 { prompt = nil } }),
                            titleVisibility: .visible, presenting: prompt) { asked in
            switch asked {
            case .discardThenPick(let target):
                Button(lang.t("lk.editor.discard.confirm"), role: .destructive) {
                    discard(for: target)
                    picking = target
                }
            case .discardThenLeave:
                Button(lang.t("lk.editor.discard.confirm"), role: .destructive) {
                    model.audio.play(.uiBack)
                    model.router.pop()
                }
            case .restoreClub, .restorePlayer:
                Button(lang.t("lk.editor.restore.confirm"), role: .destructive) { restore(asked) }
            }
            Button(lang.t("common.cancel"), role: .cancel) {}
        } message: { asked in
            switch asked {
            case .discardThenPick, .discardThenLeave: Text(lang.t("lk.editor.discard.message"))
            case .restoreClub: Text(lang.t("lk.editor.restore.club.message"))
            case .restorePlayer: Text(lang.t("lk.editor.restore.player.message"))
            }
        }
    }

    private var promptTitle: String {
        switch prompt {
        case .discardThenPick, .discardThenLeave: return lang.t("lk.editor.discard.title")
        default: return lang.t("lk.editor.restore.title")
        }
    }

    // MARK: - Pieces

    /// Which club is on the bench, what is being edited, and whether there is something to save.
    private var header: some View {
        HStack(spacing: Tokens.Space.m) {
            Button {
                model.audio.play(.uiTap)
                ask(.club)
            } label: {
                HStack(spacing: Tokens.Space.m) {
                    if let club { CrestView(crest: club.crest).frame(width: 40, height: 40) }
                    VStack(alignment: .leading, spacing: 1) {
                        Text(verbatim: worldClub?.name ?? "")
                            .font(Tokens.title(.headline))
                            .foregroundStyle(Tokens.text)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Text(lang.t("lk.editor.changeClub"))
                            .font(Tokens.body(.caption, weight: .semibold))
                            .foregroundStyle(Tokens.accent)
                    }
                }
                .padding(.horizontal, Tokens.Space.m)
                .frame(minHeight: 56)
                .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(Tokens.stroke))
                .contentShape(Rectangle())
            }
            .buttonStyle(TileButtonStyle())
            .accessibilityIdentifier("lk.editor.club")
            ChoiceBar(options: [("club", lang.t("lk.editor.mode.club")), ("player", lang.t("lk.editor.mode.player"))],
                      selection: $mode, identifier: "lk.editor.mode")
            Spacer(minLength: 0)
            if clubDirty || playerDirty {
                Label(lang.t("lk.editor.unsaved"), systemImage: "pencil.circle.fill")
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.accent)
                    .accessibilityIdentifier("lk.editor.unsaved")
            } else if let keptNumber {
                Label(lang.t("lk.editor.numberKept", keptNumber), systemImage: "info.circle.fill")
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.accent)
                    .lineLimit(2)
                    .accessibilityIdentifier("lk.editor.numberKept")
            } else if justSaved {
                Label(lang.t("lk.editor.saved"), systemImage: "checkmark.circle.fill")
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.positive)
                    .accessibilityIdentifier("lk.editor.saved")
            }
        }
    }

    private func playerButton(_ original: Player) -> some View {
        Button {
            model.audio.play(.uiTap)
            ask(.player)
        } label: {
            HStack(spacing: Tokens.Space.m) {
                Text(verbatim: String(original.number))
                    .font(Tokens.number(.headline, weight: .heavy))
                    .foregroundStyle(Tokens.onAccent)
                    .frame(width: 40, height: 40)
                    .background(Tokens.brandGradient, in: Circle())
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: original.fullName)
                        .font(Tokens.title(.headline))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(lang.t("lk.editor.changePlayer"))
                        .font(Tokens.body(.caption, weight: .semibold))
                        .foregroundStyle(Tokens.accent)
                }
                Spacer(minLength: Tokens.Space.m)
                Text(lang.t("pos.\(original.position.rawValue)"))
                    .font(Tokens.body(.caption, weight: .bold))
                    .foregroundStyle(Tokens.textSecondary)
            }
            .padding(.horizontal, Tokens.Space.m)
            .frame(maxWidth: 420, minHeight: 56, alignment: .leading)
            .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(Tokens.stroke))
            .contentShape(Rectangle())
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityIdentifier("lk.editor.player")
    }

    private func restoreButton(_ target: Prompt, enabled: Bool) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            Button {
                model.audio.play(.uiTap)
                prompt = target
            } label: {
                Label(lang.t("lk.editor.restore"), systemImage: "arrow.uturn.backward")
            }
            .buttonStyle(SecondaryButtonStyle(compact: true))
            .disabled(!enabled)
            .accessibilityIdentifier("lk.editor.restore")
            if !enabled {
                Text(lang.t("lk.editor.restore.none"))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
            }
        }
    }

    // MARK: - Actions

    private func open(club id: Int) {
        guard let chosen = world.club(id) else { return }
        clubID = id
        club = ClubDraft(chosen)
        let first = chosen.lineup.first { world.player($0) != nil } ?? world.playerIDs(of: id).first
        open(player: first ?? -1)
    }

    private func open(player id: Int) {
        playerID = id; keptNumber = nil
        player = world.player(id).map(PlayerEdit.init)
    }

    /// Opens a picker, after asking when it would throw away what has not been saved.
    private func ask(_ target: Picking) {
        let losing = target == .club ? clubDirty || playerDirty : playerDirty
        if losing { prompt = .discardThenPick(target) } else { picking = target }
    }

    private func discard(for target: Picking) {
        if target == .club { club = worldClub.map(ClubDraft.init) }
        player = worldPlayer.map(PlayerEdit.init)
    }

    private func save() {
        guard canSave else { return }
        if clubDirty, let draft = club, let original = worldClub {
            let edit = draft.override(over: model.profile.profile.clubOverrides[clubID], club: original)
            model.profile.update { $0.setOverride(edit, forClub: clubID) }
            club?.name = EditorRules.trimmed(draft.name)
        }
        if playerDirty, let draft = player, let original = worldPlayer {
            let edit = draft.override(over: model.profile.profile.playerOverrides[playerID], player: original)
            model.profile.update { $0.setOverride(edit, forPlayer: playerID) }
            player?.firstName = EditorRules.trimmed(draft.firstName)
            player?.lastName = EditorRules.trimmed(draft.lastName)
        }
        model.refreshWorld()
        model.audio.play(.uiConfirm)
        model.haptics.play(.selection)
        justSaved = true
    }

    /// Drops the stored edit, so the club or the player is again as the world made it.
    private func restore(_ target: Prompt) {
        if target == .restoreClub {
            model.profile.update { $0.setOverride(ClubOverride(), forClub: clubID) }
        } else {
            // The shirt he had may have been given to a team-mate meanwhile: then he keeps the one he wears now.
            let made = model.baseWorld?.player(playerID)?.number
            let taken = made.map { number in squad.contains { $0.id != playerID && $0.number == number } } ?? false
            let kept = taken ? PlayerOverride(number: worldPlayer?.number) : PlayerOverride()
            model.profile.update { $0.setOverride(kept, forPlayer: playerID) }
            keptNumber = taken ? worldPlayer?.number : nil
        }
        model.refreshWorld()
        // This view still holds the world from before the refresh: read the restored values from the model.
        if target == .restoreClub {
            club = model.world?.club(clubID).map(ClubDraft.init)
        } else {
            player = model.world?.player(playerID).map(PlayerEdit.init)
        }
        model.audio.play(.uiConfirm)
    }
}

// MARK: - Player picker

private struct EditorPlayerPicker: View {
    let squad: [Player]
    let selected: Int
    let onPick: (Int) -> Void
    @Environment(LanguageManager.self) private var lang
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
            HStack {
                Text(lang.t("lk.editor.pickPlayer")).font(Tokens.title(.title2)).foregroundStyle(Tokens.text)
                Spacer()
                Button(lang.t("common.close")) { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: Tokens.Space.s)], spacing: Tokens.Space.s) {
                    ForEach(squad) { player in
                        Button { onPick(player.id) } label: {
                            HStack(spacing: Tokens.Space.s) {
                                Text(verbatim: String(player.number))
                                    .font(Tokens.number(.subheadline, weight: .heavy))
                                    .foregroundStyle(Tokens.text)
                                    .frame(width: 34, height: 34)
                                    .background(Tokens.surfaceStrong, in: Circle())
                                Text(verbatim: player.fullName)
                                    .font(Tokens.body(.subheadline, weight: .semibold))
                                    .foregroundStyle(Tokens.text)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                Spacer(minLength: 0)
                                Text(lang.t("pos.\(player.position.rawValue)"))
                                    .font(Tokens.body(.caption2, weight: .bold))
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                            .padding(Tokens.Space.s)
                            .frame(minHeight: 52)
                            .background(player.id == selected ? Tokens.amber.opacity(0.22) : Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(player.id == selected ? Tokens.amber : Tokens.stroke))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("lk.editor.pick.\(player.id)")
                    }
                }
            }
        }
        .padding(Tokens.Space.xl)
        #if os(macOS)
        .frame(minWidth: 620, minHeight: 440)
        #endif
        .background(Tokens.background)
    }
}
