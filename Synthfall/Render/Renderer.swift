import MetalKit
import simd

/// Mirrors `Uniforms` in Shaders.msl.
struct Uniforms {
    var view = SIMD4<Float>()
    var music = SIMD4<Float>()
    var state = SIMD4<Float>()
    var motion = SIMD4<Float>()
    var sun = SIMD4<Float>()
    var tune = SIMD4<Float>()
    var skyTop = SIMD4<Float>(), skyMid = SIMD4<Float>(), skyLow = SIMD4<Float>()
    var sunTop = SIMD4<Float>(), sunBottom = SIMD4<Float>(), grid = SIMD4<Float>()
}

/// Mirrors `Sprite` in Shaders.msl.
struct Sprite {
    var rect: SIMD4<Float>
    var color: SIMD4<Float>
    var look: SIMD4<Float>
    var shape: SIMD4<Float>
}

/// Draws scenery and sprites into an HDR target, then adds bloom and lens effects.
final class Renderer: NSObject, MTKViewDelegate {
    private let session: GameSession
    private let device: MTLDevice
    private let queue: MTLCommandQueue
    private let scenery, sprites, bright, down, up, final: MTLRenderPipelineState

    private static let maxSprites = 3000
    private static let framesInFlight = 3
    private let gate = DispatchSemaphore(value: framesInFlight)
    private var buffers: [MTLBuffer] = []
    private var frameIndex = 0

    private var scene: MTLTexture?
    private var mips: [MTLTexture] = []
    private var lastTime = CACurrentMediaTime()

    /// Lowered automatically on GPUs that cannot keep up at full resolution.
    private var renderScale = 1.0
    private var slowFrames = 0

    init(view: MTKView, session: GameSession) {
        self.session = session
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue(),
              let url = Bundle.main.url(forResource: "Shaders", withExtension: "msl"),
              let source = try? String(contentsOf: url, encoding: .utf8) else { fatalError("Metal is unavailable") }
        self.device = device
        self.queue = queue
        view.device = device
        view.colorPixelFormat = .bgra8Unorm
        view.framebufferOnly = true

        let hdr = MTLPixelFormat.rgba16Float
        do {
            let library = try device.makeLibrary(source: source, options: nil)
            func pipeline(_ fragment: String, vertex: String = "screenVertex", format: MTLPixelFormat = hdr,
                          blend: (MTLBlendFactor, MTLBlendFactor)? = nil) throws -> MTLRenderPipelineState {
                let d = MTLRenderPipelineDescriptor()
                d.label = fragment
                d.vertexFunction = library.makeFunction(name: vertex)
                d.fragmentFunction = library.makeFunction(name: fragment)
                let a = d.colorAttachments[0]!
                a.pixelFormat = format
                if let blend {
                    a.isBlendingEnabled = true
                    a.sourceRGBBlendFactor = blend.0
                    a.sourceAlphaBlendFactor = blend.0
                    a.destinationRGBBlendFactor = blend.1
                    a.destinationAlphaBlendFactor = blend.1
                }
                return try device.makeRenderPipelineState(descriptor: d)
            }
            scenery = try pipeline("sceneryFragment")
            sprites = try pipeline("spriteFragment", vertex: "spriteVertex", blend: (.one, .oneMinusSourceAlpha))
            bright = try pipeline("brightFragment")
            down = try pipeline("downFragment")
            up = try pipeline("upFragment", blend: (.one, .one))
            final = try pipeline("finalFragment", format: view.colorPixelFormat)
        } catch {
            fatalError("Shader setup failed: \(error)")
        }
        super.init()
        buffers = (0..<Self.framesInFlight).map { _ in
            device.makeBuffer(length: MemoryLayout<Sprite>.stride * Self.maxSprites, options: .storageModeShared)!
        }
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) { scene = nil }

    private func makeTargets(_ size: CGSize) {
        func target(_ w: Int, _ h: Int) -> MTLTexture {
            let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: max(1, w),
                                                             height: max(1, h), mipmapped: false)
            d.usage = [.renderTarget, .shaderRead]
            d.storageMode = .private
            return device.makeTexture(descriptor: d)!
        }
        let w = Int(size.width * renderScale), h = Int(size.height * renderScale)
        scene = target(w, h)
        mips = (1...6).map { target(w >> $0, h >> $0) }
    }

    func draw(in view: MTKView) {
        let now = CACurrentMediaTime()
        let dt = min(now - lastTime, 0.1)
        lastTime = now
        session.frame(dt)

        let size = view.drawableSize
        guard size.width > 1, size.height > 1 else { return }
        gate.wait()
        if scene == nil { makeTargets(size) }
        guard let scene, let commands = queue.makeCommandBuffer() else { gate.signal(); return }
        commands.addCompletedHandler { [weak self] done in
            self?.gate.signal()
            let gpu = done.gpuEndTime - done.gpuStartTime
            DispatchQueue.main.async { self?.adapt(gpu) }
        }

        let scale = Float(size.width / max(view.bounds.width, 1) * renderScale)
        var u = session.fx.uniforms(session: session, viewSize: view.bounds.size, scale: scale)
        let list = session.fx.sprites(session: session)
        frameIndex = (frameIndex + 1) % Self.framesInFlight
        let buffer = buffers[frameIndex]
        let count = min(list.count, Self.maxSprites)
        list.withUnsafeBytes { buffer.contents().copyMemory(from: $0.baseAddress!, byteCount: count * MemoryLayout<Sprite>.stride) }

        func pass(_ target: MTLTexture, load: MTLLoadAction = .dontCare, _ body: (MTLRenderCommandEncoder) -> Void) {
            let d = MTLRenderPassDescriptor()
            d.colorAttachments[0].texture = target
            d.colorAttachments[0].loadAction = load
            d.colorAttachments[0].storeAction = .store
            guard let e = commands.makeRenderCommandEncoder(descriptor: d) else { return }
            e.setVertexBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
            e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
            body(e)
            e.endEncoding()
        }
        func filter(_ state: MTLRenderPipelineState, from: MTLTexture, to: MTLTexture, load: MTLLoadAction = .dontCare) {
            pass(to, load: load) { e in
                e.setRenderPipelineState(state)
                e.setFragmentTexture(from, index: 0)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            }
        }

        pass(scene) { e in
            e.setRenderPipelineState(scenery)
            e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            e.setRenderPipelineState(sprites)
            e.setVertexBuffer(buffer, offset: 0, index: 1)
            e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: count)
        }
        filter(bright, from: scene, to: mips[0])
        for i in 1..<mips.count { filter(down, from: mips[i - 1], to: mips[i]) }
        for i in (1..<mips.count).reversed() { filter(up, from: mips[i], to: mips[i - 1], load: .load) }

        if let drawable = view.currentDrawable {
            pass(drawable.texture) { e in
                e.setRenderPipelineState(final)
                e.setFragmentTexture(scene, index: 0)
                e.setFragmentTexture(mips[0], index: 1)
                e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
            }
            commands.present(drawable)
        }
        commands.commit()
    }

    private func adapt(_ gpuTime: Double) {
        #if !targetEnvironment(simulator)
        slowFrames = gpuTime > 0.0125 ? slowFrames + 1 : max(0, slowFrames - 1)
        if slowFrames > 45, renderScale > 0.5 {
            renderScale -= 0.15
            slowFrames = 0
            scene = nil
        }
        #endif
    }
}
