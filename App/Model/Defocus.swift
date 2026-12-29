import CoreGraphics
import CoreImage
import Vision

/// La profondità di campo dell'ottica scelta. Il telefono ha un sensore minuscolo e tiene quasi tutto a fuoco;
/// un 50 mm a f/1,4 sul 24×36 no. Qui si trova il soggetto e si sfoca quello che gli sta dietro,
/// di quanto lo sfocherebbe davvero quell'ottica a quel diaframma su quel formato.
enum Defocus {
    private static let context = CIContext(options: [.cacheIntermediates: false])

    /// Com'era il fuoco, messo a mano, al momento dello scatto.
    struct FocusShot: Sendable {
        /// Di quanto la ghiera era fuori fuoco, in diottrie: positivo se era regolata più vicino del soggetto.
        var error: Double
        /// Macchine a fuoco fisso: il piano su cui sono regolate, in diottrie. Serve quando le distanze sono misurate.
        var plane: Double? = nil
        /// Si era messo a fuoco su qualcosa un attimo prima, senza più toccare la ghiera: se adesso al centro c'è altro
        /// è perché si è ricomposta l'inquadratura, e il soggetto è rimasto a fuoco.
        var held = false
    }

    /// Diametro del cerchio di sfocatura dello sfondo lontano, in rapporto al lato lungo del fotogramma.
    /// Soggetto a mezza figura (il lato lungo copre circa 1,3 m): ingrandimento m = lato lungo / 1300,
    /// cerchio di un punto all'infinito = f · m / N, cioè f / (1300 · N) del lato lungo.
    static func strength(focal: Double, aperture: Double) -> Double {
        let wanted = focal / (1300 * max(aperture, 0.7))
        // quello che il telefono sfoca già per conto suo
        let phone = 0.003
        return min(max(0, wanted * wanted - phone * phone).squareRoot(), 0.034)
    }

    /// Diametro del cerchio di sfocatura, in rapporto al lato lungo del fotogramma, per ogni unità di differenza
    /// fra l'inverso della distanza di un punto e quello del piano a fuoco (in 1/m): c = f² · Δ / N.
    static func circle(focal: Double, aperture: Double, format: FilmFormat) -> Double {
        focal * focal / (1000 * max(aperture, 0.7) * max(format.w, 1))
    }

    /// Con quest'ottica tutta aperta e un soggetto a un metro lo sfondo si sfocherebbe in modo visibile:
    /// vale la pena misurare le distanze.
    static func worthMeasuring(lens: Lens, format: FilmFormat) -> Bool {
        circle(focal: lens.focal, aperture: lens.maxAperture, format: format) > 0.004
    }

    /// - Parameters:
    ///   - over: la parte dell'immagine che finirà nel fotogramma (centro e semilati, 0…1).
    ///   - depth: le distanze misurate dal telefono per questa immagine, se ci sono.
    ///   - phoneTan: tangente di metà campo dell'obiettivo del telefono usato.
    ///   - focus: il fuoco messo a mano; vuoto se lo ha messo il telefono.
    ///   - background: lo sfondo si sfoca come lo sfocherebbe l'ottica (spento, resta solo l'errore di fuoco).
    static func apply(to image: CGImage, lens: Lens, format: FilmFormat, aperture: Double, over: [Float],
                      depth: DepthMap? = nil, phoneTan: Double = 0, focus: FocusShot? = nil, background: Bool = true) async -> CGImage {
        let miss = focus?.error ?? 0
        // a fuoco, e senza sfocato dell'ottica: non c'è niente da fare
        guard background || miss != 0 || focus?.plane != nil else { return image }
        let frameLong = Double(max(image.width, image.height)) * Double(over.count == 4 ? max(over[2], over[3]) * 2 : 1)
        let wanted = circle(focal: lens.focal, aperture: aperture, format: format)
        if let depth {
            // quello che il telefono sfoca già per conto suo, riportato al campo dell'ottica simulata
            let own = phoneTan > 0 ? 0.0027 * phoneTan / (format.w / (2 * lens.focal)) : 0
            let gain = max(0, wanted * wanted - own * own).squareRoot() / 2
            let held = focus?.held ?? false
            let done = await Task.detached(priority: .userInitiated) {
                measured(image, depth: depth, gain: gain, frameLong: frameLong, shift: Float(miss), plane: focus?.plane.map { Float($0) },
                         manual: focus != nil, held: held)
            }.value
            if let done { return done }
        }
        let amount = background ? strength(focal: lens.focal, aperture: aperture) : 0
        guard miss != 0 else {
            // sotto questa soglia la differenza non si vede: si lascia stare lo scatto
            guard amount > 0.006 else { return image }
            let radius = amount * frameLong / 2
            return await Task.detached(priority: .userInitiated) { blur(image, radius: radius) ?? image }.value
        }
        // fuori fuoco senza distanze misurate: il soggetto si sfoca di quanto dice l'errore; lo sfondo di più se il fuoco
        // è caduto davanti al soggetto, di meno se è caduto dietro, verso di lui
        let soft = min(abs(miss) * wanted, 0.05)
        let behind = min(abs(amount + (miss > 0 ? soft : -soft)), 0.06)
        let subjectRadius = soft * frameLong / 2, backRadius = behind * frameLong / 2
        // sotto il mezzo punto non si vedrebbe niente
        guard max(subjectRadius, backRadius) >= 0.6 else { return image }
        // chi ha ricomposto: lo scarto misura quanto è lontano quello che adesso sta al centro, cioè lo sfondo
        let recomposed = focus?.held == true ? max(amount, soft) * frameLong / 2 : nil
        return await Task.detached(priority: .userInitiated) {
            if let done = blur(image, radius: max(backRadius, 1.5), subject: subjectRadius, recomposed: recomposed) { return done }
            // nessun soggetto da distinguere: chi ha sbagliato il fuoco ha la fotografia sfocata; a chi ha ricomposto resta il dubbio
            return recomposed == nil ? (uniform(image, radius: subjectRadius) ?? image) : image
        }.value
    }

    /// Tutta l'immagine sfocata allo stesso modo: il fuoco è caduto altrove e non c'è un soggetto da distinguere.
    private static func uniform(_ cg: CGImage, radius: Double) -> CGImage? {
        guard radius >= 0.6 else { return cg }
        let image = CIImage(cgImage: cg)
        let out = image.clampedToExtent().applyingFilter("CIDiscBlur", parameters: [kCIInputRadiusKey: radius]).cropped(to: image.extent)
        return Latitude.render(out, from: image.extent, like: cg, with: context)
    }

    /// Dove sta il soggetto: copertura del fotogramma e bordo inferiore (0 = in alto, 1 = in basso).
    private struct Subject {
        var coverage: Double
        var bottom: Double
        var cut: Bool
        /// Il soggetto sta al centro dell'inquadratura, dove guarda l'aiuto di messa a fuoco.
        var centre: Bool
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
        // il centro: i quattro punti attorno al mezzo della griglia
        let middle = [(n / 2 - 1, n / 2 - 1), (n / 2, n / 2 - 1), (n / 2 - 1, n / 2), (n / 2, n / 2)].filter { bytes[($0.1 * n + $0.0) * 4] > 127 }.count
        return Subject(coverage: Double(count) / Double(n * n), bottom: Double(lowest + 1) / Double(n), cut: lowest >= n - 2,
                       centre: middle >= 2)
    }

    /// La sagoma di quello che il telefono riconosce come soggetto, grande quanto l'immagine.
    private static func subjectMask(_ cg: CGImage, extent: CGRect) -> CIImage? {
        // il riconoscimento guarda una copia normale: la luce oltre il bianco non gli serve
        let seen = Latitude.isWide(cg) ? (Latitude.plain(cg, maxPixel: 2048) ?? cg) : cg
        let handler = VNImageRequestHandler(cgImage: seen, options: [:])
        let request = VNGenerateForegroundInstanceMaskRequest()
        do { try handler.perform([request]) } catch { return nil }
        guard let found = request.results?.first, !found.allInstances.isEmpty,
              let buffer = try? found.generateScaledMaskForImage(forInstances: found.allInstances, from: handler) else { return nil }
        var mask = CIImage(cvPixelBuffer: buffer)
        if mask.extent.size != extent.size {
            mask = mask.transformed(by: CGAffineTransform(scaleX: extent.width / mask.extent.width, y: extent.height / mask.extent.height))
        }
        return mask
    }

    /// La sagoma ridotta a una griglia, riga per riga dall'alto (0…255).
    private static func grid(_ mask: CIImage, _ w: Int, _ h: Int) -> [UInt8] {
        let small = mask.transformed(by: CGAffineTransform(scaleX: CGFloat(w) / mask.extent.width, y: CGFloat(h) / mask.extent.height))
        var bytes = [UInt8](repeating: 0, count: w * h * 4)
        context.render(small, toBitmap: &bytes, rowBytes: w * 4, bounds: CGRect(x: 0, y: 0, width: w, height: h),
                       format: .RGBA8, colorSpace: nil)
        return (0..<(w * h)).map { bytes[$0 * 4] }
    }

    // MARK: - Con le distanze misurate

    /// Lo sfocato calcolato punto per punto dalla distanza: nitido il piano a fuoco, sempre più morbido
    /// quello che se ne allontana, davanti e dietro.
    /// - Parameter gain: raggio del cerchio di sfocatura, in rapporto al lato lungo, per unità di differenza di disparità.
    /// - Parameter shift: fuoco messo a mano, di quanto il piano a fuoco è lontano dal soggetto (in 1/m; positivo = più vicino).
    /// - Parameter plane: fuoco fisso, dove sta il piano a fuoco (in 1/m), qualunque cosa ci sia nell'inquadratura.
    /// - Returns: nil se la mappa non basta per lavorare (e allora si ripiega sul riconoscimento del soggetto).
    /// - Parameter manual: il fuoco è stato messo a mano: il piano a fuoco è quello della ghiera, non quello del soggetto.
    /// - Parameter held: fuoco a mano tenuto da prima: se il soggetto riconosciuto sta vicino al piano della ghiera, è lui a fuoco.
    static func measured(_ cg: CGImage, depth: DepthMap, gain: Double, frameLong: Double, recognise: Bool = true,
                         shift: Float = 0, plane: Float? = nil, manual: Bool = false, held: Bool = false) -> CGImage? {
        guard depth.width >= 8, depth.height >= 8, depth.values.count == depth.width * depth.height else { return nil }
        // un'ottica che sfoca meno del telefono: non c'è niente da aggiungere
        guard gain > 0 else { return cg }
        let image = CIImage(cgImage: cg)
        let extent = image.extent

        // 1 · il piano a fuoco: dove si è toccato il mirino, altrimenti sul soggetto, altrimenti al centro
        var mask = recognise ? subjectMask(cg, extent: extent) : nil
        var cells: [UInt8] = []
        if let m = mask {
            cells = grid(m, depth.width, depth.height)
            let covered = Double(cells.filter { $0 > 127 }.count) / Double(cells.count)
            if covered < 0.01 || covered > 0.85 { mask = nil }
        }
        var subject: Float?
        if mask != nil {
            subject = DepthMap.median(zip(cells, depth.values).compactMap { $0 > 127 ? $1 : nil })
        }
        let focus: Float
        if let plane {
            // fuoco fisso: resta nitido solo quello che sta a quella distanza, soggetto o no
            focus = plane
            mask = nil
        } else if manual || shift != 0 {
            // fuoco a mano: l'aiuto del mirino guardava il centro, ed è da lì che si conta dove sta il piano della ghiera
            guard let d = depth.median(around: CGPoint(x: 0.5, y: 0.5), half: 0.06) ?? subject else { return nil }
            let ring = max(0, d + shift)
            let onSubject = mask != nil && cells[(depth.height / 2) * depth.width + depth.width / 2] > 127
            if shift == 0, onSubject, let s = subject {
                // a fuoco sul soggetto che sta al centro: resta nitido lui, tutto intero
                focus = s
            } else if held, mask != nil, !onSubject, let s = subject, abs(s - ring) < 0.3 {
                // si era messo a fuoco sul soggetto e poi si è ricomposto: al centro adesso c'è lo sfondo, il soggetto resta nitido
                focus = s
            } else {
                // a fuoco su altro, o fuori fuoco: nitido è quello che sta alla distanza della ghiera, soggetto o no
                focus = ring
                mask = nil
            }
        } else if let p = depth.chosen, let d = depth.median(around: p, half: 0.04) {
            focus = d
            // il fuoco è stato messo altrove: il soggetto riconosciuto non ha diritto a restare nitido
            let on = mask != nil && cells[min(depth.height - 1, Int(p.y * Double(depth.height))) * depth.width
                                          + min(depth.width - 1, Int(p.x * Double(depth.width)))] > 127
            if !on { mask = nil }
        } else if let s = subject {
            focus = s
        } else if let d = depth.median(around: CGPoint(x: 0.5, y: 0.5), half: 0.06) {
            focus = d
        } else {
            return nil
        }

        // 2 · quanto è sfocato ogni punto, da 0 a 1 rispetto al più sfocato che si vedrà
        let cap = 0.05
        var widest = 0.0
        for v in depth.values { widest = max(widest, Double(abs(v - focus)) * gain) }
        widest = min(widest, cap)
        // tutto sta praticamente sul piano a fuoco: la fotografia resta com'è
        guard widest > 0.0015 else { return cg }
        var bytes = [UInt8](repeating: 0, count: depth.values.count)
        for (i, v) in depth.values.enumerated() {
            bytes[i] = UInt8(max(0, min(255, (Double(abs(v - focus)) * gain / widest * 255).rounded())))
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let gray = CGImage(width: depth.width, height: depth.height, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: depth.width,
                                 space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.none.rawValue),
                                 provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) else { return nil }

        // la sfocatura si calcola in piccolo: è morbida, non serve di più
        let scale = min(1, 1500 / max(extent.width, extent.height))
        let small = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
        let box = small.extent
        let top = max(1.5, min(96, widest * frameLong * Double(scale)))
        let grow = box.width / CGFloat(depth.width)
        var amount = CIImage(cgImage: gray, options: [.colorSpace: NSNull()])
            .transformed(by: CGAffineTransform(scaleX: grow, y: box.height / CGFloat(depth.height)))
            .clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(1, Double(grow) * 0.7)])
            .cropped(to: box)

        // dove il soggetto è stato riconosciuto il suo contorno vale più di quello, grossolano, della mappa:
        // lui resta nitido, e subito fuori dal bordo comanda lo sfondo
        var smallMask: CIImage?
        if let m = mask {
            let sm = m.transformed(by: CGAffineTransform(scaleX: scale, y: scale)).cropped(to: box)
            let reach = max(2, top * 0.3)
            let band = sm.applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: reach]).cropped(to: box)
            let beyond = amount.clampedToExtent().applyingFilter("CIMorphologyMaximum", parameters: [kCIInputRadiusKey: reach]).cropped(to: box)
            amount = beyond.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: amount, kCIInputMaskImageKey: band])
            amount = CIImage(color: .black).cropped(to: box)
                .applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: amount, kCIInputMaskImageKey: sm])
                .cropped(to: box)
            smallMask = sm
        }

        /// Bianco dove lo sfocato supera `high`, nero sotto `low`, sfumato in mezzo.
        func between(_ low: Double, _ high: Double) -> CIImage {
            let k = CGFloat(1 / max(high - low, 0.0001)), b = CGFloat(-low) * k
            return amount.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: k, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: k, y: 0, z: 0, w: 0),
                "inputBVector": CIVector(x: k, y: 0, z: 0, w: 0), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: b, y: b, z: b, w: 1),
            ]).applyingFilter("CIColorClamp").cropped(to: box)
        }

        // 3 · quattro strati via via più sfocati; ogni punto prende quello che gli spetta
        let clear = CIImage.empty().cropped(to: box)
        var out = small
        var before = 0.0
        for step in [0.18, 0.42, 0.7, 1.0] {
            let radius = top * step
            defer { before = step }
            guard radius >= 0.8 else { continue }
            // allo strato partecipano solo i punti sfocati almeno la metà di lui: quelli nitidi non ci sbavano dentro
            let share = between(step * 0.45, step * 0.7)
            let own = small.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: clear, kCIInputMaskImageKey: share])
                .cropped(to: box)
            let disc = own.clampedToExtent().applyingFilter("CIDiscBlur", parameters: [kCIInputRadiusKey: radius]).cropped(to: box)
            let plain = small.clampedToExtent().applyingFilter("CIDiscBlur", parameters: [kCIInputRadiusKey: radius]).cropped(to: box)
            // dove dello strato arriva almeno un po', vale il suo colore; dove non arriva niente, la sfocatura semplice
            let present = disc.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 0, y: 0, z: 0, w: 8), "inputGVector": CIVector(x: 0, y: 0, z: 0, w: 8),
                "inputBVector": CIVector(x: 0, y: 0, z: 0, w: 8), "inputAVector": CIVector(x: 0, y: 0, z: 0, w: 0),
                "inputBiasVector": CIVector(x: 0, y: 0, z: 0, w: 1),
            ]).applyingFilter("CIColorClamp").cropped(to: box)
            let layer = disc.unpremultiplyingAlpha().settingAlphaOne(in: box)
                .applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: plain, kCIInputMaskImageKey: present])
                .cropped(to: box)
            out = layer.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: out, kCIInputMaskImageKey: between(before, step)])
                .cropped(to: box)
        }

        // 4 · di nuovo in grande: quello che è a fuoco resta la fotografia originale, punto per punto
        let up = CGAffineTransform(scaleX: extent.width / box.width, y: extent.height / box.height)
        let soft = out.clampedToExtent().transformed(by: up).cropped(to: extent)
        let where_ = between(0.02, 0.09).clampedToExtent().transformed(by: up).cropped(to: extent)
        var final = soft.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: image, kCIInputMaskImageKey: where_])
        if mask != nil, smallMask != nil, let m = mask {
            let edge = m.clampedToExtent().applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(1.2, top / Double(scale) * 0.04)])
                .cropped(to: extent)
            final = image.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: final, kCIInputMaskImageKey: edge])
        }
        return Latitude.render(final, from: extent, like: cg, with: context)
    }

    // MARK: - Riconoscendo il soggetto

    /// - Parameter subjectRadius: fuoco a mano, sbagliato: di quanto è sfocato anche il soggetto (0 = nitido).
    /// - Parameter recomposed: fuoco a mano tenuto da prima: se al centro non c'è il soggetto, lui resta nitido
    ///   e lo sfondo si sfoca di questo raggio.
    private static func blur(_ cg: CGImage, radius wanted: Double, subject wantedSubject: Double = 0, recomposed: Double? = nil) -> CGImage? {
        let image = CIImage(cgImage: cg)
        let extent = image.extent
        guard let mask = subjectMask(cg, extent: extent) else { return nil }
        // niente soggetto, o un soggetto che riempie tutto: non c'è uno sfondo da staccare
        guard let subject = measure(mask), subject.coverage > 0.02, subject.coverage < 0.8 else { return nil }
        var radius = wanted, subjectRadius = wantedSubject
        if let recomposed, !subject.centre {
            radius = max(recomposed, 1.5)
            subjectRadius = 0
        }

        // la sfocatura si calcola in piccolo: è morbida, non serve di più
        let scale = min(1, 1500 / max(extent.width, extent.height))
        let down = CGAffineTransform(scaleX: scale, y: scale)
        let smallImage = image.transformed(by: down)
        let smallExtent = smallImage.extent
        let smallMask = mask.transformed(by: down)
        let r = max(1.5, radius * Double(scale))
        // il soggetto: nitido, oppure sfocato anche lui se il fuoco è caduto altrove
        let missed = subjectRadius >= 0.6
        let subjectLayer = missed
            ? image.clampedToExtent().applyingFilter("CIDiscBlur", parameters: [kCIInputRadiusKey: subjectRadius]).cropped(to: extent)
            : image
        let smallSubject = missed ? subjectLayer.transformed(by: down).cropped(to: smallExtent) : smallImage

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
        var ground = near.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: smallSubject, kCIInputMaskImageKey: half])
        ground = far.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: ground, kCIInputMaskImageKey: full])
        if !subject.cut {
            ground = near.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: ground, kCIInputMaskImageKey: front])
        }

        // di nuovo in grande, e il soggetto nitido sopra, col bordo appena ammorbidito
        let up = CGAffineTransform(scaleX: extent.width / smallExtent.width, y: extent.height / smallExtent.height)
        let behind = ground.clampedToExtent().transformed(by: up).cropped(to: extent)
        let edge = mask.clampedToExtent()
            .applyingFilter("CIGaussianBlur", parameters: [kCIInputRadiusKey: max(1.2, radius * 0.05, subjectRadius * 0.6)]).cropped(to: extent)
        let out = subjectLayer.applyingFilter("CIBlendWithRedMask", parameters: [kCIInputBackgroundImageKey: behind, kCIInputMaskImageKey: edge])
        return Latitude.render(out, from: extent, like: cg, with: context)
    }
}
