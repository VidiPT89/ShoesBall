import SwiftUI

/// The collection: every pair by family, what it does, how worn in it is and which one is on.
struct BootsView: View {
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    /// "all" or the raw value of a family.
    @State private var filter = "all"
    @State private var shown: BootModel?

    private var families: [BootFamily] {
        BootFamily.allCases.filter { filter == "all" || $0.rawValue == filter }
    }

    var body: some View {
        let profile = model.profile.profile
        ScreenScaffold(title: lang.t("menu.boots"), trailing: {
            Text(lang.t("lk.boots.count", profile.ownedBoots.count, BootCatalog.all.count))
                .font(Tokens.number(.subheadline))
                .foregroundStyle(Tokens.textSecondary)
                .accessibilityIdentifier("lk.boots.count")
        }) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                ScrollView(.horizontal, showsIndicators: false) {
                    ChoiceBar(options: [("all", lang.t("lk.filter.all"))] + BootFamily.allCases.map { ($0.rawValue, lang.t("pf.family.\($0.rawValue)")) },
                              selection: $filter, identifier: "lk.family")
                }
                Label(lang.t("lk.boots.neutralNote"), systemImage: "equal.circle.fill")
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                ForEach(families, id: \.self) { family in
                    VStack(alignment: .leading, spacing: Tokens.Space.s) {
                        SectionHeader(text: lang.t("pf.family.\(family.rawValue)"))
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: Tokens.Space.m)], spacing: Tokens.Space.m) {
                            ForEach(BootCatalog.models(in: family)) { boot in
                                BootCard(boot: boot, profile: profile) {
                                    model.audio.play(.uiTap)
                                    shown = boot
                                }
                            }
                        }
                    }
                }
            }
        }
        .sheet(item: $shown) { boot in
            BootDetailView(boot: boot)
                .environment(lang)
                .environment(model)
        }
    }
}

// MARK: - Card

private struct BootCard: View {
    let boot: BootModel
    let profile: Profile
    let open: () -> Void
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        let owned = profile.owns(boot: boot.id)
        let equipped = profile.equippedBoot == boot.id
        Button(action: open) {
            HStack(alignment: .top, spacing: Tokens.Space.m) {
                BootView(model: boot, locked: !owned)
                    .frame(width: 92)
                    .overlay {
                        if !owned {
                            Image(systemName: "lock.fill")
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    }
                    .padding(.top, Tokens.Space.xs)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                    HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
                        Text(verbatim: boot.name)
                            .font(Tokens.title(.headline))
                            .foregroundStyle(owned ? Tokens.text : Tokens.textSecondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                        Spacer(minLength: 0)
                        if equipped {
                            Label(lang.t("lk.boots.equipped"), systemImage: "checkmark.circle.fill")
                                .font(Tokens.body(.caption2, weight: .bold))
                                .foregroundStyle(Tokens.accent)
                                .lineLimit(1)
                                .fixedSize()
                        }
                    }
                    if owned {
                        BootLevelPips(level: profile.level(of: boot.id))
                        BootEffectsList(effects: boot.effects, compact: true)
                    } else {
                        let progress = profile.unlockProgress(boot.unlock)
                        Text(lang.t(Profile.unlockText(boot.unlock)))
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                            .multilineTextAlignment(.leading)
                        HStack(spacing: Tokens.Space.s) {
                            LockerProgressBar(value: Double(progress.current) / Double(max(1, progress.target)), height: 6)
                            Text(verbatim: "\(min(progress.current, progress.target))/\(progress.target)")
                                .font(Tokens.number(.caption2))
                                .foregroundStyle(Tokens.textSecondary)
                        }
                    }
                }
            }
            .padding(Tokens.Space.m)
            .frame(maxWidth: .infinity, minHeight: 104, alignment: .topLeading)
            .background(Tokens.surface, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous)
                .strokeBorder(equipped ? Tokens.amber : Tokens.stroke, lineWidth: equipped ? 2 : 1))
            .contentShape(Rectangle())
        }
        .buttonStyle(TileButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(lang.t(owned ? "lk.boots.open" : "lk.boots.locked"))
        .accessibilityIdentifier("lk.boot.\(boot.id)")
    }
}

// MARK: - Detail

private struct BootDetailView: View {
    let boot: BootModel
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rocking = false

    var body: some View {
        let profile = model.profile.profile
        let owned = profile.owns(boot: boot.id)
        let equipped = profile.equippedBoot == boot.id
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(verbatim: boot.name)
                        .font(Tokens.title(.title2))
                        .foregroundStyle(Tokens.text)
                        .accessibilityAddTraits(.isHeader)
                    Text(lang.t("pf.family.\(boot.family.rawValue)"))
                        .font(Tokens.body(.subheadline, weight: .semibold))
                        .foregroundStyle(Tokens.accent)
                }
                Spacer()
                Button(lang.t("common.close")) { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("lk.boot.close")
            }
            HStack(alignment: .top, spacing: Tokens.Space.xl) {
                VStack(spacing: Tokens.Space.m) {
                    drawing(owned: owned)
                    if equipped {
                        Label(lang.t("lk.boots.equipped"), systemImage: "checkmark.circle.fill")
                            .font(Tokens.title(.subheadline))
                            .foregroundStyle(Tokens.accent)
                            .frame(minHeight: 44)
                            .accessibilityIdentifier("lk.equipped")
                    } else if owned {
                        Button(lang.t("lk.boots.equip")) {
                            model.audio.play(.uiConfirm)
                            model.haptics.play(.selection)
                            model.profile.mutate { _ = $0.equip(boot: boot.id) }
                        }
                        .buttonStyle(PrimaryButtonStyle())
                        .keyboardShortcut(.defaultAction)
                        .accessibilityIdentifier("lk.equip")
                    } else {
                        Label(lang.t("lk.boots.locked"), systemImage: "lock.fill")
                            .font(Tokens.title(.subheadline))
                            .foregroundStyle(Tokens.textSecondary)
                            .frame(minHeight: 44)
                    }
                }
                .frame(width: 240)
                ScrollView {
                    VStack(alignment: .leading, spacing: Tokens.Space.m) {
                        if owned { wear(profile.usage(of: boot.id)) } else { condition(profile) }
                        SectionHeader(text: lang.t("lk.boots.effects"))
                        BootEffectsList(effects: boot.effects)
                        Text(lang.t("lk.boots.neutralNote"))
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        SectionHeader(text: lang.t("lk.boots.trail"))
                        HStack(spacing: Tokens.Space.m) {
                            Capsule()
                                .fill(LinearGradient(colors: [Color(boot.trail, opacity: 0), Color(boot.trail)], startPoint: .leading, endPoint: .trailing))
                                .overlay(Capsule().strokeBorder(Tokens.stroke))
                                .frame(width: 120, height: 14)
                                .accessibilityHidden(true)
                            Text(lang.t("lk.boots.trail.detail"))
                                .font(Tokens.body(.caption))
                                .foregroundStyle(Tokens.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .padding(.horizontal, Tokens.Space.xl)
        .padding(.vertical, Tokens.Space.l)
        // A Mac sheet takes the size of its content; on a phone the sheet already fills the screen.
        #if os(macOS)
        .frame(minWidth: 680, minHeight: 460)
        #endif
        .background(Tokens.background)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.7).repeatForever(autoreverses: true)) { rocking = true }
        }
    }

    /// The pair at poster size, rocking on its studs with the trail behind the heel.
    private func drawing(owned: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous)
                .fill(Tokens.surface)
                .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.l, style: .continuous).strokeBorder(Tokens.stroke))
            if owned {
                VStack(alignment: .leading, spacing: 9) {
                    ForEach([0.9, 0.6, 0.75], id: \.self) { length in
                        Capsule()
                            .fill(LinearGradient(colors: [Color(boot.trail, opacity: 0), Color(boot.trail, opacity: 0.85)], startPoint: .leading, endPoint: .trailing))
                            .frame(width: 110 * length, height: 5)
                            .frame(width: 110, alignment: .trailing)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.leading, Tokens.Space.s)
                .accessibilityHidden(true)
            }
            BootView(model: boot, locked: !owned)
                .frame(width: 190)
                .rotationEffect(.degrees(reduceMotion ? 0 : (rocking ? 4 : -4)), anchor: .bottom)
                .shadow(color: Tokens.scrim.opacity(0.25), radius: 8, y: 6)
        }
        .frame(height: 156)
    }

    /// Level and marks of a pair in the collection.
    private func wear(_ usage: BootUsage) -> some View {
        let level = usage.level
        return VStack(alignment: .leading, spacing: Tokens.Space.s) {
            HStack(spacing: Tokens.Space.m) {
                Text(lang.t("lk.boots.level", level))
                    .font(Tokens.title(.headline))
                    .foregroundStyle(Tokens.text)
                BootLevelPips(level: level)
            }
            if level < BootCatalog.maxLevel {
                let floor = BootCatalog.levelThresholds[level - 1], next = BootCatalog.levelThresholds[level]
                LockerProgressBar(value: Double(usage.matches - floor) / Double(max(1, next - floor)))
                Text(lang.t("lk.boots.nextLevel", level + 1, next - usage.matches))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
            } else {
                Text(lang.t("lk.boots.maxLevel"))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
            }
            SectionHeader(text: lang.t("lk.boots.marks"))
                .padding(.top, Tokens.Space.xs)
            HStack(spacing: Tokens.Space.s) {
                LockerFigure(value: String(usage.matches), label: lang.t("pf.stat.matches"))
                LockerFigure(value: String(usage.goals), label: lang.t("pf.stat.goals"))
                LockerFigure(value: String(usage.assists), label: lang.t("pf.stat.assists"))
                LockerFigure(value: String(usage.trophies), label: lang.t("pf.stat.trophies"))
            }
            HStack(alignment: .firstTextBaseline, spacing: Tokens.Space.s) {
                Text(lang.t("lk.boots.seasons"))
                    .font(Tokens.body(.subheadline, weight: .semibold))
                    .foregroundStyle(Tokens.text)
                Text(verbatim: usage.seasons.isEmpty ? "-" : usage.seasons.sorted().map(String.init).joined(separator: ", "))
                    .font(Tokens.number(.subheadline))
                    .foregroundStyle(Tokens.textSecondary)
            }
            .accessibilityElement(children: .combine)
        }
    }

    /// What still has to be done for a pair that is not in the collection yet.
    private func condition(_ profile: Profile) -> some View {
        let progress = profile.unlockProgress(boot.unlock)
        return VStack(alignment: .leading, spacing: Tokens.Space.s) {
            SectionHeader(text: lang.t("lk.boots.howTo"))
            Text(lang.t(Profile.unlockText(boot.unlock)))
                .font(Tokens.body(.body, weight: .semibold))
                .foregroundStyle(Tokens.text)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: Tokens.Space.s) {
                LockerProgressBar(value: Double(progress.current) / Double(max(1, progress.target)))
                Text(verbatim: "\(min(progress.current, progress.target))/\(progress.target)")
                    .font(Tokens.number(.caption))
                    .foregroundStyle(Tokens.textSecondary)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(lang.t("lk.progress", min(progress.current, progress.target), progress.target))
        }
    }
}
