#if canImport(Darwin)
import Darwin
#else
import Glibc
#endif

/// The whole game: rules, movement and hits. Call `step` once per frame, then draw what it holds.
///
/// The squad stands near z = 0 and the road moves toward +z. x runs across the bridge.
public final class World {
    public enum Phase: Sendable { case home, playing, won, lost }

    // Sizes of the bridge and the limits of each list.
    public static let halfWidth: Float = 4.05
    static let startDistance: Float = 60
    static let spawnDepth: Float = -92
    static let maxSquad = 120, maxDroids = 680, maxBullets = 520, maxParticles = 900, maxBeams = 60, maxBolts = 16

    public internal(set) var phase = Phase.home
    public internal(set) var level = 1
    public var save: Save
    public var dice: Dice
    /// Set for players who ask for less motion: no screen shake.
    public var isCalm = false

    public internal(set) var squad = ContiguousArray<Gunner>()
    public internal(set) var fallen = ContiguousArray<FallenGunner>()
    public internal(set) var droids = ContiguousArray<Droid>()
    public internal(set) var bullets = ContiguousArray<Bullet>()
    public internal(set) var bolts = ContiguousArray<Bolt>()
    public internal(set) var props = ContiguousArray<Prop>()
    public internal(set) var hazards = ContiguousArray<Hazard>()
    public internal(set) var waves = ContiguousArray<RubbleWave>()
    public internal(set) var particles = ContiguousArray<Particle>()
    public internal(set) var beams = ContiguousArray<Beam>()
    public internal(set) var crusher: Crusher?
    public internal(set) var boss: Boss?
    public internal(set) var brokenRoad: BrokenRoad?
    public internal(set) var scan: MotionScan?

    /// Where the player wants the squad, and where it is.
    public internal(set) var targetX: Float = 0
    public internal(set) var squadX: Float = 0
    public internal(set) var distance: Float = 0
    public internal(set) var scroll: Float = 0
    public internal(set) var time: Float = 0
    public internal(set) var shake: Float = 0
    /// Runs from 1 to 0 when the squad jumps for joy.
    public internal(set) var hop: Float = 0
    public internal(set) var gun = 0
    public internal(set) var run = RunResult()
    public internal(set) var tip: String?
    public internal(set) var offer: [Perk]?
    public internal(set) var perks: Set<Perk> = []
    public internal(set) var perkOrder: [Perk] = []
    public internal(set) var plates = 0
    public internal(set) var endAge: Float = 0
    public internal(set) var generation = 0

    /// What happened since the app last looked. The app empties it each frame.
    public var events: [GameEvent] = []

    var plan = LevelPlan()
    var nextStep = 0
    var damageBonus: Float = 1, rateBonus: Float = 1
    var fireDebt: Float = 0
    var shooter = 0
    var lastID: Int32 = 0
    var picks = 0
    var firstOffer: Float = 0
    var untouchable: Float = 0
    var medicTimer: Float = 0
    var hasSecondShift = false
    var tipTime: Float = 0
    var chainDepth = 0
    var finale: Finale?
    var grid = Grid()

    struct Finale { var age: Float = 0, sent = 0, waves = 3, size = 0 }

    public init(save: Save = Save(), seed: UInt64 = 1) {
        self.save = save
        dice = Dice(seed: seed)
        squad.reserveCapacity(Self.maxSquad)
        fallen.reserveCapacity(128)
        droids.reserveCapacity(Self.maxDroids)
        bullets.reserveCapacity(Self.maxBullets)
        bolts.reserveCapacity(Self.maxBolts)
        props.reserveCapacity(32)
        hazards.reserveCapacity(24)
        waves.reserveCapacity(4)
        particles.reserveCapacity(Self.maxParticles)
        beams.reserveCapacity(Self.maxBeams)
        events.reserveCapacity(64)
        goHome(level: save.level)
    }

    // MARK: Starting and ending

    /// Shows the squad in front of a level's droids, behind the menu.
    public func goHome(level: Int) {
        clear()
        phase = .home
        self.level = level
        generation = Generation.index(level: level)
        gun = save.gun
        squad.removeAll(keepingCapacity: true)
        squadX = 0
        targetX = 0
        scroll = 0
        distance = 14
        matchHomeSquad()
        for _ in 0..<min(150, 46 + level * 5) { addDroid(randomKind(), x: dice.range(-3.9, 3.9), z: dice.range(-70, -15)) }
        if level >= 4 { for _ in 0..<min(6, level / 3) { addDroid(.brute, x: dice.range(-3, 3), z: dice.range(-60, -18)) } }
        if level >= 11 { addDroid(.giant, x: dice.range(-1.5, 1.5), z: -34) }
        events.append(.gunChanged)
    }

    /// Adds gunners on the home screen after a squad upgrade.
    public func matchHomeSquad() {
        guard phase == .home else { return }
        let count = min(12, save.startingSquad)
        while squad.count < count {
            let place = Self.homePlace(squad.count)
            squad.append(Gunner(x: place.x, z: place.y, size: squad.count < 3 ? 1 : 0, phase: 0, helmet: squad.count % 5, skin: squad.count % 6))
        }
        hop = squad.count > 3 ? 1 : 0
    }

    /// Changes the gun shown on the home screen.
    public func showGun(_ index: Int) {
        guard phase == .home else { return }
        gun = index
        events.append(.gunChanged)
    }

    public func start(level: Int) {
        clear()
        self.level = level
        plan = LevelPlan(level: level, save: save)
        nextStep = 0
        distance = Self.startDistance
        squadX = 0
        targetX = 0
        scroll = 0
        hop = 0
        run = RunResult()
        picks = 0
        firstOffer = Self.startDistance + (plan.length - Self.startDistance) * (level == 1 ? 0.5 : 0.4)
        untouchable = 0
        medicTimer = 0
        damageBonus = 1 + save.grit(level: level)
        rateBonus = 1
        fireDebt = 0
        gun = save.gun
        generation = Generation.index(level: level)
        squad.removeAll(keepingCapacity: true)
        phase = .playing
        recruit(save.startingSquad)
        for i in squad.indices { squad[i].size = 1 }
        events.append(.gunChanged)
        events.append(.perksChanged)
        if (level - 1) % 5 == 0, level == save.level, level < 31 {
            let g = Generation.all[generation]
            events.append(.banner(top: "Generation", big: String(generation + 1), bottom: g.name))
            show(tip: g.trait, for: 4.5)
        }
    }

    /// Ends a run early and keeps the scrap.
    public func leaveRun() {
        guard phase == .playing else { return }
        save.scrap += Int(run.scrap.rounded())
        events.append(.save)
        goHome(level: save.level)
    }

    private func clear() {
        droids.removeAll(keepingCapacity: true)
        bullets.removeAll(keepingCapacity: true)
        props.removeAll(keepingCapacity: true)
        particles.removeAll(keepingCapacity: true)
        beams.removeAll(keepingCapacity: true)
        fallen.removeAll(keepingCapacity: true)
        boss = nil
        crusher = nil
        brokenRoad = nil
        finale = nil
        offer = nil
        perks = []
        perkOrder = []
        plates = 0
        hasSecondShift = false
        shake = 0
        endAge = 0
        clearDangers()
    }

    func clearDangers() {
        bolts.removeAll(keepingCapacity: true)
        hazards.removeAll(keepingCapacity: true)
        waves.removeAll(keepingCapacity: true)
        scan = nil
        tip = nil
        tipTime = 0
    }

    func finish(won: Bool) {
        guard phase == .playing else { return }
        phase = won ? .won : .lost
        endAge = 0
        clearDangers()
        run.standing = squad.count
        save.droids += run.droids
        let isFirst = level == save.level
        if won {
            play(.win)
            for i in droids.indices where droids[i].wreck == 0 { destroy(i, paid: false) }
            let bonus = Double(36 + 24 * level) * (level % 3 == 0 ? 1.8 : 1) * (isFirst ? 1 : 0.5)
            run.scrap += bonus.rounded()
            run.stars = run.standing * 5 >= run.bestSquad * 4 ? 3 : run.standing * 2 >= run.bestSquad ? 2 : 1
            if isFirst {
                save.stars.append(run.stars)
                save.resistance += run.standing
                save.veterans = min(Save.topVeterans, run.standing / 10)
                save.level += 1
                save.fails = 0
                run.unlockedGun = Gun.all.firstIndex { $0.level == level }
                if let gun = run.unlockedGun, gun > save.gun { save.gun = gun }
            } else if run.stars > save.stars(level: level) {
                save.stars[level - 1] = run.stars
            }
        } else {
            play(.lose)
            if isFirst { save.fails += 1 }
            run.scrap += (Double(10 + 7 * level) * Double(progress)).rounded()
        }
        run.scrap = run.scrap.rounded()
        save.scrap += Int(run.scrap)
        events.append(.save)
        events.append(.finished(won: won))
    }

    // MARK: What the player does

    /// Moves the squad sideways by a distance on the road.
    public func drag(_ dx: Float) {
        guard phase == .playing, offer == nil else { return }
        targetX += dx
    }

    public func move(to x: Float) {
        guard phase == .playing, offer == nil else { return }
        targetX = x
    }

    public func choose(_ perk: Perk) {
        guard let offer, offer.contains(perk) else { return }
        self.offer = nil
        perks.insert(perk)
        perkOrder.append(perk)
        switch perk {
        case .hollowPoints: damageBonus *= 1.3
        case .quickHands: rateBonus *= 1.2
        case .reinforcements:
            recruit(10)
            hop = 1
        case .plates: plates = 15
        case .secondShift: hasSecondShift = true
        case .crusher: callCrusher(x: squadX, z: 2)
        default: break
        }
        play(.pickUp)
        events.append(.perksChanged)
    }

    private func makeOffer() {
        let stats = Gun.all[gun].stats
        var pool = Perk.allCases.filter { perk in
            if perks.contains(perk) { return false }
            return switch perk {
            case .piercing: stats.splash == 0 && stats.kind == .bullet
            case .biggerBlasts: stats.splash > 0
            case .reinforcements: squad.count < 105
            case .crusher: crusher == nil
            case .giantSlayer: BossInfo.at(level: level) != nil
            default: true
            }
        }
        var three: [Perk] = []
        while three.count < 3, !pool.isEmpty { three.append(pool.remove(at: dice.below(pool.count))) }
        picks += 1
        guard !three.isEmpty else { return }
        offer = three
        play(.sign(good: true))
        events.append(.offer(three))
    }

    // MARK: Small helpers

    public var progress: Float { clamp((distance - Self.startDistance) / (plan.length - Self.startDistance), 0, 1) }
    public var isFinale: Bool { finale != nil }

    /// The edges of the road, which move in when a boss breaks one side off.
    public var leftEdge: Float { brokenRoad.map { $0.side < 0 ? $0.width - Self.halfWidth : -Self.halfWidth } ?? -Self.halfWidth }
    public var rightEdge: Float { brokenRoad.map { $0.side > 0 ? Self.halfWidth - $0.width : Self.halfWidth } ?? Self.halfWidth }

    func play(_ sound: GameEvent.Sound) { if events.count < 200 { events.append(.sound(sound)) } }
    func say(_ text: String, x: Float, y: Float = 2.6, z: Float, good: Bool = true, size: Float) {
        events.append(.floatText(text, x: x, y: y, z: z, good: good, size: size))
    }
    func show(tip: String, for seconds: Float) {
        self.tip = tip
        tipTime = seconds
    }
    func jolt(_ amount: Float) { if !isCalm { shake = max(shake, amount) } }
    func pay(_ amount: Double) { run.scrap += perks.contains(.doublePay) ? amount * 2 : amount }

    // MARK: One frame

    /// Moves everything on. Long frames are split, so a slow moment never lets a shot skip past a droid.
    public func step(_ frame: Float) {
        var left = min(frame, 0.1)
        while left > 0.0001 {
            let dt = min(left, 1 / 50)
            advance(dt)
            left -= dt
        }
    }

    private func advance(_ dt: Float) {
        guard offer == nil else { return }
        time += dt
        switch phase {
        case .playing:
            if picks == 0, distance >= firstOffer, finale == nil { return makeOffer() }
            untouchable = max(0, untouchable - dt)
            stepMedic(dt)
            if tipTime > 0 {
                tipTime -= dt
                if tipTime <= 0 { tip = nil }
            }
            scroll = mix(scroll, finale == nil ? 7.6 : 0, ease(3, dt))
            distance += scroll * dt
            while nextStep < plan.steps.count, plan.steps[nextStep].distance <= distance {
                place(plan.steps[nextStep])
                nextStep += 1
            }
            if finale == nil, distance >= plan.length, props.isEmpty, !droids.contains(where: { $0.wreck == 0 && $0.z < -30 }) {
                if level > 1, picks < 2 { return makeOffer() }
                beginFinale()
            }
            run.seconds += dt
            steer(dt)
            run.bestSquad = max(run.bestSquad, squad.count)
        case .won, .lost:
            scroll = mix(scroll, 0, ease(4, dt))
            endAge += dt
            if phase == .won, endAge < 1.6, dice.chance(dt * 9) {
                puff(squadX + dice.range(-3, 3), dice.range(2, 5), dice.range(-6, 0), count: 8, colors: Paint.party, speed: 4, size: 0.1, life: 1, up: 0.8, gravity: 5)
            }
        case .home:
            break
        }

        stepSquad(dt)
        if phase == .playing { fire(dt) }
        stepDroids(dt)
        if phase == .playing || phase == .won {
            buildGrid()
            stepBullets(dt)
        }
        if phase == .playing { stepBolts(dt) }
        stepProps(dt)
        stepCrusher(dt)
        if phase == .playing, finale != nil, boss == nil { stepLastWaves(dt) }
        stepBoss(dt)
        if brokenRoad != nil { brokenRoad!.age += dt }
        stepEffects(dt)
        shake = max(0, shake - dt * 1.4)
        hop = max(0, hop - dt * 2)
    }
}
