import SwiftUI

// MARK: - Club

/// Names, both kits and the crest of a club, each with a drawing that follows every change.
struct EditorClubForm: View {
    @Binding var draft: ClubDraft
    let original: Club
    @Environment(LanguageManager.self) private var lang
    @State private var kitSide = "home"

    private var kit: Binding<Kit> { kitSide == "home" ? $draft.homeKit : $draft.awayKit }

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Space.l) {
            VStack(spacing: Tokens.Space.l) {
                names
                kits
            }
            crest
        }
    }

    private var names: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("lk.editor.names"))
                EditorField(title: lang.t("lk.editor.name"), text: $draft.name,
                            issue: EditorRules.nameIssue(draft.name, original: original.name, lang: lang), identifier: "lk.editor.name")
                // The short name goes on scoreboards: capitals only, and never longer than fits there.
                EditorField(title: lang.t("lk.editor.shortName"),
                            text: Binding(get: { draft.shortName },
                                          set: { draft.shortName = String($0.uppercased().prefix(EditorRules.shortNameLength.upperBound)) }),
                            issue: EditorRules.shortNameIssue(draft.shortName, original: original.shortName, lang: lang),
                            identifier: "lk.editor.shortName")
            }
        }
    }

    private var kits: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("lk.editor.kits"))
                ChoiceBar(options: [("home", lang.t("quick.kit.home")), ("away", lang.t("quick.kit.away"))], selection: $kitSide, identifier: "lk.editor.kit")
                HStack(alignment: .bottom, spacing: Tokens.Space.xl) {
                    KitView(kit: kit.wrappedValue).frame(width: 104, height: 104)
                    PlayerFigureView(appearance: Appearance(), kit: kit.wrappedValue).frame(width: 60, height: 140)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(lang.t("lk.editor.kit.preview"))
                .accessibilityAddTraits(.isImage)
                Text(lang.t("lk.editor.pattern"))
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.textSecondary)
                ScrollView(.horizontal, showsIndicators: false) {
                    ChoiceBar(options: KitPattern.allCases.map { ($0, lang.t("lk.kit.\($0.rawValue)")) }, selection: kit.pattern, identifier: "lk.editor.pattern")
                }
                ColourSlots(slots: [ColourSlot(id: "primary", label: lang.t("lk.kit.colour.primary"), colour: kit.primary),
                                    ColourSlot(id: "secondary", label: lang.t("lk.kit.colour.secondary"), colour: kit.secondary),
                                    ColourSlot(id: "shorts", label: lang.t("lk.kit.colour.shorts"), colour: kit.shorts),
                                    ColourSlot(id: "socks", label: lang.t("lk.kit.colour.socks"), colour: kit.socks)],
                            identifier: "lk.editor.kit.colour")
                if draft.homeKit.clashes(with: draft.awayKit) {
                    Label(lang.t("lk.editor.kitClash"), systemImage: "exclamationmark.triangle.fill")
                        .font(Tokens.body(.caption, weight: .semibold))
                        .foregroundStyle(Tokens.accent)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var crest: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("lk.editor.crest"))
                CrestView(crest: draft.crest)
                    .frame(width: 112, height: 112)
                    .frame(maxWidth: .infinity)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(lang.t("lk.editor.crest.preview"))
                    .accessibilityAddTraits(.isImage)
                OptionRow(title: lang.t("lk.crest.shape")) {
                    ForEach(0..<Crest.shapeCount, id: \.self) { index in
                        OptionTile(selected: draft.crest.shape == index, label: lang.t("lk.crest.shape.\(index)"), identifier: "lk.editor.shape.\(index)") {
                            draft.crest.shape = index
                        } content: {
                            CrestView(crest: varied { $0.shape = index })
                        }
                    }
                }
                OptionRow(title: lang.t("lk.crest.division")) {
                    ForEach(0..<Crest.divisionCount, id: \.self) { index in
                        OptionTile(selected: draft.crest.division == index, label: lang.t("lk.crest.division.\(index)"), identifier: "lk.editor.division.\(index)") {
                            draft.crest.division = index
                        } content: {
                            CrestView(crest: varied { $0.division = index })
                        }
                    }
                }
                OptionRow(title: lang.t("lk.crest.symbol")) {
                    ForEach(0..<Crest.symbolCount, id: \.self) { index in
                        OptionTile(selected: draft.crest.symbol == index, label: lang.t("lk.crest.symbol.\(index)"), identifier: "lk.editor.symbol.\(index)") {
                            draft.crest.symbol = index
                        } content: {
                            CrestView(crest: varied { $0.symbol = index })
                        }
                    }
                }
                ColourSlots(slots: [ColourSlot(id: "primary", label: lang.t("lk.crest.colour.field"), colour: $draft.crest.primary),
                                    ColourSlot(id: "secondary", label: lang.t("lk.crest.colour.division"), colour: $draft.crest.secondary),
                                    ColourSlot(id: "accent", label: lang.t("lk.crest.colour.symbol"), colour: $draft.crest.accent)],
                            identifier: "lk.editor.crest.colour")
            }
        }
    }

    /// The crest being edited with one layer swapped, so each tile shows what choosing it would give.
    private func varied(_ change: (inout Crest) -> Void) -> Crest {
        var crest = draft.crest
        change(&crest)
        return crest
    }
}

// MARK: - Player

/// Name, shirt number and looks of one footballer, beside a figure that follows every change.
struct EditorPlayerForm: View {
    @Binding var draft: PlayerDraft
    let original: Player
    let squad: [Player]
    /// The club's home kit, for the figure.
    let kit: Kit
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Space.l) {
            identity
            looks
        }
    }

    private var identity: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("lk.editor.identity"))
                HStack(alignment: .top, spacing: Tokens.Space.l) {
                    PlayerFigureView(appearance: draft.appearance, kit: kit, number: Int(draft.number))
                        .frame(width: 96, height: 230)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(lang.t("lk.editor.figure.preview"))
                        .accessibilityAddTraits(.isImage)
                    VStack(alignment: .leading, spacing: Tokens.Space.m) {
                        EditorField(title: lang.t("lk.editor.firstName"), text: $draft.firstName,
                                    issue: EditorRules.nameIssue(draft.firstName, original: original.firstName, lang: lang), identifier: "lk.editor.firstName")
                        EditorField(title: lang.t("lk.editor.lastName"), text: $draft.lastName,
                                    issue: EditorRules.nameIssue(draft.lastName, original: original.lastName, lang: lang), identifier: "lk.editor.lastName")
                        HStack(alignment: .top, spacing: Tokens.Space.m) {
                            EditorField(title: lang.t("lk.editor.number"),
                                        text: Binding(get: { draft.number }, set: { draft.number = String($0.filter(\.isNumber).prefix(2)) }),
                                        issue: EditorRules.numberIssue(draft.number, player: original, squad: squad, lang: lang),
                                        identifier: "lk.editor.number", numeric: true)
                            Stepper("", value: Binding(get: { Int(draft.number) ?? original.number }, set: { draft.number = String($0) }), in: EditorRules.numbers)
                                .labelsHidden()
                                .frame(minHeight: 44)
                                // Level with the field rather than with its caption.
                                .padding(.top, 20)
                                .accessibilityLabel(lang.t("lk.editor.number"))
                                .accessibilityIdentifier("lk.editor.number.stepper")
                        }
                    }
                }
            }
        }
    }

    private var looks: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("lk.editor.looks"))
                OptionRow(title: lang.t("lk.editor.skin")) {
                    ForEach(Textures.skinTones.indices, id: \.self) { index in
                        OptionTile(selected: draft.appearance.skinTone == index, label: lang.t("lk.editor.tone", index + 1), identifier: "lk.editor.skin.\(index)") {
                            draft.appearance.skinTone = index
                        } content: {
                            Circle().fill(Color(hex: Textures.skinTones[index])).overlay(Circle().strokeBorder(Tokens.outline))
                        }
                    }
                }
                OptionRow(title: lang.t("lk.editor.hairStyle")) {
                    ForEach(0..<Textures.hair.count, id: \.self) { index in
                        OptionTile(selected: draft.appearance.hairStyle == index, label: lang.t("lk.hair.\(index)"), identifier: "lk.editor.hair.\(index)") {
                            draft.appearance.hairStyle = index
                        } content: {
                            PlayerFigureView(appearance: styled(index), kit: kit, portrait: true)
                        }
                    }
                }
                OptionRow(title: lang.t("lk.editor.hairColour")) {
                    ForEach(Textures.hairColours.indices, id: \.self) { index in
                        OptionTile(selected: draft.appearance.hairColour == index, label: lang.t("lk.editor.tone", index + 1), identifier: "lk.editor.hairColour.\(index)") {
                            draft.appearance.hairColour = index
                        } content: {
                            Circle().fill(Color(hex: Textures.hairColours[index])).overlay(Circle().strokeBorder(Tokens.outline))
                        }
                    }
                }
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(lang.t("lk.editor.height"))
                            .font(Tokens.body(.caption, weight: .semibold))
                            .foregroundStyle(Tokens.textSecondary)
                        Spacer()
                        Text(lang.t("lk.editor.height.value", draft.appearance.heightCm))
                            .font(Tokens.number(.subheadline))
                            .foregroundStyle(Tokens.text)
                    }
                    Slider(value: Binding(get: { Double(draft.appearance.heightCm) }, set: { draft.appearance.heightCm = Int($0.rounded()) }),
                           in: 160...205, step: 1)
                        .tint(Tokens.orange)
                        .frame(minHeight: 44)
                        .accessibilityLabel(lang.t("lk.editor.height"))
                        .accessibilityValue(lang.t("lk.editor.height.value", draft.appearance.heightCm))
                        .accessibilityIdentifier("lk.editor.height")
                }
                Text(lang.t("lk.editor.build"))
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.textSecondary)
                ChoiceBar(options: (0..<3).map { ($0, lang.t("lk.build.\($0)")) }, selection: $draft.appearance.build, identifier: "lk.editor.build")
            }
        }
    }

    private func styled(_ hairStyle: Int) -> Appearance {
        var look = draft.appearance
        look.hairStyle = hairStyle
        return look
    }
}
