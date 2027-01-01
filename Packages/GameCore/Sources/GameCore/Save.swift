#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Everything the player keeps between runs.
public struct Save: Codable, Equatable, Sendable {
    /// The player's name. It never leaves the device.
    public var name = ""
    public var level = 1
    public var scrap = 0
    public var droids = 0
    /// Losses in a row on the current level. Each adds 10% damage to the next try.
    public var fails = 0
    public var squad = 0
    public var power = 0
    public var rate = 0
    public var gun = 0
    public var marks = [Int](repeating: 1, count: Gun.all.count)
    /// One to three stars for each cleared level.
    public var stars: [Int] = []
    /// Everyone who has come through a level alive.
    public var resistance = 0
    /// Survivors of the last cleared level who march on to the next one.
    public var veterans = 0
    /// The last chapter whose story the player has read.
    public var chapterSeen = 0

    public init() {}

    /// False for a save that could not have come from this game.
    public var isSound: Bool {
        level >= 1 && level < 100_000 && Gun.all.indices.contains(gun) && marks.count == Gun.all.count
            && marks.allSatisfy { (1...Gun.topMark).contains($0) } && scrap >= 0 && resistance >= 0
            && (0...Self.topSquad).contains(squad) && (0...Self.topRate).contains(rate) && (0...400).contains(power)
            && (0...Self.topVeterans).contains(veterans) && stars.count < level && stars.allSatisfy { (1...3).contains($0) }
    }

    public var gunsUnlocked: Int { Gun.all.indices.count { isUnlocked($0) } }
    public func stars(level: Int) -> Int { stars.indices.contains(level - 1) ? stars[level - 1] : 0 }

    // MARK: Upgrades

    public enum Upgrade: CaseIterable, Sendable { case squad, power, rate }

    public static let topSquad = 17, topRate = 30, topVeterans = 12

    public func isMaxed(_ upgrade: Upgrade) -> Bool {
        switch upgrade {
        case .squad: squad >= Self.topSquad
        case .power: power >= 400
        case .rate: rate >= Self.topRate
        }
    }

    public func cost(_ upgrade: Upgrade) -> Int {
        switch upgrade {
        case .squad: Int((45 * pow(1.42, Double(squad))).rounded())
        case .power: Int(min(1e15, (50 * pow(1.2, Double(power))).rounded()))
        case .rate: Int((55 * pow(1.25, Double(rate))).rounded())
        }
    }

    /// Buys one step. False if it is maxed or there is not enough scrap.
    @discardableResult public mutating func buy(_ upgrade: Upgrade) -> Bool {
        let price = cost(upgrade)
        guard !isMaxed(upgrade), scrap >= price else { return false }
        scrap -= price
        switch upgrade {
        case .squad: squad += 1
        case .power: power += 1
        case .rate: rate += 1
        }
        return true
    }

    public func isUnlocked(_ gun: Int) -> Bool { level > Gun.all[gun].level }

    public func markCost(_ gun: Int) -> Int {
        Int((60 * pow(1.48, Double(gun)) * pow(1.7, Double(marks[gun] - 1))).rounded())
    }

    @discardableResult public mutating func upgradeGun(_ gun: Int) -> Bool {
        let price = markCost(gun)
        guard isUnlocked(gun), marks[gun] < Gun.topMark, scrap >= price else { return false }
        scrap -= price
        marks[gun] += 1
        return true
    }

    // MARK: What the upgrades do

    public var startingSquad: Int { 3 + squad + veterans }
    public var powerBonus: Float { pow(1.08, Float(power)) }
    public var rateBonus: Float { pow(1.03, Float(rate)) }
    public static func markBonus(_ mark: Int) -> Float { 1 + 0.09 * Float(mark - 1) }
    public func grit(level: Int) -> Float { level == self.level ? min(1, 0.1 * Float(fails)) : 0 }
}

/// How hard and how rewarding each level is. Tuned with the `campaign` tool.
enum Balance {
    static func health(_ level: Int) -> Float { 14 * pow(1.235, Float(min(level, 34) - 1)) * pow(1.07, Float(max(0, level - 34))) }
    /// Extra health for hordes, so standing still stops working once the squad is strong.
    static func toughness(_ level: Int) -> Float { 1 + min(1.55, max(0, Float(level - 3)) * 0.12) }
    static func pay(_ level: Int) -> Double { let l = Double(level - 1); return 1 + 0.16 * l + 0.006 * l * l }
    static func bossHealth(_ level: Int) -> Float { health(level) * min(11_000, 560 * Float(level) - 680) }
}
