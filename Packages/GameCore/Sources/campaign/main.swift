// Plays the campaign with a bot and prints one line per level.
//   swift run -c release campaign [levels] [careful|clumsy|idle] [runs]
import Foundation
import GameCore

struct Tally {
    var tries = 0, clears = 0, seconds: Float = 0, squad = 0, fight: Float = 0, idleWins = 0, idleTries = 0
    /// Upgrades owned at the start of each try.
    var owned = (squad: 0, power: 0, rate: 0, mark: 0)
}

struct Attempt {
    var won = false, seconds: Float = 0, fight: Float = 0, frames = 0

    init(_ world: World, _ style: Bot.Style) {
        let frame: Float = 1 / 120
        var bot = Bot(style)
        world.start(level: world.save.level)
        while world.phase == .playing, seconds < 240 {
            bot.play(world)
            world.step(frame)
            world.events.removeAll(keepingCapacity: true)
            seconds += frame
            frames += 1
            if world.boss?.hasArrived == true { fight += frame }
        }
        won = world.phase == .won
    }
}

let arguments = CommandLine.arguments.dropFirst()
let levels = arguments.first.flatMap { Int($0) } ?? 36
let style = arguments.dropFirst().first.flatMap { Bot.Style(rawValue: $0) } ?? .careful
let runs = arguments.dropFirst(2).first.flatMap { Int($0) } ?? 20
var tallies = [Tally](repeating: Tally(), count: levels + 1)
var frames = 0
let started = Date()

for run in 0..<runs {
    let world = World(seed: UInt64(run * 977 + 5))
    while world.save.level <= levels {
        let level = world.save.level
        world.save.spendEverything()
        if run < 6 {
            // What happens to a player at the same point who never moves?
            let still = Attempt(World(save: world.save, seed: UInt64(run * 31 + level)), .idle)
            tallies[level].idleTries += 1
            tallies[level].idleWins += still.won ? 1 : 0
            frames += still.frames
        }
        let attempt = Attempt(world, style)
        frames += attempt.frames
        tallies[level].tries += 1
        tallies[level].owned.squad += world.save.squad
        tallies[level].owned.power += world.save.power
        tallies[level].owned.rate += world.save.rate
        tallies[level].owned.mark += world.save.marks[world.save.gun]
        tallies[level].seconds += attempt.seconds
        tallies[level].squad += world.run.bestSquad
        if attempt.won {
            tallies[level].clears += 1
            tallies[level].fight += attempt.fight
        }
        if tallies[level].tries > runs * 30 { break }
    }
}

print("level  tries  seconds  squad  boss fight  idle wins   owned: squad power rate mark")
for level in 1...levels where tallies[level].tries > 0 {
    let t = tallies[level]
    print(String(format: "%5d  %5.1f  %7.0f  %5.0f  %10.0f  %8.0f%%          %5d %5d %4d %4d", level, Double(t.tries) / Double(max(1, t.clears)), t.seconds / Float(t.tries),
                 Double(t.squad) / Double(t.tries), t.fight / Float(max(1, t.clears)), 100 * Double(t.idleWins) / Double(max(1, t.idleTries)),
                 t.owned.squad / t.tries, t.owned.power / t.tries, t.owned.rate / t.tries, t.owned.mark / t.tries))
}
print(String(format: "%d frames, %.4f ms each", frames, Date().timeIntervalSince(started) / Double(frames) * 1000))
