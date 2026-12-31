import SwiftUI

/// The backdrop of the cards that take over the hub.
private struct CardBackdrop<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ZStack {
            Tokens.background.opacity(0.94).ignoresSafeArea()
            content
        }
        .accessibilityAddTraits(.isModal)
    }
}

/// A milestone of the career, shown once on a card of its own.
struct PlayerMomentCard: View {
    let moment: CareerMoment
    let world: World
    /// How many more cards wait behind this one.
    let remaining: Int
    let onContinue: () -> Void
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

    var body: some View {
        CardBackdrop {
            ZStack {
                if !reduceMotion {
                    TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { timeline in
                        rays(angle: timeline.date.timeIntervalSinceReferenceDate * 0.25)
                    }
                    .opacity(arrived ? 1 : 0)
                } else {
                    rays(angle: 0)
                }
                HStack(spacing: Tokens.Space.xl) {
                    VStack(spacing: Tokens.Space.s) {
                        if let club = world.club(moment.clubID) {
                            CrestView(crest: club.crest)
                                .frame(width: 110, height: 110)
                                .scaleEffect(arrived ? 1 : 0.3)
                                .rotationEffect(.degrees(arrived ? 0 : -25))
                            Text(verbatim: club.name)
                                .font(Tokens.body(.subheadline, weight: .semibold))
                                .foregroundStyle(Tokens.textSecondary)
                                .lineLimit(1)
                        }
                    }
                    VStack(alignment: .leading, spacing: Tokens.Space.m) {
                        Text(lang.t("plr.moment.label").uppercased())
                            .font(Tokens.body(.caption, weight: .bold))
                            .kerning(2)
                            .foregroundStyle(Tokens.accent)
                        Text(lang.t(moment.titleKey))
                            .font(Tokens.display(38))
                            .foregroundStyle(Tokens.brandGradient)
                            .lineLimit(2)
                            .minimumScaleFactor(0.5)
                            .accessibilityAddTraits(.isHeader)
                        Text(lang.t(moment.text))
                            .font(Tokens.body(.title3, weight: .semibold))
                            .foregroundStyle(Tokens.text)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(lang.t("plr.date", lang.seasonName(moment.seasonYear), moment.day + 1))
                            .font(Tokens.number(.subheadline))
                            .foregroundStyle(Tokens.textSecondary)
                        HStack(spacing: Tokens.Space.m) {
                            Button(lang.t("common.continue")) {
                                model.audio.play(.uiConfirm)
                                onContinue()
                            }
                            .buttonStyle(PrimaryButtonStyle())
                            .keyboardShortcut(.defaultAction)
                            .accessibilityIdentifier("plr.moment.continue")
                            if remaining > 0 {
                                Text(lang.t("plr.moment.more", remaining))
                                    .font(Tokens.body(.caption))
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                        }
                    }
                    .frame(maxWidth: 420, alignment: .leading)
                    .opacity(arrived ? 1 : 0)
                    .offset(x: arrived ? 0 : 40)
                }
                .padding(Tokens.Space.xl)
            }
        }
        .accessibilityIdentifier("plr.moment.\(moment.kind.rawValue)")
        .onAppear {
            model.haptics.play(.goal)
            if reduceMotion {
                arrived = true
            } else {
                withAnimation(.spring(response: 0.6, dampingFraction: 0.62)) { arrived = true }
            }
        }
    }

    /// A slow fan of light behind the crest.
    private func rays(angle: Double) -> some View {
        Canvas { context, size in
            let centre = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let reach = max(size.width, size.height)
            for i in 0..<12 {
                let a = angle + Double(i) * .pi / 6
                var ray = Path()
                ray.move(to: centre)
                ray.addLine(to: CGPoint(x: centre.x + cos(a - 0.09) * reach, y: centre.y + sin(a - 0.09) * reach))
                ray.addLine(to: CGPoint(x: centre.x + cos(a + 0.09) * reach, y: centre.y + sin(a + 0.09) * reach))
                ray.closeSubpath()
                context.fill(ray, with: .color(Tokens.glow.opacity(0.22)))
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

/// What the season that has just closed meant for the footballer.
struct PlayerSeasonReviewView: View {
    let session: PlayerSession
    let review: PlayerSeasonReview
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private var notes: [(icon: String, text: String, tint: Color)] {
        var out: [(icon: String, text: String, tint: Color)] = []
        if review.promoted { out.append(("arrow.up.circle.fill", lang.t("plr.review.promoted", review.entry.clubName), Tokens.positive)) }
        if review.relegated { out.append(("arrow.down.circle.fill", lang.t("plr.review.relegated", review.entry.clubName), Tokens.negative)) }
        for award in review.entry.awards { out.append(("medal.fill", lang.t("plr.award." + award.rawValue), Tokens.amber)) }
        out.append(("star.circle.fill", lang.t("plr.review.xp", review.xpBonus), Tokens.accent))
        if review.loanEnded { out.append(("arrow.left.arrow.right", lang.t("plr.review.loanEnded", session.career.club?.name ?? ""), Tokens.text)) }
        if review.contractRenewed, let contract = session.career.contract {
            out.append(("signature", lang.t("plr.review.renewed", String(contract.endYear), Money.compact(contract.weeklyWage, locale: lang.locale)), Tokens.text))
        }
        if review.captaincyOffered { out.append(("person.badge.shield.checkmark.fill", lang.t("plr.review.captaincy"), Tokens.accent)) }
        if !session.career.offers.isEmpty { out.append(("envelope.fill", lang.t("plr.review.offers", session.career.offers.count), Tokens.text)) }
        out.append(("birthday.cake.fill", lang.t("plr.review.age", review.newAge), Tokens.textSecondary))
        return out
    }

    var body: some View {
        CardBackdrop {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.l) {
                    Text(lang.t("plr.review.title", lang.seasonName(review.entry.seasonYear)))
                        .font(Tokens.display(34))
                        .foregroundStyle(Tokens.brandGradient)
                        .accessibilityAddTraits(.isHeader)
                    PlayerBookRow(entry: review.entry, world: session.world)
                    Card {
                        VStack(alignment: .leading, spacing: Tokens.Space.s) {
                            ForEach(notes, id: \.text) { note in
                                Label(note.text, systemImage: note.icon)
                                    .font(Tokens.body(.subheadline, weight: .semibold))
                                    .foregroundStyle(note.tint)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    Button(lang.t("plr.review.next", lang.seasonName(session.career.season.year))) {
                        model.audio.play(.uiConfirm)
                        session.review = nil
                    }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("plr.review.continue")
                }
                .padding(Tokens.Space.xl)
                .frame(maxWidth: 720, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityIdentifier("plr.review")
        .onAppear { model.audio.setMusic(.ceremony) }
        .onDisappear { model.audio.setMusic(.career) }
    }
}

/// The farewell: the whole career looked back on, season by season, and the door to the dugout.
struct PlayerRetirementView: View {
    let session: PlayerSession
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// How many seasons of the book have come into view.
    @State private var revealed = 0
    @State private var counted = false
    @State private var working = false
    @State private var failed = false
    /// The manager slots, when all three are taken and one has to be given up.
    @State private var choosing: [SlotSummary]?

    private var book: [CareerBookEntry] { session.career.book }

    var body: some View {
        CardBackdrop {
            ScrollView {
                VStack(alignment: .leading, spacing: Tokens.Space.l) {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(lang.t("plr.retire.title").uppercased())
                                .font(Tokens.body(.caption, weight: .bold))
                                .kerning(2)
                                .foregroundStyle(Tokens.accent)
                            Text(verbatim: session.player?.fullName ?? "")
                                .font(Tokens.display(34))
                                .foregroundStyle(Tokens.brandGradient)
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                                .accessibilityAddTraits(.isHeader)
                            if let first = book.first, let last = book.last {
                                Text(verbatim: "\(first.seasonYear) - \(last.seasonYear)")
                                    .font(Tokens.number(.headline))
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                        }
                        Spacer(minLength: Tokens.Space.m)
                        Button(lang.t("common.close")) { session.showsRetrospective = false }
                            .buttonStyle(SecondaryButtonStyle(compact: true))
                            .keyboardShortcut(.cancelAction)
                            .accessibilityIdentifier("plr.retire.close")
                    }
                    totals
                    manager
                    ForEach(Array(book.enumerated()), id: \.offset) { index, entry in
                        PlayerBookRow(entry: entry, world: session.world)
                            .opacity(index < revealed ? 1 : 0)
                            .offset(y: index < revealed ? 0 : 24)
                    }
                }
                .padding(Tokens.Space.xl)
                .frame(maxWidth: 760, alignment: .leading)
                .frame(maxWidth: .infinity)
            }
        }
        .accessibilityIdentifier("plr.retrospective.view")
        .confirmationDialog(lang.t("plr.manager.choose"), isPresented: Binding(get: { choosing != nil }, set: { if !$0 { choosing = nil } }),
                            titleVisibility: .visible, presenting: choosing) { slots in
            ForEach(slots) { slot in
                Button(slotLabel(slot), role: .destructive) { becomeManager(slot: slot.slot) }
            }
            Button(lang.t("common.cancel"), role: .cancel) {}
        } message: { _ in
            Text(lang.t("plr.manager.choose.detail"))
        }
        .task {
            model.audio.setMusic(.ceremony)
            guard !reduceMotion else {
                counted = true
                revealed = book.count
                return
            }
            withAnimation(.easeOut(duration: 1.4)) { counted = true }
            for index in book.indices {
                try? await Task.sleep(for: .seconds(0.28))
                withAnimation(Tokens.spring) { revealed = index + 1 }
            }
        }
        .onDisappear { model.audio.setMusic(.career) }
    }

    private func total(_ value: Int, _ key: String) -> some View {
        VStack(spacing: 2) {
            Text(verbatim: "\(counted ? value : 0)")
                .font(Tokens.display(30))
                .foregroundStyle(Tokens.text)
                .contentTransition(.numericText(value: Double(counted ? value : 0)))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(lang.t(key))
                .font(Tokens.body(.caption, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lang.t(key))
        .accessibilityValue(Text(verbatim: "\(value)"))
    }

    private var totals: some View {
        Card {
            HStack(spacing: Tokens.Space.xs) {
                total(book.count, "plr.book.seasons")
                total(book.reduce(0) { $0 + $1.appearances }, "plr.book.apps")
                total(book.reduce(0) { $0 + $1.goals }, "pf.stat.goals")
                total(book.reduce(0) { $0 + $1.assists }, "pf.stat.assists")
                total(book.reduce(0) { $0 + $1.caps }, "plr.national.caps")
                total(book.reduce(0) { $0 + $1.trophies.count }, "pf.stat.trophies")
            }
        }
    }

    // MARK: The dugout

    private var manager: some View {
        Card {
            HStack(alignment: .center, spacing: Tokens.Space.m) {
                Image(systemName: "person.badge.clock.fill")
                    .font(.title2)
                    .foregroundStyle(Tokens.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(lang.t("plr.manager.title"))
                        .font(Tokens.title(.headline))
                        .foregroundStyle(Tokens.text)
                    Group {
                        if let slot = session.managerSlot {
                            Text(lang.t("plr.manager.done", slot + 1))
                        } else if failed {
                            Text(lang.t("plr.manager.failed"))
                        } else {
                            Text(lang.t("plr.manager.detail", session.career.club?.name ?? ""))
                        }
                    }
                    .font(Tokens.body(.caption))
                    .foregroundStyle(failed && session.managerSlot == nil ? Tokens.negative : Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                if working {
                    ProgressView().tint(Tokens.orange)
                } else if session.managerSlot == nil {
                    Button(lang.t("plr.manager.go")) { becomeManager(slot: nil) }
                        .buttonStyle(PrimaryButtonStyle(compact: true))
                        .accessibilityIdentifier("plr.manager")
                }
            }
        }
    }

    private func slotLabel(_ slot: SlotSummary) -> String {
        var detail = ""
        if case .ready(let header) = slot.state {
            detail = [header.summary["manager"], header.summary["club"]].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: ", ")
        }
        let title = lang.t("plr.saves.slot", slot.slot + 1)
        return detail.isEmpty ? title : "\(title): \(detail)"
    }

    /// Builds the manager career in the footballer's world and writes it to a manager slot: the first free one,
    /// or the one the user agreed to give up. Both steps handle a whole world, so they run away from the main thread.
    private func becomeManager(slot: Int?) {
        guard !working, let handover = session.career.becomeManagerPayload() else { return }
        working = true
        failed = false
        let saves = model.saves
        let seed = UInt64.random(in: 1...UInt64.max / 2)
        Task.detached(priority: .userInitiated) {
            let slots = saves.summaries(kind: ManagerCareer.saveKind)
            guard let target = slot ?? slots.first(where: { $0.state == .empty })?.slot else {
                await MainActor.run {
                    working = false
                    choosing = slots
                }
                return
            }
            var written = false
            if let career = ManagerCareer.start(from: handover, seed: seed) {
                written = (try? saves.save(career, kind: ManagerCareer.saveKind, slot: target, summary: ManagerSession.summary(of: career))) != nil
            }
            let done = written
            await MainActor.run {
                working = false
                if done {
                    model.audio.play(.uiConfirm)
                    session.managerSlot = target
                    model.clearInterruptedMatch { $0 == .manager(slot: target) }
                    // The manager's save list was read at launch; it has a new entry now.
                    Task { await model.managerShelf.refresh() }
                } else {
                    failed = true
                }
            }
        }
    }
}
