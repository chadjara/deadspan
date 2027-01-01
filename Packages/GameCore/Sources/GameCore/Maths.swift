#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

@inlinable public func clamp(_ value: Float, _ low: Float, _ high: Float) -> Float { value < low ? low : value > high ? high : value }
@inlinable public func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * t }

/// How far to move toward a target this frame. The result looks the same at 30, 60 or 120 frames per second.
@inlinable public func ease(_ rate: Float, _ dt: Float) -> Float { 1 - exp(-rate * dt) }

/// Fast random numbers for play. Not for anything secret.
public struct Dice: RandomNumberGenerator, Sendable {
    private var state: UInt64

    public init(seed: UInt64) { state = seed &+ 0x9E37_79B9_7F4A_7C15 }

    public mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    /// From 0 up to, but not including, 1.
    public mutating func unit() -> Float { Float(next() >> 40) * (1 / 16_777_216) }
    public mutating func range(_ low: Float, _ high: Float) -> Float { low + unit() * (high - low) }
    public mutating func below(_ count: Int) -> Int { Int(unit() * Float(count)) }
    public mutating func chance(_ p: Float) -> Bool { unit() < p }
    public mutating func sign() -> Float { unit() < 0.5 ? -1 : 1 }
}

/// Lays out levels. The same level and attempt always give the same road.
struct LevelDice {
    private var a: UInt32
    init(seed: Int) { a = UInt32(truncatingIfNeeded: seed) }

    mutating func unit() -> Float {
        a = a &+ 0x6D2B_79F5
        var t = (a ^ (a >> 15)) &* (1 | a)
        t = (t &+ ((t ^ (t >> 7)) &* (61 | t))) ^ t
        return Float(Double(t ^ (t >> 14)) / 4_294_967_296)
    }
}
