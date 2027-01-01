// The moving things in the world. All are plain values in arrays that keep their space,
// so nothing is allocated while a run is going.

public struct Gunner: Sendable {
    public var x: Float, z: Float
    /// Grows from 0 to 1 when a gunner joins.
    public var size: Float
    public var phase: Float
    public var kick: Float = 0
    public var helmet: Int
    public var skin: Int
}

public struct FallenGunner: Sendable {
    public var x: Float, z: Float, drift: Float, age: Float = 0
    public var helmet: Int, skin: Int
}

public struct Droid: Sendable {
    public var kind: DroidKind
    public var x: Float, z: Float
    public var size: Float, radius: Float
    public var phase: Float
    public var tint: Int
    public var heading: Float = 0
    /// 1 when just hit, fading to 0.
    public var flash: Float = 0
    /// Seconds since it was destroyed, or 0.
    public var wreck: Float = 0
    public var slowed: Float = 0
    public var dodge: Float = 0
    public var dodgeSpeed: Float = 0

    var id: Int32
    var health: Float, topHealth: Float
    var speed: Float
    var bite: Int
    var pay: Double
    var wreckX: Float = 0, wreckZ: Float = 0
    /// How it rolls as it falls.
    public var wreckSpin: Float { wreckX * 0.9 }
    var cooldown: Float = 0
    var hasBlinked = false
    /// Part of a boss stampede: runs straight on and does not turn.
    public internal(set) var stampedes = false
}

public struct Bullet: Sendable {
    public var x: Float, y: Float, z: Float
    public var angle: Float
    public var gun: Int
    public var age: Float = 0
    public var life: Float
    var vx: Float, vz: Float
    var damage: Float
    /// Seconds of the squad's fire this shot stands for. Signs rise by this, so every gun raises them equally.
    var weight: Float
    var pierce: Int
    var passedProp: Int32 = -1
    var hits = SIMD16<Int32>(repeating: 0)
    var hitCount = 0
}

/// A shot from a gun droid.
public struct Bolt: Sendable {
    public var x: Float, z: Float, vx: Float, vz: Float, age: Float = 0
}

/// Something on the road: a sign, a crate, a fuel drum or the crusher's launch pad.
public struct Prop: Sendable {
    public enum Kind: Sendable, Equatable {
        case squadSign, doubleSign, damageSign, rateSign
        case gunCrate(Int), squadCrate(Int)
        case drum, pad
    }

    public var kind: Kind
    public var x: Float, z: Float
    public var flash: Float = 0
    /// The number on a sign.
    public var value: Float = 0
    public var health: Float = 0
    public var topHealth: Float = 0
    /// How much of the crusher is built, smoothed for drawing.
    public var built: Float = 0
    public var sink: Float = 0
    /// Shrinks to 0 after the squad passes a sign.
    public var size: Float = 1
    public internal(set) var id: Int32
    var isUsed = false
    var isGone = false

    public var isSign: Bool {
        switch kind {
        case .squadSign, .doubleSign, .damageSign, .rateSign: true
        default: false
        }
    }

    var halfWidth: Float {
        switch kind {
        case .squadSign, .doubleSign, .damageSign, .rateSign: 1.9
        case .gunCrate, .squadCrate: 1
        case .drum: 0.45
        case .pad: 1.35
        }
    }
}

/// The armored roller that drives ahead and crushes droids.
public struct Crusher: Sendable {
    public var x: Float, z: Float
    public var health: Float
    var cooldown: Float = 0.4
}

/// A painted danger area, hit when its time runs out.
public struct Hazard: Sendable {
    public enum Shape: Sendable { case strip(width: Float), circle(radius: Float) }
    public enum Falling: Sendable { case nothing, car(Int), slab }
    enum Action: Sendable { case none, charge, stampede, breakRoad }

    public var shape: Shape
    public var x: Float, z: Float = 0
    /// Below 0 while it waits its turn.
    public var age: Float
    public var warning: Float
    public var falling = Falling.nothing
    /// The most of the squad it can take.
    var share: Float
    /// Narrows the area for big squads, so a safe lane stays safe.
    var mercy: Float = 0
    var action = Action.none
    var isQuiet = false
}

/// A wall of rubble with one gap in it.
public struct RubbleWave: Sendable {
    public var z: Float, gap: Float, wait: Float, seed: Float
    var hasHit = false
}

/// One side of the road after a boss breaks it off.
public struct BrokenRoad: Sendable {
    public var side: Float
    public var width: Float = 2.5
    public var age: Float = 0
}

/// Stand still while it is red.
public struct MotionScan: Sendable {
    public enum Light: Sendable { case yellow, red, green }
    public var age: Float = 0
    var startX: Float?
    var cooldown: Float = 0
    public var light: Light { age < 1.15 ? .yellow : age < 2.75 ? .red : .green }
}

public struct Boss: Sendable {
    public let info: BossInfo
    public var x: Float = 0, z: Float = -86
    public let radius: Float
    public var health: Float
    public let topHealth: Float
    public var flash: Float = 0
    public var phase: Float = 0
    /// How high the arms are, in radians.
    public var armRaise: Float = 0.1
    public var wreck: Float = 0
    public var hasArrived = false
    /// Where it stops to fight.
    public let stand: Float

    var cooldown: Float = 1.5
    var callCooldown: Float = 6
    var stepTimer: Float = 0
    var swing: Float = 0
    var grab: Float = 0
    var moves: [Int] = []
    var turn = 0
    var charge: Charge?

    struct Charge: Sendable {
        var age: Float = 0
        var fromZ: Float
        var x: Float
        var width: Float
        var hasHit = false
    }

    init(info: BossInfo, level: Int) {
        self.info = info
        radius = max(1.1, info.height * 0.3)
        topHealth = Balance.bossHealth(level)
        health = topHealth
        stand = -(9 + info.height * 1.05)
        switch info.model {
        case 9: moves = [0, 2, 5, 6, 1, 3, 7, 4]
        case 8: moves = [8, 2, 7]
        default: moves = [info.model]
        }
        if info.tier >= 10 { moves.append((info.tier * 3 + 1) % 8) }
    }
}

public struct Particle: Sendable {
    public var position: SIMD3<Float>
    public var size: Float
    public var age: Float = 0
    public var life: Float
    public var color: RGB
    var velocity: SIMD3<Float>
    var gravity: Float
    /// A flash of light, not a piece of something.
    public var isGlow: Bool { gravity == 0 }
}

public struct Beam: Sendable {
    public var from: SIMD3<Float>, to: SIMD3<Float>
    public var color: RGB
    public var width: Float
    public var age: Float = 0
    public var life: Float
}

/// What happened in a run, for the end screen.
public struct RunResult: Sendable, Equatable {
    public var scrap = 0.0
    public var droids = 0
    public var bestSquad = 0
    public var standing = 0
    public var lost = 0
    public var stars = 0
    public var seconds: Float = 0
    public var unlockedGun: Int?
}

/// Things the app reacts to: sounds, vibration, words on screen and saving.
public enum GameEvent: Sendable, Equatable {
    public enum Sound: Sendable, Equatable {
        case shot(Int), sign(good: Bool), boom(Float), pickUp, hurt, roar(Int), stomp, bolt, win, lose, click
    }

    case sound(Sound)
    case floatText(String, x: Float, y: Float, z: Float, good: Bool, size: Float)
    case banner(top: String, big: String, bottom: String)
    case gunChanged
    case perksChanged
    case offer([Perk])
    case save
    case finished(won: Bool)
}
