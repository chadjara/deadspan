/// A chapter of the story: five levels against one generation of droids.
public struct Chapter: Sendable, Identifiable {
    public let id: Int
    public let name: String
    public let story: String

    public var levels: ClosedRange<Int> { id * 5 + 1...id * 5 + 5 }

    public static let all: [Chapter] = [
        .init(id: 0, name: "Tin cans", story: "The first machines were built to take out the trash. One night they decided that meant us. Hold the bridge."),
        .init(id: 1, name: "Workers", story: "The AI has taken the factories. The machines that used to build our cars now build each other."),
        .init(id: 2, name: "Soldiers", story: "It found the army's blueprints. These droids carry guns, and they know how to use them."),
        .init(id: 3, name: "Androids", story: "It has studied every fight you have won. The new ones are fast, they never tire, and they dodge."),
        .init(id: 4, name: "The hive", story: "Thousands of bodies, one mind. What one of them sees, all of them know. Watch the sky."),
        .init(id: 5, name: "The ascended", story: "It hardly needs metal now. Reach the core and shut down Singularity before it leaves the planet.")
    ]

    /// The campaign ends here. Later levels are endless mode.
    public static let lastLevel = 30
    public static let ending = "Singularity is down. The lights come back on, one city at a time. But out in the scrap, something is still humming."

    /// Nil in endless mode.
    public static func at(level: Int) -> Chapter? { level <= lastLevel ? all[(level - 1) / 5] : nil }
}

extension DroidKind {
    public var name: String {
        switch self {
        case .walker: "Walkers"
        case .runner: "Runners"
        case .shield: "Shield droids"
        case .volatile: "Bombers"
        case .gunner: "Gun droids"
        case .flyer: "Flyers"
        case .brute: "Brutes"
        case .giant: "Giants"
        }
    }

    public var warning: String {
        switch self {
        case .walker: "Slow, and there are a lot of them."
        case .runner: "More than twice as fast as walkers."
        case .shield: "Take four times the fire to drop."
        case .volatile: "Blow up on contact. Shoot them in a crowd."
        case .gunner: "Stop and shoot at you. Keep moving."
        case .flyer: "Fast, and they come in over the others."
        case .brute: "Take two gunners with every hit."
        case .giant: "Take four gunners with every hit."
        }
    }

    /// The first level it can turn up in.
    public var firstLevel: Int {
        switch self {
        case .walker: 1
        case .runner: 2
        case .brute: 4
        case .shield: 7
        case .volatile: 10
        case .gunner, .giant: 11
        case .flyer: 21
        }
    }
}

/// What the player is told to expect from a level.
public struct Intel: Sendable, Equatable {
    public let level: Int
    public let place: String
    public let droids: Int
    /// How much bigger the level is than the one before, in percent.
    public let moreDroids: Int
    /// How much tougher each droid is than in the level before, in percent.
    public let tougher: Int
    /// Droids that were not in the level before.
    public let arrivals: [DroidKind]
    /// Set at the start of a chapter.
    public let generation: Int?
    public let boss: BossInfo?
    /// Levels until the next boss, 0 if it is this one.
    public let bossIn: Int

    public init(level: Int, save: Save) {
        func count(_ l: Int) -> Int { LevelPlan(level: l, save: save).total }
        func health(_ l: Int) -> Float { Balance.health(l) * Balance.toughness(l) }
        self.level = level
        place = Zone.all[Zone.index(level: level)].name
        droids = count(level)
        moreDroids = level > 1 ? Int((Float(droids) / Float(count(level - 1)) * 100 - 100).rounded()) : 0
        tougher = level > 1 ? Int((health(level) / health(level - 1) * 100 - 100).rounded()) : 0
        arrivals = DroidKind.allCases.filter { $0.firstLevel == level && $0 != .walker }
        generation = (level - 1) % 5 == 0 && level <= Chapter.lastLevel ? Generation.index(level: level) : nil
        bossIn = (3 - level % 3) % 3
        boss = BossInfo.at(level: level + bossIn)
    }
}

extension Save {
    /// Damage the starting squad can do each second with a gun.
    public func firepower(gun: Int, gunners: Int) -> Int {
        let s = Gun.all[gun].stats
        return Int((s.damage * s.rate * Float(s.pellets) * powerBonus * rateBonus * Self.markBonus(marks[gun]) * Float(gunners)).rounded())
    }

    public var damagePercent: Int { Int((powerBonus * 100 - 100).rounded()) }
    public var ratePercent: Int { Int((rateBonus * 100 - 100).rounded()) }
}
