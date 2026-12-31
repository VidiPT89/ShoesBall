import SwiftUI

/// A thin bar that fills from the leading edge. Used for unlock conditions, boot levels and achievements.
struct LockerProgressBar: View {
    /// 0...1.
    let value: Double
    var tint: Color = Tokens.orange
    var height: CGFloat = 8
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0.0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Tokens.surfaceStrong)
                Capsule().fill(tint).frame(width: max(shown > 0 ? height : 0, geo.size.width * shown))
            }
        }
        .frame(height: height)
        .overlay(Capsule().strokeBorder(Tokens.stroke))
        .onAppear {
            // Bars fill as the screen arrives; with Reduce Motion they are simply full.
            if reduceMotion { shown = clamped } else { withAnimation(Tokens.spring.delay(0.1)) { shown = clamped } }
        }
        .onChange(of: value) { _, _ in
            if reduceMotion { shown = clamped } else { withAnimation(Tokens.spring) { shown = clamped } }
        }
        .accessibilityHidden(true)
    }

    private var clamped: Double { clamp(value, 0, 1) }
}

/// A number over its label, for marks and totals.
struct LockerFigure: View {
    let value: String
    let label: String

    var body: some View {
        VStack(spacing: 2) {
            Text(verbatim: value)
                .font(Tokens.number(.title3, weight: .heavy))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(label)
                .font(Tokens.body(.caption))
                .foregroundStyle(Tokens.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, Tokens.Space.s)
        .padding(.horizontal, Tokens.Space.xs)
        .background(Tokens.surfaceStrong, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(label)
        .accessibilityValue(Text(verbatim: value))
    }
}

/// Wraps an optional id so that it can drive `sheet(item:)`.
struct LockerSelection: Identifiable {
    let id: Int
}

/// One change a pair of boots makes, ready to be put into words.
struct BootEffectLine: Identifiable {
    /// Name of the property in `BootEffects`, which is also the stem of its text key.
    let id: String
    /// 0.02 for +2%.
    let amount: Double

    var key: String { "lk.fx.\(id)" }
}

extension BootEffects {
    /// Every effect that is not zero, gains before costs.
    var lines: [BootEffectLine] {
        [("pace", pace), ("acceleration", acceleration), ("shotPower", shotPower), ("shotAccuracy", shotAccuracy),
         ("shortPassing", shortPassing), ("longPassing", longPassing), ("firstTouch", firstTouch), ("dribbling", dribbling),
         ("grip", grip), ("tackling", tackling)]
            .filter { $0.1 != 0 }
            .map { BootEffectLine(id: $0.0, amount: $0.1) }
            .sorted { ($0.amount > 0 ? 0 : 1) < ($1.amount > 0 ? 0 : 1) }
    }
}

extension LanguageManager {
    /// "+2% acceleration", "-1.5% long passing": the sign is always written, the number follows the app's locale.
    func effectText(_ line: BootEffectLine) -> String {
        let number = (line.amount * 100).formatted(.number.precision(.fractionLength(0...1)).sign(strategy: .always()).locale(locale))
        return t(line.key, number + "%")
    }

    func day(_ date: Date) -> String {
        date.formatted(.dateTime.day().month(.abbreviated).year().locale(locale))
    }
}

/// The effects of a pair, one per line, with an arrow as well as a colour for the direction.
struct BootEffectsList: View {
    let effects: BootEffects
    var compact = false
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        VStack(alignment: .leading, spacing: compact ? 2 : Tokens.Space.s) {
            ForEach(effects.lines) { line in
                HStack(spacing: 6) {
                    Image(systemName: line.amount > 0 ? "arrow.up.right" : "arrow.down.right")
                        .font(.caption2.weight(.bold))
                        .foregroundStyle(line.amount > 0 ? Tokens.positive : Tokens.negative)
                        .accessibilityHidden(true)
                    Text(lang.effectText(line))
                        .font(Tokens.body(compact ? .caption : .subheadline, weight: compact ? .regular : .semibold))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            }
        }
    }
}

/// Five pips, as many filled as the pair's level.
struct BootLevelPips: View {
    let level: Int
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        HStack(spacing: 3) {
            ForEach(1...BootCatalog.maxLevel, id: \.self) { step in
                Capsule()
                    .fill(step <= level ? Tokens.orange : Tokens.surfaceStrong)
                    .overlay(Capsule().strokeBorder(Tokens.stroke))
                    .frame(width: 14, height: 6)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(lang.t("lk.boots.level", level))
    }
}
