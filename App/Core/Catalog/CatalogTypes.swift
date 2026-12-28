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

    public static let all: [LensFilter] = [
        .init(id: "uv", name: "UV", group: "Protezione", stops: 0, rgb: [1.0, 0.99, 0.975],
              blurb: "Toglie un filo di foschia azzurra; di fatto un tappo trasparente che salva la lente frontale."),
        .init(id: "sky1b", name: "Skylight 1B", group: "Protezione", stops: 0, rgb: [1.0, 0.975, 0.95],
              blurb: "Appena rosato: scalda le ombre in montagna e al mare. Per anni è rimasto avvitato su ogni obiettivo."),

        .init(id: "pl", name: "Polarizzatore", group: "Polarizzatore", stops: 1.7, rgb: [1, 1, 1], polar: 1,
              blurb: "Ruotandolo si spengono i riflessi: cielo blu profondo, nuvole in rilievo, fogliame più saturo. Costa quasi due stop."),

        .init(id: "81a", name: "81A riscaldante", group: "Conversione colore", stops: 0.33, rgb: [1.0, 0.93, 0.80],
              blurb: "Scalda leggermente: ombre aperte e cieli coperti meno freddi."),
        .init(id: "81c", name: "81C riscaldante forte", group: "Conversione colore", stops: 0.5, rgb: [1.0, 0.88, 0.68],
              blurb: "Luce da tardo pomeriggio anche a mezzogiorno."),
        .init(id: "82a", name: "82A raffreddante", group: "Conversione colore", stops: 0.33, rgb: [0.86, 0.94, 1.0],
              blurb: "Toglie il giallo dell'alba e del tramonto, pelle più neutra."),
        .init(id: "85b", name: "85B ambra", group: "Conversione colore", stops: 0.67, rgb: [1.0, 0.72, 0.42],
              blurb: "Porta una pellicola al tungsteno alla luce diurna."),
        .init(id: "80a", name: "80A blu", group: "Conversione colore", stops: 2.0, rgb: [0.30, 0.52, 1.0],
              blurb: "Raffredda la luce delle lampadine per le pellicole diurne."),
        .init(id: "fld", name: "FL‑D", group: "Conversione colore", stops: 1.0, rgb: [1.0, 0.70, 0.92],
              blurb: "Magenta: toglie il verde dei neon. Al tramonto regala cieli viola."),

        .init(id: "y8", name: "Giallo (K2 · n° 8)", group: "Bianco e nero", stops: 1.0, rgb: [1.0, 0.95, 0.22],
              blurb: "Il classico: cieli un po' più scuri, nuvole staccate."),
        .init(id: "y15", name: "Giallo scuro (G · n° 15)", group: "Bianco e nero", stops: 1.33, rgb: [1.0, 0.82, 0.10],
              blurb: "Cieli più decisi del K2, foschia tagliata: da paesaggio."),
        .init(id: "o21", name: "Arancio (n° 21)", group: "Bianco e nero", stops: 1.67, rgb: [1.0, 0.62, 0.06],
              blurb: "Cieli drammatici, pelle più chiara e liscia."),
        .init(id: "r25", name: "Rosso (A · n° 25)", group: "Bianco e nero", stops: 3.0, rgb: [1.0, 0.16, 0.02],
              blurb: "Cielo quasi nero, contrasto fortissimo."),
        .init(id: "r29", name: "Rosso scuro (F · n° 29)", group: "Bianco e nero", stops: 4.0, rgb: [1.0, 0.06, 0.0],
              blurb: "Ancora più del 25: cieli d'inchiostro, effetto notte in pieno giorno."),
        .init(id: "g11", name: "Giallo‑verde (X1 · n° 11)", group: "Bianco e nero", stops: 2.0, rgb: [0.42, 1.0, 0.18],
              blurb: "Schiarisce il fogliame, incarnati più densi: il filtro da ritratto all'aperto."),
        .init(id: "g58", name: "Verde (n° 58)", group: "Bianco e nero", stops: 3.0, rgb: [0.10, 1.0, 0.10],
              blurb: "Separa i verdi tra loro, labbra e rossi molto scuri."),
        .init(id: "b47", name: "Blu (C5 · n° 47)", group: "Bianco e nero", stops: 2.67, rgb: [0.08, 0.30, 1.0],
              blurb: "Resa da lastra antica: cieli bianchi, pelle scura e segnata, foschia in evidenza."),
        .init(id: "r72", name: "Infrarosso R72", group: "Bianco e nero", stops: 5.0, rgb: [1.0, 0.03, 0.0], infrared: true,
              blurb: "Quasi nero a occhio nudo: con una pellicola infrarossa dà fogliame bianco e cieli neri. Sulle altre, poco o niente."),

        .init(id: "nd2", name: "ND 0.3 (1 stop)", group: "Densità neutra", stops: 1.0, rgb: [1, 1, 1],
              blurb: "Uno stop in meno: quanto basta per aprire il diaframma al sole."),
        .init(id: "nd4", name: "ND 0.6 (2 stop)", group: "Densità neutra", stops: 2.0, rgb: [1, 1, 1],
              blurb: "Due stop: pellicole rapide in piena luce."),
        .init(id: "nd8", name: "ND 0.9 (3 stop)", group: "Densità neutra", stops: 3.0, rgb: [1, 1, 1],
              blurb: "Tre stop: tempi lenti o diaframmi aperti in pieno sole."),
        .init(id: "nd64", name: "ND 1.8 (6 stop)", group: "Densità neutra", stops: 6.0, rgb: [1, 1, 1],
              blurb: "Sei stop in meno per le lunghe esposizioni di giorno."),

        .init(id: "gnd", name: "Grigio digradante", group: "Digradanti", stops: 0, rgb: [1, 1, 1], grad: [0.25, 0.25, 0.25],
              blurb: "Due stop in meno solo sul cielo: tiene insieme nuvole e terra senza bruciare nulla."),
        .init(id: "gtob", name: "Tabacco digradante", group: "Digradanti", stops: 0, rgb: [1, 1, 1], grad: [0.62, 0.36, 0.16],
              blurb: "Il cielo color tabacco delle pubblicità e delle copertine anni '80."),
        .init(id: "gblue", name: "Blu digradante", group: "Digradanti", stops: 0, rgb: [1, 1, 1], grad: [0.28, 0.46, 0.95],
              blurb: "Rimette il blu in un cielo slavato."),
        .init(id: "gsun", name: "Tramonto digradante", group: "Digradanti", stops: 0, rgb: [1.0, 0.9, 0.78], grad: [0.95, 0.42, 0.12],
              blurb: "Arancio in alto che sfuma in ambra: un tramonto dove non c'era."),

        .init(id: "soft1", name: "Diffusore n° 1", group: "Diffusione", stops: 0, rgb: [1, 1, 1], mist: 0.45,
              blurb: "Il flou da ritratto: pelle levigata e luci con un alone leggero, senza perdere il fuoco."),
        .init(id: "mist14", name: "Black Mist 1/4", group: "Diffusione", stops: 0, rgb: [1, 1, 1], mist: 0.3, veil: 0.15,
              blurb: "Alone morbido attorno alle luci, contrasto appena abbassato."),
        .init(id: "mist1", name: "Black Mist 1", group: "Diffusione", stops: 0, rgb: [1, 1, 1], mist: 0.8, veil: 0.35,
              blurb: "Diffusione marcata, luci che fioriscono: atmosfera da cinema."),
        .init(id: "fog", name: "Nebbia (Fog 2)", group: "Diffusione", stops: 0, rgb: [1, 1, 1], mist: 0.55, veil: 1.0,
              blurb: "Velo lattiginoso su tutto il fotogramma: nebbia mattutina a comando."),
        .init(id: "calza", name: "Calza di nylon", group: "Diffusione", stops: 0.3, rgb: [1.0, 0.95, 0.88], mist: 0.6, star: 4, veil: 0.25,
              blurb: "Il trucco dei direttori della fotografia: una calza tesa davanti alla lente. Flou caldo e piccole croci sulle luci."),

        .init(id: "star4", name: "Cross screen 4 raggi", group: "Effetti", stops: 0, rgb: [1, 1, 1], star: 4,
              blurb: "Ogni luce puntiforme diventa una stella a quattro punte: lampioni, candele, riflessi sull'acqua."),
        .init(id: "star6", name: "Cross screen 6 raggi", group: "Effetti", stops: 0, rgb: [1, 1, 1], star: 6,
              blurb: "Stelle a sei punte, da vetrina di Natale e da copertina di disco."),
        .init(id: "star8", name: "Cross screen 8 raggi", group: "Effetti", stops: 0, rgb: [1, 1, 1], star: 8,
              blurb: "Otto punte: l'effetto più vistoso, da usare con parsimonia."),
        .init(id: "vaselina", name: "Vaselina sul bordo", group: "Effetti", stops: 0, rgb: [1, 1, 1], mist: 0.12, corner: 1,
              blurb: "Un velo di vaselina spalmato sui bordi di un filtro UV: centro nitido, contorno che si scioglie."),
        .init(id: "sepia", name: "Seppia", group: "Effetti", stops: 0.67, rgb: [1.0, 0.80, 0.56],
              blurb: "Tinta bruna su tutto: l'idea anni '70 della foto d'epoca."),
    ]
    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    public static func get(_ id: String) -> LensFilter? { byID[id] }
}
