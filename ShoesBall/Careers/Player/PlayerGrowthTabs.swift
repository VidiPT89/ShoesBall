import SwiftUI

/// Training between matches: up to three sessions a week, each with a focus.
struct PlayerTrainingTab: View {
    let session: PlayerSession
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private var career: PlayerCareer { session.career }

    private var focuses: [PlayerTrainingFocus] {
        let keeper = career.player?.position == .gk
        return PlayerTrainingFocus.allCases.filter { $0 == .physical || ($0 == .goalkeeping) == keeper }
    }

    /// Why no session can be held right now, if that is the case.
    private var blocked: String? {
        if career.retired { return "plr.training.retired" }
        if (career.player?.injuryDays ?? 0) > 0 { return "plr.training.injured" }
        if career.trainingSessionsLeft == 0 { return "plr.training.none" }
        return nil
    }

    var body: some View {
        let left = career.trainingSessionsLeft
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                HStack(spacing: Tokens.Space.m) {
                    SectionHeader(text: lang.t("plr.training.week"))
                    HStack(spacing: Tokens.Space.xs) {
                        ForEach(0..<PlayerCareer.trainingSessionsPerWeek, id: \.self) { i in
                            Image(systemName: i < left ? "circle.fill" : "circle")
                                .font(.caption)
                                .foregroundStyle(i < left ? Tokens.orange : Tokens.textFaint)
                        }
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(lang.t("plr.training.left", left))
                    .accessibilityIdentifier("plr.training.left")
                }
                Text(lang.t("plr.training.left", left))
                    .font(Tokens.body(.subheadline, weight: .semibold))
                    .foregroundStyle(Tokens.text)
                Text(lang.t(blocked ?? "plr.training.detail"))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(blocked == nil ? Tokens.textSecondary : Tokens.negative)
                    .fixedSize(horizontal: false, vertical: true)
                if let result = session.trainingResult { outcome(result) }
                if let drill = session.onPlayDrill {
                    Button(lang.t("plr.training.drill")) {
                        model.audio.play(.uiConfirm)
                        drill()
                    }
                    .buttonStyle(PrimaryButtonStyle(compact: true))
                    .disabled(blocked != nil)
                    .accessibilityIdentifier("plr.drill")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 230), spacing: Tokens.Space.m)], spacing: Tokens.Space.m) {
            ForEach(focuses, id: \.self) { focus in
                focusCard(focus)
            }
        }
    }

    private func outcome(_ result: PlayerTrainingResult) -> some View {
        HStack(spacing: Tokens.Space.m) {
            Image(systemName: "checkmark.seal.fill").foregroundStyle(Tokens.positive)
            VStack(alignment: .leading, spacing: 1) {
                Text(lang.t("plr.training.gained", result.xp))
                    .font(Tokens.body(.subheadline, weight: .bold))
                    .foregroundStyle(Tokens.text)
                if let raised = result.raised {
                    Text(lang.t("plr.training.raised", lang.t("pc.attr.\(raised.rawValue)")))
                        .font(Tokens.body(.caption, weight: .semibold))
                        .foregroundStyle(Tokens.positive)
                }
            }
        }
        .padding(Tokens.Space.m)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Tokens.surfaceStrong, in: RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous))
        .transition(.opacity)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("plr.training.result")
    }

    private func focusCard(_ focus: PlayerTrainingFocus) -> some View {
        let count = career.trainingCounts[focus.rawValue] ?? 0
        let next = focus.attributes[(count / 4) % focus.attributes.count]
        return Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                Text(lang.t(focus.key))
                    .font(Tokens.title(.headline))
                    .foregroundStyle(Tokens.text)
                Text(focus.attributes.map { lang.t("pc.attr.\($0.rawValue)") }.joined(separator: ", "))
                    .font(Tokens.body(.caption))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(minHeight: 32, alignment: .topLeading)
                MeterBar(value: Double(count % 4) / 4, height: 10)
                Text(lang.t("plr.training.next", lang.t("pc.attr.\(next.rawValue)"), 4 - count % 4))
                    .font(Tokens.body(.caption2))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                Button(lang.t("plr.training.train")) {
                    model.audio.play(.uiConfirm)
                    model.haptics.play(.light)
                    withAnimation(Tokens.gentle) { session.train(focus) }
                }
                .buttonStyle(SecondaryButtonStyle(compact: true))
                .disabled(blocked != nil)
                .accessibilityIdentifier("plr.train.\(focus.rawValue)")
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

/// The skill tree, branch by branch, and the traits earned on the pitch.
struct PlayerSkillsTab: View {
    let session: PlayerSession
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var selected: PlayerSkillNode?
    /// The node that has just been unlocked, while its flourish plays.
    @State private var celebrated: String?

    private var career: PlayerCareer { session.career }

    var body: some View {
        let position = career.player?.position ?? .st
        let open = PlayerSkillBranch.available(for: position)
        HStack {
            SectionHeader(text: lang.t("plr.skills.tree"))
            Text(lang.t("plr.xp", career.xp))
                .font(Tokens.number(.subheadline, weight: .heavy))
                .foregroundStyle(Tokens.accent)
                .accessibilityIdentifier("plr.skills.xp")
        }
        ForEach(PlayerSkillBranch.allCases.sorted { open.contains($0) && !open.contains($1) }, id: \.self) { branch in
            branchCard(branch, open: open.contains(branch))
        }
        traits
            .sheet(item: $selected) { node in
                SkillDetail(session: session, node: node) { unlock(node) }
                    .environment(lang)
                    .environment(model)
            }
    }

    private func unlock(_ node: PlayerSkillNode) {
        guard session.unlockSkill(node.id) else { return }
        model.audio.play(.uiConfirm)
        model.haptics.play(.goal)
        selected = nil
        guard !reduceMotion else { return }
        withAnimation(Tokens.snappy) { celebrated = node.id }
        Task {
            try? await Task.sleep(for: .seconds(0.9))
            withAnimation(Tokens.gentle) { celebrated = nil }
        }
    }

    private func branchCard(_ branch: PlayerSkillBranch, open: Bool) -> some View {
        let nodes = PlayerSkillTree.nodes(in: branch)
        return Card(padding: Tokens.Space.m) {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                HStack(spacing: Tokens.Space.s) {
                    Text(lang.t(branch.nameKey))
                        .font(Tokens.title(.headline))
                        .foregroundStyle(open ? Tokens.text : Tokens.textFaint)
                    if !open {
                        Label(lang.t(branch.isGoalkeeping ? "plr.skills.keepersOnly" : "plr.skills.outfieldOnly"), systemImage: "lock.fill")
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.textFaint)
                    }
                }
                if open {
                    // The shape of every branch: one step, two paths that split and meet again, a capstone.
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(alignment: .center, spacing: Tokens.Space.xs) {
                            nodeButton(nodes[0])
                            link
                            VStack(spacing: Tokens.Space.s) {
                                HStack(spacing: Tokens.Space.xs) {
                                    nodeButton(nodes[1])
                                    link
                                    nodeButton(nodes[3])
                                }
                                nodeButton(nodes[2])
                            }
                            link
                            nodeButton(nodes[4])
                            link
                            nodeButton(nodes[5])
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("plr.branch.\(branch.rawValue)")
    }

    private var link: some View {
        Image(systemName: "chevron.right")
            .font(.caption2.weight(.bold))
            .foregroundStyle(Tokens.textFaint)
            .accessibilityHidden(true)
    }

    private func nodeButton(_ node: PlayerSkillNode) -> some View {
        let state = career.skillState(node.id) ?? .wrongPosition
        let unlocked = state == .unlocked
        let available = state == .available
        let icon = unlocked ? "checkmark.circle.fill" : (available ? "plus.circle.fill" : "lock.fill")
        return Button {
            model.audio.play(.uiTap)
            selected = node
        } label: {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Image(systemName: icon)
                    Text(lang.t(node.nameKey)).lineLimit(1).minimumScaleFactor(0.7)
                }
                .font(Tokens.body(.caption, weight: .bold))
                Text(unlocked ? lang.t("plr.skills.unlocked") : lang.t("plr.xp", node.cost))
                    .font(Tokens.number(.caption2))
                    .opacity(0.85)
            }
            .foregroundStyle(unlocked ? Tokens.onAccent : (available ? Tokens.text : Tokens.textSecondary))
            .padding(.horizontal, Tokens.Space.s)
            .frame(width: 128, alignment: .leading)
            .frame(minHeight: 44)
            .background {
                let shape = RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                if unlocked { shape.fill(Tokens.brandGradient) } else { shape.fill(Tokens.surfaceStrong) }
            }
            .overlay(RoundedRectangle(cornerRadius: Tokens.Radius.s, style: .continuous)
                .strokeBorder(available ? Tokens.accent : Tokens.stroke, lineWidth: available ? 2 : 1))
            .scaleEffect(celebrated == node.id ? 1.14 : 1)
            .shadow(color: celebrated == node.id ? Tokens.glow : .clear, radius: 14)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityValue(lang.t(unlocked ? "plr.skills.unlocked" : (available ? "plr.skills.available" : "plr.skills.locked")))
        .accessibilityIdentifier("plr.skill.\(node.id)")
    }

    // MARK: Traits

    @ViewBuilder
    private var traits: some View {
        let feats = career.feats
        let pending = PlayerTrait.allCases.filter { !career.traits.contains($0) }.sorted {
            let a = $0.progress(feats), b = $1.progress(feats)
            return Double(a.current) / Double(max(1, a.target)) > Double(b.current) / Double(max(1, b.target))
        }
        Card {
            VStack(alignment: .leading, spacing: Tokens.Space.m) {
                SectionHeader(text: lang.t("plr.traits"))
                if career.traits.isEmpty {
                    Text(lang.t("plr.traits.none"))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                ForEach(career.traits, id: \.self) { trait in
                    HStack(spacing: Tokens.Space.m) {
                        Image(systemName: "sparkles").foregroundStyle(Tokens.accent)
                        VStack(alignment: .leading, spacing: 1) {
                            Text(lang.t(trait.nameKey))
                                .font(Tokens.body(.subheadline, weight: .bold))
                                .foregroundStyle(Tokens.text)
                            Text(effectsText(trait.effects(for: career.player?.position ?? .st)))
                                .font(Tokens.body(.caption))
                                .foregroundStyle(Tokens.positive)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }
                SectionHeader(text: lang.t("plr.traits.next"))
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 250), spacing: Tokens.Space.l)], spacing: Tokens.Space.m) {
                    ForEach(pending, id: \.self) { trait in
                        let progress = trait.progress(feats)
                        VStack(alignment: .leading, spacing: 3) {
                            HStack {
                                Text(lang.t(trait.nameKey))
                                    .font(Tokens.body(.footnote, weight: .bold))
                                    .foregroundStyle(Tokens.text)
                                Spacer(minLength: Tokens.Space.s)
                                Text(verbatim: "\(min(progress.current, progress.target)) / \(progress.target)")
                                    .font(Tokens.number(.caption))
                                    .foregroundStyle(Tokens.textSecondary)
                            }
                            Text(lang.t(trait.featKey))
                                .font(Tokens.body(.caption))
                                .foregroundStyle(Tokens.textSecondary)
                                .lineLimit(2)
                            MeterBar(value: Double(progress.current) / Double(max(1, progress.target)), tint: Tokens.amber, height: 10)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func effectsText(_ effects: [PlayerSkillEffect]) -> String {
        effects.map { "+\($0.amount) \(lang.t("pc.attr.\($0.attribute.rawValue)"))" }.joined(separator: ", ")
    }
}

/// One node of the tree in full: what it gives, what it costs and what stands in the way.
private struct SkillDetail: View {
    let session: PlayerSession
    let node: PlayerSkillNode
    let onUnlock: () -> Void
    @Environment(LanguageManager.self) private var lang
    @Environment(\.dismiss) private var dismiss
    @State private var confirming = false

    var body: some View {
        let state = session.career.skillState(node.id) ?? .wrongPosition
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(lang.t(node.branch.nameKey).uppercased())
                        .font(Tokens.body(.caption, weight: .bold))
                        .kerning(1.2)
                        .foregroundStyle(Tokens.accent)
                    Text(lang.t(node.nameKey))
                        .font(Tokens.title(.title2))
                        .foregroundStyle(Tokens.text)
                }
                Spacer()
                Button(lang.t("common.close")) { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("plr.skill.close")
            }
            ForEach(node.effects, id: \.self) { effect in
                Label {
                    Text(verbatim: "+\(effect.amount) \(lang.t("pc.attr.\(effect.attribute.rawValue)"))")
                } icon: {
                    Image(systemName: "arrow.up.circle.fill")
                }
                .font(Tokens.body(.body, weight: .semibold))
                .foregroundStyle(Tokens.positive)
            }
            Text(lang.t("plr.skills.cost", node.cost, session.career.xp))
                .font(Tokens.number(.subheadline))
                .foregroundStyle(Tokens.textSecondary)
            Text(message(state))
                .font(Tokens.body(.subheadline))
                .foregroundStyle(Tokens.text)
                .fixedSize(horizontal: false, vertical: true)
            if state == .available {
                Button(lang.t("plr.skills.unlock")) { confirming = true }
                    .buttonStyle(PrimaryButtonStyle())
                    .keyboardShortcut(.defaultAction)
                    .accessibilityIdentifier("plr.skill.unlock")
            }
            Spacer(minLength: 0)
        }
        .padding(Tokens.Space.xl)
        .frame(minWidth: 320, maxWidth: .infinity, minHeight: 300, alignment: .topLeading)
        .background(Tokens.background)
        .presentationDetents([.medium, .large])
        .confirmationDialog(lang.t("plr.skills.unlock.confirm", lang.t(node.nameKey), node.cost), isPresented: $confirming, titleVisibility: .visible) {
            Button(lang.t("plr.skills.unlock")) { onUnlock() }
            Button(lang.t("common.cancel"), role: .cancel) {}
        }
    }

    private func message(_ state: PlayerSkillState) -> String {
        switch state {
        case .unlocked: return lang.t("plr.skills.state.unlocked")
        case .available: return lang.t("plr.skills.state.available")
        case .wrongPosition: return lang.t("plr.skills.state.wrongPosition")
        case .notEnoughXP(let missing): return lang.t("plr.skills.state.xp", missing)
        case .missingPrerequisites(let ids):
            let names = ids.compactMap { PlayerSkillTree.node($0) }.map { lang.t($0.nameKey) }.joined(separator: ", ")
            return lang.t("plr.skills.state.prerequisites", names)
        }
    }
}
