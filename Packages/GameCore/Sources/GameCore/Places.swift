/// The light and colours of a stretch of the bridge. A new one starts every five levels.
public struct Zone: Sendable {
    public let name: String
    public let horizon, water, deck, towers, sunlight, skylight, groundlight, blocks: RGB
    public let sun, ambient: Float
    public var rain = false

    public static let all: [Zone] = [
        .init(name: "Harbor bridge", horizon: RGB(0xFDE6CB), water: RGB(0x2B9199), deck: RGB(0xD3CABC), towers: RGB(0xD5432D), sunlight: RGB(0xFFF0D6), skylight: RGB(0xC6EAEC), groundlight: RGB(0x9A8672), blocks: RGB(0x71B2B5), sun: 2.3, ambient: 1.7),
        .init(name: "Scrap flats", horizon: RGB(0xFFF3E2), water: RGB(0xD8AE80), deck: RGB(0xE2D6C6), towers: RGB(0x3E8E93), sunlight: RGB(0xFFF6E4), skylight: RGB(0xDCECF6), groundlight: RGB(0xC7A98C), blocks: RGB(0xA8693F), sun: 2.6, ambient: 1.7),
        .init(name: "Foundry row", horizon: RGB(0xFFD894), water: RGB(0x8A4A2C), deck: RGB(0xCBB4A0), towers: RGB(0x5B3A33), sunlight: RGB(0xFFDCAE), skylight: RGB(0xFFCFA4), groundlight: RGB(0x7A4A38), blocks: RGB(0xAB5A32), sun: 2.4, ambient: 1.5),
        .init(name: "Data district", horizon: RGB(0xFFC0A0), water: RGB(0x5C3A6C), deck: RGB(0xB9A5B4), towers: RGB(0x7A4A7C), sunlight: RGB(0xFFCDB4), skylight: RGB(0xE4B6D4), groundlight: RGB(0x5E4468), blocks: RGB(0x8C4E7A), sun: 2.1, ambient: 1.6),
        .init(name: "Storm grid", horizon: RGB(0x7FA9A8), water: RGB(0x1B434C), deck: RGB(0x8B979A), towers: RGB(0xC4532E), sunlight: RGB(0xD6F0F4), skylight: RGB(0xA6CCD2), groundlight: RGB(0x35474E), blocks: RGB(0x376369), sun: 1.9, ambient: 1.5, rain: true),
        .init(name: "The core", horizon: RGB(0xFF7A4A), water: RGB(0x3B0C12), deck: RGB(0xA58D86), towers: RGB(0x2B1A1F), sunlight: RGB(0xFFB796), skylight: RGB(0xF0A08C), groundlight: RGB(0x4A1F22), blocks: RGB(0x7D1E1D), sun: 2.1, ambient: 1.5)
    ]

    public static func index(level: Int) -> Int { ((level - 1) / 5) % all.count }
}

/// A giant AI waits at the end of every third level.
public struct BossInfo: Sendable, Equatable {
    public let tier: Int
    public let name: String
    public let feet: Int
    /// Height on screen. Real feet would not fit, so it grows more slowly than the sign says.
    public let height: Float

    /// Which of the ten models it uses.
    public var model: Int { tier % 10 }

    private static let roster: [(String, Double)] = [
        ("Tin Can", 12), ("Forklift", 16), ("Claw Machine", 22), ("Flip Flop", 30), ("Hive Server", 40),
        ("Lockdown", 52), ("Firewall", 66), ("The Cloud", 82), ("System Crash", 100), ("Singularity", 140)
    ]

    public static func at(level: Int) -> BossInfo? {
        guard level % 3 == 0 else { return nil }
        let tier = level / 3 - 1, lap = tier / 10, entry = roster[tier % 10]
        var feet = entry.1
        for _ in 0..<lap { feet *= 2.2 }
        let step = Float(min(tier, 12))
        return BossInfo(tier: tier, name: (lap > 0 ? "Bigger " : "") + entry.0,
                        feet: Int((feet + (lap > 0 ? 100 : 0)).rounded()),
                        height: 2.9 + 1.5 * step * (1 - step * 0.012))
    }
}
