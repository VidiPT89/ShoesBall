import SwiftUI

/// The training centre: the playable tutorial and the seven scored drills with their medals.
struct TrainingCentreView: View {
    @Environment(LanguageManager.self) private var lang
    @Environment(AppModel.self) private var model

    private let columns = [GridItem(.adaptive(minimum: 250), spacing: Tokens.Space.m)]

    var body: some View {
        let profile = model.profile.profile
        ScreenScaffold(title: lang.t("menu.training")) {
            VStack(alignment: .leading, spacing: Tokens.Space.l) {
                tutorialCard(profile)
                freePlayCard
                SectionHeader(text: lang.t("training.drills"))
                LazyVGrid(columns: columns, spacing: Tokens.Space.m) {
                    ForEach(Challenges.drills) { drill in
                        drillCard(drill, profile: profile)
                    }
                }
            }
        }
    }

    private func tutorialCard(_ profile: Profile) -> some View {
        let done = Set(profile.tutorialSteps).intersection(Tutorial.steps.map(\.id)).count
        return Card {
            HStack(spacing: Tokens.Space.m) {
                Image(systemName: profile.tutorialCompleted ? "checkmark.seal.fill" : "graduationcap.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(Tokens.brandGradient)
                    .frame(width: 52)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.t("practice.tutorial")).font(Tokens.title(.headline)).foregroundStyle(Tokens.text)
                    Text(lang.t("training.tutorial.body"))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(lang.t("training.tutorial.progress", done, Tutorial.steps.count))
                        .font(Tokens.number(.caption))
                        .foregroundStyle(Tokens.textFaint)
                }
                Spacer(minLength: Tokens.Space.m)
                Button(lang.t(profile.tutorialCompleted ? "training.tutorial.again" : (done > 0 ? "common.continue" : "training.start"))) {
                    model.audio.play(.uiConfirm)
                    model.startTutorial()
                }
                .buttonStyle(PrimaryButtonStyle())
                .accessibilityIdentifier("training.tutorial")
            }
        }
    }

    private var freePlayCard: some View {
        Card {
            HStack(spacing: Tokens.Space.m) {
                Image(systemName: "figure.soccer")
                    .font(.system(size: 34))
                    .foregroundStyle(Tokens.brandGradient)
                    .frame(width: 52)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 4) {
                    Text(lang.t("practice.free")).font(Tokens.title(.headline)).foregroundStyle(Tokens.text)
                    Text(lang.t("practice.free.body"))
                        .font(Tokens.body(.subheadline))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: Tokens.Space.m)
                Button(lang.t("training.start")) {
                    model.audio.play(.uiConfirm)
                    model.startFreePlay()
                }
                .buttonStyle(SecondaryButtonStyle())
                .accessibilityIdentifier("training.freePlay")
            }
        }
    }

    private func drillCard(_ drill: Drill, profile: Profile) -> some View {
        let medal = profile.medal(drill: drill.id)
        return Card {
            VStack(alignment: .leading, spacing: Tokens.Space.s) {
                HStack(spacing: Tokens.Space.m) {
                    MedalBadge(medal: medal).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(lang.t(drill.nameKey)).font(Tokens.title(.headline)).foregroundStyle(Tokens.text)
                        Text(lang.t(medal.key)).font(Tokens.body(.caption, weight: .bold)).foregroundStyle(Tokens.textSecondary)
                    }
                    Spacer(minLength: 0)
                    if let best = profile.bestScore(drill: drill.id) {
                        VStack(alignment: .trailing, spacing: 0) {
                            Text(verbatim: "\(best)").font(Tokens.number(.title3, weight: .heavy)).foregroundStyle(Tokens.text)
                            Text(lang.t("training.best")).font(Tokens.body(.caption2)).foregroundStyle(Tokens.textFaint)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                Text(lang.t(drill.instructionsKey))
                    .font(Tokens.body(.subheadline))
                    .foregroundStyle(Tokens.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, minHeight: 40, alignment: .topLeading)
                HStack {
                    Text(lang.t("practice.marks", drill.bronze, drill.silver, drill.gold))
                        .font(Tokens.number(.caption))
                        .foregroundStyle(Tokens.textFaint)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Spacer(minLength: Tokens.Space.s)
                    Button(lang.t("training.start")) {
                        model.audio.play(.uiConfirm)
                        model.startDrill(drill)
                    }
                    .buttonStyle(SecondaryButtonStyle(compact: true))
                    .fixedSize()
                    .accessibilityIdentifier("training.drill.\(drill.id)")
                }
            }
        }
    }
}

extension AppModel {
    /// Plays a drill of the training centre and keeps the score in the profile.
    func startDrill(_ drill: Drill) {
        practise(drill.kind.practice) { [weak self] score in
            self?.profile.update { $0.recordDrill(drill.id, score: score) }
        }
    }

    /// The playable tutorial. Each lesson is ticked off the moment it is done, so leaving early loses nothing.
    func startTutorial() {
        practise(.tutorial) { _ in }
    }

    /// A kickabout with no clock: nothing is kept from it but the fun.
    func startFreePlay() {
        practise(.freePlay) { _ in }
    }
}
