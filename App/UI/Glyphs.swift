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
