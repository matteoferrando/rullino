import Foundation

/// La messa a fuoco a mano: la scala delle distanze di un'ottica, e di quanto la ghiera è lontana dal soggetto.
///
/// Le distanze si ragionano in diottrie (1 / metri): è così che si muove l'elicoide di un obiettivo, ed è in diottrie
/// che cresce il cerchio di confusione. L'infinito vale zero.
public enum ManualFocus {
    /// Le distanze che si trovano incise sui barilotti, in metri.
    public static let engraved: [Double] = [0.2, 0.25, 0.3, 0.35, 0.4, 0.45, 0.5, 0.6, 0.7, 0.8, 1, 1.2, 1.5, 2, 2.5, 3, 4, 5, 7, 10, 15, 30]
    /// Quelle che una scala a stima non riporta: chi stima a occhio non distingue 2 metri da 2 e mezzo.
    private static let skippedOnScale: Set<Double> = [0.35, 0.45, 2.5, 4, 7, 15]

    /// L'aiuto che il mirino dà per mettere a fuoco.
    public enum Aid: String, Sendable {
        /// Nessuno: si stima la distanza e la si riporta sulla ghiera.
        case none
        /// Stigmometro a immagine spezzata con la corona di microprismi: le reflex.
        case split
        /// Le due immagini del telemetro che si sovrappongono.
        case patch
        /// Il solo vetro smerigliato: si guarda quando l'immagine è nitida. Pozzetti e banchi ottici.
        case glass
    }

    /// Che aiuto dà il mirino di questa macchina a chi mette a fuoco a mano.
    public static func aid(for camera: Camera) -> Aid {
        guard camera.focusing == .manual else { return .none }
        switch camera.viewfinder {
        case "slr": return .split
        case "rangefinder": return .patch
        case "waist", "ground-glass": return .glass
        default: return .none
        }
    }

    /// La macchina ha una ghiera delle distanze da girare?
    public static func hasRing(_ camera: Camera) -> Bool {
        camera.focusing == .manual || camera.focusing == .scale
    }

    public static func diopters(_ meters: Double) -> Double {
        meters.isFinite && meters > 0 ? 1 / meters : 0
    }

    /// La distanza incisa più vicina a quella data (su scala logaritmica, come si legge una ghiera).
    static func snap(_ meters: Double) -> Double {
        engraved.min { abs(log($0 / meters)) < abs(log($1 / meters)) } ?? meters
    }

    /// La distanza minima di messa a fuoco, in metri. Il catalogo non la riporta: si ricava dal tipo di macchina
    /// e dalla focale, con le proporzioni che avevano le ottiche vere.
    public static func closest(lens: Lens, camera: Camera, format: FilmFormat) -> Double {
        let focal = lens.focalEnd
        let name = lens.name.lowercased()
        var d: Double
        if camera.focusing == .scale {
            d = max(0.9, focal * 0.018)
        } else if name.contains("macro") || name.contains("micro") {
            d = focal * 0.0045
        } else if format.diagonal > 140 {
            d = focal * 0.006                                   // banco ottico: il soffietto si allunga molto
        } else if camera.viewfinder == "rangefinder" {
            d = focal <= 52 ? 0.7 : (focal <= 92 ? 1.0 : 1.5)   // la base del telemetro non arriva più vicino
            if format.diagonal > 60 { d = max(d, 1.0) }
        } else if format.diagonal > 60 {
            d = focal * 0.011
        } else {
            d = max(0.25, focal * 0.009)
        }
        return snap(min(max(d, 0.2), 4))
    }

    /// Le distanze su cui la ghiera si ferma, dalla più vicina all'infinito.
    public static func stops(lens: Lens, camera: Camera, format: FilmFormat) -> [Double] {
        let near = closest(lens: lens, camera: camera, format: format)
        // oltre una certa distanza la scala salta all'infinito: prima sulle focali corte, più tardi sulle lunghe
        // (conta la focale vera, non l'angolo: è lei che decide quanto gira l'elicoide)
        let far = max(3, lens.focalEnd / 5)
        var list = engraved.filter { $0 >= near - 0.001 && $0 <= far + 0.001 }
        if camera.focusing == .scale { list.removeAll { skippedOnScale.contains($0) && $0 != near } }
        return list + [.infinity]
    }

    /// Come si scrive una distanza sulla ghiera: «0,45», «1,2», «10», «∞».
    public static func label(_ meters: Double) -> String {
        guard meters.isFinite else { return "∞" }
        if meters >= 10 || meters == meters.rounded() { return String(Int(meters.rounded())) }
        let text = String(format: "%.2f", meters).replacingOccurrences(of: ".", with: ",")
        return text.hasSuffix("0") ? String(text.dropLast()) : text
    }

    /// La tacca più vicina a una distanza data in diottrie.
    public static func nearest(to diopters: Double, in stops: [Double]) -> Double {
        stops.min { abs(Self.diopters($0) - diopters) < abs(Self.diopters($1) - diopters) } ?? .infinity
    }

    /// La tacca giusta per il soggetto. Finché il soggetto resta vicino a quella di prima non la cambia:
    /// l'autofocus del telefono oscilla, e la tacca giusta non deve saltare avanti e indietro.
    public static func target(subject diopters: Double, in stops: [Double], previous: Double?) -> Double {
        let best = nearest(to: diopters, in: stops)
        guard let previous, previous != best, stops.contains(previous) else { return best }
        let here = abs(Self.diopters(previous) - diopters), there = abs(Self.diopters(best) - diopters)
        let gap = abs(Self.diopters(previous) - Self.diopters(best))
        return here - there > gap * 0.3 ? best : previous
    }

    /// Di quanto la ghiera è fuori fuoco, in diottrie: zero sulla tacca giusta, positivo se è regolata più vicino
    /// del soggetto. Su una scala a stima anche la tacca accanto va bene: nessuno stima meglio di così.
    public static func error(ring: Double, target: Double, in stops: [Double], estimated: Bool = false) -> Double {
        guard ring != target else { return 0 }
        if estimated, let a = stops.firstIndex(of: ring), let b = stops.firstIndex(of: target), abs(a - b) <= 1 { return 0 }
        return diopters(ring) - diopters(target)
    }

    /// La distanza a cui il telefono ha messo a fuoco, in diottrie, dalla posizione della sua lente
    /// (0 = alla distanza minima, 1 = all'infinito) e dalla sua distanza minima in metri.
    public static func subjectDiopters(lensPosition: Double, minimumFocus: Double) -> Double {
        guard minimumFocus > 0 else { return 0 }
        return (1 - min(max(lensPosition, 0), 1)) / minimumFocus
    }

    /// Il piano su cui è regolata una macchina a fuoco fisso, in metri: l'iperfocale, ma mai oltre i tre metri,
    /// perché quelle macchine erano pensate per le persone a qualche passo.
    public static func fixedPlane(lens: Lens, format: FilmFormat) -> Double {
        let circle = format.diagonal / 1500
        let hyperfocal = lens.focal * lens.focal / (max(lens.maxAperture, 1) * circle) / 1000
        return min(max(hyperfocal, 1.5), 3)
    }

    /// Il diametro del cerchio di confusione sulla pellicola, in millimetri, per uno scarto di fuoco in diottrie.
    public static func circle(focal: Double, aperture: Double, error diopters: Double) -> Double {
        focal * focal * abs(diopters) / (max(aperture, 0.5) * 1000)
    }
}
