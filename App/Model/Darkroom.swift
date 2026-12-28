import CoreGraphics
import ImageIO
import Photos
import UIKit
import UniformTypeIdentifiers

/// Tutto quello che serve per sviluppare uno scatto.
struct DevelopJob {
    var photo: CapturedPhoto
    var setup: ShotSetup
    var frame: Int
    var date: Date
    var aperture: Double
    var shutter: Double
    var ei: Int
    var border: BorderStyle
    var dateStamp: Bool
}

struct DevelopedPhoto {
    var jpeg: Data
    var thumb: Data
    var width: Int
    var height: Int
}

enum DarkroomError: LocalizedError {
    case unreadable, encode
    var errorDescription: String? {
        switch self {
        case .unreadable: return "Non riesco a leggere lo scatto."
        case .encode: return "Non riesco a salvare la fotografia."
        }
    }
}

/// La camera oscura: prende lo scatto del telefono e lo restituisce come lo avrebbe reso la pellicola.
actor Darkroom {
    private var engine: FilmEngine?
    /// Lato lungo della fotografia finita, in pixel.
    static let outputLong = 3840.0

    func develop(_ job: DevelopJob) throws -> DevelopedPhoto {
        let engine = try self.engine ?? FilmEngine()
        self.engine = engine

        // 1 · dimensioni dello scatto raddrizzato
        var source: CGImageSource?
        var srcW = 0, srcH = 0
        if let data = job.photo.data {
            guard let s = CGImageSourceCreateWithData(data as CFData, nil),
                  let props = CGImageSourceCopyPropertiesAtIndex(s, 0, nil) as? [CFString: Any],
                  let w = props[kCGImagePropertyPixelWidth] as? Int, let h = props[kCGImagePropertyPixelHeight] as? Int
            else { throw DarkroomError.unreadable }
            let orientation = props[kCGImagePropertyOrientation] as? Int ?? 1
            (srcW, srcH) = orientation >= 5 ? (h, w) : (w, h)
            source = s
        } else if let img = job.photo.image {
            srcW = img.width; srcH = img.height
        } else {
            throw DarkroomError.unreadable
        }

        // 2 · quanta parte dello scatto corrisponde al campo dell'ottica scelta
        let fmt = job.setup.format
        let info = SourceInfo(width: srcW, height: srcH, tanHalfLong: job.photo.tanHalfLong)
        let c = RecipeBuilder.crop(focal: job.setup.lens.focal, format: fmt, portrait: true, source: info).crop
        let cropLong = max(Double(c.z) * 2 * Double(srcW), Double(c.w) * 2 * Double(srcH))
        let outLong = min(Self.outputLong, max(1600, cropLong)).rounded()
        let outH = Int(outLong)
        let outW = max(16, Int((outLong * fmt.h / fmt.w).rounded()))

        // 3 · decodifica alla scala che serve, non di più
        let image: CGImage
        if let source {
            let scale = min(1, outLong * 1.15 / max(cropLong, 1))
            let maxPixel = Int((Double(max(srcW, srcH)) * scale).rounded(.up))
            let opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceThumbnailMaxPixelSize: maxPixel,
                kCGImageSourceShouldCacheImmediately: true,
            ]
            guard let t = CGImageSourceCreateThumbnailAtIndex(source, 0, opts as CFDictionary) else { throw DarkroomError.unreadable }
            image = t
        } else {
            image = job.photo.image!
        }

        // 4 · si tiene solo la zona utile, con un margine per sfocature e aberrazioni
        let iw = Double(image.width), ih = Double(image.height)
        let cx = Double(c.x), cy = Double(c.y), hx = Double(c.z), hy = Double(c.w)
        let x0 = max(0, cx - hx * 1.12), x1 = min(1, cx + hx * 1.12)
        let y0 = max(0, cy - hy * 1.12), y1 = min(1, cy + hy * 1.12)
        let rect = CGRect(x: (x0 * iw).rounded(.down), y: (y0 * ih).rounded(.down),
                          width: ((x1 - x0) * iw).rounded(.up), height: ((y1 - y0) * ih).rounded(.up))
        let region = image.cropping(to: rect) ?? image
        let over = SIMD4<Float>(Float((cx - x0) / (x1 - x0)), Float((cy - y0) / (y1 - y0)),
                                Float(hx / (x1 - x0)), Float(hy / (y1 - y0)))
        let recipe = RecipeBuilder.build(job.setup, source: info, portrait: true, cropOverride: over)

        // 5 · sviluppo
        let developed = try engine.develop(region, recipe: recipe, width: outW, height: outH)

        // 6 · raddrizzamento, datario, cornice
        let upright = Self.rotate(developed, clockwise: job.photo.extraRotation)
        let finished = FrameDecor.decorate(upright, job: job)

        // 7 · file
        guard let jpeg = Self.encode(finished, job: job) else { throw DarkroomError.encode }
        // la miniatura dei provini è senza cornice: la striscia la disegna il foglio dei provini
        let thumb = Self.thumbnail(job.setup.film.category == .instant ? finished : upright, maxPixel: 480)
        return DevelopedPhoto(jpeg: jpeg, thumb: thumb ?? jpeg, width: finished.width, height: finished.height)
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

    private static func encode(_ image: CGImage, job: DevelopJob) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.jpeg.identifier as CFString, 1, nil) else { return nil }
        let s = job.setup
        let stamp = DateFormatter()
        stamp.dateFormat = "yyyy:MM:dd HH:mm:ss"
        var notes = [s.film.fullName, "EI \(job.ei)"]
        if let dev = Developers.resolve(s.development, film: s.film) {
            notes.append("\(dev.name) \(dev.dilution) \(Developers.label(n: s.development.n))")
        }
        if !s.filters.isEmpty { notes.append(s.filters.map(\.name).joined(separator: " + ")) }
        let exif: [CFString: Any] = [
            kCGImagePropertyExifLensModel: s.lens.name,
            kCGImagePropertyExifLensMake: s.lens.brand,
            kCGImagePropertyExifFocalLength: s.lens.focal,
            kCGImagePropertyExifFocalLenIn35mmFilm: Int(s.format.equivFocal(s.lens.focal).rounded()),
            kCGImagePropertyExifFNumber: job.aperture,
            kCGImagePropertyExifExposureTime: job.shutter,
            kCGImagePropertyExifISOSpeedRatings: [job.ei],
            kCGImagePropertyExifDateTimeOriginal: stamp.string(from: job.date),
            kCGImagePropertyExifUserComment: notes.joined(separator: " · "),
        ]
        let tiff: [CFString: Any] = [
            kCGImagePropertyTIFFMake: s.camera.brand,
            kCGImagePropertyTIFFModel: s.camera.model,
            kCGImagePropertyTIFFSoftware: "Rullino",
            kCGImagePropertyTIFFImageDescription: notes.joined(separator: " · "),
        ]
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
        id = UIApplication.shared.beginBackgroundTask(withName: name) { [weak self] in
            // il tempo è scaduto: va restituito, altrimenti iOS chiude l'app
            Task { @MainActor in self?.end() }
        }
    }

    func end() {
        guard id != .invalid else { return }
        UIApplication.shared.endBackgroundTask(id)
        id = .invalid
    }
}
