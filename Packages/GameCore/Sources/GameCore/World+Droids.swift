#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// Finds the droids near a point without looking at all of them.
struct Grid {
    static let columns = 12, rows = 112
    var heads = ContiguousArray<Int32>(repeating: -1, count: columns * rows)
    var nexts = ContiguousArray<Int32>()
    var items = ContiguousArray<Int32>()
    private var used = ContiguousArray<Int32>()

    init() {
        nexts.reserveCapacity(4096)
        items.reserveCapacity(4096)
        used.reserveCapacity(Self.columns * Self.rows)
    }

    mutating func clear() {
        for cell in used { heads[Int(cell)] = -1 }
        used.removeAll(keepingCapacity: true)
        nexts.removeAll(keepingCapacity: true)
        items.removeAll(keepingCapacity: true)
    }

    mutating func add(_ item: Int, x: Float, z: Float) {
        let i = Int((x + 6).rounded(.down)), j = Int((z + 102).rounded(.down))
        guard i >= 0, i < Self.columns, j >= 0, j < Self.rows else { return }
        let cell = j * Self.columns + i
        if heads[cell] < 0 { used.append(Int32(cell)) }
        nexts.append(heads[cell])
        items.append(Int32(item))
        heads[cell] = Int32(items.count - 1)
    }
}

extension World {
    // MARK: Arriving

    /// The mix of droids gets nastier with the level.
    func randomKind() -> DroidKind {
        let l = Float(level), roll = dice.unit(), second = dice.unit()
        if level >= 10, roll < 0.05 + min(0.05, l * 0.002) { return .volatile }
        if level >= 11, second < min(0.1, 0.035 + (l - 11) * 0.004) { return .gunner }
        if level >= 21, second > 0.91 { return .flyer }
        if level >= 7, roll < 0.13 + min(0.12, l * 0.004) { return .shield }
        if level >= 2, roll > 1 - min(0.34, 0.08 + l * 0.016) { return .runner }
        return .walker
    }

    @discardableResult func addDroid(_ kind: DroidKind, x: Float, z: Float, rush: Float = 1) -> Int? {
        guard droids.count < Self.maxDroids else { return nil }
        let stats = DroidKind.stats[kind.rawValue]
        let growth = 1 + min(0.28, Float(level - 1) * 0.0095) * (kind == .giant ? 1.9 : 1)
        let health = stats.health * Balance.health(level) * Balance.toughness(level)
        lastID &+= 1
        var droid = Droid(kind: kind, x: x, z: z, size: stats.size * growth * dice.range(0.94, 1.06), radius: stats.radius * growth,
                          phase: dice.range(0, 6), tint: dice.below(12), id: lastID, health: health, topHealth: health,
                          speed: stats.speed * rush * dice.range(0.88, 1.12), bite: stats.bite, pay: stats.pay)
        if kind == .gunner { droid.cooldown = dice.range(0.6, 2.6) }
        droids.append(droid)
        return droids.count - 1
    }

    func sendHorde(side: Float, count: Int, brutes: Int = 0, giants: Int = 0, z: Float, rush: Float = 1) {
        let width: Float = side == 0 ? 7.4 : 3.5, middle = side * 2
        let perRow = max(3, Int(width / 0.72)), count = min(count, 190)
        for i in 0..<max(0, giants) {
            addDroid(.giant, x: clamp(middle + dice.range(-1, 1) * (side == 0 ? 2.6 : 0.6), leftEdge + 0.9, rightEdge - 0.9), z: z - 3 - Float(i) * 4, rush: rush)
        }
        for i in 0..<max(0, brutes) {
            let x = middle + ((Float(i) + 0.5) / Float(brutes) - 0.5) * width * 0.8
            addDroid(.brute, x: clamp(x, leftEdge + 0.5, rightEdge - 0.5), z: z - 1 - Float(i % 2) * 2.4, rush: rush)
        }
        for k in 0..<count {
            let row = Float(k / perRow), column = Float(k % perRow)
            let x = middle + ((column + 0.5) / Float(perRow) - 0.5) * width + dice.range(-0.22, 0.22)
            addDroid(randomKind(), x: clamp(x, leftEdge, rightEdge), z: z - row * 0.85 + dice.range(-0.3, 0.3), rush: rush)
        }
    }

    // MARK: Moving and fighting

    func stepDroids(_ dt: Float) {
        let isPlaying = phase == .playing, slow: Float = perks.contains(.lagSpike) ? 0.75 : 1
        var i = droids.count - 1
        while i >= 0 {
            defer { i -= 1 }
            guard i < droids.count else { continue }
            droids[i].flash = max(0, droids[i].flash - dt * 7)

            if droids[i].wreck > 0 {
                droids[i].wreck += dt
                droids[i].x += droids[i].wreckX * dt
                droids[i].z += (droids[i].wreckZ + scroll) * dt
                if droids[i].wreck > 0.75 { removeDroid(i) }
                continue
            }

            var speed = droids[i].speed * slow
            if droids[i].slowed > 0 {
                droids[i].slowed -= dt
                speed *= 0.4
            }
            droids[i].phase += dt * speed * (droids[i].size > 1.6 ? 1.7 : 2.9) / droids[i].size

            guard isPlaying else {
                if phase == .home {
                    droids[i].z += speed * dt * 0.25
                    if droids[i].z > -15 { droids[i].z = -70 }
                } else if phase == .lost {
                    droids[i].z += speed * dt
                }
                continue
            }

            if droids[i].stampedes {
                droids[i].z += 12.5 * dt
                droids[i].phase += dt * 16
                if droids[i].z > 8 {
                    removeDroid(i)
                    continue
                }
            } else {
                walk(i, speed, dt)
            }
            if droids[i].kind == .gunner { aim(i, dt) }
            meetSquad(i, dt)
            if phase != .playing { return }
        }
    }

    private func removeDroid(_ i: Int) {
        droids.swapAt(i, droids.count - 1)
        droids.removeLast()
    }

    private func walk(_ i: Int, _ speed: Float, _ dt: Float) {
        if droids[i].dodge > 0 {
            droids[i].dodge -= dt
            droids[i].x = clamp(droids[i].x + droids[i].dodgeSpeed * dt, leftEdge + 0.2, rightEdge - 0.2)
        }
        let dx = squadX - droids[i].x, dz = 0.2 - droids[i].z
        if droids[i].z > -5.5 {
            let far = max(0.001, (dx * dx + dz * dz).squareRoot())
            droids[i].z += dz / far * (speed + 1.5) * dt + (droids[i].z < -1 ? scroll * 0.35 * dt : 0)
            droids[i].x += dx / far * (speed + 1.5) * dt
            droids[i].heading = atan2(dx, dz)
        } else {
            let isNear = droids[i].z > -15
            droids[i].z += (speed + scroll) * dt
            if isNear {
                droids[i].x += clamp(dx, -1, 1) * speed * 0.55 * dt
                droids[i].heading = dx * 0.05
            }
        }
        if brokenRoad != nil { droids[i].x = clamp(droids[i].x, leftEdge + 0.1, rightEdge - 0.1) }
    }

    /// Soldiers and later: gun droids stop you from standing still.
    private func aim(_ i: Int, _ dt: Float) {
        let z = droids[i].z
        guard z > -46, z < -8, droids[i].slowed <= 0 else { return }
        droids[i].cooldown -= dt
        if droids[i].cooldown < 0.35 { droids[i].flash = max(droids[i].flash, 0.45) }
        guard droids[i].cooldown <= 0, bolts.count < Self.maxBolts else { return }
        droids[i].cooldown = dice.range(2.5, 4)
        let dx = squadX + dice.range(-0.9, 0.9) - droids[i].x, dz = -z
        let far = max(0.001, (dx * dx + dz * dz).squareRoot())
        bolts.append(Bolt(x: droids[i].x + 0.35, z: z + 0.9, vx: dx / far * 15, vz: dz / far * 15))
        play(.bolt)
    }

    private func meetSquad(_ i: Int, _ dt: Float) {
        let d = droids[i]
        if let c = crusher, abs(d.x - c.x) < 1.15 + d.radius * 0.5, abs(d.z - c.z) < 1.5 + d.radius * 0.5 {
            droids[i].cooldown -= dt
            if d.bite == 0 {
                crusher!.health -= 1
                destroy(i, paid: true)
            } else if droids[i].cooldown <= 0 {
                droids[i].cooldown = 0.4
                crusher!.health -= Float(d.bite) * 1.5
                droids[i].z -= 0.4
                hurt(i, Balance.health(level) * 7)
            }
            if let c = crusher, c.health <= 0 { wreckCrusher() }
            return
        }
        guard d.z > -3.6 else { return }
        let reach = (d.radius + 0.28) * (d.radius + 0.28)
        var hit = -1
        var q = squad.count - 1
        while q >= 0 {
            let dx = squad[q].x - d.x, dz = squad[q].z - d.z
            if dx * dx + dz * dz < reach {
                hit = q
                break
            }
            q -= 1
        }
        guard hit >= 0 else { return }
        if d.bite > 0 {
            droids[i].cooldown -= dt * 2
            guard droids[i].cooldown <= 0 else { return }
            droids[i].cooldown = 0.9
            jolt(0.2)
            for _ in 0..<d.bite where !squad.isEmpty { loseGunner(min(hit, squad.count - 1)) }
        } else {
            destroy(i, paid: true)
            loseGunner(hit)
            if d.kind == .volatile { loseGunners(2) }
        }
    }

    func buildGrid() {
        grid.clear()
        for i in droids.indices where droids[i].wreck == 0 {
            let x = droids[i].x, z = droids[i].z
            let reach = droids[i].radius > 0.8 ? Int((droids[i].radius - 0.5).rounded(.up)) : 0
            if reach == 0 {
                grid.add(i, x: x, z: z)
            } else {
                for a in -reach...reach { for b in -reach...reach { grid.add(i, x: x + Float(a), z: z + Float(b)) } }
            }
        }
    }

    // MARK: Damage

    func hurt(_ i: Int, _ damage: Float, slows: Bool = false) {
        guard droids[i].wreck == 0 else { return }
        droids[i].health -= damage
        droids[i].flash = 1
        if slows { droids[i].slowed = 1.6 }
        if droids[i].health <= 0 {
            destroy(i, paid: true)
        } else if droids[i].bite == 0, !outwits(i) {
            droids[i].z -= 0.05
        }
    }

    /// What makes later generations smarter: androids side-step and the ascended blink toward you.
    private func outwits(_ i: Int) -> Bool {
        let d = droids[i]
        guard !d.stampedes else { return false }
        if generation >= 3, d.kind != .flyer, d.dodge <= 0, dice.chance(0.22) {
            droids[i].dodge = 0.26
            droids[i].dodgeSpeed = dice.sign() * 6.4
            return true
        }
        if generation >= 5, !d.hasBlinked, d.health < d.topHealth * 0.65, d.z < -15, dice.chance(0.35) {
            let colors = Generation.all[generation].scraps
            droids[i].hasBlinked = true
            puff(d.x, 1, d.z, count: 5, colors: colors, speed: 3, size: 0.1, life: 0.35)
            droids[i].z += 6
            droids[i].x = clamp(d.x + dice.range(-1.7, 1.7), leftEdge + 0.3, rightEdge - 0.3)
            puff(droids[i].x, 1, droids[i].z, count: 6, colors: colors, speed: 3, size: 0.12, life: 0.35)
            return true
        }
        return false
    }

    func destroy(_ i: Int, paid: Bool) {
        guard droids[i].wreck == 0 else { return }
        droids[i].wreck = 0.001
        droids[i].wreckX = dice.range(-1.6, 1.6)
        droids[i].wreckZ = -dice.range(2, 5)
        let d = droids[i], isBig = d.size > 1.6
        if paid {
            run.droids += 1
            pay(d.pay * Balance.pay(level))
        }
        puff(d.x, d.size * 0.95, d.z, count: isBig ? 14 : 5, colors: Generation.all[generation].scraps, speed: isBig ? 5 : 3.4, size: isBig ? 0.2 : 0.08, life: 0.6)
        if isBig {
            play(.boom(0.4))
            jolt(0.25)
        }
        guard paid else { return }
        if d.kind == .volatile {
            boom(d.x, 0.9, d.z, radius: 2.2)
            blast(d.x, d.z, radius: 2.2, damage: Balance.health(level) * 3.2)
        } else if perks.contains(.chainReaction), chainDepth < 5, dice.chance(0.2) {
            chainDepth += 1
            boom(d.x, 0.9, d.z, radius: 1.5)
            blast(d.x, d.z, radius: 1.9, damage: Balance.health(level) * 1.6)
            chainDepth -= 1
        }
    }

    /// Damages everything in a circle.
    func blast(_ x: Float, _ z: Float, radius: Float, damage: Float, slows: Bool = false, pulls: Bool = false) {
        for i in droids.indices where droids[i].wreck == 0 {
            let dx = droids[i].x - x, dz = droids[i].z - z, reach = radius + droids[i].radius
            guard dx * dx + dz * dz < reach * reach else { continue }
            hurt(i, damage, slows: slows)
            if pulls, droids[i].bite == 0 {
                droids[i].x += clamp(-dx, -0.8, 0.8)
                droids[i].z += clamp(-dz, -0.8, 0.8)
            }
        }
        if let b = boss, b.wreck == 0, abs(b.x - x) < b.radius + radius, abs(b.z - z) < b.radius + radius + 0.4 { hurtBoss(damage) }
        for i in props.indices where props[i].health > 0 && !props[i].isGone {
            if abs(props[i].x - x) < props[i].halfWidth + radius * 0.6, abs(props[i].z - z) < radius { hitProp(i, damage: damage, weight: 0) }
        }
    }

    // MARK: Shots from droids

    func stepBolts(_ dt: Float) {
        var i = bolts.count - 1
        while i >= 0 {
            defer { i -= 1 }
            guard i < bolts.count else { continue }
            bolts[i].x += bolts[i].vx * dt
            bolts[i].z += bolts[i].vz * dt
            bolts[i].age += dt
            let b = bolts[i]
            var isDone = b.z > 6 || b.age > 5
            if !isDone, let c = crusher, abs(b.x - c.x) < 1.1, abs(b.z - c.z) < 1.3 {
                isDone = true
                crusher!.health -= 0.5
                if crusher!.health <= 0 { wreckCrusher() }
            }
            if !isDone, b.z > -3.4, let q = squad.lastIndex(where: { ($0.x - b.x) * ($0.x - b.x) + ($0.z - b.z) * ($0.z - b.z) < 0.17 }) {
                isDone = true
                loseGunner(q)
                if phase != .playing { return }
            }
            if isDone, i < bolts.count {
                puff(b.x, 1, b.z, count: 3, colors: Paint.bolt, speed: 2, size: 0.08, life: 0.25)
                bolts.swapAt(i, bolts.count - 1)
                bolts.removeLast()
            }
        }
    }
}
