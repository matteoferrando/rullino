import Foundation
import simd

/// Un'emulsione del catalogo, con la sua resa.
public struct FilmStock: Identifiable, Hashable, Sendable {
    public enum Category: String, CaseIterable, Sendable {
        case colorNegative, slide, blackWhite, instant, special

        public var title: String {
            switch self {
            case .colorNegative: return "Negativo colore"
            case .slide: return "Diapositiva"
            case .blackWhite: return "Bianco e nero"
            case .instant: return "Istantanea"
            case .special: return "Speciali"
            }
        }
    }

    public let id: String
    public let brand: String
    public let name: String
    public let iso: Int
    public let category: Category
    /// Formati fisici in cui esiste (vedi `FilmTypes`).
    public let types: [String]
    public let process: String
    public let discontinued: Bool
    public let blurb: String
    public let look: FilmLook

    public var fullName: String { "\(brand) \(name)" }

    public static func == (a: FilmStock, b: FilmStock) -> Bool { a.id == b.id }
    public func hash(into h: inout Hasher) { h.combine(id) }
}

// MARK: - Rese di base

private typealias Tweak = (inout FilmLook) -> Void

/// Grana tipica per sensibilità: (ampiezza in stop, dimensione in mm).
private func grainFor(iso: Int, tabular: Bool = false) -> (Float, Float) {
    let stops = log2(Float(max(iso, 6)) / 100)
    let amount = 0.095 * pow(1.32, stops)
    let size = 0.021 * pow(1.19, stops)
    return (max(0.03, amount * (tabular ? 0.78 : 1)), max(0.011, size * (tabular ? 0.88 : 1)))
}

/// Negativo colore C‑41: grande latitudine, spalla morbida, la scansione compensa gli errori.
private func neg(_ iso: Int, _ t: Tweak) -> FilmLook {
    var l = FilmLook()
    l.latUnder = 4.5; l.latOver = 9; l.norm = 0.82
    l.contrast = 1.10; l.mid = 0.47; l.black = 0.035; l.white = 0.985; l.toe = 2.0; l.shoulder = 2.8
    l.chOffset = [0.15, 0.15, 0.15]
    l.expSat = 1.15
    (l.grain, l.grainSize) = grainFor(iso: iso)
    l.grainChroma = 0.55; l.halation = 0.10; l.halationRadius = 0.22; l.acutance = 0.8
    t(&l)
    return l
}

/// Invertibile E‑6: contrasto alto, neri profondi, nessuna compensazione in stampa.
private func slide(_ iso: Int, _ t: Tweak) -> FilmLook {
    var l = FilmLook()
    l.latUnder = 6; l.latOver = 5; l.norm = 0
    l.contrast = 1.42; l.mid = 0.45; l.black = 0.006; l.white = 0.995; l.toe = 2.8; l.shoulder = 4.5
    l.chOffset = [0.25, 0.25, 0.25]
    l.expSat = 1.25
    (l.grain, l.grainSize) = grainFor(iso: iso, tabular: true)
    l.grainChroma = 0.5; l.halation = 0.04; l.halationRadius = 0.18; l.acutance = 0.92
    t(&l)
    return l
}

/// Negativo bianco e nero stampato su carta di gradazione normale.
private func bw(_ iso: Int, tabular: Bool = false, _ t: Tweak) -> FilmLook {
    var l = FilmLook()
    l.kind = .bw
    l.latUnder = 5; l.latOver = 9; l.norm = 0.82
    l.contrast = 1.18; l.mid = 0.46; l.black = 0.02; l.white = 0.985; l.toe = 2.2; l.shoulder = 2.8
    l.chOffset = [0.1, 0.1, 0.1]
    (l.grain, l.grainSize) = grainFor(iso: iso, tabular: tabular)
    l.grain *= 1.25
    l.grainChroma = 0; l.halation = 0.12; l.halationColor = [1, 1, 1]; l.halationRadius = 0.24; l.acutance = 0.85
    t(&l)
    return l
}

/// Pellicola a sviluppo immediato: poca latitudine, neri velati, bianchi spenti, poca nitidezza.
private func instant(_ iso: Int, _ t: Tweak) -> FilmLook {
    var l = FilmLook()
    l.latUnder = 3.2; l.latOver = 3.6; l.norm = 0.25
    l.contrast = 1.22; l.mid = 0.47; l.black = 0.07; l.white = 0.94; l.toe = 1.8; l.shoulder = 2.6
    l.chOffset = [0.15, 0.15, 0.15]
    l.expSat = 1.0; l.saturation = 0.9
    l.grain = 0.07; l.grainSize = 0.05; l.grainChroma = 0.3
    l.halation = 0.15; l.halationRadius = 0.5; l.acutance = 0.3
    t(&l)
    return l
}

extension FilmLook {
    /// Le famiglie da cui parte ogni pellicola di `films.json`.
    static let baseNames = ["negative", "slide", "bw", "bw-tabular", "instant"]

    /// La resa di base di una famiglia alla sensibilità data; nil se il nome non esiste.
    static func base(_ name: String, iso: Int) -> FilmLook? {
        switch name {
        case "negative": return neg(iso) { _ in }
        case "slide": return slide(iso) { _ in }
        case "bw": return bw(iso) { _ in }
        case "bw-tabular": return bw(iso, tabular: true) { _ in }
        case "instant": return instant(iso) { _ in }
        default: return nil
        }
    }
}

// MARK: - Catalogo

public enum Films {
    public static let all: [FilmStock] = CatalogData.films(CatalogData.objects("films"))

    private static let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    public static func get(_ id: String) -> FilmStock? { byID[id] }
}
