import SwiftUI

/// Name, shirt, position and the basic facts of a footballer.
struct PlayerHeaderCard: View {
    let player: Player
    let nation: Nation?
    /// Club crest and name, when the player has a club worth showing.
    var club: Club?
    var overall: ClosedRange<Int>?
    var potential: ClosedRange<Int>?
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        Card {
            HStack(spacing: Tokens.Space.l) {
                ZStack {
                    Circle().fill(Tokens.brandGradient)
                    Text(verbatim: player.number > 0 ? "\(player.number)" : "·")
                        .font(Tokens.display(26))
                        .foregroundStyle(Tokens.onAccent)
                }
                .frame(width: 64, height: 64)
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                    Text(verbatim: player.fullName)
                        .font(Tokens.title(.title3))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                    HStack(spacing: Tokens.Space.s) {
                        PositionBadge(position: player.position)
                        if let nation {
                            FlagView(colours: nation.flagColours, layout: nation.flagLayout)
                                .frame(width: 24, height: 16)
                                .clipShape(RoundedRectangle(cornerRadius: 3))
                                .accessibilityHidden(true)
                            Text(verbatim: nation.name)
                        }
                        Text(lang.t("mgr.player.age", player.age))
                    }
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    HStack(spacing: Tokens.Space.s) {
                        if let club {
                            CrestView(crest: club.crest).frame(width: 18, height: 18)
                            Text(verbatim: club.name)
                        }
                        Text(lang.t("mgr.player.foot." + player.foot.rawValue))
                        Text(lang.t("mgr.player.height", player.appearance.heightCm))
                    }
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    .lineLimit(1)
                }
                Spacer(minLength: 0)
                VStack(spacing: Tokens.Space.s) {
                    rating(lang.t("mgr.overall"), overall)
                    rating(lang.t("mgr.potential"), potential)
                }
            }
        }
    }

    private func rating(_ label: String, _ band: ClosedRange<Int>?) -> some View {
        VStack(spacing: 0) {
            Text(verbatim: lang.range(band))
                .font(Tokens.number(.title3, weight: .heavy))
                .foregroundStyle(band == nil ? Tokens.textFaint : Tokens.text)
            Text(label)
                .font(Tokens.body(.caption2, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
        }
        .accessibilityElement(children: .combine)
    }
}

/// Every attribute as a bar. Where a scout has only narrowed a value down, the bar shows the band.
struct PlayerAttributesCard: View {
    let position: Position
    /// Nil when nothing is known yet.
    let known: (low: Attributes, high: Attributes)?
    @Environment(LanguageManager.self) private var lang

    private var groups: [(title: String, keys: [Attributes.Key])] {
        let physical: [Attributes.Key] = [.pace, .acceleration, .stamina, .strength]
        let technical: [Attributes.Key] = [.dribbling, .firstTouch, .shortPassing, .longPassing, .shooting, .shotPower, .finishing, .heading, .tackling]
        let mental: [Attributes.Key] = [.vision, .positioning, .marking, .composure, .aggression]
        var out = [(lang.t("mgr.attr.group.physical"), physical), (lang.t("mgr.attr.group.technical"), technical), (lang.t("mgr.attr.group.mental"), mental)]
        let keeping = (lang.t("mgr.attr.group.goalkeeping"), Attributes.Key.goalkeeping)
        // A goalkeeper is read from his own skills first; for everybody else they come last.
        if position == .gk { out.insert(keeping, at: 0) } else { out.append(keeping) }
        return out
    }

    var body: some View {
        if let known {
            let weighted = Set(Attributes.weights(for: position).map { $0.0 })
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: Tokens.Space.l, alignment: .top)], alignment: .leading, spacing: Tokens.Space.l) {
                ForEach(groups, id: \.title) { group in
                    Card(padding: Tokens.Space.m) {
                        VStack(alignment: .leading, spacing: Tokens.Space.s) {
                            SectionHeader(text: group.title)
                            ForEach(group.keys, id: \.self) { key in
                                let low = known.low[key], high = known.high[key]
                                HStack(spacing: Tokens.Space.s) {
                                    Text(lang.t("mgr.attr." + key.rawValue))
                                        .font(Tokens.body(.caption, weight: weighted.contains(key) ? .bold : .regular))
                                        .foregroundStyle(Tokens.text)
                                        .lineLimit(1)
                                        .minimumScaleFactor(0.7)
                                        .frame(width: 108, alignment: .leading)
                                    BandBar(low: low, high: high, tint: CareerStyle.tone((low + high) / 2 + 8))
                                    Text(verbatim: lang.range(low...high))
                                        .font(Tokens.number(.caption))
                                        .foregroundStyle(Tokens.text)
                                        .frame(width: 44, alignment: .trailing)
                                }
                                .frame(minHeight: 20)
                                .accessibilityElement(children: .combine)
                            }
                        }
                    }
                }
            }
        } else {
            EmptyStateCard(icon: "binoculars.fill", text: lang.t("mgr.attr.unknown"))
        }
    }
}

/// Appearances, goals, assists and average rating of a tally.
struct PlayerTallyRow: View {
    let tally: SeasonTally
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        HStack(spacing: Tokens.Space.m) {
            FigureView(label: lang.t("mgr.tally.appearances"), value: "\(tally.appearances)")
            FigureView(label: lang.t("mgr.tally.goals"), value: "\(tally.goals)")
            FigureView(label: lang.t("mgr.tally.assists"), value: "\(tally.assists)")
            FigureView(label: lang.t("mgr.tally.rating"),
                       value: tally.appearances > 0 ? tally.averageRating.formatted(.number.precision(.fractionLength(1)).locale(lang.locale)) : "-")
            FigureView(label: lang.t("mgr.tally.cards"), value: "\(tally.yellowCards) / \(tally.redCards)")
        }
    }
}
