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
    @Namespace private var sidebar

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
            model.startWeekIfNeeded()
        }
    }

    private var continueItems: [ContinueItem] { model.continueItems() }

    private func open(_ route: Route) {
        model.audio.play(.uiTap)
        router.push(route)
    }

    private var header: some View {
        HStack(spacing: Tokens.Space.m) {
            LogoView()
                .frame(width: 56, height: 56)
                .shadow(color: Tokens.glow, radius: 12, y: 4)
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: Credits.appName)
                    .font(Tokens.display(30))
                    .foregroundStyle(Tokens.brandGradient)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .accessibilityAddTraits(.isHeader)
                Text(lang.t("menu.tagline"))
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.textSecondary)
                    .lineLimit(2)
                    .minimumScaleFactor(0.8)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    // MARK: - Tablet and Mac

    private var sidebarLayout: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                header.padding(.bottom, Tokens.Space.l)
                ForEach(MenuSection.allCases) { section in
                    let selected = router.section == section
                    let tint = Tokens.tint(for: section.rawValue)
                    Button {
                        model.audio.play(.uiToggle)
                        withAnimation(Tokens.snappy) { router.section = section }
                    } label: {
                        HStack(spacing: Tokens.Space.m) {
                            IconBadge(icon: section.icon, tint: tint, size: 36, filled: selected)
                            Text(lang.t("menu." + section.rawValue))
                                .font(Tokens.title(.headline))
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(selected ? Tokens.text : Tokens.textSecondary)
                        .padding(.horizontal, Tokens.Space.m)
                        .frame(minHeight: 54)
                        .background {
                            if selected {
                                RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                                    .fill(Tokens.surfaceGradient)
                                    .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(Tokens.rimGradient))
                                    .shadow(color: Tokens.shadow, radius: 8, y: 4)
                                    .matchedGeometryEffect(id: "selected", in: sidebar)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TileButtonStyle())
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
                    VStack(alignment: .leading, spacing: Tokens.Space.l) {
                        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                            Text(lang.t("menu." + router.section.rawValue))
                                .font(Tokens.display(34))
                                .foregroundStyle(Tokens.text)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                            Text(lang.t("menu." + router.section.rawValue + ".detail"))
                                .font(Tokens.body(.title3, weight: .medium))
                                .foregroundStyle(Tokens.textSecondary)
                        }
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 240, maximum: 360), spacing: Tokens.Space.l)], spacing: Tokens.Space.l) {
                            ForEach(router.section.routes, id: \.self) { route in
                                Button { open(route) } label: {
                                    MenuTile(icon: route.icon, title: lang.t(route.key), detail: lang.t(route.key + ".detail"),
                                             tint: Tokens.tint(for: router.section.rawValue))
                                }
                                .buttonStyle(TileButtonStyle())
                                .accessibilityIdentifier(route.key)
                            }
                        }
                    }
                    .id(router.section)
                    .transition(.opacity.combined(with: .offset(y: 12)))
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 340, maximum: 520), spacing: Tokens.Space.l, alignment: .top)],
                              alignment: .leading, spacing: Tokens.Space.l) {
                        WeeklyCard()
                        Button { open(.records) } label: { ProfileCard() }
                            .buttonStyle(TileButtonStyle())
                            .accessibilityIdentifier("menu.profile")
                    }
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
                        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                            .strokeBorder(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1.5))
                        .shadow(color: Tokens.glow, radius: 12, y: 5)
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
                        .overlay(Circle().strokeBorder(Tokens.rimGradient, lineWidth: 1))
                        .shadow(color: Tokens.shadow, radius: 8, y: 4)
                        .contentShape(Circle())
                }
                .buttonStyle(TileButtonStyle())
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
                                    prominent: section == .play && continueItems.isEmpty, tint: Tokens.tint(for: section.rawValue))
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

/// A symbol on a rounded square in the colour of its part of the game.
struct IconBadge: View {
    let icon: String
    var tint: Color = Tokens.accent
    var size: CGFloat = 44
    var filled = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.3, style: .continuous)
        Image(systemName: icon)
            .font(.system(size: size * 0.46, weight: .bold))
            .foregroundStyle(filled ? Tokens.onAccent : tint)
            .frame(width: size, height: size)
            .background {
                if filled {
                    shape.fill(LinearGradient(colors: [tint, tint.opacity(0.75)], startPoint: .top, endPoint: .bottom))
                } else {
                    shape.fill(tint.opacity(0.16))
                }
            }
            .overlay(shape.strokeBorder(tint.opacity(filled ? 0 : 0.28)))
            .accessibilityHidden(true)
    }
}

/// One of the large cards of the phone menu.
private struct BigCard: View {
    let icon: String
    let title: String
    let detail: String
    var prominent = false
    var tint: Color = Tokens.accent

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            HStack(alignment: .top) {
                IconBadge(icon: icon, tint: prominent ? Tokens.ink : tint, size: 52, filled: !prominent)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.subheadline.weight(.heavy))
                    .foregroundStyle(prominent ? Tokens.onAccent.opacity(0.7) : Tokens.textFaint)
            }
            Spacer(minLength: 0)
            Text(title)
                .font(Tokens.title(.title2).width(.expanded))
                .foregroundStyle(prominent ? Tokens.onAccent : Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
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
            ZStack(alignment: .bottomTrailing) {
                shape.fill(prominent ? AnyShapeStyle(Tokens.brandGradient) : AnyShapeStyle(.regularMaterial))
                // The colour of the section glows from the corner, with its symbol as a watermark.
                if !prominent {
                    shape.fill(RadialGradient(colors: [tint.opacity(0.28), .clear], center: .topLeading, startRadius: 0, endRadius: 220))
                }
                Image(systemName: icon)
                    .font(.system(size: 120, weight: .black))
                    .foregroundStyle(prominent ? Tokens.ink.opacity(0.1) : tint.opacity(0.1))
                    .offset(x: 26, y: 22)
                    .accessibilityHidden(true)
            }
            .clipShape(shape)
        }
        .overlay(shape.strokeBorder(prominent ? AnyShapeStyle(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0)], startPoint: .top, endPoint: .center))
                                              : AnyShapeStyle(Tokens.rimGradient), lineWidth: 1.5))
        .shadow(color: prominent ? Tokens.glow : Tokens.shadow, radius: 14, y: 7)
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
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(Tokens.rimGradient, lineWidth: 1.5))
            .shadow(color: Tokens.shadow, radius: 14, y: 7)
            .accessibilityIdentifier("menu.weekly")
        }
    }
}

/// What the user has done so far, at a glance: it opens the records.
struct ProfileCard: View {
    @Environment(LanguageManager.self) private var lang
    @Environment(AppModel.self) private var model

    var body: some View {
        let profile = model.profile.profile
        let stats = profile.stats
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
            HStack {
                SectionHeader(text: lang.t("menu.profile.title"))
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(Tokens.textFaint)
            }
            HStack(alignment: .top, spacing: Tokens.Space.s) {
                figure(stats.matches, "menu.profile.matches", Tokens.tint(for: "play"))
                figure(stats.wins, "menu.profile.wins", Tokens.tint(for: "competitions"))
                figure(stats.goals, "menu.profile.goals", Tokens.tint(for: "challenges"))
                figure(profile.unlockedAchievements.count, "menu.profile.achievements", Tokens.tint(for: "locker"))
            }
        }
        .padding(Tokens.Space.xl)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.regularMaterial, in: RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(Tokens.rimGradient, lineWidth: 1.5))
        .shadow(color: Tokens.shadow, radius: 14, y: 7)
        .contentShape(Rectangle())
    }

    private func figure(_ value: Int, _ key: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: "\(value)")
                .font(Tokens.display(28))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            Text(lang.t(key))
                .font(Tokens.body(.caption, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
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
                        MenuTile(icon: route.icon, title: lang.t(route.key), detail: lang.t(route.key + ".detail"),
                                 tint: Tokens.tint(for: section.rawValue))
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
    var tint: Color = Tokens.accent

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            HStack(alignment: .top) {
                IconBadge(icon: icon, tint: tint)
                Spacer(minLength: 0)
                Image(systemName: "arrow.up.right")
                    .font(.footnote.weight(.heavy))
                    .foregroundStyle(Tokens.textFaint)
            }
            Spacer(minLength: 0)
            Text(title)
                .font(Tokens.title(.title3))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(detail)
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
                .lineLimit(2, reservesSpace: true)
                .multilineTextAlignment(.leading)
        }
        .padding(Tokens.Space.l)
        .frame(maxWidth: .infinity, minHeight: 140, alignment: .leading)
        .background {
            ZStack {
                shape.fill(Tokens.surfaceGradient)
                shape.fill(RadialGradient(colors: [tint.opacity(0.18), .clear], center: .topLeading, startRadius: 0, endRadius: 200))
            }
        }
        .overlay(shape.strokeBorder(Tokens.rimGradient, lineWidth: 1))
        .shadow(color: Tokens.shadow, radius: 10, y: 5)
        .contentShape(Rectangle())
    }
}

struct TileButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .brightness(configuration.isPressed ? -0.03 : 0)
            .animation(Tokens.snappy, value: configuration.isPressed)
            .pointerLift()
    }
}
