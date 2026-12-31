import SwiftUI

/// Every achievement, how far along it is and when it was earned.
struct AchievementsView: View {
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    /// "all", "unlocked" or "locked".
    @State private var filter = "all"

    var body: some View {
        let all = model.profile.profile.achievements
        let shown = AchievementsView.ordered(all, filter: filter)
        ScreenScaffold(title: lang.t("menu.achievements")) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                summary(all)
                ChoiceBar(options: [("all", lang.t("lk.filter.all")), ("unlocked", lang.t("lk.ach.filter.unlocked")), ("locked", lang.t("lk.ach.filter.locked"))],
                          selection: $filter, identifier: "lk.ach.filter")
                if shown.isEmpty {
                    Card {
                        Label(lang.t(filter == "locked" ? "lk.ach.empty.locked" : "lk.ach.empty.unlocked"),
                              systemImage: filter == "locked" ? "checkmark.seal.fill" : "sportscourt.fill")
                            .font(Tokens.body(.subheadline))
                            .foregroundStyle(Tokens.textSecondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 300), spacing: Tokens.Space.m, alignment: .top)], spacing: Tokens.Space.m) {
                        ForEach(shown) { achievement in
                            AchievementCard(achievement: achievement)
                        }
                    }
                }
            }
        }
    }

    /// Earned ones first, latest at the top; then the rest, with the nearly done leading.
    /// Ties keep the catalogue order, so the list does not shuffle between visits.
    static func ordered(_ all: [Achievement], filter: String) -> [Achievement] {
        let indexed = Array(all.enumerated())
        let unlocked = indexed.filter { $0.element.isUnlocked }.sorted {
            let a = $0.element.unlockedAt ?? .distantPast, b = $1.element.unlockedAt ?? .distantPast
            return a != b ? a > b : $0.offset < $1.offset
        }
        let locked = indexed.filter { !$0.element.isUnlocked }.sorted {
            $0.element.progress != $1.element.progress ? $0.element.progress > $1.element.progress : $0.offset < $1.offset
        }
        switch filter {
        case "unlocked": return unlocked.map(\.element)
        case "locked": return locked.map(\.element)
        default: return (unlocked + locked).map(\.element)
        }
    }

    private func summary(_ all: [Achievement]) -> some View {
        let unlocked = all.filter(\.isUnlocked).count
        return Card {
            HStack(spacing: Tokens.Space.xl) {
                VStack(alignment: .leading, spacing: Tokens.Space.s) {
                    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
                        Text(verbatim: "\(unlocked)/\(all.count)")
                            .font(Tokens.display(40))
                            .monospacedDigit()
                            .foregroundStyle(Tokens.text)
                        Text(lang.t("lk.ach.unlocked"))
                            .font(Tokens.body(.subheadline, weight: .semibold))
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(lang.t("lk.ach.count", unlocked, all.count))
                    LockerProgressBar(value: Double(unlocked) / Double(max(1, all.count)), height: 10)
                }
                HStack(spacing: Tokens.Space.l) {
                    ForEach(AchievementTier.allCases, id: \.self) { tier in
                        let ofTier = all.filter { $0.tier == tier }
                        VStack(spacing: Tokens.Space.xs) {
                            TierBadge(tier: tier, unlocked: true)
                                .frame(width: 36, height: 36)
                            Text(verbatim: "\(ofTier.filter(\.isUnlocked).count)/\(ofTier.count)")
                                .font(Tokens.number(.subheadline))
                                .foregroundStyle(Tokens.text)
                            Text(lang.t(tier.key))
                                .font(Tokens.body(.caption2, weight: .semibold))
                                .foregroundStyle(Tokens.textSecondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
        .accessibilityIdentifier("lk.ach.summary")
    }
}

// MARK: - Card

private struct AchievementCard: View {
    let achievement: Achievement
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        let tint = achievement.tier.colour
        HStack(alignment: .top, spacing: Tokens.Space.m) {
            TierBadge(tier: achievement.tier, unlocked: achievement.isUnlocked)
                .frame(width: 48, height: 48)
            VStack(alignment: .leading, spacing: 3) {
                Text(lang.t(achievement.titleKey))
                    .font(Tokens.title(.subheadline))
                    .foregroundStyle(Tokens.text)
                    .fixedSize(horizontal: false, vertical: true)
                Text(lang.t(achievement.descriptionKey))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Text(lang.t(achievement.tier.key).uppercased())
                    .font(Tokens.body(.caption2, weight: .bold))
                    .kerning(0.8)
                    .foregroundStyle(tint)
                if let date = achievement.unlockedAt {
                    Label(lang.t("lk.ach.earned", lang.day(date)), systemImage: "checkmark.circle.fill")
                        .font(Tokens.body(.caption, weight: .semibold))
                        .foregroundStyle(Tokens.text)
                } else {
                    HStack(spacing: Tokens.Space.s) {
                        LockerProgressBar(value: achievement.progress, tint: tint, height: 6)
                        Text(verbatim: "\(achievement.current)/\(achievement.target)")
                            .font(Tokens.number(.caption2))
                            .foregroundStyle(Tokens.textSecondary)
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(lang.t("lk.progress", achievement.current, achievement.target))
                }
            }
            Spacer(minLength: 0)
        }
        .padding(Tokens.Space.m)
        .frame(maxWidth: .infinity, minHeight: 96, alignment: .topLeading)
        .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
            .strokeBorder(achievement.isUnlocked ? tint : Tokens.stroke, lineWidth: achievement.isUnlocked ? 1.5 : 1))
        .opacity(achievement.isUnlocked ? 1 : 0.86)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(achievement.id)
    }
}

// MARK: - Tiers

extension AchievementTier {
    var colour: Color {
        switch self {
        case .bronze: return Tokens.bronze
        case .silver: return Tokens.silver
        case .gold: return Tokens.gold
        }
    }
}

/// Each tier has its own outline, so they can be told apart without colour: a disc, a hexagon and a seal.
struct TierShape: Shape {
    let tier: AchievementTier

    func path(in rect: CGRect) -> Path {
        let centre = CGPoint(x: rect.midX, y: rect.midY)
        let radius = min(rect.width, rect.height) / 2
        func ring(points: Int, inner: CGFloat) -> Path {
            var p = Path()
            for k in 0..<(points * 2) {
                let angle = CGFloat(k) * .pi / CGFloat(points) - .pi / 2
                let r = k % 2 == 0 ? radius : radius * inner
                let point = CGPoint(x: centre.x + cos(angle) * r, y: centre.y + sin(angle) * r)
                if k == 0 { p.move(to: point) } else { p.addLine(to: point) }
            }
            p.closeSubpath()
            return p
        }
        switch tier {
        case .bronze: return Path(ellipseIn: CGRect(x: centre.x - radius * 0.92, y: centre.y - radius * 0.92, width: radius * 1.84, height: radius * 1.84))
        case .silver: return ring(points: 3, inner: 1)
        case .gold: return ring(points: 10, inner: 0.8)
        }
    }
}

struct TierBadge: View {
    let tier: AchievementTier
    let unlocked: Bool

    var body: some View {
        ZStack {
            if unlocked {
                TierShape(tier: tier).fill(tier.colour)
            } else {
                TierShape(tier: tier).fill(Tokens.surfaceStrong)
                TierShape(tier: tier).stroke(tier.colour, style: StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
            }
            Image(systemName: unlocked ? "medal.fill" : "lock.fill")
                .font(.system(size: 15, weight: .bold))
                .foregroundStyle(unlocked ? Tokens.background : Tokens.textSecondary)
        }
        .accessibilityHidden(true)
    }
}
