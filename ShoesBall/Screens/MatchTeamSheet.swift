import SwiftUI

/// Substitutions, positions and tactics during a match.
struct MatchTeamSheet: View {
    let session: MatchSession
    let team: Int
    @Environment(LanguageManager.self) private var lang
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var selected: Int?
    @State private var message = ""

    var body: some View {
        let _ = session.sheetVersion
        let state = session.state
        let squad = state.teams[team].squad.map { state.players[$0] }
        let onPitch = squad.filter(\.onPitch).sorted { $0.slot < $1.slot }
        let bench = squad.filter { !$0.onPitch }
        let tactic = state.teams[team].tactic
        VStack(alignment: .leading, spacing: Tokens.Space.m) {
            HStack {
                Text(lang.t("match.team")).font(Tokens.title(.title2)).foregroundStyle(Tokens.text)
                Spacer()
                Text(lang.t("team.subsLeft", max(0, session.engine.substitutionsAllowed(team: team) - state.teams[team].substitutionsMade)))
                    .font(Tokens.number(.subheadline))
                    .foregroundStyle(Tokens.textSecondary)
                Button(lang.t("common.close")) { dismiss() }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .keyboardShortcut(.cancelAction)
            }
            HStack(spacing: Tokens.Space.l) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.t("tactic.mentality")).font(Tokens.body(.caption, weight: .bold)).foregroundStyle(Tokens.textSecondary)
                    Picker("", selection: Binding(get: { tactic.mentality }, set: { value in
                        var t = tactic
                        t.mentality = value
                        session.setTactic(t, team: team)
                    })) {
                        ForEach(Mentality.allCases, id: \.self) { Text(lang.t("mentality.\($0.rawValue)")).tag($0) }
                    }
                    .labelsHidden()
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.t("tactic.formation")).font(Tokens.body(.caption, weight: .bold)).foregroundStyle(Tokens.textSecondary)
                    Picker("", selection: Binding(get: { tactic.formation }, set: { value in
                        var t = tactic
                        t.formation = value
                        session.setTactic(t, team: team)
                    })) {
                        ForEach(Formation.allCases, id: \.self) { Text(verbatim: $0.label).tag($0) }
                    }
                    .labelsHidden()
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.t("plan.title")).font(Tokens.body(.caption, weight: .bold)).foregroundStyle(Tokens.textSecondary)
                    // One choice sets the whole way of playing; the shape on the pitch stays as it is.
                    Picker("", selection: Binding(get: { plan(of: tactic) }, set: { value in
                        guard let value else { return }
                        var t = Tactic.preset(for: value, formation: tactic.formation)
                        t.instructions = tactic.instructions
                        session.setTactic(t, team: team)
                    })) {
                        if plan(of: tactic) == nil { Text(lang.t("plan.custom")).tag(PlayStyle?.none) }
                        ForEach(PlayStyle.allCases, id: \.self) { Text(lang.t("plan." + $0.rawValue)).tag(PlayStyle?.some($0)) }
                    }
                    .labelsHidden()
                    .accessibilityIdentifier("team.plan")
                }
                Spacer()
            }
            Text(message.isEmpty ? lang.t("team.hint") : message)
                .font(Tokens.body(.footnote))
                .foregroundStyle(message.isEmpty ? Tokens.textSecondary : Tokens.accent)
            HStack(alignment: .top, spacing: Tokens.Space.l) {
                column(lang.t("team.onPitch"), players: onPitch, formation: tactic.formation)
                column(lang.t("team.bench"), players: bench, formation: nil)
            }
        }
        .padding(Tokens.Space.xl)
        .frame(minWidth: 640, minHeight: 420)
        .background(Tokens.background)
    }

    /// The ready-made plan the team is playing to, if it is one of them.
    private func plan(of tactic: Tactic) -> PlayStyle? {
        PlayStyle.allCases.first { style in
            var preset = Tactic.preset(for: style, formation: tactic.formation)
            preset.instructions = tactic.instructions
            return preset == tactic
        }
    }

    private func column(_ title: String, players: [MatchPlayer], formation: Formation?) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            SectionHeader(text: title)
            ScrollView {
                VStack(spacing: 4) {
                    ForEach(players, id: \.index) { p in
                        Button { tap(p) } label: { row(p, formation: formation) }
                            .buttonStyle(.plain)
                            .disabled(!p.onPitch && (p.hasPlayed || p.sentOff))
                    }
                }
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func row(_ p: MatchPlayer, formation: Formation?) -> some View {
        let slots = formation?.slots ?? []
        let position = p.onPitch && slots.indices.contains(p.slot) ? slots[p.slot].position : p.naturalPosition
        let used = !p.onPitch && (p.hasPlayed || p.sentOff)
        return HStack(spacing: 8) {
            Text(lang.t("pos." + position.rawValue))
                .font(Tokens.number(.caption, weight: .heavy))
                .foregroundStyle(Tokens.onAccent)
                .frame(width: 34, height: 22)
                .background(Tokens.amber, in: RoundedRectangle(cornerRadius: 5))
            Text(verbatim: "\(p.number)")
                .font(Tokens.number(.footnote))
                .foregroundStyle(Tokens.textSecondary)
                .frame(width: 22, alignment: .trailing)
            Text(p.name)
                .font(Tokens.body(.subheadline, weight: .semibold))
                .foregroundStyle(used ? Tokens.textFaint : Tokens.text)
                .lineLimit(1)
            Spacer(minLength: 4)
            if p.yellowCards > 0 { RoundedRectangle(cornerRadius: 2).fill(Tokens.yellowCard).frame(width: 9, height: 13) }
            if p.sentOff { RoundedRectangle(cornerRadius: 2).fill(Tokens.danger).frame(width: 9, height: 13) }
            if p.injured { Image(systemName: "cross.case.fill").font(.caption).foregroundStyle(Tokens.danger) }
            Text(verbatim: "\(p.attributes.overall(for: position))")
                .font(Tokens.number(.footnote))
                .foregroundStyle(Tokens.textSecondary)
            ProgressView(value: clamp(p.condition, 0, 1))
                .tint(p.condition > 0.6 ? Tokens.success : (p.condition > 0.35 ? Tokens.amber : Tokens.danger))
                .frame(width: 44)
                .accessibilityLabel(lang.t("team.condition"))
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 40)
        .background(selected == p.index ? Tokens.amber.opacity(0.25) : Tokens.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(selected == p.index ? Tokens.amber : Tokens.stroke))
        .contentShape(Rectangle())
    }

    private func tap(_ p: MatchPlayer) {
        model.audio.play(.uiTap)
        message = ""
        guard let first = selected, first != p.index else {
            selected = selected == p.index ? nil : p.index
            return
        }
        let a = session.state.players[first]
        selected = nil
        if a.onPitch, p.onPitch {
            session.swap(a.index, p.index)
        } else if a.onPitch != p.onPitch {
            let off = a.onPitch ? a.index : p.index, on = a.onPitch ? p.index : a.index
            guard session.canSubstitute(team: team) else {
                message = lang.t("team.noSubs")
                return
            }
            if session.substitute(team: team, off: off, on: on) {
                message = lang.t("team.subQueued")
            } else {
                message = lang.t("team.noSubs")
            }
        }
    }
}
