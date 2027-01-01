import GameCore
import Observation
import QuartzCore
import SwiftUI

/// Joins the rules, the picture, the sound and the menus.
@MainActor @Observable final class Game {
    enum Screen: Equatable {
        case welcome, menu, campaign, arsenal, settings
        case story(Int)
        case playing, report, ending
    }

    /// What the screen shows during a run. It changes only when a number the player can see does.
    struct Hud: Equatable {
        var level = 1
        var place = ""
        var progress = 0
        var scrap = 0
        var bossName: String?
        var bossHealth = 0
        var tip: String?
        var perks: [Perk] = []
        var plates = 0
        var framesPerSecond = 0
    }

    struct Banner: Equatable { var id = 0, top = "", big = "", bottom = "" }

    private(set) var screen = Screen.menu
    private(set) var hud = Hud()
    private(set) var offer: [Perk]?
    private(set) var isPaused = false
    private(set) var banner: Banner?
    private(set) var report: Report?
    /// A copy of the save for the menus to draw from.
    private(set) var save: Save
    var settings: Settings { didSet { if settings != oldValue { settingsChanged() } } }

    @ObservationIgnored let world: World
    @ObservationIgnored private(set) var floating: [FloatingWord] = []
    @ObservationIgnored private(set) var clock: Float = 0
    /// 1 is a black screen. Used to hide the jump between scenes.
    @ObservationIgnored private(set) var fade: Float = 1
    /// How big the boss looms, smoothed for the camera.
    @ObservationIgnored private(set) var bossRise: Float = 0
    @ObservationIgnored private let storage: Storage
    @ObservationIgnored private let sounds = Sounds()
    @ObservationIgnored private let haptics = Haptics()
    @ObservationIgnored private var hudTimer = 0.0
    @ObservationIgnored private var bannerTimer = 0.0
    @ObservationIgnored private var saveBefore = Save()
    @ObservationIgnored private var returnTo = Screen.menu
    @ObservationIgnored private var frameTimes = FrameTimes()
    #if DEBUG
    @ObservationIgnored private var bot: Bot?
    #endif

    init() {
        #if DEBUG
        let environment = ProcessInfo.processInfo.environment
        let storage = environment["GUNNERS_FOLDER"].map { Storage(folder: URL.temporaryDirectory.appending(path: $0)) } ?? Storage()
        #else
        let storage = Storage()
        #endif
        var save = storage.readSave() ?? Save()
        var settings = storage.readSettings() ?? Settings()
        #if DEBUG
        // Tests can start anywhere in the game.
        if let json = environment["GUNNERS_SAVE"]?.data(using: .utf8), let given = try? JSONDecoder().decode(Save.self, from: json) { save = given }
        if let look = environment["GUNNERS_LOOK"].flatMap(Settings.Appearance.init) { settings.appearance = look }
        if environment["GUNNERS_QUIET"] != nil {
            settings.sound = false
            settings.music = false
        }
        if environment["GUNNERS_FPS"] != nil { settings.showsFrameRate = true }
        if let style = environment["GUNNERS_BOT"].flatMap(Bot.Style.init) { bot = Bot(style) }
        #endif
        self.storage = storage
        self.save = save
        self.settings = settings
        world = World(save: save, seed: UInt64.random(in: 1...UInt64.max))
        screen = save.name.isEmpty ? .welcome : .menu
        world.events.removeAll()
        settingsChanged()
        sounds.playMusic(.menu)
        #if DEBUG
        if let start = environment["GUNNERS_SCREEN"] { open(forTest: start) }
        #endif
    }

    // MARK: Moving between screens

    var isRunning: Bool { screen == .playing && !isPaused && offer == nil }
    var chapter: Chapter? { Chapter.at(level: save.level) }

    func go(_ next: Screen) {
        haptics.select()
        sounds.play(.click)
        show(next)
    }

    private func show(_ next: Screen) { withAnimation(.snappy(duration: 0.28)) { screen = next } }

    func finishWelcome(name: String) {
        world.save.name = Self.tidy(name)
        keep()
        go(.menu)
    }

    /// Trims a name to something that fits on every screen.
    static func tidy(_ name: String) -> String {
        String(name.trimmingCharacters(in: .whitespacesAndNewlines).filter { !$0.isNewline }.prefix(16))
    }

    func rename(_ name: String) {
        let name = Self.tidy(name)
        guard !name.isEmpty, name != world.save.name else { return }
        world.save.name = name
        keep()
    }

    /// Starts the next level, or an earlier one again. New chapters open with their story.
    func play(level: Int? = nil) {
        let level = level ?? save.level
        if level == save.level, let chapter = Chapter.at(level: level), chapter.id >= save.chapterSeen {
            world.save.chapterSeen = chapter.id + 1
            keep()
            return go(.story(chapter.id))
        }
        begin(level: level)
    }

    func begin(level: Int? = nil) {
        haptics.select()
        sounds.play(.click)
        saveBefore = world.save
        fade = 1
        floating.removeAll()
        banner = nil
        report = nil
        offer = nil
        isPaused = false
        world.isCalm = settings.lessMotion
        world.start(level: level ?? world.save.level)
        show(.playing)
        updateHud(force: true)
        sounds.playMusic(.battle)
    }

    func pause() {
        guard screen == .playing, !isPaused else { return }
        withAnimation(.snappy(duration: 0.2)) { isPaused = true }
        sounds.hush(true)
    }

    func resume() {
        guard isPaused else { return }
        haptics.select()
        withAnimation(.snappy(duration: 0.2)) { isPaused = false }
        sounds.hush(false)
    }

    /// Ends a run early. The scrap is kept.
    func leaveRun() {
        world.leaveRun()
        handleEvents()
        isPaused = false
        offer = nil
        sounds.hush(false)
        goHome()
    }

    func goHome() {
        world.goHome(level: world.save.level)
        world.events.removeAll()
        floating.removeAll()
        fade = 1
        banner = nil
        sounds.playMusic(.menu)
        go(.menu)
    }

    func openArsenal(from: Screen) {
        returnTo = from
        go(.arsenal)
    }

    func closeArsenal() { go(returnTo) }

    func choose(_ perk: Perk) {
        withAnimation(.snappy(duration: 0.2)) { offer = nil }
        world.choose(perk)
        haptics.good()
        updateHud(force: true)
    }

    // MARK: Spending scrap

    func buy(_ upgrade: Save.Upgrade) {
        guard world.save.buy(upgrade) else { return }
        spent()
        if upgrade == .squad { world.matchHomeSquad() }
    }

    func upgradeGun(_ index: Int) {
        guard world.save.upgradeGun(index) else { return }
        spent()
    }

    func equip(_ index: Int) {
        guard world.save.isUnlocked(index), world.save.gun != index else { return }
        world.save.gun = index
        world.showGun(index)
        spent()
    }

    private func spent() {
        haptics.good()
        sounds.play(.pickUp)
        keep()
    }

    func startAgain() {
        let name = world.save.name
        storage.eraseSave()
        world.save = Save()
        world.save.name = name
        keep()
        goHome()
    }

    private func keep() {
        save = world.save
        storage.write(world.save)
    }

    private func settingsChanged() {
        storage.write(settings)
        haptics.isOn = settings.vibration
        sounds.set(effects: settings.sound, music: settings.music)
        world.isCalm = settings.lessMotion
    }

    // MARK: Leaving and coming back

    func appWentAway() {
        pause()
        storage.write(world.save)
        sounds.stop()
    }

    func appBecameActive() { sounds.start() }

    // MARK: One frame

    /// Moves the game on. Called by the view just before it draws.
    func advance(_ dt: Float) {
        clock += dt
        frameTimes.add(dt)
        if fade > 0 { fade = max(0, fade - dt * 3.2) }
        #if DEBUG
        if let perk = offer?.first, bot != nil { choose(perk) }
        #endif
        let isStill = screen == .playing ? isPaused || offer != nil : false
        if !isStill {
            #if DEBUG
            if screen == .playing, world.phase == .playing { bot?.play(world) }
            #endif
            world.step(dt)
            handleEvents()
            for i in floating.indices { floating[i].age += dt }
            floating.removeAll { $0.age > 1.1 }
        }
        let rise = world.boss.map { $0.info.height } ?? 0
        bossRise = mix(bossRise, screen == .playing || world.phase == .won ? rise : 0, ease(2, dt))
        if screen == .playing {
            hudTimer += Double(dt)
            if hudTimer > 0.1 {
                hudTimer = 0
                updateHud(force: false)
            }
            if banner != nil {
                bannerTimer -= Double(dt)
                if bannerTimer <= 0 { withAnimation(.easeOut(duration: 0.3)) { banner = nil } }
            }
            // Give the last explosion a moment before the report.
            if world.phase != .playing, world.phase != .home, world.endAge > (world.phase == .won ? 2.0 : 1.5) { finishRun() }
        }
    }

    func drag(_ dx: Float) {
        guard isRunning else { return }
        world.drag(dx * Float(settings.dragSpeed))
    }

    private func finishRun() {
        let report = Report(world: world, before: saveBefore)
        self.report = report
        sounds.playMusic(.menu)
        let isTheEnd = report.won && world.level == Chapter.lastLevel && saveBefore.level == Chapter.lastLevel
        show(isTheEnd ? .ending : .report)
    }

    private func updateHud(force: Bool) {
        var next = Hud()
        next.level = world.level
        next.place = Zone.all[Zone.index(level: world.level)].name
        next.progress = Int((world.progress * 100).rounded())
        next.scrap = Int(world.run.scrap)
        if let boss = world.boss, boss.wreck == 0 {
            next.bossName = boss.info.name
            next.bossHealth = max(1, Int((boss.health / boss.topHealth * 200).rounded(.up)))
        }
        next.tip = world.tip
        next.perks = world.perkOrder
        next.plates = world.plates
        next.framesPerSecond = settings.showsFrameRate ? frameTimes.perSecond : 0
        if next != hud { hud = next }
        if !force, world.phase == .playing { sounds.playMusic(world.boss != nil ? .boss : .battle) }
    }

    private func handleEvents() {
        for event in world.events {
            switch event {
            case let .sound(sound):
                sounds.play(sound)
                switch sound {
                case let .boom(strength): haptics.knock(strength, at: Double(clock))
                case .stomp, .roar: haptics.knock(0.9, at: Double(clock))
                case let .sign(good): if good { haptics.good() } else { haptics.select() }
                case .pickUp: haptics.good()
                default: break
                }
            case let .floatText(text, x, y, z, good, size):
                if floating.count < 12 { floating.append(FloatingWord(text: text, place: [x, y, z], isGood: good, size: size)) }
            case let .banner(top, big, bottom):
                bannerTimer = 2.6
                withAnimation(.snappy(duration: 0.3)) { banner = Banner(id: (banner?.id ?? 0) + 1, top: top, big: big, bottom: bottom) }
            case let .offer(perks):
                withAnimation(.snappy(duration: 0.25)) { offer = perks }
            case .save:
                keep()
            case let .finished(won):
                haptics.result(won: won)
                updateHud(force: true)
            case .gunChanged, .perksChanged:
                break
            }
        }
        world.events.removeAll(keepingCapacity: true)
    }

    #if DEBUG
    /// Opens a screen directly, for the tests that take pictures of every one.
    private func open(forTest name: String) {
        switch name {
        case "welcome": screen = .welcome
        case "campaign": screen = .campaign
        case "arsenal": screen = .arsenal
        case "settings": screen = .settings
        case "story": screen = .story((world.save.level - 1) / 5)
        case "ending": screen = .ending
        case "play", "boss":
            begin(level: world.save.level)
            // Run ahead, so a picture shows the thick of it.
            var ahead = Bot(.careful), steps = 0
            let wanted = Int((ProcessInfo.processInfo.environment["GUNNERS_AHEAD"].flatMap(Double.init) ?? 0) * 60)
            while world.phase == .playing, name == "boss" ? world.boss?.hasArrived != true : steps < wanted, steps < 20_000 {
                ahead.play(world)
                world.step(1 / 60)
                steps += 1
            }
            world.events.removeAll()
            updateHud(force: true)
        case "perks", "paused", "won", "lost":
            begin(level: world.save.level)
            // Run ahead to the moment the test wants to see.
            var bot = Bot(name == "lost" ? .idle : .careful), steps = 0
            while world.phase == .playing, steps < 40_000, name != "perks" || world.offer == nil {
                if name == "paused", steps > 1200, world.offer == nil { break }
                bot.play(world)
                world.step(1 / 60)
                steps += 1
                if name != "perks" { world.events.removeAll { if case .offer = $0 { true } else { false } } }
            }
            handleEvents()
            floating.removeAll()
            fade = 0
            if name == "paused" { isPaused = true } else if name != "perks" { finishRun() }
            updateHud(force: true)
        default: break
        }
        fade = 0
    }
    #endif
}

/// Counts frames over the last second.
struct FrameTimes {
    private var total: Float = 0, count = 0
    private(set) var perSecond = 0

    mutating func add(_ dt: Float) {
        total += dt
        count += 1
        guard total >= 0.5 else { return }
        perSecond = Int((Float(count) / total).rounded())
        total = 0
        count = 0
    }
}
