import SwiftUI

struct Scoreboard: View {
    let session: MatchSession
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 13, style: .continuous)
        HStack(spacing: 0) {
            team(0)
            // The score sits on its own plate, as on a broadcast caption, and the digits roll when it changes.
            HStack(spacing: 5) {
                Text(verbatim: "\(session.homeGoals)")
                    .contentTransition(.numericText(value: Double(session.homeGoals)))
                    .frame(minWidth: 22)
                    .accessibilityIdentifier("hud.homeGoals")
                Text(verbatim: "–").foregroundStyle(Tokens.warmWhite.opacity(0.45))
                Text(verbatim: "\(session.awayGoals)")
                    .contentTransition(.numericText(value: Double(session.awayGoals)))
                    .frame(minWidth: 22)
                    .accessibilityIdentifier("hud.awayGoals")
            }
            .font(Tokens.number(.title3, weight: .black))
            .padding(.horizontal, 10)
            .frame(minHeight: 38)
            .background(Color.white.opacity(0.1))
            .animation(Tokens.snappy, value: session.homeGoals + session.awayGoals)
            team(1)
            HStack(spacing: 4) {
                Text(session.clockText)
                    .lineLimit(1)
                    .fixedSize()
                    .accessibilityIdentifier("hud.clock")
                if !session.addedText.isEmpty {
                    Text(session.addedText).foregroundStyle(Tokens.ink.opacity(0.6))
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 38)
            .background(Tokens.brandGradient)
            .foregroundStyle(Tokens.ink)
        }
        .font(Tokens.number(.headline, weight: .heavy))
        .foregroundStyle(Tokens.warmWhite)
        .background(LinearGradient(colors: [Color(hex: 0x1B1E31, opacity: 0.94), Color(hex: 0x06070E, opacity: 0.94)], startPoint: .top, endPoint: .bottom))
        .clipShape(shape)
        .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.35), .white.opacity(0.06)], startPoint: .top, endPoint: .bottom)))
        .shadow(color: .black.opacity(0.45), radius: 10, y: 4)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Text(verbatim: "\(session.teamName(0)) \(session.homeGoals), \(session.teamName(1)) \(session.awayGoals), \(session.clockText)"))
    }

    private func team(_ index: Int) -> some View {
        HStack(spacing: 7) {
            if index == 1 { Spacer(minLength: 0) }
            if index == 0 { kit(index) }
            Text(session.shortName(index)).font(Tokens.label(.subheadline))
            if index == 1 { kit(index) }
            if index == 0 { Spacer(minLength: 0) }
        }
        .padding(.horizontal, 9)
        .frame(width: 86, height: 38)
    }

    /// The colours of a side, first and second, as a small flag.
    private func kit(_ index: Int) -> some View {
        let kit = session.state.teams[index].kit
        return VStack(spacing: 0) {
            Color(kit.primary)
            Color(kit.secondary)
        }
        .frame(width: 8, height: 22)
        .clipShape(RoundedRectangle(cornerRadius: 2.5, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 2.5, style: .continuous).strokeBorder(Color.white.opacity(0.45), lineWidth: 0.5))
    }
}

struct RadarView: View {
    let session: MatchSession
    @Environment(AppSettings.self) private var settings

    var body: some View {
        let shapes = settings.data.shapeCoding
        let home = Color(session.state.teams[0].kit.primary)
        let away = Color(session.state.teams[1].kit.primary)
        let flipped = false
        Canvas { context, size in
            let field = CGRect(origin: .zero, size: size)
            context.fill(Path(roundedRect: field, cornerRadius: 6), with: .color(Tokens.pitchDeep.opacity(0.6)))
            var lines = Path()
            lines.addRect(field.insetBy(dx: 1, dy: 1))
            lines.move(to: CGPoint(x: size.width / 2, y: 1))
            lines.addLine(to: CGPoint(x: size.width / 2, y: size.height - 1))
            context.stroke(lines, with: .color(.white.opacity(0.45)), lineWidth: 1)
            func point(_ p: Vec2) -> CGPoint {
                let x = (p.x / Pitch.length + 0.5) * (flipped ? -1 : 1)
                return CGPoint(x: CGFloat(x) * size.width, y: CGFloat(0.5 - p.y / Pitch.width) * size.height)
            }
            for dot in session.radar {
                let c = point(dot.pos)
                let r: CGFloat = dot.controlled ? 4.5 : 3.2
                let rect = CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)
                let colour = dot.team == 0 ? home : away
                var path = Path()
                if shapes, dot.team == 1 {
                    path.move(to: CGPoint(x: c.x, y: c.y - r * 1.2))
                    path.addLine(to: CGPoint(x: c.x + r * 1.1, y: c.y + r))
                    path.addLine(to: CGPoint(x: c.x - r * 1.1, y: c.y + r))
                    path.closeSubpath()
                } else {
                    path.addEllipse(in: rect)
                }
                context.fill(path, with: .color(colour))
                context.stroke(path, with: .color(dot.controlled ? Tokens.amber : Color.black.opacity(0.6)), lineWidth: dot.controlled ? 2 : 0.8)
            }
            let b = point(session.radarBall)
            context.fill(Path(ellipseIn: CGRect(x: b.x - 2.5, y: b.y - 2.5, width: 5, height: 5)), with: .color(.white))
        }
        .frame(width: 132, height: 86)
        .accessibilityHidden(true)
    }
}

/// Player career: the footballer's rating as it moves, why it moved, and what the coach asked for.
struct PlayerMatchPanel: View {
    let session: MatchSession
    @Environment(LanguageManager.self) private var lang
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                Text(verbatim: String(format: "%.1f", session.liveRating ?? 6))
                    .font(Tokens.number(.headline, weight: .heavy))
                    .foregroundStyle(Tokens.ink)
                    .padding(.horizontal, 8)
                    .frame(minHeight: 26)
                    .background(Tokens.brandGradient, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .contentTransition(.numericText(value: session.liveRating ?? 6))
                    .accessibilityLabel(lang.t("plr.rating"))
                    .accessibilityValue(Text(verbatim: String(format: "%.1f", session.liveRating ?? 6)))
                    .accessibilityIdentifier("hud.rating")
                if !session.lockedOnPitch {
                    Text(lang.t("plr.hud.offPitch"))
                        .font(Tokens.body(.caption2, weight: .bold))
                        .foregroundStyle(Tokens.warmWhite)
                }
            }
            ForEach(session.ratingNotes) { note in
                HStack(spacing: 4) {
                    // The sign carries the meaning; the colour only repeats it.
                    Image(systemName: note.delta >= 0 ? "arrow.up" : "arrow.down")
                    Text(lang.t("plr.reason.\(note.reason.rawValue)"))
                    Text(verbatim: String(format: "%+.1f", note.delta))
                }
                .font(Tokens.number(.caption2, weight: .bold))
                .foregroundStyle(note.delta >= 0 ? Tokens.success : Tokens.danger)
                .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
                .accessibilityElement(children: .combine)
            }
            ForEach(Array(session.coachObjectives.enumerated()), id: \.offset) { index, objective in
                let met = session.objectivesMet.indices.contains(index) && session.objectivesMet[index]
                HStack(spacing: 4) {
                    Image(systemName: met ? "checkmark.circle.fill" : "circle")
                        .foregroundStyle(met ? Tokens.success : Tokens.warmWhite.opacity(0.6))
                    Text(lang.t(objective.text))
                        .foregroundStyle(Tokens.warmWhite.opacity(met ? 1 : 0.8))
                        .lineLimit(1)
                }
                .font(Tokens.body(.caption2, weight: .semibold))
                .accessibilityElement(children: .combine)
                .accessibilityValue(lang.t(met ? "plr.objective.met" : "plr.objective.missed"))
            }
        }
        .padding(6)
        .frame(maxWidth: 250, alignment: .leading)
        .background(Tokens.ink.opacity(0.72), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .animation(reduceMotion ? nil : Tokens.snappy, value: session.ratingNotes)
        .animation(reduceMotion ? nil : Tokens.gentle, value: session.liveRating)
        .allowsHitTesting(false)
        .accessibilityIdentifier("hud.player")
    }
}

struct BannerView: View {
    let banner: MatchBanner

    var body: some View {
        VStack(spacing: 2) {
            Text(banner.title)
                .font(Tokens.display(banner.kind == .goal ? 40 : 22))
                .foregroundStyle(banner.kind == .goal ? AnyShapeStyle(Tokens.brandGradient) : AnyShapeStyle(Tokens.warmWhite))
            if !banner.detail.isEmpty {
                Text(banner.detail)
                    .font(Tokens.body(.subheadline, weight: .semibold))
                    .foregroundStyle(Tokens.warmWhite.opacity(0.9))
            }
        }
        .padding(.horizontal, 26)
        .padding(.vertical, 10)
        .background(Tokens.ink.opacity(0.84), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .overlay(alignment: .bottom) {
            Rectangle().fill(Color(banner.colour)).frame(height: 3).padding(.horizontal, 14)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hud.banner")
    }
}

/// The two sides' numbers, side by side.
struct StatsTable: View {
    let home: TeamMatchStats
    let away: TeamMatchStats
    let possession: Double
    @Environment(LanguageManager.self) private var lang

    var body: some View {
        VStack(spacing: 4) {
            row("stats.possession", "\(Int((possession * 100).rounded()))%", "\(100 - Int((possession * 100).rounded()))%", possession)
            row("stats.shots", "\(home.shots)", "\(away.shots)", share(Double(home.shots), Double(away.shots)))
            row("stats.onTarget", "\(home.shotsOnTarget)", "\(away.shotsOnTarget)", share(Double(home.shotsOnTarget), Double(away.shotsOnTarget)))
            row("stats.xg", String(format: "%.2f", home.xg), String(format: "%.2f", away.xg), share(home.xg, away.xg))
            row("stats.passes", passes(home), passes(away), share(Double(home.passesCompleted), Double(away.passesCompleted)))
            row("stats.fouls", "\(home.fouls)", "\(away.fouls)", share(Double(home.fouls), Double(away.fouls)))
            row("stats.corners", "\(home.corners)", "\(away.corners)", share(Double(home.corners), Double(away.corners)))
            row("stats.offsides", "\(home.offsides)", "\(away.offsides)", share(Double(home.offsides), Double(away.offsides)))
            row("stats.cards", "\(home.yellowCards) / \(home.redCards)", "\(away.yellowCards) / \(away.redCards)",
                share(Double(home.yellowCards + home.redCards), Double(away.yellowCards + away.redCards)))
            row("stats.saves", "\(home.saves)", "\(away.saves)", share(Double(home.saves), Double(away.saves)))
        }
    }

    private func passes(_ s: TeamMatchStats) -> String {
        s.passes > 0 ? "\(s.passesCompleted) (\(Int(Double(s.passesCompleted) / Double(s.passes) * 100))%)" : "0"
    }

    private func share(_ a: Double, _ b: Double) -> Double { a + b > 0 ? a / (a + b) : 0.5 }

    private func row(_ key: String, _ left: String, _ right: String, _ share: Double) -> some View {
        VStack(spacing: 1) {
            HStack(spacing: 4) {
                Text(left).frame(width: 78, alignment: .leading)
                Spacer(minLength: 0)
                Text(lang.t(key)).foregroundStyle(Tokens.textSecondary).lineLimit(1).minimumScaleFactor(0.7).layoutPriority(1)
                Spacer(minLength: 0)
                Text(right).frame(width: 78, alignment: .trailing)
            }
            .font(Tokens.number(.footnote))
            .foregroundStyle(Tokens.text)
            GeometryReader { geo in
                HStack(spacing: 2) {
                    Capsule().fill(Tokens.orange).frame(width: max(2, (geo.size.width - 2) * share))
                    Capsule().fill(Tokens.textFaint)
                }
            }
            .frame(height: 3)
        }
        .accessibilityElement(children: .combine)
    }
}
