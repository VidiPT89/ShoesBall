import Observation
import SwiftUI

/// The footballer being created. It lives in the model, not in the view, because the playable trial
/// takes the whole screen and the creation flow has to be found again as it was afterwards.
@Observable
final class PlayerDraft {
    enum Step: Int, CaseIterable, Identifiable {
        case identity, looks, football, start

        var id: Int { rawValue }
    }

    let slot: Int
    let seed: UInt64
    var creation: PlayerCreation
    var league = 0
    var step: Step = .identity
    /// The career the trial has earned, waiting for the user to see where it starts.
    private(set) var trialCareer: PlayerCareer?
    private(set) var trialRating: Double?
    @ObservationIgnored let world: World

    init(slot: Int, world: World) {
        self.slot = slot
        self.world = world
        seed = UInt64.random(in: 1...UInt64.max / 2)
        let nation = world.nations.first
        creation = PlayerCreation(firstName: nation?.firstNames.randomElement() ?? "", lastName: nation?.surnames.randomElement() ?? "",
                                  nationID: nation?.id ?? 0, shirtNumber: 17,
                                  bootID: CareerBoots.starter(-1, position: .st))
    }

    var nation: Nation? { world.nation(creation.nationID) }

    var hasName: Bool {
        !creation.firstName.trimmingCharacters(in: .whitespaces).isEmpty && !creation.lastName.trimmingCharacters(in: .whitespaces).isEmpty
    }

    func suggestName() {
        guard let nation else { return }
        creation.firstName = nation.firstNames.randomElement() ?? creation.firstName
        creation.lastName = nation.surnames.randomElement() ?? creation.lastName
    }

    /// The creation as the career will receive it: names without stray spaces.
    var cleaned: PlayerCreation {
        var out = creation
        out.firstName = creation.firstName.trimmingCharacters(in: .whitespaces)
        out.lastName = creation.lastName.trimmingCharacters(in: .whitespaces)
        return out
    }

    /// The trial has been played: its rating decides the club, and the career is ready to be shown.
    func finishTrial(_ result: MatchResult, setup: MatchSetup) {
        let rating = PlayerCareer.trialRating(in: result, setup: setup)
        trialRating = rating
        trialCareer = PlayerCareer.start(cleaned, seed: seed, league: league, trialRating: rating, world: world)
        step = .start
    }
}

/// Creating the footballer, in four short steps beside a live preview.
struct PlayerCreationView: View {
    @Bindable var draft: PlayerDraft
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(AppSettings.self) private var settings
    @State private var starting = false

    private var previewKit: Kit {
        let clubs = draft.world.clubs(inLeague: draft.league, division: World.divisionsPerLeague - 1)
        return draft.trialCareer?.club?.homeKit ?? clubs.first?.homeKit ?? Kit()
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: 0) {
                PlayerHeader(title: lang.t("plr.create.title"), onBack: back) {
                    ChoiceBar(options: PlayerDraft.Step.allCases.map { ($0, lang.t("plr.create.step.\($0.rawValue)")) },
                              selection: Binding(get: { draft.step }, set: { if draft.trialCareer == nil { draft.step = $0 } }),
                              identifier: "plr.create.step")
                }
                HStack(alignment: .top, spacing: Tokens.Space.l) {
                    preview
                    ScrollView {
                        VStack(alignment: .leading, spacing: Tokens.Space.l) {
                            switch draft.step {
                            case .identity: identity
                            case .looks: looks
                            case .football: football
                            case .start: start
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .padding(.bottom, Tokens.Space.xl)
                    }
                }
                .padding(.horizontal, Tokens.Space.xl)
            }
        }
    }

    private func back() {
        if draft.trialCareer != nil || draft.step == .identity {
            model.playerDraft = nil
        } else if let previous = PlayerDraft.Step(rawValue: draft.step.rawValue - 1) {
            draft.step = previous
        }
    }

    // MARK: Preview

    private var preview: some View {
        Card(padding: Tokens.Space.m) {
            VStack(spacing: Tokens.Space.s) {
                PlayerFigureView(appearance: figureAppearance, kit: previewKit, number: draft.creation.shirtNumber,
                                 boot: BootCatalog.model(draft.creation.bootID))
                    .frame(maxHeight: 210)
                    .animation(Tokens.snappy, value: draft.creation.appearance)
                HStack(spacing: Tokens.Space.s) {
                    if let nation = draft.nation { FlagView(colours: nation.flagColours, layout: nation.flagLayout).frame(width: 24) }
                    Text(verbatim: "\(draft.creation.firstName) \(draft.creation.lastName)")
                        .font(Tokens.title(.subheadline))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
                Text(lang.t("plr.create.preview", lang.t("pos.\(draft.creation.position.rawValue)"), draft.creation.heightCm))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
            }
            .frame(width: 150)
        }
    }

    private var figureAppearance: Appearance {
        var look = draft.creation.appearance
        look.heightCm = draft.creation.heightCm
        return look
    }

    private func nextButton(_ step: PlayerDraft.Step) -> some View {
        Button(lang.t("plr.create.next")) {
            model.audio.play(.uiTap)
            draft.step = step
        }
        .buttonStyle(PrimaryButtonStyle(compact: true))
        .disabled(!draft.hasName)
        .accessibilityIdentifier("plr.create.next")
    }

    // MARK: Steps

    @ViewBuilder
    private var identity: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("plr.create.name"))
                HStack(spacing: Tokens.Space.m) {
                    field("plr.create.firstName", text: $draft.creation.firstName, identifier: "plr.create.firstName")
                    field("plr.create.lastName", text: $draft.creation.lastName, identifier: "plr.create.lastName")
                    Button {
                        model.audio.play(.uiToggle)
                        draft.suggestName()
                    } label: {
                        Image(systemName: "dice.fill")
                            .font(.headline)
                            .foregroundStyle(Tokens.text)
                            .frame(width: 44, height: 44)
                            .background(Tokens.surfaceStrong, in: Circle())
                            .contentShape(Circle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(lang.t("plr.create.suggest"))
                }
                if !draft.hasName {
                    Text(lang.t("plr.create.name.missing"))
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.negative)
                }
            }
        }
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("plr.create.nation"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 132), spacing: Tokens.Space.s)], spacing: Tokens.Space.s) {
                    ForEach(draft.world.nations) { nation in
                        tile(selected: nation.id == draft.creation.nationID, identifier: "plr.create.nation.\(nation.id)") {
                            draft.creation.nationID = nation.id
                        } label: {
                            HStack(spacing: Tokens.Space.s) {
                                FlagView(colours: nation.flagColours, layout: nation.flagLayout).frame(width: 28)
                                Text(verbatim: nation.name)
                                    .font(Tokens.body(.footnote, weight: .semibold))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            }
        }
        nextButton(.looks)
    }

    @ViewBuilder
    private var looks: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("plr.create.skin"))
                swatches(Textures.skinTones, selection: $draft.creation.appearance.skinTone, label: "plr.create.skin", identifier: "plr.create.skin")
                SectionHeader(text: lang.t("plr.create.hairStyle"))
                ChoiceBar(options: (0..<6).map { ($0, lang.t("plr.create.hair.\($0)")) }, selection: $draft.creation.appearance.hairStyle,
                          identifier: "plr.create.hair")
                SectionHeader(text: lang.t("plr.create.hairColour"))
                swatches(Textures.hairColours, selection: $draft.creation.appearance.hairColour, label: "plr.create.hairColour",
                         identifier: "plr.create.hairColour")
                SectionHeader(text: lang.t("plr.create.build"))
                ChoiceBar(options: (0..<3).map { ($0, lang.t("plr.create.build.\($0)")) }, selection: $draft.creation.appearance.build,
                          identifier: "plr.create.build")
                SettingRow(title: lang.t("plr.create.height"), detail: lang.t("plr.create.height.value", draft.creation.heightCm)) {
                    Slider(value: Binding(get: { Double(draft.creation.heightCm) }, set: { draft.creation.heightCm = Int($0.rounded()) }),
                           in: 160...205, step: 1)
                        .tint(Tokens.orange)
                        .frame(maxWidth: 260)
                        .accessibilityLabel(lang.t("plr.create.height"))
                        .accessibilityValue(lang.t("plr.create.height.value", draft.creation.heightCm))
                        .accessibilityIdentifier("plr.create.height")
                }
            }
        }
        nextButton(.football)
    }

    @ViewBuilder
    private var football: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SettingRow(title: lang.t("plr.create.foot")) {
                    ChoiceBar(options: Foot.allCases.map { ($0, lang.t("plr.foot.\($0.rawValue)")) }, selection: $draft.creation.foot,
                              identifier: "plr.create.foot")
                }
                SettingRow(title: lang.t("plr.create.number")) {
                    Stepper(value: $draft.creation.shirtNumber, in: 1...99) {
                        Text(verbatim: "\(draft.creation.shirtNumber)")
                            .font(Tokens.number(.title3, weight: .heavy))
                            .foregroundStyle(Tokens.text)
                    }
                    .fixedSize()
                    .accessibilityLabel(lang.t("plr.create.number"))
                    .accessibilityIdentifier("plr.create.number")
                }
                SectionHeader(text: lang.t("plr.create.position"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 118), spacing: Tokens.Space.s)], spacing: Tokens.Space.s) {
                    ForEach(Position.allCases, id: \.self) { position in
                        tile(selected: position == draft.creation.position, identifier: "plr.create.position.\(position.rawValue)") {
                            draft.creation.position = position
                            // A starter pair made for another kind of player would be an odd first choice.
                            draft.creation.bootID = CareerBoots.starter(-1, position: position)
                        } label: {
                            VStack(alignment: .leading, spacing: 1) {
                                Text(lang.t("pos.\(position.rawValue)")).font(Tokens.number(.subheadline, weight: .heavy))
                                Text(lang.t("plr.position.\(position.rawValue)"))
                                    .font(Tokens.body(.caption2))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                            }
                            .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                }
            }
        }
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("plr.create.archetype"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: Tokens.Space.s)], spacing: Tokens.Space.s) {
                    ForEach(PlayerArchetype.allCases, id: \.self) { archetype in
                        tile(selected: archetype == draft.creation.archetype, identifier: "plr.create.archetype.\(archetype.rawValue)") {
                            draft.creation.archetype = archetype
                        } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(lang.t(archetype.nameKey)).font(Tokens.body(.subheadline, weight: .bold))
                                Text(lang.t(archetype.descriptionKey))
                                    .font(Tokens.body(.caption))
                                    .fixedSize(horizontal: false, vertical: true)
                                    .multilineTextAlignment(.leading)
                            }
                            .frame(maxWidth: .infinity, minHeight: 58, alignment: .topLeading)
                        }
                    }
                }
            }
        }
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("plr.create.boots"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 170), spacing: Tokens.Space.s)], spacing: Tokens.Space.s) {
                    ForEach(PlayerCreation.starterBoots) { boot in
                        tile(selected: boot.id == draft.creation.bootID, identifier: "plr.create.boot.\(boot.id)") {
                            draft.creation.bootID = boot.id
                        } label: {
                            HStack(spacing: Tokens.Space.s) {
                                BootView(model: boot).frame(width: 46)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(verbatim: boot.name).font(Tokens.body(.subheadline, weight: .bold))
                                    Text(lang.t("pf.family.\(boot.family.rawValue)")).font(Tokens.body(.caption2))
                                    BootEffectsList(effects: boot.effects, compact: true)
                                }
                                Spacer(minLength: 0)
                            }
                        }
                    }
                }
            }
        }
        nextButton(.start)
    }

    @ViewBuilder
    private var start: some View {
        if let career = draft.trialCareer {
            trialOutcome(career)
        } else {
            Card {
                VStack(alignment: .leading, spacing: Tokens.Space.m) {
                    SectionHeader(text: lang.t("plr.create.league"))
                    Text(lang.t("plr.create.league.detail"))
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 190), spacing: Tokens.Space.s)], spacing: Tokens.Space.s) {
                        ForEach(draft.world.leagues) { league in
                            tile(selected: league.id == draft.league, identifier: "plr.create.league.\(league.id)") {
                                draft.league = league.id
                            } label: {
                                HStack(spacing: Tokens.Space.s) {
                                    if let nation = draft.world.nation(league.nationID) {
                                        FlagView(colours: nation.flagColours, layout: nation.flagLayout).frame(width: 28)
                                    }
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(verbatim: league.name).font(Tokens.body(.subheadline, weight: .bold)).lineLimit(1)
                                        Text(verbatim: league.divisionNames.last ?? "").font(Tokens.body(.caption2)).lineLimit(1)
                                    }
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }
                }
            }
            Card {
                VStack(alignment: .leading, spacing: Tokens.Space.m) {
                    SectionHeader(text: lang.t("plr.create.start"))
                    HStack(alignment: .top, spacing: Tokens.Space.l) {
                        startChoice(icon: "graduationcap.fill", title: "plr.create.academy", detail: "plr.create.academy.detail") {
                            Button(lang.t("plr.create.academy.go")) { joinAcademy() }
                                .buttonStyle(SecondaryButtonStyle(compact: true))
                                .disabled(!draft.hasName || starting)
                                .accessibilityIdentifier("plr.create")
                        }
                        startChoice(icon: "sportscourt.fill", title: "plr.create.trial", detail: "plr.create.trial.detail") {
                            Button(lang.t("plr.create.trial.go")) { playTrial() }
                                .buttonStyle(PrimaryButtonStyle(compact: true))
                                .disabled(!draft.hasName || starting)
                                .accessibilityIdentifier("plr.trial")
                        }
                    }
                    if starting { ProgressView().tint(Tokens.orange) }
                }
            }
        }
    }

    private func trialOutcome(_ career: PlayerCareer) -> some View {
        let tier = PlayerCareer.trialTier(draft.trialRating)
        return Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("plr.trial.result"))
                HStack(spacing: Tokens.Space.l) {
                    if let rating = draft.trialRating {
                        VStack(spacing: 0) {
                            Text(verbatim: String(format: "%.1f", rating))
                                .font(Tokens.display(44))
                                .foregroundStyle(Tokens.brandGradient)
                            Text(lang.t("plr.rating"))
                                .font(Tokens.body(.caption, weight: .semibold))
                                .foregroundStyle(Tokens.textSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                        Text(lang.t(draft.trialRating == nil ? "plr.trial.unrated" : "plr.trial.tier.\(tier)"))
                            .font(Tokens.body(.body, weight: .semibold))
                            .foregroundStyle(Tokens.text)
                            .fixedSize(horizontal: false, vertical: true)
                        if let club = career.club {
                            HStack(spacing: Tokens.Space.s) {
                                CrestView(crest: club.crest).frame(width: 36, height: 36)
                                Text(lang.t("plr.trial.club", club.name))
                                    .font(Tokens.body(.subheadline))
                                    .foregroundStyle(Tokens.textSecondary)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                }
                Button(lang.t("plr.trial.sign")) { open(career) }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("plr.create")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    // MARK: Pieces

    private func field(_ key: String, text: Binding<String>, identifier: String) -> some View {
        TextField(lang.t(key), text: text)
            .textFieldStyle(.plain)
            .font(Tokens.body(.body, weight: .semibold))
            .foregroundStyle(Tokens.text)
            .autocorrectionDisabled()
            .padding(.horizontal, Tokens.Space.m)
            .frame(minHeight: 44)
            .background(Tokens.surfaceStrong, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(Tokens.stroke))
            .accessibilityLabel(lang.t(key))
            .accessibilityIdentifier(identifier)
    }

    private func tile<Label: View>(selected: Bool, identifier: String, action: @escaping () -> Void,
                                   @ViewBuilder label: () -> Label) -> some View {
        Button {
            guard !selected else { return }
            model.audio.play(.uiToggle)
            model.haptics.play(.selection)
            action()
        } label: {
            label()
                .foregroundStyle(Tokens.text)
                .padding(Tokens.Space.s)
                .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                .background(selected ? Tokens.amber.opacity(0.16) : Tokens.surfaceStrong,
                            in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                    .strokeBorder(selected ? Tokens.accent : Tokens.stroke, lineWidth: selected ? 2 : 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }

    private func swatches(_ colours: [UInt32], selection: Binding<Int>, label: String, identifier: String) -> some View {
        HStack(spacing: Tokens.Space.s) {
            ForEach(Array(colours.enumerated()), id: \.offset) { index, colour in
                let selected = selection.wrappedValue == index
                Button {
                    model.audio.play(.uiToggle)
                    selection.wrappedValue = index
                } label: {
                    Circle()
                        .fill(Color(hex: colour))
                        .frame(width: 32, height: 32)
                        .overlay(Circle().strokeBorder(selected ? Tokens.accent : Tokens.stroke, lineWidth: selected ? 3 : 1))
                        .overlay {
                            // A tick as well as the ring, so the choice does not rest on colour alone.
                            if selected { Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Color(RGB(colour).contrasting)) }
                        }
                        .frame(width: 44, height: 44)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: "\(lang.t(label)) \(index + 1)"))
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("\(identifier).\(index)")
            }
        }
    }

    private func startChoice<Action: View>(icon: String, title: String, detail: String, @ViewBuilder action: () -> Action) -> some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            Label(lang.t(title), systemImage: icon)
                .font(Tokens.title(.headline))
                .foregroundStyle(Tokens.text)
            Text(lang.t(detail))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            action()
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
    }

    // MARK: Starting

    private func playTrial() {
        var setup = PlayerCareer.trialSetup(draft.cleaned, seed: draft.seed, league: draft.league, world: draft.world)
        guard !setup.controllers.isEmpty else { return }
        let data = settings.data
        setup.controllers[0].passAssist = data.passAssist
        setup.controllers[0].shotAssist = data.shotAssist
        setup.controllers[0].twoButton = data.twoButton
        setup.competition = lang.t("plr.create.trial")
        model.audio.play(.uiConfirm)
        model.play(setup, context: .trial)
    }

    /// Straight into the academy. Building the career sets up a whole season, so it is done away from the main thread.
    private func joinAcademy() {
        guard !starting else { return }
        starting = true
        model.audio.play(.uiConfirm)
        let creation = draft.cleaned, seed = draft.seed, league = draft.league, world = draft.world
        Task.detached(priority: .userInitiated) {
            let career = PlayerCareer.start(creation, seed: seed, league: league, world: world)
            await MainActor.run { open(career) }
        }
    }

    private func open(_ career: PlayerCareer) {
        let session = PlayerSession(career: career, slot: draft.slot, model: model)
        session.save()
        model.playerSession = session
        model.playerDraft = nil
    }
}
