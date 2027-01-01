import Foundation
import Synth
import Testing

@Test func soundsAreCleanAndLoudEnough() {
    var sounds: [(String, [Float])] = [
        ("boom", Synth.boom(1, seed: 1)), ("small boom", Synth.boom(0.3, seed: 2)), ("roar", Synth.roar(tier: 0)), ("big roar", Synth.roar(tier: 9)),
        ("stomp", Synth.stomp()), ("bolt", Synth.bolt()), ("hurt", Synth.hurt(seed: 4)), ("click", Synth.click()), ("chime", Synth.chime([(440, 0, 0.2)]))
    ]
    for kind in [Synth.Shot.bullet, .heavy, .flame, .arc, .rail, .cold, .plasma, .void] { sounds.append(("\(kind)", Synth.shot(kind, pitch: 900, thump: 0.12, seed: 3))) }
    for (name, samples) in sounds {
        let peak = samples.map(abs).max() ?? 0
        #expect(samples.allSatisfy { $0.isFinite && abs($0) <= 1 }, "\(name) clips")
        #expect(peak > 0.08, "\(name) is too quiet: \(peak)")
        #expect(abs(samples.last ?? 1) < 0.02, "\(name) ends with a click")
        if let folder = ProcessInfo.processInfo.environment["SOUND_DIR"] { write(samples, to: "\(folder)/\(name).f32") }
    }
}

@Test(arguments: Synth.Mood.allCases) func musicLoopsWithoutASeam(mood: Synth.Mood) {
    let samples = Synth.music(mood)
    #expect(samples.count > Synth.rate * 10)
    #expect(samples.allSatisfy { $0.isFinite && abs($0) <= 1 })
    // The jump from the last sample to the first is no bigger than jumps elsewhere.
    let steps = zip(samples, samples.dropFirst()).map { abs($0 - $1) }
    #expect(abs(samples[samples.count - 1] - samples[0]) <= (steps.max() ?? 0))
    if let folder = ProcessInfo.processInfo.environment["SOUND_DIR"] { write(samples, to: "\(folder)/music-\(mood).f32") }
}

private func write(_ samples: [Float], to path: String) {
    try? samples.withUnsafeBytes { Data($0) }.write(to: URL(fileURLWithPath: path))
}
