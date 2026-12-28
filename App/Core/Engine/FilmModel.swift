import Foundation
import simd

/// Bande di tinta su cui una pellicola può spostare colore, saturazione e luminosità.
public enum HueBand: Int, CaseIterable, Sendable {
    case red = 0, orange = 30, yellow = 60, green = 120, cyan = 180, blue = 240, magenta = 300
}

/// Regolazione di una banda: rotazione in gradi, moltiplicatore di saturazione, variazione di luminosità.
public struct HueAdjust: Hashable, Sendable {
    public var shift: Double
    public var sat: Double
    public var lum: Double
    public init(_ shift: Double = 0, _ sat: Double = 1, _ lum: Double = 0) {
        self.shift = shift; self.sat = sat; self.lum = lum
    }
}

/// La "resa" di un'emulsione: come registra la luce e come appare una volta stampata o scansionata.
public struct FilmLook: Hashable, Sendable {
    public enum Kind: Sendable { case color, bw }

    public var kind: Kind = .color

    // ── Ripresa ──
    /// Matrice 3×3 (per righe) RGB di scena → strati sensibili. nil = identità.
    public var preMix: [Float]? = nil
    /// Sensibilità spettrale per il bianco e nero.
    public var bwMix: SIMD3<Float> = [0.28, 0.55, 0.17]
    /// Sensibilità all'infrarosso 0…1: con un filtro IR il fogliame schiarisce e il cielo si chiude.
    public var infrared: Float = 0
    /// Latitudine in sottoesposizione, in stop, prima che le ombre si chiudano.
    public var latUnder: Float = 5.0
    /// Latitudine in sovraesposizione.
    public var latOver: Float = 8.0
    /// Differenze di latitudine per canale: danno dominanti nelle alte luci sovraesposte.
    public var latOverRGB: SIMD3<Float> = .zero
    /// Quanto la stampa/scansione compensa l'errore di esposizione (0 = diapositiva, nessuna compensazione).
    public var norm: Float = 0.8

    // ── Curva di stampa ──
    public var contrast: Double = 1.0
    /// Valore codificato del grigio medio.
    public var mid: Double = 0.46
    /// Nero massimo (D‑max).
    public var black: Double = 0.025
    /// Bianco della carta o della base.
    public var white: Double = 0.985
    /// Durezza del piede (alto = neri netti).
    public var toe: Double = 2.2
    /// Durezza della spalla (alto = luci che bruciano di colpo).
    public var shoulder: Double = 2.6
    /// Contrasto relativo per canale: produce incroci di colore tra ombre e luci.
    public var chContrast: SIMD3<Double> = [1, 1, 1]
    /// Bilanciamento per canale, in stop.
    public var chOffset: SIMD3<Double> = .zero

    // ── Colore ──
    /// Saturazione in esposizione (accoppiatori cromogeni).
    public var expSat: Double = 1.0
    public var saturation: Double = 1.0
    /// Dominante nelle ombre (valori codificati, ±0.05).
    public var shadowTint: SIMD3<Double> = .zero
    public var highlightTint: SIMD3<Double> = .zero
    public var hue: [HueBand: HueAdjust] = [:]
    /// Viraggio per il bianco e nero.
    public var tone: SIMD3<Double> = .zero

    // ── Grana, alone, nitidezza (usati dal motore, non dalla LUT) ──
    /// Ampiezza della grana in stop.
    public var grain: Float = 0.12
    /// Dimensione dei grumi in mm sulla pellicola.
    public var grainSize: Float = 0.028
    /// Quanto la grana è colorata (0 = monocromatica).
    public var grainChroma: Float = 0.55
    /// Alone attorno alle alte luci.
    public var halation: Float = 0.10
    public var halationColor: SIMD3<Float> = [1.0, 0.28, 0.06]
    /// Raggio dell'alone in mm.
    public var halationRadius: Float = 0.22
    /// Potere risolvente dell'emulsione, 0…1.
    public var acutance: Float = 0.8

    public init() {}

    /// Chiave stabile dei soli parametri che entrano nella LUT.
    public var lutKey: Int {
        var h = Hasher()
        h.combine(kind); h.combine(contrast); h.combine(mid); h.combine(black); h.combine(white)
        h.combine(toe); h.combine(shoulder); h.combine(chContrast); h.combine(chOffset)
        h.combine(expSat); h.combine(saturation); h.combine(shadowTint); h.combine(highlightTint)
        h.combine(hue); h.combine(tone)
        return h.finalize()
    }
}

/// Curva caratteristica e generazione della LUT 3D applicata dal motore.
///
/// Dominio: esposizione per canale in STOP rispetto al grigio medio (18%), dopo la
/// latitudine del negativo e la normalizzazione di stampa. Uscita: RGB codificato sRGB.
public enum FilmModel {
    public static let lutSize = 40
    public static let lutMin: Double = -10
    public static let lutMax: Double = 6
    /// Pendenza neutra, in valori codificati per stop, attorno al grigio medio.
    static let baseSlope = 0.145

    @inline(__always) static func hn(_ t: Double, _ n: Double) -> Double {
        t / pow(1 + pow(t, n), 1 / n)
    }

    /// Stop rispetto al grigio medio → valore codificato. Due semi‑sigmoidi raccordate al grigio medio.
    @inline(__always)
    public static func toneCurve(_ x: Double, mid: Double, slope: Double, black: Double, white: Double,
                                 toe: Double, shoulder: Double) -> Double {
        if x >= 0 {
            let range = white - mid
            return mid + range * hn(slope * x / range, shoulder)
        }
        let range = mid - black
        return mid - range * hn(-slope * x / range, toe)
    }

    private struct Bands {
        // [tinta, rotazione, saturazione, luminosità], ordinate e chiuse a 360°
        var rows: [(Double, Double, Double, Double)]
        init?(_ hue: [HueBand: HueAdjust]) {
            guard hue.values.contains(where: { $0.shift != 0 || $0.sat != 1 || $0.lum != 0 }) else { return nil }
            rows = HueBand.allCases.map { b in
                let a = hue[b] ?? HueAdjust()
                return (Double(b.rawValue), a.shift, a.sat, a.lum)
            }
            rows.append((360, rows[0].1, rows[0].2, rows[0].3))
        }
        func at(_ h: Double) -> (Double, Double, Double) {
            for i in 0..<(rows.count - 1) {
                let a = rows[i], b = rows[i + 1]
                if h >= a.0 && h <= b.0 {
                    let t = (h - a.0) / (b.0 - a.0)
                    return (a.1 + (b.1 - a.1) * t, a.2 + (b.2 - a.2) * t, a.3 + (b.3 - a.3) * t)
                }
            }
            return (0, 1, 0)
        }
    }

    @inline(__always) static func clamp01(_ v: Double) -> Double { v < 0 ? 0 : (v > 1 ? 1 : v) }

    /// Genera la LUT 3D (RGBA8): indice = ((b·N + g)·N + r)·4.
    public static func buildLUT(_ L: FilmLook) -> [UInt8] {
        let n = lutSize
        var data = [UInt8](repeating: 255, count: n * n * n * 4)
        let step = (lutMax - lutMin) / Double(n - 1)
        let slope = baseSlope * L.contrast
        let sR = slope * L.chContrast.x, sG = slope * L.chContrast.y, sB = slope * L.chContrast.z
        let bands = Bands(L.hue)
        let sq3 = 3.0.squareRoot()

        func color(_ xr0: Double, _ xg0: Double, _ xb0: Double) -> (Double, Double, Double) {
            var xr = xr0, xg = xg0, xb = xb0
            // 1 · saturazione in esposizione (lineare)
            if L.expSat != 1 {
                var er = pow(2, xr), eg = pow(2, xg), eb = pow(2, xb)
                let l = 0.2126 * er + 0.7152 * eg + 0.0722 * eb
                let floor = l * 0.02 + 1e-6
                er = max(l + (er - l) * L.expSat, floor)
                eg = max(l + (eg - l) * L.expSat, floor)
                eb = max(l + (eb - l) * L.expSat, floor)
                xr = log2(er); xg = log2(eg); xb = log2(eb)
            }
            // 2 · curva caratteristica per canale
            var r = toneCurve(xr + L.chOffset.x, mid: L.mid, slope: sR, black: L.black, white: L.white, toe: L.toe, shoulder: L.shoulder)
            var g = toneCurve(xg + L.chOffset.y, mid: L.mid, slope: sG, black: L.black, white: L.white, toe: L.toe, shoulder: L.shoulder)
            var b = toneCurve(xb + L.chOffset.z, mid: L.mid, slope: sB, black: L.black, white: L.white, toe: L.toe, shoulder: L.shoulder)
            // 3 · bande di tinta e saturazione finale
            let mx = max(r, g, b), mn = min(r, g, b), c = mx - mn
            var y = 0.299 * r + 0.587 * g + 0.114 * b
            if c > 1e-5 {
                var sat = L.saturation
                if let bands {
                    var h: Double
                    if mx == r { h = ((g - b) / c).truncatingRemainder(dividingBy: 6) }
                    else if mx == g { h = (b - r) / c + 2 }
                    else { h = (r - g) / c + 4 }
                    h *= 60
                    if h < 0 { h += 360 }
                    let (shift, bsat, blum) = bands.at(h)
                    if shift != 0 {
                        let a = shift * .pi / 180, cs = cos(a), sn = sin(a)
                        let k = (1 - cs) / 3, s3 = sn / sq3
                        let nr = (cs + k) * r + (k - s3) * g + (k + s3) * b
                        let ng = (k + s3) * r + (cs + k) * g + (k - s3) * b
                        let nb = (k - s3) * r + (k + s3) * g + (cs + k) * b
                        let dy = y - (0.299 * nr + 0.587 * ng + 0.114 * nb)
                        r = nr + dy; g = ng + dy; b = nb + dy
                    }
                    sat *= bsat
                    if blum != 0 {
                        let f = 1 + blum * min(c * 2.5, 1)
                        r *= f; g *= f; b *= f; y *= f
                    }
                }
                if sat != 1 {
                    r = y + (r - y) * sat; g = y + (g - y) * sat; b = y + (b - y) * sat
                }
            }
            // 4 · i coloranti hanno un limite: la saturazione in eccesso si comprime invece di tagliarsi
            y = clamp01(0.299 * r + 0.587 * g + 0.114 * b)
            let dr = r - y, dg = g - y, db = b - y
            var over = 0.0
            for d in [dr, dg, db] {
                if d > 1e-6 { over = max(over, d / max(1 - y, 1e-4)) }
                else if d < -1e-6 { over = max(over, -d / max(y, 1e-4)) }
            }
            if over > 0.7 {
                let k = (0.7 + 0.3 * hn((over - 0.7) / 0.3, 1.6)) / over
                r = y + dr * k; g = y + dg * k; b = y + db * k
            }
            // 5 · dominanti di ombre e luci
            let yc = clamp01(y)
            let ws = (1 - yc) * (1 - yc), wh = yc * yc
            r += L.shadowTint.x * ws + L.highlightTint.x * wh
            g += L.shadowTint.y * ws + L.highlightTint.y * wh
            b += L.shadowTint.z * ws + L.highlightTint.z * wh
            return (clamp01(r), clamp01(g), clamp01(b))
        }

        func mono(_ xr: Double, _ xg: Double, _ xb: Double) -> (Double, Double, Double) {
            let x = (xr + xg + xb) / 3 + L.chOffset.y
            let v = toneCurve(x, mid: L.mid, slope: slope, black: L.black, white: L.white, toe: L.toe, shoulder: L.shoulder)
            let m = 4 * v * (1 - v) // il viraggio agisce soprattutto sui mezzi toni
            let ws = (1 - v) * (1 - v), wh = v * v
            return (clamp01(v + L.tone.x * m + L.shadowTint.x * ws + L.highlightTint.x * wh),
                    clamp01(v + L.tone.y * m + L.shadowTint.y * ws + L.highlightTint.y * wh),
                    clamp01(v + L.tone.z * m + L.shadowTint.z * ws + L.highlightTint.z * wh))
        }

        let isBW = L.kind == .bw
        data.withUnsafeMutableBufferPointer { buf in
            var i = 0
            for bi in 0..<n {
                let xb = lutMin + Double(bi) * step
                for gi in 0..<n {
                    let xg = lutMin + Double(gi) * step
                    for ri in 0..<n {
                        let xr = lutMin + Double(ri) * step
                        let c = isBW ? mono(xr, xg, xb) : color(xr, xg, xb)
                        buf[i] = UInt8((c.0 * 255).rounded())
                        buf[i + 1] = UInt8((c.1 * 255).rounded())
                        buf[i + 2] = UInt8((c.2 * 255).rounded())
                        i += 4
                    }
                }
            }
        }
        return data
    }
}
