import SwiftUI

/// The Match of the Day: one scenario per calendar day, the same on every device, with a streak for doing it daily.
struct DailyChallengeView: View {
    @Environment(LanguageManager.self) private var lang
    @Environment(AppModel.self) private var model
    @Environment(AppSettings.self) private var settings
    /// Fixed when the screen opens, so the challenge does not change under the player at midnight.
    @State private var today = Calendar.current.dateComponents([.year, .month, .day], from: Date())

    var body: some View {
        ScreenScaffold(title: lang.t("menu.daily")) {
            if let world = model.world {
                content(DailyChallenge.make(for: today, world: world))
            }
        }
    }

    private func content(_ challenge: DailyChallenge) -> some View {
        let profile = model.profile.profile
        let done = profile.hasCompletedDaily(on: today)
        let streak = profile.currentDailyStreak(on: today)
        return VStack(alignment: .leading, spacing: Tokens.Space.l) {
            Card {
                VStack(alignment: .leading, spacing: Tokens.Space.m) {
                    HStack {
                        Text(dateText).font(Tokens.body(.caption, weight: .bold)).foregroundStyle(Tokens.accent)
                        Spacer()
                        Label(lang.t("daily.streak", streak), systemImage: "flame.fill")
                            .font(Tokens.body(.subheadline, weight: .bold))
                            .foregroundStyle(streak > 0 ? Tokens.amber : Tokens.textFaint)
                            .accessibilityIdentifier("daily.streak")
                    }
                    Text(lang.t(challenge.title)).font(Tokens.title(.title)).foregroundStyle(Tokens.text)
                    Text(lang.t(challenge.description))
                        .font(Tokens.body(.body))
                        .foregroundStyle(Tokens.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                    scoreline(challenge)
                    HStack(spacing: Tokens.Space.s) {
                        Image(systemName: "target").foregroundStyle(Tokens.accent)
                        Text(lang.t(challenge.goal.text)).font(Tokens.body(.headline, weight: .bold)).foregroundStyle(Tokens.text)
                    }
                    .accessibilityElement(children: .combine)
                    HStack(spacing: Tokens.Space.m) {
                        Button(lang.t(done ? "daily.playAgain" : "daily.play")) { play(challenge) }
                            .buttonStyle(PrimaryButtonStyle())
                            .accessibilityIdentifier("daily.play")
                        if done {
                            Label(lang.t("daily.done"), systemImage: "checkmark.circle.fill")
                                .font(Tokens.body(.subheadline, weight: .bold))
                                .foregroundStyle(Tokens.success)
                        }
                    }
                }
            }
            Text(lang.t("daily.note"))
                .font(Tokens.body(.footnote))
                .foregroundStyle(Tokens.textFaint)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: 720, alignment: .leading)
    }

    private func scoreline(_ challenge: DailyChallenge) -> some View {
        HStack(spacing: Tokens.Space.m) {
            side(challenge.home, mine: challenge.userSide == 0)
            VStack(spacing: 2) {
                Text(verbatim: "\(challenge.scenario.homeGoals) - \(challenge.scenario.awayGoals)")
                    .font(Tokens.number(.title, weight: .heavy))
                    .foregroundStyle(Tokens.text)
                Text(challenge.scenario.startWithShootout ? lang.t("match.penalty.short") : lang.t("daily.minute", challenge.scenario.minute))
                    .font(Tokens.number(.caption))
                    .foregroundStyle(Tokens.textFaint)
            }
            side(challenge.away, mine: challenge.userSide == 1)
        }
        .frame(maxWidth: .infinity)
        .padding(Tokens.Space.m)
        .background(Tokens.surfaceStrong, in: RoundedRectangle(cornerRadius: Tokens.Radius.m, style: .continuous))
    }

    private func side(_ team: MatchTeamSetup, mine: Bool) -> some View {
        VStack(spacing: 4) {
            CrestView(crest: team.crest).frame(width: 48, height: 48).accessibilityHidden(true)
            Text(verbatim: team.name)
                .font(Tokens.body(.subheadline, weight: .bold))
                .foregroundStyle(Tokens.text)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
            Text(mine ? lang.t("daily.you") : " ")
                .font(Tokens.body(.caption2, weight: .bold))
                .foregroundStyle(Tokens.accent)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private var dateText: String {
        guard let date = Calendar.current.date(from: today) else { return "" }
        return date.formatted(Date.FormatStyle(date: .complete, time: .omitted).locale(lang.locale)).uppercased()
    }

    private func play(_ challenge: DailyChallenge) {
        model.audio.play(.uiConfirm)
        let data = settings.data
        var setup = challenge.matchSetup(halfMinutes: data.halfMinutes, difficulty: data.difficulty)
        for i in setup.controllers.indices {
            setup.controllers[i].passAssist = data.passAssist
            setup.controllers[i].shotAssist = data.shotAssist
            setup.controllers[i].autoSwitch = data.autoSwitch
            setup.controllers[i].twoButton = data.twoButton
        }
        model.play(setup, context: .daily(year: today.year ?? 0, month: today.month ?? 0, day: today.day ?? 0))
    }
}
