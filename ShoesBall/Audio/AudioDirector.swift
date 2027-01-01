import AVFoundation
import Foundation
import os

enum MusicTheme: String {
    case none, menu, career, ceremony
}

enum SoundEffect {
    case kick(power: Double)
    case bounce(power: Double)
    case post
    case net
    case tackle
    case gloves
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

/// One sounding thing inside the synthesiser.
private struct Voice {
    enum Kind { case off, tone, drop, noise, whistle, pluck, pad, bell }

    var kind: Kind = .off
    var bus = 0                 // 0 effects, 1 music, 2 crowd
    var time: Float = 0
    var duration: Float = 0
    var frequency: Float = 440
    var endFrequency: Float = 440
    var phase: Float = 0
    var gain: Float = 0.2
    var attack: Float = 0.005
    var filter: Float = 0       // state of the one-pole filter for noise voices
    var cutoff: Float = 0.2     // 0...1 filter coefficient
    var delay: Float = 0        // seconds before it starts
    var pan: Float = 0          // -1...1
}

/// The state the audio thread works on. It is only touched under `lock`.
private final class SynthCore {
    var lock = os_unfair_lock_s()
    var voices = [Voice](repeating: Voice(), count: 40)
    var sampleRate: Float = 44_100
    var volume: (effects: Float, music: Float, crowd: Float) = (0.9, 0.6, 0.8)

    // Crowd bed.
    var crowdTarget: Float = 0
    var crowdLevel: Float = 0
    var crowdSwell: Float = 0       // extra level that decays: roars and groans
    var crowdSwellDecay: Float = 0.5
    var crowdBright: Float = 0.12
    var crowdLow: Float = 0
    var crowdMid: Float = 0
    var crowdSlow: Float = 0
    var chantPhase: Float = 0
    var chantClock: Float = 0
    var nextChant: Float = 6

    /// Claps that have not sounded yet are dropped: nobody chants over a goal against, or in the menu.
    func stopChant() {
        for i in voices.indices where voices[i].bus == 2 && voices[i].delay > 0 { voices[i].kind = .off }
        chantClock = 0
    }

    /// The home end clapping out a rhythm: three slow, three quick, with a drum under the first of each bar.
    func startChant(level: Float) {
        let beat: Float = 0.27
        let hits: [Float] = [0, 2, 4, 5, 6, 8, 10, 12, 13, 14]
        for (n, hit) in hits.enumerated() {
            let at = hit * beat
            add(Voice(kind: .noise, bus: 2, duration: 0.07, gain: min(0.3, level), attack: 0.002, cutoff: 0.55, delay: at, pan: n % 2 == 0 ? -0.5 : 0.5))
            if hit == 0 || hit == 8 {
                add(Voice(kind: .drop, bus: 2, duration: 0.2, frequency: 110, endFrequency: 48, gain: min(0.3, level), delay: at))
            }
        }
    }

    // Music.
    var theme: MusicTheme = .none
    var musicGain: Float = 0
    var stepClock: Float = 0
    var step = 0
    var seed: UInt32 = 0x1234_5678

    func random() -> Float {
        seed = seed &* 1_664_525 &+ 1_013_904_223
        return Float(seed >> 8) / Float(1 << 24) * 2 - 1
    }

    func add(_ voice: Voice) {
        // Take a free slot, or the one closest to finishing.
        var best = 0
        var bestScore: Float = -1
        for i in voices.indices {
            if voices[i].kind == .off {
                best = i
                break
            }
            let score = voices[i].duration > 0 ? voices[i].time / voices[i].duration : 1
            if score > bestScore {
                bestScore = score
                best = i
            }
        }
        voices[best] = voice
    }

    private static let scales: [MusicTheme: (root: Float, chords: [[Int]], tempo: Float)] = [
        .menu: (110, [[0, 3, 7, 10], [-4, 0, 3, 7], [-9, -5, 0, 3], [-2, 2, 5, 9]], 104),
        .career: (98, [[0, 4, 7, 11], [-3, 0, 4, 7], [-7, -3, 0, 4], [-5, -1, 2, 7]], 84),
        .ceremony: (130.8, [[0, 4, 7, 12], [5, 9, 12, 16], [7, 11, 14, 19], [0, 4, 7, 12]], 118),
    ]

    /// Advances the sequencer by one sixteenth note and starts the notes that fall on it.
    func sequence() {
        guard let song = SynthCore.scales[theme] else { return }
        let bar = (step / 16) % song.chords.count
        let chord = song.chords[bar]
        let position = step % 16
        func hz(_ semitones: Int) -> Float { song.root * powf(2, Float(semitones) / 12) }
        if position == 0 {
            // A soft chord under everything, and the bass.
            for (i, note) in chord.prefix(3).enumerated() {
                add(Voice(kind: .pad, bus: 1, duration: 60 / song.tempo * 4.2, frequency: hz(note + 12), gain: 0.05, attack: 0.5, pan: Float(i - 1) * 0.5))
            }
            add(Voice(kind: .tone, bus: 1, duration: 60 / song.tempo * 1.8, frequency: hz(chord[0] - 12), gain: 0.16, attack: 0.01))
        }
        if position == 8 || (theme == .ceremony && position % 4 == 0) {
            add(Voice(kind: .tone, bus: 1, duration: 60 / song.tempo * 0.9, frequency: hz(chord[0] - 12), gain: 0.12, attack: 0.01))
        }
        // The arpeggio leaves gaps so the tune breathes.
        let pattern: [Int] = theme == .career ? [0, -1, 2, -1, 1, -1, 3, -1, 2, -1, 1, -1, 0, -1, 2, -1]
            : [0, 2, 1, 3, -1, 2, 1, -1, 0, 3, 2, 1, -1, 2, 3, -1]
        let pick = pattern[position]
        if pick >= 0 {
            let octave = (step / 32) % 2 == 0 ? 24 : 12
            add(Voice(kind: theme == .ceremony ? .bell : .pluck, bus: 1, duration: 0.5, frequency: hz(chord[pick % chord.count] + octave),
                      gain: 0.07, attack: 0.003, pan: position % 2 == 0 ? -0.35 : 0.35))
        }
        if theme != .career, position % 4 == 2 {
            add(Voice(kind: .noise, bus: 1, duration: 0.05, gain: 0.03, attack: 0.001, cutoff: 0.9))
        }
        step += 1
    }

    func render(frames: Int, left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>) {
        let dt = 1 / sampleRate
        let tempo = SynthCore.scales[theme]?.tempo ?? 100
        let stepLength = 60 / tempo / 4
        for n in 0..<frames {
            var l: Float = 0
            var r: Float = 0

            // Music clock.
            if theme != .none {
                stepClock += dt
                if stepClock >= stepLength {
                    stepClock -= stepLength
                    sequence()
                }
            }
            let wantedMusic: Float = theme == .none ? 0 : 1
            musicGain += (wantedMusic - musicGain) * 0.00005

            for i in voices.indices where voices[i].kind != .off {
                if voices[i].delay > 0 {
                    voices[i].delay -= dt
                    continue
                }
                let t = voices[i].time
                let d = voices[i].duration
                if t >= d {
                    voices[i].kind = .off
                    continue
                }
                let progress = t / d
                let attack = min(1, t / max(0.0005, voices[i].attack))
                var sample: Float = 0
                switch voices[i].kind {
                case .off:
                    break
                case .tone:
                    let f = voices[i].frequency + (voices[i].endFrequency - voices[i].frequency) * progress
                    voices[i].phase += f * dt
                    sample = sinf(voices[i].phase * 2 * .pi) * (1 - progress) * (1 - progress)
                case .drop:
                    // A thump: pitch falls fast, with a click at the front.
                    let f = voices[i].endFrequency + (voices[i].frequency - voices[i].endFrequency) * expf(-t * 40)
                    voices[i].phase += f * dt
                    sample = sinf(voices[i].phase * 2 * .pi) * expf(-t * 14) + random() * expf(-t * 200) * 0.5
                case .noise:
                    voices[i].filter += (random() - voices[i].filter) * voices[i].cutoff
                    sample = voices[i].filter * (1 - progress)
                case .whistle:
                    // Two close tones beating against each other, as a pea whistle does.
                    voices[i].phase += dt
                    let p = voices[i].phase
                    let trill = 1 + 0.012 * sinf(p * 2 * .pi * 38)
                    let fade = min(1, (d - t) / 0.04)
                    sample = (sinf(p * 2 * .pi * voices[i].frequency * trill) * 0.6 + sinf(p * 2 * .pi * voices[i].frequency * 1.07 * trill) * 0.4) * fade
                case .pluck:
                    voices[i].phase += voices[i].frequency * dt
                    let p = voices[i].phase
                    let wave = sinf(p * 2 * .pi) + 0.35 * sinf(p * 4 * .pi) + 0.12 * sinf(p * 6 * .pi)
                    sample = wave * expf(-t * 7)
                case .pad:
                    voices[i].phase += voices[i].frequency * dt
                    let p = voices[i].phase
                    sample = (sinf(p * 2 * .pi) + 0.4 * sinf(p * 2.012 * 2 * .pi) + 0.2 * sinf(p * 4 * .pi)) * sinf(progress * .pi)
                case .bell:
                    voices[i].phase += voices[i].frequency * dt
                    let p = voices[i].phase
                    sample = (sinf(p * 2 * .pi) + 0.5 * sinf(p * 2.76 * 2 * .pi) * expf(-t * 9) + 0.25 * sinf(p * 5.4 * 2 * .pi) * expf(-t * 14)) * expf(-t * 4)
                }
                voices[i].time = t + dt
                let bus: Float = voices[i].bus == 0 ? volume.effects : (voices[i].bus == 1 ? volume.music * musicGain : volume.crowd)
                let out = sample * attack * voices[i].gain * bus
                l += out * (1 - max(0, voices[i].pan) * 0.7)
                r += out * (1 + min(0, voices[i].pan) * 0.7)
            }

            // Crowd: noise shaped into a murmur, brighter and louder as the danger rises.
            // Now and then, while the ground is full of noise, the crowd falls into a chant.
            if crowdTarget > 0.05 {
                chantClock += dt
                if chantClock > nextChant {
                    chantClock = 0
                    nextChant = 9 + (random() + 1) * 5
                    if crowdSwell < 0.2 { startChant(level: crowdLevel) }
                }
            }
            crowdLevel += (crowdTarget - crowdLevel) * 0.00004
            crowdSwell *= 1 - crowdSwellDecay * dt
            let level = crowdLevel + crowdSwell
            if level > 0.0005 {
                let white = random()
                let bright = crowdBright + min(0.25, crowdSwell * 0.2)
                crowdLow += (white - crowdLow) * 0.02
                crowdMid += (white - crowdMid) * bright
                crowdSlow += (random() - crowdSlow) * 0.00012
                chantPhase += dt
                let breathe = 0.82 + 0.18 * sinf(chantPhase * 1.7) + crowdSlow * 4
                let body = (crowdMid - crowdLow) * 1.6 + crowdLow * 0.9
                let out = body * level * breathe * volume.crowd * 0.55
                l += out * (1 + 0.2 * sinf(chantPhase * 0.6))
                r += out * (1 - 0.2 * sinf(chantPhase * 0.6))
            }

            // Soft clip.
            left[n] = tanhf(l)
            right[n] = tanhf(r)
        }
    }
}

/// Everything the game plays is synthesised here; there are no audio files in the project.
final class AudioDirector {
    private let core = SynthCore()
    private var engine: AVAudioEngine?
    private var started = false

    /// Builds the audio graph. Safe to call from a background thread; the first call does the work.
    func start() {
        guard !started else { return }
        started = true
        #if os(iOS)
        // Ambient: the game goes quiet with the ring switch and mixes with whatever is already playing.
        try? AVAudioSession.sharedInstance().setCategory(.ambient, options: [.mixWithOthers])
        try? AVAudioSession.sharedInstance().setActive(true)
        #endif
        let engine = AVAudioEngine()
        guard let format = AVAudioFormat(standardFormatWithSampleRate: 44_100, channels: 2) else { return }
        core.sampleRate = Float(format.sampleRate)
        let core = self.core
        let source = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
            let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
            guard buffers.count >= 2, let l = buffers[0].mData?.assumingMemoryBound(to: Float.self),
                  let r = buffers[1].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
            os_unfair_lock_lock(&core.lock)
            core.render(frames: Int(frameCount), left: l, right: r)
            os_unfair_lock_unlock(&core.lock)
            return noErr
        }
        engine.attach(source)
        engine.connect(source, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.9
        do {
            try engine.start()
            self.engine = engine
        } catch {
            // No audio device: the game simply plays without sound.
            self.engine = nil
        }
    }

    func suspend() {
        engine?.pause()
    }

    func resume() {
        guard let engine, !engine.isRunning else { return }
        try? engine.start()
    }

    private func locked(_ body: (SynthCore) -> Void) {
        os_unfair_lock_lock(&core.lock)
        body(core)
        os_unfair_lock_unlock(&core.lock)
    }

    func setVolumes(music: Double, crowd: Double, effects: Double) {
        locked { $0.volume = (Float(effects), Float(music), Float(crowd)) }
    }

    func setMusic(_ theme: MusicTheme) {
        locked { core in
            guard core.theme != theme else { return }
            core.theme = theme
            core.step = 0
            core.stepClock = 0
            if theme != .none { core.musicGain = 0 }
        }
    }

    /// `intensity` is the engine's 0...1 danger value. An inactive crowd fades out.
    func setCrowd(active: Bool, intensity: Double) {
        locked { core in
            core.crowdTarget = active ? Float(0.1 + 0.2 * clamp(intensity, 0, 1)) : 0
            if !active { core.stopChant() }
            core.crowdBright = Float(0.1 + 0.1 * clamp(intensity, 0, 1))
        }
    }

    func crowd(_ reaction: CrowdReaction) {
        locked { core in
            switch reaction {
            case .goalHome:
                core.crowdSwell = 0.9
                core.crowdSwellDecay = 0.35
                // Thousands of voices going up together: a chord that swells under the roar.
                for (i, note) in [Float(196), 247, 294, 392].enumerated() {
                    core.add(Voice(kind: .pad, bus: 2, duration: 3.2, frequency: note, gain: 0.07, attack: 0.25, pan: Float(i) * 0.4 - 0.6))
                }
                core.chantClock = 0
            case .goalAway:
                core.stopChant()
                core.crowdSwell = 0.3
                core.crowdSwellDecay = 0.9
            case .nearMiss:
                core.crowdSwell = max(core.crowdSwell, 0.42)
                core.crowdSwellDecay = 1.6
                // The "ooh" of a ground that thought it was in: voices sliding down together.
                for (i, note) in [Float(330), 262].enumerated() {
                    core.add(Voice(kind: .tone, bus: 2, duration: 1.1, frequency: note, endFrequency: note * 0.72, gain: 0.07, attack: 0.08, pan: i == 0 ? -0.4 : 0.4))
                }
            case .save:
                core.crowdSwell = max(core.crowdSwell, 0.3)
                core.crowdSwellDecay = 1.8
            case .foulByAway:
                core.crowdSwell = max(core.crowdSwell, 0.22)
                core.crowdSwellDecay = 2.2
            case .kickOff:
                core.crowdSwell = max(core.crowdSwell, 0.25)
                core.crowdSwellDecay = 1.0
            case .finalWhistle:
                core.crowdSwell = 0.5
                core.crowdSwellDecay = 0.5
            }
        }
    }

    /// `pan` places the sound across the speakers, -1 left to 1 right: where on the pitch it happened.
    func play(_ effect: SoundEffect, pan: Double = 0) {
        let where_ = Float(clamp(pan, -1, 1))
        locked { core in
            switch effect {
            case .kick(let power):
                let p = Float(power)
                // A pass is a light tap; a shot is a thump with the crack of the boot on top of it.
                core.add(Voice(kind: .drop, duration: 0.12 + 0.1 * p, frequency: 190 + 70 * p, endFrequency: 70 - 14 * p, gain: 0.2 + 0.5 * p, pan: where_))
                if p > 0.55 {
                    core.add(Voice(kind: .noise, duration: 0.07, gain: 0.1 + 0.3 * (p - 0.55), attack: 0.001, cutoff: 0.7, pan: where_))
                }
            case .bounce(let power):
                core.add(Voice(kind: .drop, duration: 0.1, frequency: 150, endFrequency: 80, gain: 0.08 + 0.2 * Float(power), pan: where_))
            case .gloves:
                core.add(Voice(kind: .drop, duration: 0.14, frequency: 210, endFrequency: 95, gain: 0.34, pan: where_))
                core.add(Voice(kind: .noise, duration: 0.09, gain: 0.14, attack: 0.002, cutoff: 0.3, pan: where_))
            case .post:
                core.add(Voice(kind: .bell, duration: 0.7, frequency: 620, gain: 0.4))
                core.add(Voice(kind: .drop, duration: 0.12, frequency: 300, endFrequency: 120, gain: 0.4))
            case .net:
                core.add(Voice(kind: .noise, duration: 0.45, gain: 0.5, attack: 0.02, cutoff: 0.35))
            case .tackle:
                core.add(Voice(kind: .drop, duration: 0.12, frequency: 120, endFrequency: 50, gain: 0.3, pan: where_))
                core.add(Voice(kind: .noise, duration: 0.12, gain: 0.16, attack: 0.002, cutoff: 0.5, pan: where_))
            case .whistleShort:
                core.add(Voice(kind: .whistle, duration: 0.28, frequency: 2850, gain: 0.2, attack: 0.01))
            case .whistleLong:
                core.add(Voice(kind: .whistle, duration: 0.75, frequency: 2850, gain: 0.2, attack: 0.01))
            case .whistleFullTime:
                for (i, length) in [Float(0.3), 0.3, 0.9].enumerated() {
                    core.add(Voice(kind: .whistle, duration: length, frequency: 2850, gain: 0.2, attack: 0.01, delay: Float(i) * 0.42))
                }
            case .uiTap:
                core.add(Voice(kind: .tone, duration: 0.07, frequency: 620, endFrequency: 760, gain: 0.14, attack: 0.002))
            case .uiConfirm:
                core.add(Voice(kind: .pluck, duration: 0.25, frequency: 660, gain: 0.16, attack: 0.002))
                core.add(Voice(kind: .pluck, duration: 0.3, frequency: 990, gain: 0.14, attack: 0.002, delay: 0.07))
            case .uiBack:
                core.add(Voice(kind: .tone, duration: 0.09, frequency: 560, endFrequency: 400, gain: 0.14, attack: 0.002))
            case .uiToggle:
                core.add(Voice(kind: .tone, duration: 0.05, frequency: 880, endFrequency: 880, gain: 0.1, attack: 0.002))
            case .splashBall:
                for (i, gain) in [Float(0.5), 0.3, 0.16].enumerated() {
                    core.add(Voice(kind: .drop, duration: 0.14, frequency: 170, endFrequency: 70, gain: gain, delay: [0.22, 0.56, 0.76][i]))
                }
            case .splashLogo:
                for (i, note) in [Float(392), 523.25, 659.25, 783.99].enumerated() {
                    core.add(Voice(kind: .bell, duration: 1.4, frequency: note, gain: 0.13, delay: Float(i) * 0.09, pan: Float(i) * 0.3 - 0.45))
                }
            case .unbox:
                core.add(Voice(kind: .noise, duration: 0.3, gain: 0.2, attack: 0.05, cutoff: 0.25))
                for (i, note) in [Float(523.25), 659.25, 783.99, 1046.5].enumerated() {
                    core.add(Voice(kind: .pluck, duration: 0.6, frequency: note, gain: 0.14, delay: 0.25 + Float(i) * 0.06))
                }
            case .trophy:
                for (i, note) in [Float(392), 392, 523.25, 659.25, 783.99, 1046.5].enumerated() {
                    core.add(Voice(kind: .bell, duration: 1.6, frequency: note, gain: 0.15, delay: Float(i) * 0.16))
                }
            }
        }
    }
}
