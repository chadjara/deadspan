import GameCore

/// Everything the player is told after a level.
struct Report: Equatable {
    var won: Bool
    var level: Int
    var place: String
    var isReplay: Bool
    var result: RunResult
    /// How far along the road a lost run got, in percent.
    var progress: Int
    var perks: [Perk]
    /// The gun the squad was holding at the end, which a crate may have swapped.
    var gun: Int
    var unlockedGun: Int?
    var next: Intel

    @MainActor init(world: World, before: Save) {
        won = world.phase == .won
        level = world.level
        place = Zone.all[Zone.index(level: world.level)].name
        isReplay = world.level < before.level
        result = world.run
        progress = Int(world.progress * 100)
        perks = world.perkOrder
        gun = world.gun
        unlockedGun = world.run.unlockedGun
        next = Intel(level: world.save.level, save: world.save)
    }

    var time: String {
        let seconds = Int(result.seconds.rounded())
        return "\(seconds / 60):" + (seconds % 60 < 10 ? "0" : "") + "\(seconds % 60)"
    }
}
