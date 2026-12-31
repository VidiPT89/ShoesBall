import SwiftUI

/// Starting a career: the manager's name, then a club to take over or one to found.
struct NewManagerCareerView: View {
    let slot: Int
    let onCancel: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private enum Mode: Hashable { case pick, create }

    @State private var managerName = ""
    @State private var mode = Mode.pick
    @State private var league = 0
    @State private var division = 0
    @State private var chosenClub = -1
    // The club to found.
    @State private var clubName = ""
    @State private var shortName = ""
    @State private var stadiumName = ""
    @State private var homeKit = Kit()
    @State private var awayKit = Kit(pattern: .plain, primary: RGB(0xF7F3EA), secondary: RGB(0x0A0A0F), shorts: RGB(0x0A0A0F), socks: RGB(0xF7F3EA))
    @State private var crest = Crest()

    private var trimmedManager: String { managerName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedClub: String { clubName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedShort: String { shortName.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var trimmedStadium: String { stadiumName.trimmingCharacters(in: .whitespacesAndNewlines) }

    private var canStart: Bool {
        guard !trimmedManager.isEmpty, model.managerShelf.workingSlot == nil else { return false }
        switch mode {
        case .pick: return chosenClub >= 0
        case .create: return !trimmedClub.isEmpty && trimmedShort.count >= 2 && !trimmedStadium.isEmpty
        }
    }

    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: 0) {
                header
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Space.l) {
                        if model.managerShelf.problem == .startFailed {
                            EmptyStateCard(icon: "exclamationmark.triangle.fill", text: lang.t("mgr.saves.problem.start"))
                        }
                        Card {
                            SettingRow(title: lang.t("mgr.new.manager"), detail: lang.t("mgr.new.manager.detail")) {
                                field(lang.t("mgr.new.manager"), text: $managerName, identifier: "mgr.new.name")
                            }
                        }
                        ChoiceBar(options: [(Mode.pick, lang.t("mgr.new.mode.pick")), (Mode.create, lang.t("mgr.new.mode.create"))],
                                  selection: $mode, identifier: "mgr.new.mode")
                        if let world = model.world {
                            switch mode {
                            case .pick: pick(world)
                            case .create: create(world)
                            }
                        }
                    }
                    .padding(.horizontal, Tokens.Space.xl)
                    .padding(.bottom, Tokens.Space.xl)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
                }
            }
            if model.managerShelf.workingSlot != nil {
                Tokens.scrim.ignoresSafeArea()
                VStack(spacing: Tokens.Space.m) {
                    ProgressView().controlSize(.large).tint(Tokens.orange)
                    Text(lang.t("mgr.new.building"))
                        .font(Tokens.body(.subheadline, weight: .semibold))
                        .foregroundStyle(Tokens.warmWhite)
                }
            }
        }
    }

    private var header: some View {
        HStack(spacing: Tokens.Space.m) {
            IconButton(icon: "chevron.left", label: lang.t("common.back")) {
                model.audio.play(.uiBack)
                onCancel()
            }
            .keyboardShortcut(.cancelAction)
            .accessibilityIdentifier("back")
            Text(lang.t("mgr.new.title"))
                .font(Tokens.title(.title))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Tokens.Space.m)
            Button(lang.t("mgr.new.start")) { start() }
                .buttonStyle(PrimaryButtonStyle())
                .disabled(!canStart)
                .accessibilityIdentifier("mgr.new")
        }
        .padding(.horizontal, Tokens.Space.xl)
        .padding(.vertical, Tokens.Space.m)
    }

    private func field(_ title: String, text: Binding<String>, identifier: String) -> some View {
        TextField(title, text: text)
            .textFieldStyle(.plain)
            .font(Tokens.body(.body, weight: .semibold))
            .foregroundStyle(Tokens.text)
            .padding(.horizontal, Tokens.Space.m)
            .frame(minWidth: 180, maxWidth: 280, minHeight: 44)
            .background(Tokens.surfaceStrong, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
            .autocorrectionDisabled()
            .accessibilityLabel(title)
            .accessibilityIdentifier(identifier)
    }

    // MARK: Taking over a club

    /// What the board of a club of this standing asks for, in the words of the club list.
    private func expectation(of club: Club, in world: World) -> String {
        let ranked = world.clubs(inLeague: club.league, division: club.division).sorted { ($0.reputation, -$0.id) > ($1.reputation, -$1.id) }
        let rank = (ranked.firstIndex { $0.id == club.id } ?? 6) + 1
        let target = clamp(rank + 1, 1, World.clubsPerDivision - 2)
        if rank == 1 { return lang.t("mgr.new.expect.title") }
        if club.division == 1 && target <= 2 { return lang.t("mgr.new.expect.promotion") }
        if club.division == 0 && target >= World.clubsPerDivision - 2 { return lang.t("mgr.new.expect.survive") }
        return lang.t("mgr.new.expect.top", target)
    }

    @ViewBuilder
    private func pick(_ world: World) -> some View {
        ScrollView(.horizontal, showsIndicators: false) {
            ChoiceBar(options: world.leagues.map { ($0.id, $0.name) }, selection: $league, identifier: "mgr.new.league")
        }
        if world.leagues.indices.contains(league) {
            ChoiceBar(options: world.leagues[league].divisionNames.enumerated().map { ($0.offset, $0.element) }, selection: $division,
                      identifier: "mgr.new.division")
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 240), spacing: Tokens.Space.m)], spacing: Tokens.Space.m) {
            ForEach(world.clubs(inLeague: league, division: division)) { club in
                let selected = club.id == chosenClub
                Button {
                    model.audio.play(.uiToggle)
                    chosenClub = club.id
                } label: {
                    HStack(spacing: Tokens.Space.m) {
                        CrestView(crest: club.crest).frame(width: 48, height: 48)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(verbatim: club.name)
                                .font(Tokens.body(.subheadline, weight: .bold))
                                .foregroundStyle(Tokens.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            RatingStars(rating: TeamInfo.rating(world.matchTeam(for: club.id).starters))
                            Text(lang.t("mgr.new.budget", lang.money(club.transferBudget)))
                                .font(Tokens.body(.caption2))
                                .foregroundStyle(Tokens.textSecondary)
                            Text(expectation(of: club, in: world))
                                .font(Tokens.body(.caption2, weight: .semibold))
                                .foregroundStyle(Tokens.accent)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        Spacer(minLength: 0)
                        if selected {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Tokens.accent)
                        }
                    }
                    .padding(Tokens.Space.m)
                    .frame(minHeight: 88)
                    .background(selected ? Tokens.amber.opacity(0.18) : Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(selected ? Tokens.amber : Tokens.stroke))
                    .contentShape(Rectangle())
                }
                .buttonStyle(TileButtonStyle())
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("mgr.new.club.\(club.id)")
            }
        }
    }

    // MARK: Founding a club

    @ViewBuilder
    private func create(_ world: World) -> some View {
        Text(lang.t("mgr.new.create.intro"))
            .font(Tokens.body(.subheadline))
            .foregroundStyle(Tokens.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
        Card {
            VStack(spacing: 0) {
                SettingRow(title: lang.t("mgr.new.club.name")) {
                    field(lang.t("mgr.new.club.name"), text: $clubName, identifier: "mgr.new.club.name")
                }
                Divider().overlay(Tokens.stroke)
                SettingRow(title: lang.t("mgr.new.club.short"), detail: lang.t("mgr.new.club.short.detail")) {
                    field(lang.t("mgr.new.club.short"), text: $shortName, identifier: "mgr.new.club.short")
                        .onChange(of: shortName) { _, value in
                            if value.count > 4 { shortName = String(value.prefix(4)) }
                        }
                }
                Divider().overlay(Tokens.stroke)
                SettingRow(title: lang.t("mgr.new.club.stadium")) {
                    field(lang.t("mgr.new.club.stadium"), text: $stadiumName, identifier: "mgr.new.club.stadium")
                }
                Divider().overlay(Tokens.stroke)
                SettingRow(title: lang.t("mgr.new.club.league"), detail: lang.t("mgr.new.club.league.detail")) {
                    ScrollView(.horizontal, showsIndicators: false) {
                        ChoiceBar(options: world.leagues.map { ($0.id, $0.name) }, selection: $league)
                    }
                    .frame(maxWidth: 420)
                }
            }
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 330), spacing: Tokens.Space.l, alignment: .top)], spacing: Tokens.Space.l) {
            kitEditor(title: lang.t("quick.kit.home"), kit: $homeKit)
            kitEditor(title: lang.t("quick.kit.away"), kit: $awayKit)
            crestEditor
        }
    }

    private func kitEditor(title: String, kit: Binding<Kit>) -> some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                HStack(spacing: Tokens.Space.m) {
                    KitView(kit: kit.wrappedValue).frame(width: 64, height: 64)
                    SectionHeader(text: title)
                }
                ScrollView(.horizontal, showsIndicators: false) {
                    ChoiceBar(options: KitPattern.allCases.map { ($0, lang.t("mgr.new.kit.pattern." + $0.rawValue)) }, selection: kit.pattern)
                }
                SwatchPicker(label: lang.t("mgr.new.colour.primary"), selection: Binding(get: { kit.wrappedValue.primary }, set: {
                    kit.wrappedValue.primary = $0
                    kit.wrappedValue.socks = $0
                }))
                SwatchPicker(label: lang.t("mgr.new.colour.secondary"), selection: Binding(get: { kit.wrappedValue.secondary }, set: {
                    kit.wrappedValue.secondary = $0
                    kit.wrappedValue.shorts = $0
                }))
            }
        }
    }

    private var crestEditor: some View {
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                HStack(spacing: Tokens.Space.m) {
                    CrestView(crest: crest).frame(width: 64, height: 64)
                    SectionHeader(text: lang.t("mgr.new.crest"))
                }
                crestStep(lang.t("mgr.new.crest.shape"), value: $crest.shape, count: Crest.shapeCount)
                crestStep(lang.t("mgr.new.crest.division"), value: $crest.division, count: Crest.divisionCount)
                crestStep(lang.t("mgr.new.crest.symbol"), value: $crest.symbol, count: Crest.symbolCount)
                SwatchPicker(label: lang.t("mgr.new.colour.primary"), selection: $crest.primary)
                SwatchPicker(label: lang.t("mgr.new.colour.secondary"), selection: $crest.secondary)
                SwatchPicker(label: lang.t("mgr.new.colour.accent"), selection: $crest.accent)
            }
        }
    }

    private func crestStep(_ label: String, value: Binding<Int>, count: Int) -> some View {
        HStack {
            Text(label)
                .font(Tokens.body(.subheadline, weight: .semibold))
                .foregroundStyle(Tokens.text)
            Spacer(minLength: Tokens.Space.s)
            StepField(label: label, text: "\(value.wrappedValue + 1) / \(count)") { step in
                value.wrappedValue = (value.wrappedValue + step + count) % count
            }
        }
    }

    private func start() {
        guard canStart else { return }
        model.audio.play(.uiConfirm)
        let name = trimmedManager
        let seed = UInt64.random(in: 1...UInt64.max / 2)
        switch mode {
        case .pick:
            let club = chosenClub
            model.managerShelf.create(slot: slot, model: model) {
                ManagerCareer.start(managerName: name, clubID: club, seed: seed)
            }
        case .create:
            let club = trimmedClub, short = trimmedShort, stadium = trimmedStadium
            let home = homeKit, away = awayKit, badge = crest, country = league
            model.managerShelf.create(slot: slot, model: model) {
                ManagerCareer.startWithNewClub(managerName: name, clubName: club, shortName: short, kit: home, awayKit: away, crest: badge,
                                               stadiumName: stadium, leagueIndex: country, seed: seed)
            }
        }
    }
}
