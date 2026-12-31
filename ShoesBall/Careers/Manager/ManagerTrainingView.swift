import SwiftUI

/// The week's work: how hard the squad trains and what each line works on.
struct ManagerTrainingView: View {
    /// Starts the playable drill. The button is only shown when there is something to start.
    var onPlayDrill: (() -> Void)?
    @Environment(ManagerSession.self) private var session
    @Environment(AppModel.self) private var model
    @Environment(LanguageManager.self) private var lang

    private var career: ManagerCareer { session.career }

    /// How dangerous the current load is for this squad, 0...1: the session's own risk, raised by tired legs.
    private var risk: Double {
        let squad = career.squad.filter { $0.injuryDays == 0 }
        guard !squad.isEmpty else { return 0 }
        let plan = career.training
        let total = squad.reduce(0.0) { sum, p in
            guard plan.focus(for: p.position.line) != .rest else { return sum }
            return sum + plan.intensity.injuryRisk * (1 + Double(100 - p.fitness) / 40) * (p.age >= 31 ? 1.4 : 1)
        }
        let worst = TrainingIntensity.hard.injuryRisk * 2
        return clamp(total / Double(squad.count) / worst, 0, 1)
    }

    var body: some View {
        let plan = career.training
        let level = risk
        ManagerPage {
            Card {
                VStack(alignment: .leading, spacing: Tokens.Space.m) {
                    SettingRow(title: lang.t("mgr.training.intensity"), detail: lang.t("mgr.training.intensity.detail." + plan.intensity.rawValue)) {
                        ChoiceBar(options: TrainingIntensity.allCases.map { ($0, lang.t("mgr.training.intensity." + $0.rawValue)) },
                                  selection: Binding(get: { plan.intensity }, set: { intensity in
                                      var next = plan
                                      next.intensity = intensity
                                      session.change { $0.setTraining(next) }
                                  }), identifier: "mgr.training.intensity")
                    }
                    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                        HStack {
                            Label(lang.t("mgr.training.risk"), systemImage: "cross.case.fill")
                                .font(Tokens.body(.subheadline, weight: .semibold))
                                .foregroundStyle(Tokens.text)
                            Spacer(minLength: 0)
                            Text(lang.t(level >= 0.55 ? "mgr.training.risk.high" : (level >= 0.25 ? "mgr.training.risk.medium" : "mgr.training.risk.low")))
                                .font(Tokens.body(.subheadline, weight: .bold))
                                .foregroundStyle(Tokens.text)
                        }
                        MeterBar(value: level, tint: level >= 0.55 ? Tokens.danger : (level >= 0.25 ? Tokens.amber : Tokens.success), height: 8)
                        Text(lang.t("mgr.training.risk.detail"))
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .accessibilityElement(children: .combine)
                    .accessibilityIdentifier("mgr.training.risk")
                }
            }
            SectionHeader(text: lang.t("mgr.training.focus"))
            Card {
                VStack(spacing: 0) {
                    ForEach(PitchLine.allCases, id: \.self) { line in
                        if line != .goalkeeper { Divider().overlay(Tokens.stroke) }
                        let focus = plan.focus(for: line)
                        SettingRow(title: lang.t("mgr.line.\(line.rawValue)"), detail: lang.t("mgr.training.focus.detail." + focus.rawValue)) {
                            ScrollView(.horizontal, showsIndicators: false) {
                                ChoiceBar(options: TrainingFocus.allCases.map { ($0, lang.t("mgr.training.focus." + $0.rawValue)) },
                                          selection: Binding(get: { focus }, set: { choice in
                                              var next = plan
                                              next.setFocus(choice, for: line)
                                              session.change { $0.setTraining(next) }
                                          }), identifier: "mgr.training.focus.\(line.rawValue)")
                            }
                            .frame(maxWidth: 430)
                        }
                    }
                }
            }
            SectionHeader(text: lang.t("mgr.training.drills"))
            Card {
                HStack(spacing: Tokens.Space.l) {
                    VStack(alignment: .leading, spacing: Tokens.Space.xs) {
                        Text(lang.t("mgr.training.drillsLeft", career.drillsLeftThisWeek, ManagerCareer.drillsPerWeek))
                            .font(Tokens.title(.headline))
                            .foregroundStyle(Tokens.text)
                        Text(lang.t("mgr.training.drills.detail", ManagerCareer.drillSquadLimit))
                            .font(Tokens.body(.caption))
                            .foregroundStyle(Tokens.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    if let onPlayDrill {
                        Button {
                            model.audio.play(.uiConfirm)
                            onPlayDrill()
                        } label: {
                            Label(lang.t("mgr.training.playDrill"), systemImage: "figure.soccer")
                        }
                        .buttonStyle(PrimaryButtonStyle(compact: true))
                        .disabled(career.drillsLeftThisWeek == 0)
                        .accessibilityIdentifier("mgr.training.playDrill")
                    }
                }
            }
        }
    }
}
