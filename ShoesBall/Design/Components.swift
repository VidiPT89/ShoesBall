import SwiftUI

/// The dark-or-light backdrop every menu screen sits on: the base colour, a warm glow and faint pitch lines.
struct ScreenBackground: View {
    var body: some View {
        ZStack {
            Tokens.background
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                Circle()
                    .fill(RadialGradient(colors: [Tokens.glow, .clear], center: .center, startRadius: 0, endRadius: w * 0.45))
                    .frame(width: w * 0.9, height: w * 0.9)
                    .position(x: w * 0.92, y: -h * 0.1)
                Path { path in
                    path.addEllipse(in: CGRect(x: w * 0.5 - h * 0.32, y: h * 0.5 - h * 0.32, width: h * 0.64, height: h * 0.64))
                    path.move(to: CGPoint(x: w * 0.5, y: 0))
                    path.addLine(to: CGPoint(x: w * 0.5, y: h))
                }
                .stroke(Tokens.stroke, lineWidth: 2)
            }
        }
        .ignoresSafeArea()
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = Tokens.Space.l
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous).strokeBorder(Tokens.stroke))
    }
}

/// Lifts a control slightly while the pointer is over it, on the Mac and on a tablet with a mouse or trackpad.
private struct PointerLift: ViewModifier {
    @State private var hovering = false
    @Environment(\.isEnabled) private var isEnabled
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .brightness(hovering && isEnabled ? 0.05 : 0)
            .scaleEffect(hovering && isEnabled && !reduceMotion ? 1.02 : 1)
            .animation(Tokens.snappy, value: hovering)
            .onHover { hovering = $0 }
    }
}

extension View {
    func pointerLift() -> some View { modifier(PointerLift()) }
}

struct PrimaryButtonStyle: ButtonStyle {
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Tokens.title(compact ? .subheadline : .headline))
            .foregroundStyle(Tokens.onAccent)
            .padding(.horizontal, compact ? Tokens.Space.l : Tokens.Space.xl)
            .padding(.vertical, compact ? Tokens.Space.s : Tokens.Space.m)
            .frame(minHeight: 44)
            .background(Tokens.brandGradient, in: Capsule())
            .shadow(color: Tokens.glow, radius: configuration.isPressed ? 2 : 10, y: 3)
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(Tokens.snappy, value: configuration.isPressed)
            .contentShape(Capsule())
            .pointerLift()
    }
}

struct SecondaryButtonStyle: ButtonStyle {
    var compact = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(Tokens.title(compact ? .subheadline : .headline))
            .foregroundStyle(Tokens.text)
            .padding(.horizontal, compact ? Tokens.Space.l : Tokens.Space.xl)
            .padding(.vertical, compact ? Tokens.Space.s : Tokens.Space.m)
            .frame(minHeight: 44)
            .background(Tokens.surfaceStrong, in: Capsule())
            .overlay(Capsule().strokeBorder(Tokens.stroke))
            .scaleEffect(configuration.isPressed ? 0.96 : 1)
            .opacity(isEnabled ? 1 : 0.4)
            .animation(Tokens.snappy, value: configuration.isPressed)
            .contentShape(Capsule())
            .pointerLift()
    }
}

/// A screen with a back button, a title and scrolling content.
struct ScreenScaffold<Content: View, Trailing: View>: View {
    let title: String
    var scrolls = true
    /// Asked before going back; returning false keeps the screen open, as when there is unsaved work.
    var canGoBack: (() -> Bool)?
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content
    @Environment(Router.self) private var router
    @Environment(LanguageManager.self) private var lang
    @Environment(AppModel.self) private var model

    var body: some View {
        ZStack {
            ScreenBackground()
            VStack(spacing: 0) {
                HStack(spacing: Tokens.Space.m) {
                    Button {
                        guard canGoBack?() ?? true else { return }
                        model.audio.play(.uiBack)
                        router.pop()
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
                        .font(Tokens.title(.title))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Tokens.Space.m)
                    trailing
                }
                .padding(.horizontal, Tokens.Space.xl)
                .padding(.vertical, Tokens.Space.m)
                if scrolls {
                    ScrollView {
                        content
                            .padding(.horizontal, Tokens.Space.xl)
                            .padding(.bottom, Tokens.Space.xl)
                            .frame(maxWidth: .infinity, alignment: .topLeading)
                    }
                } else {
                    content
                        .padding(.horizontal, Tokens.Space.xl)
                        .padding(.bottom, Tokens.Space.l)
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
            }
        }
    }
}

extension ScreenScaffold where Trailing == EmptyView {
    init(title: String, scrolls: Bool = true, @ViewBuilder content: () -> Content) {
        self.init(title: title, scrolls: scrolls, canGoBack: nil, trailing: { EmptyView() }, content: content)
    }
}

struct SectionHeader: View {
    let text: String

    var body: some View {
        Text(text.uppercased())
            .font(Tokens.body(.caption, weight: .bold))
            .kerning(1.2)
            .foregroundStyle(Tokens.accent)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A row of mutually exclusive choices, used where a system picker would look out of place.
struct ChoiceBar<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    var identifier: String = ""
    @Environment(AppModel.self) private var model

    var body: some View {
        HStack(spacing: Tokens.Space.xs) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button {
                    guard !selected else { return }
                    model.audio.play(.uiToggle)
                    model.haptics.play(.selection)
                    selection = option.value
                } label: {
                    Text(option.label)
                        .font(Tokens.body(.subheadline, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(selected ? Tokens.onAccent : Tokens.text)
                        .padding(.horizontal, Tokens.Space.m)
                        .frame(minHeight: 36)
                        .background {
                            if selected { Capsule().fill(Tokens.brandGradient) }
                        }
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier(identifier.isEmpty ? "" : "\(identifier).\(option.value)")
            }
        }
        .padding(3)
        .background(Tokens.surfaceStrong, in: Capsule())
    }
}

/// A label on the left and a control on the right.
struct SettingRow<Control: View>: View {
    let title: String
    var detail: String?
    @ViewBuilder var control: Control

    var body: some View {
        HStack(alignment: .center, spacing: Tokens.Space.l) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(Tokens.body(.body, weight: .semibold))
                    .foregroundStyle(Tokens.text)
                if let detail {
                    Text(detail)
                        .font(Tokens.body(.caption))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer(minLength: Tokens.Space.m)
            // The words give way before the control does: a clipped choice cannot be read at all.
            control.layoutPriority(1)
        }
        .padding(.vertical, Tokens.Space.s)
    }
}
