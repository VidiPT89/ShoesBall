import Foundation

enum MusicTheme: String {
    case none, menu, career, ceremony
}

enum SoundEffect {
    case kick(power: Double)
    case bounce(power: Double)
    case post
    case net
    case tackle
    case whistleShort
    case whistleLong
    case whistleFullTime
    case uiTap
    case uiConfirm
    case uiBack
    case uiToggle
    case splashBall
    case splashLogo
    case unbox
    case trophy
}

enum CrowdReaction {
    case goalHome
    case goalAway
    case nearMiss
    case save
    case foulByAway
    case kickOff
    case finalWhistle
}

/// Everything the game plays is synthesised here; there are no audio files in the project.
final class AudioDirector {
    func start() {}
    func suspend() {}
    func resume() {}
    func setVolumes(music: Double, crowd: Double, effects: Double) {}
    func play(_ effect: SoundEffect) {}
    func setMusic(_ theme: MusicTheme) {}
    /// `intensity` is the engine's 0...1 danger value. An inactive crowd fades out.
    func setCrowd(active: Bool, intensity: Double) {}
    func crowd(_ reaction: CrowdReaction) {}
}
