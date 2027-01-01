import GameCore
import Metal
import QuartzCore
import simd

/// Draws the world with Metal.
///
/// Each frame: shadows, then the picture in high dynamic range, then bloom, then the finished picture with
/// letters on top. Nothing is allocated once the game is running. If a phone cannot keep up, the picture
/// is drawn a little smaller and scaled up, so the frame rate never has to drop.
@MainActor final class Renderer {
    let device: any MTLDevice
    let models: Models
    let letters: Letters
    let scene: SceneBuilder

    private let queue: any MTLCommandQueue
    private let clock = GPUClock()
    private let gate = DispatchSemaphore(value: Renderer.framesAhead)
    private var slot = 0
    /// The most frames that can be waiting. Normally there is only one, so the picture stays close to your finger.
    private static let framesAhead = 3

    private struct Pipelines {
        var model, shadow, deck, depths, sky, skyMap, spot, streak, weather, panel, overlay, shrink, grow, finish: any MTLRenderPipelineState
    }
    private let pipelines: Pipelines
    private let depthWrite: any MTLDepthStencilState
    private let depthRead: any MTLDepthStencilState
    private let depthIgnore: any MTLDepthStencilState

    /// One set of buffers for each frame in flight.
    private struct Store { var frame, instances, spots, streaks, panels: any MTLBuffer }
    private let stores: [Store]
    private static let roomForInstances = 3072, roomForSpots = 2048, roomForStreaks = 1024, roomForPanels = 2048

    private let shadowMap: any MTLTexture
    private let skyMap: any MTLTexture
    private var targets: Targets?

    private struct Targets {
        var width: Int, height: Int
        var color, depth, picture: any MTLTexture
        var bloom: [any MTLTexture]
    }

    private static let hdr = MTLPixelFormat.rg11b10Float, samples = 4
    static let output = MTLPixelFormat.bgra8Unorm_srgb

    private var mood = Mood(zone: 0, dark: false)
    private var moodKey = (zone: -1, dark: false)
    private var skyIsStale = true
    /// The part of the full size that is drawn, from 0.55 to 1.
    private(set) var sharpness: Float = 1
    /// Milliseconds of graphics work for one frame.
    var graphicsTime: Double { clock.milliseconds }
    var frameBudget = 1000.0 / 60

    init?(device: any MTLDevice) {
        guard let queue = device.makeCommandQueue(), let library = device.makeDefaultLibrary(),
              let models = Models(device: device), let letters = Letters(device: device, queue: queue) else { return nil }
        self.device = device
        self.queue = queue
        self.models = models
        self.letters = letters
        scene = SceneBuilder(models: models, letters: letters)

        enum Mix { case none, over, add }
        func pipeline(_ vertex: String, _ fragment: String?, _ format: MTLPixelFormat, samples: Int = 1, depth: Bool = false, mix: Mix = .none) throws -> any MTLRenderPipelineState {
            let d = MTLRenderPipelineDescriptor()
            d.label = vertex
            d.vertexFunction = library.makeFunction(name: vertex)
            d.fragmentFunction = fragment.flatMap { library.makeFunction(name: $0) }
            d.rasterSampleCount = samples
            if format != .invalid, let a = d.colorAttachments[0] {
                a.pixelFormat = format
                if mix != .none {
                    a.isBlendingEnabled = true
                    a.sourceRGBBlendFactor = .one
                    a.sourceAlphaBlendFactor = .one
                    a.destinationRGBBlendFactor = mix == .add ? .one : .oneMinusSourceAlpha
                    a.destinationAlphaBlendFactor = mix == .add ? .one : .oneMinusSourceAlpha
                }
            }
            if depth { d.depthAttachmentPixelFormat = .depth32Float }
            return try device.makeRenderPipelineState(descriptor: d)
        }
        do {
            let n = Self.samples, hdr = Self.hdr
            pipelines = try Pipelines(
                model: pipeline("modelVertex", "modelFragment", hdr, samples: n, depth: true),
                shadow: pipeline("shadowVertex", nil, .invalid, depth: true),
                deck: pipeline("groundVertex", "deckFragment", hdr, samples: n, depth: true),
                depths: pipeline("groundVertex", "depthsFragment", hdr, samples: n, depth: true),
                sky: pipeline("fullVertex", "skyFragment", hdr, samples: n, depth: true),
                skyMap: pipeline("fullVertex", "skyMapFragment", .rgba16Float),
                spot: pipeline("spotVertex", "spotFragment", hdr, samples: n, depth: true, mix: .over),
                streak: pipeline("streakVertex", "streakFragment", hdr, samples: n, depth: true, mix: .over),
                weather: pipeline("weatherVertex", "streakFragment", hdr, samples: n, depth: true, mix: .over),
                panel: pipeline("panelVertex", "panelFragment", hdr, samples: n, depth: true, mix: .over),
                overlay: pipeline("panelVertex", "panelFragment", Self.output, mix: .over),
                shrink: pipeline("fullVertex", "shrinkFragment", hdr),
                grow: pipeline("fullVertex", "growFragment", hdr, mix: .add),
                finish: pipeline("fullVertex", "finishFragment", Self.output))
        } catch {
            return nil
        }

        func depthState(_ compare: MTLCompareFunction, writes: Bool) -> (any MTLDepthStencilState)? {
            let d = MTLDepthStencilDescriptor()
            d.depthCompareFunction = compare
            d.isDepthWriteEnabled = writes
            return device.makeDepthStencilState(descriptor: d)
        }
        guard let write = depthState(.less, writes: true), let read = depthState(.lessEqual, writes: false), let ignore = depthState(.always, writes: false) else { return nil }
        depthWrite = write
        depthRead = read
        depthIgnore = ignore

        func buffer<T>(_ type: T.Type, _ count: Int) -> (any MTLBuffer)? {
            device.makeBuffer(length: MemoryLayout<T>.stride * count, options: [.storageModeShared, .cpuCacheModeWriteCombined])
        }
        var stores: [Store] = []
        for _ in 0..<Self.framesAhead {
            guard let frame = buffer(FrameInfo.self, 1), let instances = buffer(Instance.self, Self.roomForInstances), let spots = buffer(Spot.self, Self.roomForSpots),
                  let streaks = buffer(Streak.self, Self.roomForStreaks), let panels = buffer(Panel.self, Self.roomForPanels) else { return nil }
            stores.append(Store(frame: frame, instances: instances, spots: spots, streaks: streaks, panels: panels))
        }
        self.stores = stores

        let shadow = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .depth32Float, width: 2048, height: 2048, mipmapped: false)
        shadow.usage = [.renderTarget, .shaderRead]
        shadow.storageMode = .private
        let sky = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: 512, height: 256, mipmapped: true)
        sky.usage = [.renderTarget, .shaderRead]
        sky.storageMode = .private
        guard let shadowMap = device.makeTexture(descriptor: shadow), let skyMap = device.makeTexture(descriptor: sky) else { return nil }
        self.shadowMap = shadowMap
        self.skyMap = skyMap
    }

    // MARK: Sizes

    private func prepareTargets(width: Int, height: Int) {
        if let targets, targets.width == width, targets.height == height { return }
        func texture(_ format: MTLPixelFormat, _ w: Int, _ h: Int, samples: Int = 1, tileOnly: Bool = false) -> (any MTLTexture)? {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: format, width: max(1, w), height: max(1, h), mipmapped: false)
            d.usage = tileOnly ? .renderTarget : [.renderTarget, .shaderRead]
            d.storageMode = .private
            if samples > 1 {
                d.textureType = .type2DMultisample
                d.sampleCount = samples
            }
            #if !targetEnvironment(simulator)
            // These never leave the graphics chip's own fast memory.
            if tileOnly { d.storageMode = .memoryless }
            #endif
            return device.makeTexture(descriptor: d)
        }
        guard let color = texture(Self.hdr, width, height, samples: Self.samples, tileOnly: true),
              let depth = texture(.depth32Float, width, height, samples: Self.samples, tileOnly: true),
              let picture = texture(Self.hdr, width, height) else { return }
        let bloom = (2...6).compactMap { texture(Self.hdr, width >> $0, height >> $0) }
        guard bloom.count == 5 else { return }
        targets = Targets(width: width, height: height, color: color, depth: depth, picture: picture, bloom: bloom)
        // Big screens start a little softer. The controller below then finds the best size within a second or two.
        sharpness = min(1, (3_000_000 / Float(width * height)).squareRoot())
    }

    /// Nudges the picture's size so that graphics work always fits well inside a frame.
    private func keepPace() {
        let busy = clock.milliseconds / frameBudget
        guard busy > 0 else { return }
        if busy > 0.82 { sharpness -= 0.03 } else if busy < 0.55 { sharpness += 0.004 }
        sharpness = clamp(sharpness, 0.55, 1)
        scene.savesWork = sharpness < 0.62
    }

    func setMood(zone: Int, dark: Bool) {
        guard moodKey != (zone, dark) else { return }
        moodKey = (zone, dark)
        mood = Mood(zone: zone, dark: dark)
        scene.mood = mood
        scene.zone = zone
        skyIsStale = true
    }

    // MARK: One frame

    /// False if the graphics chip is still busy with earlier frames. Skipping one is better than making touches wait.
    func hasRoom() -> Bool { gate.wait(timeout: .now()) == .success }
    func giveUpRoom() { gate.signal() }

    func draw(_ world: World, camera: Camera, time: Float, fade: Float, to drawable: any CAMetalDrawable) {
        let texture = drawable.texture
        prepareTargets(width: texture.width, height: texture.height)
        guard let targets, let commands = queue.makeCommandBuffer() else { return giveUpRoom() }
        keepPace()
        slot = (slot + 1) % Self.framesAhead
        let store = stores[slot]
        let used = SIMD2(Float(Int(Float(targets.width) * sharpness)), Float(Int(Float(targets.height) * sharpness)))

        var info = frameInfo(world, camera: camera, time: time, size: used)
        store.frame.contents().copyMemory(from: &info, byteCount: MemoryLayout<FrameInfo>.size)
        scene.copyInstances(to: store.instances.contents().assumingMemoryBound(to: Instance.self), room: Self.roomForInstances)
        let spots = copy(scene.spots, to: store.spots, room: Self.roomForSpots)
        let streaks = copy(scene.streaks, to: store.streaks, room: Self.roomForStreaks)
        let flats = copy(scene.flats, to: store.panels, room: Self.roomForPanels)
        let signs = copy(scene.signs, to: store.panels, room: Self.roomForPanels - flats, after: flats)
        let words = copy(scene.words, to: store.panels, room: Self.roomForPanels - flats - signs, after: flats + signs)

        if skyIsStale {
            skyIsStale = false
            drawSkyMap(commands, store)
        }
        drawShadows(commands, store)

        // The main picture.
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = targets.color
        pass.colorAttachments[0].resolveTexture = targets.picture
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .multisampleResolve
        pass.depthAttachment.texture = targets.depth
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .dontCare
        pass.depthAttachment.clearDepth = 1
        if let e = commands.makeRenderCommandEncoder(descriptor: pass) {
            e.setViewport(MTLViewport(originX: 0, originY: 0, width: Double(used.x), height: Double(used.y), znear: 0, zfar: 1))
            e.setScissorRect(MTLScissorRect(x: 0, y: 0, width: Int(used.x), height: Int(used.y)))
            e.setFrontFacing(.counterClockwise)
            e.setVertexBuffer(store.frame, offset: 0, index: 3)
            e.setFragmentBuffer(store.frame, offset: 0, index: 0)
            e.setFragmentTexture(skyMap, index: 0)
            e.setFragmentTexture(shadowMap, index: 1)

            e.setDepthStencilState(depthWrite)
            e.setCullMode(.back)
            e.setRenderPipelineState(pipelines.model)
            drawBatches(e, store)

            e.setCullMode(.none)
            e.setRenderPipelineState(pipelines.deck)
            drawGround(e, left: -World.halfWidth - 0.75, right: World.halfWidth + 0.75, height: 0)
            e.setRenderPipelineState(pipelines.depths)
            drawGround(e, left: -190, right: 190, height: -14)

            e.setDepthStencilState(depthRead)
            e.setRenderPipelineState(pipelines.sky)
            var tangent = SIMD2(camera.tangent * camera.aspect, camera.tangent)
            e.setFragmentBytes(&tangent, length: MemoryLayout<SIMD2<Float>>.size, index: 1)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)

            if flats + signs > 0 {
                e.setRenderPipelineState(pipelines.panel)
                e.setVertexBuffer(store.panels, offset: 0, index: 0)
                e.setFragmentTexture(letters.texture, index: 0)
                e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: flats + signs)
            }
            if spots > 0 {
                e.setRenderPipelineState(pipelines.spot)
                e.setVertexBuffer(store.spots, offset: 0, index: 0)
                e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: spots)
            }
            if streaks > 0 {
                e.setRenderPipelineState(pipelines.streak)
                e.setVertexBuffer(store.streaks, offset: 0, index: 0)
                e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: streaks)
            }
            if let weather = mood.weather {
                e.setRenderPipelineState(pipelines.weather)
                var kind = SIMD4(weather.rawValue, 0, 0, 0.9)
                e.setVertexBytes(&kind, length: MemoryLayout<SIMD4<Float>>.size, index: 0)
                e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: weather == .rain ? 420 : 130)
            }
            e.endEncoding()
        }

        drawBloom(commands, targets, used: used)

        let last = MTLRenderPassDescriptor()
        last.colorAttachments[0].texture = texture
        last.colorAttachments[0].loadAction = .dontCare
        last.colorAttachments[0].storeAction = .store
        if let e = commands.makeRenderCommandEncoder(descriptor: last) {
            let full = SIMD2(Float(targets.width), Float(targets.height))
            var finish = Finish(used: used / full, texel: 1 / full, bloom: 0.11 * mood.bloom, shade: 0.5, fade: fade, warmth: moodKey.dark ? 0 : 1)
            e.setRenderPipelineState(pipelines.finish)
            e.setFragmentTexture(targets.picture, index: 0)
            e.setFragmentTexture(targets.bloom[0], index: 1)
            e.setFragmentBytes(&finish, length: MemoryLayout<Finish>.size, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            if words > 0 {
                e.setRenderPipelineState(pipelines.overlay)
                e.setVertexBuffer(store.panels, offset: 0, index: 0)
                e.setVertexBuffer(store.frame, offset: 0, index: 3)
                e.setFragmentBuffer(store.frame, offset: 0, index: 0)
                e.setFragmentTexture(letters.texture, index: 0)
                e.setVertexBuffer(store.panels, offset: (flats + signs) * MemoryLayout<Panel>.stride, index: 0)
                e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: words)
            }
            e.endEncoding()
        }

        let clock = clock, gate = gate
        commands.addCompletedHandler { buffer in
            clock.add(buffer.gpuEndTime - buffer.gpuStartTime)
            gate.signal()
        }
        commands.present(drawable)
        commands.commit()
    }

    private func copy<T>(_ list: ContiguousArray<T>, to buffer: any MTLBuffer, room: Int, after: Int = 0) -> Int {
        let count = max(0, min(list.count, room))
        guard count > 0 else { return 0 }
        list.withUnsafeBytes { bytes in
            (buffer.contents() + after * MemoryLayout<T>.stride).copyMemory(from: bytes.baseAddress!, byteCount: count * MemoryLayout<T>.stride)
        }
        return count
    }

    private func frameInfo(_ world: World, camera: Camera, time: Float, size: SIMD2<Float>) -> FrameInfo {
        var f = FrameInfo()
        f.toScreen = camera.toScreen
        f.toShadow = shadowMatrix(toSun: mood.toSun)
        f.eye = SIMD4(camera.eye, time)
        f.toSun = SIMD4(mood.toSun, mood.night)
        f.sun = SIMD4(mood.sun, mood.night > 0 ? 0.35 : 0.62)
        f.skyTop = SIMD4(mood.top, mood.clouds)
        f.skyHorizon = SIMD4(mood.horizon, Float(moodKey.zone) * 3.7 + 1)
        f.skyGround = SIMD4(mood.ground, mood.haze)
        f.above = SIMD4(mood.above, scene.road)
        f.below = SIMD4(mood.below, Float(moodKey.zone))
        f.deck = SIMD4(mood.deck, world.leftEdge)
        f.water = SIMD4(mood.water, world.rightEdge)
        f.right = SIMD4(camera.right, size.y / (2 * camera.tangent))
        f.up = SIMD4(camera.up, mood.wet)
        f.forward = SIMD4(camera.forward, 0)
        f.screen = SIMD4(size.x, size.y, 1 / size.x, 1 / size.y)
        let l = scene.lights
        f.lights = (l[0].place, l[0].color, l[1].place, l[1].color, l[2].place, l[2].color, l[3].place, l[3].color)
        return f
    }

    private func drawBatches(_ e: any MTLRenderCommandEncoder, _ store: Store, shadows: Bool = false) {
        e.setVertexBuffer(models.corners, offset: 0, index: 0)
        for run in scene.runs where !shadows || run.castsShadow {
            let model = models.all[run.model]
            // Shadows use a simpler version of the same model.
            let part = model.parts[min(model.parts.count - 1, shadows ? run.part + 1 : run.part)]
            var joints = model.joints
            e.setVertexBuffer(store.instances, offset: run.first * MemoryLayout<Instance>.stride, index: 1)
            e.setVertexBytes(&joints, length: MemoryLayout<Joints>.size, index: 2)
            // The corner buffer moves instead of using a base vertex, which older chips lack.
            e.setVertexBufferOffset(part.firstCorner * MemoryLayout<Corner>.stride, index: 0)
            e.drawIndexedPrimitives(type: .triangle, indexCount: part.indexCount, indexType: .uint16, indexBuffer: models.indices,
                                    indexBufferOffset: part.firstIndex * 2, instanceCount: run.count)
        }
    }

    private func drawGround(_ e: any MTLRenderCommandEncoder, left: Float, right: Float, height: Float) {
        var shape = (SIMD4<Float>(left, right, 15, -240), SIMD4<Float>(height, 0, 0, 0))
        e.setVertexBytes(&shape, length: MemoryLayout<SIMD4<Float>>.size * 2, index: 0)
        e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4)
    }

    private func drawShadows(_ commands: any MTLCommandBuffer, _ store: Store) {
        let pass = MTLRenderPassDescriptor()
        pass.depthAttachment.texture = shadowMap
        pass.depthAttachment.loadAction = .clear
        pass.depthAttachment.storeAction = .store
        pass.depthAttachment.clearDepth = 1
        guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
        e.setRenderPipelineState(pipelines.shadow)
        e.setDepthStencilState(depthWrite)
        e.setDepthBias(0.5, slopeScale: 2, clamp: 0.01)
        e.setVertexBuffer(store.frame, offset: 0, index: 3)
        drawBatches(e, store, shadows: true)
        e.endEncoding()
    }

    private func drawSkyMap(_ commands: any MTLCommandBuffer, _ store: Store) {
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = skyMap
        pass.colorAttachments[0].loadAction = .dontCare
        pass.colorAttachments[0].storeAction = .store
        if let e = commands.makeRenderCommandEncoder(descriptor: pass) {
            e.setRenderPipelineState(pipelines.skyMap)
            e.setFragmentBuffer(store.frame, offset: 0, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.endEncoding()
        }
        if let blit = commands.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: skyMap)
            blit.endEncoding()
        }
    }

    /// Spreads light from the brightest parts: halve the picture five times, then add the steps back together.
    private func drawBloom(_ commands: any MTLCommandBuffer, _ targets: Targets, used: SIMD2<Float>) {
        func step(_ pipeline: any MTLRenderPipelineState, from: any MTLTexture, to: any MTLTexture, used: SIMD2<Float>, threshold: Float, keep: Bool) {
            let pass = MTLRenderPassDescriptor()
            pass.colorAttachments[0].texture = to
            pass.colorAttachments[0].loadAction = keep ? .load : .dontCare
            pass.colorAttachments[0].storeAction = .store
            guard let e = commands.makeRenderCommandEncoder(descriptor: pass) else { return }
            let first = threshold > 0
            var k = Finish(used: used, texel: (first ? 1.6 : 1) / SIMD2(Float(from.width), Float(from.height)), bloom: threshold, shade: 0, fade: 0, warmth: 0)
            e.setRenderPipelineState(pipeline)
            e.setFragmentTexture(from, index: 0)
            e.setFragmentBytes(&k, length: MemoryLayout<Finish>.size, index: 0)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.endEncoding()
        }
        let steps = targets.bloom, whole = SIMD2<Float>(1, 1)
        step(pipelines.shrink, from: targets.picture, to: steps[0], used: used / SIMD2(Float(targets.width), Float(targets.height)), threshold: 1.0, keep: false)
        for i in 1..<steps.count { step(pipelines.shrink, from: steps[i - 1], to: steps[i], used: whole, threshold: 0, keep: false) }
        for i in (1..<steps.count).reversed() { step(pipelines.grow, from: steps[i], to: steps[i - 1], used: whole, threshold: 0, keep: true) }
    }
}

/// Keeps a running average of how long the graphics chip needs for a frame. Safe to use from any thread.
final class GPUClock: @unchecked Sendable {
    private let lock = NSLock()
    private var average = 0.0

    func add(_ seconds: Double) {
        guard seconds > 0, seconds < 1 else { return }
        lock.withLock { average = average == 0 ? seconds : average * 0.94 + seconds * 0.06 }
    }

    var milliseconds: Double { lock.withLock { average * 1000 } }
}
