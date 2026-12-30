import CoreGraphics
import MetalKit
import simd

/// Everything needed to draw one picture of the map.
struct GlobeScene {
    var cam = Camera(), flat = 0.0, look = Look.gold, regions = false, time = 0.0, tilt = SIMD2<Double>(0, 0)
    var shift = CGPoint.zero // moves the middle of the globe, as a share of the view's height
    var radius = 0.92 // share of the half-width that the globe fills at zoom 1
    var anim: (country: Int, lon: Double, lat: Double, radius: Double)?
    var progress = 2.0, routes = 1.0, hops: [Hop] = [], drops: [Drop] = []
    var states: MTLBuffer?
}
struct Hop { var a: SIMD2<Float>, b: SIMD2<Float>, ha: Float, hb: Float, ta: Float, tb: Float, color: SIMD4<Float> }
struct Drop { var at: SIMD4<Float>, color: SIMD4<Float> }

extension Hop {
    /// A raised curve between places, from time `t0` to `t1`.
    static func curve(_ a: Spot, _ b: Spot, _ t0: Double, _ t1: Double, _ color: SIMD4<Float>) -> [Hop] {
        let d = distance(a.lat, a.lon, b.lat, b.lon) / 6371, n = max(6, min(64, Int(d * 40))), p = route(a, b, steps: n), r = Float.pi / 180, high = min(0.32, d * 0.16)
        return (0..<p.count - 1).map { k in
            let u = Double(k) / Double(p.count - 1), v = Double(k + 1) / Double(p.count - 1)
            return Hop(a: [Float(p[k].lon) * r, Float(p[k].lat) * r], b: [Float(p[k + 1].lon) * r, Float(p[k + 1].lat) * r], ha: Float(high * sin(u * .pi)), hb: Float(high * sin(v * .pi)), ta: Float(t0 + (t1 - t0) * u), tb: Float(t0 + (t1 - t0) * v), color: color)
        }
    }
}

final class GlobeRenderer {
    static let shared = try? GlobeRenderer()
    private struct U { var cam = SIMD4<Float>(), more = SIMD4<Float>(), view = SIMD4<Float>(), tilt = SIMD4<Float>(), anim = SIMD4<Float>(-1, 0, 0, 0), color = SIMD4<Float>(), extra = SIMD4<Float>() }
    let device: MTLDevice, queue: MTLCommandQueue, world: World
    private let land, sea, line, hop, dot, sky: MTLRenderPipelineState, deep, over: MTLDepthStencilState
    private let vertices, indices, edges, seaVertices, seaIndices: MTLBuffer, seaCount: Int, textures: [MTLTexture]
    static let format = MTLPixelFormat.bgra8Unorm, samples = 4

    init() throws {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue(), let lib = d.makeDefaultLibrary() else { throw CocoaError(.featureUnsupported) }
        device = d; queue = q; world = Atlas.world
        func pipe(_ v: String, _ f: String, blend: Bool) throws -> MTLRenderPipelineState {
            let p = MTLRenderPipelineDescriptor(); p.vertexFunction = lib.makeFunction(name: v); p.fragmentFunction = lib.makeFunction(name: f); p.rasterSampleCount = Self.samples
            p.depthAttachmentPixelFormat = .depth32Float; let c = p.colorAttachments[0]!; c.pixelFormat = Self.format
            if blend { c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .sourceAlpha; c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha }
            return try d.makeRenderPipelineState(descriptor: p)
        }
        land = try pipe("landVertex", "landFragment", blend: false); sea = try pipe("seaVertex", "landFragment", blend: false); sky = try pipe("skyVertex", "skyFragment", blend: false)
        line = try pipe("lineVertex", "lineFragment", blend: true); hop = try pipe("hopVertex", "hopFragment", blend: true); dot = try pipe("dotVertex", "dotFragment", blend: true)
        func depth(_ write: Bool) -> MTLDepthStencilState { let s = MTLDepthStencilDescriptor(); s.depthCompareFunction = .lessEqual; s.isDepthWriteEnabled = write; return d.makeDepthStencilState(descriptor: s)! }
        deep = depth(true); over = depth(false)
        let w = Atlas.world
        func part(_ at: Int, _ n: Int) -> MTLBuffer { w.bin.withUnsafeBytes { d.makeBuffer(bytes: $0.baseAddress! + at, length: n, options: .storageModeShared)! } }
        vertices = part(w.vertexAt, w.vertexCount * 6); indices = part(w.indexAt, w.indexCount * 4); edges = part(w.segmentAt, (w.coast + w.borders + w.inner) * 8)
        let nx = 144, ny = 72; var sv: [SIMD2<Float>] = [], si: [UInt32] = []
        for y in 0...ny { for x in 0...nx { sv.append([(Float(x) / Float(nx) * 2 - 1) * .pi, (Float(y) / Float(ny) - 0.5) * .pi]) } }
        for y in 0..<ny { for x in 0..<nx { let a = UInt32(y * (nx + 1) + x), b = a + UInt32(nx + 1); si += [a, a + 1, b, b, a + 1, b + 1] } }
        seaVertices = d.makeBuffer(bytes: sv, length: sv.count * 8)!; seaIndices = d.makeBuffer(bytes: si, length: si.count * 4)!; seaCount = si.count
        let loader = MTKTextureLoader(device: d), opts: [MTKTextureLoader.Option: Any] = [.SRGB: false, .generateMipmaps: true, .textureStorageMode: MTLStorageMode.private.rawValue]
        textures = try ["day", "lights", "relief"].map { try loader.newTexture(URL: Bundle.main.url(forResource: $0, withExtension: "jpg")!, options: opts) }
    }

    /// One number per region that tells the graphics chip how to colour it.
    func states(_ b: Book, chosen: Int?) -> MTLBuffer {
        var s = [UInt32](repeating: 0, count: world.regions.count), byCountry = [UInt32](repeating: 0, count: world.countries.count)
        for (i, c) in world.countries.enumerated() {
            var v = UInt32(c.ink & 7) << 4 | UInt32(i) << 16; if let m = b.countries[c.c] { v |= m.scratched ? 1 : 8 }; if b.wish.contains(c.c) { v |= 4 }; if i == chosen { v |= 128 }; byCountry[i] = v
        }
        for (i, r) in world.regions.enumerated() { s[i] = byCountry[r.c] | (b.regions[r.r] != nil ? 2 : 0) }
        return device.makeBuffer(bytes: s, length: s.count * 4, options: .storageModeShared)!
    }

    /// Pixels per map unit.
    static func scale(_ s: GlobeScene, _ size: CGSize) -> Double { Double(min(size.width, size.height)) / 2 * s.radius * s.cam.zoom }

    func encode(_ s: GlobeScene, _ pass: MTLRenderPassDescriptor, _ cmd: MTLCommandBuffer, size: CGSize, px: Double) {
        guard let st = s.states, let e = cmd.makeRenderCommandEncoder(descriptor: pass) else { return }
        defer { e.endEncoding() }
        let k = Self.scale(s, size), rad = Double.pi / 180, w = Double(size.width), h = Double(size.height), f = Camera.ease(s.flat), look = s.look
        var u = U()
        let lon0 = Float(s.cam.lon * rad), lat0 = Float(s.cam.lat * rad), kx = Float(k * 2 / w), ky = Float(k * 2 / h), fw = Float(w), fh = Float(h)
        let sx = Float(s.shift.x * 2), sy = Float(-s.shift.y * 2), one: Float = (f == 0 || f == 1) ? 1 : 0, byRegion: Float = s.regions ? 1 : 0
        u.cam = SIMD4<Float>(lon0, lat0, kx, ky); u.more = SIMD4<Float>(sx, sy, Float(f), Float(s.time)); u.view = SIMD4<Float>(fw, fh, 0, 1)
        u.tilt = SIMD4<Float>(Float(s.tilt.x), Float(s.tilt.y), Float(look.index), byRegion); u.extra = SIMD4<Float>(Float(s.progress), one, 0, Float(s.routes))
        if let a = s.anim { let al = Float(a.lon * rad), ap = Float(a.lat * rad); u.anim = SIMD4<Float>(Float(a.country), al, ap, Float(a.radius)) }
        func send() { e.setVertexBytes(&u, length: MemoryLayout<U>.stride, index: 0); e.setFragmentBytes(&u, length: MemoryLayout<U>.stride, index: 0) }
        // On the flat map the world repeats sideways, so draw it again wherever it would show.
        let turn = 2 * Double.pi, room = w / 2 + Double.pi * k + abs(Double(s.shift.x)) * w
        var wraps: [Double] = [0]
        if f > 0 { wraps = [-turn, 0, turn].filter { (x: Double) -> Bool in f < 1 || abs((x - s.cam.lon * rad) * k) < room } }
        let sky4 = look.sky; e.setCullMode(.none)
        e.setRenderPipelineState(sky); e.setDepthStencilState(over); u.color = SIMD4(sky4.x, sky4.y, sky4.z, Float(px)); send(); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        for (i, t) in textures.enumerated() { e.setFragmentTexture(t, index: i) }
        for x in wraps {
            u.view.z = Float(x); e.setDepthStencilState(deep); u.color.w = Float(px)
            e.setRenderPipelineState(sea); u.extra.z = 0.001; send(); e.setVertexBuffer(seaVertices, offset: 0, index: 1); e.drawIndexedPrimitives(type: .triangle, indexCount: seaCount, indexType: .uint32, indexBuffer: seaIndices, indexBufferOffset: 0)
            e.setRenderPipelineState(land); u.extra.z = 0; send(); e.setVertexBuffer(vertices, offset: 0, index: 1); e.setVertexBuffer(st, offset: 0, index: 2)
            e.drawIndexedPrimitives(type: .triangle, indexCount: world.indexCount, indexType: .uint32, indexBuffer: indices, indexBufferOffset: 0)
            e.setDepthStencilState(over); e.setRenderPipelineState(line); e.setVertexBuffer(edges, offset: 0, index: 1); u.extra.z = -0.0006
            func lines(_ from: Int, _ n: Int, _ c: SIMD4<Float>, _ width: Double) { guard c.w > 0.01, n > 0 else { return }; u.color = c; u.view.w = Float(width * px); send(); e.setVertexBufferOffset(from * 8, index: 1); e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: n) }
            let z = s.cam.zoom, l = look.lines; let from: Double = s.regions ? 1.3 : 5, fade = max(0, min(1, (z - from) / 2.5)); var fine = l.inner; fine.w *= Float(fade)
            lines(innerFrom, world.inner, fine, 0.6); lines(0, world.coast, l.coast, z > 6 ? 0.9 : 0.55); lines(world.coast, world.borders, l.border, z > 6 ? 1.5 : z > 2 ? 1.0 : 0.75)
        }
        func each(_ body: () -> Void) { for x in wraps { u.view.z = Float(x); body() } }
        if !s.hops.isEmpty, s.routes > 0.01, let b = device.makeBuffer(bytes: s.hops, length: s.hops.count * MemoryLayout<Hop>.stride) {
            e.setRenderPipelineState(hop); u.view.w = Float(2.2 * px); u.extra.z = -0.002; e.setVertexBuffer(b, offset: 0, index: 1)
            each { send(); e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: s.hops.count) }
        }
        if !s.drops.isEmpty, let b = device.makeBuffer(bytes: s.drops, length: s.drops.count * MemoryLayout<Drop>.stride) {
            e.setRenderPipelineState(dot); u.color.w = Float(px); u.extra.z = -0.003; e.setVertexBuffer(b, offset: 0, index: 1)
            each { send(); e.drawPrimitives(type: .point, vertexStart: 0, vertexCount: s.drops.count) }
        }
    }
    private var innerFrom: Int { world.coast + world.borders }

    private var spare: (CGSize, MTLTexture, MTLTexture)?, lock = NSLock()
    /// Draws into a texture, for pictures and videos.
    func draw(_ s: GlobeScene, into t: MTLTexture, px: Double) {
        lock.lock(); defer { lock.unlock() }; let size = CGSize(width: t.width, height: t.height)
        if spare?.0 != size {
            func make(_ f: MTLPixelFormat) -> MTLTexture { let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: f, width: t.width, height: t.height, mipmapped: false); d.textureType = .type2DMultisample; d.sampleCount = Self.samples; d.usage = .renderTarget; d.storageMode = .private; return device.makeTexture(descriptor: d)! }
            spare = (size, make(Self.format), make(.depth32Float))
        }
        let p = MTLRenderPassDescriptor(); p.colorAttachments[0].texture = spare!.1; p.colorAttachments[0].resolveTexture = t; p.colorAttachments[0].loadAction = .clear; p.colorAttachments[0].storeAction = .multisampleResolve
        p.depthAttachment.texture = spare!.2; p.depthAttachment.loadAction = .clear; p.depthAttachment.clearDepth = 1; p.depthAttachment.storeAction = .dontCare
        guard let c = queue.makeCommandBuffer() else { return }; encode(s, p, c, size: size, px: px); c.commit(); c.waitUntilCompleted()
    }
    func image(_ s: GlobeScene, size: CGSize, px: Double) -> CGImage? {
        let w = Int(size.width), h = Int(size.height), d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.format, width: w, height: h, mipmapped: false); d.usage = .renderTarget; d.storageMode = .private
        let row = (w * 4 + 255) / 256 * 256
        guard let t = device.makeTexture(descriptor: d), let b = device.makeBuffer(length: row * h, options: .storageModeShared) else { return nil }; draw(s, into: t, px: px)
        guard let c = queue.makeCommandBuffer(), let l = c.makeBlitCommandEncoder() else { return nil }
        l.copy(from: t, sourceSlice: 0, sourceLevel: 0, sourceOrigin: MTLOrigin(), sourceSize: MTLSize(width: w, height: h, depth: 1), to: b, destinationOffset: 0, destinationBytesPerRow: row, destinationBytesPerImage: row * h); l.endEncoding(); c.commit(); c.waitUntilCompleted()
        guard let p = CGDataProvider(data: Data(bytes: b.contents(), count: row * h) as CFData) else { return nil }
        return CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: row, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue), provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
