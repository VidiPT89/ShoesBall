import SwiftUI

/// Colours that carry a meaning in the career screens, all taken from the tokens.
enum CareerStyle {
    /// A 0...100 value read as bad, fair or good.
    static func tone(_ value: Int) -> Color {
        value >= 70 ? Tokens.success : (value >= 45 ? Tokens.amber : Tokens.danger)
    }
}

/// A sheet with a title, a close button and scrolling content, sized for a phone in landscape as well as a Mac.
struct SheetScaffold<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content
    @Environment(LanguageManager.self) private var lang
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: Tokens.Space.m) {
                Text(title)
                    .font(Tokens.title(.title2))
                    .foregroundStyle(Tokens.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.7)
                    .accessibilityAddTraits(.isHeader)
                Spacer(minLength: Tokens.Space.m)
                Button(lang.t("common.close")) { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("sheet.close")
            }
            .padding(.horizontal, Tokens.Space.xl)
            .padding(.vertical, Tokens.Space.m)
            ScrollView {
                content
                    .padding(.horizontal, Tokens.Space.xl)
                    .padding(.bottom, Tokens.Space.xl)
                    .frame(maxWidth: .infinity, alignment: .topLeading)
            }
        }
        #if os(macOS)
        .frame(minWidth: 720, idealWidth: 820, minHeight: 520, idealHeight: 620)
        #endif
        .background(Tokens.background)
    }
}

/// A bar filled up to a share of its width. The fill grows into place unless motion is reduced.
struct MeterBar: View {
    /// 0...1.
    let value: Double
    /// Thresholds worth showing along the bar, each 0...1.
    var marks: [Double] = []
    var tint: Color = Tokens.orange
    var height: CGFloat = 6
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Tokens.surfaceStrong)
                Capsule().fill(tint).frame(width: max(height, geo.size.width * clamp(value, 0, 1)))
                ForEach(marks, id: \.self) { mark in
                    Rectangle().fill(Tokens.text.opacity(0.55)).frame(width: 2).offset(x: geo.size.width * mark - 1)
                }
            }
        }
        .frame(height: height)
        .animation(reduceMotion ? nil : Tokens.spring, value: value)
        .accessibilityHidden(true)
    }
}

/// A bar that marks the band a value is known to lie in, out of 99.
struct BandBar: View {
    let low: Int
    let high: Int
    var tint: Color = Tokens.orange
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width
            let start = w * CGFloat(low) / 99
            let end = w * CGFloat(high) / 99
            ZStack(alignment: .leading) {
                Capsule().fill(Tokens.surfaceStrong)
                if low == high {
                    Capsule().fill(tint).frame(width: max(6, end))
                } else {
                    // What is certain is solid; the uncertain part is drawn lighter.
                    Capsule().fill(tint.opacity(0.35)).frame(width: max(6, end))
                    Capsule().fill(tint).frame(width: max(6, start))
                }
            }
        }
        .frame(height: 6)
        .animation(reduceMotion ? nil : Tokens.spring, value: low + high)
        .accessibilityHidden(true)
    }
}

/// A small number with its label underneath, for rows of key figures.
struct FigureView: View {
    let label: String
    let value: String
    var tint: Color = Tokens.text

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: value)
                .font(Tokens.number(.headline, weight: .bold))
                .foregroundStyle(tint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(Tokens.body(.caption2, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

struct PositionBadge: View {
    let position: Position
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        Text(lang.position(position))
            .font(Tokens.body(.caption2, weight: .bold))
            .foregroundStyle(Tokens.onAccent)
            .frame(width: 36, height: 22)
            .background(Tokens.amber, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
    }
}

/// What a list shows when it has nothing in it.
struct EmptyStateCard: View {
    let icon: String
    let text: String

    var body: some View {
        Card {
            HStack(spacing: Tokens.Space.m) {
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(Tokens.textFaint)
                Text(text)
                    .font(Tokens.body(.subheadline))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
            }
        }
    }
}

/// A round button that shows only a symbol.
struct IconButton: View {
    let icon: String
    let label: String
    var tint: Color = Tokens.text
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(tint)
                .frame(width: 44, height: 44)
                .background(Tokens.surfaceStrong, in: Circle())
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}

/// Minus and plus around a value, for numbers that move in steps.
struct StepField: View {
    let label: String
    let text: String
    let onStep: (Int) -> Void
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        HStack(spacing: Tokens.Space.s) {
            IconButton(icon: "minus", label: lang.t("mgr.less", label)) { onStep(-1) }
            Text(verbatim: text)
                .font(Tokens.number(.subheadline, weight: .bold))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(minWidth: 84)
            IconButton(icon: "plus", label: lang.t("mgr.more", label)) { onStep(1) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityValue(text)
    }
}

/// A line of text with a symbol that says whether it is good news, bad news or neither.
struct VerdictLine: View {
    enum Tone { case good, bad, neutral }

    let text: String
    let tone: Tone

    var body: some View {
        HStack(alignment: .top, spacing: Tokens.Space.s) {
            Image(systemName: tone == .good ? "checkmark.circle.fill" : (tone == .bad ? "xmark.octagon.fill" : "ellipsis.bubble.fill"))
                .foregroundStyle(tone == .good ? Tokens.success : (tone == .bad ? Tokens.danger : Tokens.info))
            Text(text)
                .font(Tokens.body(.subheadline))
                .foregroundStyle(Tokens.text)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .padding(Tokens.Space.m)
        .background(Tokens.surfaceStrong, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

/// The knockout rounds of a competition, one column per round.
struct BracketView: View {
    let competition: Competition
    var highlight: Set<Int> = []
    let name: (Int) -> String
    let crest: (Int) -> Crest?
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(alignment: .center, spacing: Tokens.Space.l) {
                ForEach(Array(competition.bracket.enumerated()), id: \.offset) { _, ties in
                    VStack(spacing: Tokens.Space.m) {
                        ForEach(ties) { tie in
                            let total = tie.fixtures.contains { competition.fixture($0)?.isPlayed == true } ? competition.aggregate(ofTie: tie.id) : nil
                            VStack(spacing: 0) {
                                line(tie.first, goals: total?.first, winner: tie.winner)
                                Divider().overlay(Tokens.stroke)
                                line(tie.second, goals: total?.second, winner: tie.winner)
                            }
                            .frame(width: 210)
                            .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous).strokeBorder(Tokens.stroke))
                        }
                    }
                }
            }
            .padding(.vertical, Tokens.Space.s)
        }
    }

    private func line(_ id: Int, goals: Int?, winner: Int) -> some View {
        HStack(spacing: Tokens.Space.s) {
            if let crest = crest(id) { CrestView(crest: crest).frame(width: 22, height: 22) }
            Text(id >= 0 ? name(id) : lang.t(id == KnockoutTie.bye ? "mgr.bracket.bye" : "comp.tbd"))
                .font(Tokens.body(.footnote, weight: winner == id && id >= 0 ? .bold : .regular))
                .foregroundStyle(highlight.contains(id) ? Tokens.accent : (id >= 0 ? Tokens.text : Tokens.textFaint))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Spacer(minLength: 0)
            if let goals, id >= 0 {
                Text(verbatim: "\(goals)").font(Tokens.number(.footnote, weight: .bold)).foregroundStyle(Tokens.text)
            }
        }
        .padding(.horizontal, Tokens.Space.s)
        .frame(height: 36)
        .opacity(winner >= 0 && winner != id ? 0.55 : 1)
    }
}
