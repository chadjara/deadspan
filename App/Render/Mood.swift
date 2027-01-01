import GameCore
import simd

/// The light of a place, by day or by night.
struct Mood {
    enum Weather: Float { case rain = 0, embers = 1, dust = 2 }

    var top, horizon, ground, sun, above, below, deck, water, towers, blocks: RGB
    var toSun: SIMD3<Float>
    var haze: Float
    var clouds: Float
    var night: Float
    var wet: Float
    var weather: Weather
    var bloom: Float

    private struct Day {
        var top: UInt32, horizon: UInt32, ground: UInt32, sun: UInt32, power: Float, clouds: Float, toSun: SIMD3<Float>, weather: Weather, haze: Float
    }

    private static let days: [Day] = [
        Day(top: 0x2F7FC4, horizon: 0xDCE8E4, ground: 0x8C9A94, sun: 0xFFEBCB, power: 3.3, clouds: 0.45, toSun: [-0.50, 0.66, 0.46], weather: .dust, haze: 0.0078),
        Day(top: 0x5FA6CF, horizon: 0xF6E6CC, ground: 0xC9A37C, sun: 0xFFF0D4, power: 3.6, clouds: 0.15, toSun: [0.52, 0.72, 0.40], weather: .dust, haze: 0.0088),
        Day(top: 0x8A4A3A, horizon: 0xF2AE68, ground: 0x6A3A28, sun: 0xFFC488, power: 3.2, clouds: 0.75, toSun: [-0.62, 0.50, 0.50], weather: .embers, haze: 0.0098),
        Day(top: 0x2A1B54, horizon: 0xE48AA2, ground: 0x3A2448, sun: 0xFFA890, power: 2.7, clouds: 0.50, toSun: [0.60, 0.46, 0.52], weather: .dust, haze: 0.0085),
        Day(top: 0x2C4A54, horizon: 0x8FB0B0, ground: 0x2A3C40, sun: 0xD4EAEE, power: 2.0, clouds: 1.00, toSun: [-0.40, 0.78, 0.40], weather: .rain, haze: 0.0105),
        Day(top: 0x2A0A14, horizon: 0xD8502E, ground: 0x2A0A0C, sun: 0xFFA27A, power: 2.6, clouds: 0.80, toSun: [0.50, 0.58, 0.56], weather: .embers, haze: 0.0092)
    ]

    init(zone index: Int, dark: Bool) {
        let day = Self.days[index], zone = Zone.all[index]
        let white = RGB(repeating: 1)
        top = RGB(day.top)
        horizon = RGB(day.horizon)
        ground = RGB(day.ground)
        sun = RGB(day.sun) * day.power
        toSun = normalize(day.toSun)
        clouds = day.clouds
        haze = day.haze
        weather = day.weather
        wet = zone.rain ? 1 : 0
        deck = zone.deck
        water = zone.water
        towers = zone.towers
        blocks = zone.blocks
        night = 0
        bloom = 0.9
        above = (top * 0.5 + horizon * 0.75 + white * 0.28) * 1.05
        below = (ground * 0.55 + deck * 0.35) * (0.5 + day.power * 0.12)
        guard dark else { return }
        // The same place after dark: moonlight, lamps, stars and every light turned up.
        let hue = horizon / max(0.05, max(horizon.x, max(horizon.y, horizon.z)))
        night = 1
        top = RGB(0x050B1E) * 0.9 + top * 0.012
        horizon = hue * 0.05 + RGB(0x0E1A34) * 1.1
        ground = ground * 0.05 + RGB(0x04060C)
        sun = (RGB(0xA9C6FF) * 0.8 + hue * 0.2) * 0.95
        toSun = normalize(SIMD3(-day.toSun.x, 0.72, 0.52))
        clouds = day.clouds * 0.8
        above = RGB(0x3A5590) * 0.62 + hue * 0.075
        below = RGB(0x1A2238) * 0.5 + hue * 0.035
        water *= 0.5
        blocks *= 0.7
        haze *= 1.05
        bloom = 1.25
    }
}
