import Foundation
import simd

/// Un bagno di sviluppo: un rivelatore per il bianco e nero o un trattamento colore.
public struct Developer: Identifiable, Hashable, Sendable {
    public enum Family: String, Sendable { case bw, c41, e6, ecn2 }

    public let id: String
    public let name: String
    public let maker: String
    public let family: Family
    public let dilution: String
    /// Tempo normale in minuti (B/N: pellicola tradizionale da 400 ISO a 20 °C; colore: tempo di norma).
    public let minutes: Double
    public let celsius: Double
    /// Il tempo non dipende dalla pellicola (bagni a due stadi, monobagno).
    public var fixedTime = false
    /// Moltiplicatori della grana (ampiezza, dimensione).
    public var grain: Float = 1
    public var grainSize: Float = 1
    /// Variazione di nitidezza apparente (effetti di bordo).
    public var acutance: Float = 0
    public var contrast: Double = 1
    /// Sensibilità reale guadagnata (+) o persa (−), in stop.
    public var speed: Double = 0
    /// Effetto compensatore 0…1: trattiene le alte luci.
    public var compensating: Double = 0
    /// Velo di base: alza il nero.
    public var fog: Double = 0
    /// Colorazione dell'immagine (rivelatori tannanti, caffè).
    public var stain: SIMD3<Double> = .zero
    public let blurb: String
}

public enum Agitation: String, CaseIterable, Identifiable, Sendable, Codable {
    case continuous, normal, minimal, stand
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .continuous: return "Continua"
        case .normal: return "Normale"
        case .minimal: return "Ridotta"
        case .stand: return "Stand"
        }
    }
    public var detail: String {
        switch self {
        case .continuous: return "Rotazione continua (tank rotativa): negativi uniformi, un filo più di contrasto e di grana."
        case .normal: return "Dieci secondi di capovolgimenti ogni minuto: il metodo da manuale."
        case .minimal: return "Capovolgimenti ogni tre minuti: luci più trattenute, bordi più incisi."
        case .stand: return "Si agita all'inizio e poi si lascia ferma un'ora: forte effetto compensatore e contorni marcati."
        }
    }
}

/// Viraggio della stampa in bianco e nero.
public enum Toning: String, CaseIterable, Identifiable, Sendable, Codable {
    case none, selenium, sepia, gold, lith
    public var id: String { rawValue }
    public var title: String {
        switch self {
        case .none: return "Nessuno"
        case .selenium: return "Selenio"
        case .sepia: return "Seppia"
        case .gold: return "Oro (blu)"
        case .lith: return "Stampa lith"
        }
    }
    public var detail: String {
        switch self {
        case .none: return "Stampa neutra su carta baritata."
        case .selenium: return "Neri più profondi con una punta di viola‑bruno nelle ombre."
        case .sepia: return "Sbianca e solfuro: il bruno caldo delle fotografie dei nonni."
        case .gold: return "Toni freddi, blu‑ardesia: da paesaggio invernale."
        case .lith: return "Rivelatore lith molto diluito: ombre dure e granulose, luci color pesca."
        }
    }
}

/// Tutte le scelte fatte in camera oscura per un rullino.
public struct Development: Hashable, Sendable, Codable {
    /// nil = il trattamento di norma per quella pellicola.
    public var developerID: String? = nil
    /// Tempo di sviluppo rispetto al normale: N−2 … N+3.
    public var n: Int = 0
    public var agitation: Agitation = .normal
    /// Colore: si salta la sbianca e l'argento resta nell'immagine.
    public var bleachBypass = false
    /// B/N: gradazione della carta da stampa, 0…5 (2 = normale).
    public var paperGrade: Int = 2
    public var toning: Toning = .none

    public init() {}

    public var isStandard: Bool { self == Development() }
}

public enum Developers {
    public static let all: [Developer] = CatalogData.developers(CatalogData.objects("developers"))

    private static let byID = Dictionary(all.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    public static func get(_ id: String) -> Developer? { byID[id] }

    /// Famiglia chimica per cui la pellicola è nata; nil = non si sviluppa (istantanee, Kodachrome).
    public static func nativeFamily(of film: FilmStock) -> Developer.Family? {
        let p = film.process.uppercased()
        if p.contains("ECN") { return .ecn2 }
        if p.contains("41") { return .c41 }
        if p.contains("E") && p.contains("6") && !p.contains("B/N") { return .e6 }
        if p.contains("B/N") { return .bw }
        return nil
    }

    /// Il bagno di norma per una pellicola.
    public static func standard(for film: FilmStock) -> Developer? {
        switch nativeFamily(of: film) {
        case .bw: return get("d76")
        case .c41: return get("c41")
        case .e6: return get("e6")
        case .ecn2: return get("ecn2")
        case nil: return nil
        }
    }

    /// Bagni in cui ha senso mettere una pellicola, il primo è quello di norma.
    public static func options(for film: FilmStock) -> [Developer] {
        guard let native = nativeFamily(of: film) else { return [] }
        switch native {
        case .bw:
            return all.filter { $0.family == .bw }
        case .c41:
            // un negativo colore regge anche l'E‑6 (cross) e i rivelatori B/N (immagine d'argento)
            return [get("c41"), get("e6"), get("d76"), get("rodinal50")].compactMap { $0 }
        case .e6:
            return [get("e6"), get("c41"), get("d76")].compactMap { $0 }
        case .ecn2:
            return [get("ecn2"), get("c41"), get("e6"), get("d76")].compactMap { $0 }
        }
    }

    public static func resolve(_ dev: Development, film: FilmStock) -> Developer? {
        if let id = dev.developerID, let d = get(id), options(for: film).contains(d) { return d }
        return standard(for: film)
    }

    /// Che cosa succede mettendo quella pellicola in quel bagno.
    public static func outcome(film: FilmStock, developer: Developer) -> String {
        guard let native = nativeFamily(of: film) else { return "" }
        if native == developer.family { return "Trattamento di norma" }
        switch (native, developer.family) {
        case (.c41, .e6), (.ecn2, .e6): return "Cross‑process: un negativo trattato da diapositiva. Dominante magenta, contrasto e grana forti."
        case (.e6, .c41): return "Cross‑process: una diapositiva trattata da negativo. Luci gialle, ombre blu, saturazione violenta."
        case (.ecn2, .c41): return "Come fanno i laboratori con le pellicole da cinema riconfezionate: più contrasto e colori più carichi."
        case (_, .bw): return "Pellicola colore in un rivelatore B/N: resta solo l'immagine d'argento. Negativo sottile, morbido e granuloso."
        default: return ""
        }
    }

    // MARK: - Tempi

    /// Fattore sul tempo per uno sviluppo più corto o più lungo del normale.
    static func timeFactor(n: Int) -> Double {
        switch n {
        case ...(-2): return 0.62
        case -1: return 0.78
        case 0: return 1
        case 1: return 1.38
        case 2: return 1.85
        default: return 2.45
        }
    }

    /// Tempo indicativo in minuti del bagno di sviluppo (primo sviluppo per l'E‑6).
    public static func minutes(film: FilmStock, development: Development) -> Double? {
        guard let dev = resolve(development, film: film) else { return nil }
        let n = development.n
        switch dev.family {
        case .c41:
            return [2.5, 2.75, 3.25, 3.75, 4.25, 5.0][min(max(n, -2), 3) + 2]
        case .ecn2:
            return [2.3, 2.6, 3.0, 3.6, 4.3, 5.0][min(max(n, -2), 3) + 2]
        case .e6:
            return [4.0, 4.5, 6.0, 8.0, 11.5, 16.0][min(max(n, -2), 3) + 2]
        case .bw:
            if development.agitation == .stand { return 60 }
            if dev.fixedTime { return dev.minutes }
            let iso = Double(film.iso)
            let speed: Double = iso <= 50 ? 0.8 : iso <= 125 ? 0.86 : iso <= 250 ? 0.93 : iso <= 640 ? 1.0 : iso <= 1600 ? 1.25 : 1.5
            let agit: Double = development.agitation == .continuous ? 0.85 : development.agitation == .minimal ? 1.25 : 1
            return dev.minutes * speed * agit * timeFactor(n: n)
        }
    }

    /// "9 min 45 s a 20 °C", arrotondato ai 15 secondi.
    public static func timeText(film: FilmStock, development: Development) -> String? {
        guard let dev = resolve(development, film: film), let m = minutes(film: film, development: development) else { return nil }
        let total = Int((m * 4).rounded()) * 15
        let min = total / 60, sec = total % 60
        let t = sec == 0 ? "\(min) min" : "\(min) min \(sec) s"
        let temp = dev.celsius == dev.celsius.rounded()
            ? String(format: "%.0f", dev.celsius) : String(format: "%.1f", dev.celsius).replacingOccurrences(of: ".", with: ",")
        return "\(t) a \(temp) °C"
    }

    public static func label(n: Int) -> String {
        n == 0 ? "N" : (n > 0 ? "N+\(n)" : "N−\(-n)")
    }
}
