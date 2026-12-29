import CoreGraphics
import CoreImage
import Vision

/// La profondità di campo dell'ottica scelta. Il telefono ha un sensore minuscolo e tiene quasi tutto a fuoco;
/// un 50 mm a f/1,4 sul 24×36 no. Qui si trova il soggetto e si sfoca quello che gli sta dietro,
/// di quanto lo sfocherebbe davvero quell'ottica a quel diaframma su quel formato.
enum Defocus {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// Diametro del cerchio di sfocatura dello sfondo lontano, in rapporto al lato lungo del fotogramma.
    /// Soggetto a mezza figura (il lato lungo copre circa 1,3 m): ingrandimento m = lato lungo / 1300,
    /// cerchio di un punto all'infinito = f · m / N, cioè f / (1300 · N) del lato lungo.
    static func strength(focal: Double, aperture: Double) -> Double {
        let wanted = focal / (1300 * max(aperture, 0.7))
        // quello che il telefono sfoca già per conto suo
        let phone = 0.003
        return min(max(0, wanted * wanted - phone * phone).squareRoot(), 0.034)
    }

    /// - Parameter over: la parte dell'immagine che finirà nel fotogramma (centro e semilati, 0…1).
    static func apply(to image: CGImage, lens: Lens, format: FilmFormat, aperture: Double, over: [Float]) async -> CGImage {
        let amount = strength(focal: lens.focal, aperture: aperture)
        // sotto questa soglia la differenza non si vede: si lascia stare lo scatto
        guard amount > 0.006 else { return image }
        let frameLong = Double(max(image.width, image.height)) * Double(over.count == 4 ? max(over[2], over[3]) * 2 : 1)
        let radius = amount * frameLong / 2
        return await Task.detached(priority: .userInitiated) { blur(image, radius: radius) ?? image }.value
    }

    /// Dove sta il soggetto: copertura del fotogramma e bordo inferiore (0 = in alto, 1 = in basso).
    private struct Subject {
        var coverage: Double
        var bottom: Double
        var cut: Bool
    }

    private static func measure(_ mask: CIImage) -> Subject? {
        let n = 64
        let small = mask.transformed(by: CGAffineTransform(scaleX: CGFloat(n) / mask.extent.width, y: CGFloat(n) / mask.extent.height))
        var bytes = [UInt8](repeating: 0, count: n * n * 4)
        context.render(small, toBitmap: &bytes, rowBytes: n * 4, bounds: CGRect(x: 0, y: 0, width: n, height: n),
                       format: .RGBA8, colorSpace: nil)
        var count = 0, lowest = -1
        // la prima riga della bitmap è quella in alto
        for y in 0..<n {
            for x in 0..<n where bytes[(y * n + x) * 4] > 127 {
                count += 1
                lowest = max(lowest, y)
            }
        }
        guard count > 0 else { return nil }
        return Subject(coverage: Double(count) / Double(n * n), bottom: Double(lowest + 1) / Double(n), cut: lowest >= n - 2)
    }

    private static func blur(_ cg: CGImage, radius: Double) -> CGImage? {
        let handler = VNImageRequestHandler(cgImage: cg, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        do { try handler.perform([request]) } catch { return nil }
        guard let found = request.results?.first, !found.allInstances.isEmpty,
              let buffer = try? found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler) else { return nil }

        let image = CIImage(cgImage: cg)
        let extent = image.extent
        var mask = CIImage(cvPixelBuffer: buffer)
        if mask.extent.size != extent.size {
            mask = mask.transformed(by: CGAffineTransform(scaleX: extent.width / mask.extent.width, y: extent.height / mask.extent.height))
        }
        // niente soggetto, o un soggetto che riempie tutto: non c'è uno sfondo da staccare
        guard let subject = measure(mask), subject.coverage > 0.02, subject.coverage < 0.8 else { return nil }

        // la sfocatura si calcola in piccolo: è morbida, non serve di più
        let scale = min(1, 1500 / max(extent.width, extent.height))
        let down = CGAffineTransform(scaleX: scale, y: scale)
        let smallImage = image.transformed(by: down)
        let smallExtent = smallImage.extent
        let smallMask = mask.transformed(by: down)
        let r = max(1.5, radius * Double(scale))

        // lo sfondo senza il soggetto: così, sfocandolo, il soggetto non ci sbava dentro
        let wide = smallMask.applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: max(2, r * 0.18)])
        let hole = CIImage.empty().cropped(to: smallExtent)
        let backdrop = hole.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: smallImage, kCIInputMaskImageKey: wide])
            .cropped(to: smallExtent)
        func soft(_ radius: Double) -> CIImage {
            // dove il soggetto è stato tolto resta trasparente: dividendo per l'alfa lo sfondo si richiude sotto di lui
            let disc = backdrop.clampedToExtent().applyingFilter("CIDiscBlur", parameters: [kCIInputRadiusKey: radius]).cropped(to: smallExtent)
            let fill = smallImage.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: radius * 1.5]).cropped(to: smallExtent)
            return disc.unpremultiplyingAlpha().settingAlphaOne(in: smallExtent).applyingFilter("CIBlendWithAlphaMask", parameters: [
                kCIInputBackgroundImageKey: fill, kCIInputMaskImageKey: disc]).cropped(to: smallExtent)
        }
        let far = soft(r), near = soft(r * 0.5)

        // il terreno ai piedi del soggetto è alla sua stessa distanza: lì si resta nitidi, e la sfocatura cresce salendo
        let h = smallExtent.height
        let foot = (1 - subject.bottom) * h
        let span = h * (subject.cut ? 0.10 : 0.34)
        func ramp(from y0: CGFloat, to y1: CGFloat) -> CIImage {
            CIFilter(name: "CILinearGradient", parameters: [
                "inputPoint0": CIVector(x: 0, y: y0), "inputPoint1": CIVector(x: 0, y: y1),
                "inputColor0": CIColor.black, "inputColor1": CIColor.white,
            ])!.outputImage!.cropped(to: smallExtent)
        }
        let half = ramp(from: foot, to: foot + span * 0.5)
        let full = ramp(from: foot + span * 0.5, to: foot + span)
        // davanti al soggetto (sotto i suoi piedi) si sfoca di meno, e più in fretta
        let front = ramp(from: foot, to: foot - h * 0.30)
        var ground = near.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: smallImage, kCIInputMaskImageKey: half])
        ground = far.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: ground, kCIInputMaskImageKey: full])
        if !subject.cut {
            ground = near.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: ground, kCIInputMaskImageKey: front])
        }

        // di nuovo in grande, e il soggetto nitido sopra, col bordo appena ammorbidito
        let up = CGAffineTransform(scaleX: extent.width / smallExtent.width, y: extent.height / smallExtent.height)
        let behind = ground.clampedToExtent().transformed(by: up).cropped(to: extent)
        let edge = mask.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(1.2, radius * 0.05)]).cropped(to: extent)
        let out = image.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: behind, kCIInputMaskImageKey: edge])
        return context.createCGImage(out, from: extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    }
}
