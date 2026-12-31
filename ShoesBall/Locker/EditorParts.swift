import SwiftUI

// MARK: - Drafts and rules

/// What the editor checks before anything is stored. A value left as it was is never questioned:
/// the world may hold names the rules would not let the user type.
enum EditorRules {
    static let nameLength = 2...24
    static let shortNameLength = 2...4
    static let numbers = 1...99

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func nameIssue(_ text: String, original: String, lang: LanguageManager) -> String? {
        let name = trimmed(text)
        if name == original || nameLength.contains(name.count) { return nil }
        return lang.t("lk.editor.error.name", nameLength.lowerBound, nameLength.upperBound)
    }

    static func shortNameIssue(_ text: String, original: String, lang: LanguageManager) -> String? {
        if text == original || (shortNameLength.contains(text.count) && text.allSatisfy(\.isLetter)) { return nil }
        return lang.t("lk.editor.error.shortName", shortNameLength.lowerBound, shortNameLength.upperBound)
    }

    /// A shirt number has to be free at the club; the message says who wears it.
    static func numberIssue(_ text: String, player: Player, squad: [Player], lang: LanguageManager) -> String? {
        guard let number = Int(text), numbers.contains(number) else {
            return lang.t("lk.editor.error.number", numbers.lowerBound, numbers.upperBound)
        }
        if number == player.number { return nil }
        if let other = squad.first(where: { $0.id != player.id && $0.number == number }) {
            return lang.t("lk.editor.error.numberTaken", number, other.fullName)
        }
        return nil
    }
}

struct ClubDraft: Equatable {
    var name: String
    var shortName: String
    var homeKit: Kit
    var awayKit: Kit
    var crest: Crest

    init(_ club: Club) {
        name = club.name
        shortName = club.shortName
        homeKit = club.homeKit
        awayKit = club.awayKit
        crest = club.crest
    }

    /// The edit to store: what was already overridden, plus every field that now differs from the club on screen.
    func override(over existing: ClubOverride?, club: Club) -> ClubOverride {
        var edit = existing ?? ClubOverride()
        let newName = EditorRules.trimmed(name)
        if newName != club.name { edit.name = newName }
        if shortName != club.shortName { edit.shortName = shortName }
        if homeKit != club.homeKit { edit.homeKit = homeKit }
        if awayKit != club.awayKit { edit.awayKit = awayKit }
        if crest != club.crest { edit.crest = crest }
        return edit
    }
}

struct PlayerDraft: Equatable {
    var firstName: String
    var lastName: String
    /// Kept as typed, so that an empty or half-written number can be explained rather than silently replaced.
    var number: String
    var appearance: Appearance

    init(_ player: Player) {
        firstName = player.firstName
        lastName = player.lastName
        number = String(player.number)
        appearance = player.appearance
    }

    func override(over existing: PlayerOverride?, player: Player) -> PlayerOverride {
        var edit = existing ?? PlayerOverride()
        let first = EditorRules.trimmed(firstName), last = EditorRules.trimmed(lastName)
        if first != player.firstName { edit.firstName = first }
        if last != player.lastName { edit.lastName = last }
        if let value = Int(number), value != player.number { edit.number = value }
        if appearance != player.appearance { edit.appearance = appearance }
        return edit
    }
}

// MARK: - Fields

/// A labelled text field with room underneath for what is wrong with it.
struct EditorField: View {
    let title: String
    @Binding var text: String
    var issue: String?
    var identifier: String
    var numeric = false

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            Text(title)
                .font(Tokens.body(.caption, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
            TextField("", text: $text)
                .textFieldStyle(.plain)
                .font(Tokens.body(.body, weight: .semibold))
                .foregroundStyle(Tokens.text)
                .autocorrectionDisabled()
                #if os(iOS)
                .textInputAutocapitalization(.words)
                .keyboardType(numeric ? .numberPad : .default)
                #endif
                .padding(.horizontal, Tokens.Space.m)
                .frame(minHeight: 44)
                .background(Tokens.surfaceStrong, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                    .strokeBorder(issue == nil ? Tokens.stroke : Tokens.negative, lineWidth: issue == nil ? 1 : 1.5))
                .accessibilityLabel(title)
                .accessibilityIdentifier(identifier)
            if let issue {
                Label(issue, systemImage: "exclamationmark.triangle.fill")
                    .font(Tokens.body(.caption, weight: .semibold))
                    .foregroundStyle(Tokens.negative)
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityIdentifier("\(identifier).issue")
            }
        }
    }
}

/// One of several drawn options: a square tile that carries a ring when chosen.
struct OptionTile<Content: View>: View {
    let selected: Bool
    let label: String
    var identifier = ""
    let action: () -> Void
    @ViewBuilder var content: Content
    @Environment(AppModel.self) private var model

    var body: some View {
        Button {
            guard !selected else { return }
            model.audio.play(.uiToggle)
            model.haptics.play(.selection)
            action()
        } label: {
            content
                .padding(5)
                .frame(width: 48, height: 48)
                .background(selected ? Tokens.amber.opacity(0.22) : Tokens.surfaceStrong, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                    .strokeBorder(selected ? Tokens.amber : Tokens.stroke, lineWidth: selected ? 2.5 : 1))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityAddTraits(selected ? .isSelected : [])
        .accessibilityIdentifier(identifier)
    }
}

/// A caption over a wrapping row of option tiles.
struct OptionRow<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            Text(title)
                .font(Tokens.body(.caption, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: Tokens.Space.s)], alignment: .leading, spacing: Tokens.Space.s) {
                content
            }
        }
    }
}

// MARK: - Colours

struct ColourSlot: Identifiable {
    let id: String
    let label: String
    let colour: Binding<RGB>
}

/// The colours of a kit or a crest: pick which one to change, then a swatch or any colour from the system picker.
struct ColourSlots: View {
    let slots: [ColourSlot]
    let identifier: String
    @State private var active = 0
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        let index = min(active, slots.count - 1)
        let current = slots[index].colour
        VStack(alignment: .leading, spacing: Tokens.Space.s) {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Tokens.Space.s) {
                    ForEach(Array(slots.enumerated()), id: \.element.id) { offset, slot in
                        let selected = offset == index
                        Button {
                            guard !selected else { return }
                            model.audio.play(.uiToggle)
                            active = offset
                        } label: {
                            HStack(spacing: Tokens.Space.s) {
                                Circle()
                                    .fill(Color(slot.colour.wrappedValue))
                                    .overlay(Circle().strokeBorder(Tokens.outline))
                                    .frame(width: 22, height: 22)
                                Text(slot.label)
                                    .font(Tokens.body(.subheadline, weight: .semibold))
                                    .foregroundStyle(Tokens.text)
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, Tokens.Space.m)
                            .frame(minHeight: 44)
                            .background(selected ? Tokens.amber.opacity(0.22) : Tokens.surfaceStrong, in: Capsule())
                            .overlay(Capsule().strokeBorder(selected ? Tokens.amber : Tokens.stroke, lineWidth: selected ? 2 : 1))
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        .accessibilityIdentifier("\(identifier).\(slot.id)")
                    }
                }
                // Room for the ring of the chosen slot, which the scroll view would otherwise clip.
                .padding(2)
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 44), spacing: 2)], alignment: .leading, spacing: 2) {
                ForEach(Array(Tokens.editorPalette.enumerated()), id: \.offset) { offset, swatch in
                    let selected = swatch == current.wrappedValue
                    Button {
                        model.audio.play(.uiToggle)
                        current.wrappedValue = swatch
                    } label: {
                        Circle()
                            .fill(Color(swatch))
                            .overlay(Circle().strokeBorder(Tokens.outline))
                            .frame(width: 30, height: 30)
                            .padding(4)
                            .overlay(Circle().strokeBorder(selected ? Tokens.accent : .clear, lineWidth: 2.5))
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(lang.t("lk.editor.swatch", offset + 1))
                    .accessibilityAddTraits(selected ? .isSelected : [])
                    .accessibilityIdentifier("\(identifier).swatch.\(offset)")
                }
            }
            HStack(spacing: Tokens.Space.m) {
                Text(lang.t("lk.editor.colour.other"))
                    .font(Tokens.body(.subheadline))
                    .foregroundStyle(Tokens.textSecondary)
                ColorPicker(lang.t("lk.editor.colour.other"),
                            selection: Binding(get: { Color(current.wrappedValue) }, set: { current.wrappedValue = RGB($0) }),
                            supportsOpacity: false)
                    .labelsHidden()
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityIdentifier("\(identifier).picker")
            }
        }
    }
}

extension RGB {
    /// The 8-bit sRGB colour nearest to what the system picker hands back, whatever colour space it used.
    init(_ colour: Color) {
        let resolved = colour.resolve(in: EnvironmentValues())
        func channel(_ value: Float) -> UInt8 { UInt8(clamp((Double(value) * 255).rounded(), 0, 255)) }
        self.init(r: channel(resolved.red), g: channel(resolved.green), b: channel(resolved.blue))
    }
}
