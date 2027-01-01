#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

extension World {
    /// Damage multiplier from upgrades, perks and signs.
    var damage: Float { save.powerBonus * Save.markBonus(save.marks[gun]) * damageBonus }

    func fire(_ dt: Float) {
        let count = squad.count
        guard count > 0 else { return }
        let gun = Gun.all[self.gun].stats
        let rate = gun.rate * save.rateBonus * rateBonus
        // A big squad fires fewer, heavier shots, so the screen stays readable and the cost stays flat.
        let streams = min(Float(count), 22, max(2, 170 / (rate * Float(gun.pellets))))
        let shotDamage = gun.damage * damage * Float(count) / streams
        let weight = 1 / (streams * rate * Float(gun.pellets))
        let extraPierce = perks.contains(.piercing) && gun.splash == 0 && gun.kind == .bullet ? 2 : 0
        fireDebt = min(fireDebt + dt * streams * rate, 14)

        while fireDebt >= 1 {
            fireDebt -= 1
            shooter = (shooter + 1) % count
            let x = squad[shooter].x + 0.12, z = squad[shooter].z - 0.9
            squad[shooter].kick = 1
            play(.shot(self.gun))
            if gun.kind == .rail {
                shootRail(gun, x: x, z: z, damage: shotDamage, weight: weight)
                if phase != .playing { return }
                continue
            }
            for p in 0..<gun.pellets where bullets.count < Self.maxBullets {
                let lean = gun.pellets > 1 ? ((Float(p) + 0.5) / Float(gun.pellets) - 0.5) * 2 : dice.range(-1, 1)
                let angle = gun.spread * lean
                bullets.append(Bullet(x: x, y: gun.splash > 0 ? 1.05 : 0.98, z: z, angle: angle, gun: self.gun, life: gun.range / gun.speed,
                                      vx: sin(angle) * gun.speed, vz: -cos(angle) * gun.speed, damage: shotDamage, weight: weight,
                                      pierce: gun.pierce + extraPierce))
            }
            if gun.kind != .flame, dice.chance(0.6) { glow(x, 1, z, size: 0.13 + gun.width * 0.5, life: 0.05, color: gun.color) }
        }
    }

    private func shootRail(_ gun: GunStats, x: Float, z: Float, damage: Float, weight: Float) {
        var end = z - gun.range
        var target: Int?
        for i in props.indices where !props[i].isGone && !props[i].isUsed {
            if props[i].z < z, props[i].z > end, abs(props[i].x - x) < props[i].halfWidth {
                end = props[i].z
                target = i
            }
        }
        for i in droids.indices where droids[i].wreck == 0 {
            if droids[i].z < z, droids[i].z > end, abs(droids[i].x - x) < droids[i].radius + 0.15 { hurt(i, damage) }
        }
        if let target {
            hitProp(target, damage: damage, weight: weight)
        } else if let b = boss, b.wreck == 0, abs(b.x - x) < b.radius {
            end = max(end, b.z)
            hurtBoss(damage)
        }
        beam(from: [x, 1, z], to: [x, 1, end], color: gun.color, width: 0.07, life: 0.14)
    }

    func stepBullets(_ dt: Float) {
        var i = bullets.count - 1
        while i >= 0 {
            defer { i -= 1 }
            guard i < bullets.count else { continue }
            let gun = Gun.all[bullets[i].gun].stats
            let from = bullets[i].z
            bullets[i].x += bullets[i].vx * dt
            bullets[i].z += bullets[i].vz * dt
            bullets[i].age += dt
            if gun.trail, dice.chance(dt * 30) { glow(bullets[i].x, 1, bullets[i].z + 0.4, size: 0.12, life: 0.3, color: Paint.smoke, rise: 0.6) }

            var isDone = bullets[i].age > bullets[i].life || abs(bullets[i].x) > 5.4
            if !isDone { isDone = hitsProp(i, gun, from: from) }
            if !isDone { isDone = hitsBoss(i, gun) }
            if !isDone { isDone = hitsDroid(i, gun, from: from) }
            if isDone, i < bullets.count {
                bullets.swapAt(i, bullets.count - 1)
                bullets.removeLast()
            }
        }
    }

    private func hitsProp(_ i: Int, _ gun: GunStats, from: Float) -> Bool {
        let b = bullets[i]
        for p in props.indices where !props[p].isGone && !props[p].isUsed {
            let prop = props[p]
            guard abs(b.x - prop.x) < prop.halfWidth, b.z <= prop.z + 0.5, from >= prop.z - 0.5, b.passedProp != prop.id, prop.kind != .doubleSign else { continue }
            if gun.splash > 0, !prop.isSign { explode(b, gun) } else { hitProp(p, damage: b.damage, weight: b.weight) }
            guard gun.kind == .flame else { return true }
            bullets[i].passedProp = prop.id
            return false
        }
        return false
    }

    private func hitsBoss(_ i: Int, _ gun: GunStats) -> Bool {
        let b = bullets[i]
        guard let boss, boss.wreck == 0, abs(b.x - boss.x) < boss.radius, b.z < boss.z + boss.radius * 0.5 else { return false }
        if gun.splash > 0 {
            explode(b, gun)
        } else {
            glow(b.x, 1 + dice.unit() * boss.info.height * 0.4, boss.z + boss.radius * 0.6, size: 0.1, life: 0.16, color: gun.color, rise: 2)
            hurtBoss(b.damage * (gun.kind == .arc ? 1.8 : gun.kind == .flame ? 1 : gun.pierce > 0 ? 1.3 : 1))
        }
        return true
    }

    private func hitsDroid(_ i: Int, _ gun: GunStats, from: Float) -> Bool {
        let x = bullets[i].x, to = bullets[i].z
        let steps = max(1, Int((from - to).rounded(.up)))
        let reach: Float = gun.kind == .flame ? 0.45 : gun.width * 0.6
        for s in 1...steps {
            let z = from + (to - from) * Float(s) / Float(steps)
            let column = Int((x + 6).rounded(.down)), row = Int((z + 102).rounded(.down))
            for dc in -1...1 {
                for dr in -1...1 {
                    let c = column + dc, r = row + dr
                    guard c >= 0, c < Grid.columns, r >= 0, r < Grid.rows else { continue }
                    var entry = grid.heads[r * Grid.columns + c]
                    while entry >= 0 {
                        let d = Int(grid.items[Int(entry)])
                        entry = grid.nexts[Int(entry)]
                        guard d < droids.count, droids[d].wreck == 0 else { continue }
                        let dx = droids[d].x - x, dz = droids[d].z - z, near = droids[d].radius + reach
                        guard dx * dx + dz * dz <= near * near, !hasHit(i, droids[d].id) else { continue }
                        if gun.splash > 0 {
                            bullets[i].z = z
                            explode(bullets[i], gun)
                            return true
                        }
                        hurt(d, bullets[i].damage)
                        if gun.kind == .arc { arc(from: d, x: x, z: z, damage: bullets[i].damage, chain: gun.chain) }
                        if bullets[i].pierce > 0 {
                            bullets[i].pierce -= 1
                            bullets[i].hits[bullets[i].hitCount & 15] = droids[d].id
                            bullets[i].hitCount += 1
                        } else {
                            if dice.chance(0.35) { glow(x, 1, z, size: 0.07, life: 0.12, color: gun.color, rise: 2) }
                            return true
                        }
                    }
                }
            }
        }
        return false
    }

    private func hasHit(_ i: Int, _ id: Int32) -> Bool {
        for k in 0..<min(16, bullets[i].hitCount) where bullets[i].hits[k] == id { return true }
        return false
    }

    private func explode(_ b: Bullet, _ gun: GunStats) {
        let radius = gun.splash * (perks.contains(.biggerBlasts) ? 1.35 : 1)
        let colors = gun.slows ? Paint.ice : gun.pulls ? Paint.void : gun.trail ? Paint.fire : Paint.grenade
        boom(b.x, 0.7, b.z, radius: radius * 0.75, colors: colors)
        if dice.chance(0.3) { play(.boom(gun.trail || gun.pulls ? 0.5 : 0.3)) }
        blast(b.x, b.z, radius: radius, damage: b.damage, slows: gun.slows, pulls: gun.pulls)
    }

    /// Lightning that jumps to the nearest droids, weaker each time.
    private func arc(from first: Int, x: Float, z: Float, damage: Float, chain: Int) {
        var point = SIMD3<Float>(x, 1, z), power = damage
        var seen = SIMD8<Int32>(repeating: 0)
        seen[0] = droids[first].id
        for jump in 1...max(1, chain) {
            var best = -1, bestFar: Float = 12
            for i in droids.indices where droids[i].wreck == 0 {
                let dx = droids[i].x - point.x, dz = droids[i].z - point.z, far = dx * dx + dz * dz
                if far < bestFar, !any(seen .== SIMD8(repeating: droids[i].id)) {
                    bestFar = far
                    best = i
                }
            }
            guard best >= 0 else { return }
            let next = SIMD3<Float>(droids[best].x, droids[best].size * 0.9, droids[best].z)
            beam(from: point, to: next, color: Paint.arc, width: 0.06, life: 0.12)
            power *= 0.75
            seen[jump & 7] = droids[best].id
            hurt(best, power)
            point = next
        }
    }
}
