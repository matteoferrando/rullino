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

    /// Da diottrie a metri: zero è l'infinito.
    public static func meters(_ diopters: Double) -> Double {
        diopters > 1e-6 ? 1 / diopters : .infinity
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

    /// Le distanze su cui la ghiera si ferma quando la si gira a tacche (dal Controllo fotocamera, o con VoiceOver),
    /// dalla più vicina all'infinito.
    public static func stops(lens: Lens, camera: Camera, format: FilmFormat) -> [Double] {
        let near = closest(lens: lens, camera: camera, format: format)
        // oltre una certa distanza la scala salta all'infinito: prima sulle focali corte, più tardi sulle lunghe
        // (conta la focale vera, non l'angolo: è lei che decide quanto gira l'elicoide)
        let far = max(3, lens.focalEnd / 5)
        var list = engraved.filter { $0 >= near - 0.001 && $0 <= far + 0.001 }
        if camera.focusing == .scale { list.removeAll { skippedOnScale.contains($0) && $0 != near } }
        return list + [.infinity]
    }

    /// Le distanze da incidere su una ghiera che scorre senza scatti. La ghiera gira in proporzione alle diottrie,
    /// come un elicoide: le distanze lontane cadono fitte, quelle vicine larghe. Si incide solo dove c'è posto.
    /// - Parameters:
    ///   - near: la distanza minima, in metri.
    ///   - estimated: scala a stima, con meno distanze.
    ///   - room: lo spazio che serve a un numero, in rapporto alla corsa intera della ghiera.
    public static func engravings(near: Double, estimated: Bool = false, room: Double) -> [Double] {
        let top = diopters(near)
        guard top > 0 else { return [.infinity] }
        /// Dove cade una distanza lungo la corsa: 0 alla minima, 1 all'infinito.
        func place(_ meters: Double) -> Double { 1 - diopters(meters) / top }
        var kept: [Double] = [.infinity]
        var last = 1.0
        for meters in engraved.reversed() where meters > near + 0.001 {
            if estimated, skippedOnScale.contains(meters) { continue }
            let p = place(meters)
            // deve starci, e deve restare posto per la distanza minima, che si incide sempre
            guard last - p >= room, p >= room else { continue }
            kept.append(meters)
            last = p
        }
        kept.append(near)
        return kept.reversed()
    }

    /// Come si scrive una distanza sulla ghiera: «0,45», «1,2», «10», «∞».
    public static func label(_ meters: Double) -> String {
        guard meters.isFinite else { return "∞" }
        if meters >= 10 || meters == meters.rounded() { return String(Int(meters.rounded())) }
        let text = String(format: "%.2f", meters).replacingOccurrences(of: ".", with: ",")
        return text.hasSuffix("0") ? String(text.dropLast()) : text
    }

    /// Come si dice a voce dove sta una ghiera che scorre: «1,35», «4,2», «12», «∞».
    public static func reading(_ meters: Double) -> String {
        guard meters.isFinite, meters < 60 else { return "∞" }
        if meters >= 10 { return String(Int(meters.rounded())) }
        let text = String(format: meters < 2 ? "%.2f" : "%.1f", meters).replacingOccurrences(of: ".", with: ",")
        if text.hasSuffix(",00") { return String(text.dropLast(3)) }
        if text.hasSuffix(",0") { return String(text.dropLast(2)) }
        return text.contains(",") && text.hasSuffix("0") ? String(text.dropLast()) : text
    }

    /// La tacca più vicina a una distanza data in diottrie.
    public static func nearest(to diopters: Double, in stops: [Double]) -> Double {
        stops.min { abs(Self.diopters($0) - diopters) < abs(Self.diopters($1) - diopters) } ?? .infinity
    }

    // MARK: - Lo scarto fra la ghiera e il soggetto

    /// Di quanto il telefono può sbagliare la distanza, in diottrie: una piccola parte della corsa della sua lente.
    /// L'obiettivo principale, che arriva a venti centimetri, non distingue sette metri dall'infinito;
    /// un tele che parte da un metro sì.
    public static func tolerance(minimumFocus: Double) -> Double {
        guard minimumFocus > 0 else { return 0.12 }
        return min(1.2, max(0.04, 0.022 / minimumFocus))
    }

    /// Quello che il sensore delle distanze (il LiDAR) vede al centro dell'inquadratura: la distanza tipica, in diottrie.
    /// - Parameter window: le disparità (1 / metri) lette nella finestrella centrale, come arrivano dal sensore.
    /// - Returns: vuoto se il sensore lì non ha visto abbastanza (vetri, specchi, cielo).
    public static func sensed(_ window: [Float]) -> Double? {
        // fuori dalla sua portata il sensore lascia buchi; sotto i dieci centimetri non misura
        let good = window.filter { $0.isFinite && $0 > 0 && $0 <= 10 }.sorted()
        guard good.count >= 9, good.count * 5 >= window.count * 3 else { return nil }
        // la mediana non si lascia ingannare da un bordo che attraversa la finestrella
        return Double(good[good.count / 2])
    }

    /// Di quanto può sbagliare il sensore delle distanze, in diottrie. Da vicino misura bene; oltre i cinque metri
    /// tira a indovinare, e oltre i dieci quello che dice vale come infinito.
    public static func sensorTolerance(_ diopters: Double) -> Double {
        diopters < 0.1 ? 0.11 : max(0.03, 0.04 * diopters, 0.065 - 0.15 * diopters)
    }

    /// La distanza del soggetto da tenere per buona. Il telefono non sta mai fermo del tutto: finché la nuova lettura
    /// somiglia a quella di prima si tiene quella, così l'aiuto nel mirino non trema.
    public static func hold(previous: Double?, new: Double, tolerance: Double) -> Double {
        guard let previous else { return new }
        return abs(new - previous) < tolerance * 0.5 ? previous : new
    }

    /// Di quanto la ghiera è fuori fuoco, in diottrie: zero quando è a fuoco, positivo se è regolata più vicino
    /// del soggetto.
    /// - Parameters:
    ///   - ring: dove sta la ghiera.
    ///   - subject: dove il telefono ha trovato il soggetto.
    ///   - tolerance: di quanto il telefono può sbagliare la distanza (vedi `tolerance(minimumFocus:)`).
    ///   - forgiving: sulla fotografia l'incertezza del telefono va a favore di chi fotografa; nel mirino no,
    ///     perché lì l'aiuto deve scattare a fuoco in un punto preciso.
    ///   - estimated: scala a stima, senza aiuti nel mirino: va bene anche la distanza accanto.
    public static func miss(ring: Double, subject: Double, tolerance: Double, forgiving: Bool, estimated: Bool = false) -> Double {
        var slack = forgiving ? tolerance : 0
        if estimated { slack = max(slack, 0.25 * subject + 0.08) }
        // un soggetto che il telefono non distingue dall'infinito è a fuoco da lì all'infinito
        let far = subject <= tolerance ? 0 : max(0, subject - slack)
        let near = subject + slack
        if ring > near { return ring - near }
        if ring < far { return ring - far }
        return 0
    }

    /// Metà della profondità di campo sulla scala delle distanze, in diottrie: quello che sta entro questo scarto
    /// dal punto di fede viene nitido. È la scala incisa accanto alle distanze sulle ottiche vere.
    public static func depth(focal: Double, aperture: Double, format: FilmFormat) -> Double {
        guard focal > 0 else { return 0 }
        let circle = format.diagonal / 1500
        return 1000 * max(aperture, 0.5) * circle / (focal * focal)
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

/// La scala delle distanze della lente del telefono, che fa da telemetro.
///
/// Il telefono non dice a che distanza ha messo a fuoco: dice dove sta la sua lente, da 0 (la distanza minima)
/// a 1 (fine corsa). Il fine corsa però non è l'infinito: la lente può andare oltre, e l'infinito cade prima,
/// in un punto diverso da telefono a telefono. Dove cade lo si impara guardando lavorare l'autofocus:
/// è il punto più avanzato su cui la lente torna a fermarsi spesso, perché tutto quello che è lontano sta lì.
public struct LensScale: Codable, Equatable, Sendable {
    /// Dove cade l'infinito finché non lo si è visto: la misura che si trova sugli iPhone recenti.
    public static let prior = 0.82
    /// Fuori da questi limiti un mucchio di letture non è l'infinito: è un soggetto vicino guardato a lungo.
    static let plausible = 0.70...0.995
    static let bins = 100

    /// Quante volte la lente si è fermata in ciascun centesimo della corsa.
    public private(set) var counts: [Float]
    public private(set) var total: Float

    public init() {
        counts = Array(repeating: 0, count: Self.bins)
        total = 0
    }

    /// La lente si è fermata qui.
    public mutating func observe(_ position: Double) {
        guard position.isFinite, counts.count == Self.bins else { return }
        let i = min(Self.bins - 1, max(0, Int(position * Double(Self.bins))))
        counts[i] += 1
        total += 1
        // le letture vecchie pesano via via di meno: la lente si sposta col caldo
        if total > 24_000 {
            for j in counts.indices { counts[j] *= 0.5 }
            total *= 0.5
        }
    }

    /// La posizione della lente che vale l'infinito.
    public var infinity: Double {
        guard counts.count == Self.bins, total >= 120 else { return Self.prior }
        // un mucchio conta se la lente ci si è fermata per qualche secondo, e non per caso
        let heap = max(60, total * 0.015), single = max(12, total * 0.004)
        for i in stride(from: Self.bins - 1, through: 0, by: -1) where counts[i] >= single {
            let around = counts[max(0, i - 1)] + counts[i] + (i + 1 < Self.bins ? counts[i + 1] : 0)
            guard around >= heap else { continue }
            // il bordo lontano del mucchio più avanzato
            let edge = Double(i + 1) / Double(Self.bins)
            return Self.plausible.contains(edge) ? edge : (edge > Self.plausible.upperBound ? Self.plausible.upperBound : Self.prior)
        }
        return Self.prior
    }

    /// La distanza a cui il telefono ha messo a fuoco, in diottrie, dalla posizione della sua lente
    /// e dalla sua distanza minima in metri.
    public func diopters(position: Double, minimumFocus: Double) -> Double {
        Self.diopters(position: position, minimumFocus: minimumFocus, infinity: infinity)
    }

    public static func diopters(position: Double, minimumFocus: Double, infinity: Double) -> Double {
        guard minimumFocus > 0, infinity > 0 else { return 0 }
        let p = min(max(position, 0), 1)
        return max(0, 1 - p / infinity) / minimumFocus
    }
}
