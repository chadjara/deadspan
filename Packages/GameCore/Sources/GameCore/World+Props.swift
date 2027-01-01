#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

extension World {
    func place(_ step: LevelPlan.Step) {
        let z = Self.spawnDepth + (distance - step.distance)
        switch step.content {
        case let .horde(side, count, brutes, giants):
            sendHorde(side: side, count: count, brutes: brutes, giants: giants, z: z)
        case let .prop(kind, x, value):
            lastID &+= 1
            var prop = Prop(kind: kind, x: x, z: z, id: lastID)
            switch kind {
            case .squadSign, .doubleSign, .damageSign, .rateSign: prop.value = value
            case .gunCrate, .squadCrate, .pad: prop.health = value * Balance.health(level)
            case .drum: prop.health = 1.6 * Balance.health(level)
            }
            prop.topHealth = prop.health
            props.append(prop)
        }
    }

    func hitProp(_ i: Int, damage: Float, weight: Float) {
        props[i].flash = 1
        switch props[i].kind {
        case .doubleSign:
            return
        case .squadSign:
            let speed = 1.6 + min(0.6, Float(level) * 0.04)
            props[i].value += weight * (perks.contains(.hacker) ? 2 : 1) * speed / (1 + max(0, props[i].value) / 10)
        case .damageSign, .rateSign:
            props[i].value += weight * (perks.contains(.hacker) ? 2 : 1) * (props[i].value < 60 ? 3 : 0.5)
        case .gunCrate, .squadCrate, .drum, .pad:
            props[i].health -= damage
            guard props[i].health <= 0, !props[i].isGone else { return }
            props[i].isGone = true
            open(props[i])
        }
    }

    private func open(_ prop: Prop) {
        switch prop.kind {
        case let .gunCrate(index):
            boom(prop.x, 0.8, prop.z, radius: 1.3, colors: Paint.wood)
            play(.pickUp)
            gun = index
            hop = 1
            events.append(.gunChanged)
            say(Gun.all[index].name, x: prop.x, z: prop.z, size: 30)
        case let .squadCrate(count):
            boom(prop.x, 0.8, prop.z, radius: 1.3, colors: Paint.wood)
            play(.pickUp)
            recruit(count)
            hop = 1
            say("+\(count) gunners", x: prop.x, z: prop.z, size: 30)
        case .drum:
            boom(prop.x, 0.8, prop.z, radius: 3.6)
            play(.boom(0.8))
            jolt(0.4)
            blast(prop.x, prop.z, radius: 3.8, damage: Balance.health(level) * 9)
        case .pad:
            boom(prop.x, 1, prop.z, radius: 1.6, colors: Paint.build)
            callCrusher(x: prop.x, z: prop.z)
        default:
            break
        }
    }

    func stepProps(_ dt: Float) {
        let isPlaying = phase == .playing
        var i = props.count - 1
        while i >= 0 {
            defer { i -= 1 }
            guard i < props.count else { continue }
            props[i].z += scroll * dt
            props[i].flash = max(0, props[i].flash - dt * 8)
            let prop = props[i]
            switch prop.kind {
            case .squadSign, .doubleSign, .damageSign, .rateSign:
                if isPlaying, !prop.isUsed, prop.z > -0.4 - squadRadius * 0.4, prop.z < 2, abs(squadX - prop.x) <= 1.98 { pass(i) }
                if i < props.count, props[i].isUsed { props[i].size *= exp(-5.2 * dt) }
            case .gunCrate, .squadCrate:
                if isPlaying, !prop.isGone, prop.z > -squadRadius - 0.7 {
                    var crushed = 0
                    var q = squad.count - 1
                    while q >= 0, crushed < 5 {
                        if q < squad.count, abs(squad[q].x - prop.x) < 1.1 {
                            loseGunner(q)
                            crushed += 1
                        }
                        q -= 1
                    }
                    if crushed > 0 || prop.z > 1.5, i < props.count {
                        props[i].isGone = true
                        boom(prop.x, 0.7, prop.z, radius: 1, colors: Paint.wood)
                    }
                }
            case .pad:
                let done = 1 - prop.health / max(1, prop.topHealth)
                props[i].built = mix(prop.built, done, ease(13, dt))
                if prop.z > -squadRadius - 1.8 { props[i].sink = min(3, prop.sink + dt * 9) }
            case .drum:
                if isPlaying, !prop.isGone, prop.z > -squadRadius * 0.8, abs(prop.x - squadX) < squadRadius * 0.9 + 0.3 {
                    loseGunners(3)
                    if i < props.count { hitProp(i, damage: .greatestFiniteMagnitude, weight: 0) }
                }
            }
            if i < props.count, props[i].z > 14 || props[i].isGone || (props[i].isUsed && props[i].size < 0.1) { props.remove(at: i) }
        }
    }

    /// The squad runs through a sign.
    private func pass(_ i: Int) {
        let sign = props[i]
        for p in props.indices where props[p].isSign && abs(props[p].z - sign.z) < 2 { props[p].isUsed = true }
        let value = Int(sign.value.rounded())
        var isGood = true
        switch sign.kind {
        case .squadSign:
            isGood = value >= 0
            if value > 0 {
                recruit(value)
                hop = 1
            }
            say(value > 0 ? "+\(value)" : value < 0 ? "\u{2212}\(-value)" : "0", x: squadX, y: 2.4, z: 0, good: isGood, size: 38)
            if value < 0 { loseGunners(-value, isCost: true) }
        case .doubleSign:
            recruit(squad.count * (value - 1))
            hop = 1
            say("\u{00D7}\(value)", x: squadX, y: 2.4, z: 0, size: 38)
        case .damageSign:
            damageBonus *= 1 + Float(value) / 100
            say("+\(value)% damage", x: squadX, y: 2.4, z: 0, size: 28)
        case .rateSign:
            rateBonus *= 1 + Float(value) / 100
            say("+\(value)% fire rate", x: squadX, y: 2.4, z: 0, size: 28)
        default:
            break
        }
        play(.sign(good: isGood))
    }

    // MARK: The crusher

    public var crusherHealth: Float { crusher.map { max(0, $0.health) / Float(26 + level * 2) } ?? 0 }

    func callCrusher(x: Float, z: Float) {
        crusher = Crusher(x: x, z: z, health: Float(26 + level * 2))
        play(.pickUp)
        say("Crusher online", x: x, y: 2.8, z: z, size: 26)
    }

    func wreckCrusher() {
        guard let c = crusher else { return }
        crusher = nil
        boom(c.x, 1, c.z, radius: 2.4)
        play(.boom(0.7))
        say("Crusher wrecked", x: c.x, z: c.z, good: false, size: 24)
        blast(c.x, c.z, radius: 3, damage: Balance.health(level) * 10)
    }

    func stepCrusher(_ dt: Float) {
        guard var c = crusher else { return }
        c.x = mix(c.x, squadX, ease(7, dt))
        c.z = mix(c.z, -squadRadius - 2.3, ease(3, dt))
        c.cooldown -= dt
        crusher = c
        guard phase == .playing, c.cooldown <= 0 else { return }
        var best = -1, nearest: Float = -50
        for i in droids.indices where droids[i].wreck == 0 {
            if droids[i].z > nearest, droids[i].z < c.z - 3, abs(droids[i].x - c.x) < 3 {
                nearest = droids[i].z
                best = i
            }
        }
        var aim: SIMD2<Float>?
        if best >= 0 { aim = [droids[best].x, droids[best].z] } else if let b = boss, b.wreck == 0 { aim = [b.x, b.z + b.radius * 0.6] }
        guard let aim else { return }
        crusher!.cooldown = 0.75
        beam(from: [c.x, 1.5, c.z - 1.4], to: [aim.x, 0.8, aim.y], color: Paint.shell, width: 0.09, life: 0.09)
        boom(aim.x, 0.7, aim.y, radius: 1.7)
        play(.boom(0.35))
        let gun = Gun.all[self.gun].stats
        blast(aim.x, aim.y, radius: 2.2, damage: Balance.health(level) * 3 + gun.damage * gun.rate * damage * 2)
    }
}
