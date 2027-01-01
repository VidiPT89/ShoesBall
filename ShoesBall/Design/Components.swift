import SwiftUI

/// The backdrop every menu screen sits on: a floodlit glow from one corner, the green of the turf from the other,
/// and the lines of a pitch fading into the distance.
struct ScreenBackground: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Tokens.backgroundRaised, Tokens.background], startPoint: .top, endPoint: .bottom)
            GeometryReader { geo in
                let w = geo.size.width, h = geo.size.height
                Circle()
                    .fill(RadialGradient(colors: [Tokens.glow, .clear], center: .center, startRadius: 0, endRadius: w * 0.42))
                    .frame(width: w * 0.84, height: w * 0.84)
                    .position(x: w * 0.96, y: -h * 0.12)
                Circle()
                    .fill(RadialGradient(colors: [Tokens.turfGlow, .clear], center: .center, startRadius: 0, endRadius: w * 0.4))
                    .frame(width: w * 0.8, height: w * 0.8)
                    .position(x: w * 0.02, y: h * 1.12)
                Path { path in
                    let r = h * 0.34
                    path.addEllipse(in: CGRect(x: w * 0.5 - r, y: h * 0.5 - r, width: r * 2, height: r * 2))
                    path.addEllipse(in: CGRect(x: w * 0.5 - 3, y: h * 0.5 - 3, width: 6, height: 6))
                    path.move(to: CGPoint(x: w * 0.5, y: 0))
                    path.addLine(to: CGPoint(x: w * 0.5, y: h))
                    path.addRect(CGRect(x: -2, y: h * 0.22, width: w * 0.13, height: h * 0.56))
                    path.addRect(CGRect(x: w * 0.87 + 2, y: h * 0.22, width: w * 0.13, height: h * 0.56))
                }
                .stroke(Tokens.stroke, lineWidth: 1.5)
                .mask(LinearGradient(colors: [.black.opacity(0.25), .black, .black.opacity(0.25)], startPoint: .leading, endPoint: .trailing))
            }
        }
        .ignoresSafeArea()
    }
}

/// The look of anything raised above the backdrop: lit from above, with a bright rim and a soft shadow.
struct RaisedSurface: ViewModifier {
    var radius: CGFloat = Tokens.Radius.m
    var lifted = true

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(Tokens.surfaceGradient, in: shape)
            .overlay(shape.strokeBorder(Tokens.rimGradient, lineWidth: 1))
            .shadow(color: lifted ? Tokens.shadow : .clear, radius: 10, y: 5)
    }
}

extension View {
    func raisedSurface(radius: CGFloat = Tokens.Radius.m, lifted: Bool = true) -> some View {
        modifier(RaisedSurface(radius: radius, lifted: lifted))
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = Tokens.Space.l
    @ViewBuilder var content: Content

    var body: some View {
        content
            .padding(padding)
            .raisedSurface()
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
            // The sheen of a lit edge along the top, so the button reads as something to press.
            .overlay(Capsule().strokeBorder(LinearGradient(colors: [.white.opacity(0.65), .white.opacity(0)], startPoint: .top, endPoint: .center), lineWidth: 1.5))
            .shadow(color: Tokens.glow, radius: configuration.isPressed ? 2 : 12, y: configuration.isPressed ? 1 : 5)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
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
            .background(LinearGradient(colors: [Tokens.surfaceHigh, Tokens.surfaceStrong], startPoint: .top, endPoint: .bottom), in: Capsule())
            .overlay(Capsule().strokeBorder(Tokens.rimGradient, lineWidth: 1))
            .shadow(color: Tokens.shadow.opacity(configuration.isPressed ? 0 : 0.6), radius: 6, y: 3)
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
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
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var arrived = false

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
                            .background(Tokens.surfaceGradient, in: Circle())
                            .overlay(Circle().strokeBorder(Tokens.rimGradient, lineWidth: 1))
                            .shadow(color: Tokens.shadow, radius: 6, y: 3)
                            .contentShape(Circle())
                    }
                    .buttonStyle(TileButtonStyle())
                    .keyboardShortcut(.cancelAction)
                    .accessibilityLabel(lang.t("common.back"))
                    .accessibilityIdentifier("back")
                    Capsule().fill(Tokens.brandGradient).frame(width: 5, height: 28)
                    Text(title)
                        .font(Tokens.title(.title).width(.expanded))
                        .foregroundStyle(Tokens.text)
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .accessibilityAddTraits(.isHeader)
                    Spacer(minLength: Tokens.Space.m)
                    trailing
                }
                .padding(.horizontal, Tokens.Space.xl)
                .padding(.vertical, Tokens.Space.m)
                Group {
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
                // The screen settles into place as it opens.
                .opacity(arrived ? 1 : 0)
                .offset(y: arrived || reduceMotion ? 0 : 14)
            }
        }
        .onAppear { withAnimation(Tokens.spring) { arrived = true } }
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
        HStack(spacing: Tokens.Space.s) {
            Capsule().fill(Tokens.brandGradient).frame(width: 14, height: 4)
            Text(text.uppercased())
                .font(Tokens.label())
                .kerning(0.8)
                .foregroundStyle(Tokens.accent)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

/// A row of mutually exclusive choices, used where a system picker would look out of place.
struct ChoiceBar<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    var identifier: String = ""
    @Environment(AppModel.self) private var model
    @Namespace private var pill

    var body: some View {
        HStack(spacing: Tokens.Space.xs) {
            ForEach(options, id: \.value) { option in
                let selected = option.value == selection
                Button {
                    guard !selected else { return }
                    model.audio.play(.uiToggle)
                    model.haptics.play(.selection)
                    withAnimation(Tokens.snappy) { selection = option.value }
                } label: {
                    Text(option.label)
                        .font(Tokens.body(.subheadline, weight: .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(selected ? Tokens.onAccent : Tokens.text)
                        .padding(.horizontal, Tokens.Space.m)
                        .frame(minHeight: 36)
                        .background {
                            // One pill that slides between the choices.
                            if selected {
                                Capsule().fill(Tokens.brandGradient)
                                    .shadow(color: Tokens.glow, radius: 6, y: 2)
                                    .matchedGeometryEffect(id: "pill", in: pill)
                            }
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
        .overlay(Capsule().strokeBorder(Tokens.stroke))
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
