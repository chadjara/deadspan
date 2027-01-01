#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Makes every sound in the game from sums, so there are no recordings to license.
/// All functions return samples from -1 to 1 at `Synth.rate`.
public enum Synth {
    public static let rate = 44_100
    private static let r = Float(rate)

    private struct Noise {
        var state: UInt32
        mutating func next() -> Float {
            state = state &* 1_664_525 &+ 1_013_904_223
            return Float(Int32(bitPattern: state)) / Float(Int32.max)
        }
    }

    private static func make(_ seconds: Float, _ body: (Float) -> Float) -> [Float] {
        let count = Int(seconds * r)
        return [Float](unsafeUninitializedCapacity: count) { buffer, used in
            for i in 0..<count {
                // The last few milliseconds fade out, so no sound ends with a click.
                let end = min(1, Float(count - i) / 200)
                buffer[i] = max(-1, min(1, body(Float(i) / r) * end))
            }
            used = count
        }
    }

    // MARK: Guns

    public enum Shot: Sendable { case bullet, flame, arc, rail, heavy, cold, plasma, void }

    /// A gunshot: a crack, a tone that drops, and a thump.
    public static func shot(_ kind: Shot, pitch: Float, thump: Float, seed: UInt32) -> [Float] {
        var noise = Noise(state: seed &* 7919 &+ 17)
        var low: Float = 0, phase: Float = 0, sub: Float = 0
        switch kind {
        case .bullet:
            return make(0.13) { t in
                let n = noise.next()
                low += (n - low) * 0.45
                phase += pitch * (0.35 + 0.65 * exp(-t * 60)) / r
                sub += (50 + 130 * exp(-t * 45)) / r
                return (n - low) * exp(-t * 70) * 0.55 + sin(phase * 2 * .pi) * exp(-t * 55) * 0.16 + sin(sub * 2 * .pi) * exp(-t * 32) * thump * 4.2
            }
        case .heavy:
            return make(0.3) { t in
                let n = noise.next()
                low += (n - low) * (0.05 + 0.3 * exp(-t * 20))
                sub += (42 + 120 * exp(-t * 22)) / r
                return low * exp(-t * 15) * 1.3 + sin(sub * 2 * .pi) * exp(-t * 13) * 0.75
            }
        case .flame:
            return make(0.22) { t in
                let n = noise.next()
                low += (n - low) * 0.13
                return low * sin(t / 0.22 * .pi) * 1.0
            }
        case .arc:
            return make(0.16) { t in
                phase += pitch * (1 + 0.5 * sin(t * 900)) / r
                let square: Float = sin(phase * 2 * .pi) > 0 ? 1 : -1
                return (square * 0.20 + noise.next() * 0.28) * exp(-t * 26)
            }
        case .rail:
            return make(0.4) { t in
                phase += (pitch * exp(-t * 15) + 90) / r
                sub += (38 + 160 * exp(-t * 30)) / r
                return sin(phase * 2 * .pi) * exp(-t * 10) * 0.34 + noise.next() * exp(-t * 42) * 0.5 + sin(sub * 2 * .pi) * exp(-t * 11) * 0.6
            }
        case .cold:
            return make(0.24) { t in
                phase += pitch * (1 - t * 1.6) / r
                return (sin(phase * 2 * .pi) + 0.5 * sin(phase * 5.02 * .pi)) * exp(-t * 17) * 0.24 + noise.next() * exp(-t * 38) * 0.3
            }
        case .plasma:
            return make(0.22) { t in
                phase += pitch * (1.6 * exp(-t * 20) + 0.5) / r
                return sin(phase * 2 * .pi + 2.4 * sin(phase * 3.01 * .pi)) * exp(-t * 17) * 0.45
            }
        case .void:
            return make(0.45) { t in
                phase += (pitch * 0.45 + 200 * exp(-t * 9)) / r
                let n = noise.next()
                low += (n - low) * 0.06
                return sin(phase * 2 * .pi + 1.6 * sin(t * 70)) * sin(min(1, t * 30) * .pi / 2) * exp(-t * 7) * 0.6 + low * exp(-t * 9) * 0.8
            }
        }
    }

    // MARK: Everything else

    public static func boom(_ size: Float, seed: UInt32) -> [Float] {
        var noise = Noise(state: seed &* 104_729 &+ 3), low: Float = 0, lower: Float = 0, sub: Float = 0
        return make(0.35 + size * 0.75) { t in
            let n = noise.next()
            low += (n - low) * (0.03 + 0.35 * exp(-t * (16 - size * 7)))
            lower += (low - lower) * 0.5
            sub += (30 + 75 * exp(-t * 12)) / r
            let body = lower * exp(-t * (9 - size * 5.2)) * 1.7 + sin(sub * 2 * .pi) * exp(-t * (8 - size * 4)) * 0.6
            return tanh(body * (0.8 + size * 0.7))
        }
    }

    /// Notes one after another, as [frequency, start, length].
    public static func chime(_ notes: [(Float, Float, Float)], soft: Bool = false) -> [Float] {
        let length = (notes.map { $0.1 + $0.2 * 3 }.max() ?? 0.2) + 0.05
        return make(length) { t in
            notes.reduce(0) { sum, note in
                let (frequency, start, hold) = note, age = t - start
                guard age >= 0 else { return sum }
                let wave = sin(age * frequency * 2 * .pi) + (soft ? 0.12 : 0.34) * sin(age * frequency * 4 * .pi) + (soft ? 0 : 0.14) * sin(age * frequency * 6 * .pi)
                return sum + wave * min(1, age * 300) * exp(-age / hold) * 0.26
            }
        }
    }

    public static func hurt(seed: UInt32) -> [Float] {
        var noise = Noise(state: seed), phase: Float = 0, low: Float = 0
        return make(0.13) { t in
            phase += (330 - 900 * t) / r
            low += (noise.next() - low) * 0.2
            return (sin(phase * 2 * .pi) * 0.25 + low * 0.5) * exp(-t * 26)
        }
    }

    /// A machine's voice. Deeper and longer for bigger bosses.
    public static func roar(tier: Int) -> [Float] {
        let depth = Float(min(9, tier)) / 9, base = 92 - 46 * depth
        var noise = Noise(state: UInt32(tier + 1) &* 31), phase: Float = 0, second: Float = 0, low: Float = 0
        return make(1.1 + depth * 0.7) { t in
            let bend = 1 + 0.35 * sin(t * 3.1) * exp(-t) - t * 0.16, buzz = 1 + 0.02 * sin(t * 2 * .pi * (22 + 14 * depth))
            phase += base * bend * buzz / r
            second += base * 1.505 * bend / r
            let a = (phase - phase.rounded(.down)) * 2 - 1, b = (second - second.rounded(.down)) * 2 - 1
            low += ((a + b * 0.7 + noise.next() * 0.5) * 0.5 - low) * (0.10 + 0.10 * sin(t * 9))
            return tanh(low * 2.2) * min(1, t * 14) * exp(-t * (1.9 - depth * 0.6)) * 0.95
        }
    }

    public static func stomp() -> [Float] {
        var noise = Noise(state: 99), low: Float = 0, sub: Float = 0
        return make(0.4) { t in
            low += (noise.next() - low) * 0.06
            sub += (34 + 70 * exp(-t * 26)) / r
            return sin(sub * 2 * .pi) * exp(-t * 11) * 0.85 + low * exp(-t * 16) * 0.9
        }
    }

    public static func bolt() -> [Float] {
        var phase: Float = 0
        return make(0.16) { t in
            phase += (1250 * exp(-t * 13) + 170) / r
            return sin(phase * 2 * .pi + sin(phase * 4 * .pi)) * exp(-t * 19) * 0.3
        }
    }

    public static func click() -> [Float] { make(0.05) { t in sin(t * 1900 * 2 * .pi) * exp(-t * 130) * 0.3 } }

    // MARK: Music

    public enum Mood: CaseIterable, Sendable { case menu, battle, boss }

    /// Eight bars that loop without a seam.
    public static func music(_ mood: Mood) -> [Float] {
        let tempo: Float = mood == .menu ? 92 : mood == .battle ? 122 : 136
        let step = Int(r * 60 / tempo / 4), count = step * 16 * 8
        // A minor, F, C, G for the road; A minor, B flat and E for bosses.
        let chords: [[Int]] = mood == .boss ? [[45, 52, 57, 60], [45, 52, 57, 60], [46, 53, 58, 62], [40, 52, 56, 59]] : [[45, 52, 57, 60], [41, 53, 57, 60], [48, 52, 55, 60], [43, 50, 55, 59]]
        var mix = [Float](repeating: 0, count: count), pump = [Float](repeating: 1, count: count)
        func tone(_ note: Int) -> Float { 440 * pow(2, Float(note - 69) / 12) }
        /// Adds a sound at a step. Tails wrap to the start, which hides the seam.
        func add(at index: Int, _ sound: [Float], _ gain: Float) {
            for (i, v) in sound.enumerated() { mix[(index * step + i) % count] += v * gain }
        }

        var noise = Noise(state: 5)
        let kick: [Float] = {
            var phase: Float = 0
            return make(0.26) { t in
                phase += (46 + 120 * exp(-t * 34)) / r
                return sin(phase * 2 * .pi) * exp(-t * 12)
            }
        }()
        let snare: [Float] = {
            var low: Float = 0
            return make(0.2) { t in
                let n = noise.next()
                low += (n - low) * 0.3
                return (n - low) * exp(-t * 24) * 0.7 + sin(t * 190 * 2 * .pi) * exp(-t * 30) * 0.5
            }
        }()
        let hat: [Float] = {
            var low: Float = 0
            return make(0.05) { t in
                let n = noise.next()
                low += (n - low) * 0.75
                return (n - low) * exp(-t * 90)
            }
        }()
        let tom: [Float] = {
            var phase: Float = 0
            return make(0.3) { t in
                phase += (74 + 60 * exp(-t * 16)) / r
                return sin(phase * 2 * .pi) * exp(-t * 10)
            }
        }()

        // Pad: soft detuned saws under everything.
        let bar = step * 16
        for (c, chord) in chords.enumerated() {
            for (v, note) in chord.dropFirst().enumerated() {
                for detune: Float in [-0.11, 0.09] {
                    let f = tone(note) * pow(2, detune / 12)
                    var phase = Float(v) * 0.37, a: Float = 0, b: Float = 0
                    let length = bar * 2, soft = Float(step) * 3
                    for i in 0..<length + Int(soft) {
                        phase += f / r
                        phase -= phase.rounded(.down)
                        let open = 0.085 + 0.05 * sin(Float(i) / Float(length) * .pi)
                        a += (phase * 2 - 1 - a) * open
                        b += (a - b) * open
                        let level = min(1, Float(i) / soft) * min(1, Float(length + Int(soft) - i) / soft)
                        mix[(c * length + i) % count] += b * level * (mood == .menu ? 0.17 : 0.10)
                    }
                }
            }
        }

        for s in 0..<128 {
            let beat = s % 16
            if mood != .menu {
                let isKick = mood == .battle ? beat % 4 == 0 : [0, 3, 6, 8, 11, 14].contains(beat)
                if isKick {
                    add(at: s, kick, 0.50)
                    for i in 0..<step * 2 { pump[(s * step + i) % count] = min(pump[(s * step + i) % count], 0.35 + 0.65 * Float(i) / Float(step * 2)) }
                }
                if beat == 4 || beat == 12 { add(at: s, snare, 0.50) }
                if beat % 2 == 0 || mood == .boss { add(at: s, hat, beat % 4 == 2 ? 0.55 : 0.28) }
                if mood == .boss, s % 64 >= 60 { add(at: s, tom, 0.6) }
                if mood == .battle, s % 32 >= 30 { add(at: s, snare, 0.18) }
            } else if beat == 0 || beat == 10 { add(at: s, kick, 0.26) }
        }

        // Bass: a low saw with a closing filter.
        let pattern: [Int?] = mood == .menu ? [0, nil, nil, nil, nil, nil, 0, nil, nil, nil, 12, nil, nil, nil, 7, nil]
            : mood == .battle ? [0, nil, 0, 0, nil, 0, 12, nil, 0, nil, 0, 0, nil, 7, 12, 10] : [0, 0, 12, 0, 0, 1, 0, 12, 0, 0, 12, 0, 1, 0, 3, 1]
        for s in 0..<128 {
            guard let move = pattern[s % 16] else { continue }
            let f = tone(chords[s / 32][0] - 12 + move), length = Int(Float(step) * (mood == .menu ? 3 : 0.95))
            var phase: Float = 0, a: Float = 0, b: Float = 0
            for i in 0..<length {
                let t = Float(i) / r, k = (s * step + i) % count
                phase += f / r
                phase -= phase.rounded(.down)
                let open = 0.045 + 0.20 * exp(-t * 15)
                a += (phase * 2 - 1 - a) * open
                b += (a - b) * open
                mix[k] += (b * 0.36 + sin(phase * 2 * .pi) * 0.07) * min(1, t * 400) * min(1, Float(length - i) / 300)
            }
        }

        // A bright figure on top, with an echo three steps later.
        let figure: [Int?] = mood == .menu ? [3, nil, nil, 1, nil, nil, 2, nil, nil, nil, 3, nil, 1, nil, nil, nil]
            : mood == .battle ? [1, nil, 2, nil, 3, nil, 2, 1, nil, 2, nil, 3, nil, 1, 2, nil] : [3, nil, nil, 3, nil, nil, 2, nil, 3, nil, nil, 1, nil, nil, 2, nil]
        for s in 0..<128 where mood != .battle || s >= 32 {
            guard let voice = figure[s % 16] else { continue }
            let f = tone(chords[s / 32][voice] + 12), hold: Float = mood == .menu ? 5 : 9
            let pluck = make(0.5) { t in
                let p = t * f
                let wave = sin(p * 2 * .pi) + 0.35 * sin(p * 4 * .pi) * exp(-t * 14) + 0.2 * sin(p * 6 * .pi) * exp(-t * 20)
                return wave * min(1, t * 350) * exp(-t * hold) * 0.5
            }
            let gain: Float = mood == .menu ? 0.36 : 0.34
            add(at: s, pluck, gain)
            add(at: s + 3, pluck, gain * 0.42)
            add(at: s + 6, pluck, gain * 0.18)
        }

        // Everything but the drums ducks under the kick, then a soft limit.
        var peak: Float = 0.001
        for i in mix.indices {
            mix[i] = tanh(mix[i] * (0.55 + 0.45 * pump[i]) * 1.15)
            peak = max(peak, abs(mix[i]))
        }
        for i in mix.indices { mix[i] *= 0.82 / peak }
        return mix
    }
}
