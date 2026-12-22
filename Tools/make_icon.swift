// Renders the app icon with the game's own shaders:
//   swiftc -o /tmp/make_icon Tools/make_icon.swift && /tmp/make_icon Synthfall/Resources/Shaders.msl <out.png>
import CoreGraphics
import Foundation
import ImageIO
import Metal

typealias F4 = SIMD4<Float>
let side = 1024
let device = MTLCreateSystemDefaultDevice()!, queue = device.makeCommandQueue()!
let library = try device.makeLibrary(source: String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8), options: nil)

func target(_ s: Int, _ f: MTLPixelFormat, _ mode: MTLStorageMode = .private) -> MTLTexture {
    let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: s, height: s, mipmapped: false)
    d.usage = [.renderTarget, .shaderRead]; d.storageMode = mode
    return device.makeTexture(descriptor: d)!
}
func pipeline(_ f: String, _ v: String = "screenVertex", _ format: MTLPixelFormat = .rgba16Float, _ dst: MTLBlendFactor? = nil) throws -> MTLRenderPipelineState {
    let d = MTLRenderPipelineDescriptor()
    d.vertexFunction = library.makeFunction(name: v); d.fragmentFunction = library.makeFunction(name: f)
    let a = d.colorAttachments[0]!
    a.pixelFormat = format
    if let dst { a.isBlendingEnabled = true; a.destinationRGBBlendFactor = dst; a.destinationAlphaBlendFactor = dst }
    return try device.makeRenderPipelineState(descriptor: d)
}

// A 256-point canvas at 4x, so the glow is scaled for icon sizes.
let S: Float = 256
var u: [F4] = [
    F4(S, S, Float(side) / S, 12), F4(0.5, 0.5, 0.2, 0.6), F4(1, 0, 0, 0), F4(0.35, 0, 0, 5),
    F4(S / 2, S * 0.49, S * 0.36, S * 0.70), F4(1, 0, 0, 0),
    F4(0.035, 0.012, 0.11, 1), F4(0.17, 0.03, 0.30, 1), F4(0.62, 0.10, 0.45, 1),
    F4(1, 0.80, 0.25, 1), F4(1, 0.16, 0.52, 1), F4(0.95, 0.20, 0.95, 1),
]
let cell: Float = 45
let sprites: [F4] = [(-1, 0), (0, 0), (1, 0), (0, 1)].flatMap { x, y -> [F4] in
    [F4(S / 2 + Float(x) * cell, S * 0.44 + Float(y) * cell, cell * 0.475, cell * 0.475), F4(0.10, 0.92, 1, 1),
     F4(0, 0, 0.05, 0), F4(cell * 0.55, cell * 0.17, 0, 0)]
}
let scene = target(side, .rgba16Float), mips = (1...6).map { target(side >> $0, .rgba16Float) }
let out = target(side, .bgra8Unorm, .shared)
let cb = queue.makeCommandBuffer()!
func pass(_ t: MTLTexture, _ load: MTLLoadAction = .dontCare, _ body: (MTLRenderCommandEncoder) -> Void) {
    let d = MTLRenderPassDescriptor()
    d.colorAttachments[0].texture = t; d.colorAttachments[0].loadAction = load; d.colorAttachments[0].storeAction = .store
    let e = cb.makeRenderCommandEncoder(descriptor: d)!
    e.setVertexBytes(&u, length: u.count * 16, index: 0); e.setFragmentBytes(&u, length: u.count * 16, index: 0)
    body(e); e.endEncoding()
}
func full(_ p: MTLRenderPipelineState, _ from: [MTLTexture], _ to: MTLTexture, _ load: MTLLoadAction = .dontCare) {
    pass(to, load) { e in
        e.setRenderPipelineState(p)
        for (i, t) in from.enumerated() { e.setFragmentTexture(t, index: i) }
        e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    }
}
let scenery = try pipeline("sceneryFragment"), block = try pipeline("spriteFragment", "spriteVertex", .rgba16Float, .oneMinusSourceAlpha)
pass(scene) { e in
    e.setRenderPipelineState(scenery); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
    e.setRenderPipelineState(block); e.setVertexBytes(sprites, length: sprites.count * 16, index: 1)
    e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: sprites.count / 4)
}
full(try pipeline("brightFragment"), [scene], mips[0])
let down = try pipeline("downFragment"), up = try pipeline("upFragment", "screenVertex", .rgba16Float, .one)
for i in 1..<mips.count { full(down, [mips[i - 1]], mips[i]) }
for i in (1..<mips.count).reversed() { full(up, [mips[i]], mips[i - 1], .load) }
full(try pipeline("finalFragment", "screenVertex", .bgra8Unorm), [scene, mips[0]], out)
cb.commit(); cb.waitUntilCompleted()

var px = [UInt8](repeating: 0, count: side * side * 4)
out.getBytes(&px, bytesPerRow: side * 4, from: MTLRegionMake2D(0, 0, side, side), mipmapLevel: 0)
let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
let image = CGImage(width: side, height: side, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: side * 4,
                    space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info,
                    provider: CGDataProvider(data: Data(px) as CFData)!, decode: nil, shouldInterpolate: false, intent: .defaultIntent)!
let file = CGImageDestinationCreateWithURL(URL(fileURLWithPath: CommandLine.arguments[2]) as CFURL, "public.png" as CFString, 1, nil)!
CGImageDestinationAddImage(file, image, nil)
print(CGImageDestinationFinalize(file) ? "wrote icon" : "failed")
