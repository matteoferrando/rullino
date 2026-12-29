import CoreGraphics
import CoreImage
import ImageIO

/// La latitudine di posa. La fotografia del telefono è già «stampata»: le luci più forti sono schiacciate sotto il bianco.
/// Ma nel file c'è anche la mappa che dice quanto erano davvero più forti. Qui la si usa per ridare alla pellicola
/// la luce della scena, così che siano la pellicola e lo sviluppo a decidere che cosa resta nelle alte luci:
/// sottoesponendo tornano le nuvole, sovraesponendo un negativo regge come reggeva.
enum Latitude {
    private static let context = CIContext(options: [.cacheIntermediates: false, .workingFormat: CIFormat.RGBAh])
    /// Luce lineare, col bianco a 1 e senza tetto sopra.
    static let linear = CGColorSpace(name: CGColorSpace.extendedLinearSRGB)!
    private static let pq = CGColorSpace(name: CGColorSpace.itur_2100_PQ)!

    /// Sui telefoni con poca memoria un fotogramma in virgola mobile è troppo: lì si resta alla fotografia normale.
    static let capable = ProcessInfo.processInfo.physicalMemory > 5_000_000_000

    /// Un'immagine che porta luce oltre il bianco: sedici bit in virgola mobile.
    static func isWide(_ image: CGImage) -> Bool { FilmEngine.isWide(image) }

    enum Outcome {
        /// La fotografia con la luce vera, e fin dove arriva sopra il bianco (in stop).
        case wide(CGImage, stops: Double)
        /// Si resta alla fotografia normale, e perché.
        case plain(String)
    }

    /// Il file porta con sé la mappa delle alte luci?
    static func hasGainMap(_ data: Data) -> Bool {
        guard let source = CGImageSourceCreateWithData(data as CFData, nil) else { return false }
        if CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeHDRGainMap) != nil { return true }
        if #available(iOS 18.0, macCatalyst 18.0, *),
           CGImageSourceCopyAuxiliaryDataInfoAtIndex(source, 0, kCGImageAuxiliaryDataTypeISOGainMap) != nil { return true }
        return false
    }

    /// Lo scatto del telefono con la luce vera delle alte luci, raddrizzato e ridotto a `maxPixel` sul lato lungo.
    static func decode(_ data: Data, maxPixel: Int) -> Outcome {
        guard hasGainMap(data) else { return .plain("il file non ha la mappa delle alte luci") }
        guard let wide = CIImage(data: data, options: [.expandToHDR: true, .applyOrientationProperty: true]),
              let plain = CIImage(data: data, options: [.applyOrientationProperty: true]) else { return .plain("il file non si legge") }
        return decode(wide: wide, plain: plain, maxPixel: maxPixel)
    }

    /// - Parameter plain: la stessa fotografia letta nel modo di sempre: serve a controllare che i mezzi toni non cambino.
    static func decode(wide: CIImage, plain: CIImage, maxPixel: Int) -> Outcome {
        let box = wide.extent
        guard !box.isInfinite, box.width >= 16, box.height >= 16, plain.extent.size == box.size else { return .plain("le due letture non combaciano") }
        switch agree(wide, plain) {
        case .failure(let why):
            return .plain(why.text)
        case .success(let stops):
            let k = min(1, CGFloat(maxPixel) / max(box.width, box.height))
            var out = wide.transformed(by: CGAffineTransform(translationX: -box.minX, y: -box.minY))
            if k < 1 { out = out.applyingFilter("CILanczosScaleTransform", parameters: [kCIInputScaleKey: k, kCIInputAspectRatioKey: 1]) }
            let size = CGRect(x: 0, y: 0, width: (box.width * k).rounded(), height: (box.height * k).rounded())
            guard let image = context.createCGImage(out, from: size, format: .RGBAh, colorSpace: linear) else { return .plain("la lettura in virgola mobile non riesce") }
            return .wide(image, stops: stops)
        }
    }

    struct Mismatch: Error { var text: String }

    /// Le due letture devono raccontare la stessa fotografia fin dove la fotografia normale arriva: stessi mezzi toni.
    /// - Returns: quanti stop sopra il bianco arriva la lettura con la luce vera.
    static func agree(_ wide: CIImage, _ plain: CIImage) -> Result<Double, Mismatch> {
        let n = 56
        guard let a = sample(wide, n), let b = sample(plain, n) else { return .failure(Mismatch(text: "il confronto fra le due letture non riesce")) }
        var ratios: [Float] = []
        var peaks: [Float] = []
        for i in 0..<(n * n) {
            let la = 0.2126 * a[i * 4] + 0.7152 * a[i * 4 + 1] + 0.0722 * a[i * 4 + 2]
            let lb = 0.2126 * b[i * 4] + 0.7152 * b[i * 4 + 1] + 0.0722 * b[i * 4 + 2]
            guard la.isFinite, lb.isFinite else { return .failure(Mismatch(text: "la lettura con la luce vera ha valori senza senso")) }
            peaks.append(max(a[i * 4], a[i * 4 + 1], a[i * 4 + 2]))
            if lb > 0.02, lb < 0.4 { ratios.append(la / lb) }
        }
        peaks.sort()
        let top = Double(peaks[min(peaks.count - 1, Int(Double(peaks.count) * 0.995))])
        // niente sopra il bianco: non c'è niente da guadagnare
        guard top > 1.06 else { return .failure(Mismatch(text: "in questa scena non c'è luce oltre il bianco")) }
        guard top < 64 else { return .failure(Mismatch(text: "la lettura con la luce vera ha valori senza senso")) }
        // troppo pochi mezzi toni per giudicare (un controluce estremo, la notte): non ci si fida
        guard ratios.count >= n * n / 25 else { return .failure(Mismatch(text: "troppo pochi mezzi toni per fidarsi della mappa delle alte luci")) }
        ratios.sort()
        let median = ratios[ratios.count / 2], low = ratios[ratios.count / 10], high = ratios[ratios.count * 9 / 10]
        guard median > 0.9, median < 1.12, low > 0.75, high < 1.4 else {
            return .failure(Mismatch(text: String(format: "i mezzi toni non tornano (×%.2f, da ×%.2f a ×%.2f)", median, low, high)))
        }
        return .success(log2(top))
    }

    /// Una griglia di n×n punti dell'immagine, in luce lineare.
    static func sample(_ image: CIImage, _ n: Int) -> [Float]? {
        let e = image.extent
        guard !e.isInfinite, e.width > 0, e.height > 0 else { return nil }
        // prima si media, poi si riduce: un punto preso a caso su dodici milioni non direbbe niente
        let k = CGFloat(n) / max(e.width, e.height)
        var small = image.transformed(by: CGAffineTransform(translationX: -e.minX, y: -e.minY))
        if k < 0.5 {
            small = small.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: 0.35 / k])
                .cropped(to: CGRect(origin: .zero, size: e.size))
        }
        small = small.transformed(by: CGAffineTransform(scaleX: CGFloat(n) / e.width, y: CGFloat(n) / e.height))
        var px = [Float](repeating: 0, count: n * n * 4)
        context.render(small, toBitmap: &px, rowBytes: n * 16, bounds: CGRect(x: 0, y: 0, width: n, height: n), format: .RGBAf, colorSpace: linear)
        return px
    }

    // MARK: Negativi

    /// Il negativo con la luce oltre il bianco: HEIF a dieci bit, con la curva delle immagini ad alta dinamica.
    static func heif(_ image: CGImage) -> Data? {
        let options: [CIImageRepresentationOption: Any] = [CIImageRepresentationOption(rawValue: kCGImageDestinationLossyCompressionQuality as String): 0.9]
        guard let data = try? context.heif10Representation(of: CIImage(cgImage: image), colorSpace: pq, options: options), !data.isEmpty else { return nil }
        return data
    }

    /// Rilegge un negativo salvato con `heif`.
    static func load(_ url: URL) -> CGImage? {
        guard let image = CIImage(contentsOf: url, options: [.applyOrientationProperty: false]), !image.extent.isInfinite else { return nil }
        return context.createCGImage(image, from: image.extent, format: .RGBAh, colorSpace: linear)
    }

    /// La stessa immagine come la vedrebbe il telefono: otto bit, e quello che sta sopra il bianco diventa bianco.
    static func plain(_ image: CGImage, maxPixel: Int? = nil) -> CGImage? {
        let k = maxPixel.map { min(1, Double($0) / Double(max(image.width, image.height))) } ?? 1
        let w = max(1, Int((Double(image.width) * k).rounded())), h = max(1, Int((Double(image.height) * k).rounded()))
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }

    /// Un risultato di Core Image nello stesso formato dell'immagine da cui si è partiti.
    static func render(_ image: CIImage, from extent: CGRect, like source: CGImage, with context: CIContext) -> CGImage? {
        if isWide(source) { return context.createCGImage(image, from: extent, format: .RGBAh, colorSpace: linear) }
        return context.createCGImage(image, from: extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
    }

    /// Due esposizioni sullo stesso fotogramma, in luce lineare e senza tetto.
    /// - Parameter weight: quanta parte della luce totale viene dalla seconda esposizione (0…1).
    static func blend(_ first: CGImage, _ second: CGImage, weight: Double) -> CGImage? {
        let a = CIImage(cgImage: first)
        var b = CIImage(cgImage: second)
        if b.extent.size != a.extent.size {
            b = b.transformed(by: CGAffineTransform(scaleX: a.extent.width / b.extent.width, y: a.extent.height / b.extent.height))
        }
        let k = min(max(weight, 0), 1)
        let mixed = b.applyingFilter("CIMix", parameters: [kCIInputBackgroundImageKey: a, "inputAmount": k]).cropped(to: a.extent)
        return context.createCGImage(mixed, from: a.extent, format: .RGBAh, colorSpace: linear)
    }

    #if DEBUG
    /// Per le prove: una scena finta che sale da nero a `peak` volte il bianco, da sinistra a destra, con una banda di grigio medio in basso.
    static func ramp(width: Int, height: Int, peak: Double) -> CGImage? {
        let box = CGRect(x: 0, y: 0, width: width, height: height)
        guard let unit = CIFilter(name: "CILinearGradient", parameters: [
            "inputPoint0": CIVector(x: 0, y: 0), "inputPoint1": CIVector(x: CGFloat(width), y: 0),
            "inputColor0": CIColor(red: 0, green: 0, blue: 0, colorSpace: linear) ?? .black,
            "inputColor1": CIColor(red: 1, green: 1, blue: 1, colorSpace: linear) ?? .white,
        ])?.outputImage else { return nil }
        let p = CGFloat(peak)
        let lit = unit.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": CIVector(x: p, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: p, z: 0, w: 0),
            "inputBVector": CIVector(x: 0, y: 0, z: p, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 1),
        ]).cropped(to: box)
        let grey = CIImage(color: CIColor(red: 0.18, green: 0.18, blue: 0.18, colorSpace: linear) ?? .gray)
            .cropped(to: CGRect(x: 0, y: 0, width: width, height: height / 4))
        return context.createCGImage(grey.composited(over: lit), from: box, format: .RGBAh, colorSpace: linear)
    }

    /// Per le prove: la luce media (lineare) di una zona, in frazioni dell'immagine con l'origine in alto a sinistra.
    static func light(_ image: CGImage, _ zone: CGRect) -> Double? {
        let ci = CIImage(cgImage: image)
        let e = ci.extent
        let part = CGRect(x: e.minX + zone.minX * e.width, y: e.minY + (1 - zone.maxY) * e.height, width: zone.width * e.width, height: zone.height * e.height)
        guard let px = sample(ci.cropped(to: part), 8) else { return nil }
        var sum = 0.0
        for i in 0..<64 { sum += Double(0.2126 * px[i * 4] + 0.7152 * px[i * 4 + 1] + 0.0722 * px[i * 4 + 2]) }
        return sum / 64
    }
    #endif
}
