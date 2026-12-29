import Foundation
import simd

/// Una fotocamera del catalogo (dati in Resources/cameras*.json).
public struct Camera: Codable, Identifiable, Hashable, Sendable {
    public struct Shutter: Codable, Hashable, Sendable {
        /// Tempo più rapido, in secondi (1/4000 = 0.00025).
        public let fastest: Double
        /// Tempo cronometrato più lungo, in secondi.
        public let slowest: Double
        public let bulb: Bool
        public let kind: String
    }
    public struct FixedExposure: Codable, Hashable, Sendable {
        public let aperture: Double
        public let shutter: Double
    }

    public let id: String
    public let brand: String
    public let model: String
    public let year: Int
    /// slr, rangefinder, compact, half-frame, panoramic, tlr, mf-slr, mf-rangefinder, folding, large-format, toy, instant, disposable, pocket
    public let type: String
    public let filmType: String
    public let formats: [String]
    public let mount: String?
    public let lens: String?
    public let shutter: Shutter
    /// Modi nativi: M, A, S, P. ["P"] = solo automatica.
    public let modes: [String]
    public let fixedExposure: FixedExposure?
    public let meter: String
    /// slr, rangefinder, waist (pozzetto), ground-glass (vetro smerigliato), direct
    public let viewfinder: String
    public let dateBack: Bool
    public let flash: Bool
    public let lightLeak: Double
    public let sound: String
    public let blurb: String
    /// Come si mette a fuoco: af (da sola), scale (a stima, sulla scala delle distanze), fixed (fuoco fisso).
    /// Vuoto = a mano guardando nel mirino: telemetro, stigmometro o vetro smerigliato.
    public var focus: String? = nil

    public enum Focusing: String, Sendable { case auto = "af", manual, scale, fixed }
    public var focusing: Focusing { focus.flatMap(Focusing.init(rawValue:)) ?? .manual }

    public var name: String { "\(brand) \(model)" }
    /// L'utente può scegliere tempo e diaframma?
    public var allowsManual: Bool { fixedExposure == nil && modes != ["P"] }
    public var hasInterchangeableLenses: Bool { mount != nil }
}

/// Un'ottica del catalogo (dati in Resources/lenses*.json).
public struct Lens: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    /// Id dell'innesto, oppure "fixed" per le ottiche non intercambiabili.
    public let mount: String
    public let brand: String
    public let name: String
    /// La focale. Per uno zoom: in catalogo la più corta, in uso quella su cui è regolato (vedi `at(focal:)`).
    public private(set) var focal: Double
    /// L'apertura massima a quella focale.
    public private(set) var maxAperture: Double
    public let minAperture: Double
    public let blades: Int
    public let year: Int
    /// none, single, multi
    public let coating: String
    public let sharpness: Double
    public let softOpen: Double
    public let cornerSoft: Double
    /// Caduta di luce agli angoli a tutta apertura, in stop.
    public let vignette: Double
    /// Frazione agli angoli: positiva = barile, negativa = cuscinetto.
    public private(set) var distortion: Double
    public let ca: Double
    public let flare: Double
    public let swirl: Double
    public let contrast: Double
    public let warmth: Double
    public let blurb: String
    /// Zoom: la focale più lunga. Vuota nelle ottiche a focale fissa.
    public var focalLong: Double? = nil
    /// Zoom a luminosità variabile: l'apertura massima alla focale più lunga.
    public var maxApertureLong: Double? = nil
    /// Zoom: la distorsione alla focale più lunga (di solito a cuscinetto). Vuota = come alla più corta.
    public var distortionLong: Double? = nil
    /// Zoom a scatti: le sole focali su cui si ferma.
    public var focalSteps: [Double]? = nil
    /// Zoom a motore, comandato da un bilanciere o da una levetta W/T: quello delle compatte. Vuoto = ghiera da girare a mano.
    public var powerZoom: Bool? = nil
    /// Com'è lo zoom alla focale più corta, ricordato quando è regolato altrove. Mai nel catalogo.
    public private(set) var wideEnd: WideEnd? = nil

    public struct WideEnd: Codable, Hashable, Sendable {
        public var focal: Double
        public var maxAperture: Double
        public var distortion: Double
    }

    // la stessa ottica regolata sulla stessa focale è la stessa cosa
    public static func == (a: Lens, b: Lens) -> Bool { a.id == b.id && a.focal == b.focal }
    public func hash(into hasher: inout Hasher) {
        hasher.combine(id)
        hasher.combine(focal)
    }
}

extension Lens {
    /// Le focali classiche: su uno zoom sono le prime a essere incise.
    private static let classic: [Double] = [17, 20, 24, 28, 35, 50, 70, 85, 105, 135, 200, 300]
    /// Le focali tonde che riempiono i salti più lunghi fra una classica e l'altra.
    private static let engraved: [Double] = [18, 20, 21, 24, 28, 30, 35, 40, 45, 50, 55, 60, 65, 70, 75, 80, 85, 90, 100, 105,
                                             120, 135, 150, 180, 200, 250, 300, 350, 400]

    public var focalShort: Double { wideEnd?.focal ?? focal }
    public var focalEnd: Double { max(focalShort, focalLong ?? focalShort) }
    public var isZoom: Bool { focalEnd > focalShort * 1.02 }
    /// L'apertura massima alla focale più corta: quella incisa per prima sul barilotto.
    public var maxApertureShort: Double { wideEnd?.maxAperture ?? maxAperture }
    /// L'apertura massima alla focale più lunga.
    public var maxApertureEnd: Double { max(maxApertureShort, maxApertureLong ?? maxApertureShort) }

    /// Le focali su cui la ghiera dello zoom si ferma, dalla più corta alla più lunga.
    public var zoomStops: [Double] {
        let short = focalShort, long = focalEnd
        guard isZoom else { return [short] }
        if let steps = focalSteps, steps.count > 1 { return steps.sorted() }
        func between(_ list: [Double], _ a: Double, _ b: Double) -> [Double] { list.filter { $0 > a * 1.07 && $0 < b / 1.07 } }
        // gli estremi, le focali classiche che stanno nella corsa…
        var stops = [short] + between(Self.classic, short, long) + [long]
        // …e una focale tonda dove fra due tacche il salto è ancora lungo
        var filling = true
        while filling {
            filling = false
            for (a, b) in zip(stops, stops.dropFirst()) where b / a > 1.22 {
                let middle = (a * b).squareRoot()
                guard let fill = between(Self.engraved, a, b).min(by: { abs(log($0 / middle)) < abs(log($1 / middle)) }) else { continue }
                stops.append(fill)
                stops.sort()
                filling = true
                break
            }
        }
        return stops
    }

    /// La stessa ottica regolata su una focale: di lì sono la focale, la luminosità e la distorsione.
    /// Su un'ottica a focale fissa non cambia nulla. Senza focale, lo zoom torna alla più corta.
    public func at(focal wanted: Double?) -> Lens {
        guard isZoom else { return self }
        let wide = wideEnd ?? WideEnd(focal: focal, maxAperture: maxAperture, distortion: distortion)
        let long = focalEnd
        let target = wanted ?? wide.focal
        let f = zoomStops.min { abs(log($0 / target)) < abs(log($1 / target)) } ?? wide.focal
        let t = log(f / wide.focal) / log(long / wide.focal)
        var out = self
        out.wideEnd = wide
        out.focal = f
        // la luminosità cala con regolarità lungo la corsa; sulla ghiera si legge al decimo
        out.maxAperture = (wide.maxAperture * pow((maxApertureLong ?? wide.maxAperture) / wide.maxAperture, t) * 10).rounded() / 10
        out.distortion = wide.distortion + ((distortionLong ?? wide.distortion) - wide.distortion) * t
        return out
    }
}

/// Filtro da avvitare (o da infilare nel portafiltri) davanti all'ottica.
public struct LensFilter: Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let group: String
    /// Luce persa in stop (fattore filtro).
    public let stops: Double
    /// Trasmissione lineare per canale.
    public let rgb: SIMD3<Float>
    /// Diffusione 0…1.
    public var mist: Float = 0
    /// Digradante: trasmissione nella metà alta del fotogramma (in basso il filtro è trasparente).
    public var grad: SIMD3<Float>? = nil
    /// Cross‑screen: numero di raggi attorno alle luci puntiformi (4, 6, 8).
    public var star: Int = 0
    /// Sfocatura aggiunta ai bordi (centro nitido): vaselina, "center spot".
    public var corner: Float = 0
    /// Velo di nebbia: luce diffusa su tutta l'immagine.
    public var veil: Float = 0
    /// Polarizzatore: cieli più scuri e colori più saturi.
    public var polar: Float = 0
    /// Lascia passare solo l'infrarosso: serve una pellicola sensibile all'IR.
    public var infrared = false
    public let blurb: String
}

public enum Filters {
    public static let groups = ["Protezione", "Polarizzatore", "Conversione colore", "Bianco e nero", "Densità neutra",
                                "Digradanti", "Diffusione", "Effetti"]

    public static let all: [LensFilter] = CatalogData.filters(CatalogData.objects("filters"))
    private static let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    public static func get(_ id: String) -> LensFilter? { byID[id] }
}
