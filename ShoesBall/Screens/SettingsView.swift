import SwiftUI

struct SettingsView: View {
    @Environment(AppSettings.self) private var settings
    @Environment(LanguageManager.self) private var lang
    @Environment(AppModel.self) private var model
    @State private var section: Section = .general
    @State private var rebinding: GameAction?

    enum Section: String, CaseIterable, Identifiable {
        case general, match, controls, audio, accessibility, data

        var id: String { rawValue }

        var icon: String {
            switch self {
            case .general: return "globe"
            case .match: return "sportscourt"
            case .controls: return "gamecontroller"
            case .audio: return "speaker.wave.2"
            case .accessibility: return "accessibility"
            case .data: return "externaldrive"
            }
        }
    }

    var body: some View {
        @Bindable var settings = settings
        ScreenScaffold(title: lang.t("settings.title"), scrolls: false) {
            HStack(alignment: .top, spacing: Tokens.Space.l) {
                VStack(spacing: Tokens.Space.s) {
                    ForEach(Section.allCases) { item in
                        Button {
                            model.audio.play(.uiTap)
                            section = item
                        } label: {
                            HStack(spacing: Tokens.Space.m) {
                                Image(systemName: item.icon).frame(width: 24)
                                Text(lang.t("settings.section." + item.rawValue))
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.7)
                                Spacer(minLength: 0)
                            }
                            .font(Tokens.body(.body, weight: .semibold))
                            .foregroundStyle(section == item ? Tokens.onAccent : Tokens.text)
                            .padding(.horizontal, Tokens.Space.m)
                            .frame(minHeight: 44)
                            .background {
                                RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                                    .fill(section == item ? AnyShapeStyle(Tokens.brandGradient) : AnyShapeStyle(Tokens.surface))
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(section == item ? .isSelected : [])
                        .accessibilityIdentifier("settings.section." + item.rawValue)
                    }
                    Spacer(minLength: 0)
                }
                .frame(width: 230)

                ScrollView {
                    Card {
                        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                            switch section {
                            case .general: general(data: $settings.data)
                            case .match: match(data: $settings.data)
                            case .controls: controls(data: $settings.data)
                            case .audio: audio(data: $settings.data)
                            case .accessibility: accessibility(data: $settings.data)
                            case .data: SettingsDataView()
                            }
                        }
                    }
                    .padding(.bottom, Tokens.Space.l)
                }
            }
        }
        .onDisappear { model.keyboard.onKeyDown = nil }
    }

    // MARK: - Sections

    @ViewBuilder
    private func general(data: Binding<SettingsData>) -> some View {
        SectionHeader(text: lang.t("settings.section.general"))
        SettingRow(title: lang.t("settings.language"), detail: lang.t("settings.language.detail")) {
            ChoiceBar(options: AppLanguage.allCases.map { ($0, $0.nativeName) }, selection: data.language, identifier: "settings.language")
        }
        Divider().overlay(Tokens.stroke)
        SettingRow(title: lang.t("settings.appearance"), detail: lang.t("settings.appearance.detail")) {
            ChoiceBar(options: AppearanceChoice.allCases.map { ($0, lang.t("settings.appearance." + $0.rawValue)) },
                      selection: data.appearance, identifier: "settings.appearance")
        }
    }

    @ViewBuilder
    private func match(data: Binding<SettingsData>) -> some View {
        SectionHeader(text: lang.t("settings.section.match"))
        SettingRow(title: lang.t("settings.difficulty"), detail: lang.t("settings.difficulty.detail")) {
            Picker("", selection: data.difficulty) {
                ForEach(Difficulty.allCases, id: \.self) { level in
                    Text(lang.t("difficulty.\(level.rawValue)")).tag(level)
                }
            }
            .labelsHidden()
            .accessibilityLabel(lang.t("settings.difficulty"))
        }
        Divider().overlay(Tokens.stroke)
        SettingRow(title: lang.t("settings.halfLength"), detail: lang.t("settings.halfLength.detail")) {
            // The same lengths the match screens offer; a length kept from an earlier version stays on the list.
            let lengths = Set(SettingsData.halfLengths + [data.wrappedValue.halfMinutes]).sorted()
            Picker("", selection: data.halfMinutes) {
                ForEach(lengths, id: \.self) { minutes in
                    Text(lang.t("settings.minutes", minutes)).tag(minutes)
                }
            }
            .labelsHidden()
            .accessibilityLabel(lang.t("settings.halfLength"))
        }
        Divider().overlay(Tokens.stroke)
        SettingRow(title: lang.t("settings.camera"), detail: lang.t("settings.camera.detail")) {
            ChoiceBar(options: CameraChoice.allCases.map { ($0, lang.t("settings.camera." + $0.rawValue)) }, selection: data.camera)
        }
        Divider().overlay(Tokens.stroke)
        SettingRow(title: lang.t("settings.autoSwitch"), detail: lang.t("settings.autoSwitch.detail")) {
            ChoiceBar(options: AutoSwitch.allCases.map { ($0, lang.t("settings.autoSwitch." + $0.rawValue)) }, selection: data.autoSwitch)
        }
        Divider().overlay(Tokens.stroke)
        SettingRow(title: lang.t("settings.passAssist"), detail: lang.t("settings.passAssist.detail")) {
            ChoiceBar(options: AssistLevel.allCases.map { ($0, lang.t("settings.assist." + $0.rawValue)) }, selection: data.passAssist)
        }
        Divider().overlay(Tokens.stroke)
        SettingRow(title: lang.t("settings.shotAssist"), detail: lang.t("settings.shotAssist.detail")) {
            ChoiceBar(options: AssistLevel.allCases.map { ($0, lang.t("settings.assist." + $0.rawValue)) }, selection: data.shotAssist)
        }
        Divider().overlay(Tokens.stroke)
        toggle(lang.t("settings.radar"), lang.t("settings.radar.detail"), data.radar)
        toggle(lang.t("settings.commentary"), lang.t("settings.commentary.detail"), data.commentary)
        toggle(lang.t("settings.replays"), lang.t("settings.replays.detail"), data.replays)
    }

    @ViewBuilder
    private func controls(data: Binding<SettingsData>) -> some View {
        SectionHeader(text: lang.t("settings.controls.touch"))
        slider(lang.t("settings.buttonScale"), nil, data.buttonScale, 0.7...1.4)
        slider(lang.t("settings.buttonOpacity"), nil, data.buttonOpacity, 0.3...1)
        slider(lang.t("settings.buttonOffsetX"), lang.t("settings.buttonOffset.detail"), data.buttonOffsetX, -1...1)
        slider(lang.t("settings.buttonOffsetY"), nil, data.buttonOffsetY, -1...1)
        slider(lang.t("settings.stickSensitivity"), lang.t("settings.stickSensitivity.detail"), data.stickSensitivity, 0.6...1.6)
        toggle(lang.t("settings.leftHanded"), lang.t("settings.leftHanded.detail"), data.leftHanded)
        toggle(lang.t("settings.twoButton"), lang.t("settings.twoButton.detail"), data.twoButton)
        toggle(lang.t("settings.sprintToggle"), lang.t("settings.sprintToggle.detail"), data.sprintToggle)

        SectionHeader(text: lang.t("settings.controls.keyboard")).padding(.top, Tokens.Space.l)
        Text(lang.t("settings.controls.keyboard.detail"))
            .font(Tokens.body(.caption))
            .foregroundStyle(Tokens.textSecondary)
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: Tokens.Space.m)], spacing: Tokens.Space.s) {
            ForEach(GameAction.allCases) { action in
                Button {
                    beginRebinding(action)
                } label: {
                    HStack {
                        Text(lang.t("action." + action.rawValue))
                            .font(Tokens.body(.subheadline, weight: .semibold))
                            .foregroundStyle(Tokens.text)
                        Spacer()
                        Text(rebinding == action ? lang.t("settings.pressKey") : KeyboardMonitor.label(for: settings.data.key(for: action)))
                            .font(Tokens.number(.subheadline, weight: .bold))
                            .foregroundStyle(rebinding == action ? Tokens.onAccent : Tokens.accent)
                            .padding(.horizontal, Tokens.Space.m)
                            .frame(minWidth: 52, minHeight: 30)
                            .background(rebinding == action ? AnyShapeStyle(Tokens.brandGradient) : AnyShapeStyle(Tokens.surfaceStrong),
                                        in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    .padding(.horizontal, Tokens.Space.m)
                    .frame(minHeight: 44)
                    .background(Tokens.backgroundRaised, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        Button(lang.t("settings.resetKeys")) {
            model.audio.play(.uiTap)
            settings.resetKeys()
        }
        .buttonStyle(SecondaryButtonStyle(compact: true))
        .padding(.top, Tokens.Space.s)

        SectionHeader(text: lang.t("settings.controls.gamepad")).padding(.top, Tokens.Space.l)
        Text(lang.t("settings.controls.gamepad.detail"))
            .font(Tokens.body(.subheadline))
            .foregroundStyle(Tokens.textSecondary)
            .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder
    private func audio(data: Binding<SettingsData>) -> some View {
        SectionHeader(text: lang.t("settings.section.audio"))
        slider(lang.t("settings.musicVolume"), nil, data.musicVolume, 0...1)
        slider(lang.t("settings.crowdVolume"), nil, data.crowdVolume, 0...1)
        slider(lang.t("settings.effectsVolume"), nil, data.effectsVolume, 0...1)
        toggle(lang.t("settings.haptics"), lang.t("settings.haptics.detail"), data.haptics)
    }

    @ViewBuilder
    private func accessibility(data: Binding<SettingsData>) -> some View {
        SectionHeader(text: lang.t("settings.section.accessibility"))
        SettingRow(title: lang.t("settings.gameSpeed"), detail: lang.t("settings.gameSpeed.detail")) {
            ChoiceBar(options: [(0.7, "70%"), (0.85, "85%"), (1.0, "100%")], selection: data.gameSpeed)
        }
        Divider().overlay(Tokens.stroke)
        toggle(lang.t("settings.highContrast"), lang.t("settings.highContrast.detail"), data.highContrast)
        toggle(lang.t("settings.largeIndicators"), lang.t("settings.largeIndicators.detail"), data.largeIndicators)
        toggle(lang.t("settings.shapeCoding"), lang.t("settings.shapeCoding.detail"), data.shapeCoding)
        toggle(lang.t("settings.reduceFlashes"), lang.t("settings.reduceFlashes.detail"), data.reduceFlashes)
    }

    // MARK: - Rows

    private func toggle(_ title: String, _ detail: String?, _ value: Binding<Bool>) -> some View {
        SettingRow(title: title, detail: detail) {
            Toggle("", isOn: value)
                .labelsHidden()
                .tint(Tokens.orange)
                .accessibilityLabel(title)
        }
    }

    private func slider(_ title: String, _ detail: String?, _ value: Binding<Double>, _ range: ClosedRange<Double>) -> some View {
        SettingRow(title: title, detail: detail) {
            Slider(value: value, in: range)
                .tint(Tokens.orange)
                .frame(width: 220)
                .accessibilityLabel(title)
        }
    }

    private func beginRebinding(_ action: GameAction) {
        model.audio.play(.uiTap)
        rebinding = action
        model.keyboard.capturing = true
        model.keyboard.onKeyDown = { key in
            model.keyboard.capturing = false
            model.keyboard.onKeyDown = nil
            model.keyboard.releaseAll()
            defer { rebinding = nil }
            // A key can only do one thing: whoever had it takes the key this action is giving up.
            let previous = settings.data.key(for: action)
            if let clash = GameAction.allCases.first(where: { $0 != action && settings.data.key(for: $0) == key }) {
                settings.data.keys[clash.rawValue] = previous
            }
            settings.data.keys[action.rawValue] = key
        }
    }
}

struct AboutView: View {
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(\.openURL) private var openURL

    var body: some View {
        ScreenScaffold(title: lang.t("about.title")) {
            HStack(alignment: .top, spacing: Tokens.Space.l) {
                Card {
                    VStack(spacing: Tokens.Space.m) {
                        LogoView().frame(width: 120, height: 120)
                        Text(Credits.appName)
                            .font(Tokens.display(30))
                            .foregroundStyle(Tokens.brandGradient)
                        Text(lang.t("about.version", Credits.version))
                            .font(Tokens.number(.subheadline))
                            .foregroundStyle(Tokens.textSecondary)
                        Text(verbatim: Credits.developer)
                            .font(Tokens.body(.headline, weight: .semibold))
                            .foregroundStyle(Tokens.text)
                            .padding(.top, Tokens.Space.s)
                        link(Credits.site)
                        link(Credits.github)
                        Button(lang.t("about.presentation")) {
                            withAnimation(Tokens.gentle) { model.showSplash = true }
                        }
                        .buttonStyle(SecondaryButtonStyle())
                        .padding(.top, Tokens.Space.s)
                        .accessibilityIdentifier("about.presentation")
                    }
                    .frame(maxWidth: .infinity)
                }
                .frame(maxWidth: 380)
                Card {
                    VStack(alignment: .leading, spacing: Tokens.Space.m) {
                        SectionHeader(text: lang.t("about.game"))
                        Text(lang.t("about.game.body"))
                        SectionHeader(text: lang.t("about.privacy"))
                        Text(lang.t("about.privacy.body"))
                        SectionHeader(text: lang.t("about.original"))
                        Text(lang.t("about.original.body"))
                    }
                    .font(Tokens.body(.body))
                    .foregroundStyle(Tokens.text)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func link(_ address: String) -> some View {
        Button {
            if let url = URL(string: address) { openURL(url) }
        } label: {
            Text(verbatim: address)
                .font(Tokens.body(.subheadline, weight: .semibold))
                .foregroundStyle(Tokens.accent)
                .frame(minHeight: 32)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}
