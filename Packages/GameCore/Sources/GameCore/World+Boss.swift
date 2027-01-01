#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

extension World {
    static let lanes: [Float] = [-2.7, 0, 2.7]
    static let tips = [
        "Find the open lane", "It is going to charge", "Flying cars", "Switch sides", "Stampede",
        "Motion scan: do not move", "Get to the gap", "Falling slabs", "The road is breaking"
    ]

    // MARK: The end of a level

    func beginFinale() {
        var last = Finale()
        if let info = BossInfo.at(level: level) {
            boss = Boss(info: info, level: level)
            events.append(.banner(top: "Height", big: "\(info.feet) ft", bottom: "\(info.name) ahead"))
            play(.roar(info.tier))
        } else {
            last.waves = level < 4 ? 2 : 3
            last.size = Int((Float(plan.droids) * 0.3 / Float(last.waves)).rounded())
            events.append(.banner(top: "Hold here", big: "", bottom: "Last wave"))
        }
        finale = last
    }

    func stepLastWaves(_ dt: Float) {
        guard var last = finale else { return }
        last.age += dt
        if last.sent < last.waves, last.age > Float(last.sent) * 3.4 + 0.6 {
            last.sent += 1
            let brutes = level >= 4 ? min(6, Int((Float(level - 2) / 3).rounded(.up))) : 0
            let giants = level >= 11 && last.sent == last.waves ? min(4, 1 + (level - 11) / 6) : 0
            sendHorde(side: 0, count: last.size, brutes: brutes, giants: giants, z: -64, rush: 2.5)
        }
        finale = last
        if last.sent >= last.waves, !droids.contains(where: { $0.wreck == 0 }) { finish(won: true) }
    }

    // MARK: The boss

    func hurtBoss(_ damage: Float) {
        guard var b = boss, b.wreck == 0 else { return }
        b.health -= perks.contains(.giantSlayer) ? damage * 1.6 : damage
        b.flash = min(1, b.flash + 0.25)
        if b.health <= 0 { b.wreck = 0.001 }
        boss = b
        guard b.wreck > 0 else { return }
        play(.roar(b.info.tier))
        run.droids += 1
        pay(Double(60 + 20 * level))
        clearDangers()
        for i in droids.indices where droids[i].wreck == 0 { destroy(i, paid: true) }
    }

    func stepBoss(_ dt: Float) {
        guard var b = boss else { return }
        b.flash = max(0, b.flash - dt * 3)
        let height = b.info.height

        if b.wreck > 0 {
            b.wreck += dt
            boss = b
            if dice.chance(dt * 14) {
                boom(b.x + dice.range(-1, 1) * b.radius, dice.range(0.5, height * 0.9), b.z + dice.range(-0.5, 1), radius: 1.2 + height * 0.1)
                play(.boom(0.5))
                jolt(0.4)
            }
            if b.wreck > 1.9, phase == .playing {
                boom(b.x, 1.5, b.z, radius: 4 + height * 0.25)
                play(.boom(1))
                jolt(0.8)
                finish(won: true)
            }
            return
        }
        guard phase == .playing else {
            boss = b
            return
        }

        // Walking in.
        if !b.hasArrived {
            b.z += dt * (8 + height * 0.6)
            b.phase += dt * 4.4
            b.stepTimer += dt
            if b.stepTimer > 0.72 {
                b.stepTimer = 0
                play(.stomp)
                jolt(0.12 + height * 0.014)
            }
            if b.z >= b.stand {
                b.hasArrived = true
                play(.roar(b.info.tier))
            }
            boss = b
            return
        }

        b.phase += dt * (b.charge == nil ? 1.6 : 9)
        let isLocked = hazards.first { $0.action == .charge }
        let goal = isLocked?.x ?? b.charge?.x ?? clamp(squadX * 0.5, leftEdge + 1.2, rightEdge - 1.2)
        b.x = mix(b.x, goal, ease(isLocked == nil ? 0.5 : 4, dt))

        if var charge = b.charge {
            charge.age += dt
            let near = -b.radius - 0.4
            b.z = charge.age < 0.3 ? mix(charge.fromZ, near, charge.age / 0.3) : mix(near, charge.fromZ, clamp((charge.age - 0.45) / 0.9, 0, 1))
            let lands = charge.age > 0.24 && !charge.hasHit
            if lands { charge.hasHit = true }
            b.charge = charge.age > 1.35 ? nil : charge
            if charge.age > 1.35 { b.z = charge.fromZ }
            boss = b
            if lands {
                jolt(0.6)
                play(.boom(0.8))
                takeGunners(share: 0.55) { abs($0 - charge.x) < charge.width / 2 }
            }
        } else {
            b.z += dt * 0.34
            let wall = -b.radius - squadRadius - 0.6
            if b.z > wall {
                b.z = wall
                b.grab -= dt
                let grabs = b.grab <= 0
                if grabs { b.grab = 0.25 }
                boss = b
                if grabs {
                    jolt(0.3)
                    loseGunners(2 + Int((Float(squad.count) * 0.08).rounded(.up)))
                }
            } else {
                boss = b
            }
        }
        guard phase == .playing, var c = boss, c.wreck == 0 else { return }

        c.callCooldown -= dt
        let calls = c.callCooldown <= 0 && scan == nil
        if calls { c.callCooldown = 7 }
        c.swing = max(0, c.swing - dt)
        let isWarning = hazards.contains { $0.age > -0.3 && $0.action != .charge }
        let arms: Float = c.swing > 0 ? -0.75 : isWarning ? 1.55 : scan != nil ? 0.9 : 0.12
        c.armRaise = mix(c.armRaise, arms, ease(c.swing > 0 ? 26 : 6, dt))
        let isBusy = !hazards.isEmpty || !waves.isEmpty || scan != nil || c.charge != nil
        boss = c
        if calls { sendHorde(side: 0, count: min(46, 7 + Int((Float(level) * 1.1).rounded())), z: min(-26, c.z - 6), rush: 2.3) }

        stepHazards(dt)
        guard !isBusy, phase == .playing, boss != nil, boss!.wreck == 0 else { return }
        boss!.cooldown -= dt
        if boss!.cooldown <= 0 {
            boss!.cooldown = max(1.1, 2.7 - Float(level) * 0.03)
            attack()
        }
    }

    // MARK: Attacks

    private var hurry: Float { max(0.8, 1 - Float(level) * 0.006) }

    private func strip(x: Float, width: Float, warning: Float, delay: Float = 0, share: Float = 0.55, mercy: Float = 0, action: Hazard.Action = .none, isQuiet: Bool = false) {
        hazards.append(Hazard(shape: .strip(width: width), x: x, age: -delay, warning: warning * hurry, share: share, mercy: mercy, action: action, isQuiet: isQuiet))
    }

    private func circle(x: Float, z: Float, radius: Float, warning: Float, delay: Float, share: Float, falling: Hazard.Falling) {
        hazards.append(Hazard(shape: .circle(radius: radius), x: clamp(x, leftEdge + 0.6, rightEdge - 0.6), z: z, age: -delay, warning: warning * hurry, falling: falling, share: share))
    }

    /// One of the two lanes the squad is not in.
    private func otherLane() -> Int {
        let order = Self.lanes.indices.sorted { abs(Self.lanes[$0] - squadX) < abs(Self.lanes[$1] - squadX) }
        return order[1 + dice.below(2)]
    }

    private func attack() {
        guard var b = boss else { return }
        let isSignature = b.turn % 2 == 0
        var move = isSignature ? b.moves[(b.turn / 2) % b.moves.count] : -1
        b.turn += 1
        if move == 8, brokenRoad != nil {
            b.moves.removeAll { $0 == 8 }
            move = 2
        }
        boss = b
        guard move >= 0 else {
            strip(x: clamp(squadX + dice.range(-0.4, 0.4), leftEdge + 1.15, rightEdge - 1.15), width: 2.9, warning: 1.3)
            return
        }
        show(tip: Self.tips[move], for: move == 5 ? 2.8 : 1.7)
        switch move {
        case 0: // Tin Can: one lane stays open.
            let open = otherLane()
            for (i, x) in Self.lanes.enumerated() where i != open { strip(x: x, width: 2.7, warning: 1.55, share: 0.35, mercy: 0.3) }
        case 1: // Forklift: charges down the road.
            strip(x: clamp(squadX, -2.6, 2.6), width: b.radius * 2 + 0.7, warning: 1.25, share: 0, action: .charge, isQuiet: true)
        case 2: // Claw Machine: throws cars.
            for i in 0..<3 {
                let aside: Float = i == 0 ? 0 : i == 1 ? 2.4 : -2.4
                circle(x: squadX + aside * dice.sign() + dice.range(-0.4, 0.4), z: dice.range(-0.9, 0.5), radius: 1.65, warning: 1.25, delay: Float(i) * 0.5, share: 0.34, falling: .car(i))
            }
        case 3: // Flip Flop: one half of the road, then the other.
            let side: Float = squadX < 0 ? -1 : 1
            strip(x: side * 2.03, width: 4.1, warning: 1.15, share: 0.45, mercy: 0.3)
            strip(x: -side * 2.03, width: 4.1, warning: 1.05, delay: 1, share: 0.45, mercy: 0.3)
        case 4: // Hive Server: a stampede in two lanes.
            let open = otherLane()
            for (i, x) in Self.lanes.enumerated() where i != open { strip(x: x, width: 2.5, warning: 1.1, share: 0, action: .stampede, isQuiet: true) }
        case 5: // Lockdown: stand still while it scans.
            scan = MotionScan()
        case 6: // Firewall: walls of rubble with one gap.
            for i in 0..<2 {
                let lane = i == 0 ? otherLane() : dice.below(3)
                waves.append(RubbleWave(z: b.z + b.radius * 0.6, gap: Self.lanes[lane], wait: 0.5 + Float(i) * 1.5, seed: dice.range(0, 9)))
            }
        case 7: // The Cloud: slabs rain down.
            for i in 0..<7 {
                let x = i % 3 == 0 ? squadX + dice.range(-0.6, 0.6) : dice.range(-3.4, 3.4)
                circle(x: x, z: dice.range(-1.6, 1.1), radius: 1.3, warning: 1.15, delay: Float(i) * 0.3, share: 0.22, falling: .slab)
            }
        default: // System Crash: breaks off one side of the road.
            let side: Float = squadX < 0 ? -1 : 1
            strip(x: side * (Self.halfWidth - 1.15), width: 2.9, warning: 1.9, share: 0.5, action: .breakRoad)
        }
    }

    /// Takes up to a share of the squad from the places the test picks out.
    private func takeGunners(share: Float, where isHit: (Float) -> Bool) {
        takeGunners(share: share) { x, _ in isHit(x) }
    }

    private func takeGunners(share: Float, where isHit: (Float, Float) -> Bool) {
        var most = Int((Float(squad.count) * share).rounded(.up))
        var q = squad.count - 1
        while q >= 0, most > 0 {
            if q < squad.count, isHit(squad[q].x, squad[q].z) {
                loseGunner(q)
                most -= 1
            }
            q -= 1
        }
        if let c = crusher, isHit(c.x, c.z) {
            crusher!.health -= 9
            if crusher!.health <= 0 { wreckCrusher() }
        }
    }

    private func stepHazards(_ dt: Float) {
        var i = hazards.count - 1
        while i >= 0 {
            defer { i -= 1 }
            guard i < hazards.count else { continue }
            hazards[i].age += dt
            guard hazards[i].age >= hazards[i].warning else { continue }
            let hazard = hazards.remove(at: i)
            land(hazard)
            if phase != .playing { return }
        }

        i = waves.count - 1
        while i >= 0 {
            defer { i -= 1 }
            guard i < waves.count, let b = boss else { continue }
            if waves[i].wait > 0 {
                waves[i].wait -= dt
                if waves[i].wait <= 0 {
                    waves[i].z = b.z + b.radius * 0.6
                    play(.stomp)
                    boss!.swing = 0.3
                    jolt(0.2)
                }
                continue
            }
            waves[i].z += dt * 11.5
            if !waves[i].hasHit, waves[i].z > -squadRadius * 0.5 {
                waves[i].hasHit = true
                let gap = waves[i].gap, room = 1.45 + squadRadius * 0.34
                play(.stomp)
                takeGunners(share: 0.45) { abs($0 - gap) > room }
                if phase != .playing { return }
            }
            if i < waves.count, waves[i].z > 10 { waves.remove(at: i) }
        }

        stepScan(dt)
    }

    private func stepScan(_ dt: Float) {
        guard var s = scan, let b = boss else { return }
        s.age += dt
        var isCaught = false
        if s.light == .red {
            if s.startX == nil {
                s.startX = targetX
                play(.sign(good: false))
            }
            s.cooldown -= dt
            if abs(targetX - s.startX!) > 0.5, s.cooldown <= 0 {
                s.cooldown = 0.13
                isCaught = true
            }
        }
        scan = s.age > 3.1 ? nil : s
        if isCaught, !squad.isEmpty {
            let victim = squad[dice.below(squad.count)]
            beam(from: [b.x, b.info.height * 0.8, b.z], to: [victim.x, 1, victim.z], color: Paint.scan, width: 0.16, life: 0.14)
            jolt(0.2)
            loseGunners(1 + Int((Float(squad.count) * 0.03).rounded(.up)))
        }
    }

    private func land(_ hazard: Hazard) {
        boss?.swing = 0.3
        if hazard.share > 0 {
            let mercy = hazard.mercy * squadRadius
            takeGunners(share: hazard.share) { x, z in
                switch hazard.shape {
                case let .strip(width): abs(x - hazard.x) < width / 2 - mercy
                case let .circle(radius): (x - hazard.x) * (x - hazard.x) + (z - hazard.z) * (z - hazard.z) < radius * radius
                }
            }
        }
        let depth = boss?.z ?? -16
        switch hazard.action {
        case .none:
            break
        case .charge:
            if case let .strip(width) = hazard.shape { boss?.charge = Boss.Charge(age: 0, fromZ: depth, x: hazard.x, width: width) }
        case .stampede:
            for k in 0..<(8 + min(9, level / 4)) {
                if let d = addDroid(.runner, x: hazard.x + dice.range(-0.9, 0.9), z: depth - 2 - Float(k) * 0.75) { droids[d].stampedes = true }
            }
        case .breakRoad:
            guard phase == .playing else { break }
            brokenRoad = BrokenRoad(side: hazard.x < 0 ? -1 : 1)
            play(.roar(3))
            play(.boom(1))
            jolt(0.8)
        }
        guard !hazard.isQuiet else { return }
        switch hazard.shape {
        case let .circle(radius):
            var isCar = false
            if case .car = hazard.falling { isCar = true }
            boom(hazard.x, 0.5, hazard.z, radius: radius * 1.1, colors: isCar ? Paint.fire : Paint.stone)
            play(.boom(0.62))
            jolt(0.25)
        case let .strip(width):
            jolt(0.55)
            play(.boom(0.8))
            for i in 0..<7 {
                boom(hazard.x + dice.range(-0.5, 0.5) * width, 0.3, mix(depth, 1, Float(i) / 6), radius: 1.1, colors: Paint.stone)
            }
        }
    }
}
