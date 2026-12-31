import SwiftUI

/// The colours a new club's kit and crest can be made of.
enum ClubPalette {
    static let colours: [RGB] = [
        RGB(0xDD7400), RGB(0xFCBB00), RGB(0xF7F3EA), RGB(0x0A0A0F), RGB(0xC81E2B), RGB(0x7A0F1E), RGB(0x1D4ED8), RGB(0x0B2A5B),
        RGB(0x38BDF8), RGB(0x15803D), RGB(0x0F3D24), RGB(0x7C3AED), RGB(0xEC4899), RGB(0x94A3B8), RGB(0x8B5A2B), RGB(0x14B8A6),
    ]
}

/// A row of colour swatches to choose one from.
struct SwatchPicker: View {
    let label: String
    @Binding var selection: RGB
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        VStack(alignment: .leading, spacing: Tokens.Space.xs) {
            Text(label)
                .font(Tokens.body(.caption, weight: .semibold))
                .foregroundStyle(Tokens.textSecondary)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 0) {
                    ForEach(Array(ClubPalette.colours.enumerated()), id: \.offset) { index, colour in
                        let selected = colour == selection
                        Button {
                            selection = colour
                        } label: {
                            ZStack {
                                Circle().fill(Color(colour)).frame(width: 32, height: 32)
                                Circle().strokeBorder(selected ? Tokens.accent : Tokens.stroke, lineWidth: selected ? 3 : 1).frame(width: 38, height: 38)
                                // A tick as well as a ring, so the choice does not depend on seeing the colour of the ring.
                                if selected {
                                    Image(systemName: "checkmark").font(.caption.weight(.heavy)).foregroundStyle(Color(colour.contrasting))
                                }
                            }
                            .frame(width: 44, height: 44)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(lang.t("mgr.colour.n", index + 1))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                    }
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(label)
    }
}
