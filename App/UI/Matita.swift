import SwiftUI

// La matita grassa rossa con cui si segnano i provini: ovali attorno alle pose buone,
// i tagli da fare in stampa, due parole di appunto.

extension Ink {
    /// Matita grassa rossa: sul nero del foglio dei provini deve leggersi.
    static let pencil = Color(red: 0.94, green: 0.29, blue: 0.21)
}

extension Font {
    /// Scritto a mano.
    static func pencil(_ size: CGFloat) -> Font { .custom("BradleyHandITCTT-Bold", fixedSize: size) }
}

extension UUID {
    /// Un numero che resta lo stesso da un avvio all'altro: i segni a mano di una posa non cambiano mai forma.
    var seed: UInt64 {
        let b = uuid
        let bytes = [b.0, b.1, b.2, b.3, b.4, b.5, b.6, b.7, b.8, b.9, b.10, b.11, b.12, b.13, b.14, b.15]
        var out: UInt64 = 0xCBF29CE484222325
        for byte in bytes { out = (out ^ UInt64(byte)) &* 0x100000001B3 }
        return out | 1
    }
}

/// Un ovale tracciato a mano: non chiude mai bene, e non è mai due volte uguale. Ma per la stessa posa è sempre lui.
struct PencilRing: Shape {
    var seed: UInt64

    func path(in rect: CGRect) -> Path {
        var dice = Dice(seed &* 0x9E3779B97F4A7C15 | 1)
        let cx = rect.midX, cy = rect.midY
        let rx = rect.width / 2, ry = rect.height / 2
        let start = -CGFloat.pi * (0.55 + dice.next() * 0.25)        // parte in alto a sinistra…
        let sweep = 2 * CGFloat.pi * (1.05 + dice.next() * 0.10)     // …e chiude sorpassando l'inizio
        let wob1 = 0.030 + dice.next() * 0.030, ph1 = dice.next() * 6.28
        let wob2 = 0.012 + dice.next() * 0.018, ph2 = dice.next() * 6.28
        let drift = 0.05 + dice.next() * 0.05                        // girando, la mano si allarga
        let tilt = (dice.next() - 0.5) * 0.10
        var p = Path()
        let n = 80
        for i in 0...n {
            let t = CGFloat(i) / CGFloat(n)
            let a = start + sweep * t
            let k = 1 + wob1 * sin(a * 2 + ph1) + wob2 * sin(a * 3 + ph2) + drift * (t - 0.5)
            let x0 = cos(a) * rx * k, y0 = sin(a) * ry * k
            let point = CGPoint(x: cx + x0 * cos(tilt) - y0 * sin(tilt), y: cy + x0 * sin(tilt) + y0 * cos(tilt))
            if i == 0 { p.move(to: point) } else { p.addLine(to: point) }
        }
        return p
    }
}

/// Il taglio da fare in stampa, segnato sul provino: quattro righe tirate a mano che si incrociano agli angoli.
struct PencilBox: Shape {
    var seed: UInt64
    /// La parte del fotogramma che si stampa (frazioni, origine in alto a sinistra).
    var crop: PrintCrop

    func path(in rect: CGRect) -> Path {
        var dice = Dice(seed &* 0xD1B54A32D192ED03 | 1)
        let box = CGRect(x: rect.minX + CGFloat(crop.x) * rect.width, y: rect.minY + CGFloat(crop.y) * rect.height,
                         width: CGFloat(crop.w) * rect.width, height: CGFloat(crop.h) * rect.height)
        let over = min(box.width, box.height) * 0.05 + 2
        let corners = [CGPoint(x: box.minX, y: box.minY), CGPoint(x: box.maxX, y: box.minY),
                       CGPoint(x: box.maxX, y: box.maxY), CGPoint(x: box.minX, y: box.maxY)]
        var p = Path()
        for i in 0..<4 {
            let a = corners[i], b = corners[(i + 1) % 4]
            let length = max(hypot(b.x - a.x, b.y - a.y), 1)
            let dx = (b.x - a.x) / length, dy = (b.y - a.y) / length
            let before = over * (0.4 + dice.next()), after = over * (0.4 + dice.next())
            let slip = (dice.next() - 0.5) * 1.6      // la riga non è mai proprio parallela al bordo
            p.move(to: CGPoint(x: a.x - dx * before - dy * slip, y: a.y - dy * before + dx * slip))
            p.addLine(to: CGPoint(x: b.x + dx * after + dy * slip, y: b.y + dy * after - dx * slip))
        }
        return p
    }
}

extension Shape {
    /// Il tratto della matita grassa: largo, tondo, un po' ceroso.
    func pencilStroke(_ width: CGFloat = 2.2) -> some View {
        stroke(Ink.pencil.opacity(0.94), style: StrokeStyle(lineWidth: width, lineCap: .round, lineJoin: .round))
            .overlay(stroke(Color(red: 1, green: 0.62, blue: 0.52).opacity(0.35), style: StrokeStyle(lineWidth: width * 0.3, lineCap: .round)))
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}
