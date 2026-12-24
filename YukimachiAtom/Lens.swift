import AppKit
import MetalKit

/// 実験室のレンズ。粒を光として描き、にじませて仕上げる（GPU）
final class Lens {
    static let shared = Lens()
    enum Kind: Int { case orb, nucleon, membrane, ellipse, beam, glyph, wave, burst, quark, string, arc, dash, cloud, photon, tether, hand }
    struct Inst {
        var place, rot, tint, a: SIMD4<Float>
        /// half は四角の半分の大きさ。turn はその傾き
        init(_ k: Kind, _ p: Vec, half: Vec, turn: Double = 0, tint: SIMD3<Float>, alpha: Double = 1, a: (Double, Double, Double, Double) = (0, 0, 0, 0), seed: Double = 0) {
            place = [Float(p.x), Float(p.y), Float(half.x), Float(half.y)]
            rot = [Float(cos(turn)), Float(sin(turn)), Float(k.rawValue), Float(seed)]
            self.tint = [tint.x, tint.y, tint.z, Float(alpha)]
            self.a = [Float(a.0), Float(a.1), Float(a.2), Float(a.3)]
        }
    }
    struct Uniforms {
        var cam = SIMD4<Float>.zero    // 中心 x, y と、1 単位の長さ（画面の -1...1 で）
        var misc = SIMD4<Float>.zero   // 時刻, 1 単位のピクセル数, 温度（対数）, 背景の濃さ
        var room = SIMD4<Float>.zero   // 部屋の幅, 高さ
    }
    /// 絵文字の升目。元素記号のうしろに、粒の名と電気の数
    static let marks = ["u", "d", "e", "p", "n", "+", "2+", "3+", "4+", "−", "2−", "3−"]

    let device: MTLDevice, queue: MTLCommandQueue
    private let back, sprite, last: MTLRenderPipelineState, glyphs: MTLTexture
    private var film: MTLTexture?, small: MTLTexture?

    private init() {
        guard let d = MTLCreateSystemDefaultDevice(), let q = d.makeCommandQueue() else { fatalError("この Mac では Metal が使えません") }
        device = d; queue = q
        do {
            let lib = try d.makeLibrary(source: Shader.source, options: nil)
            func pipe(_ v: String, _ f: String, _ format: MTLPixelFormat, blend: Bool) throws -> MTLRenderPipelineState {
                let p = MTLRenderPipelineDescriptor()
                p.vertexFunction = lib.makeFunction(name: v); p.fragmentFunction = lib.makeFunction(name: f)
                let c = p.colorAttachments[0]!
                c.pixelFormat = format
                if blend { c.isBlendingEnabled = true; c.sourceRGBBlendFactor = .one; c.destinationRGBBlendFactor = .oneMinusSourceAlpha; c.sourceAlphaBlendFactor = .one; c.destinationAlphaBlendFactor = .oneMinusSourceAlpha }
                return try d.makeRenderPipelineState(descriptor: p)
            }
            back = try pipe("full", "backFrag", .rgba16Float, blend: false)
            sprite = try pipe("spriteVert", "spriteFrag", .rgba16Float, blend: true)
            last = try pipe("full", "finish", .bgra8Unorm, blend: false)
        } catch { fatalError("レンズの準備に失敗: \(error)") }
        glyphs = Self.letters(d)
    }

    /// 元素記号を、よこ 16 ずつの升目に焼いておく。並べ方は Shader.swift とそろえる
    private static func letters(_ d: MTLDevice) -> MTLTexture {
        let s = 96, rows = 9, w = 16 * s, h = rows * s, all = El.all.map(\.symbol) + marks
        precondition(all.count <= 16 * rows)
        let c = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w, space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue)!
        for (i, t) in all.enumerated() {
            let l = CTLineCreateWithAttributedString(NSAttributedString(string: t, attributes: [.font: NSFont.systemFont(ofSize: 58, weight: .semibold), .foregroundColor: NSColor.white])), b = CTLineGetBoundsWithOptions(l, .useOpticalBounds)
            c.textPosition = CGPoint(x: CGFloat(i % 16 * s) + (CGFloat(s) - b.width) / 2, y: CGFloat((rows - 1 - i / 16) * s + 28))
            CTLineDraw(l, c)
        }
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: w, height: h, mipmapped: false), tex = d.makeTexture(descriptor: t)!
        tex.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: c.data!, bytesPerRow: w)
        return tex
    }

    private func canvas(_ w: Int, _ h: Int, _ old: MTLTexture?) -> MTLTexture? {
        if let old, old.width == w, old.height == h { return old }
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: true)
        t.usage = [.renderTarget, .shaderRead]; t.storageMode = .private
        return device.makeTexture(descriptor: t)
    }
    func render(_ buf: MTLCommandBuffer, _ u: Uniforms, _ list: [Inst], to out: MTLTexture, portrait: Bool = false) {
        let f = canvas(out.width, out.height, portrait ? small : film)
        if portrait { small = f } else { film = f }
        guard let film = f else { return }
        let pass = MTLRenderPassDescriptor()
        pass.colorAttachments[0].texture = film; pass.colorAttachments[0].loadAction = .clear; pass.colorAttachments[0].storeAction = .store
        pass.colorAttachments[0].clearColor = MTLClearColor(red: 0, green: 0, blue: 0, alpha: 1)
        guard let e = buf.makeRenderCommandEncoder(descriptor: pass) else { return }
        var u = u
        e.setVertexBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0); e.setFragmentBytes(&u, length: MemoryLayout<Uniforms>.stride, index: 0)
        e.setFragmentTexture(glyphs, index: 0)
        if u.misc.w > 0 { e.setRenderPipelineState(back); e.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3) }
        if !list.isEmpty, let b = device.makeBuffer(bytes: list, length: list.count * MemoryLayout<Inst>.stride) {
            e.setRenderPipelineState(sprite); e.setVertexBuffer(b, offset: 0, index: 1)
            e.drawPrimitives(type: .triangleStrip, vertexStart: 0, vertexCount: 4, instanceCount: list.count)
        }
        e.endEncoding()
        if let m = buf.makeBlitCommandEncoder() { m.generateMipmaps(for: film); m.endEncoding() }
        let end = MTLRenderPassDescriptor()
        end.colorAttachments[0].texture = out; end.colorAttachments[0].loadAction = .dontCare; end.colorAttachments[0].storeAction = .store
        guard let g = buf.makeRenderCommandEncoder(descriptor: end) else { return }
        var p = SIMD4<Float>(portrait ? 0 : 1, u.misc.x, 0, 0)
        g.setRenderPipelineState(last); g.setFragmentTexture(film, index: 0); g.setFragmentBytes(&p, length: 16, index: 0)
        g.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        g.endEncoding()
    }

    /// 画面の外で焼いて、1枚の絵にする
    func develop(_ u: Uniforms, _ list: [Inst], width: Int, height: Int, portrait: Bool = false) -> CGImage? {
        let t = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .bgra8Unorm, width: width, height: height, mipmapped: false)
        t.usage = [.renderTarget]; t.storageMode = device.hasUnifiedMemory ? .shared : .managed
        guard let tex = device.makeTexture(descriptor: t), let buf = queue.makeCommandBuffer() else { return nil }
        render(buf, u, list, to: tex, portrait: portrait)
        if t.storageMode == .managed, let b = buf.makeBlitCommandEncoder() { b.synchronize(resource: tex); b.endEncoding() }
        buf.commit(); buf.waitUntilCompleted()
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        tex.getBytes(&bytes, bytesPerRow: width * 4, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        guard let p = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: info, provider: p, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }

    // MARK: 標本写真

    private var portraits: [String: CGImage] = [:]
    /// 粒や分子だけを入れた小さな部屋を、写真にする
    func portrait(_ key: String, width: Int = 220, height: Int = 220, cloud: Bool = false, margin: Double = 14, _ fill: (Lab) -> Void) -> CGImage? {
        let key = key + "\(width)x\(height)" + (cloud ? "c" : "")
        if let i = portraits[key] { return i }
        let l = Lab(); l.width = 2000; fill(l); l.rewire()
        var lo = Vec(repeating: .infinity), hi = Vec(repeating: -.infinity)
        for q in l.nodes { lo = pointwiseMin(lo, q.p - q.radius); hi = pointwiseMax(hi, q.p + q.radius) }
        let size = hi - lo + margin * 2, s = min(Double(width) / size.x, Double(height) / size.y), mid = (lo + hi) / 2
        var u = Uniforms()
        u.cam = [Float(mid.x), Float(mid.y), Float(2 * s / Double(width)), Float(2 * s / Double(height))]; u.misc = [7.3, Float(s), 2.4, 0]
        let i = develop(u, Painter.scene(l, clock: 7.3, pixels: s, cloud: cloud, hands: false), width: width, height: height, portrait: true)
        portraits[key] = i
        return i
    }
}
private func pointwiseMin(_ a: Vec, _ b: Vec) -> Vec { [min(a.x, b.x), min(a.y, b.y)] }
private func pointwiseMax(_ a: Vec, _ b: Vec) -> Vec { [max(a.x, b.x), max(a.y, b.y)] }
