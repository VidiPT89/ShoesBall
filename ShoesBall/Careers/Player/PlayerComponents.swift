import SwiftUI

/// A horizontal bar for a value out of a hundred, with optional marks along it.
struct MeterBar: View {
    let value: Double
    var marks: [Double] = []
    var tint: Color = Tokens.orange

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule().fill(Tokens.surfaceStrong)
                Capsule().fill(tint).frame(width: max(6, geo.size.width * clamp(value, 0, 100) / 100))
                ForEach(marks, id: \.self) { mark in
                    Rectangle().fill(Tokens.text.opacity(0.55)).frame(width: 2).offset(x: geo.size.width * mark / 100 - 1)
                }
            }
        }
        .frame(height: 10)
        .animation(Tokens.gentle, value: value)
        .accessibilityHidden(true)
    }
}

/// A number with its caption underneath.
struct StatBlock: View {
    let value: String
    let caption: String

    var body: some View {
        VStack(spacing: 2) {
            Text(verbatim: value)
                .font(Tokens.number(.title3, weight: .heavy))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
            Text(caption)
                .font(Tokens.body(.caption2, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// A small rounded label: a status, a role, a badge.
struct TagLabel: View {
    let text: String
    var tint: Color = Tokens.accent

    var body: some View {
        Text(text)
            .font(Tokens.body(.caption, weight: .bold))
            .foregroundStyle(tint)
            .lineLimit(1)
            .padding(.horizontal, Tokens.Space.s)
            .padding(.vertical, 3)
            .background(tint.opacity(0.14), in: Capsule())
            .overlay(Capsule().strokeBorder(tint.opacity(0.4)))
    }
}

/// The header of the player career's own screens. Unlike the shared scaffold its back button does what the
/// screen says, because these screens replace one another inside a single route.
struct PlayerHeader<Trailing: View>: View {
    let title: String
    let onBack: () -> Void
    @ViewBuilder var trailing: Trailing
    @Environment(LanguageManager.self) private var lang
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Tokens.Space.m) {
            Button {
                model.audio.play(.uiBack)
                onBack()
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
            Text(title)
                .font(Tokens.title(.title2))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: Tokens.Space.m)
            trailing
        }
        .padding(.horizontal, Tokens.Space.xl)
        .padding(.vertical, Tokens.Space.s)
    }
}

extension PlayerHeader where Trailing == EmptyView {
    init(title: String, onBack: @escaping () -> Void) {
        self.init(title: title, onBack: onBack, trailing: { EmptyView() })
    }
}
