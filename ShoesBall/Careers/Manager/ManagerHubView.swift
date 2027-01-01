import SwiftUI

/// The career's home: a section list (sidebar on wide windows, a scrolling bar on a phone) and the section chosen.
struct ManagerHubView: View {
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(AppSettings.self) private var settings

    private var career: ManagerCareer { session.career }

    /// A manager without a club keeps the mail and the club's history; everything else needs a job.
    private var tabs: [ManagerTab] {
        career.status == .sacked ? [.home, .inbox, .club] : ManagerTab.allCases
    }

    var body: some View {
        @Bindable var session = session
        GeometryReader { geo in
            let wide = geo.size.width >= 1000
            ZStack {
                ScreenBackground()
                HStack(spacing: 0) {
                    if wide { sidebar }
                    VStack(spacing: 0) {
                        if !wide { topBar }
                        if let notice = session.notice { noticeBar(notice) }
                        section
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    }
                }
                if session.live != nil {
                    QuickViewScreen()
                        .transition(.opacity)
                }
                if let busy = session.busy { busyOverlay(busy) }
            }
        }
        .sheet(item: $session.sheet) { sheet in
            ManagerSheetHost(sheet: sheet)
                .environment(session)
                .environment(model)
                .environment(lang)
                .environment(settings)
                .environment(\.locale, lang.locale)
        }
        .onAppear { model.audio.setMusic(.career) }
        .onChange(of: career.status) { _, _ in
            if !tabs.contains(session.tab) { session.tab = .home }
        }
    }

    @ViewBuilder
    private var section: some View {
        switch tabs.contains(session.tab) ? session.tab : .home {
        case .home:
            if career.status == .sacked { ManagerSackedView() } else { ManagerHomeView() }
        case .inbox: ManagerInboxView()
        case .squad: ManagerSquadView()
        case .tactics: ManagerTacticsView()
        case .training: ManagerTrainingView(onPlayDrill: { session.playDrill() })
        case .transfers: ManagerTransfersView()
        case .scouting: ManagerScoutingView()
        case .academy: ManagerAcademyView()
        case .club: ManagerClubView()
        }
    }

    private var dateText: String {
        lang.seasonDate(year: career.season.year, day: min(career.season.day, SeasonState.length - 1))
    }

    private func leave() {
        // Leaving while a result is being recorded would close the career without it.
        guard session.busy == nil else { return }
        model.audio.play(.uiBack)
        session.close()
    }

    // MARK: Phone

    private var topBar: some View {
        HStack(spacing: Tokens.Space.s) {
            IconButton(icon: "chevron.left", label: lang.t("mgr.hub.leave")) { leave() }
                .keyboardShortcut(.cancelAction)
                .accessibilityIdentifier("mgr.leave")
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: Tokens.Space.xs) {
                        ForEach(tabs) { tab in
                            tabButton(tab, vertical: false).id(tab)
                        }
                    }
                    .padding(3)
                }
                // The strip itself is the pill: tabs scroll inside it and never spill past its ends.
                .background(Tokens.surfaceStrong, in: Capsule())
                .clipShape(Capsule())
                .overlay(Capsule().strokeBorder(Tokens.stroke))
                .onAppear { proxy.scrollTo(session.tab) }
            }
            VStack(alignment: .trailing, spacing: 0) {
                Text(verbatim: dateText)
                    .font(Tokens.number(.caption, weight: .bold))
                    .foregroundStyle(Tokens.text)
                Text(verbatim: lang.seasonName(career.season.year))
                    .font(Tokens.number(.caption2, weight: .regular))
                    .foregroundStyle(Tokens.textSecondary)
            }
            .fixedSize()
            .accessibilityElement(children: .combine)
        }
        .padding(.horizontal, Tokens.Space.l)
        .padding(.vertical, Tokens.Space.s)
    }

    private func tabButton(_ tab: ManagerTab, vertical: Bool) -> some View {
        let selected = session.tab == tab
        let unread = tab == .inbox ? career.unreadCount : 0
        return Button {
            guard !selected else { return }
            model.audio.play(.uiToggle)
            model.haptics.play(.selection)
            session.tab = tab
        } label: {
            HStack(spacing: Tokens.Space.s) {
                Image(systemName: tab.icon)
                    .font(.footnote.weight(.bold))
                    .frame(width: 22)
                Text(lang.t("mgr.tab." + tab.rawValue))
                    .font(Tokens.body(.subheadline, weight: .semibold))
                    .lineLimit(1)
                if vertical { Spacer(minLength: 0) }
                if unread > 0 {
                    Text(verbatim: "\(unread)")
                        .font(Tokens.number(.caption2, weight: .bold))
                        .foregroundStyle(selected ? Tokens.text : Tokens.onAccent)
                        .padding(.horizontal, 6)
                        .frame(minWidth: 20, minHeight: 20)
                        .background(selected ? Tokens.surface : Tokens.amber, in: Capsule())
                }
            }
            .foregroundStyle(selected ? Tokens.onAccent : Tokens.text)
            .padding(.horizontal, Tokens.Space.m)
            .frame(minHeight: 44)
            .background {
                if selected { RoundedRectangle(cornerRadius: vertical ? Tokens.Radius.s : 22, style: .continuous).fill(Tokens.brandGradient) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityValue(unread > 0 ? lang.t("mgr.hub.unread", unread) : "")
        .accessibilityIdentifier("mgr.tab.\(tab.rawValue)")
    }

    // MARK: Wide

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
            HStack(spacing: Tokens.Space.m) {
                IconButton(icon: "chevron.left", label: lang.t("mgr.hub.leave")) { leave() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("mgr.leave")
                CrestView(crest: career.club.crest).frame(width: 44, height: 44)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: career.status == .sacked ? lang.t("mgr.saves.sacked") : career.club.name)
                    .font(Tokens.title(.headline))
                    .foregroundStyle(Tokens.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                Text(verbatim: career.managerName)
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.textSecondary)
                    .lineLimit(1)
            }
            ScrollView {
                VStack(spacing: Tokens.Space.xs) {
                    ForEach(tabs) { tab in tabButton(tab, vertical: true) }
                }
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(verbatim: dateText)
                    .font(Tokens.number(.subheadline, weight: .bold))
                    .foregroundStyle(Tokens.text)
                Text(lang.t("mgr.hub.season", lang.seasonName(career.season.year)))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
        .padding(Tokens.Space.l)
        .frame(width: 232)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Tokens.backgroundRaised.opacity(0.7))
        .overlay(alignment: .trailing) { Rectangle().fill(Tokens.stroke).frame(width: 1) }
    }

    // MARK: Notices and progress

    private func noticeBar(_ notice: ManagerNotice) -> some View {
        HStack(alignment: .center, spacing: Tokens.Space.m) {
            Image(systemName: notice == .recovered ? "arrow.counterclockwise.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(notice == .recovered ? Tokens.info : Tokens.danger)
            Text(lang.t(notice == .recovered ? "mgr.notice.recovered" : "mgr.notice.saveFailed"))
                .font(Tokens.body(.caption, weight: .semibold))
                .foregroundStyle(Tokens.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            if notice == .saveFailed {
                Button(lang.t("mgr.notice.retry")) { session.save() }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
            } else {
                Button(lang.t("common.ok")) { session.notice = nil }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
            }
        }
        .padding(.horizontal, Tokens.Space.l)
        .padding(.vertical, Tokens.Space.xs)
        .background(Tokens.surface)
        .overlay(alignment: .bottom) { Rectangle().fill(Tokens.stroke).frame(height: 1) }
        .accessibilityIdentifier("mgr.notice")
    }

    private func busyOverlay(_ busy: ManagerBusy) -> some View {
        ZStack {
            Tokens.scrim.ignoresSafeArea()
            VStack(spacing: Tokens.Space.m) {
                ProgressView().controlSize(.large).tint(Tokens.orange)
                Text(busy.kind == .recording ? lang.t("mgr.busy.recording") : lang.t("mgr.busy.advancing", busy.days))
                    .font(Tokens.number(.subheadline, weight: .bold))
                    .foregroundStyle(Tokens.text)
            }
            .padding(Tokens.Space.xl)
            .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(Tokens.stroke))
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("mgr.busy")
    }
}

/// Chooses the sheet for what the session asked to show.
struct ManagerSheetHost: View {
    let sheet: ManagerSheet

    var body: some View {
        switch sheet {
        case .player(let id): ManagerPlayerSheet(playerID: id)
        case .target(let id): ManagerTargetSheet(playerID: id)
        case .youth(let id): ManagerYouthSheet(playerID: id)
        case .negotiation(let id): ManagerNegotiationSheet(negotiationID: id)
        case .offer(let id): ManagerOfferSheet(offerID: id)
        case .scoutReport(let id): ManagerScoutReportSheet(reportID: id)
        case .assignScout(let id): ManagerScoutAssignmentSheet(scoutID: id)
        case .press: ManagerPressSheet()
        case .result: ManagerResultSheet()
        case .seasonSummary: ManagerSeasonSummarySheet()
        case .quickViewSetup: ManagerQuickViewSetupSheet()
        }
    }
}

/// The scrolling body of a hub section, with the same margins everywhere.
struct ManagerPage<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                content
            }
            .padding(.horizontal, Tokens.Space.xl)
            .padding(.vertical, Tokens.Space.m)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
    }
}
