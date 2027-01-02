import SwiftUI

/// Pick two sides and the conditions, and play.
struct QuickMatchView: View {
    /// Skips the match and goes straight to the kicks from the spot.
    var shootoutOnly = false
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    @Environment(LanguageManager.self) private var lang
    @Environment(Router.self) private var router
    @State private var national = false
    @State private var home = -1
    @State private var away = -1
    @State private var side: Int? = 0
    @State private var weather: Weather = .clear
    /// 0 the home side's own ground, 1 a small ground, 2 a great arena.
    @State private var ground = 0
    @State private var time: TimeOfDay = .night
    @State private var knockout = false
    @State private var picking: Int?
    @State private var awayInAwayKit = false
    @State private var homeInAwayKit = false
    @State private var halfMinutes = 6
    @State private var difficulty: Difficulty = .professional
    @State private var referee: RefereeProfile = .balanced
    @State private var injuries = true
    @State private var offside = true
    @State private var neutralBoots = false
    @State private var twoPlayers = false
    @State private var loaded = false

    var body: some View {
        ScreenScaffold(title: lang.t(shootoutOnly ? "menu.shootout" : "menu.quickMatch"), trailing: {
            Button(lang.t("quick.play")) { start() }
                .buttonStyle(PrimaryButtonStyle())
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("quick.play")
        }) {
            if let world = model.world {
                VStack(spacing: Tokens.Space.l) {
                    ChoiceBar(options: [(false, lang.t("quick.clubs")), (true, lang.t("quick.nations"))], selection: $national, identifier: "quick.kind")
                    HStack(spacing: Tokens.Space.l) {
                        teamCard(world, team: 0)
                        Text(verbatim: "VS")
                            .font(Tokens.display(28))
                            .foregroundStyle(Tokens.textFaint)
                        teamCard(world, team: 1)
                    }
                    Card {
                        VStack(spacing: 0) {
                            SettingRow(title: lang.t("quick.side")) {
                                ChoiceBar(options: [(Optional(0), lang.t("quick.side.home")), (Optional(1), lang.t("quick.side.away")), (Optional<Int>.none, lang.t("quick.side.watch"))],
                                          selection: $side, identifier: "quick.side")
                            }
                            if side != nil {
                                Divider().overlay(Tokens.stroke)
                                SettingRow(title: lang.t("quick.twoPlayers"), detail: lang.t("quick.twoPlayers.detail")) {
                                    Toggle("", isOn: $twoPlayers).labelsHidden().tint(Tokens.orange).accessibilityLabel(lang.t("quick.twoPlayers"))
                                        .disabled(!InputHub.controllerConnected)
                                }
                            }
                            if !shootoutOnly {
                                Divider().overlay(Tokens.stroke)
                                SettingRow(title: lang.t("settings.halfLength")) {
                                    ChoiceBar(options: SettingsData.halfLengths.map { ($0, lang.t("settings.minutes", $0)) }, selection: $halfMinutes)
                                }
                            }
                            Divider().overlay(Tokens.stroke)
                            SettingRow(title: lang.t("settings.difficulty")) {
                                Picker("", selection: $difficulty) {
                                    ForEach(Difficulty.allCases, id: \.self) { Text(lang.t("difficulty.\($0.rawValue)")).tag($0) }
                                }
                                .labelsHidden()
                                .accessibilityLabel(lang.t("settings.difficulty"))
                            }
                            if !shootoutOnly {
                            Divider().overlay(Tokens.stroke)
                            SettingRow(title: lang.t("quick.referee"), detail: lang.t("quick.referee.detail")) {
                                ChoiceBar(options: RefereeProfile.allCases.map { ($0, lang.t("referee." + $0.rawValue)) }, selection: $referee)
                            }
                            Divider().overlay(Tokens.stroke)
                            SettingRow(title: lang.t("quick.stadium")) {
                                ChoiceBar(options: [(0, lang.t("quick.stadium.home")), (1, lang.t("quick.stadium.small")), (2, lang.t("quick.stadium.large"))],
                                          selection: $ground)
                            }
                            Divider().overlay(Tokens.stroke)
                            SettingRow(title: lang.t("quick.weather")) {
                                ChoiceBar(options: Weather.allCases.map { ($0, lang.t("weather." + $0.rawValue)) }, selection: $weather)
                            }
                            }
                            Divider().overlay(Tokens.stroke)
                            SettingRow(title: lang.t("quick.time")) {
                                ChoiceBar(options: TimeOfDay.allCases.map { ($0, lang.t("time." + $0.rawValue)) }, selection: $time)
                            }
                            if !shootoutOnly {
                            Divider().overlay(Tokens.stroke)
                            SettingRow(title: lang.t("quick.knockout"), detail: lang.t("quick.knockout.detail")) {
                                Toggle("", isOn: $knockout).labelsHidden().tint(Tokens.orange).accessibilityLabel(lang.t("quick.knockout"))
                            }
                            Divider().overlay(Tokens.stroke)
                            SettingRow(title: lang.t("quick.offside")) {
                                Toggle("", isOn: $offside).labelsHidden().tint(Tokens.orange).accessibilityLabel(lang.t("quick.offside"))
                            }
                            Divider().overlay(Tokens.stroke)
                            SettingRow(title: lang.t("quick.injuries")) {
                                Toggle("", isOn: $injuries).labelsHidden().tint(Tokens.orange).accessibilityLabel(lang.t("quick.injuries"))
                            }
                            Divider().overlay(Tokens.stroke)
                            SettingRow(title: lang.t("quick.neutralBoots"), detail: lang.t("quick.neutralBoots.detail")) {
                                Toggle("", isOn: $neutralBoots).labelsHidden().tint(Tokens.orange).accessibilityLabel(lang.t("quick.neutralBoots"))
                            }
                            }
                        }
                    }
                }
                .onAppear {
                    if home < 0 { reset(world) }
                    if !loaded {
                        loaded = true
                        halfMinutes = settings.data.halfMinutes
                        difficulty = settings.data.difficulty
                    }
                }
                .onChange(of: national) { _, _ in reset(world) }
                .sheet(item: Binding(get: { picking.map(PickerTarget.init) }, set: { picking = $0?.team })) { target in
                    TeamPicker(world: world, national: national, selected: target.team == 0 ? home : away) { id in
                        if target.team == 0 { home = id } else { away = id }
                        if home == away { reshuffle(world, keep: target.team) }
                        picking = nil
                    }
                    .environment(lang)
                    .environment(model)
                }
            }
        }
    }

    private struct PickerTarget: Identifiable {
        let team: Int
        var id: Int { team }
    }

    private func reset(_ world: World) {
        if national {
            home = world.nations[0].id
            away = world.nations[1].id
        } else {
            let top = world.clubs(inLeague: 0, division: 0)
            home = top[0].id
            away = top[1].id
        }
    }

    private func reshuffle(_ world: World, keep: Int) {
        let ids = national ? world.nations.map(\.id) : world.clubs.map(\.id)
        let other = ids.first { $0 != (keep == 0 ? home : away) } ?? ids[0]
        if keep == 0 { away = other } else { home = other }
    }

    private func teamCard(_ world: World, team: Int) -> some View {
        let id = team == 0 ? home : away
        var info = TeamInfo(world: world, id: id, national: national)
        if !national, team == 0 ? homeInAwayKit : awayInAwayKit, let club = world.club(id) { info.kit = club.awayKit }
        return Button {
            model.audio.play(.uiTap)
            picking = team
        } label: {
            VStack(spacing: Tokens.Space.s) {
                Text(lang.t(team == 0 ? "quick.home" : "quick.away"))
                    .font(Tokens.body(.caption, weight: .bold))
                    .foregroundStyle(Tokens.accent)
                HStack(spacing: Tokens.Space.m) {
                    info.emblem.frame(width: 64, height: 64)
                    KitView(kit: info.kit).frame(width: 52, height: 52)
                }
                Text(info.name)
                    .font(Tokens.title(.title3))
                    .foregroundStyle(Tokens.text)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                HStack(spacing: 6) {
                    Text(info.detail).lineLimit(1)
                    RatingStars(rating: info.rating)
                }
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
                Text(lang.t("quick.change"))
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.accent)
            }
            .frame(maxWidth: .infinity)
            .padding(Tokens.Space.l)
            .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(Tokens.stroke))
            .contentShape(Rectangle())
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityIdentifier(team == 0 ? "quick.home" : "quick.away")
        .overlay(alignment: .topTrailing) {
            if !national {
                Button {
                    model.audio.play(.uiToggle)
                    if team == 0 { homeInAwayKit.toggle() } else { awayInAwayKit.toggle() }
                } label: {
                    Label(lang.t((team == 0 ? homeInAwayKit : awayInAwayKit) ? "quick.kit.away" : "quick.kit.home"), systemImage: "tshirt.fill")
                        .font(Tokens.body(.caption, weight: .semibold))
                        .foregroundStyle(Tokens.text)
                        .padding(.horizontal, 10)
                        .frame(minHeight: 32)
                        .background(Tokens.surfaceStrong, in: Capsule())
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .padding(8)
            }
        }
    }

    private func start() {
        guard let world = model.world else { return }
        model.audio.play(.uiConfirm)
        var setup = QuickMatchView.setup(world: world, home: home, away: away, national: national, settings: settings.data, side: side,
                                         weather: weather, time: time, extraTime: knockout, seed: UInt64.random(in: 1...UInt64.max / 2))
        setup.rules.halfMinutes = halfMinutes
        setup.rules.injuries = injuries
        if ground == 1 { setup.stadium.capacity = 5_000; setup.stadium.atmosphere = 2 }
        if ground == 2 { setup.stadium.capacity = 68_000; setup.stadium.atmosphere = 5 }
        setup.rules.offside = offside
        setup.rules.neutralBoots = neutralBoots
        setup.difficulty = difficulty
        setup.referee = referee
        if !national {
            if homeInAwayKit, let club = world.club(home) { setup.home.kit = club.awayKit }
            if awayInAwayKit, let club = world.club(away) { setup.away.kit = club.awayKit }
            setup.home.keeperKit = World.keeperKit(avoiding: setup.home.kit)
            setup.away.keeperKit = World.keeperKit(avoiding: setup.away.kit)
        }
        if twoPlayers, InputHub.controllerConnected, let side, let first = setup.controllers.first {
            var second = first
            second.team = 1 - side
            setup.controllers.append(second)
        }
        if shootoutOnly {
            setup.scenario = MatchScenario(homeGoals: 0, awayGoals: 0, minute: 0, startWithShootout: true)
            setup.rules.shootout = true
        }
        model.play(setup, context: shootoutOnly ? .shootout : .quick)
    }

    /// Builds a friendly between two clubs or two national teams.
    static func setup(world: World, home: Int, away: Int, national: Bool = false, settings: SettingsData, side: Int?,
                      weather: Weather, time: TimeOfDay, extraTime: Bool, seed: UInt64) -> MatchSetup {
        var setup = MatchSetup()
        if national {
            setup.home = world.nationalTeam(nationID: home)
            setup.away = world.nationalTeam(nationID: away)
            if setup.home.kit.clashes(with: setup.away.kit) {
                let k = setup.away.kit
                setup.away.kit = Kit(pattern: k.pattern, primary: k.secondary, secondary: k.primary, shorts: k.primary, socks: k.secondary)
                setup.away.keeperKit = World.keeperKit(avoiding: setup.away.kit)
            }
            setup.stadium = Stadium(name: "", capacity: 48_000, atmosphere: 4)
        } else {
            let teams = world.matchTeams(home: home, away: away)
            setup.home = teams.home
            setup.away = teams.away
            setup.stadium = world.club(home)?.stadium ?? Stadium()
        }
        setup.rules.halfMinutes = settings.halfMinutes
        setup.rules.extraTime = extraTime
        setup.rules.shootout = extraTime
        setup.difficulty = settings.difficulty
        setup.weather = weather
        setup.timeOfDay = time
        setup.seed = seed
        if let side {
            setup.controllers = [ControllerSetup(team: side, lockedPlayerID: nil, passAssist: settings.passAssist, shotAssist: settings.shotAssist,
                                                 autoSwitch: settings.autoSwitch, twoButton: settings.twoButton)]
        }
        return setup
    }
}

/// What the menus need to show about a club or a national team.
struct TeamInfo {
    var name: String
    var detail: String
    var kit: Kit
    var rating: Double
    var emblem: AnyView

    init(world: World, id: Int, national: Bool) {
        if national, let nation = world.nation(id) {
            let team = world.nationalTeam(nationID: id)
            name = nation.name
            detail = nation.code
            kit = team.kit
            rating = TeamInfo.rating(team.starters)
            emblem = AnyView(FlagView(colours: nation.flagColours, layout: nation.flagLayout))
        } else if let club = world.club(id) {
            name = club.name
            let league = world.leagues.indices.contains(club.league) ? world.leagues[club.league] : nil
            detail = league.map { $0.divisionNames.indices.contains(club.division) ? $0.divisionNames[club.division] : $0.name } ?? ""
            kit = club.homeKit
            rating = TeamInfo.rating(world.matchTeam(for: id).starters)
            emblem = AnyView(CrestView(crest: club.crest))
        } else {
            name = ""
            detail = ""
            kit = Kit()
            rating = 0
            emblem = AnyView(EmptyView())
        }
    }

    static func rating(_ players: [Player]) -> Double {
        guard !players.isEmpty else { return 0 }
        return Double(players.map(\.overall).reduce(0, +)) / Double(players.count)
    }
}

/// Team strength as stars out of five, in halves.
struct RatingStars: View {
    let rating: Double

    var body: some View {
        let stars = clamp((rating - 44) / 8, 0.5, 5)
        HStack(spacing: 1) {
            ForEach(0..<5, id: \.self) { i in
                Image(systemName: stars >= Double(i) + 1 ? "star.fill" : (stars >= Double(i) + 0.5 ? "star.leadinghalf.filled" : "star"))
            }
        }
        .font(.caption2)
        .foregroundStyle(Tokens.amber)
        .accessibilityLabel(String(format: "%.1f", stars))
    }
}

struct TeamPicker: View {
    let world: World
    let national: Bool
    let selected: Int
    let onPick: (Int) -> Void
    @Environment(LanguageManager.self) private var lang
    @Environment(\.dismiss) private var dismiss
    @State private var league = 0
    @State private var division = 0

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
            HStack {
                Text(lang.t("quick.pick")).font(Tokens.title(.title2)).foregroundStyle(Tokens.text)
                Spacer()
                Button(lang.t("common.close")) { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
            }
            if !national {
                ScrollView(.horizontal, showsIndicators: false) {
                    ChoiceBar(options: world.leagues.map { ($0.id, $0.name) }, selection: $league)
                }
                if world.leagues.indices.contains(league) {
                    ChoiceBar(options: world.leagues[league].divisionNames.enumerated().map { ($0.offset, $0.element) }, selection: $division)
                }
            }
            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 210), spacing: Tokens.Space.s)], spacing: Tokens.Space.s) {
                    let ids = national ? world.nations.map(\.id) : world.clubs(inLeague: league, division: division).map(\.id)
                    ForEach(ids, id: \.self) { id in
                        let info = TeamInfo(world: world, id: id, national: national)
                        Button { onPick(id) } label: {
                            HStack(spacing: Tokens.Space.s) {
                                info.emblem.frame(width: 34, height: 34)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(info.name)
                                        .font(Tokens.body(.subheadline, weight: .semibold))
                                        .foregroundStyle(Tokens.text)
                                        .lineLimit(1)
                                    RatingStars(rating: info.rating)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(Tokens.Space.s)
                            .frame(minHeight: 52)
                            .background(id == selected ? Tokens.amber.opacity(0.22) : Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(id == selected ? Tokens.amber : Tokens.stroke))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityIdentifier("pick.\(id)")
                    }
                }
            }
        }
        .padding(Tokens.Space.xl)
        .frame(minWidth: 620, minHeight: 440)
        .background(Tokens.background)
        .onAppear {
            if !national, let club = world.club(selected) {
                league = club.league
                division = club.division
            }
        }
    }
}
