import CoreGraphics
import Foundation

/// La tavola di prova del catalogo: un paesaggio da manifesto e, sotto, una striscia di controllo con i grigi e i colori.
/// È disegnata qui, non è una fotografia di nessuno: la stessa per ogni campione, così una resa si confronta con l'altra.
/// Dentro c'è quello che serve a giudicare una pellicola o un'ottica: cielo e nuvole, verdi, un rosso, un giallo,
/// ombre chiuse, un sole che brucia e i suoi riflessi sull'acqua, righe fini fino agli angoli.
/// Le sole luci vere sono il sole e le scintille sul lago: nuvole, neve, vela e muri sono bianchi che la luce la rimandano,
/// e stanno un gradino sotto. È lì che un cross screen deve fare i raggi, e un alone deve fiorire.
enum TestCard {
    /// Quanta parte dell'altezza occupa la striscia di controllo.
    static let strip: CGFloat = 0.13

    /// - Parameter aspect: lato lungo su lato corto del formato in uso: la tavola riempie sempre il fotogramma.
    static func image(aspect: Double, height: Int = 800) -> CGImage? {
        let a = CGFloat(min(max(aspect, 1), 3))
        let h = CGFloat(height), w = (h * a).rounded()
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let ctx = CGContext(data: nil, width: Int(w), height: Int(h), bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return nil }
        // si disegna con l'origine in alto a sinistra e l'altezza che vale 1
        ctx.translateBy(x: 0, y: h)
        ctx.scaleBy(x: h, y: -h)
        ctx.setAllowsAntialiasing(true)
        ctx.interpolationQuality = .high
        let card = Painter(ctx: ctx, space: space, a: w / h)
        card.landscape()
        card.controlStrip()
        return ctx.makeImage()
    }

    /// I punti della tavola che vale la pena ingrandire.
    enum Spot {
        /// La casa coi cipressi: colori, grana, nitidezza al centro.
        case house
        /// L'angolo in alto, col ramo contro il cielo: quello che un'ottica fa ai bordi.
        case corner
        /// Il sole sull'acqua: le alte luci, gli aloni.
        case lights
        /// Il sole stesso, nel cielo: dove si vedono i raggi di un cross screen e l'alone di un diffusore.
        case sun
    }

    /// Il riquadro da ingrandire (centro e lati, in frazioni della tavola): quadrato, alto un quarto del fotogramma.
    static func window(_ spot: Spot, aspect: Double) -> SIMD4<Float> {
        let a = min(max(aspect, 1), 3)
        let h = 0.26, w = h / a
        var x = 0.5, y = 0.5
        switch spot {
        case .house: x = 0.235; y = 0.415
        case .corner: x = w / 2; y = h / 2
        case .lights: x = 0.80; y = 0.515
        case .sun: x = 0.80; y = 0.15
        }
        x = min(max(x, w / 2), 1 - w / 2)
        y = min(max(y, h / 2), 1 - h / 2)
        return [Float(x), Float(y), Float(w), Float(h)]
    }

    /// Lo stesso riquadro ritagliato dalla tavola com'è, per il confronto.
    static func crop(_ card: CGImage, to window: SIMD4<Float>) -> CGImage? {
        let w = Double(card.width), h = Double(card.height)
        let rect = CGRect(x: (Double(window.x) - Double(window.z) / 2) * w, y: (Double(window.y) - Double(window.w) / 2) * h,
                          width: Double(window.z) * w, height: Double(window.w) * h).integral
        return card.cropping(to: rect)
    }
}

private struct Painter {
    let ctx: CGContext
    let space: CGColorSpace
    /// Larghezza della tavola, con l'altezza uguale a 1.
    let a: CGFloat
    /// Dove finisce il paesaggio e comincia la striscia.
    var ground: CGFloat { 1 - TestCard.strip }

    // MARK: Attrezzi

    func color(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ alpha: CGFloat = 1) -> CGColor {
        CGColor(colorSpace: space, components: [r, g, b, alpha]) ?? CGColor(gray: 0.5, alpha: 1)
    }

    func fill(_ path: CGPath, _ c: CGColor) {
        ctx.addPath(path)
        ctx.setFillColor(c)
        ctx.fillPath()
    }

    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGPath {
        CGPath(rect: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }

    func oval(_ cx: CGFloat, _ cy: CGFloat, _ rx: CGFloat, _ ry: CGFloat, _ c: CGColor) {
        fill(CGPath(ellipseIn: CGRect(x: cx - rx, y: cy - ry, width: rx * 2, height: ry * 2), transform: nil), c)
    }

    func poly(_ pts: [(CGFloat, CGFloat)], _ c: CGColor) {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        p.closeSubpath()
        fill(p, c)
    }

    /// Riempie una sagoma con una sfumatura dall'alto in basso.
    func shade(_ path: CGPath, _ colors: [CGColor], from y0: CGFloat, to y1: CGFloat) {
        guard let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: nil) else { return }
        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()
        ctx.drawLinearGradient(g, start: CGPoint(x: 0, y: y0), end: CGPoint(x: 0, y: y1),
                               options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
        ctx.restoreGState()
    }

    /// Un profilo morbido che passa vicino ai punti dati (x in frazioni della larghezza) e si chiude in basso.
    func ridge(_ pts: [(CGFloat, CGFloat)], smooth: Bool = true, down: CGFloat = 1) -> CGPath {
        let p = pts.map { CGPoint(x: $0.0 * a, y: $0.1) }
        let path = CGMutablePath()
        path.move(to: p[0])
        if smooth, p.count > 2 {
            path.addLine(to: CGPoint(x: (p[0].x + p[1].x) / 2, y: (p[0].y + p[1].y) / 2))
            for i in 1..<(p.count - 1) {
                path.addQuadCurve(to: CGPoint(x: (p[i].x + p[i + 1].x) / 2, y: (p[i].y + p[i + 1].y) / 2), control: p[i])
            }
            path.addLine(to: p[p.count - 1])
        } else {
            for q in p.dropFirst() { path.addLine(to: q) }
        }
        path.addLine(to: CGPoint(x: a, y: down))
        path.addLine(to: CGPoint(x: 0, y: down))
        path.closeSubpath()
        return path
    }

    // MARK: Il paesaggio

    func landscape() {
        ctx.saveGState()
        ctx.clip(to: CGRect(x: 0, y: 0, width: a, height: ground))
        sky()
        mountains()
        lake()
        hills()
        house()
        fields()
        oak()
        corners()
        branch()
        ctx.restoreGState()
    }

    private func sky() {
        shade(rect(0, 0, a, 0.56), [color(0.11, 0.31, 0.66), color(0.33, 0.57, 0.85), color(0.82, 0.89, 0.93)], from: 0, to: 0.49)
        // il sole: un alone, poi il disco che brucia
        let sun = CGPoint(x: 0.80 * a, y: 0.15)
        if let g = CGGradient(colorsSpace: space, colors: [color(1, 0.98, 0.90, 0.9), color(1, 0.97, 0.88, 0.35), color(1, 0.97, 0.88, 0)] as CFArray,
                              locations: [0, 0.35, 1]) {
            ctx.drawRadialGradient(g, startCenter: sun, startRadius: 0.03, endCenter: sun, endRadius: 0.21, options: [])
        }
        oval(sun.x, sun.y, 0.044, 0.044, color(1, 1, 1))
        cloud(0.22 * a, 0.19, 1)
        cloud(0.52 * a, 0.10, 0.62)
        cloud(0.975 * a, 0.285, 0.5)
    }

    /// Un cumulo: gobbe bianche, il sotto in ombra, la base piatta.
    private func cloud(_ x: CGFloat, _ y: CGFloat, _ k: CGFloat) {
        let puffs: [(CGFloat, CGFloat, CGFloat)] = [
            (-0.118, 0.014, 0.048), (-0.056, -0.020, 0.066), (0.016, -0.040, 0.080), (0.088, -0.010, 0.060), (0.140, 0.018, 0.040),
        ]
        ctx.saveGState()
        ctx.clip(to: CGRect(x: x - 0.3 * k, y: y - 0.2 * k, width: 0.6 * k, height: 0.2 * k + 0.050 * k))
        for (dx, dy, r) in puffs { oval(x + dx * k, y + (dy + 0.020) * k, r * k * 1.03, r * k * 0.86, color(0.70, 0.77, 0.88)) }
        for (dx, dy, r) in puffs { oval(x + dx * k, y + dy * k, r * k, r * k * 0.84, color(0.94, 0.945, 0.95)) }
        ctx.restoreGState()
    }

    private func mountains() {
        let far: [(CGFloat, CGFloat)] = [
            (0, 0.40), (0.07, 0.345), (0.15, 0.39), (0.25, 0.275), (0.34, 0.37), (0.44, 0.31), (0.53, 0.385),
            (0.62, 0.335), (0.72, 0.395), (0.83, 0.33), (0.92, 0.38), (1, 0.345),
        ]
        shade(ridge(far, smooth: false, down: 0.6), [color(0.44, 0.53, 0.74), color(0.62, 0.70, 0.83)], from: 0.27, to: 0.50)
        // la neve sulle cime più alte, tagliata lungo i due versanti
        for i in [3, 5, 9] {
            let p = CGPoint(x: far[i].0 * a, y: far[i].1)
            let l = CGPoint(x: far[i - 1].0 * a, y: far[i - 1].1), r = CGPoint(x: far[i + 1].0 * a, y: far[i + 1].1)
            func along(_ q: CGPoint, _ t: CGFloat) -> CGPoint { CGPoint(x: p.x + (q.x - p.x) * t, y: p.y + (q.y - p.y) * t) }
            let pl = along(l, 0.34), pr = along(r, 0.34)
            func between(_ t: CGFloat, _ dy: CGFloat) -> (CGFloat, CGFloat) { (pl.x + (pr.x - pl.x) * t, pl.y + (pr.y - pl.y) * t + dy) }
            poly([(p.x, p.y), (pl.x, pl.y), between(0.28, -0.014), between(0.5, 0.008), between(0.74, -0.012), (pr.x, pr.y)], color(0.92, 0.94, 0.97))
        }
        let near: [(CGFloat, CGFloat)] = [(0, 0.455), (0.12, 0.425), (0.26, 0.45), (0.40, 0.415), (0.55, 0.445), (0.70, 0.42), (0.85, 0.45), (1, 0.425)]
        shade(ridge(near, down: 0.6), [color(0.25, 0.39, 0.53), color(0.36, 0.50, 0.60)], from: 0.41, to: 0.50)
    }

    private func lake() {
        shade(rect(0, 0.472, a, 0.14), [color(0.42, 0.63, 0.76), color(0.16, 0.40, 0.58)], from: 0.472, to: 0.60)
        // il sole sull'acqua: una scia di riflessi che si allarga verso chi guarda
        var rng = SeededRandom(17)
        for i in 0..<13 {
            let y = 0.480 + CGFloat(i) * 0.0074
            let half = (0.007 + CGFloat(i) * 0.0026) * CGFloat(rng.range(0.55, 1.25))
            let x = 0.80 * a + CGFloat(rng.range(-0.008, 0.008))
            fill(CGPath(roundedRect: CGRect(x: x - half, y: y, width: half * 2, height: 0.0030), cornerWidth: 0.0015, cornerHeight: 0.0015, transform: nil),
                 color(1, 1, 1, 0.96))
        }
        // qualche scintilla più forte: dove l'onda rimanda il sole intero
        let sparks: [(CGFloat, Int, CGFloat)] = [(-0.004, 2, 0.0046), (0.011, 5, 0.0058), (-0.015, 8, 0.0066), (0.007, 11, 0.0074)]
        for (dx, row, r) in sparks {
            oval(0.80 * a + dx, 0.4815 + CGFloat(row) * 0.0074, r, r * 0.7, color(1, 1, 1))
        }
        // una vela, col suo riflesso
        let bx = 0.60 * a
        poly([(bx, 0.512), (bx, 0.548), (bx + 0.022, 0.548)], color(0.95, 0.94, 0.91))
        poly([(bx - 0.003, 0.520), (bx - 0.003, 0.548), (bx - 0.016, 0.548)], color(0.90, 0.88, 0.84))
        poly([(bx - 0.020, 0.549), (bx + 0.026, 0.549), (bx + 0.020, 0.556), (bx - 0.015, 0.556)], color(0.55, 0.16, 0.12))
        poly([(bx, 0.558), (bx, 0.576), (bx + 0.016, 0.558)], color(0.99, 0.98, 0.95, 0.35))
    }

    private func hills() {
        // la collina della casa, a sinistra: scende verso il lago
        let h1: [(CGFloat, CGFloat)] = [(0, 0.505), (0.10, 0.478), (0.22, 0.458), (0.34, 0.472), (0.44, 0.512), (0.52, 0.562), (0.60, 0.592), (1, 0.61)]
        shade(ridge(h1), [color(0.46, 0.66, 0.40), color(0.36, 0.56, 0.32)], from: 0.46, to: 0.60)
        // la riva
        let h2: [(CGFloat, CGFloat)] = [(0, 0.60), (0.15, 0.572), (0.30, 0.586), (0.45, 0.62), (0.60, 0.602), (0.75, 0.586), (0.90, 0.60), (1, 0.59)]
        shade(ridge(h2), [color(0.36, 0.57, 0.24), color(0.28, 0.47, 0.20)], from: 0.57, to: 0.72)
    }

    private func house() {
        let x = 0.235 * a
        // cipressi: il sole viene da destra
        for (dx, tall) in [(-0.066, 0.086), (-0.047, 0.112), (0.060, 0.096)] as [(CGFloat, CGFloat)] {
            oval(x + dx, 0.472 - tall / 2, 0.0115, tall / 2, color(0.06, 0.19, 0.12))
            oval(x + dx + 0.0042, 0.472 - tall / 2, 0.0045, tall / 2 * 0.84, color(0.15, 0.33, 0.19))
        }
        fill(rect(x - 0.030, 0.432, 0.046, 0.038), color(0.94, 0.91, 0.83))
        fill(rect(x + 0.016, 0.432, 0.024, 0.038), color(0.72, 0.69, 0.66))
        poly([(x - 0.036, 0.434), (x - 0.012, 0.408), (x + 0.028, 0.408), (x + 0.044, 0.434)], color(0.74, 0.20, 0.13))
        fill(rect(x - 0.011, 0.449, 0.010, 0.021), color(0.20, 0.13, 0.09))
        fill(rect(x - 0.026, 0.441, 0.008, 0.009), color(0.18, 0.24, 0.34))
        fill(rect(x + 0.024, 0.443, 0.008, 0.009), color(0.15, 0.19, 0.26))
    }

    private func fields() {
        // il grano, coi solchi che corrono verso un punto lontano
        let wheat: [(CGFloat, CGFloat)] = [(0, 0.70), (0.20, 0.665), (0.40, 0.68), (0.62, 0.712), (0.80, 0.69), (1, 0.665)]
        let field = ridge(wheat)
        shade(field, [color(0.88, 0.72, 0.28), color(0.81, 0.62, 0.20)], from: 0.66, to: 0.87)
        ctx.saveGState()
        ctx.addPath(field)
        ctx.clip()
        ctx.setStrokeColor(color(0.67, 0.50, 0.14))
        ctx.setLineWidth(0.0024)
        let vanish = CGPoint(x: 0.56 * a, y: 0.50)
        for i in 0..<34 {
            let bx = (CGFloat(i) / 33 * 1.7 - 0.35) * a
            ctx.move(to: vanish)
            ctx.addLine(to: CGPoint(x: bx, y: 0.90))
            ctx.strokePath()
        }
        ctx.restoreGState()
        // la strada bianca che sale alla casa
        let road = CGMutablePath()
        road.move(to: CGPoint(x: 0.42 * a, y: 0.88))
        road.addCurve(to: CGPoint(x: 0.232 * a, y: 0.470), control1: CGPoint(x: 0.50 * a, y: 0.70), control2: CGPoint(x: 0.27 * a, y: 0.60))
        road.addLine(to: CGPoint(x: 0.240 * a, y: 0.470))
        road.addCurve(to: CGPoint(x: 0.535 * a, y: 0.88), control1: CGPoint(x: 0.295 * a, y: 0.60), control2: CGPoint(x: 0.565 * a, y: 0.70))
        road.closeSubpath()
        shade(road, [color(0.93, 0.89, 0.78), color(0.84, 0.76, 0.60)], from: 0.47, to: 0.87)
    }

    private func oak() {
        let x = min(0.93 * a, a - 0.13)
        oval(x - 0.075, 0.722, 0.115, 0.013, color(0.55, 0.41, 0.13))                 // l'ombra sul grano
        fill(rect(x - 0.008, 0.635, 0.016, 0.086), color(0.27, 0.17, 0.10))
        for (dx, dy, rx, ry) in [(0, -0.075, 0.078, 0.064), (-0.056, -0.050, 0.050, 0.044), (0.058, -0.052, 0.050, 0.044)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            oval(x + dx, 0.655 + dy, rx, ry, color(0.10, 0.27, 0.13))
        }
        for (dx, dy, rx, ry) in [(0.022, -0.094, 0.046, 0.034), (0.070, -0.064, 0.026, 0.022), (-0.040, -0.066, 0.026, 0.020)] as [(CGFloat, CGFloat, CGFloat, CGFloat)] {
            oval(x + dx, 0.655 + dy, rx, ry, color(0.29, 0.50, 0.19))
        }
    }

    /// I due angoli in basso: erba in ombra, quasi nera, con qualche papavero.
    private func corners() {
        oval(0.02, 0.905, 0.30, 0.125, color(0.07, 0.17, 0.09))
        oval(a - 0.04, 0.915, 0.33, 0.135, color(0.06, 0.15, 0.08))
        oval(0.05, 0.93, 0.20, 0.09, color(0.035, 0.07, 0.045))
        oval(a - 0.06, 0.94, 0.22, 0.095, color(0.03, 0.06, 0.04))
        var rng = SeededRandom(5)
        for _ in 0..<26 {
            let left = rng.next() < 0.5
            let dx = CGFloat(rng.range(0.01, 0.27)), y = CGFloat(rng.range(0.800, 0.862))
            // solo dove sotto c'è l'erba
            let cx: CGFloat = left ? 0.02 : a - 0.04, rx: CGFloat = left ? 0.30 : 0.33, ry: CGFloat = left ? 0.125 : 0.135, cy: CGFloat = left ? 0.905 : 0.915
            let px = left ? dx : a - dx
            let inside = pow((px - cx) / rx, 2) + pow((y - cy) / ry, 2)
            guard inside < 0.86 else { continue }
            oval(px, y, 0.0062, 0.0056, color(0.86, 0.13, 0.09))
            oval(px, y, 0.0018, 0.0018, color(0.10, 0.06, 0.05))
        }
    }

    /// Un ramo che entra dall'angolo in alto, scuro contro il cielo.
    private func branch() {
        let start = CGPoint(x: -0.01, y: 0.035), control = CGPoint(x: 0.17, y: 0.0), end = CGPoint(x: 0.37, y: 0.095)
        func at(_ t: CGFloat) -> (p: CGPoint, angle: CGFloat) {
            let u = 1 - t
            let p = CGPoint(x: u * u * start.x + 2 * u * t * control.x + t * t * end.x, y: u * u * start.y + 2 * u * t * control.y + t * t * end.y)
            let d = CGPoint(x: 2 * u * (control.x - start.x) + 2 * t * (end.x - control.x), y: 2 * u * (control.y - start.y) + 2 * t * (end.y - control.y))
            return (p, atan2(d.y, d.x))
        }
        ctx.setStrokeColor(color(0.10, 0.07, 0.05))
        ctx.setLineCap(.round)
        ctx.setLineWidth(0.0075)
        ctx.move(to: start)
        ctx.addQuadCurve(to: end, control: control)
        ctx.strokePath()
        for i in 0..<13 {
            let t = 0.10 + CGFloat(i) * 0.07
            let (p, angle) = at(t)
            let side: CGFloat = i % 2 == 0 ? 1 : -1
            ctx.saveGState()
            ctx.translateBy(x: p.x, y: p.y)
            ctx.rotate(by: angle + side * 0.95)
            let green = i % 3 == 0 ? color(0.12, 0.27, 0.12) : color(0.05, 0.14, 0.08)
            fill(CGPath(ellipseIn: CGRect(x: 0.002, y: -0.0085, width: 0.047, height: 0.017), transform: nil), green)
            ctx.restoreGState()
        }
    }

    // MARK: La striscia di controllo

    func controlStrip() {
        let top = ground
        // il margine bianco della tavola: è anche il bianco di riferimento
        fill(rect(0, top, a, 1 - top), color(0.95, 0.94, 0.91))
        fill(rect(0, top, a, 0.004), color(0.06, 0.06, 0.06))
        let margin: CGFloat = 0.022, gap: CGFloat = 0.006
        let y = top + 0.005 + margin * 0.8, h = 1 - y - margin * 0.8
        let greys: [CGFloat] = [0.95, 0.9, 0.8, 0.7, 0.6, 0.5, 0.4, 0.3, 0.2, 0.1, 0.02]
        let colours: [(CGFloat, CGFloat, CGFloat)] = [
            (0.80, 0.12, 0.12), (0.16, 0.56, 0.24), (0.12, 0.22, 0.62), (0.10, 0.62, 0.74),
            (0.76, 0.18, 0.52), (0.94, 0.82, 0.14), (0.90, 0.71, 0.60), (0.50, 0.33, 0.24),
        ]
        let total = a - margin * 2
        let greyWidth = total * 0.55, colourWidth = total - greyWidth - margin
        let gw = (greyWidth - gap * CGFloat(greys.count - 1)) / CGFloat(greys.count)
        ctx.setStrokeColor(color(0.06, 0.06, 0.06))
        ctx.setLineWidth(0.0028)
        for (i, v) in greys.enumerated() {
            let patch = CGRect(x: margin + CGFloat(i) * (gw + gap), y: y, width: gw, height: h)
            fill(CGPath(rect: patch, transform: nil), color(v, v, v))
            ctx.stroke(patch)
        }
        let cw = (colourWidth - gap * CGFloat(colours.count - 1)) / CGFloat(colours.count)
        let x0 = margin + greyWidth + margin
        for (i, c) in colours.enumerated() {
            let patch = CGRect(x: x0 + CGFloat(i) * (cw + gap), y: y, width: cw, height: h)
            fill(CGPath(rect: patch, transform: nil), color(c.0, c.1, c.2))
            ctx.stroke(patch)
        }
    }
}
