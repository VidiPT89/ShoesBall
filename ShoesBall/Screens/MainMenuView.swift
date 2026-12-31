import SwiftUI

/// Something left unfinished that the menu offers to pick up again.
struct ContinueItem: Identifiable {
    let id: String
    let icon: String
    let title: String
    let detail: String
    let action: () -> Void
}

struct MainMenuView: View {
    @Environment(LanguageManager.self) private var lang
    @Environment(Router.self) private var router
    @Environment(AppModel.self) private var model

    /// Phones show the groups as large cards to swipe through; tablets and the Mac get a sidebar.
    private var usesSidebar: Bool {
        #if os(macOS)
        return true
        #else
        return UIDevice.current.userInterfaceIdiom == .pad
        #endif
    }

    var body: some View {
        ZStack {
            StadiumBackdrop()
            if usesSidebar { sidebarLayout } else { cardsLayout }
        }
        .onAppear {
            model.audio.setMusic(.menu)
            let today = DailyDate(Calendar.current.dateComponents([.year, .month, .day], from: Date()))
            if WeeklyObjectives.week(of: today) > (model.profile.profile.weekly?.week ?? Int.min) {
                model.profile.mutate { $0.refreshWeekly(on: today) }
            }
        }
    }

    private var continueItems: [ContinueItem] { model.continueItems() }

    private func open(_ route: Route) {
        model.audio.play(.uiTap)
        router.push(route)
    }

    private var header: some View {
        HStack(spacing: Tokens.Space.m) {
            LogoView().frame(width: 60, height: 60)
            Text(verbatim: Credits.appName)
                .font(Tokens.display(40))
                .foregroundStyle(Tokens.brandGradient)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
        }
    }

    // MARK: - Tablet and Mac

    private var sidebarLayout: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                header.padding(.bottom, Tokens.Space.l)
                ForEach(MenuSection.allCases) { section in
                    let selected = router.section == section
                    Button {
                        model.audio.play(.uiToggle)
                        withAnimation(Tokens.snappy) { router.section = section }
                    } label: {
                        HStack(spacing: Tokens.Space.m) {
                            Image(systemName: section.icon)
                                .font(.headline)
                                .frame(width: 28)
                            Text(lang.t("menu." + section.rawValue))
                                .font(Tokens.title(.headline))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(selected ? Tokens.onAccent : Tokens.text)
                        .padding(.horizontal, Tokens.Space.l)
                        .frame(minHeight: 48)
                        .background {
                            if selected { RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).fill(Tokens.brandGradient) }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("menu." + section.rawValue)
                }
                Spacer(minLength: 0)
            }
            .padding(Tokens.Space.xl)
            .frame(width: 300)
            .frame(maxHeight: .infinity)
            .background(.ultraThinMaterial)
            .overlay(alignment: .trailing) { Rectangle().fill(Tokens.stroke).frame(width: 1) }

            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.l) {
                    continueRow
                    Text(lang.t("menu." + router.section.rawValue + ".detail"))
                        .font(Tokens.body(.title3, weight: .semibold))
                        .foregroundStyle(Tokens.text)
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 240, maximum: 360), spacing: Tokens.Space.l)], spacing: Tokens.Space.l) {
                        ForEach(router.section.routes, id: \.self) { route in
                            Button { open(route) } label: {
                                MenuTile(icon: route.icon, title: lang.t(route.key), detail: lang.t(route.key + ".detail"))
                            }
                            .buttonStyle(TileButtonStyle())
                            .accessibilityIdentifier(route.key)
                        }
                    }
                    WeeklyCard().frame(maxWidth: 520)
                }
                .padding(Tokens.Space.xl)
                .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
    }

    @ViewBuilder
    private var continueRow: some View {
        let items = continueItems
        if !items.isEmpty {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                SectionHeader(text: lang.t("menu.continue"))
                ForEach(items) { item in
                    Button {
                        model.audio.play(.uiConfirm)
                        item.action()
                    } label: {
                        HStack(spacing: Tokens.Space.m) {
                            Image(systemName: item.icon).font(.title3.weight(.bold))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.title).font(Tokens.title(.headline)).lineLimit(1).minimumScaleFactor(0.7)
                                Text(item.detail).font(Tokens.body(.caption)).lineLimit(1).minimumScaleFactor(0.7).opacity(0.75)
                            }
                            Spacer(minLength: Tokens.Space.m)
                            Image(systemName: "play.fill")
                        }
                        .foregroundStyle(Tokens.onAccent)
                        .padding(Tokens.Space.l)
                        .frame(maxWidth: 520, minHeight: 60)
                        .background(Tokens.brandGradient, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TileButtonStyle())
                    .accessibilityIdentifier("menu.continue." + item.id)
                }
            }
        }
    }

    // MARK: - Phone

    private var cardsLayout: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
            HStack {
                header
                Spacer()
                // Settings sit at the far end of the cards; this keeps them one tap away.
                Button { open(.settings) } label: {
                    Image(systemName: "gearshape.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(Tokens.text)
                        .frame(width: 48, height: 48)
                        .background(.regularMaterial, in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(lang.t("menu.settings"))
                .accessibilityIdentifier("menu.settings.quick")
            }
            .padding(.horizontal, Tokens.Space.xl)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Space.l) {
                    ForEach(continueItems) { item in
                        Button {
                            model.audio.play(.uiConfirm)
                            item.action()
                        } label: {
                            BigCard(icon: item.icon, title: item.title, detail: item.detail, prominent: true)
                        }
                        .buttonStyle(TileButtonStyle())
                        .accessibilityIdentifier("menu.continue." + item.id)
                    }
                    WeeklyCard(compact: true).frame(width: 300).frame(maxHeight: 240)
                    ForEach(MenuSection.allCases) { section in
                        Button {
                            // A group with a single screen opens it straight away.
                            open(section.routes.count == 1 ? section.routes[0] : .hub(section))
                        } label: {
                            BigCard(icon: section.icon, title: lang.t("menu." + section.rawValue), detail: lang.t("menu." + section.rawValue + ".detail"),
                                    prominent: section == .play && continueItems.isEmpty)
                        }
                        .buttonStyle(TileButtonStyle())
                        .accessibilityIdentifier("menu." + section.rawValue)
                    }
                }
                .scrollTargetLayout()
                .padding(.horizontal, Tokens.Space.xl)
                .padding(.vertical, Tokens.Space.s)
            }
            .scrollTargetBehavior(.viewAligned)
        }
        .padding(.vertical, Tokens.Space.l)
    }
}

/// One of the large cards of the phone menu.
private struct BigCard: View {
    let icon: String
    let title: String
    let detail: String
    var prominent = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            Image(systemName: icon)
                .font(.system(size: 34, weight: .bold))
                .foregroundStyle(prominent ? Tokens.onAccent : Tokens.accent)
            Spacer(minLength: 0)
            Text(title)
                .font(Tokens.title(.title2))
                .foregroundStyle(prominent ? Tokens.onAccent : Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(detail)
                .font(Tokens.body(.footnote))
                .foregroundStyle(prominent ? Tokens.onAccent.opacity(0.75) : Tokens.textSecondary)
                .lineLimit(3, reservesSpace: true)
                .multilineTextAlignment(.leading)
        }
        .padding(Tokens.Space.xl)
        .frame(width: 236)
        .frame(maxHeight: 240)
        .background {
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .fill(prominent ? AnyShapeStyle(Tokens.brandGradient) : AnyShapeStyle(.regularMaterial))
        }
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(Tokens.stroke))
        .contentShape(Rectangle())
    }
}

/// The three objectives of the calendar week, with how far each has come.
struct WeeklyCard: View {
    var compact = false
    @Environment(LanguageManager.self) private var lang
    @Environment(AppModel.self) private var model

    var body: some View {
        let profile = model.profile.profile
        if let weekly = profile.weekly {
            VStack(alignment: .leading, spacing: compact ? Tokens.Space.s : Tokens.Space.m) {
                HStack {
                    SectionHeader(text: lang.t("weekly.title"))
                    Spacer()
                    if profile.weeklyAllDone {
                        Label(lang.t("weekly.done"), systemImage: "checkmark.seal.fill")
                            .font(Tokens.body(.caption, weight: .bold))
                            .foregroundStyle(Tokens.success)
                    } else {
                        Text(lang.t("weekly.count", profile.weeksCompleted))
                            .font(Tokens.number(.caption))
                            .foregroundStyle(Tokens.textSecondary)
                    }
                }
                ForEach(weekly.objectives) { objective in
                    let made = profile.progress(of: objective)
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(lang.t(objective.text))
                                .font(Tokens.body(.subheadline, weight: .semibold))
                                .foregroundStyle(Tokens.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Spacer(minLength: Tokens.Space.s)
                            Text(verbatim: "\(made)/\(objective.target)")
                                .font(Tokens.number(.caption, weight: .bold))
                                .foregroundStyle(made >= objective.target ? Tokens.success : Tokens.textSecondary)
                        }
                        MeterBar(value: Double(made) / Double(max(1, objective.target)), tint: made >= objective.target ? Tokens.success : Tokens.amber)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(compact ? Tokens.Space.l : Tokens.Space.xl)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(Tokens.stroke))
            .accessibilityIdentifier("menu.weekly")
        }
    }
}

/// The screens of one group, for the phone, where there is no sidebar.
struct HubView: View {
    let section: MenuSection
    @Environment(LanguageManager.self) private var lang
    @Environment(Router.self) private var router
    @Environment(AppModel.self) private var model

    var body: some View {
        ScreenScaffold(title: lang.t("menu." + section.rawValue)) {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220, maximum: 340), spacing: Tokens.Space.l)], spacing: Tokens.Space.l) {
                ForEach(section.routes, id: \.self) { route in
                    Button {
                        model.audio.play(.uiTap)
                        router.push(route)
                    } label: {
                        MenuTile(icon: route.icon, title: lang.t(route.key), detail: lang.t(route.key + ".detail"))
                    }
                    .buttonStyle(TileButtonStyle())
                    .accessibilityIdentifier(route.key)
                }
            }
        }
    }
}

struct MenuTile: View {
    let icon: String
    let title: String
    let detail: String
    var prominent = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            Image(systemName: icon)
                .font(.title2.weight(.bold))
                .foregroundStyle(prominent ? Tokens.onAccent : Tokens.accent)
            Spacer(minLength: 0)
            Text(title)
                .font(Tokens.title(.title3))
                .foregroundStyle(prominent ? Tokens.onAccent : Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail)
                .font(Tokens.body(.caption))
                .foregroundStyle(prominent ? Tokens.onAccent.opacity(0.75) : Tokens.textSecondary)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
        }
        .padding(Tokens.Space.l)
        .frame(maxWidth: .infinity, minHeight: 128, alignment: .leading)
        .background {
            RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .fill(prominent ? AnyShapeStyle(Tokens.brandGradient) : AnyShapeStyle(Tokens.surface))
        }
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(Tokens.stroke))
        .contentShape(Rectangle())
    }
}

struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(Tokens.snappy, value: configuration.isPressed)
            .pointerLift()
    }
}
