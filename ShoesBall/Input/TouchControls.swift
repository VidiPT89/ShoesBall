import SwiftUI

/// On-screen stick and buttons. They write straight into the input hub that the match reads every step.
struct TouchControls: View {
    let hub: InputHub
    let hasBall: Bool
    let setPiece: Bool
    @Environment(AppSettings.self) private var settings
    @Environment(LanguageManager.self) private var lang
    @State private var stickOrigin: CGPoint?
    @State private var stickOffset = CGSize.zero

    var body: some View {
        let data = settings.data
        let scale = CGFloat(data.buttonScale)
        GeometryReader { geo in
            let stickSide = HStack(spacing: 0) {
                if data.leftHanded { Color.clear.frame(width: geo.size.width * 0.5) }
                stickArea(radius: 58 * scale)
                    .frame(width: geo.size.width * 0.5)
                if !data.leftHanded { Color.clear.frame(width: geo.size.width * 0.5) }
            }
            ZStack {
                stickSide
                buttons(data: data, scale: scale)
                    .opacity(data.buttonOpacity)
                    .padding(.horizontal, 22)
                    .padding(.bottom, 14)
                    .offset(x: CGFloat(data.buttonOffsetX) * 60, y: CGFloat(-data.buttonOffsetY) * 50)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: data.leftHanded ? .bottomLeading : .bottomTrailing)
            }
        }
        .onDisappear { hub.touch = PadInput() }
    }

    private func stickArea(radius: CGFloat) -> some View {
        ZStack {
            Color.clear.contentShape(Rectangle())
            if let origin = stickOrigin {
                Circle()
                    .fill(Tokens.ink.opacity(0.28))
                    .overlay(Circle().strokeBorder(Tokens.warmWhite.opacity(0.5), lineWidth: 2))
                    .frame(width: radius * 2, height: radius * 2)
                    .position(origin)
                Circle()
                    .fill(Tokens.brandGradient)
                    .frame(width: radius * 0.9, height: radius * 0.9)
                    .position(x: origin.x + stickOffset.width, y: origin.y + stickOffset.height)
                    .shadow(color: Tokens.glow, radius: 8)
            }
        }
        .opacity(settings.data.buttonOpacity)
        .gesture(
            DragGesture(minimumDistance: 0, coordinateSpace: .local)
                .onChanged { value in
                    if stickOrigin == nil { stickOrigin = value.startLocation }
                    var dx = value.location.x - value.startLocation.x
                    var dy = value.location.y - value.startLocation.y
                    let length = sqrt(dx * dx + dy * dy)
                    if length > radius {
                        dx *= radius / length
                        dy *= radius / length
                    }
                    stickOffset = CGSize(width: dx, height: dy)
                    // Screen y grows downwards; the pitch's grows away from the camera.
                    hub.touch.move = Vec2(Double(dx / radius), Double(-dy / radius))
                }
                .onEnded { _ in
                    stickOrigin = nil
                    stickOffset = .zero
                    hub.touch.move = .zero
                }
        )
        .accessibilityElement()
        .accessibilityLabel(lang.t("controls.stick"))
    }

    @ViewBuilder
    private func buttons(data: SettingsData, scale: CGFloat) -> some View {
        let size = 66 * scale
        if data.twoButton {
            HStack(alignment: .bottom, spacing: 14 * scale) {
                // Without the ball one more small button, to pick another defender.
                // It keeps its place when it is not offered, so the other two never move under the thumb.
                PadButton(title: lang.t("controls.switch"), icon: "arrow.triangle.2.circlepath", size: size * 0.8, tint: Tokens.warmWhite) { hub.touch.switchPlayer = $0 }
                    .opacity(hasBall || setPiece ? 0 : 1)
                    .allowsHitTesting(!hasBall && !setPiece)
                    .accessibilityHidden(hasBall || setPiece)
                PadButton(title: lang.t(hasBall || setPiece ? "controls.pass" : "controls.press"), icon: "arrow.up.right", size: size * 1.2, tint: Tokens.success) { hub.touch.pass = $0 }
                PadButton(title: lang.t(hasBall || setPiece ? "controls.shoot" : "controls.tackle"), icon: "scope", size: size * 1.35, tint: Tokens.danger) { hub.touch.shoot = $0 }
                    .padding(.bottom, 26 * scale)
            }
        } else {
            HStack(alignment: .bottom, spacing: 10 * scale) {
                VStack(spacing: 10 * scale) {
                    PadButton(title: lang.t("controls.switch"), icon: "arrow.triangle.2.circlepath", size: size * 0.72, tint: Tokens.warmWhite) { hub.touch.switchPlayer = $0 }
                    PadButton(title: lang.t("controls.modifier"), icon: "sparkles", size: size * 0.72, tint: Tokens.info) { hub.touch.modifier = $0 }
                    PadButton(title: lang.t("controls.sprint"), icon: "hare.fill", size: size * 0.95, tint: Tokens.amber) { hub.touch.sprint = $0 }
                }
                VStack(spacing: 6 * scale) {
                    PadButton(title: lang.t(hasBall || setPiece ? "controls.lob" : "controls.keeper"), icon: "arrow.up.forward.circle", size: size, tint: Tokens.info) { hub.touch.lob = $0 }
                    HStack(spacing: size * 0.95) {
                        PadButton(title: lang.t(hasBall || setPiece ? "controls.through" : "controls.slide"), icon: "arrow.up.right.circle", size: size, tint: Tokens.amber) { hub.touch.through = $0 }
                        PadButton(title: lang.t(hasBall || setPiece ? "controls.shoot" : "controls.tackle"), icon: "scope", size: size, tint: Tokens.danger) { hub.touch.shoot = $0 }
                    }
                    PadButton(title: lang.t(hasBall || setPiece ? "controls.pass" : "controls.press"), icon: "arrow.up.right", size: size, tint: Tokens.success) { hub.touch.pass = $0 }
                }
            }
        }
    }
}

/// A round button that reports when it goes down and when it comes back up.
struct PadButton: View {
    let title: String
    let icon: String
    let size: CGFloat
    let tint: Color
    let onChange: (Bool) -> Void
    @State private var pressed = false

    var body: some View {
        VStack(spacing: 1) {
            Image(systemName: icon)
                .font(.system(size: size * 0.3, weight: .bold))
            Text(title)
                .font(.system(size: max(9, size * 0.155), weight: .bold, design: .rounded))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .foregroundStyle(pressed ? Tokens.ink : tint)
        .frame(width: size, height: size)
        .background(Circle().fill(pressed ? AnyShapeStyle(tint) : AnyShapeStyle(Tokens.ink.opacity(0.5))))
        .overlay(Circle().strokeBorder(tint.opacity(0.85), lineWidth: 2))
        .scaleEffect(pressed ? 0.93 : 1)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    guard !pressed else { return }
                    pressed = true
                    onChange(true)
                }
                .onEnded { _ in
                    pressed = false
                    onChange(false)
                }
        )
        .onDisappear { if pressed { onChange(false) } }
        .accessibilityElement()
        .accessibilityLabel(title)
        .accessibilityAddTraits(.isButton)
    }
}
