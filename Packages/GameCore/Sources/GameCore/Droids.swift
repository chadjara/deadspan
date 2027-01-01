public enum DroidKind: Int, CaseIterable, Sendable {
    case walker, runner, shield, volatile, gunner, flyer, brute, giant

    struct Stats {
        var health: Float, speed: Float, size: Float, radius: Float, pay: Double
        /// Gunners lost each time it strikes. 0: it is destroyed on contact and takes one gunner with it.
        var bite = 0
    }

    static let stats: [Stats] = [
        Stats(health: 1, speed: 2.1, size: 1, radius: 0.42, pay: 1),
        Stats(health: 0.7, speed: 5, size: 0.94, radius: 0.40, pay: 1),
        Stats(health: 4, speed: 1.9, size: 1.04, radius: 0.50, pay: 2),
        Stats(health: 3, speed: 1.9, size: 1.25, radius: 0.62, pay: 3),
        Stats(health: 2.4, speed: 1.8, size: 1.04, radius: 0.46, pay: 3),
        Stats(health: 1.5, speed: 4.1, size: 1, radius: 0.50, pay: 2),
        Stats(health: 15, speed: 1.7, size: 1.95, radius: 0.95, pay: 9, bite: 2),
        Stats(health: 62, speed: 1.45, size: 3.3, radius: 1.5, pay: 30, bite: 4)
    ]
}

/// The AI improves every five levels, from tin cans to the ascended.
public struct Generation: Sendable {
    public let name: String
    public let trait: String
    /// Body colours, runner colours, and the sparks and scrap they break into.
    public let bodies: [RGB]
    public let runners: [RGB]
    public let scraps: [RGB]

    public static let all: [Generation] = [
        .init(name: "Tin cans", trait: "Slow and simple", bodies: [0xC3CACD, 0xCF8F5E, 0xAEBBA6, 0xD9B673].map { RGB($0) }, runners: [0xD9572F, 0xE08A2C].map { RGB($0) }, scraps: [0xFFD27A, 0x8F979B, 0x4B5358].map { RGB($0) }),
        .init(name: "Workers", trait: "Some carry shields", bodies: [0xF0B62E, 0xE5822F, 0xE8DFCC, 0xF0B62E].map { RGB($0) }, runners: [0xD6452C, 0xE5822F].map { RGB($0) }, scraps: [0xFFD27A, 0xF0B62E, 0x2B3136].map { RGB($0) }),
        .init(name: "Soldiers", trait: "They shoot back", bodies: [0x77835F, 0x6A757C, 0x857459, 0x77835F].map { RGB($0) }, runners: [0x8F3A30, 0xA5512F].map { RGB($0) }, scraps: [0xFF8A4A, 0x6A757C, 0x22282C].map { RGB($0) }),
        .init(name: "Androids", trait: "They dodge your shots", bodies: [0xFFFFFF, 0xF1F4F5, 0xFBF3E6, 0xE9F1F4].map { RGB($0) }, runners: [0xFFB59E, 0xFFD0A6].map { RGB($0) }, scraps: [0xBFF4FF, 0xFFFFFF, 0x20262B].map { RGB($0) }),
        .init(name: "The hive", trait: "They fly", bodies: [0x434A5C, 0x54446C, 0x3A4A58, 0x5A4458].map { RGB($0) }, runners: [0x8A3F9C, 0x6A3FB0].map { RGB($0) }, scraps: [0xE0A6FF, 0x54446C, 0x0E1118].map { RGB($0) }),
        .init(name: "The ascended", trait: "They blink closer", bodies: [0xFFF6DE, 0xFFE9AE, 0xFFFFFF, 0xF6DFA0].map { RGB($0) }, runners: [0xFFB25A, 0xFF9A5A].map { RGB($0) }, scraps: [0xFFF3C0, 0xFFCF4A, 0xFFFFFF].map { RGB($0) })
    ]

    public static func index(level: Int) -> Int { min(5, (level - 1) / 5) }
}
