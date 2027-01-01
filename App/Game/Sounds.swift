import AVFoundation
import GameCore
import Synth

/// Plays the sounds that `Synth` makes. Everything is worked out once at launch, away from the main thread.
@MainActor final class Sounds {
    private let engine = AVAudioEngine()
    private let effects = AVAudioMixerNode(), music = AVAudioMixerNode()
    private let format = AVAudioFormat(standardFormatWithSampleRate: Double(Synth.rate), channels: 1)!
    private var voices: [AVAudioPlayerNode] = []
    private var nextVoice = 0
    private let band = AVAudioPlayerNode()
    private var clips: [Clip: [AVAudioPCMBuffer]] = [:]
    private var songs: [Synth.Mood: AVAudioPCMBuffer] = [:]
    private var song: Synth.Mood?, playing: Synth.Mood?
    private var lastPlayed: [Clip: Double] = [:]
    private var effectsOn = true, musicOn = true, isHushed = false, isActive = false, isLoading = false

    /// Sounds that are made in advance. Some have a few versions, so repeats do not sound mechanical.
    enum Clip: Hashable, Sendable { case shot(Int), boom(Int), roar(Int), good, bad, pickUp, hurt, stomp, bolt, win, lose, click }

    init() {
        engine.attach(effects)
        engine.attach(music)
        engine.connect(effects, to: engine.mainMixerNode, format: format)
        engine.connect(music, to: engine.mainMixerNode, format: format)
        for _ in 0..<14 {
            let voice = AVAudioPlayerNode()
            engine.attach(voice)
            engine.connect(voice, to: effects, format: format)
            voices.append(voice)
        }
        engine.attach(band)
        engine.connect(band, to: music, format: format)
        effects.outputVolume = 0.85
        music.outputVolume = 0.32
        for name in [AVAudioSession.interruptionNotification, .AVAudioEngineConfigurationChange] {
            NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] note in
                let ended = (note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt).map { $0 == AVAudioSession.InterruptionType.ended.rawValue } ?? true
                MainActor.assumeIsolated { if ended { self?.restart() } }
            }
        }
    }

    // MARK: Making the sounds

    private func load() {
        guard !isLoading, clips.isEmpty else { return }
        isLoading = true
        Task.detached(priority: .userInitiated) {
            let made = Self.makeClips()
            await self.keep(made)
            for mood in Synth.Mood.allCases {
                let samples = Synth.music(mood)
                await self.keep(samples, for: mood)
            }
        }
    }

    private nonisolated static func makeClips() -> [Clip: [[Float]]] {
        var made: [Clip: [[Float]]] = [:]
        for (i, gun) in Gun.all.enumerated() {
            let s = gun.stats
            let kind: Synth.Shot = switch i {
            case 7, 9: .heavy
            case 11: .cold
            case 12: .plasma
            case 14: .void
            default: switch s.kind {
                case .flame: .flame
                case .arc: .arc
                case .rail: .rail
                case .bullet: .bullet
                }
            }
            made[.shot(i)] = (0..<3).map { Synth.shot(kind, pitch: s.pitch * (0.94 + Float($0) * 0.06), thump: s.thump, seed: UInt32(i * 3 + $0 + 1)) }
        }
        for size in 1...4 { made[.boom(size)] = (0..<3).map { Synth.boom(Float(size) / 4, seed: UInt32(size * 5 + $0)) } }
        for tier in 0..<10 { made[.roar(tier)] = [Synth.roar(tier: tier)] }
        made[.good] = [Synth.chime([(523, 0, 0.10), (784, 0.07, 0.16)])]
        made[.bad] = [Synth.chime([(311, 0, 0.12), (233, 0.09, 0.2)])]
        made[.pickUp] = [Synth.chime([(587, 0, 0.08), (740, 0.06, 0.08), (988, 0.12, 0.2)])]
        made[.hurt] = (0..<3).map { Synth.hurt(seed: UInt32($0 * 7 + 1)) }
        made[.stomp] = [Synth.stomp()]
        made[.bolt] = [Synth.bolt()]
        made[.win] = [Synth.chime([(440, 0, 0.16), (554, 0.13, 0.16), (659, 0.26, 0.2), (880, 0.40, 0.5)])]
        made[.lose] = [Synth.chime([(392, 0, 0.24), (330, 0.2, 0.26), (262, 0.42, 0.6)], soft: true)]
        made[.click] = [Synth.click()]
        return made
    }

    private func buffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)), let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { channel.update(from: $0.baseAddress!, count: samples.count) }
        return buffer
    }

    private func keep(_ made: [Clip: [[Float]]]) { clips = made.mapValues { $0.compactMap(buffer) } }

    private func keep(_ samples: [Float], for mood: Synth.Mood) {
        songs[mood] = buffer(samples)
        if song == mood { startSong() }
    }

    // MARK: Playing

    func set(effects effectsOn: Bool, music musicOn: Bool) {
        self.effectsOn = effectsOn
        self.musicOn = musicOn
        if isActive { start() }
    }

    func start() {
        isActive = true
        guard effectsOn || musicOn else { return stop(staysActive: true) }
        load()
        // "Ambient" obeys the silent switch and lets the player's own music keep going.
        try? AVAudioSession.sharedInstance().setCategory(.ambient)
        try? AVAudioSession.sharedInstance().setActive(true)
        if !engine.isRunning { try? engine.start() }
        playing = nil
        startSong()
    }

    func stop() { stop(staysActive: false) }

    private func stop(staysActive: Bool) {
        isActive = staysActive
        band.stop()
        playing = nil
        engine.pause()
    }

    private func restart() { if isActive { start() } }

    /// Turns the music down while the game is paused.
    func hush(_ on: Bool) {
        isHushed = on
        music.outputVolume = on ? 0.10 : 0.32
    }

    func playMusic(_ mood: Synth.Mood) {
        guard song != mood else { return }
        song = mood
        startSong()
    }

    private func startSong() {
        guard engine.isRunning, musicOn, !AVAudioSession.sharedInstance().secondaryAudioShouldBeSilencedHint, let song, let buffer = songs[song] else {
            band.stop()
            playing = nil
            return
        }
        guard playing != song else { return }
        playing = song
        band.stop()
        band.scheduleBuffer(buffer, at: nil, options: .loops)
        band.play()
    }

    func play(_ sound: GameEvent.Sound) {
        switch sound {
        case let .shot(gun): play(.shot(gun), volume: 0.30, gap: 0.055)
        case let .sign(good): play(good ? .good : .bad, volume: 0.7)
        case let .boom(size): play(.boom(max(1, min(4, Int((size * 4).rounded(.up))))), volume: 0.35 + size * 0.5, gap: 0.05)
        case .pickUp: play(.pickUp, volume: 0.75)
        case .hurt: play(.hurt, volume: 0.45, gap: 0.06)
        case let .roar(tier): play(.roar(min(9, tier)), volume: 1, gap: 0.3)
        case .stomp: play(.stomp, volume: 0.9, gap: 0.1)
        case .bolt: play(.bolt, volume: 0.35, gap: 0.05)
        case .win: play(.win, volume: 0.9)
        case .lose: play(.lose, volume: 0.9)
        case .click: play(.click, volume: 0.6)
        }
    }

    /// `gap` is the shortest time between two of the same sound, so a big squad does not become noise.
    private func play(_ clip: Clip, volume: Float, gap: Double = 0) {
        guard effectsOn, engine.isRunning, let versions = clips[clip], let buffer = versions.randomElement() else { return }
        let now = CACurrentMediaTime()
        guard now - (lastPlayed[clip] ?? 0) >= gap else { return }
        lastPlayed[clip] = now
        let voice = voices[nextVoice]
        nextVoice = (nextVoice + 1) % voices.count
        voice.volume = volume
        voice.scheduleBuffer(buffer, at: nil, options: .interrupts)
        if !voice.isPlaying { voice.play() }
    }
}
