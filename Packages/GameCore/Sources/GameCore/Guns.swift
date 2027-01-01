#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

public enum ShotKind: UInt8, Sendable { case bullet, flame, arc, rail }

/// The numbers behind a gun. Damage and rate are for one gunner.
public struct GunStats: Sendable {
    public var damage: Float
    public var rate: Float
    public var pellets = 1
    public var spread: Float = 0
    public var speed: Float
    public var range: Float
    public var kind = ShotKind.bullet
    public var pierce = 0
    public var splash: Float = 0
    public var chain = 0
    public var slows = false
    public var pulls = false
    public var trail = false
    public var color: RGB
    public var width: Float
    public var length: Float
    /// Pitch and weight of the shot's sound.
    public var pitch: Float
    public var thump: Float
}

public struct Gun: Sendable {
    public let name: String
    public let type: String
    /// Clear this level to unlock the gun.
    public let level: Int
    public let stats: GunStats

    public static let all: [Gun] = [
        Gun(name: "Sidearm", type: "Pistol", level: 0, stats: .init(damage: 10, rate: 2.4, speed: 60, range: 46, color: RGB(0xFFF0B8), width: 0.05, length: 0.9, pitch: 1500, thump: 0.10)),
        Gun(name: "Rattler", type: "Submachine gun", level: 1, stats: .init(damage: 5.2, rate: 6.4, spread: 0.035, speed: 64, range: 46, color: RGB(0xFFE27A), width: 0.045, length: 0.9, pitch: 2100, thump: 0.07)),
        Gun(name: "Door Knocker", type: "Shotgun", level: 2, stats: .init(damage: 6.4, rate: 1.7, pellets: 5, spread: 0.13, speed: 58, range: 34, color: RGB(0xFFD08A), width: 0.05, length: 0.6, pitch: 900, thump: 0.13)),
        Gun(name: "Long Haul", type: "Assault rifle", level: 4, stats: .init(damage: 11.8, rate: 5.2, speed: 72, range: 52, color: RGB(0xFFF3C4), width: 0.05, length: 1.4, pitch: 1500, thump: 0.10)),
        Gun(name: "Riveter", type: "Piercing rivet gun", level: 6, stats: .init(damage: 25, rate: 2.7, speed: 70, range: 54, pierce: 3, color: RGB(0xFFFFFF), width: 0.075, length: 1.5, pitch: 1100, thump: 0.13)),
        Gun(name: "Jackhammer", type: "Light machine gun", level: 8, stats: .init(damage: 13.5, rate: 8, spread: 0.03, speed: 74, range: 54, color: RGB(0xFFD25A), width: 0.06, length: 1.5, pitch: 1000, thump: 0.10)),
        Gun(name: "Furnace", type: "Flamethrower", level: 10, stats: .init(damage: 19, rate: 8, spread: 0.14, speed: 30, range: 24, kind: .flame, pierce: 9, color: RGB(0xFF8A2A), width: 0.3, length: 0.3, pitch: 500, thump: 0.07)),
        Gun(name: "Thumper", type: "Grenade launcher", level: 12, stats: .init(damage: 88, rate: 1.7, speed: 44, range: 48, splash: 2.1, color: RGB(0xC9FF6A), width: 0.13, length: 0.35, pitch: 320, thump: 0.2)),
        Gun(name: "Buzzsaw", type: "Minigun", level: 15, stats: .init(damage: 17.5, rate: 15, spread: 0.04, speed: 80, range: 56, color: RGB(0xFFE27A), width: 0.06, length: 1.7, pitch: 1300, thump: 0.07)),
        Gun(name: "Wrecking Ball", type: "Rocket launcher", level: 18, stats: .init(damage: 215, rate: 1.3, speed: 46, range: 58, splash: 2.9, trail: true, color: RGB(0xFF5A2A), width: 0.13, length: 0.8, pitch: 220, thump: 0.24)),
        Gun(name: "Short Circuit", type: "Arc gun", level: 21, stats: .init(damage: 112, rate: 3.4, speed: 90, range: 46, kind: .arc, chain: 4, color: RGB(0x7AF0FF), width: 0.07, length: 1, pitch: 2600, thump: 0.10)),
        Gun(name: "Cold Boot", type: "Freeze cannon", level: 24, stats: .init(damage: 178, rate: 3, speed: 60, range: 52, splash: 1.7, slows: true, color: RGB(0xD6F6FF), width: 0.14, length: 0.7, pitch: 1900, thump: 0.10)),
        Gun(name: "Overload", type: "Plasma cannon", level: 27, stats: .init(damage: 275, rate: 3.4, speed: 56, range: 56, pierce: 5, color: RGB(0xFF7AD0), width: 0.2, length: 0.6, pitch: 700, thump: 0.14)),
        Gun(name: "Hard Line", type: "Railgun", level: 30, stats: .init(damage: 860, rate: 1.4, speed: 0, range: 80, kind: .rail, color: RGB(0x9BE8FF), width: 0.09, length: 1, pitch: 3000, thump: 0.16)),
        Gun(name: "Delete Key", type: "Gravity gun", level: 34, stats: .init(damage: 1050, rate: 1.15, speed: 42, range: 58, splash: 3.8, pulls: true, color: RGB(0xC08BFF), width: 0.24, length: 0.5, pitch: 140, thump: 0.24))
    ]

    /// Trim colour for each upgrade level, Mk 1 to Mk 5.
    public static let markColors = [RGB(0x9AA7B0), RGB(0xFFFFFF), RGB(0x5FD3E6), RGB(0xFF8A3C), RGB(0xFFD23C)]
    public static let topMark = 5

    /// A rough overall rating, 0 to 1, for the bar in the Guns screen.
    public static func rating(_ index: Int, mark: Int) -> Float {
        func raw(_ i: Int, _ m: Int) -> Float {
            let s = all[i].stats
            let extra: Float = s.splash > 0 ? 1.6 : s.chain > 0 ? 1.7 : s.kind == .rail ? 1.5 : s.pierce > 0 ? 1.35 : 1
            return log(s.damage * s.rate * Float(s.pellets) * extra * Save.markBonus(m))
        }
        let low = raw(0, 1) - 1, high = raw(all.count - 1, topMark) + 0.05
        return (raw(index, mark) - low) / (high - low)
    }
}
