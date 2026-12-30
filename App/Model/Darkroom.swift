import CoreGraphics
import ImageIO
import Metal
import Photos
import UIKit
import UniformTypeIdentifiers

/// Uno scatto appena impressionato: la zona utile del fotogramma del telefono e la sua geometria.
struct Exposed {
    var image: CGImage
    var geometry: NegativeGeometry
    /// Le distanze misurate dal telefono per questa zona dello scatto, se le ha misurate.
    var depth: DepthMap? = nil
}

/// Tutto quello che serve per sviluppare e stampare un negativo.
struct PrintJob {
    var image: CGImage
    var geometry: NegativeGeometry
    var setup: ShotSetup
    var frame: Int
    var date: Date
    var aperture: Double
    var shutter: Double
    var ei: Int
    var border: BorderStyle
    var dateStamp: Bool
    var flash = false
    /// Ristampa: la parte del negativo che finisce sul foglio (fotografia dritta). Vuoto = tutto.
    var crop: PrintCrop? = nil
    /// Ristampa: mascherature e bruciature (fotografia dritta). Vuoto = nessuna.
    var mask: PrintMask? = nil

    /// Il ritaglio che conta davvero: niente, se sul foglio c'è tutto il negativo.
    var activeCrop: PrintCrop? {
        guard let crop, !crop.isFull else { return nil }
        return crop.clamped()
    }
}

struct DevelopedPhoto {
    var jpeg: Data
    var thumb: Data
    var width: Int
    var height: Int
}

enum DarkroomError: LocalizedError {
    case unreadable, encode, lostNegative
    var errorDescription: String? {
        switch self {
        case .unreadable: return "Non riesco a leggere lo scatto."
        case .encode: return "Non riesco a salvare la fotografia."
        case .lostNegative: return "Il negativo di questa posa non si trova più."
        }
    }
}

/// La camera oscura. Lavora in due tempi, come quella vera: prima lo scatto diventa un negativo
/// (la luce passata dall'ottica), poi il negativo viene sviluppato e stampato.
actor Darkroom {
    private var engine: FilmEngine?
    /// Il negativo che sta sul banco di ristampa, già pronto per i provini.
    private var bench: (id: UUID, texture: MTLTexture)?
    /// Le tavole di prova già pronte per i campioni del catalogo, per formato e misura.
    private var cards: [String: MTLTexture] = [:]
    /// Lato lungo della fotografia finita, in pixel.
    static let outputLong = 3840.0

    /// Dallo scatto del telefono al negativo: si tiene solo il campo dell'ottica scelta, alla definizione che serve.
    /// - Parameter latitude: si prova a leggere lo scatto con la luce vera delle alte luci (vedi `Latitude`).
    func expose(_ photo: CapturedPhoto, focal: Double, format fmt: FilmFormat, latitude: Bool = false) throws -> Exposed {
        // 1 · dimensioni dello scatto raddrizzato
        var source: CGImageSource?
        var srcW = 0, srcH = 0
        if let data = photo.data {
            guard let s = CGImageSourceCreateWithData(data as CFData, nil),
                  let props = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int
            else { throw DarkroomError.unreadable }
            let orientation = props[kCGImagePropertyOrientation] as? Int ?? 1
            (srcW, srcH) = orientation >= 5 ? (h, w) : (w, h)
            source = s
        } else if let img = photo.image {
            srcW = img.width; srcH = img.height
        } else {
            throw DarkroomError.unreadable
        }

        // 2 · quanta parte dello scatto corrisponde al campo dell'ottica scelta
        let info = SourceInfo(width: srcW, height: srcH, tanHalfLong: photo.tanHalfLong)
        let c = RecipeBuilder.crop(focal: focal, format: fmt, portrait: true, source: info).crop
        let cropLong = max(Double(c.z) * 2 * Double(srcW), Double(c.w) * 2 * Double(srcH))
        let outLong = min(Self.outputLong, max(1600, cropLong)).rounded()
        let outH = Int(outLong)
        let outW = max(16, Int((outLong * fmt.h / fmt.w).rounded()))

        // 3 · decodifica alla scala che serve, non di più
        let image: CGImage
        if let source {
            let scale = min(1, outLong * 1.15 / max(cropLong, 1))
            let maxPixel = Int((Double(max(srcW, srcH)) * scale).rounded(.up))
            var wide: CGImage?
            if latitude, let data = photo.data {
                switch Latitude.decode(data, maxPixel: maxPixel) {
                case .wide(let found, let stops):
                    wide = found
                    Diario.shared.note(String(format: "latitudine: luce fino a %.1f stop oltre il bianco", stops))
                case .plain(let why):
                    Diario.shared.note("latitudine: \(why)")
                }
            }
            if let wide {
                image = wide
            } else {
                let opts: [CFString: Any] = [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: maxPixel,
                    kCGImageSourceShouldCacheImmediately: true,
                ]
                guard let t = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else { throw DarkroomError.unreadable }
                image = t
            }
        } else {
            image = photo.image!
        }

        // 4 · si tiene solo la zona utile, con un margine per sfocature e aberrazioni
        let iw = Double(image.width), ih = Double(image.height)
        let cx = Double(c.x), cy = Double(c.y), hx = Double(c.z), hy = Double(c.w)
        let x0 = max(0, cx - hx * 1.12), x1 = min(1, cx + hx * 1.12)
        let y0 = max(0, cy - hy * 1.12), y1 = min(1, cy + hy * 1.12)
        let rect = CGRect(x: (x0 * iw).rounded(.down), y: (y0 * ih).rounded(.down),
                          width: ((x1 - x0) * iw).rounded(.up), height: ((y1 - y0) * ih).rounded(.up))
        let region = image.cropping(to: rect) ?? image
        let over: [Float] = [Float((cx - x0) / (x1 - x0)), Float((cy - y0) / (y1 - y0)),
                             Float(hx / (x1 - x0)), Float(hy / (y1 - y0))]
        let depth = photo.depth?.cropped(to: CGRect(x: rect.minX / iw, y: rect.minY / ih, width: rect.width / iw, height: rect.height / ih))
        return Exposed(image: region, geometry: NegativeGeometry(srcW: srcW, srcH: srcH, tanHalfLong: photo.tanHalfLong, over: over,
                                                                 outW: outW, outH: outH, rotation: photo.extraRotation,
                                                                 zoom: photo.zoom > 1.001 ? photo.zoom : nil),
                       depth: depth)
    }

    /// Dal negativo alla fotografia: bagno, stampa, cornice.
    func develop(_ job: PrintJob) throws -> DevelopedPhoto {
        let engine = try self.engine ?? FilmEngine()
        self.engine = engine
        let g = job.geometry
        let info = SourceInfo(width: g.srcW, height: g.srcH, tanHalfLong: g.tanHalfLong)
        let over = g.over.count == 4 ? SIMD4<Float>(g.over[0], g.over[1], g.over[2], g.over[3]) : SIMD4<Float>(0.5, 0.5, 0.5, 0.5)
        var recipe = RecipeBuilder.build(job.setup, source: info, portrait: true, cropOverride: over)
        // ritaglio e mascherature sono pensati sulla fotografia dritta: il motore la rende com'è sul negativo
        let back = Self.turnBack(g.rotation)
        recipe.mask = job.mask.flatMap { $0.isNeutral ? nil : $0.rotated(clockwise: back) }
        var width = g.outW, height = g.outH
        let crop = job.activeCrop
        if let crop {
            let e = crop.rotated(clockwise: back)
            recipe.window = [Float(e.x + e.w / 2), Float(e.y + e.h / 2), Float(e.w), Float(e.h)]
            (width, height) = Self.size(of: e, outW: g.outW, outH: g.outH)
        }
        let source = try texture(for: job, engine: engine)
        let developed = try engine.develop(texture: source, recipe: recipe, width: width, height: height)

        // raddrizzamento, datario, cornice
        let upright = Self.rotate(developed, clockwise: g.rotation)
        let finished = FrameDecor.decorate(upright, job: job)

        guard let jpeg = Self.encode(finished, job: job) else { throw DarkroomError.encode }
        // la miniatura dei provini è senza cornice: la striscia la disegna il foglio dei provini.
        // E mostra sempre tutto il negativo: il ritaglio, lì sopra, è un segno a matita.
        var small = job.setup.film.category == .instant ? finished : upright
        if crop != nil {
            var whole = recipe
            whole.window = [0.5, 0.5, 1, 1]
            let k = 480 / Double(max(g.outW, g.outH))
            let tw = max(8, Int((Double(g.outW) * k).rounded())), th = max(8, Int((Double(g.outH) * k).rounded()))
            small = Self.rotate(try engine.develop(texture: source, recipe: whole, width: tw, height: th), clockwise: g.rotation)
        }
        let thumb = Self.thumbnail(small, maxPixel: 480)
        return DevelopedPhoto(jpeg: jpeg, thumb: thumb ?? jpeg, width: finished.width, height: finished.height)
    }

    private func texture(for job: PrintJob, engine: FilmEngine) throws -> MTLTexture {
        guard let t = engine.texture(from: job.image) else { throw EngineError.texture }
        return t
    }

    /// Di quanto si gira, in senso orario, la fotografia dritta per riaverla com'è sul negativo.
    static func turnBack(_ rotation: Int) -> Int { (360 - ((rotation % 360) + 360) % 360) % 360 }

    /// La misura in pixel della stampa di una parte del negativo. Ingrandendo non si inventa dettaglio:
    /// la stampa si fa un po' più grande di quello che il negativo dà, perché la grana resti incisa, e non oltre.
    static func size(of window: PrintCrop, outW: Int, outH: Int) -> (Int, Int) {
        let nw = window.w * Double(outW), nh = window.h * Double(outH)
        let natural = max(nw, nh, 1)
        let long = min(Double(max(outW, outH)), max(1600, natural * 1.5))
        let k = long / natural
        return (max(16, Int((nw * k).rounded())), max(16, Int((nh * k).rounded())))
    }

    // MARK: - Banco di ristampa

    /// Un provino di stampa: tutto il fotogramma, piccolo, dritto e senza cornice, con la carta, il viraggio,
    /// l'esposizione e le mascherature del momento. Il ritaglio non c'è: lo disegna il banco.
    /// - Parameter id: il negativo sul banco. Finché è lo stesso, non lo si ricarica.
    func proof(_ job: PrintJob, id: UUID, long: Int = 900) throws -> CGImage {
        let engine = try self.engine ?? FilmEngine()
        self.engine = engine
        let g = job.geometry
        let source: MTLTexture
        if let bench, bench.id == id {
            source = bench.texture
        } else {
            guard let t = engine.texture(from: job.image, maxLong: long * 2) else { throw EngineError.texture }
            bench = (id, t)
            source = t
        }
        let info = SourceInfo(width: g.srcW, height: g.srcH, tanHalfLong: g.tanHalfLong)
        let over = g.over.count == 4 ? SIMD4<Float>(g.over[0], g.over[1], g.over[2], g.over[3]) : SIMD4<Float>(0.5, 0.5, 0.5, 0.5)
        var recipe = RecipeBuilder.build(job.setup, source: info, portrait: true, cropOverride: over)
        recipe.mask = job.mask.flatMap { $0.isNeutral ? nil : $0.rotated(clockwise: Self.turnBack(g.rotation)) }
        let k = Double(long) / Double(max(g.outW, g.outH, 1))
        let w = max(8, Int((Double(g.outW) * k).rounded())), h = max(8, Int((Double(g.outH) * k).rounded()))
        let developed = try engine.develop(texture: source, recipe: recipe, width: w, height: h)
        return Self.rotate(developed, clockwise: g.rotation)
    }

    /// Il banco di ristampa si sgombera.
    func clearBench() { bench = nil }

    // MARK: - Campioni del catalogo

    /// Un campione: la tavola di prova fotografata col corredo dato e sviluppata come una fotografia vera.
    /// La tavola riempie il fotogramma, qualunque sia la focale: quello che cambia è la resa, non l'inquadratura.
    func sample(_ spec: SampleSpec) throws -> CGImage {
        let engine = try self.engine ?? FilmEngine()
        self.engine = engine
        let fmt = spec.setup.format
        let aspect = fmt.w / fmt.h
        // tutta la tavola si disegna alla misura della stampa; per un particolare ingrandito, molto più fitta
        let height = spec.window.map { min(2000, Int(3600 / aspect), max(320, Int(Double(spec.long) / Double($0.w) * 1.25))) }
            ?? max(8, Int((Double(spec.long) / aspect).rounded()))
        let name = "\(fmt.id)-\(height)"
        let source: MTLTexture
        if let ready = cards[name] {
            source = ready
        } else {
            guard let card = TestCard.image(aspect: aspect, height: height), let t = engine.texture(from: card) else { throw EngineError.texture }
            if cards.count >= 4 { cards.removeAll() }
            cards[name] = t
            source = t
        }
        let info = SourceInfo(width: source.width, height: source.height, equivFocal: 26)
        var recipe = RecipeBuilder.build(spec.setup, source: info, portrait: false, cropOverride: [0.5, 0.5, 0.5, 0.5])
        var w = spec.long, h = max(8, Int((Double(spec.long) / aspect).rounded()))
        if let window = spec.window {
            recipe.window = window
            let pw = Double(window.z) * aspect, ph = Double(window.w)
            if pw >= ph { h = max(8, Int((Double(spec.long) * ph / pw).rounded())) } else { w = max(8, Int((Double(spec.long) * pw / ph).rounded())); h = spec.long }
        }
        return try engine.develop(texture: source, recipe: recipe, width: w, height: h)
    }

    /// Chiuso il foglio di prova, le tavole grandi non servono più.
    func clearSamples() { cards = cards.filter { $0.value.height <= 900 } }

    // MARK: - Negativi

    /// Il negativo da tenere in archivio: HEIC dove si può, altrimenti JPEG. Se porta luce oltre il bianco, HEIF a dieci bit.
    /// - Returns: il file, e se conserva la luce oltre il bianco.
    static func negativeData(_ image: CGImage) -> (data: Data, wide: Bool)? {
        var image = image
        if Latitude.isWide(image) {
            if let data = Latitude.heif(image) { return (data, true) }
            // non si è potuto: si conserva come un negativo di sempre
            guard let plain = Latitude.plain(image) else { return nil }
            image = plain
        }
        for (type, quality) in [(UTType.heic, 0.9), (UTType.jpeg, 0.95)] {
            let data = NSMutableData()
            guard let dest = CGImageDestinationCreateWithData(data, type.identifier as CFString, 1, nil) else { continue }
            CGImageDestinationAddImage(dest, image, [kCGImageDestinationLossyCompressionQuality: quality] as CFDictionary)
            if CGImageDestinationFinalize(dest), data.length > 0 { return (data as Data, false) }
        }
        return nil
    }

    /// - Parameter wide: il negativo è stato salvato con la luce oltre il bianco.
    static func loadNegative(_ url: URL, wide: Bool = false) -> CGImage? {
        if wide, let image = Latitude.load(url) { return image }
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return CGImageSourceCreateImageAtIndex(source, 0, [kCGImageSourceShouldCacheImmediately: true] as CFDictionary)
    }

    private static func pixels(_ image: CGImage, width w: Int, height h: Int) -> [UInt8]? {
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB) else { return nil }
        let ok = buffer.withUnsafeMutableBytes { raw -> Bool in
            guard let ctx = CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return false }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        return ok ? buffer : nil
    }

    private static func image(from buffer: [UInt8], width w: Int, height h: Int) -> CGImage? {
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue), let dst = ctx.data else { return nil }
        buffer.withUnsafeBytes { src in
            // il contesto può avere righe più lunghe di quelle chieste
            let stride = ctx.bytesPerRow
            for y in 0..<h { memcpy(dst + y * stride, src.baseAddress! + y * w * 4, w * 4) }
        }
        return ctx.makeImage()
    }

    /// Due esposizioni sullo stesso fotogramma: la luce si somma, quindi si lavora in luce lineare.
    /// - Parameter weight: quanta parte della luce totale viene dalla seconda esposizione (0…1).
    static func blend(_ first: CGImage, _ second: CGImage, weight: Double) -> CGImage? {
        if Latitude.isWide(first) || Latitude.isWide(second), let mixed = Latitude.blend(first, second, weight: weight) { return mixed }
        let w = first.width, h = first.height
        guard var a = pixels(first, width: w, height: h), let b = pixels(second, width: w, height: h) else { return nil }
        let lin: [Float] = (0..<256).map { i in
            let v = Float(i) / 255
            return v <= 0.04045 ? v / 12.92 : powf((v + 0.055) / 1.055, 2.4)
        }
        let steps = 4095
        let back: [UInt8] = (0...steps).map { i in
            let v = Float(i) / Float(steps)
            let e = v <= 0.0031308 ? v * 12.92 : 1.055 * powf(v, 1 / 2.4) - 0.055
            return UInt8(max(0, min(255, (e * 255).rounded())))
        }
        let kb = Float(min(max(weight, 0), 1)), ka = 1 - kb
        a.withUnsafeMutableBufferPointer { pa in
            b.withUnsafeBufferPointer { pb in
                lin.withUnsafeBufferPointer { l in
                    back.withUnsafeBufferPointer { o in
                        var i = 0
                        let n = w * h * 4
                        while i < n {
                            pa[i] = o[Int(min(1, l[Int(pa[i])] * ka + l[Int(pb[i])] * kb) * Float(steps))]
                            pa[i + 1] = o[Int(min(1, l[Int(pa[i + 1])] * ka + l[Int(pb[i + 1])] * kb) * Float(steps))]
                            pa[i + 2] = o[Int(min(1, l[Int(pa[i + 2])] * ka + l[Int(pb[i + 2])] * kb) * Float(steps))]
                            i += 4
                        }
                    }
                }
            }
        }
        return image(from: a, width: w, height: h)
    }

    /// Dove non c'è un flash vero (simulatore): il lampo diretto, forte al centro e spento ai bordi.
    static func fakeFlash(_ image: CGImage) -> CGImage {
        let w = image.width, h = image.height
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return image }
        let rect = CGRect(x: 0, y: 0, width: w, height: h)
        ctx.draw(image, in: rect)
        let centre = CGPoint(x: Double(w) / 2, y: Double(h) * 0.52), reach = CGFloat(max(w, h)) * 0.72
        if let fall = CGGradient(colorsSpace: space, colors: [CGColor(gray: 0, alpha: 0), CGColor(gray: 0, alpha: 0.18), CGColor(gray: 0, alpha: 0.72)] as CFArray,
                                 locations: [0, 0.45, 1]) {
            ctx.drawRadialGradient(fall, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: reach, options: .drawsAfterEndLocation)
        }
        ctx.setBlendMode(.softLight)
        if let lift = CGGradient(colorsSpace: space, colors: [CGColor(gray: 1, alpha: 0.55), CGColor(gray: 1, alpha: 0)] as CFArray, locations: [0, 1]) {
            ctx.drawRadialGradient(lift, startCenter: centre, startRadius: 0, endCenter: centre, endRadius: reach * 0.6, options: [])
        }
        return ctx.makeImage() ?? image
    }

    static func rotate(_ image: CGImage, clockwise degrees: Int) -> CGImage {
        let d = ((degrees % 360) + 360) % 360
        guard d != 0 else { return image }
        let w = image.width, h = image.height
        let (ow, oh) = d == 180 ? (w, h) : (h, w)
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: ow, height: oh, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return image }
        ctx.translateBy(x: CGFloat(ow) / 2, y: CGFloat(oh) / 2)
        ctx.rotate(by: -CGFloat(d) * .pi / 180)
        ctx.draw(image, in: CGRect(x: -CGFloat(w) / 2, y: -CGFloat(h) / 2, width: CGFloat(w), height: CGFloat(h)))
        return ctx.makeImage() ?? image
    }

    private static func encode(_ image: CGImage, job: PrintJob) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        let s = job.setup
        let stamp = DateFormatter()
        // senza questo, un telefono con l'orologio a 12 ore o un altro calendario scrive nel file una data che nessuno rilegge
        stamp.locale = Locale(identifier: "en_US_POSIX")
        stamp.dateFormat = "yyyy:MM:dd HH:mm:ss"
        var notes = [Names.film(s.film), "EI \(job.ei)"]
        if let dev = Developers.resolve(s.development, film: s.film) {
            notes.append("\(Names.developer(dev)) \(Lingua.translate(dev.dilution)) \(Developers.label(n: s.development.n))")
        }
        if !s.filters.isEmpty { notes.append(s.filters.map(\.name).joined(separator: " + ")) }
        var exif: [CFString: Any] = [
            kCGImagePropertyExifLensModel: Names.lens(s.lens),
            kCGImagePropertyExifLensMake: Names.lensBrand(s.lens),
            kCGImagePropertyExifFocalLength: s.lens.focal,
            kCGImagePropertyExifFocalLenIn35mmFilm: Int(s.format.equivFocal(s.lens.focal).rounded()),
            kCGImagePropertyExifFNumber: job.aperture,
            kCGImagePropertyExifExposureTime: job.shutter,
            kCGImagePropertyExifISOSpeedRatings: [job.ei],
            kCGImagePropertyExifDateTimeOriginal: stamp.string(from: job.date),
            kCGImagePropertyExifUserComment: notes.joined(separator: " · "),
            kCGImagePropertyExifFlash: job.flash ? 1 : 0,
        ]
        var tiff: [CFString: Any] = [
            kCGImagePropertyTIFFMake: Names.cameraBrand(s.camera),
            kCGImagePropertyTIFFModel: Names.cameraModel(s.camera),
            kCGImagePropertyTIFFSoftware: "Rullino",
            kCGImagePropertyTIFFImageDescription: notes.joined(separator: " · "),
        ]
        // coi nomi descrittivi la marca non c'è: il campo resta fuori invece che vuoto
        if Names.lensBrand(s.lens).isEmpty { exif[kCGImagePropertyExifLensMake] = nil }
        if Names.cameraBrand(s.camera).isEmpty { tiff[kCGImagePropertyTIFFMake] = nil }
        let props: [CFString: Any] = [
            kCGImageDestinationLossyCompressionQuality: 0.93,
            kCGImagePropertyExifDictionary: exif,
            kCGImagePropertyTIFFDictionary: tiff,
        ]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }

    private static func thumbnail(_ image: CGImage, maxPixel: Int) -> Data? {
        let k = Double(maxPixel) / Double(max(image.width, image.height))
        let w = max(1, Int(Double(image.width) * k)), h = max(1, Int(Double(image.height) * k))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        guard let small = ctx.makeImage() else { return nil }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        CGImageDestinationAddImage(dest, small, [kCGImageDestinationLossyCompressionQuality: 0.82] as CFDictionary)
        return CGImageDestinationFinalize(dest) ? data as Data : nil
    }
}

/// Copia una fotografia nella libreria Foto del telefono.
enum PhotoSaver {
    /// Restituisce nil se la copia è riuscita, altrimenti che cosa dire a chi fotografa.
    static func save(_ data: Data) async -> String? {
        let status = await PHPhotoLibrary.requestAuthorization(for: .addOnly)
        guard status == .authorized || status == .limited else {
            return "Non ho il permesso di salvare in Foto.\nSi dà da Impostazioni › Rullino › Foto."
        }
        do {
            try await PHPhotoLibrary.shared().performChanges {
                PHAssetCreationRequest.forAsset().addResource(with: .photo, data: data, options: nil)
            }
            return nil
        } catch {
            return "Non sono riuscito a salvare in Foto."
        }
    }
}

/// Qualche secondo di lavoro concesso da iOS dopo che l'app è finita in secondo piano.
@MainActor
final class BackgroundPass {
    private var id = UIBackgroundTaskIdentifier.invalid

    init(_ name: String) {
        #if !RULLINO_ESTENSIONE
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            // il tempo è scaduto: va restituito, altrimenti iOS chiude l'app
            Task { @MainActor in self?.end() }
        }
        #endif
    }

    func end() {
        guard id != .invalid else { return }
        #if !RULLINO_ESTENSIONE
        UIApplication.shared.endBackgroundTask(id)
        #endif
        id = .invalid
    }
}
