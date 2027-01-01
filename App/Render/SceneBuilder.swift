import GameCore
import simd

/// Words that float up from a place in the world.
struct FloatingWord {
    var text: String
    var place: SIMD3<Float>
    var isGood: Bool
    var size: Float
    var age: Float = 0
}

/// Turns the state of the world into lists of things to draw. Every list keeps its space between frames.
@MainActor final class SceneBuilder {
    /// Copies of one model that are drawn together.
    struct Run { var model: Int, part: Int, first: Int, count: Int, castsShadow: Bool }
    struct Light { var place = SIMD4<Float>(0, -100, 0, 1), color = SIMD4<Float>() }

    var mood = Mood(zone: 0, dark: false)
    var zone = 0
    /// Set when the phone is struggling: distant models get simpler sooner.
    var savesWork = false
    var road: Float = 0

    private(set) var runs: [Run] = []
    private(set) var lights = [Light](repeating: Light(), count: 4)
    /// Flat pictures on the road, then upright signs, then words on top of everything.
    var flats = ContiguousArray<Panel>(), signs = ContiguousArray<Panel>(), words = ContiguousArray<Panel>()
    var spots = ContiguousArray<Spot>(), streaks = ContiguousArray<Streak>()

    private let models: Models
    private let letters: Letters
    private var batches: [ContiguousArray<Instance>]
    private var castsShadow: [Bool]
    private let partCounts: [Int], heights: [Float]
    private var camera = Camera()

    private let walkers, runners, shields, bombs, rifles, brutes, giants, bosses, guns: [Int]
    private let flyers: [Int: Int]
    private let scenes: [[Int]]
    private let gunner, sign, crate, drum, pad, crusher, roller, car, slab, chunk, shot, rail, lamppost, tower, deckEdge: Int

    private static let helmets = [0xF07A1E, 0xF2C43A, 0xF4F4EE, 0x1F8A8C, 0xC7402B].map { RGB($0) }
    private static let skins = [0xF0C6A0, 0xD9A074, 0xB97B50, 0x8C5734, 0x68402A, 0x4A2D1E].map { RGB($0) }
    private static let cars = [0x2F8FBF, 0xD9482E, 0xF2C43A].map { RGB($0) }
    static let good = RGB(0x12C2A4), bad = RGB(0xF0402C), boost = RGB(0xFFB020), double = RGB(0x8A5CFF)

    init(models: Models, letters: Letters) {
        self.models = models
        self.letters = letters
        let generations = 0..<6
        walkers = generations.map { models["walker-\($0)"] }
        runners = generations.map { models["runner-\($0)"] }
        shields = generations.map { models["shield-\($0)"] }
        bombs = generations.map { models["bomb-\($0)"] }
        rifles = generations.map { models["rifle-\($0)"] }
        brutes = generations.map { models["brute-\($0)"] }
        giants = generations.map { models["giant-\($0)"] }
        flyers = [4: models["flyer-4"], 5: models["flyer-5"]]
        bosses = (0..<10).map { models["boss-\($0)"] }
        guns = Gun.all.indices.map { models["gun-\($0)"] }
        scenes = generations.map { z in (0..<3).map { models["scene-\(z)-\($0)"] } }
        gunner = models["gunner"]
        sign = models["sign"]
        crate = models["crate"]
        drum = models["drum"]
        pad = models["pad"]
        crusher = models["crusher"]
        roller = models["roller"]
        car = models["car"]
        slab = models["slab"]
        chunk = models["chunk"]
        shot = models["shot"]
        rail = models["rail"]
        lamppost = models["lamppost"]
        tower = models["tower"]
        deckEdge = models["deckEdge"]
        batches = Array(repeating: [], count: models.all.count * 3)
        castsShadow = Array(repeating: true, count: models.all.count)
        partCounts = models.all.map(\.parts.count)
        heights = models.all.map(\.height)
        for z in scenes { for m in z { castsShadow[m] = false } }
        for m in [deckEdge, shot, tower] { castsShadow[m] = false }
        flats.reserveCapacity(1024)
        signs.reserveCapacity(512)
        words.reserveCapacity(512)
        spots.reserveCapacity(2048)
        streaks.reserveCapacity(1024)
    }

    // MARK: Building

    private func add(_ model: Int, _ place: SIMD3<Float>, size: Float = 1, yaw: Float = 0, step: Float = 0, swing: Float = 0, raise: Float = 0,
                     tint: RGB = RGB(repeating: 1), flash: Float = 0, skin: RGB = RGB(repeating: 0.5), frost: Float = 0,
                     pitch: Float = 0, roll: Float = 0, crumble: Float = 0, squash: Float = 1) {
        let parts = partCounts[model]
        var part = 0
        if parts > 1 {
            // Choose by height on the screen: full detail up close, simple shapes far away.
            let tall = size * heights[model] / (max(1, distance(place, camera.eye)) * camera.tangent * 2)
            let first: Float = savesWork ? 0.085 : 0.052, second: Float = savesWork ? 0.042 : 0.026
            part = parts == 2 ? (tall > first ? 0 : 1) : tall > first ? 0 : tall > second ? 1 : 2
        }
        batches[model * 3 + part].append(Instance(
            place: SIMD4(place, size), pose: [yaw, step, swing, raise], tint: SIMD4(tint, flash), skin: SIMD4(skin, frost), tip: [pitch, roll, crumble, squash]))
    }

    private func shade(_ x: Float, _ z: Float, _ radius: Float, _ strength: Float = 0.5) {
        guard z > -52, z < 9 else { return }
        flats.append(Panel(middle: [x, 0.012, z, PanelKind.shade.rawValue], across: [radius, 0, 0, 0], along: [0, 0, -radius, 0], color: [0, 0, 0, strength], cut: .zero))
    }

    private func spot(_ place: SIMD3<Float>, _ size: Float, _ color: RGB, _ alpha: Float, solid: Float) {
        spots.append(Spot(place: SIMD4(place, size), color: SIMD4(color * alpha, alpha * solid)))
    }

    func build(_ world: World, camera: Camera, time: Float, floating: [FloatingWord], showsDistantBoss: Bool) {
        self.camera = camera
        road = world.distance
        for i in batches.indices { batches[i].removeAll(keepingCapacity: true) }
        flats.removeAll(keepingCapacity: true)
        signs.removeAll(keepingCapacity: true)
        words.removeAll(keepingCapacity: true)
        spots.removeAll(keepingCapacity: true)
        streaks.removeAll(keepingCapacity: true)
        for i in lights.indices { lights[i] = Light() }

        addBridge(world)
        addSquad(world, time)
        addDroids(world, time)
        addProps(world, time)
        addBoss(world, time)
        if showsDistantBoss, let next = (0..<3).lazy.compactMap({ BossInfo.at(level: world.save.level + $0) }).first { addDistantBoss(next, time: time) }
        addDangers(world, time)
        addShots(world, time)
        addEffects(world)
        addWords(world, floating)

        runs.removeAll(keepingCapacity: true)
        var first = 0
        for i in batches.indices where !batches[i].isEmpty {
            runs.append(Run(model: i / 3, part: i % 3, first: first, count: batches[i].count, castsShadow: castsShadow[i / 3]))
            first += batches[i].count
        }
    }

    func copyInstances(to target: UnsafeMutablePointer<Instance>, room: Int) {
        for (i, run) in runs.enumerated() {
            guard run.first + run.count <= room else {
                runs.removeSubrange(i...)
                return
            }
            batches[run.model * 3 + run.part].withUnsafeBufferPointer { (target + run.first).update(from: $0.baseAddress!, count: run.count) }
        }
    }

    // MARK: The bridge

    private func addBridge(_ world: World) {
        /// Calls back for each copy of something that repeats along the road.
        func each(_ gap: Float, from near: Float, to far: Float, _ body: (Int, Float) -> Void) {
            let run = road / gap, whole = run.rounded(.down)
            var z = (run - whole) * gap
            while z < near { z += gap }
            var index = -Int(whole) + Int(((z - (run - whole) * gap) / gap).rounded())
            while z > far {
                body(index, z)
                z -= gap
                index -= 1
            }
        }
        let broken = world.brokenRoad
        each(6, from: 12, to: -120) { _, z in
            for side: Float in [-1, 1] {
                var drop: Float = 0, roll: Float = 0
                if let broken, broken.side == side {
                    // The side that broke off falls into the depths.
                    let age = max(0, broken.age - max(0, -z) * 0.012)
                    guard age < 2 else { continue }
                    drop = age * age * 9
                    roll = age * 0.9 * -side
                }
                add(rail, [side * 4.5, -drop, z], yaw: side > 0 ? 0 : .pi, tint: mood.towers, roll: side > 0 ? roll : -roll)
                add(deckEdge, [side * 4.6, -drop, z], tint: mood.towers * 0.8)
            }
        }
        each(24, from: 10, to: -120) { _, z in
            for side: Float in [-1, 1] where broken?.side != side { add(lamppost, [side * 5.25, 0, z], yaw: side > 0 ? 0 : .pi) }
        }
        each(72, from: 30, to: -230) { _, z in add(tower, [0, 0, z], tint: mood.towers) }
        // What stands beyond the bridge.
        each(19, from: 20, to: -235) { i, z in
            for side in [-1, 1] {
                let h = abs((i &* 7919 &+ side &* 104_729) % 97), k = abs((i &* 31 &+ side &* 17) % 3)
                let x = Float(side) * (17 + Float(h % 23)), size = 0.9 + Float(h % 7) * 0.09
                // Neighbours differ a little in colour, and windows are dim by day.
                let hues: [RGB] = [[1, 1, 1], [1.28, 1.02, 0.78], [0.80, 0.96, 1.16], [1.1, 1.1, 1.06]]
                let tone = hues[h % 4] * (0.80 + Float(h % 5) * 0.08), dim: Float = -0.72 * (1 - mood.night)
                add(scenes[zone][k], [x, -14, z + Float(h % 9)], size: size, yaw: Float(side) * -0.5 + Float(h % 11) * 0.08, tint: mood.blocks * tone, flash: zone == 3 || zone == 5 ? 0 : dim)
                // A second row, further out.
                if h % 2 == 0 { add(scenes[zone][(k + 1) % 3], [x + Float(side) * 26, -14, z - 7], size: size * 1.35, yaw: Float(h % 13) * 0.3, tint: mood.blocks * tone * 0.92, flash: zone == 3 || zone == 5 ? 0 : dim) }
            }
        }
    }

    // MARK: People

    private func addSquad(_ world: World, _ time: Float) {
        let isHome = world.phase == .home
        let lean = clamp((world.targetX - world.squadX) * 0.28, -0.22, 0.22)
        let gun = guns[world.gun], mark = Gun.markColors[world.save.marks[world.gun] - 1]
        let running: Float = isHome ? 0.06 : 0.25 + min(0.55, world.scroll * 0.085)
        for i in world.squad.indices {
            let g = world.squad[i]
            let hop = world.hop > 0 ? abs(sin(world.hop * .pi * 2 + Float(i % 7))) * 0.3 * world.hop : 0
            let place = SIMD3<Float>(g.x, hop, g.z + g.kick * 0.045)
            let size = g.size * (1 + 0.12 * sin(g.size * .pi))
            let step = isHome ? time * 1.6 + Float(i) * 1.7 : g.phase
            // Everyone turns a little toward where they are heading.
            let yaw = isHome ? [0.0, 0.16, -0.16, 0.22, -0.22][i % 5] + sin(time * 0.6 + Float(i)) * 0.03 : -lean * 1.2
            add(gunner, place, size: size, yaw: yaw, step: step, swing: running, tint: Self.helmets[g.helmet], skin: Self.skins[g.skin], roll: -lean * 0.6)
            add(gun, place + [0, 0, g.kick * 0.05], size: size, yaw: yaw, step: step, swing: running, tint: mark, roll: -lean * 0.6)
            shade(g.x, g.z, 0.52 * size, 0.42)
        }
        for f in world.fallen {
            let t = min(1, f.age * 2.4)
            add(gunner, [f.x + f.drift * f.age * 0.5, 0.12 * t, f.z + f.age * 2.5], yaw: f.drift * 0.4, tint: Self.helmets[f.helmet], skin: Self.skins[f.skin],
                pitch: t * 1.45, crumble: clamp((f.age - 0.45) * 2, 0, 1))
        }
        if world.phase == .playing, world.scroll > 1 || !world.droids.isEmpty || world.boss != nil {
            // Gunfire lights up the road ahead.
            let flicker = 0.7 + 0.3 * sin(time * 61) * sin(time * 47)
            lights[0] = Light(place: [world.squadX, 1.5, -world.squadRadius - 1.6, 7.5], color: SIMD4(Gun.all[world.gun].stats.color * (0.85 * flicker * (1 + mood.night)), 0))
        }
    }

    // MARK: Droids

    private func addDroids(_ world: World, _ time: Float) {
        let g = world.generation, look = Generation.all[g]
        for i in world.droids.indices {
            let d = world.droids[i]
            guard d.z < 10 else { continue }
            var place = SIMD3<Float>(d.x, 0, d.z)
            var model = walkers[g], carried: Int?, swing: Float = 0.52, tint = look.bodies[d.tint % look.bodies.count], pitch: Float = 0
            switch d.kind {
            case .walker: break
            case .runner:
                model = runners[g]
                swing = 0.9
                pitch = 0.2
                tint = look.runners[d.tint % look.runners.count]
            case .shield: carried = shields[g]
            case .volatile: carried = bombs[g]
            case .gunner: carried = rifles[g]
            case .flyer:
                model = flyers[g] ?? runners[g]
                place.y = 1.15 + sin(time * 3.1 + d.phase * 0.2) * 0.2
                swing = 0.12
                pitch = 0.32
            case .brute:
                model = brutes[g]
                swing = 0.42
            case .giant:
                model = giants[g]
                swing = 0.38
            }
            if d.stampedes { swing = 1.05 }
            var crumble: Float = 0, roll: Float = 0
            if d.wreck > 0 {
                let t = min(1, d.wreck * 3.2)
                pitch = mix(pitch, -1.45, t * t * (3 - 2 * t))
                roll = d.wreckSpin * d.wreck
                crumble = clamp((d.wreck - 0.28) * 2.1, 0.001, 1)
                place.y = place.y * (1 - t) + 0.1 * d.size * t
            }
            // Big droids are hit all the time, so they only glint. Small ones flash.
            let flash = d.flash * (d.size > 1.6 ? 0.3 : 0.75)
            let frost: Float = d.slowed > 0 ? min(1, d.slowed * 2) : 0
            add(model, place, size: d.size, yaw: d.heading, step: d.phase, swing: swing, tint: tint, flash: flash, frost: frost, pitch: pitch, roll: roll, crumble: crumble)
            if let carried { add(carried, place, size: d.size, yaw: d.heading, step: d.phase, swing: swing, tint: tint, flash: flash, frost: frost, pitch: pitch, roll: roll, crumble: crumble) }
            if d.wreck == 0 { shade(d.x, d.z, d.radius * 1.35, 0.45) }
        }
    }

    private func addBoss(_ world: World, _ time: Float) {
        guard let b = world.boss else { return }
        let scale = b.info.height / 10
        let shakeX = b.wreck > 0 ? sin(time * 50) * 0.1 : 0
        let isFloating = b.info.model == 7 || b.info.model == 9
        let place = SIMD3<Float>(b.x + shakeX, (isFloating ? (0.5 + sin(time * 1.1) * 0.35) * scale : 0) - max(0, b.wreck - 1.2) * 1.5, b.z)
        add(bosses[b.info.model], place, size: scale, step: b.phase, swing: b.hasArrived ? 0.07 : 0.34, raise: b.armRaise, flash: b.flash * 0.22,
            pitch: b.wreck > 0 ? 0.12 * min(1, b.wreck) : 0, crumble: b.wreck > 0.5 ? clamp((b.wreck - 0.5) * 0.7, 0.001, 1) : 0)
        shade(b.x, b.z, b.radius * 1.5, 0.6)
        let hue = Self.bossGlow[b.info.model]
        lights[3] = Light(place: [b.x, b.info.height * 0.55, b.z + b.radius + 1.5, 7 + b.info.height * 0.9], color: SIMD4(hue * (0.7 + 0.5 * mood.night) * (1 + 0.15 * sin(time * 3)), 0))
    }

    /// The light each boss throws on the road.
    private static let bossGlow = [0xFF8A2A, 0xFF8A2A, 0xFF3E8A, 0x6E7CFF, 0x2CFFC8, 0xFF5A3A, 0xFF6A14, 0x5AC8FF, 0xFF2A5A, 0xFFB84A].map { RGB($0) }

    /// The next boss, standing far off behind the menu.
    private func addDistantBoss(_ info: BossInfo, time: Float) {
        add(bosses[info.model], [0.6, 0, -46], size: 1.15, step: time * 0.4, swing: 0.02, raise: 0.1 + sin(time * 0.5) * 0.08)
        shade(0.6, -46, 5, 0.5)
    }

    // MARK: Things on the road

    private func addProps(_ world: World, _ time: Float) {
        let up = normalize(SIMD3<Float>(0, 1, -0.10)), right = SIMD3<Float>(1, 0, 0)
        for p in world.props {
            switch p.kind {
            case .squadSign, .doubleSign, .damageSign, .rateSign:
                let value = Int(p.value.rounded()), text: String, small: String?, hue: RGB
                switch p.kind {
                case .squadSign:
                    text = value >= 0 ? "+\(value)" : "\u{2212}\(-value)"
                    small = nil
                    hue = value > 0 ? Self.good : value < 0 ? Self.bad : RGB(0x8A9AA0)
                case .doubleSign:
                    text = "\u{00D7}\(value)"
                    small = "GUNNERS"
                    hue = Self.double
                case .damageSign:
                    text = "+\(value)%"
                    small = "DAMAGE"
                    hue = Self.boost
                default:
                    text = "+\(value)%"
                    small = "FIRE RATE"
                    hue = Self.boost
                }
                let s = p.size, bump = 1 + p.flash * 0.03
                add(sign, [p.x, 0, p.z], size: s, tint: hue)
                signs.append(Panel(middle: [p.x, 1.61 * s, p.z, PanelKind.sign.rawValue], across: [1.74 * s, 0, 0, p.flash], along: SIMD4(up * 0.74 * s, 0), color: SIMD4(hue, 0.90 * s), cut: .zero))
                let centre = SIMD3<Float>(p.x, (small == nil ? 1.61 : 1.80) * s, p.z + 0.09)
                letters.layOut(text, at: centre + [0.035, -0.035, -0.02], right: right, up: up, size: (small == nil ? 0.96 : 0.66) * s * bump, color: [0, 0.02, 0.03, 0.55], into: &signs)
                letters.layOut(text, at: centre, right: right, up: up, size: (small == nil ? 0.96 : 0.66) * s * bump, color: [1, 1, 1, 1], glow: 0.5, into: &signs)
                if let small { letters.layOut(small, at: [p.x, 1.12 * s, p.z + 0.09], right: right, up: up, size: 0.27 * s, color: [1, 1, 1, 1], glow: 0.3, into: &signs) }
            case let .gunCrate(index):
                add(crate, [p.x, 0, p.z], tint: Self.boost, flash: p.flash * 0.5)
                // The gun inside turns slowly above its crate.
                let yaw = time * 1.5, hold = SIMD3<Float>(0.14, 1.075, -0.55) * 1.7
                let turned = SIMD3(hold.x * cos(yaw) + hold.z * sin(yaw), hold.y, hold.z * cos(yaw) - hold.x * sin(yaw))
                add(guns[index], SIMD3(p.x, 2.2 + sin(time * 2.4) * 0.07, p.z) - turned, size: 1.7, yaw: yaw, tint: Gun.markColors[world.save.marks[index] - 1])
                spot([p.x, 2.2, p.z], 1.5, Self.boost, 0.16, solid: 0)
                bar(p, 3.05)
                shade(p.x, p.z, 1.5)
            case let .squadCrate(count):
                add(crate, [p.x, 0, p.z], tint: Self.good, flash: p.flash * 0.5)
                for k in 0..<2 {
                    add(gunner, [p.x - 0.38 + Float(k) * 0.76, 1.38, p.z], size: 0.8, yaw: .pi + (k == 0 ? 0.25 : -0.25), step: time * 4 + Float(k), swing: 0.1, tint: Self.helmets[k * 3], skin: Self.skins[k * 3 + 1])
                }
                bar(p, 3.45)
                letters.layOut("+\(count)", at: [p.x, 0.74, p.z + 0.72], right: right, up: [0, 1, 0], size: 0.56, color: [1, 1, 1, 1], glow: 0.4, into: &signs)
                shade(p.x, p.z, 1.5)
            case .drum:
                add(drum, [p.x, 0, p.z], flash: p.flash * 0.7)
                shade(p.x, p.z, 0.75)
            case .pad:
                add(pad, [p.x, -p.sink, p.z], flash: p.flash * 0.3)
                if p.built > 0.02 {
                    add(crusher, [p.x, 0.16 - p.sink, p.z], tint: RGB(repeating: 1), crumble: max(0, 0.96 - p.built))
                    add(roller, [p.x, 0.88 - p.sink, p.z - 1.3], crumble: max(0, 0.96 - p.built))
                }
                spot([p.x, 1.2 - p.sink, p.z], 2, RGB(0x4FE6FF), 0.14, solid: 0)
                if p.sink < 0.1 { bar(p, 3.0, hue: RGB(0x4FE6FF)) }
            }
        }
        if let c = world.crusher {
            add(crusher, [c.x, 0, c.z])
            add(roller, [c.x, 0.72, c.z - 1.3], pitch: -road / 0.72)
            shade(c.x, c.z, 1.9, 0.55)
            lights[1] = Light(place: [c.x, 1, c.z - 3, 6], color: SIMD4(RGB(0xFFE2B0) * (0.4 + mood.night), 0))
        }
    }

    private func bar(_ p: Prop, _ height: Float, hue: RGB = RGB(0xFFFFFF)) {
        guard p.topHealth > 0, p.z < 2 else { return }
        signs.append(Panel(middle: [p.x, height, p.z, PanelKind.bar.rawValue], across: [0.85, 0, 0, clamp(p.health / p.topHealth, 0, 1)], along: [0, 0.15, -0.02, 0], color: SIMD4(hue, 1), cut: .zero))
    }

    // MARK: Danger

    private func addDangers(_ world: World, _ time: Float) {
        let red = RGB(0xFF3A22)
        let depth = world.boss?.z ?? -16
        for h in world.hazards where h.age > 0 {
            let progress = h.age / max(0.01, h.warning)
            switch h.shape {
            case let .strip(width):
                let near: Float = 4.5, middle = (depth + near) / 2
                flats.append(Panel(middle: [h.x, 0.03, middle, PanelKind.strip.rawValue], across: [width / 2, 0, 0, progress], along: [0, 0, (near - depth) / 2, 0], color: SIMD4(red, 0.95), cut: .zero))
            case let .circle(radius):
                flats.append(Panel(middle: [h.x, 0.035, h.z, PanelKind.circle.rawValue], across: [radius, 0, 0, progress], along: [0, 0, -radius, 0], color: SIMD4(red, 0.95), cut: .zero))
                let y = 15 * (1 - progress * progress)
                switch h.falling {
                case let .car(i): add(car, [h.x, y, h.z], yaw: time * 2 + Float(i), tint: Self.cars[i % 3], pitch: time * 3)
                case .slab: add(slab, [h.x, y + 0.5, h.z], yaw: h.x * 3, pitch: time * 2.4 + h.x)
                case .nothing: break
                }
            }
        }
        for w in world.waves where w.wait <= 0 {
            var x: Float = -4.2
            var k = 0
            while x < 4.3 {
                if abs(x - w.gap) > 1.35 {
                    let n = sin(x * 12.9 + w.seed * 7.1), y = 0.42 + abs(sin(w.z * 1.3 + x * 2 + w.seed)) * 0.5
                    add(chunk, [x, y, w.z + n * 0.35], size: 1.25 + n * 0.3, yaw: n * 3, pitch: w.z * 1.1 + n, roll: n * 2)
                    shade(x, w.z, 0.8, 0.5)
                }
                x += 0.62
                k += 1
            }
            // The gap is painted green ahead of the wall.
            flats.append(Panel(middle: [w.gap, 0.028, w.z + 5, PanelKind.strip.rawValue], across: [1.2, 0, 0, 0], along: [0, 0, 4, 0], color: SIMD4(Self.good, 0.5), cut: .zero))
        }
        if let s = world.scan {
            let hue = s.light == .red ? RGB(0xFF2A1A) : s.light == .yellow ? RGB(0xFFB020) : Self.good
            flats.append(Panel(middle: [0, 0.03, -6, PanelKind.scan.rawValue], across: [World.halfWidth, 0, 0, 0], along: [0, 0, -11, 0], color: SIMD4(hue, s.light == .red ? 1 : 0.55), cut: .zero))
            if let b = world.boss { lights[2] = Light(place: [0, 5, -6, 16], color: SIMD4(hue * (s.light == .red ? 2.2 : 0.9), 0)); _ = b }
        }
    }

    // MARK: Shots

    private func addShots(_ world: World, _ time: Float) {
        for b in world.bullets {
            let gun = Gun.all[b.gun].stats, d = SIMD3<Float>(sin(b.angle), 0, -cos(b.angle)), p = SIMD3<Float>(b.x, b.y, b.z)
            if gun.kind == .flame {
                let t = b.age / max(0.01, b.life), hot = RGB(0xFFE08A), hue = hot + (RGB(0xFF4A10) - hot) * t
                spot(p + [0, t * 0.35, 0], 0.16 + t * 0.85, hue * 1.5, (1 - t) * 0.6, solid: 0.25)
                continue
            }
            if gun.splash > 0 {
                add(shot, p, size: gun.width * 1.5, tint: gun.color)
                spot(p, gun.width * 2.8, gun.color, 0.38, solid: 0)
                streaks.append(Streak(from: SIMD4(p - d * gun.length * 1.8, gun.width * 0.6), to: SIMD4(p, 1), color: SIMD4(gun.color, 0.7)))
                continue
            }
            streaks.append(Streak(from: SIMD4(p - d * min(gun.length * 1.25, b.age * 60 + 0.15), max(0.055, gun.width)), to: SIMD4(p, 0.75), color: SIMD4(gun.color, 0.95)))
        }
        for b in world.bolts {
            let p = SIMD3<Float>(b.x, 1, b.z), d = normalize(SIMD3<Float>(b.vx, 0, b.vz))
            streaks.append(Streak(from: SIMD4(p - d * 0.8, 0.10), to: SIMD4(p, 0.6), color: SIMD4(RGB(0xFF4A22), 1.2)))
            spot(p, 0.42, RGB(0xFF4A22), 0.9, solid: 0)
            flats.append(Panel(middle: [b.x, 0.03, b.z, PanelKind.ring.rawValue], across: [0.4, 0, 0, 0.5], along: [0, 0, -0.4, 0], color: SIMD4(RGB(0xFF4A22), 1), cut: .zero))
        }
        for b in world.beams {
            streaks.append(Streak(from: SIMD4(b.from, b.width * 0.8), to: SIMD4(b.to, 0), color: SIMD4(b.color, 1.3 * (1 - b.age / b.life))))
        }
    }

    private func addEffects(_ world: World) {
        var brightest: [Float] = [0.5, 0.5]
        for p in world.particles {
            let t = p.age / p.life
            if p.isGlow {
                spot(p.position, p.size * (1.6 + t * 1.2), p.color * 1.3, (1 - t) * (p.size > 0.5 ? 0.38 : 0.8), solid: p.size > 0.5 ? 0.1 : 0.15)
                // The biggest flashes light the road and show a ring.
                if p.size > 0.7 {
                    flats.append(Panel(middle: [p.position.x, 0.04, p.position.z, PanelKind.ring.rawValue], across: [p.size * 2.6, 0, 0, t], along: [0, 0, -p.size * 2.6, 0], color: SIMD4(p.color, 1), cut: .zero))
                    let slot = brightest[0] <= brightest[1] ? 0 : 1, power = p.size * (1 - t)
                    if power > brightest[slot] {
                        brightest[slot] = power
                        lights[1 + slot] = Light(place: SIMD4(p.position + [0, 1, 0], 5 + p.size * 3), color: SIMD4(RGB(0xFFB060) * (1.5 * min(1.6, power)), 0))
                    }
                }
                continue
            }
            let isSpark = max(p.color.x, max(p.color.y, p.color.z)) > 0.55
            if isSpark {
                spot(p.position, p.size * (1.5 - t * 0.8), p.color * 2.2, 1 - t * t, solid: 0.35)
            } else {
                spot(p.position, p.size * (1.1 + t * 1.3), p.color * (mood.above * 0.5 + 0.12), (1 - t) * 0.75, solid: 1)
            }
        }
    }

    // MARK: Words

    private func addWords(_ world: World, _ floating: [FloatingWord]) {
        for w in floating {
            let t = w.age / 1.1
            let pop = min(1, w.age * 9) * (1 + 0.25 * max(0, 1 - w.age * 7)), fade = clamp((1 - t) * 3, 0, 1)
            // Words about the squad start above its counter.
            let place = w.place + [0, w.age * 1.5 + (abs(w.place.z) < 1 ? 1.5 : 0), 0]
            // Sizes are in points on a phone; this turns them into metres at that distance.
            let size = w.size * 0.00135 * distance(place, camera.eye) * camera.tangent * pop
            let limit = camera.tangent * camera.aspect * distance(place, camera.eye) * 0.92
            let half = letters.width(w.text) * size / letters.capHeight / 2
            var centre = place
            centre.x = clamp(centre.x, camera.target.x * 0.2 - limit + half, camera.target.x * 0.2 + limit - half)
            let hue = w.isGood ? RGB(repeating: 1) : RGB(0xFF7A5E)
            letters.layOut(w.text, at: centre + (camera.right * 0.07 - camera.up * 0.07) * size, right: camera.right, up: camera.up, size: size, color: [0, 0.03, 0.05, 0.7 * fade], into: &words)
            letters.layOut(w.text, at: centre, right: camera.right, up: camera.up, size: size, color: SIMD4(hue, fade), into: &words)
        }
        guard world.phase == .playing, !world.squad.isEmpty else { return }
        // How many Gunners are standing, on a plate that follows the squad.
        let place = SIMD3<Float>(world.squadX, 2.75, -world.squadRadius * 0.4)
        let size: Float = 0.42, text = String(world.squad.count), half = letters.width(text) * size / letters.capHeight / 2 + 0.26
        words.append(Panel(middle: SIMD4(place, PanelKind.bar.rawValue), across: SIMD4(camera.right * half, 0), along: SIMD4(camera.up * 0.34, 0), color: [0, 0, 0, 1], cut: .zero))
        letters.layOut(text, at: place, right: camera.right, up: camera.up, size: size, color: [1, 1, 1, 1], into: &words)
    }
}
