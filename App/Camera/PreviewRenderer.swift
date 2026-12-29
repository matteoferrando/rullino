import MetalKit
import SwiftUI
import CoreVideo

/// Disegna il mirino: ogni fotogramma della fotocamera passa dal motore con l'ottica e la pellicola scelte.
final class PreviewRenderer: NSObject, MTKViewDelegate {
    let engine: FilmEngine

    private let lock = NSLock()
    private var latest: CVPixelBuffer?
    /// Il campo del fotogramma in `latest`: arriva insieme a lui, così lo zoom non fa mai saltare il mirino.
    private var latestTan: Double?
    private var staticTexture: MTLTexture?
    private var setup: ShotSetup?
    private var tanHalfLong: Double = 17.31 / 26

    init(engine: FilmEngine) {
        self.engine = engine
    }

    /// Quante volte al secondo si ridisegna il mirino: meno quando il telefono scalda o risparmia batteria.
    var frameRate: Int {
        get { lock.lock(); defer { lock.unlock() }; return rate }
        set { lock.lock(); rate = newValue; lock.unlock() }
    }
    private var rate = 30

    /// Dalla coda video.
    func push(_ pixelBuffer: CVPixelBuffer, tan: Double? = nil) {
        lock.lock()
        latest = pixelBuffer
        latestTan = tan
        lock.unlock()
    }

    /// Immagine fissa al posto della fotocamera (simulatore).
    func setStill(_ image: CGImage?) {
        let tex = image.flatMap { engine.texture(from: $0) }
        lock.lock()
        staticTexture = tex
        lock.unlock()
    }

    func update(setup: ShotSetup, tanHalfLong: Double) {
        lock.lock()
        self.setup = setup
        self.tanHalfLong = tanHalfLong
        lock.unlock()
    }

    func mtkView(_ view: MTKView, drawableSizeWillChange size: CGSize) {}

    func draw(in view: MTKView) {
        lock.lock()
        let pb = latest
        let still = staticTexture
        let setup = self.setup
        let tan = pb != nil ? (latestTan ?? tanHalfLong) : tanHalfLong
        let rate = self.rate
        lock.unlock()
        if view.preferredFramesPerSecond != rate { view.preferredFramesPerSecond = rate }

        guard let setup, let drawable = view.currentDrawable,
              drawable.texture.width > 8, drawable.texture.height > 8,
              let cb = engine.commandQueue.makeCommandBuffer() else { return }

        var source: MTLTexture?
        var keep: AnyObject?
        if let pb, let t = engine.texture(from: pb) {
            source = t.texture
            keep = t.keepAlive
        } else {
            source = still
        }
        guard let source else { return }

        let info = SourceInfo(width: source.width, height: source.height, tanHalfLong: tan)
        let recipe = RecipeBuilder.build(setup, source: info, portrait: true)
        do {
            try engine.render(source: source, recipe: recipe, into: drawable.texture, slot: "mirino", commandBuffer: cb)
        } catch {
            return
        }
        let held = keep
        cb.addCompletedHandler { _ in _ = held }
        cb.present(drawable)
        cb.commit()
    }
}

/// Il vetro del mirino.
struct FinderSurface: UIViewRepresentable {
    let renderer: PreviewRenderer

    func makeUIView(context: Context) -> MTKView {
        let v = MTKView(frame: .zero, device: renderer.engine.device)
        v.colorPixelFormat = .bgra8Unorm
        v.framebufferOnly = true
        v.isPaused = false
        v.enableSetNeedsDisplay = false
        v.preferredFramesPerSecond = 30
        v.delegate = renderer
        v.isOpaque = true
        v.backgroundColor = .black
        // il mirino non ha bisogno di tutti i pixel dello schermo: così resta fluido
        v.contentScaleFactor = min(UIScreen.main.scale, 2)
        return v
    }

    func updateUIView(_ view: MTKView, context: Context) {}
}
