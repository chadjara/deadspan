import GameCore
import SwiftUI
import UIKit

/// Puts the game's picture on screen.
struct GameView: UIViewRepresentable {
    let game: Game
    let isDark: Bool

    func makeUIView(context: Context) -> MetalView { MetalView(game: game) }

    func updateUIView(_ view: MetalView, context: Context) {
        view.isDark = isDark
        let isSaver = game.settings.frameRate == .saver
        switch game.screen {
        case .playing: view.setPace(game.isPaused || game.offer != nil ? .menu : isSaver ? .saver : .best)
        case .welcome, .menu: view.setPace(.menu)
        default: view.setPace(.page)
        }
    }

    static func dismantleUIView(_ view: MetalView, coordinator: ()) { view.stop() }
}

/// The view that the graphics chip draws into. It also takes the player's drags.
final class MetalView: UIView {
    override class var layerClass: AnyClass { CAMetalLayer.self }

    var isDark = false
    private let game: Game
    private let renderer: Renderer?
    private var link: CADisplayLink?
    private var camera = Camera()
    private var lastTime = 0.0
    private var pace = Pace.menu
    private var finger: UITouch?
    private var fingerX: CGFloat = 0
    /// Movement since the last frame, in road metres.
    private var drag: Float = 0

    private var metalLayer: CAMetalLayer { layer as! CAMetalLayer }

    init(game: Game) {
        self.game = game
        renderer = MTLCreateSystemDefaultDevice().flatMap { Renderer(device: $0) }
        super.init(frame: .zero)
        isOpaque = true
        backgroundColor = .black
        isMultipleTouchEnabled = false
        metalLayer.device = renderer?.device
        metalLayer.pixelFormat = Renderer.output
        metalLayer.framebufferOnly = true
        metalLayer.maximumDrawableCount = 3
        metalLayer.allowsNextDrawableTimeout = true
        let link = CADisplayLink(target: self, selector: #selector(drawFrame))
        link.add(to: .main, forMode: .common)
        self.link = link
        setPace(.menu)
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError("Not used") }

    func stop() {
        link?.invalidate()
        link = nil
    }

    /// How often to draw. The screen's best while playing, and less when the picture is only a backdrop, to save the battery.
    enum Pace { case best, saver, menu, page }

    func setPace(_ pace: Pace) {
        self.pace = pace
        let best = max(60, Float(window?.screen.maximumFramesPerSecond ?? 60))
        let range = switch pace {
        case .best: CAFrameRateRange(minimum: 60, maximum: best, preferred: best)
        case .saver: CAFrameRateRange(minimum: 60, maximum: 60, preferred: 60)
        case .menu: CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
        // Pages cover the picture almost completely.
        case .page: CAFrameRateRange(minimum: 15, maximum: 30, preferred: 30)
        }
        link?.preferredFrameRateRange = range
        renderer?.frameBudget = 1000 / Double(range.maximum)
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // Only now is it known how fast this screen can go.
        setPace(pace)
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // Three pixels per point is more than the eye can see at arm's length on the biggest phones.
        let scale = min(window?.screen.nativeScale ?? 2, 3)
        metalLayer.contentsScale = scale
        let size = CGSize(width: (bounds.width * scale).rounded(), height: (bounds.height * scale).rounded())
        if size.width > 0, size.height > 0, metalLayer.drawableSize != size { metalLayer.drawableSize = size }
    }

    // MARK: Drawing

    @objc private func drawFrame(_ link: CADisplayLink) {
        guard let renderer, UIApplication.shared.applicationState != .background, bounds.width > 0, renderer.hasRoom() else { return }
        // Step to the moment this frame will be seen, so movement stays even.
        let now = link.targetTimestamp, dt = lastTime == 0 ? 0 : Float(min(0.1, now - lastTime))
        lastTime = now
        if drag != 0 {
            game.drag(drag)
            drag = 0
        }
        game.advance(dt)
        aim()
        let world = game.world, level = world.phase == .home ? world.save.level : world.level
        renderer.setMood(zone: Zone.index(level: level), dark: isDark)
        renderer.scene.build(world, camera: camera, time: game.clock, floating: game.floating, showsDistantBoss: world.phase == .home)
        guard let drawable = metalLayer.nextDrawable() else { return renderer.giveUpRoom() }
        renderer.draw(world, camera: camera, time: game.clock, fade: game.fade, to: drawable)
    }

    private func aim() {
        let world = game.world, aspect = Float(bounds.width / bounds.height), t = game.clock
        camera.aspect = aspect
        camera.shift = 0
        if world.phase == .home {
            let sway = game.settings.lessMotion ? 0 : sin(t * 0.22)
            if aspect < 0.8 {
                camera.tangent = max(0.5, 0.30 / aspect)
                camera.eye = [sway * 0.7, 2.7, 9.6]
                camera.target = [0, 2.2, -4]
                camera.shift = 0.16
            } else {
                camera.tangent = 0.46
                camera.eye = [sway * 0.8, 2.7, 10.6]
                camera.target = [0, 2.0, -4]
                camera.shift = aspect > 1.1 ? -0.10 : 0.12
            }
        } else {
            let x = world.squadX, b = game.bossRise
            camera.tangent = max(0.5, 0.272 / aspect)
            camera.eye = [x * 0.24, 10.8 + b * 0.16, 14.6 + b * 0.42]
            camera.target = [x * 0.14, 1.2 + b * 0.42, -14]
            let s = world.shake * world.shake
            if s > 0 {
                let jolt = SIMD3<Float>(sin(t * 91) * 0.5, sin(t * 83 + 1) * 0.4, 0) * s
                camera.eye += jolt
                camera.target += jolt * 0.6
            }
        }
        camera.update()
    }

    // MARK: Touch

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard finger == nil, let touch = touches.first else { return }
        finger = touch
        fingerX = touch.location(in: self).x
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        guard let finger, touches.contains(finger) else { return }
        let x = finger.location(in: self).x
        // The squad moves a little further than the finger, so it can cross the road in one short swipe.
        let metres = 2 * camera.tangent * camera.aspect * 17.2
        drag += Float((x - fingerX) / max(1, bounds.width)) * metres * 1.25
        fingerX = x
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        if let finger, touches.contains(finger) { self.finger = nil }
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { finger = nil }
}
