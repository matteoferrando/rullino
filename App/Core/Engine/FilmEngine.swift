import Foundation
import Metal
import CoreGraphics
import CoreVideo
import simd

public enum EngineError: Error, CustomStringConvertible {
    case noDevice
    case shader(String)
    case texture

    public var description: String {
        switch self {
        case .noDevice: return "Metal non è disponibile su questo dispositivo."
        case .shader(let m): return "Errore negli shader: \(m)"
        case .texture: return "Impossibile creare una texture."
        }
    }
}

extension EngineError: LocalizedError {
    public var errorDescription: String? { description }
}

/// Motore di resa: prende un fotogramma (video o foto) e una `Recipe` e produce
/// l'immagine come la registrerebbe la pellicola.
///
/// Un'istanza non è thread-safe: usare un motore per l'anteprima e uno per gli scatti.
public final class FilmEngine {
    public let device: MTLDevice
    public let commandQueue: MTLCommandQueue

    private let library: MTLLibrary
    private var pipelines: [String: MTLRenderPipelineState] = [:]
    private let samplerLinear: MTLSamplerState
    private let samplerRepeat: MTLSamplerState
    private let grainTexture: MTLTexture
    private let lutTexture: MTLTexture
    private var lutKey: Int?
    /// Mascherature: una sola cella neutra quando non ce ne sono.
    private let plainMask: MTLTexture
    private var maskTexture: MTLTexture?
    private var maskKey: PrintMask?
    private var textureCache: CVMetalTextureCache?
    private var targets: [String: Targets] = [:]

    private static let hdr = MTLPixelFormat.rgba16Float
    private static let grainSize = 512
    private static let grainSigma: Float = 36.0 / 255.0

    // Devono rispecchiare le struct Metal in Shaders.swift.
    private struct LensU { var crop, aspectFlip, optics, soft, gain, grad, gradGeom, aid, aidGeom, source, win: SIMD4<Float> }
    private struct VecU { var p: SIMD4<Float> }
    private struct VecU2 { var p, q: SIMD4<Float> }
    private struct FilmU {
        var mix, halo, pre0, pre1, pre2, latUnder, latOver, grain, seed, misc: SIMD4<Float>
        var leakA0, leakB0, leakA1, leakB1, star, win: SIMD4<Float>
    }

    private final class Targets {
        var scene: MTLTexture?
        var softA: MTLTexture?, softB: MTLTexture?
        var haloA: MTLTexture?, haloB: MTLTexture?
        var star: MTLTexture?
    }

    public init(device: MTLDevice? = nil) throws {
        guard let dev = device ?? MTLCreateSystemDefaultDevice(), let q = dev.makeCommandQueue() else {
            throw EngineError.noDevice
        }
        self.device = dev
        self.commandQueue = q
        do {
            library = try dev.makeLibrary(source: Shaders.source, options: nil)
        } catch {
            throw EngineError.shader(String(describing: error))
        }

        let sd = MTLSamplerDescriptor()
        sd.minFilter = .linear; sd.magFilter = .linear; sd.mipFilter = .linear
        sd.sAddressMode = .clampToEdge; sd.tAddressMode = .clampToEdge; sd.rAddressMode = .clampToEdge
        let rd = MTLSamplerDescriptor()
        rd.minFilter = .linear; rd.magFilter = .linear
        rd.sAddressMode = .repeat; rd.tAddressMode = .repeat
        guard let s1 = dev.makeSamplerState(descriptor: sd), let s2 = dev.makeSamplerState(descriptor: rd) else {
            throw EngineError.texture
        }
        samplerLinear = s1
        samplerRepeat = s2

        // grana: sempre la stessa texture, cambia solo lo scostamento a ogni scatto
        let gs = Self.grainSize
        let gd = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: gs, height: gs, mipmapped: false)
        gd.usage = .shaderRead
        guard let gt = dev.makeTexture(descriptor: gd) else { throw EngineError.texture }
        let grain = Self.makeGrain(size: gs)
        grain.withUnsafeBytes { p in
            gt.replace(region: MTLRegionMake2D(0, 0, gs, gs), mipmapLevel: 0, withBytes: p.baseAddress!, bytesPerRow: gs * 4)
        }
        grainTexture = gt

        let n = FilmModel.lutSize
        let ld = MTLTextureDescriptor()
        ld.textureType = .type3D
        ld.pixelFormat = .rgba8Unorm
        ld.width = n; ld.height = n; ld.depth = n
        ld.usage = .shaderRead
        guard let lt = dev.makeTexture(descriptor: ld) else { throw EngineError.texture }
        lutTexture = lt
        guard let pm = Self.maskTexture(PrintMask(w: 1, h: 1), device: dev) else { throw EngineError.texture }
        plainMask = pm
        CVMetalTextureCacheCreate(nil, nil, dev, nil, &textureCache)
        setLook(FilmLook())
    }

    // MARK: - Risorse

    /// Rumore gaussiano indipendente sui quattro canali, appena ammorbidito per dare "grumi".
    private static func makeGrain(size w: Int) -> [UInt8] {
        let count = w * w * 4
        var raw = [Float](repeating: 0, count: count)
        var state: UInt64 = 0x2F6E2B1D5A7C93E1
        func rnd() -> Float {
            state ^= state << 13; state ^= state >> 7; state ^= state << 17
            return (Float(state >> 40) + 0.5) / Float(1 << 24)
        }
        var i = 0
        while i < count {
            let u = rnd(), v = rnd()
            let m = (-2 * log(u)).squareRoot()
            raw[i] = m * cos(2 * .pi * v)
            raw[i + 1] = m * sin(2 * .pi * v)
            i += 2
        }
        var out = [UInt8](repeating: 128, count: count)
        let side: Float = 0.18
        let k = 1 / (1 + 4 * side * side).squareRoot()
        for y in 0..<w {
            let yu = ((y + w - 1) % w) * w, yd = ((y + 1) % w) * w, yc = y * w
            for x in 0..<w {
                let xl = (x + w - 1) % w, xr = (x + 1) % w
                for c in 0..<4 {
                    let v = (raw[(yc + x) * 4 + c]
                             + side * (raw[(yc + xl) * 4 + c] + raw[(yc + xr) * 4 + c]
                                       + raw[(yu + x) * 4 + c] + raw[(yd + x) * 4 + c])) * k
                    out[(yc + x) * 4 + c] = UInt8(max(0, min(255, (128 + v * 36).rounded())))
                }
            }
        }
        return out
    }

    private func pipeline(_ fragment: String, format: MTLPixelFormat) throws -> MTLRenderPipelineState {
        let key = "\(fragment)-\(format.rawValue)"
        if let p = pipelines[key] { return p }
        let d = MTLRenderPipelineDescriptor()
        d.vertexFunction = library.makeFunction(name: "vs_full")
        d.fragmentFunction = library.makeFunction(name: fragment)
        d.colorAttachments[0].pixelFormat = format
        let p = try device.makeRenderPipelineState(descriptor: d)
        pipelines[key] = p
        return p
    }

    private func ensure(_ tex: inout MTLTexture?, _ w: Int, _ h: Int, mip: Bool) {
        let w = max(1, w), h = max(1, h)
        if let t = tex, t.width == w, t.height == h, (t.mipmapLevelCount > 1) == mip { return }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: Self.hdr, width: w, height: h, mipmapped: mip)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .private
        tex = device.makeTexture(descriptor: d)
    }

    /// Carica la resa: rigenera la LUT solo se i parametri che la determinano sono cambiati.
    public func setLook(_ look: FilmLook) {
        let key = look.lutKey
        if key == lutKey { return }
        let n = FilmModel.lutSize
        let data = FilmModel.buildLUT(look)
        data.withUnsafeBytes { p in
            lutTexture.replace(region: MTLRegionMake3D(0, 0, 0, n, n, n), mipmapLevel: 0, slice: 0,
                               withBytes: p.baseAddress!, bytesPerRow: n * 4, bytesPerImage: n * n * 4)
        }
        lutKey = key
    }

    private static func maskTexture(_ mask: PrintMask, device: MTLDevice) -> MTLTexture? {
        guard mask.isValid else { return nil }
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .r8Unorm, width: mask.w, height: mask.h, mipmapped: false)
        d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        [UInt8](mask.cells).withUnsafeBytes { p in
            t.replace(region: MTLRegionMake2D(0, 0, mask.w, mask.h), mipmapLevel: 0, withBytes: p.baseAddress!, bytesPerRow: mask.w)
        }
        return t
    }

    /// La texture delle mascherature di questa ricetta: si rifà solo quando cambiano.
    private func mask(for r: Recipe) -> (texture: MTLTexture, reach: Float) {
        guard let m = r.mask, !m.isNeutral else { return (plainMask, 0) }
        if m != maskKey || maskTexture == nil {
            maskTexture = Self.maskTexture(m, device: device)
            maskKey = m
        }
        guard let t = maskTexture else { return (plainMask, 0) }
        return (t, Float(PrintMask.reach))
    }

    /// Libera i buffer intermedi di uno slot (dopo uno scatto ad alta risoluzione).
    public func releaseTargets(slot: String) { targets[slot] = nil }

    // MARK: - Sorgenti

    /// Texture (lettura lineare) da un fotogramma video BGRA. Tenere vivo `keepAlive` finché la GPU non ha finito.
    public func texture(from pixelBuffer: CVPixelBuffer) -> (texture: MTLTexture, keepAlive: AnyObject)? {
        guard let cache = textureCache else { return nil }
        var cv: CVMetalTexture?
        let w = CVPixelBufferGetWidth(pixelBuffer), h = CVPixelBufferGetHeight(pixelBuffer)
        CVMetalTextureCacheCreateTextureFromImage(nil, cache, pixelBuffer, nil, .bgra8Unorm_srgb, w, h, 0, &cv)
        guard let cv, let t = CVMetalTextureGetTexture(cv) else { return nil }
        return (t, cv)
    }

    /// Un'immagine che porta luce oltre il bianco: sedici bit in virgola mobile.
    /// Con uno scatto che porta la luce oltre il bianco, le alte luci si riaprono «a stima» solo fino a qui: sopra, la luce è quella vera.
    public static let wideKnee: Float = 0.6

    public static func isWide(_ image: CGImage) -> Bool {
        image.bitsPerComponent == 16 && image.bitmapInfo.contains(.floatComponents)
    }

    /// Texture in virgola mobile da un'immagine che porta luce oltre il bianco: i valori restano quelli, lineari.
    private func wideTexture(from image: CGImage, width w: Int, height h: Int) -> MTLTexture? {
        let info = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.floatComponents.rawValue | CGBitmapInfo.byteOrder16Little.rawValue
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.extendedLinearSRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 16, bytesPerRow: w * 8, space: space, bitmapInfo: info),
              let data = ctx.data else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba16Float, width: w, height: h, mipmapped: false)
        d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: ctx.bytesPerRow)
        return t
    }

    /// Texture (lettura lineare) da un'immagine: sRGB a 8 bit, oppure in virgola mobile se porta luce oltre il bianco.
    /// - Parameter maxLong: se l'immagine è più grande, la texture si fa di questa misura sul lato lungo.
    public func texture(from image: CGImage, maxLong: Int? = nil) -> MTLTexture? {
        let k = maxLong.map { min(1, Double($0) / Double(max(image.width, image.height, 1))) } ?? 1
        let w = max(1, Int((Double(image.width) * k).rounded())), h = max(1, Int((Double(image.height) * k).rounded()))
        if Self.isWide(image), let wide = wideTexture(from: image, width: w, height: h) { return wide }
        guard w > 0, h > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let data = ctx.data else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm_srgb, width: w, height: h, mipmapped: false)
        d.usage = .shaderRead
        guard let t = device.makeTexture(descriptor: d) else { return nil }
        t.replace(region: MTLRegionMake2D(0, 0, w, h), mipmapLevel: 0, withBytes: data, bytesPerRow: ctx.bytesPerRow)
        return t
    }

    // MARK: - Resa

    private func pass(_ cb: MTLCommandBuffer, to target: MTLTexture, pipeline: MTLRenderPipelineState,
                      _ body: (MTLRenderCommandEncoder) -> Void) {
        let rp = MTLRenderPassDescriptor()
        rp.colorAttachments[0].texture = target
        rp.colorAttachments[0].loadAction = .dontCare
        rp.colorAttachments[0].storeAction = .store
        guard let enc = cb.makeRenderCommandEncoder(descriptor: rp) else { return }
        enc.setRenderPipelineState(pipeline)
        enc.setFragmentSamplerState(samplerLinear, index: 0)
        enc.setFragmentSamplerState(samplerRepeat, index: 1)
        body(enc)
        enc.drawPrimitives(type: .triangle, vertexStart: 0, vertexCount: 3)
        enc.endEncoding()
    }

    /// Buffer sfocato: riduzione di scala più gaussiana separabile. `sigmaFrac` è la sigma come frazione del lato lungo.
    private func blurChain(_ cb: MTLCommandBuffer, scene: MTLTexture, a: inout MTLTexture?, b: inout MTLTexture?,
                           sigmaFrac: Float, threshold: Float, mip: Bool) throws {
        let long = Float(max(scene.width, scene.height))
        let bufLong = max(24, min(2 / max(sigmaFrac, 1e-4), long, 1024))
        let k = bufLong / long
        let bw = max(8, Int((Float(scene.width) * k).rounded())), bh = max(8, Int((Float(scene.height) * k).rounded()))
        ensure(&a, bw, bh, mip: mip)
        ensure(&b, bw, bh, mip: false)
        guard let ta = a, let tb = b else { throw EngineError.texture }
        var du = VecU(p: [threshold, 1, 0, 0])
        pass(cb, to: ta, pipeline: try pipeline("fs_down", format: Self.hdr)) { e in
            e.setFragmentTexture(scene, index: 0)
            e.setFragmentBytes(&du, length: MemoryLayout<VecU>.stride, index: 0)
        }
        let sigma = max(sigmaFrac * bufLong, 0.5)
        let passes = sigma > 2.6 ? 2 : 1
        let sg = sigma / Float(passes).squareRoot()
        let step = max(1, sg / 2)
        let blur = try pipeline("fs_blur", format: Self.hdr)
        for _ in 0..<passes {
            var hu = VecU(p: [step / Float(bw), 0, sg / step, 0])
            pass(cb, to: tb, pipeline: blur) { e in
                e.setFragmentTexture(ta, index: 0)
                e.setFragmentBytes(&hu, length: MemoryLayout<VecU>.stride, index: 0)
            }
            var vu = VecU(p: [0, step / Float(bh), sg / step, 0])
            pass(cb, to: ta, pipeline: blur) { e in
                e.setFragmentTexture(tb, index: 0)
                e.setFragmentBytes(&vu, length: MemoryLayout<VecU>.stride, index: 0)
            }
        }
        if mip, let blit = cb.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: ta)
            blit.endEncoding()
        }
    }

    /// Resa completa: sorgente → ottica → pellicola → `target`.
    /// - Parameter slot: nome del gruppo di buffer intermedi da riusare ("preview", "capture"…).
    public func render(source: MTLTexture, recipe r: Recipe, into target: MTLTexture, slot: String = "preview",
                       commandBuffer cb: MTLCommandBuffer) throws {
        setLook(r.look)
        let w = target.width, h = target.height
        let t = targets[slot] ?? Targets()
        targets[slot] = t
        ensure(&t.scene, w, h, mip: true)
        guard let scene = t.scene else { throw EngineError.texture }

        // ristampa di una parte del negativo: quanto misurerebbe in pixel il fotogramma intero a questo ingrandimento
        let win = SIMD4<Float>(r.window.x, r.window.y, min(max(r.window.z, 0.01), 1), min(max(r.window.w, 0.01), 1))
        let fullW = Float(w) / win.z, fullH = Float(h) / win.w
        let fullLong = max(fullW, fullH)
        // le sfocature sono frazioni del fotogramma intero: sul foglio crescono con l'ingrandimento
        let enlarge = fullLong / Float(max(w, h))

        // 1 · ottica
        let halfDiagPx = (fullW * fullW + fullH * fullH).squareRoot() / 2
        let blurPx = ((r.softBase * r.softBase + r.viewBlur * r.viewBlur).squareRoot() + r.softCorner) * halfDiagPx
        let swirlPx = r.swirl * halfDiagPx
        let reach = max(blurPx, swirlPx)
        let taps: Float = reach < 0.45 ? 1 : (reach < 1.5 ? 6 : (reach < 4 ? 12 : (reach < 9 ? 20 : 32)))
        var lu = LensU(crop: r.crop,
                       aspectFlip: [r.aspect.x, r.aspect.y, r.flip.x, r.flip.y],
                       optics: [r.distort, r.ca, r.swirl, r.vignette],
                       soft: [r.softBase, r.softCorner, taps, r.expand],
                       gain: [r.gain.x, r.gain.y, r.gain.z, 1],
                       grad: [r.gradRGB.x, r.gradRGB.y, r.gradRGB.z, r.gradAmount],
                       gradGeom: [r.gradUp.x, r.gradUp.y, r.gradSoft, 0],
                       aid: [r.aidKind, r.aidOffset, r.viewBlur, 0],
                       aidGeom: [r.aidSize.x, r.aidSize.y, r.aidTurn.x, r.aidTurn.y],
                       // uno scatto in virgola mobile porta già la luce delle sue alte luci: lì non c'è da indovinarla
                       source: [max(r.sourceGain, 0.01), source.pixelFormat == .rgba16Float ? Self.wideKnee : 1, 0, 0],
                       win: win)
        pass(cb, to: scene, pipeline: try pipeline("fs_lens", format: Self.hdr)) { e in
            e.setFragmentTexture(source, index: 0)
            e.setFragmentBytes(&lu, length: MemoryLayout<LensU>.stride, index: 0)
        }
        if let blit = cb.makeBlitCommandEncoder() {
            blit.generateMipmaps(for: scene)
            blit.endEncoding()
        }

        // 2 · buffer sfocati per diffusione e alone
        try blurChain(cb, scene: scene, a: &t.softA, b: &t.softB, sigmaFrac: r.softSigma * enlarge, threshold: -1, mip: true)
        try blurChain(cb, scene: scene, a: &t.haloA, b: &t.haloB, sigmaFrac: r.haloSigma * enlarge, threshold: r.haloThreshold, mip: false)
        guard let soft = t.softA, let halo = t.haloA else { throw EngineError.texture }

        // 2b · raggi del cross screen
        var starTex = halo
        if r.starRays >= 2 {
            let long = Float(max(w, h))
            let k = min(1, 900 / long)
            ensure(&t.star, Int(Float(w) * k), Int(Float(h) * k), mip: false)
            if let st = t.star {
                var su = VecU2(p: [r.starThreshold, r.starLength * enlarge, Float(r.starRays / 2), r.starAngle],
                               q: [long / Float(w), long / Float(h), max(0, log2(1 / k)) + 0.7, r.starStrength * 5])
                pass(cb, to: st, pipeline: try pipeline("fs_star", format: Self.hdr)) { e in
                    e.setFragmentTexture(scene, index: 0)
                    e.setFragmentBytes(&su, length: MemoryLayout<VecU2>.stride, index: 0)
                }
                starTex = st
            }
        }

        // 3 · pellicola. La grana ha una dimensione fisica: si converte in pixel dell'immagine corrente.
        var pitch = r.grainSizeFrac * fullLong
        var amount = r.grainAmount / Self.grainSigma
        if pitch < 1 {
            amount *= max(pitch, 0.35)
            pitch = 1
        } else {
            amount *= 1 + 0.45 * min(pitch - 1, 1.2)
        }
        let masking = mask(for: r)
        var fu = FilmU(mix: [r.mist, r.veil, 1, r.bypass ? 1 : 0],
                       halo: [r.haloColor.x, r.haloColor.y, r.haloColor.z, r.haloStrength],
                       pre0: SIMD4(r.preMix[0], 0), pre1: SIMD4(r.preMix[1], 0), pre2: SIMD4(r.preMix[2], 0),
                       latUnder: SIMD4(r.latUnder, 0), latOver: SIMD4(r.latOver, 0),
                       grain: [amount, pitch, r.grainChroma, r.grainCoarse],
                       seed: r.seed,
                       misc: [r.norm, masking.reach, 0, 0],
                       leakA0: r.leakA[0], leakB0: r.leakB[0], leakA1: r.leakA[1], leakB1: r.leakB[1],
                       star: [r.starRays >= 2 ? 1 : 0, 0, 0, 0],
                       win: win)
        pass(cb, to: target, pipeline: try pipeline("fs_film", format: target.pixelFormat)) { e in
            e.setFragmentTexture(scene, index: 0)
            e.setFragmentTexture(soft, index: 1)
            e.setFragmentTexture(halo, index: 2)
            e.setFragmentTexture(self.lutTexture, index: 3)
            e.setFragmentTexture(self.grainTexture, index: 4)
            e.setFragmentTexture(starTex, index: 5)
            e.setFragmentTexture(masking.texture, index: 6)
            e.setFragmentBytes(&fu, length: MemoryLayout<FilmU>.stride, index: 0)
        }
    }

    /// Sviluppa un'immagine fissa alla risoluzione indicata e la restituisce come `CGImage` sRGB.
    public func develop(_ image: CGImage, recipe: Recipe, width: Int, height: Int) throws -> CGImage {
        guard let source = texture(from: image) else { throw EngineError.texture }
        return try develop(texture: source, recipe: recipe, width: width, height: height)
    }

    /// Come sopra, da una texture già pronta: i provini di stampa si rifanno a ogni ritocco, il negativo si carica una volta sola.
    public func develop(texture source: MTLTexture, recipe: Recipe, width: Int, height: Int) throws -> CGImage {
        let d = MTLTextureDescriptor.texture2DDescriptor(pixelFormat: .rgba8Unorm, width: width, height: height, mipmapped: false)
        d.usage = [.renderTarget, .shaderRead]
        d.storageMode = .shared
        guard let out = device.makeTexture(descriptor: d), let cb = commandQueue.makeCommandBuffer() else {
            throw EngineError.texture
        }
        try render(source: source, recipe: recipe, into: out, slot: "capture", commandBuffer: cb)
        cb.commit()
        cb.waitUntilCompleted()
        releaseTargets(slot: "capture")
        if let err = cb.error { throw EngineError.shader(String(describing: err)) }

        let rowBytes = width * 4
        var bytes = [UInt8](repeating: 0, count: rowBytes * height)
        bytes.withUnsafeMutableBytes { p in
            out.getBytes(p.baseAddress!, bytesPerRow: rowBytes, from: MTLRegionMake2D(0, 0, width, height), mipmapLevel: 0)
        }
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let provider = CGDataProvider(data: Data(bytes) as CFData),
              let cg = CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: rowBytes,
                               space: space, bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { throw EngineError.texture }
        return cg
    }
}
