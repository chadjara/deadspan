#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

extension World {
    /// How far the squad spreads from its middle.
    public var squadRadius: Float { min(2.45, 0.5 * Float(squad.count).squareRoot()) }

    /// A sunflower pattern: evenly packed at any size.
    static func place(_ i: Int, of count: Int) -> SIMD2<Float> {
        let gap = min(0.52, 2.45 / Float(count).squareRoot()), turn = Float(i) * 2.39996
        let out = gap * (Float(i) + 0.15).squareRoot()
        return SIMD2(cos(turn) * out, sin(turn) * out * 1.12)
    }

    static func homePlace(_ i: Int) -> SIMD2<Float> {
        let places: [SIMD2<Float>] = [
            [0, 0.3], [-1, -0.3], [1, -0.3], [-2, -1.1], [2, -1.1], [-0.5, -1.3],
            [0.55, -1.3], [-1.5, -2], [1.5, -2], [-2.7, -2.2], [2.7, -2.2], [0, -2.4]
        ]
        return places[i % 12]
    }

    func steer(_ dt: Float) {
        var low = leftEdge + squadRadius * 0.72, high = rightEdge - squadRadius * 0.72
        if high - low < 0.8 {
            let middle = (low + high) / 2
            low = middle - 0.4
            high = middle + 0.4
        }
        targetX = clamp(targetX, low, high)
        // Quick enough to feel tied to the finger, with just enough ease to hide touch jitter.
        squadX = mix(squadX, targetX, ease(30, dt))
    }

    func stepSquad(_ dt: Float) {
        let count = squad.count, isHome = phase == .home
        for i in 0..<count {
            let place = isHome ? Self.homePlace(i) : Self.place(i, of: count)
            // The front follows at once and the back a moment later, so the squad moves like people.
            let follow = ease(22 - min(11, Float(i) * 0.12), dt)
            squad[i].x = mix(squad[i].x, squadX + place.x, follow)
            if brokenRoad != nil { squad[i].x = clamp(squad[i].x, leftEdge + 0.15, rightEdge - 0.15) }
            squad[i].z = mix(squad[i].z, place.y, follow)
            squad[i].size = min(1, squad[i].size + dt * 4)
            if scroll > 1 { squad[i].phase += dt * 12 }
            squad[i].kick = max(0, squad[i].kick - dt * 9)
        }
        for i in fallen.indices { fallen[i].age += dt }
        if let first = fallen.first, first.age > 1 { fallen.removeFirst() }
    }

    func stepMedic(_ dt: Float) {
        guard perks.contains(.medic), squad.count < min(Self.maxSquad, run.bestSquad) else { return }
        medicTimer += dt
        if medicTimer > 3 {
            medicTimer = 0
            recruit(1)
            puff(squadX, 1, 1, count: 3, colors: Paint.medic, speed: 2, size: 0.08, life: 0.4)
        }
    }

    func recruit(_ count: Int) {
        let room = Self.maxSquad - squad.count
        for _ in 0..<min(count, room) {
            let place = Self.place(squad.count, of: squad.count + 1)
            squad.append(Gunner(x: squadX + place.x + dice.range(-0.2, 0.2), z: place.y + dice.range(0.3, 1), size: 0,
                                phase: dice.range(0, 6), helmet: dice.below(5), skin: dice.below(6)))
        }
        // A full squad turns the extra hands into scrap.
        if count > room { pay(Double(count - room) * Balance.pay(level) * 2) }
    }

    /// One gunner is hit. Signs cost gunners even through plates.
    func loseGunner(_ i: Int, isCost: Bool = false) {
        guard squad.indices.contains(i), untouchable <= 0 else { return }
        let g = squad[i]
        if plates > 0, !isCost {
            plates -= 1
            puff(g.x, 1, g.z, count: 4, colors: Paint.plates, speed: 3, size: 0.09, life: 0.4)
            if plates == 0 { say("Plates gone", x: g.x, y: 2.4, z: g.z, size: 22) }
            return
        }
        puff(g.x, 0.9, g.z, count: 5, colors: Paint.gunner, speed: 3, size: 0.09, life: 0.6)
        if fallen.count < 120 { fallen.append(FallenGunner(x: g.x, z: g.z, drift: dice.range(-2, 2), helmet: g.helmet, skin: g.skin)) }
        squad.remove(at: i)
        run.lost += 1
        if dice.chance(0.4) { play(.hurt) }
        guard squad.isEmpty, phase == .playing else { return }
        if hasSecondShift {
            hasSecondShift = false
            untouchable = 1.5
            recruit(8)
            boom(squadX, 1, -1, radius: 4)
            play(.boom(1))
            play(.pickUp)
            jolt(0.5)
            say("Second shift!", x: squadX, y: 2.8, z: 0, size: 34)
            events.append(.perksChanged)
            for d in droids.indices where droids[d].wreck == 0 && droids[d].z > -9 { hurt(d, Balance.health(level) * 12) }
        } else {
            finish(won: false)
        }
    }

    func loseGunners(_ count: Int, isCost: Bool = false) {
        for _ in 0..<max(0, count) where !squad.isEmpty {
            loseGunner(squad.count - 1 - dice.below(min(4, squad.count)), isCost: isCost)
        }
    }
}
