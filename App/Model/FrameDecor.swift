import UIKit

/// Tutto ciò che sta attorno o sopra l'immagine: datario, bordo della pellicola, cornici istantanee.
enum FrameDecor {

    static func decorate(_ image: CGImage, job: PrintJob) -> CGImage {
        let s = job.setup
        var out = image
        let instant = s.film.category == .instant
        let crop = instant ? nil : job.activeCrop
        if job.dateStamp, s.camera.dateBack, !instant {
            // la data sta sul negativo, nel suo angolo: stampandone una parte può restare fuori dal foglio
            var whole: CGRect?
            if let crop {
                let fw = CGFloat(out.width) / CGFloat(crop.w), fh = CGFloat(out.height) / CGFloat(crop.h)
                whole = CGRect(x: -CGFloat(crop.x) * fw, y: -CGFloat(crop.y) * fh, width: fw, height: fh)
            }
            out = dateStamp(out, date: job.date, whole: whole)
        }
        if instant {
            return instantCard(out, format: s.format, rotation: job.geometry.rotation)
        }
        switch job.border {
        case .none: return out
        case .white: return paperBorder(out)
        // di una stampa ritagliata il bordo della pellicola non si vede più
        case .film: return crop == nil ? filmBorder(out, film: s.film, format: s.format, frame: job.frame) : out
        }
    }

    private static func canvas(_ size: CGSize, _ draw: (CGContext, CGSize) -> Void) -> CGImage? {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 1
        f.opaque = true
        f.preferredRange = .standard
        return UIGraphicsImageRenderer(size: size, format: f).image { ctx in draw(ctx.cgContext, size) }.cgImage
    }

    private static func put(_ image: CGImage, in rect: CGRect) {
        UIImage(cgImage: image).draw(in: rect)
    }

    // MARK: - Datario

    private static let segments: [Character: [Int]] = [
        "0": [0, 1, 2, 3, 4, 5], "1": [1, 2], "2": [0, 1, 6, 4, 3], "3": [0, 1, 6, 2, 3], "4": [5, 6, 1, 2],
        "5": [0, 5, 6, 2, 3], "6": [0, 5, 6, 4, 2, 3], "7": [0, 1, 2], "8": [0, 1, 2, 3, 4, 5, 6], "9": [0, 1, 2, 3, 5, 6],
    ]

    /// Cifre a sette segmenti arancioni nell'angolo, come i dorsi datari degli anni '80 e '90.
    /// - Parameter whole: dove sta il fotogramma intero rispetto a questa immagine, quando se ne stampa solo una parte.
    static func dateStamp(_ image: CGImage, date: Date, whole: CGRect? = nil) -> CGImage {
        let size = CGSize(width: image.width, height: image.height)
        let full = whole ?? CGRect(origin: .zero, size: size)
        let cal = Calendar(identifier: .gregorian)
        let c = cal.dateComponents([.year, .month, .day], from: date)
        let text = String(format: "'%02d %2d %2d", (c.year ?? 2000) % 100, c.month ?? 1, c.day ?? 1)
        return canvas(size) { ctx, size in
            put(image, in: CGRect(origin: .zero, size: size))
            let short = min(full.width, full.height)
            let h = short * 0.030
            let w = h * 0.56, gap = h * 0.26, t = h * 0.13
            let total = CGFloat(text.count) * (w + gap) - gap
            var x = full.maxX - total - short * 0.07
            let y = full.maxY - h - short * 0.06
            ctx.setBlendMode(.screen)
            ctx.setShadow(offset: .zero, blur: t * 2.2, color: UIColor(red: 1, green: 0.30, blue: 0.02, alpha: 0.95).cgColor)
            ctx.setFillColor(UIColor(red: 1.0, green: 0.60, blue: 0.20, alpha: 0.95).cgColor)
            for ch in text {
                if ch == "'" {
                    ctx.fill(CGRect(x: x + w * 0.55, y: y, width: t, height: h * 0.24))
                } else if let on = segments[ch] {
                    let m = t * 0.35
                    let rects: [CGRect] = [
                        CGRect(x: x + m, y: y, width: w - 2 * m, height: t),                               // alto
                        CGRect(x: x + w - t, y: y + m, width: t, height: h / 2 - 1.5 * m),                // alto destra
                        CGRect(x: x + w - t, y: y + h / 2 + m / 2, width: t, height: h / 2 - 1.5 * m),    // basso destra
                        CGRect(x: x + m, y: y + h - t, width: w - 2 * m, height: t),                       // basso
                        CGRect(x: x, y: y + h / 2 + m / 2, width: t, height: h / 2 - 1.5 * m),             // basso sinistra
                        CGRect(x: x, y: y + m, width: t, height: h / 2 - 1.5 * m),                         // alto sinistra
                        CGRect(x: x + m, y: y + h / 2 - t / 2, width: w - 2 * m, height: t),               // centro
                    ]
                    for i in on { ctx.fill(rects[i]) }
                }
                x += w + gap
            }
        } ?? image
    }

    // MARK: - Bordi

    static let paper = UIColor(red: 0.962, green: 0.953, blue: 0.925, alpha: 1)

    /// Margine bianco da stampa di laboratorio.
    static func paperBorder(_ image: CGImage) -> CGImage {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let m = (max(w, h) * 0.045).rounded()
        return canvas(CGSize(width: w + 2 * m, height: h + 2 * m)) { ctx, size in
            paper.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            put(image, in: CGRect(x: m, y: m, width: w, height: h))
        } ?? image
    }

    /// Il fotogramma con il suo pezzo di pellicola attorno: perforazioni per il 35mm, scritte di bordo, numeri.
    static func filmBorder(_ image: CGImage, film: FilmStock, format: FilmFormat, frame: Int) -> CGImage {
        // si lavora sempre col lato lungo in orizzontale, come corre la pellicola
        let portrait = image.height > image.width
        let base = portrait ? Darkroom.rotate(image, clockwise: 270) : image
        let w = CGFloat(base.width), h = CGFloat(base.height)
        let is135 = format.id.hasPrefix("135")
        let mm = h / CGFloat(format.h)                       // pixel per millimetro di pellicola
        let band = is135 ? 5.5 * mm : max(2.8 * mm, h * 0.05)   // bordo sopra e sotto il fotogramma
        let side = is135 ? 1.0 * mm : band * 0.55            // spazio tra un fotogramma e l'altro
        let ink = film.category == .blackWhite
            ? UIColor(red: 0.86, green: 0.86, blue: 0.83, alpha: 1)
            : UIColor(red: 0.95, green: 0.62, blue: 0.20, alpha: 1)

        let framed = canvas(CGSize(width: w + 2 * side, height: h + 2 * band)) { ctx, size in
            UIColor(red: 0.035, green: 0.03, blue: 0.028, alpha: 1).setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            put(base, in: CGRect(x: side, y: band, width: w, height: h))

            if is135 {
                // otto perforazioni per fotogramma, passo 4,75 mm
                let pitch = 4.75 * mm, hw = 1.98 * mm, hh = 2.79 * mm
                let hole = UIColor(red: 0.93, green: 0.92, blue: 0.89, alpha: 1)
                hole.setFill()
                var x = side + pitch * 0.5 - hw / 2 - pitch
                while x < size.width {
                    for y in [2.0 * mm, size.height - 2.0 * mm - hh] {
                        UIBezierPath(roundedRect: CGRect(x: x, y: y, width: hw, height: hh), cornerRadius: hw * 0.26).fill()
                    }
                    x += pitch
                }
            }

            let fontSize = is135 ? 1.45 * mm : band * 0.48
            let font = UIFont(name: "DINCondensed-Bold", size: fontSize) ?? .boldSystemFont(ofSize: fontSize)
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink, .kern: fontSize * 0.08]
            let name = Names.film(film).uppercased()
            let top = is135 ? 0.28 * mm : (band - fontSize) / 2 - fontSize * 0.08
            let bottom = size.height - (is135 ? 0.28 * mm : (band - fontSize) / 2) - fontSize * 0.92
            (name as NSString).draw(at: CGPoint(x: side + w * 0.08, y: top), withAttributes: attrs)
            ("▸ \(frame)" as NSString).draw(at: CGPoint(x: side + w * 0.62, y: top), withAttributes: attrs)
            ("\(frame)A" as NSString).draw(at: CGPoint(x: side + w * 0.30, y: bottom), withAttributes: attrs)
            ("▸ \(frame)" as NSString).draw(at: CGPoint(x: side + w * 0.80, y: bottom), withAttributes: attrs)
        } ?? base
        return portrait ? Darkroom.rotate(framed, clockwise: 90) : framed
    }

    // MARK: - Dittico

    /// Due pose del mezzo formato stampate insieme, come stanno sulla pellicola: una accanto all'altra,
    /// col filo nero che le separa. Se la macchina era tenuta di traverso, una sopra l'altra.
    static func diptych(_ first: CGImage, _ second: CGImage) -> CGImage? {
        let stacked = first.width > first.height && second.width > second.height
        if stacked {
            let w = CGFloat(min(first.width, second.width))
            let h1 = (CGFloat(first.height) * w / CGFloat(first.width)).rounded(), h2 = (CGFloat(second.height) * w / CGFloat(second.width)).rounded()
            let gap = (w * 0.018).rounded()
            return canvas(CGSize(width: w, height: h1 + gap + h2)) { ctx, size in
                UIColor.black.setFill()
                ctx.fill(CGRect(origin: .zero, size: size))
                put(first, in: CGRect(x: 0, y: 0, width: w, height: h1))
                put(second, in: CGRect(x: 0, y: h1 + gap, width: w, height: h2))
            }
        }
        let h = CGFloat(min(first.height, second.height))
        let w1 = (CGFloat(first.width) * h / CGFloat(first.height)).rounded(), w2 = (CGFloat(second.width) * h / CGFloat(second.height)).rounded()
        let gap = (h * 0.018).rounded()
        return canvas(CGSize(width: w1 + gap + w2, height: h)) { ctx, size in
            UIColor.black.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            put(first, in: CGRect(x: 0, y: 0, width: w1, height: h))
            put(second, in: CGRect(x: w1 + gap, y: 0, width: w2, height: h))
        }
    }

    // MARK: - Istantanee

    /// Cartoncino bianco con il bordo largo da una parte, come esce dalla fotocamera.
    static func instantCard(_ image: CGImage, format: FilmFormat, rotation: Int) -> CGImage {
        let w = CGFloat(image.width), h = CGFloat(image.height)
        let short = min(w, h)
        // margini in frazione del lato corto dell'immagine: (sottile, largo)
        var (thin, thick): (CGFloat, CGFloat)
        switch format.id {
        case "polaroid": (thin, thick) = (0.062, 0.275)
        case "instax-mini": (thin, thick) = (0.105, 0.36)
        case "instax-square": (thin, thick) = (0.085, 0.27)
        case "instax-wide": (thin, thick) = (0.085, 0.27)
        default: (thin, thick) = (0.07, 0.07)       // pellicole a strappo: bordo uniforme
        }
        // nell'edizione senza marche il cartoncino ha proporzioni sue, uguali per tutti i formati
        if Names.forced, thick > thin { (thin, thick) = (0.08, 0.19) }
        // da che parte finisce il bordo largo una volta raddrizzata l'immagine
        let r = ((rotation % 360) + 360) % 360
        let edge: UIRectEdge
        if format.id == "instax-wide" {
            edge = (r == 90 || r == 270) ? .bottom : .left
        } else {
            edge = [0: UIRectEdge.bottom, 90: .left, 180: .top, 270: .right][r] ?? .bottom
        }
        let a = (thin * short).rounded(), b = (thick * short).rounded()
        let l = edge == .left ? b : a, rr = edge == .right ? b : a
        let t = edge == .top ? b : a, bt = edge == .bottom ? b : a
        return canvas(CGSize(width: w + l + rr, height: h + t + bt)) { ctx, size in
            paper.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            let rect = CGRect(x: l, y: t, width: w, height: h)
            put(image, in: rect)
            // il gradino tra cartoncino e immagine
            ctx.setStrokeColor(UIColor(white: 0, alpha: 0.18).cgColor)
            ctx.setLineWidth(max(1, short * 0.0015))
            ctx.stroke(rect.insetBy(dx: -0.5, dy: -0.5))
        } ?? image
    }
}
