import Foundation

/// Ristampa: la parte del negativo che finisce sul foglio, con la fotografia dritta davanti a chi guarda.
/// Frazioni del fotogramma, origine in alto a sinistra.
public struct PrintCrop: Codable, Hashable, Sendable {
    public var x: Double
    public var y: Double
    public var w: Double
    public var h: Double

    public static let full = PrintCrop(x: 0, y: 0, w: 1, h: 1)
    /// Oltre questo ingrandimento, del negativo resta troppo poco per farne una stampa.
    public static let maxEnlargement = 3.0

    public init(x: Double, y: Double, w: Double, h: Double) {
        self.x = x; self.y = y; self.w = w; self.h = h
    }

    /// Sul foglio c'è tutto il negativo.
    public var isFull: Bool { w > 0.999 && h > 0.999 }

    /// Quanto è alzata la testa dell'ingranditore rispetto alla stampa di tutto il negativo:
    /// la grana cresce di altrettanto.
    public var enlargement: Double { 1 / max(w, h, 1e-6) }

    public var centre: (x: Double, y: Double) { (x + w / 2, y + h / 2) }

    /// Lo stesso ritaglio, riportato dentro il fotogramma e mai più piccolo del lecito.
    public func clamped() -> PrintCrop {
        let least = 1 / Self.maxEnlargement
        // se il ritaglio è troppo piccolo si allarga tenendo le proporzioni
        let grow = max(1, least / max(max(w, h), 1e-6))
        let cw = min(1, max(w * grow, 0.02)), ch = min(1, max(h * grow, 0.02))
        let c = centre
        let cx = min(max(c.x - cw / 2, 0), 1 - cw), cy = min(max(c.y - ch / 2, 0), 1 - ch)
        return PrintCrop(x: cx, y: cy, w: cw, h: ch)
    }

    /// Il ritaglio più grande con queste proporzioni, ingrandito quanto chiesto e centrato dove chiesto.
    /// - Parameters:
    ///   - aspect: larghezza / altezza del foglio.
    ///   - frame: larghezza / altezza del fotogramma dritto.
    public static func fitted(aspect: Double, frame: Double, enlargement: Double = 1, centre: (x: Double, y: Double) = (0.5, 0.5)) -> PrintCrop {
        let ratio = aspect / max(frame, 1e-6)      // larghezza / altezza in frazioni del fotogramma
        var w = 1.0, h = 1.0
        if ratio >= 1 { h = 1 / ratio } else { w = ratio }
        let e = min(max(enlargement, 1), maxEnlargement * max(w, h))
        w /= e; h /= e
        return PrintCrop(x: centre.x - w / 2, y: centre.y - h / 2, w: w, h: h).clamped()
    }

    /// Larghezza / altezza del foglio, dato il fotogramma dritto.
    public func aspect(frame: Double) -> Double { frame * w / max(h, 1e-6) }

    /// Lo stesso rettangolo sul fotogramma girato di quarti di giro in senso orario.
    public func rotated(clockwise degrees: Int) -> PrintCrop {
        switch ((degrees % 360) + 360) % 360 {
        case 90: return PrintCrop(x: 1 - (y + h), y: x, w: h, h: w)
        case 180: return PrintCrop(x: 1 - (x + w), y: 1 - (y + h), w: w, h: h)
        case 270: return PrintCrop(x: y, y: 1 - (x + w), w: h, h: w)
        default: return self
        }
    }
}

/// Mascherature e bruciature: zona per zona, quanta luce in più o in meno riceve il foglio sotto l'ingranditore.
/// È una griglia a maglie larghe, come l'ombra sfumata di una mano o di un cartoncino tenuti a mezz'aria.
/// Le celle seguono la fotografia dritta: righe dall'alto, colonne da sinistra.
public struct PrintMask: Codable, Hashable, Sendable {
    public var w: Int
    public var h: Int
    /// Una cella per zona: 128 = niente, sopra la stampa viene più chiara (mascherata), sotto più scura (bruciata).
    public var cells: Data

    /// Stop a fondo scala, in più o in meno.
    public static let reach = 2.0
    /// Una passata della mano.
    public static let pass = 1.0 / 3
    /// Celle sul lato lungo.
    public static let long = 40

    public init(w: Int, h: Int) {
        self.w = max(1, w); self.h = max(1, h)
        cells = Data(repeating: 128, count: self.w * self.h)
    }

    /// Una maschera vuota per un fotogramma con queste proporzioni (larghezza / altezza).
    public init(aspect: Double) {
        let a = max(aspect, 0.05)
        if a >= 1 {
            self.init(w: Self.long, h: max(4, Int((Double(Self.long) / a).rounded())))
        } else {
            self.init(w: max(4, Int((Double(Self.long) * a).rounded())), h: Self.long)
        }
    }

    public var isValid: Bool { w > 0 && h > 0 && cells.count == w * h }

    /// Nessuna zona è stata toccata.
    public var isNeutral: Bool { !isValid || !cells.contains { $0 != 128 } }

    /// Gli stop di una cella (+ = più chiara).
    public func stops(column: Int, row: Int) -> Double {
        guard isValid, column >= 0, column < w, row >= 0, row < h else { return 0 }
        return Self.stops(cells[cells.startIndex + row * w + column])
    }

    static func stops(_ cell: UInt8) -> Double { (Double(cell) - 128) / 127 * reach }

    static func cell(_ stops: Double) -> UInt8 {
        UInt8(min(255, max(1, (128 + stops / reach * 127).rounded())))
    }

    /// Gli stop in un punto del fotogramma (0…1), sfumati fra le celle vicine come li legge il motore.
    public func stops(u: Double, v: Double) -> Double {
        guard isValid else { return 0 }
        let fx = min(max(u * Double(w) - 0.5, 0), Double(w - 1)), fy = min(max(v * Double(h) - 0.5, 0), Double(h - 1))
        let x0 = Int(fx), y0 = Int(fy), x1 = min(x0 + 1, w - 1), y1 = min(y0 + 1, h - 1)
        let tx = fx - Double(x0), ty = fy - Double(y0)
        let top = stops(column: x0, row: y0) * (1 - tx) + stops(column: x1, row: y0) * tx
        let bottom = stops(column: x0, row: y1) * (1 - tx) + stops(column: x1, row: y1) * tx
        return top * (1 - ty) + bottom * ty
    }

    /// Lo scarto più forte, in stop.
    public var strongest: Double {
        guard isValid else { return 0 }
        return cells.map { abs(Self.stops($0)) }.max() ?? 0
    }

    /// La stessa maschera sul fotogramma girato di quarti di giro in senso orario.
    public func rotated(clockwise degrees: Int) -> PrintMask {
        guard isValid else { return self }
        let d = ((degrees % 360) + 360) % 360
        guard d != 0 else { return self }
        let src = [UInt8](cells)
        var out = PrintMask(w: d == 180 ? w : h, h: d == 180 ? h : w)
        var dst = [UInt8](repeating: 128, count: out.w * out.h)
        for row in 0..<out.h {
            for col in 0..<out.w {
                let (sc, sr): (Int, Int)
                switch d {
                case 90: (sc, sr) = (row, h - 1 - col)
                case 180: (sc, sr) = (w - 1 - col, h - 1 - row)
                default: (sc, sr) = (w - 1 - row, col)
                }
                dst[row * out.w + col] = src[sr * w + sc]
            }
        }
        out.cells = Data(dst)
        return out
    }
}

/// Una passata sul foglio: finché il dito non si alza, ogni zona prende al più la luce di una passata,
/// per quante volte ci si torni sopra. Per darne di più si ripassa.
public struct MaskStroke: Sendable {
    public enum Tool: String, CaseIterable, Sendable {
        /// Si tiene in ombra una zona: sulla stampa viene più chiara.
        case dodge
        /// Si dà altra luce a una zona: sulla stampa viene più scura.
        case burn
        /// Si torna com'era.
        case erase
    }

    public let tool: Tool
    /// Raggio dell'attrezzo, in frazioni del lato corto del fotogramma.
    public let radius: Double
    private let base: [UInt8]
    private let w: Int
    private let h: Int
    /// Quanto di una passata ha preso ogni cella (0…1).
    private var peak: [Float]

    public init(on mask: PrintMask, tool: Tool, radius: Double) {
        let m = mask.isValid ? mask : PrintMask(w: max(1, mask.w), h: max(1, mask.h))
        self.tool = tool
        self.radius = max(radius, 0.01)
        base = [UInt8](m.cells)
        w = m.w; h = m.h
        peak = [Float](repeating: 0, count: m.w * m.h)
    }

    /// Il dito passa da qui (frazioni del fotogramma dritto).
    public mutating func touch(u: Double, v: Double) {
        // le distanze si misurano sul lato corto: l'attrezzo è tondo anche su un fotogramma lungo
        let ax = w >= h ? Double(w) / Double(h) : 1, ay = h > w ? Double(h) / Double(w) : 1
        for row in 0..<h {
            let dy = ((Double(row) + 0.5) / Double(h) - v) * ay
            guard abs(dy) < radius else { continue }
            for col in 0..<w {
                let dx = ((Double(col) + 0.5) / Double(w) - u) * ax
                let d = (dx * dx + dy * dy).squareRoot() / radius
                guard d < 1 else { continue }
                // pieno al centro, sfumato verso il bordo: la penombra di un attrezzo tenuto a mezz'aria
                let t = min(1, (1 - d) / 0.65)
                let fall = Float(t * t * (3 - 2 * t))
                let i = row * w + col
                if fall > peak[i] { peak[i] = fall }
            }
        }
    }

    public var result: PrintMask {
        var out = PrintMask(w: w, h: h)
        var cells = base
        for i in 0..<cells.count where peak[i] > 0 {
            let before = PrintMask.stops(base[i])
            let k = Double(peak[i])
            let after: Double
            switch tool {
            case .dodge: after = min(PrintMask.reach, before + PrintMask.pass * k)
            case .burn: after = max(-PrintMask.reach, before - PrintMask.pass * k)
            case .erase: after = before * (1 - k)
            }
            cells[i] = PrintMask.cell(after)
        }
        out.cells = Data(cells)
        return out
    }
}
