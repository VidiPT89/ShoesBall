import SwiftUI

/// The career hub: a sidebar of sections on wide screens, a scrolling bar of them on a phone,
/// and over everything the cards the career wants seen: a closed season, a moment, the retrospective.
struct PlayerHubView: View {
    @Bindable var session: PlayerSession
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let sidebar = geo.size.width >= 1000
            ZStack {
                ScreenBackground()
                if sidebar {
                    HStack(spacing: 0) {
                        self.sidebar
                        content(wide: true)
                    }
                } else {
                    VStack(spacing: 0) {
                        topBar
                        content(wide: geo.size.width >= 620)
                    }
                }
                if session.isBusy { busy }
                cards
            }
        }
        .animation(reduceMotion ? nil : Tokens.spring, value: session.moments.first?.id)
        .animation(reduceMotion ? nil : Tokens.gentle, value: session.review?.id)
        .animation(reduceMotion ? nil : Tokens.gentle, value: session.showsRetrospective)
        .onAppear { model.audio.setMusic(.career) }
    }

    private func leave() {
        // Leaving while a result is being recorded would close the career without it.
        guard !session.isBusy else { return }
        model.playerSession = nil
    }

    // MARK: Navigation

    private var backButton: some View {
        Button {
            model.audio.play(.uiBack)
            leave()
        } label: {
            Image(systemName: "chevron.left")
                .font(.headline.weight(.bold))
                .foregroundStyle(Tokens.text)
                .frame(width: 44, height: 44)
                .background(Tokens.surfaceStrong, in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .keyboardShortcut(.cancelAction)
        .accessibilityLabel(lang.t("common.back"))
        .accessibilityIdentifier("back")
    }

    private func tabButton(_ tab: PlayerTab, vertical: Bool) -> some View {
        let selected = session.tab == tab
        return Button {
            guard !selected else { return }
            model.audio.play(.uiToggle)
            model.haptics.play(.selection)
            session.tab = tab
        } label: {
            HStack(spacing: Tokens.Space.s) {
                Image(systemName: tab.icon).frame(width: 22)
                Text(lang.t("plr.tab.\(tab.rawValue)")).lineLimit(1)
                if tab == .career, !session.career.offers.isEmpty || session.career.captaincyOffered {
                    Circle().fill(selected ? Tokens.onAccent : Tokens.orange).frame(width: 8, height: 8)
                }
                if vertical { Spacer(minLength: 0) }
            }
            .font(Tokens.body(.subheadline, weight: .semibold))
            .foregroundStyle(selected ? Tokens.onAccent : Tokens.text)
            .padding(.horizontal, Tokens.Space.m)
            .frame(minHeight: 44)
            .frame(maxWidth: vertical ? .infinity : nil)
            .background {
                if selected { Capsule().fill(Tokens.brandGradient) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier("plr.tab.\(tab.rawValue)")
    }

    private var topBar: some View {
        HStack(spacing: Tokens.Space.s) {
            backButton
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Space.xs) {
                    ForEach(PlayerTab.allCases) { tabButton($0, vertical: false) }
                }
                .padding(3)
            }
            .background(Tokens.surfaceStrong, in: Capsule())
            .clipShape(Capsule())
            .overlay(Capsule().strokeBorder(Tokens.stroke))
        }
        .padding(.horizontal, Tokens.Space.l)
        .padding(.vertical, Tokens.Space.s)
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
            HStack(spacing: Tokens.Space.m) {
                backButton
                VStack(alignment: .leading, spacing: 1) {
                    Text(verbatim: session.player?.fullName ?? "")
                        .font(Tokens.title(.headline))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Text(verbatim: session.career.club?.name ?? "")
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                        .lineLimit(1)
                }
            }
            VStack(spacing: Tokens.Space.xs) {
                ForEach(PlayerTab.allCases) { tabButton($0, vertical: true) }
            }
            Spacer(minLength: 0)
            Text(lang.t("plr.date", lang.seasonName(session.career.season.year), session.career.season.day + 1))
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textFaint)
        }
        .padding(Tokens.Space.l)
        .frame(width: 250)
        .background(Tokens.surface.opacity(0.7))
        .overlay(alignment: .trailing) { Rectangle().fill(Tokens.stroke).frame(width: 1) }
    }

    // MARK: Content

    private func content(wide: Bool) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                if let notice = session.notice { noticeBanner(notice) }
                switch session.tab {
                case .home: PlayerHomeTab(session: session, wide: wide)
                case .training: PlayerTrainingTab(session: session)
                case .skills: PlayerSkillsTab(session: session)
                case .career: PlayerLifeTab(session: session, wide: wide)
                case .book: PlayerBookTab(session: session)
                case .club: PlayerClubTab(session: session)
                case .boots: PlayerBootsTab(session: session)
                }
            }
            .padding(.horizontal, Tokens.Space.l)
            .padding(.vertical, Tokens.Space.m)
            .frame(maxWidth: .infinity, alignment: .topLeading)
        }
        .disabled(session.isBusy)
    }

    private func noticeBanner(_ notice: PlayerSaveNotice) -> some View {
        Card(padding: Tokens.Space.m) {
            HStack(spacing: Tokens.Space.m) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundStyle(Tokens.negative)
                Text(lang.t("plr.notice.\(notice.rawValue)"))
                    .font(Tokens.body(.footnote, weight: .semibold))
                    .foregroundStyle(Tokens.text)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button(lang.t(notice == .saveFailed ? "plr.notice.retry" : "common.ok")) {
                    session.notice = nil
                    if notice == .saveFailed { session.save() }
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .accessibilityIdentifier("plr.notice.dismiss")
            }
        }
    }

    private var busy: some View {
        VStack {
            Spacer()
            HStack(spacing: Tokens.Space.m) {
                ProgressView().tint(Tokens.orange)
                Text(lang.t("plr.busy"))
                    .font(Tokens.body(.subheadline, weight: .semibold))
                    .foregroundStyle(Tokens.text)
            }
            .padding(.horizontal, Tokens.Space.xl)
            .padding(.vertical, Tokens.Space.m)
            .background(.regularMaterial, in: Capsule())
            .overlay(Capsule().strokeBorder(Tokens.stroke))
            .padding(.bottom, Tokens.Space.xl)
        }
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plr.busy")
    }

    /// One card at a time: the season that closed first, then the moments it brought, then the farewell.
    @ViewBuilder
    private var cards: some View {
        if let review = session.review {
            PlayerSeasonReviewView(session: session, review: review)
                .transition(.opacity)
        } else if let moment = session.moments.first {
            PlayerMomentCard(moment: moment, world: session.world, remaining: session.moments.count - 1) {
                session.dismissMoment()
            }
            .id(moment.id)
            .transition(.opacity)
        } else if session.showsRetrospective {
            PlayerRetirementView(session: session)
                .transition(.opacity)
        }
    }
}
