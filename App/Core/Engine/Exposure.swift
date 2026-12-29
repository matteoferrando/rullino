import Foundation

/// Aritmetica dell'esposizione: scale di tempi e diaframmi, valori EV, esposimetro.
public enum Exposure {
    static let fullStops: [Double] = [1, 1.4, 2, 2.8, 4, 5.6, 8, 11, 16, 22, 32, 45, 64, 90]
    static let shutterSteps: [Double] = [
        1.0 / 8000, 1.0 / 4000, 1.0 / 2000, 1.0 / 1000, 1.0 / 500, 1.0 / 250, 1.0 / 125, 1.0 / 60,
        1.0 / 30, 1.0 / 15, 1.0 / 8, 1.0 / 4, 1.0 / 2, 1, 2, 4, 8, 15, 30,
    ]

    /// La posa B sulla ghiera dei tempi: l'otturatore resta aperto finché si tiene premuto.
    public static let bulb: Double = 3600
    public static func isBulb(_ t: Double) -> Bool { t >= 3000 }

    /// Diaframmi incisi sulla ghiera di un'ottica, dal più aperto al più chiuso.
    public static func apertures(for lens: Lens) -> [Double] {
        if lens.maxAperture >= lens.minAperture { return [lens.maxAperture] }
        var out = [lens.maxAperture]
        for f in fullStops where f <= lens.minAperture * 1.05 {
            // si saltano gli stop interi troppo vicini alla massima apertura (es. f/2 dopo f/1.8)
            if 2 * log2(f / lens.maxAperture) >= 0.45 { out.append(f) }
        }
        return out
    }

    /// Tempi disponibili sulla ghiera di una fotocamera, dal più rapido al più lento.
    public static func shutters(for camera: Camera) -> [Double] {
        let s = camera.shutter
        var out = shutterSteps.filter { $0 >= s.fastest * 0.97 && $0 <= s.slowest * 1.03 }
        // tempi massimi "fuori scala" (1/400, 1/300…) vanno aggiunti in testa
        if let first = out.first, first > s.fastest * 1.15 { out.insert(s.fastest, at: 0) }
        if out.isEmpty { out = [s.fastest] }
        if s.bulb { out.append(bulb) }
        return out
    }

    public static func label(aperture f: Double) -> String { "f/" + ring(aperture: f) }

    /// Il mezzo stop più vicino: gli automatismi regolano il diaframma in continuo, ma il mirino mostra valori tondi.
    public static func rounded(aperture f: Double) -> Double {
        let halves: [Double] = [1, 1.2, 1.4, 1.7, 2, 2.4, 2.8, 3.5, 4, 4.8, 5.6, 6.7, 8, 9.5, 11, 13, 16, 19, 22, 27, 32, 38, 45, 54, 64, 90]
        return halves.min { abs(log2($0 / f)) < abs(log2($1 / f)) } ?? f
    }

    /// Solo il numero, come inciso sulla ghiera.
    public static func ring(aperture f: Double) -> String {
        // sotto f/1 servono due decimali: 0,95 non è 0,9
        let v = f >= 10 || f == f.rounded() ? String(format: "%.0f", f) : String(format: f < 1 ? "%.2f" : "%.1f", f)
        return v.replacingOccurrences(of: ".", with: ",")
    }

    public static func label(shutter t: Double) -> String {
        if isBulb(t) { return "B" }
        if t >= 0.75 { return String(format: "%.0f″", t) }
        return "1/" + String(format: "%.0f", (1 / t).rounded())
    }

    /// Solo il denominatore, come sulla ghiera dei tempi.
    public static func ring(shutter t: Double) -> String {
        if isBulb(t) { return "B" }
        if t >= 0.75 { return String(format: "%.0f″", t) }
        return String(format: "%.0f", (1 / t).rounded())
    }

    /// EV di una coppia tempo/diaframma.
    public static func ev(aperture n: Double, shutter t: Double) -> Double {
        log2(n * n / t)
    }

    /// EV della scena (riferito a ISO 100) dai valori di esposizione automatica del telefono.
    public static func sceneEV(aperture n: Double, shutter t: Double, iso: Double) -> Double {
        log2(n * n / t) - log2(iso / 100)
    }

    /// Lettura dell'esposimetro in stop: + = sovraesposizione con le regolazioni correnti.
    public static func meterDelta(sceneEV: Double, ei: Double, aperture: Double, shutter: Double,
                                  filterStops: Double) -> Double {
        sceneEV - filterStops + log2(ei / 100) - ev(aperture: aperture, shutter: shutter)
    }

    /// Tempo che darebbe l'esposizione corretta (prima di arrotondarlo alla ghiera).
    public static func idealShutter(sceneEV: Double, ei: Double, aperture: Double, filterStops: Double,
                                    compensation: Double) -> Double {
        let ev = sceneEV - filterStops + log2(ei / 100) - compensation
        return aperture * aperture / pow(2, ev)
    }

    public static func nearest(_ v: Double, in list: [Double]) -> Double {
        list.min(by: { abs(log2($0 / v)) < abs(log2($1 / v)) }) ?? v
    }

    /// Sensibilità impostata sulla fotocamera quando si tira o si trattiene lo sviluppo.
    public static func exposureIndex(iso: Int, push: Int) -> Double {
        Double(iso) * pow(2, Double(push))
    }

    /// Descrizione a parole di una luce, per chi misura "a occhio".
    public static func describe(sceneEV ev: Double) -> String {
        switch ev {
        case 15.5...: return "Sole pieno su neve o sabbia"
        case 14.5..<15.5: return "Sole pieno"
        case 13.5..<14.5: return "Sole velato"
        case 12.5..<13.5: return "Nuvoloso luminoso"
        case 11.5..<12.5: return "Coperto, ombra aperta"
        case 9.5..<11.5: return "Tramonto, ombra profonda"
        case 7.5..<9.5: return "Interni molto luminosi"
        case 5.5..<7.5: return "Interni di casa"
        case 3.5..<5.5: return "Strada di notte"
        default: return "Buio"
        }
    }
}
