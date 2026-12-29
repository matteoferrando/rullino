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
    public let focal: Double
    public let maxAperture: Double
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
    public let distortion: Double
    public let ca: Double
    public let flare: Double
    public let swirl: Double
    public let contrast: Double
    public let warmth: Double
    public let blurb: String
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
