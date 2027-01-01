import Foundation
import Testing
@testable import GameCore

/// Plays one level and returns the world as it ended.
private func play(level: Int, save: Save = Save(), style: Bot.Style, seed: UInt64) -> World {
    let world = World(save: save, seed: seed)
    var bot = Bot(style), seconds: Float = 0
    world.start(level: level)
    while world.phase == .playing, seconds < 240 {
        bot.play(world)
        world.step(1 / 120)
        world.events.removeAll(keepingCapacity: true)
        seconds += 1 / 120
    }
    return world
}

/// A save that has reached a level with sensible upgrades.
private func veteran(level: Int) -> Save {
    var save = Save()
    save.level = level
    save.stars = Array(repeating: 2, count: level - 1)
    save.gun = Gun.all.lastIndex { save.level > $0.level } ?? 0
    save.squad = min(Save.topSquad, level / 2)
    save.power = level
    save.rate = min(Save.topRate, level)
    return save
}

@Test func everyLevelEnds() {
    for level in 1...45 {
        let world = play(level: level, save: veteran(level: level), style: .clumsy, seed: UInt64(level))
        #expect(world.phase == .won || world.phase == .lost, "Level \(level) never ended")
        #expect(world.run.droids > 0)
        #expect(world.save.isSound)
    }
}

@Test func aNewPlayerCanWinTheFirstLevels() {
    for level in 1...3 {
        var save = Save()
        save.level = level
        save.stars = Array(repeating: 3, count: level - 1)
        save.gun = level - 1
        save.squad = level - 1
        let wins = (0..<12).count { play(level: level, save: save, style: .careful, seed: UInt64($0 + 1)).phase == .won }
        #expect(wins >= 6, "Level \(level) was won \(wins) times in 12")
    }
}

@Test func winningMovesTheCampaignOn() {
    var world = play(level: 1, style: .careful, seed: 3)
    var seed: UInt64 = 4
    while world.phase != .won {
        world = play(level: 1, save: world.save, style: .careful, seed: seed)
        seed += 1
    }
    #expect(world.save.level == 2)
    #expect(world.save.stars.count == 1)
    #expect((1...3).contains(world.run.stars))
    #expect(world.run.unlockedGun == 1)
    #expect(world.save.gun == 1)
    #expect(world.save.resistance == world.run.standing)
    #expect(world.save.scrap == Int(world.run.scrap))
}

@Test func replayingAnEarlierLevelKeepsTheBestStars() {
    var save = veteran(level: 12)
    save.stars[1] = 3
    let before = save
    let world = play(level: 2, save: save, style: .careful, seed: 9)
    #expect(world.save.level == 12)
    #expect(world.save.stars[1] == 3)
    #expect(world.save.resistance == before.resistance)
}

@Test func theListsNeverOutgrowTheirSpace() {
    let world = World(save: veteran(level: 40), seed: 2)
    var bot = Bot(.careful)
    world.start(level: 40)
    for _ in 0..<(120 * 90) where world.phase == .playing {
        bot.play(world)
        world.step(1 / 120)
        world.events.removeAll(keepingCapacity: true)
        #expect(world.droids.count <= World.maxDroids)
        #expect(world.bullets.count <= World.maxBullets)
        #expect(world.particles.count <= World.maxParticles)
        #expect(world.squad.count <= World.maxSquad)
    }
}

@Test func theSquadKeepsUpWithAFinger() {
    let world = World(seed: 1)
    world.start(level: 1)
    world.move(to: 2)
    for _ in 0..<12 { world.step(1 / 120) }
    // A tenth of a second later it has covered more than nine tenths of the way.
    #expect(world.squadX > 1.8)
}

@Test func aLongPauseDoesNotSkipTheGameAhead() {
    let world = World(seed: 1)
    world.start(level: 1)
    world.step(30)
    #expect(world.distance < World.startDistance + 2)
}

@Test func savesSurviveEncoding() throws {
    var save = veteran(level: 8)
    save.name = "Zoë"
    let copy = try JSONDecoder().decode(Save.self, from: JSONEncoder().encode(save))
    #expect(copy == save)
    save.marks[0] = 99
    #expect(!save.isSound)
}

@Test func intelNamesWhatIsNew() {
    let save = veteran(level: 11)
    #expect(Intel(level: 7, save: save).arrivals == [.shield])
    #expect(Intel(level: 11, save: save).arrivals == [.gunner, .giant])
    #expect(Intel(level: 11, save: save).generation == 2)
    #expect(Intel(level: 12, save: save).boss?.name == "Flip Flop")
    #expect(Intel(level: 12, save: save).bossIn == 0)
    #expect(Intel(level: 13, save: save).bossIn == 2)
    #expect(Intel(level: 31, save: save).generation == nil)
}

@Test func theCampaignCoversThirtyLevels() {
    #expect(Chapter.all.map(\.levels.upperBound) == [5, 10, 15, 20, 25, 30])
    #expect(Chapter.at(level: 30)?.id == 5)
    #expect(Chapter.at(level: 31) == nil)
    #expect(BossInfo.at(level: 30)?.name == "Singularity")
}
