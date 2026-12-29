import SwiftUI

extension Skin {
    /// Tinta piatta della calotta, per le illustrazioni del catalogo.
    var plateFlat: Color {
        switch plate {
        case .chrome(let tint): return tint == .white ? Color(white: 0.80) : Color(red: 0.80, green: 0.75, blue: 0.64)
        case .paint(let c), .plastic(let c), .paper(let c): return c
        case .wood: return Color(red: 0.50, green: 0.26, blue: 0.12)
        }
    }

    /// Tinta piatta del corpo.
    var deckFlat: Color {
        switch deck {
        case .leather(let c), .plastic(let c), .paper(let c): return c
        case .wood: return Color(red: 0.40, green: 0.19, blue: 0.09)
        }
    }
}

/// La fotocamera disegnata come nei listini: poche forme piatte, contorno a inchiostro, i suoi veri colori.
struct CameraGlyph: View {
    let camera: Camera

    var body: some View {
        let skin = Skin.of(camera)
        Canvas { ctx, _ in
            var pen = Pen(ctx: ctx, skin: skin)
            switch family {
            case .reflex: pen.reflex(big: camera.type == "mf-slr")
            case .cube: pen.cube()
            case .twin: pen.twin()
            case .folding: pen.folding()
            case .view: pen.view()
            case .instant: pen.instant()
            case .simple: pen.simple(flash: camera.flash, toy: camera.type == "toy" || camera.type == "disposable")
            case .rangefinder: pen.rangefinder(windows: camera.viewfinder == "rangefinder" ? 3 : 1, wide: camera.type == "panoramic")
            }
        }
        .frame(width: 84, height: 58)
        .accessibilityHidden(true)
    }

    private enum Family { case reflex, cube, twin, folding, view, instant, simple, rangefinder }

    private var family: Family {
        switch camera.type {
        case "slr": return .reflex
        case "mf-slr": return camera.viewfinder == "waist" ? .cube : .reflex
        case "tlr": return .twin
        case "folding": return .folding
        case "large-format": return .view
        case "instant": return .instant
        case "compact", "pocket", "toy", "disposable": return .simple
        default: return .rangefinder
        }
    }
}

/// Gli attrezzi da disegno comuni a tutte le sagome.
private struct Pen {
    var ctx: GraphicsContext
    let skin: Skin
    let ink = Ink.print
    let line: CGFloat = 1.1

    private var plate: Color { skin.plateFlat }
    private var deck: Color { skin.deckFlat }

    func fill(_ path: Path, _ color: Color) {
        ctx.fill(path, with: .color(color))
        ctx.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: line, lineJoin: .round))
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color, r: CGFloat = 1.5) {
        fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), color)
    }

    func poly(_ pts: [(CGFloat, CGFloat)], _ color: Color) {
        var p = Path()
        p.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        p.closeSubpath()
        fill(p, color)
    }

    /// Un obiettivo visto di fronte: barilotto, ghiera, vetro con il suo riflesso.
    func lens(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, chrome: Bool = false) {
        let barrel = chrome ? Color(white: 0.82) : Color(white: 0.12)
        fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), barrel)
        let r1 = r * 0.74
        ctx.stroke(Path(ellipseIn: CGRect(x: cx - r1, y: cy - r1, width: r1 * 2, height: r1 * 2)),
                   with: .color(chrome ? ink.opacity(0.7) : Color(white: 0.55)), lineWidth: 0.7)
        let r2 = r * 0.52
        ctx.fill(Path(ellipseIn: CGRect(x: cx - r2, y: cy - r2, width: r2 * 2, height: r2 * 2)),
                 with: .radialGradient(Gradient(colors: [Color(red: 0.20, green: 0.24, blue: 0.40), Color(red: 0.03, green: 0.03, blue: 0.07)]),
                                       center: CGPoint(x: cx - r2 * 0.3, y: cy - r2 * 0.3), startRadius: 0, endRadius: r2 * 1.2))
        ctx.stroke(Path(ellipseIn: CGRect(x: cx - r2, y: cy - r2, width: r2 * 2, height: r2 * 2)), with: .color(ink), lineWidth: 0.8)
        var glint = Path()
        glint.addArc(center: CGPoint(x: cx, y: cy), radius: r2 * 0.62, startAngle: .degrees(200), endAngle: .degrees(262), clockwise: false)
        ctx.stroke(glint, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
    }

    func window(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, flash: Bool = false) {
        box(x, y, w, h, flash ? Color(red: 0.93, green: 0.93, blue: 0.88) : Color(red: 0.13, green: 0.16, blue: 0.26), r: 1)
        if flash {
            var y1 = y + 2
            while y1 < y + h - 1 {
                ctx.fill(Path(CGRect(x: x + 1.5, y: y1, width: w - 3, height: 0.5)), with: .color(ink.opacity(0.35)))
                y1 += 1.8
            }
        }
    }

    // MARK: Sagome

    mutating func reflex(big: Bool) {
        box(5, 21, 74, 32, deck, r: 3)
        box(5, 15, 74, 10, plate, r: 2)
        poly([(29, 15), (35, 5), (49, 5), (55, 15)], plate)          // pentaprisma
        box(9, 10.5, 10, 4.5, plate, r: 1)                           // manovella di riavvolgimento
        box(63, 11, 7, 4, plate, r: 1)                               // ghiera dei tempi
        box(72, 12.5, 4, 2.5, plate, r: 1)
        lens(42, 37, big ? 16.5 : 14.5)
    }

    mutating func rangefinder(windows: Int, wide: Bool) {
        box(5, 19, 74, 34, deck, r: 3)
        box(5, 12, 74, 12, plate, r: 2)
        box(63, 8, 8, 4, plate, r: 1)
        box(10, 8.5, 9, 3.5, plate, r: 1)
        window(58, 14.5, 12, 7)                                       // mirino
        if windows > 1 {
            window(34, 15.5, 12, 5, flash: true)                      // cornicette
            window(15, 15.5, 6, 5)                                    // telemetro
        }
        if wide {
            box(24, 28, 36, 20, Color(white: 0.12), r: 3)
            lens(42, 38, 8.5)
        } else {
            lens(42, 38, 12.5, chrome: false)
        }
    }

    mutating func simple(flash: Bool, toy: Bool) {
        box(7, 14, 70, 38, deck, r: 5)
        if !toy { box(7, 14, 70, 9, plate, r: 3) }
        window(52, toy ? 18 : 15.5, 10, 6)
        if flash { window(13, toy ? 18 : 15.5, 15, 6.5, flash: true) }
        box(31, 27, 22, 20, toy ? plate : Color(white: 0.13), r: toy ? 10 : 3)
        lens(42, 37, toy ? 8.5 : 8)
        box(64, 10.5, 7, 3.5, toy ? Color(white: 0.15) : plate, r: 1.5)
    }

    mutating func twin() {
        box(22, 30, 4, 10, plate, r: 1)                               // manopola di messa a fuoco
        box(58, 33, 6, 12, plate, r: 1.5)                             // manovella
        box(26, 13, 32, 42, deck, r: 2.5)
        poly([(28, 13), (30, 4), (54, 4), (56, 13)], plate)          // pozzetto
        box(29, 16, 26, 36, plate, r: 2)                              // piastra portaottiche
        lens(42, 25.5, 7)
        lens(42, 42, 8.5)
    }

    mutating func cube() {
        box(62, 29, 6, 12, plate, r: 1.5)                             // manovella di carica
        box(22, 14, 40, 40, deck, r: 2)
        box(22, 14, 40, 4.5, plate, r: 1)
        box(22, 49.5, 40, 4.5, plate, r: 1)
        poly([(24, 14), (26, 5), (58, 5), (60, 14)], Color(white: 0.12))   // pozzetto
        lens(42, 34, 13.5)
    }

    mutating func folding() {
        box(5, 15, 74, 30, deck, r: 3)
        box(5, 10, 74, 9, plate, r: 2)
        window(56, 12, 10, 5)
        poly([(22, 45), (62, 45), (68, 55), (16, 55)], plate)        // ribalta aperta
        // soffietto visto di fronte
        box(27, 20, 30, 26, Color(white: 0.10), r: 1)
        for i in 1...2 {
            let d = CGFloat(i) * 3.2
            ctx.stroke(Path(CGRect(x: 27 + d, y: 20 + d, width: 30 - d * 2, height: 26 - d * 2)), with: .color(Color(white: 0.45)), lineWidth: 0.6)
        }
        lens(42, 33, 7.5, chrome: true)
    }

    mutating func view() {
        box(12, 50, 60, 4.5, plate, r: 1)                             // base
        box(20, 6, 44, 45, plate, r: 2)                               // standarta anteriore
        box(25, 11, 34, 35, Color(white: 0.09), r: 1)                 // soffietto
        for i in 1...2 {
            let d = CGFloat(i) * 3
            ctx.stroke(Path(CGRect(x: 25 + d, y: 11 + d, width: 34 - d * 2, height: 35 - d * 2)), with: .color(Color(white: 0.42)), lineWidth: 0.6)
        }
        box(33, 19.5, 18, 18, skin.hardware == .brass ? Color(red: 0.86, green: 0.70, blue: 0.36) : Color(white: 0.75), r: 1)   // piastra
        lens(42, 28.5, 7)
        // manopole
        fill(Path(ellipseIn: CGRect(x: 15, y: 25, width: 6, height: 6)), skin.hardware == .brass ? Color(red: 0.86, green: 0.70, blue: 0.36) : Color(white: 0.75))
        fill(Path(ellipseIn: CGRect(x: 63, y: 25, width: 6, height: 6)), skin.hardware == .brass ? Color(red: 0.86, green: 0.70, blue: 0.36) : Color(white: 0.75))
    }

    mutating func instant() {
        box(9, 8, 66, 46, deck, r: 5)
        box(9, 8, 66, 9, plate, r: 3)
        window(54, 11.5, 11, 7)
        window(14, 11.5, 17, 7, flash: true)
        if !skin.stripe.isEmpty {
            for (i, c) in skin.stripe.enumerated() {
                ctx.fill(Path(CGRect(x: 37 + CGFloat(i) * 2, y: 38, width: 2, height: 7.5)), with: .color(c))
            }
        }
        lens(42, 29, 9.5)
        fill(Path(ellipseIn: CGRect(x: 17, y: 26, width: 8, height: 8)), Color(red: 0.84, green: 0.16, blue: 0.11))   // pulsante rosso
        box(14, 45.5, 56, 3.5, Color(white: 0.08), r: 1)             // la fessura da cui esce la fotografia
    }
}

/// Un obiettivo visto di fianco: lungo quanto la sua focale, largo quanto la sua luminosità.
struct LensGlyph: View {
    let lens: Lens
    /// Focale equivalente sul formato in uso: decide la lunghezza del disegno.
    let equivalent: Double
    var chrome = false

    var body: some View {
        Canvas { ctx, size in
            let ink = Ink.print
            let body = chrome ? Color(white: 0.84) : Color(white: 0.13)
            let detail = chrome ? ink.opacity(0.75) : Color(white: 0.62)
            let t = max(0, min(1, (log2(max(equivalent, 14)) - log2(14)) / (log2(400) - log2(14))))
            let length = 20 + 46 * CGFloat(t)
            let front = max(8, min(17, 17.5 - 3.3 * CGFloat(log2(max(lens.maxAperture, 0.9)))))
            let rear: CGFloat = 9.5
            let x0 = (size.width - length) / 2 + 2, cy = size.height / 2
            let x1 = x0 + length

            func outline(_ p: Path, _ c: Color) {
                ctx.fill(p, with: .color(c))
                ctx.stroke(p, with: .color(ink), style: StrokeStyle(lineWidth: 1.1, lineJoin: .round))
            }
            // innesto
            outline(Path(roundedRect: CGRect(x: x0 - 4, y: cy - rear + 1.5, width: 4.5, height: rear * 2 - 3), cornerRadius: 0.8), Color(white: 0.80))
            // vetro frontale che sporge
            outline(Path(ellipseIn: CGRect(x: x1 - 3.5, y: cy - front + 2.5, width: 7, height: front * 2 - 5)), Color(red: 0.14, green: 0.18, blue: 0.32))
            // barilotto: stretto all'innesto, si allarga verso la lente frontale
            var b = Path()
            let neck = x0 + length * 0.30, flare = x0 + length * 0.50
            b.move(to: CGPoint(x: x0, y: cy - rear))
            b.addLine(to: CGPoint(x: neck, y: cy - rear))
            b.addLine(to: CGPoint(x: flare, y: cy - front))
            b.addLine(to: CGPoint(x: x1, y: cy - front))
            b.addLine(to: CGPoint(x: x1, y: cy + front))
            b.addLine(to: CGPoint(x: flare, y: cy + front))
            b.addLine(to: CGPoint(x: neck, y: cy + rear))
            b.addLine(to: CGPoint(x: x0, y: cy + rear))
            b.closeSubpath()
            outline(b, body)
            // ghiera dei diaframmi
            ctx.stroke(Path { p in p.move(to: CGPoint(x: x0 + length * 0.16, y: cy - rear)); p.addLine(to: CGPoint(x: x0 + length * 0.16, y: cy + rear)) },
                       with: .color(detail), lineWidth: 0.7)
            // ghiera di messa a fuoco, zigrinata
            let k0 = flare + 2, k1 = x1 - max(4, length * 0.14)
            // uno zoom ha due ghiere: quella delle focali e quella del fuoco, con un collare liscio in mezzo
            let collar: ClosedRange<CGFloat>? = lens.isZoom && k1 - k0 > 13 ? (k0 + (k1 - k0) * 0.46)...(k0 + (k1 - k0) * 0.46 + 4.2) : nil
            var x = k0
            while x < k1 {
                if let collar, collar.contains(x) { x += 2.1; continue }
                ctx.stroke(Path { p in p.move(to: CGPoint(x: x, y: cy - front + 1.2)); p.addLine(to: CGPoint(x: x, y: cy + front - 1.2)) },
                           with: .color(detail.opacity(0.8)), lineWidth: 0.6)
                x += 2.1
            }
            if let collar {
                for edge in [collar.lowerBound - 0.9, collar.upperBound + 0.4] {
                    ctx.stroke(Path { p in p.move(to: CGPoint(x: edge, y: cy - front)); p.addLine(to: CGPoint(x: edge, y: cy + front)) },
                               with: .color(detail), lineWidth: 0.7)
                }
            }
            ctx.stroke(Path { p in p.move(to: CGPoint(x: k1 + 1.5, y: cy - front)); p.addLine(to: CGPoint(x: k1 + 1.5, y: cy + front)) },
                       with: .color(detail), lineWidth: 0.7)
            // riflesso lungo il barilotto
            ctx.stroke(Path { p in p.move(to: CGPoint(x: x0 + 2, y: cy - rear + 2.6)); p.addLine(to: CGPoint(x: neck - 1, y: cy - rear + 2.6)) },
                       with: .color(.white.opacity(chrome ? 0.9 : 0.28)), lineWidth: 1)
        }
        .frame(width: 84, height: 40)
        .accessibilityHidden(true)
    }
}
