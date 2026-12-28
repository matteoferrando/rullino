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
private typealias H = HueAdjust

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

private let t135 = ["135"]
private let t135_120 = ["135", "120"]
private let tSheet = ["135", "120", "4x5"]
private let tAll = ["135", "120", "4x5", "8x10"]

private func film(_ id: String, _ brand: String, _ name: String, _ iso: Int, _ cat: FilmStock.Category,
                  _ types: [String], _ process: String, _ blurb: String, discontinued: Bool = false,
                  _ look: FilmLook) -> FilmStock {
    FilmStock(id: id, brand: brand, name: name, iso: iso, category: cat, types: types, process: process,
              discontinued: discontinued, blurb: blurb, look: look)
}

// MARK: - Catalogo

public enum Films {
    public static let all: [FilmStock] = colorNegative + cinema + slides + blackWhite + instants + specials

    private static let byID = Dictionary(uniqueKeysWithValues: all.map { ($0.id, $0) })
    public static func get(_ id: String) -> FilmStock? { byID[id] }

    // ── Negativi colore ──
    static let colorNegative: [FilmStock] = [
        film("portra160", "Kodak", "Portra 160", 160, .colorNegative, tAll, "C‑41",
             "Grana finissima e incarnati delicati: il negativo da ritratto in luce abbondante.", neg(160) {
                 $0.contrast = 1.04; $0.expSat = 1.08; $0.saturation = 0.95
                 $0.chOffset += [0.10, 0, -0.12]; $0.highlightTint = [0.010, 0.004, -0.008]
                 $0.hue = [.orange: H(-2, 1.04, 0.02), .green: H(-10, 0.85, 0), .blue: H(-5, 0.92, 0)]
                 $0.acutance = 0.88
             }),
        film("portra400", "Kodak", "Portra 400", 400, .colorNegative, tAll, "C‑41",
             "Calda, morbida, perdona quasi tutto: sovraesposta di uno stop dà i pastelli che tutti cercano.", neg(400) {
                 $0.contrast = 1.07; $0.expSat = 1.12; $0.saturation = 0.98
                 $0.chOffset += [0.13, 0.01, -0.15]
                 $0.highlightTint = [0.012, 0.005, -0.010]; $0.shadowTint = [0, 0.004, 0.004]
                 $0.hue = [.orange: H(-3, 1.05, 0.02), .yellow: H(-2, 1.02, 0), .green: H(-12, 0.84, 0), .blue: H(-6, 0.94, 0)]
                 $0.latOverRGB = [0.4, 0, -0.6]
             }),
        film("portra800", "Kodak", "Portra 800", 800, .colorNegative, t135_120, "C‑41",
             "Più contrasto e più grana delle sorelle, ombre calde: la Portra per la sera.", neg(800) {
                 $0.contrast = 1.13; $0.expSat = 1.18
                 $0.chOffset += [0.16, 0, -0.14]; $0.shadowTint = [0.008, 0, -0.004]
                 $0.hue = [.orange: H(-2, 1.05, 0.01), .green: H(-10, 0.9, 0)]
             }),
        film("ektar100", "Kodak", "Ektar 100", 100, .colorNegative, tAll, "C‑41",
             "Il negativo più saturo e nitido: cieli turchesi, rossi accesi, grana quasi invisibile.", neg(100) {
                 $0.contrast = 1.25; $0.expSat = 1.38; $0.saturation = 1.05; $0.black = 0.022
                 $0.chOffset += [0.04, 0, 0.04]
                 $0.hue = [.red: H(2, 1.10, 0), .orange: H(4, 1.0, 0), .green: H(4, 1.06, 0), .cyan: H(-6, 1.10, 0), .blue: H(-10, 1.12, -0.04)]
                 $0.grain *= 0.8; $0.grainSize *= 0.85; $0.acutance = 0.95
             }),
        film("gold200", "Kodak", "Gold 200", 200, .colorNegative, t135_120, "C‑41",
             "Il giallo dorato delle vacanze anni '90: calda, nostalgica, sempre un po' solare.", neg(200) {
                 $0.contrast = 1.14; $0.expSat = 1.20
                 $0.chOffset += [0.20, 0.05, -0.26]; $0.highlightTint = [0.022, 0.012, -0.020]
                 $0.hue = [.yellow: H(-4, 1.12, 0.02), .green: H(-8, 0.95, 0), .blue: H(-4, 0.95, 0)]
             }),
        film("colorplus200", "Kodak", "ColorPlus 200", 200, .colorNegative, t135, "C‑41",
             "Economica e vintage: rossi caldi, neri un po' velati, grana che si fa notare.", neg(200) {
                 $0.contrast = 1.10; $0.expSat = 1.14; $0.black = 0.045
                 $0.chOffset += [0.24, 0, -0.20]; $0.shadowTint = [0.010, 0, -0.004]
                 $0.hue = [.red: H(0, 1.08, 0), .green: H(-6, 0.9, 0)]
                 $0.grain *= 1.15
             }),
        film("ultramax400", "Kodak", "UltraMax 400", 400, .colorNegative, t135, "C‑41",
             "Tuttofare vivace: colori pieni, blu e rossi decisi, contrasto allegro.", neg(400) {
                 $0.contrast = 1.18; $0.expSat = 1.30
                 $0.chOffset += [0.14, 0.02, -0.12]
                 $0.hue = [.red: H(0, 1.10, 0), .green: H(-4, 1.0, 0), .blue: H(-4, 1.12, 0)]
                 $0.grain *= 1.1
             }),
        film("proimage100", "Kodak", "Pro Image 100", 100, .colorNegative, t135, "C‑41",
             "Pensata per i climi caldi: neutra‑calda, pelle piacevole, saturazione misurata.", neg(100) {
                 $0.contrast = 1.09; $0.expSat = 1.14
                 $0.chOffset += [0.10, 0.02, -0.10]; $0.hue = [.orange: H(-2, 1.04, 0.02)]
             }),
        film("pro400h", "Fujifilm", "Pro 400H", 400, .colorNegative, t135_120, "C‑41",
             "Pastelli ariosi, verdi menta e ombre azzurre: la pellicola dei matrimoni, fuori produzione dal 2021.",
             discontinued: true, neg(400) {
                 $0.contrast = 1.0; $0.black = 0.045; $0.expSat = 1.06; $0.saturation = 0.92
                 $0.chOffset += [-0.06, 0.05, 0.06]
                 $0.shadowTint = [-0.008, 0.008, 0.012]; $0.highlightTint = [0.004, 0.006, 0]
                 $0.hue = [.orange: H(2, 0.96, 0.02), .yellow: H(6, 0.95, 0), .green: H(14, 0.86, 0.02), .blue: H(-4, 0.92, 0)]
                 $0.latOverRGB = [-0.5, 0.3, 0.2]
             }),
        film("superia400", "Fujifilm", "Superia X‑TRA 400", 400, .colorNegative, t135, "C‑41",
             "Verdi intensi, ombre fredde tendenti al verde e un filo di magenta nelle luci: Fuji da supermercato.", neg(400) {
                 $0.contrast = 1.16; $0.expSat = 1.22
                 $0.chOffset += [-0.05, 0.10, 0.02]
                 $0.shadowTint = [-0.010, 0.012, 0.004]; $0.highlightTint = [0.010, -0.004, 0.006]
                 $0.hue = [.red: H(-4, 1.06, 0), .green: H(8, 1.12, 0), .blue: H(4, 1.02, 0)]
                 $0.grain *= 1.1
             }),
        film("fuji200", "Fujifilm", "Fujicolor 200", 200, .colorNegative, t135, "C‑41",
             "Fresca e pulita, verdi vivi e toni freddi: la quotidiana di casa Fuji.", neg(200) {
                 $0.contrast = 1.10; $0.expSat = 1.14
                 $0.chOffset += [-0.03, 0.07, 0.03]; $0.shadowTint = [-0.006, 0.008, 0.004]
                 $0.hue = [.green: H(8, 1.06, 0)]
             }),
        film("natura1600", "Fujifilm", "Natura 1600", 1600, .colorNegative, t135, "C‑41",
             "Luce ambiente senza flash: grana grossa, ombre verdi, atmosfera notturna giapponese.",
             discontinued: true, neg(1600) {
                 $0.contrast = 1.10; $0.black = 0.05
                 $0.chOffset += [-0.04, 0.10, 0.02]; $0.shadowTint = [-0.012, 0.014, 0.006]
                 $0.hue = [.green: H(6, 1.05, 0)]
             }),
        film("reala100", "Fujifilm", "Reala 100", 100, .colorNegative, t135_120, "C‑41",
             "Colori fedeli e grana fine, la più naturale delle Fuji.", discontinued: true, neg(100) {
                 $0.contrast = 1.06; $0.expSat = 1.12; $0.chOffset += [-0.02, 0.03, 0.02]; $0.acutance = 0.9
             }),
        film("vista200", "Agfa", "Vista 200", 200, .colorNegative, t135, "C‑41",
             "Rossi caldi e saturi, contrasto brillante: molto amata, oggi introvabile.", discontinued: true, neg(200) {
                 $0.contrast = 1.16; $0.expSat = 1.28
                 $0.chOffset += [0.12, 0, -0.06]; $0.hue = [.red: H(-2, 1.14, 0), .orange: H(-2, 1.06, 0)]
             }),
        film("lomo100", "Lomography", "Color Negative 100", 100, .colorNegative, t135_120, "C‑41",
             "Colori carichi e contrasto alto per le giornate di sole.", neg(100) {
                 $0.contrast = 1.16; $0.expSat = 1.30; $0.chOffset += [0.08, 0.02, -0.06]
             }),
        film("lomo400", "Lomography", "Color Negative 400", 400, .colorNegative, t135_120, "C‑41",
             "Satura e calda, grana presente: fatta per sbagliare con stile.", neg(400) {
                 $0.contrast = 1.15; $0.expSat = 1.28; $0.chOffset += [0.10, 0.02, -0.08]; $0.grain *= 1.1
             }),
        film("lomo800", "Lomography", "Color Negative 800", 800, .colorNegative, t135_120, "C‑41",
             "Per la poca luce: calda, granulosa, colori ancora pieni.", neg(800) {
                 $0.contrast = 1.12; $0.expSat = 1.22; $0.chOffset += [0.14, 0.02, -0.10]
             }),
        film("tiger200", "Lomography", "Color Tiger 200", 200, .colorNegative, ["110"], "C‑41",
             "Il negativo colore per le cartucce 110: vivace e sgranato per forza di formato.", neg(200) {
                 $0.contrast = 1.14; $0.expSat = 1.26; $0.chOffset += [0.10, 0.02, -0.08]
             }),
        film("phoenix200", "Harman", "Phoenix 200", 200, .colorNegative, t135_120, "C‑41",
             "La prima colore di Harman: contrasto duro, aloni rossi, grana grossa, tutto tranne che neutra.", neg(200) {
                 $0.contrast = 1.32; $0.expSat = 1.25; $0.black = 0.03; $0.latOver = 5; $0.latUnder = 3.5
                 $0.chOffset += [0.22, -0.04, -0.18]; $0.highlightTint = [0.020, 0.008, -0.010]
                 $0.hue = [.yellow: H(-6, 1.15, 0), .green: H(-14, 1.05, 0)]
                 $0.grain *= 1.7; $0.grainSize *= 1.3; $0.halation = 0.7; $0.halationRadius = 0.3; $0.acutance = 0.7
             }),
        film("wolfen500", "ORWO", "Wolfen NC500", 500, .colorNegative, t135, "C‑41",
             "Colori desaturati e verdastri, aria da cinema dell'Est: volutamente imperfetta.", neg(500) {
                 $0.contrast = 1.08; $0.black = 0.05; $0.saturation = 0.72
                 $0.chOffset += [-0.02, 0.08, -0.06]; $0.shadowTint = [-0.008, 0.012, 0]
                 $0.grain *= 1.2; $0.halation = 0.35
             }),
        film("solaris200", "Ferrania", "Solaris 200", 200, .colorNegative, t135, "C‑41",
             "La pellicola italiana delle foto di famiglia: pastello caldo, un po' sbiadito, molto anni '90.",
             discontinued: true, neg(200) {
                 $0.contrast = 1.08; $0.expSat = 1.10; $0.black = 0.045
                 $0.chOffset += [0.10, 0.03, -0.08]; $0.hue = [.green: H(-4, 0.92, 0)]
             }),
        film("max800", "Kodak", "Max 800 (usa e getta)", 800, .colorNegative, t135, "C‑41",
             "L'emulsione delle usa e getta: grana grossa, colori caldi, contrasto deciso.", neg(800) {
                 $0.contrast = 1.14; $0.expSat = 1.20; $0.chOffset += [0.15, 0, -0.10]; $0.grain *= 1.1
             }),
    ]

    // ── Pellicole cinematografiche ──
    static let cinema: [FilmStock] = [
        film("vision50d", "Kodak", "Vision3 50D", 50, .colorNegative, t135, "ECN‑2",
             "Negativo cinema per luce diurna: latitudine enorme, colori neutri, grana quasi assente.", neg(50) {
                 $0.contrast = 0.99; $0.expSat = 1.10; $0.saturation = 0.96; $0.latOver = 10
                 $0.chOffset += [0.03, 0, -0.03]; $0.halation = 0.08; $0.acutance = 0.92
             }),
        film("vision250d", "Kodak", "Vision3 250D", 250, .colorNegative, t135, "ECN‑2",
             "La luce diurna del cinema contemporaneo: morbida, ampia, facile da scansionare.", neg(250) {
                 $0.contrast = 1.0; $0.expSat = 1.10; $0.latOver = 10
                 $0.chOffset += [0.06, 0.01, -0.05]; $0.hue = [.green: H(-6, 0.9, 0)]; $0.halation = 0.08
             }),
        film("vision500t", "Kodak", "Vision3 500T", 500, .colorNegative, t135, "ECN‑2",
             "Bilanciata per il tungsteno: di giorno vira al blu, di notte rende neon e lampioni come al cinema.", neg(500) {
                 $0.contrast = 1.02; $0.latOver = 10
                 $0.chOffset += [-0.34, -0.02, 0.30]; $0.shadowTint = [-0.012, 0.006, 0.016]
                 $0.hue = [.red: H(-4, 1.05, 0), .cyan: H(0, 1.10, 0)]; $0.halation = 0.10
             }),
        film("cs50d", "CineStill", "50D", 50, .colorNegative, t135_120, "C‑41",
             "Vision3 50D senza strato anti‑alone: finissima, con il bagliore rosso attorno alle luci.", neg(50) {
                 $0.contrast = 1.02; $0.expSat = 1.12; $0.latOver = 10
                 $0.chOffset += [0.03, 0, -0.03]; $0.halation = 0.75; $0.halationRadius = 0.3; $0.acutance = 0.9
             }),
        film("cs400d", "CineStill", "400D", 400, .colorNegative, t135_120, "C‑41",
             "Pastello, morbida, aloni generosi: luce diurna con un velo di sogno.", neg(400) {
                 $0.contrast = 1.0; $0.expSat = 1.10; $0.black = 0.045
                 $0.chOffset += [0.08, 0.02, -0.06]; $0.hue = [.green: H(-6, 0.9, 0)]
                 $0.halation = 0.8; $0.halationRadius = 0.3
             }),
        film("cs800t", "CineStill", "800T", 800, .colorNegative, t135_120, "C‑41",
             "La notte al neon: ombre ciano, luci con l'alone rosso, colori da film.", neg(800) {
                 $0.contrast = 1.03
                 $0.chOffset += [-0.34, -0.02, 0.30]; $0.shadowTint = [-0.012, 0.006, 0.016]
                 $0.hue = [.red: H(-4, 1.05, 0), .cyan: H(0, 1.10, 0)]
                 $0.halation = 0.95; $0.halationRadius = 0.32
             }),
        film("eterna250d", "Fujifilm", "Eterna 250D", 250, .colorNegative, t135, "ECN‑2",
             "Il negativo cinema Fuji: poca saturazione, verdi morbidi, contrasto basso.", discontinued: true, neg(250) {
                 $0.contrast = 0.96; $0.saturation = 0.82; $0.latOver = 10
                 $0.chOffset += [-0.03, 0.04, 0]; $0.shadowTint = [-0.004, 0.006, 0.004]; $0.halation = 0.08
             }),
    ]

    // ── Diapositive ──
    static let slides: [FilmStock] = [
        film("velvia50", "Fujifilm", "Velvia 50", 50, .slide, tSheet, "E‑6",
             "Saturazione estrema e neri d'inchiostro: paesaggi più veri del vero, pelle da evitare.", slide(50) {
                 $0.contrast = 1.5; $0.expSat = 1.5; $0.saturation = 1.08; $0.black = 0.004
                 $0.chOffset += [0.05, -0.05, 0.03]; $0.shadowTint = [0.004, -0.004, 0.008]
                 $0.hue = [.red: H(0, 1.10, 0), .orange: H(4, 1.0, 0), .green: H(6, 1.12, -0.03), .blue: H(4, 1.10, -0.04)]
             }),
        film("velvia100", "Fujifilm", "Velvia 100", 100, .slide, tSheet, "E‑6",
             "Velvia con uno stop in più: appena meno violenta, stessi colori da cartolina.", slide(100) {
                 $0.contrast = 1.46; $0.expSat = 1.42; $0.saturation = 1.05
                 $0.chOffset += [0.05, -0.04, 0.02]
                 $0.hue = [.red: H(0, 1.10, 0), .green: H(4, 1.10, -0.02), .blue: H(4, 1.08, -0.03)]
             }),
        film("provia100f", "Fujifilm", "Provia 100F", 100, .slide, tAll, "E‑6",
             "La diapositiva neutra: colori fedeli appena freddi, grana finissima.", slide(100) {
                 $0.contrast = 1.36; $0.expSat = 1.25
                 $0.chOffset += [-0.03, 0, 0.05]; $0.hue = [.blue: H(0, 1.05, 0)]
             }),
        film("astia100f", "Fujifilm", "Astia 100F", 100, .slide, t135_120, "E‑6",
             "La diapositiva morbida da ritratto: contrasto basso, pelle rispettata.", discontinued: true, slide(100) {
                 $0.contrast = 1.25; $0.expSat = 1.12; $0.shoulder = 3.6
                 $0.hue = [.orange: H(-2, 1.0, 0.02)]
             }),
        film("e100", "Kodak", "Ektachrome E100", 100, .slide, tAll, "E‑6",
             "Pulita, luminosa, blu e ciano ben presenti: la diapositiva Kodak tornata nel 2018.", slide(100) {
                 $0.contrast = 1.36; $0.expSat = 1.25
                 $0.chOffset += [-0.03, 0, 0.06]; $0.hue = [.cyan: H(0, 1.05, 0), .blue: H(-4, 1.06, 0)]
             }),
        film("kodachrome64", "Kodak", "Kodachrome 64", 64, .slide, t135, "K‑14",
             "Rossi e gialli che saltano fuori, blu profondi, nitidezza unica: non si può più sviluppare dal 2010.",
             discontinued: true, slide(64) {
                 $0.contrast = 1.48; $0.expSat = 1.30; $0.black = 0.004
                 $0.chOffset += [0.05, -0.01, -0.03]
                 $0.shadowTint = [-0.004, 0, 0.010]; $0.highlightTint = [0.012, 0.006, -0.006]
                 $0.hue = [.red: H(-2, 1.18, -0.02), .yellow: H(-4, 1.10, 0), .green: H(-6, 0.92, -0.04), .blue: H(6, 1.08, -0.06)]
                 $0.acutance = 0.97
             }),
        film("kodachrome25", "Kodak", "Kodachrome 25", 25, .slide, t135, "K‑14",
             "La più fine delle Kodachrome: dettaglio da grande formato su 35mm.", discontinued: true, slide(25) {
                 $0.contrast = 1.52; $0.expSat = 1.30; $0.black = 0.004
                 $0.chOffset += [0.05, -0.01, -0.03]; $0.highlightTint = [0.012, 0.006, -0.006]
                 $0.hue = [.red: H(-2, 1.18, -0.02), .yellow: H(-4, 1.10, 0), .green: H(-6, 0.92, -0.04), .blue: H(6, 1.08, -0.06)]
                 $0.acutance = 1.0
             }),
        film("precisa100", "Agfa", "CT Precisa 100", 100, .slide, t135, "E‑6",
             "Blu intensi e resa fredda: famosa soprattutto sviluppata in cross‑process.", discontinued: true, slide(100) {
                 $0.contrast = 1.38; $0.chOffset += [-0.05, 0, 0.11]; $0.hue = [.blue: H(0, 1.12, 0)]
             }),
        film("t64", "Fujifilm", "Fujichrome T64", 64, .slide, tSheet, "E‑6",
             "Diapositiva al tungsteno per luci da studio: di giorno è blu elettrico.", discontinued: true, slide(64) {
                 $0.contrast = 1.38; $0.chOffset += [-0.36, -0.02, 0.32]
             }),
    ]

    // ── Bianco e nero ──
    static let blackWhite: [FilmStock] = [
        film("trix400", "Kodak", "Tri‑X 400", 400, .blackWhite, tSheet, "B/N",
             "Il bianco e nero del reportage: grana ruvida, neri pieni, carattere inconfondibile.", bw(400) {
                 $0.contrast = 1.28; $0.toe = 2.6; $0.black = 0.015; $0.bwMix = [0.30, 0.50, 0.20]
                 $0.grain *= 1.12; $0.halation = 0.15
             }),
        film("tmax100", "Kodak", "T‑Max 100", 100, .blackWhite, tSheet, "B/N",
             "Grana tabulare finissima e toni lisci: precisione più che carattere.", bw(100, tabular: true) {
                 $0.contrast = 1.20; $0.bwMix = [0.26, 0.52, 0.22]; $0.acutance = 0.95
             }),
        film("tmax400", "Kodak", "T‑Max 400", 400, .blackWhite, tSheet, "B/N",
             "400 ISO con la grana di una 100: moderna, nitida, tonalità ampia.", bw(400, tabular: true) {
                 $0.contrast = 1.20; $0.acutance = 0.92
             }),
        film("tmax3200", "Kodak", "T‑Max P3200", 3200, .blackWhite, t135, "B/N",
             "Per fotografare al buio: grana enorme, ombre velate, atmosfera garantita.", bw(3200, tabular: true) {
                 $0.contrast = 1.22; $0.black = 0.035; $0.latUnder = 4
             }),
        film("plusx125", "Kodak", "Plus‑X 125", 125, .blackWhite, t135_120, "B/N",
             "Classica a media sensibilità, toni argentei: fuori produzione dal 2011.", discontinued: true, bw(125) {
                 $0.contrast = 1.20
             }),
        film("doublex", "Kodak", "Double‑X 5222", 250, .blackWhite, t135, "B/N",
             "Il negativo del cinema in bianco e nero: grigi profondi, alone leggero, resa da film d'autore.", bw(250) {
                 $0.contrast = 1.24; $0.toe = 2.0; $0.black = 0.03; $0.halation = 0.3
             }),
        film("hp5", "Ilford", "HP5 Plus", 400, .blackWhite, tAll, "B/N",
             "Più morbida della Tri‑X, latitudine enorme, si tira senza paura fino a 1600.", bw(400) {
                 $0.contrast = 1.14; $0.black = 0.025; $0.bwMix = [0.28, 0.50, 0.22]; $0.halation = 0.18
             }),
        film("fp4", "Ilford", "FP4 Plus", 125, .blackWhite, tAll, "B/N",
             "Grana fine e mezzi toni ricchi: la classica per la luce buona.", bw(125) {
                 $0.contrast = 1.18
             }),
        film("delta100", "Ilford", "Delta 100", 100, .blackWhite, tAll, "B/N",
             "Nitidezza chirurgica e grana minima, toni puliti.", bw(100, tabular: true) {
                 $0.contrast = 1.20; $0.acutance = 0.95
             }),
        film("delta400", "Ilford", "Delta 400", 400, .blackWhite, t135_120, "B/N",
             "La 400 moderna di Ilford: più fine e contrastata della HP5.", bw(400, tabular: true) {
                 $0.contrast = 1.20
             }),
        film("delta3200", "Ilford", "Delta 3200", 3200, .blackWhite, t135_120, "B/N",
             "Grana grossa e morbida, contrasto basso: concerti, interni, notte.", bw(3200, tabular: true) {
                 $0.contrast = 1.12; $0.black = 0.04; $0.grain *= 1.15
             }),
        film("panf50", "Ilford", "Pan F Plus 50", 50, .blackWhite, t135_120, "B/N",
             "Lentissima, finissima, contrasto alto: dettaglio e neri profondi.", bw(50) {
                 $0.contrast = 1.32; $0.grain *= 0.85; $0.acutance = 0.97
             }),
        film("xp2", "Ilford", "XP2 Super", 400, .blackWhite, t135_120, "C‑41",
             "Bianco e nero cromogeno: niente grana d'argento, luci che non bruciano mai.", bw(400) {
                 $0.contrast = 1.08; $0.latOver = 10; $0.shoulder = 2.3
                 $0.grain *= 0.42; $0.grainSize *= 1.2; $0.tone = [0.003, 0, -0.003]
             }),
        film("sfx200", "Ilford", "SFX 200", 200, .blackWhite, t135_120, "B/N",
             "Sensibilità estesa al rosso: con un filtro rosso i cieli diventano neri e il fogliame chiaro.", bw(200) {
                 $0.contrast = 1.20; $0.bwMix = [0.50, 0.38, 0.12]; $0.infrared = 0.55; $0.grain *= 1.2; $0.halation = 0.3
             }),
        film("ortho80", "Ilford", "Ortho Plus 80", 80, .blackWhite, tSheet, "B/N",
             "Ortocromatica: cieca al rosso, labbra e pelle scure, cieli chiari.", bw(80) {
                 $0.contrast = 1.30; $0.bwMix = [0.04, 0.58, 0.38]; $0.grain *= 0.85
             }),
        film("kentmere100", "Kentmere", "Pan 100", 100, .blackWhite, t135_120, "B/N",
             "Economica e onesta, con un filo di alone attorno alle luci.", bw(100) {
                 $0.contrast = 1.14; $0.grain *= 1.2; $0.halation = 0.3
             }),
        film("kentmere400", "Kentmere", "Pan 400", 400, .blackWhite, t135_120, "B/N",
             "La 400 da tutti i giorni: grana visibile, luci che fioriscono.", bw(400) {
                 $0.contrast = 1.14; $0.grain *= 1.1; $0.halation = 0.3
             }),
        film("acros100", "Fujifilm", "Neopan Acros 100 II", 100, .blackWhite, t135_120, "B/N",
             "Grana tra le più fini, neri densi, nitidezza altissima: perfetta per le lunghe esposizioni.", bw(100, tabular: true) {
                 $0.contrast = 1.26; $0.black = 0.012; $0.bwMix = [0.22, 0.58, 0.20]
                 $0.grain *= 0.85; $0.acutance = 0.97
             }),
        film("neopan400", "Fujifilm", "Neopan 400", 400, .blackWhite, t135_120, "B/N",
             "Contrasto pulito e neri netti, la 400 giapponese.", discontinued: true, bw(400) {
                 $0.contrast = 1.24
             }),
        film("neopan1600", "Fujifilm", "Neopan 1600", 1600, .blackWhite, t135, "B/N",
             "Contrasto duro e grana secca: la strada giapponese di notte.", discontinued: true, bw(1600) {
                 $0.contrast = 1.34; $0.toe = 2.8
             }),
        film("apx100", "Agfa", "APX 100", 100, .blackWhite, t135_120, "B/N",
             "Grigi lunghi e delicati, scuola tedesca.", bw(100) { $0.contrast = 1.18 }),
        film("apx400", "Agfa", "APX 400", 400, .blackWhite, t135, "B/N",
             "Grana classica e contrasto medio.", bw(400) { $0.contrast = 1.16; $0.grain *= 1.05 }),
        film("retro80s", "Rollei", "Retro 80S", 80, .blackWhite, t135_120, "B/N",
             "Sensibile fino al vicino infrarosso: contrasto alto, pelle luminosa, cieli scuri.", bw(80) {
                 $0.contrast = 1.36; $0.bwMix = [0.48, 0.40, 0.12]; $0.infrared = 0.5; $0.grain *= 0.85
             }),
        film("rpx25", "Rollei", "RPX 25", 25, .blackWhite, tSheet, "B/N",
             "25 ISO: grana invisibile, nitidezza estrema, serve il cavalletto.", bw(25) {
                 $0.contrast = 1.30; $0.acutance = 0.98
             }),
        film("rpx400", "Rollei", "RPX 400", 400, .blackWhite, t135_120, "B/N",
             "Classica 400 dalla grana piena.", bw(400) { $0.contrast = 1.18 }),
        film("ir400", "Rollei", "Infrared 400", 400, .blackWhite, tSheet, "B/N",
             "Infrarosso: con il filtro R72 dà fogliame bianco, cieli neri, pelle di cera e luci che sbavano.", bw(400) {
                 $0.contrast = 1.35; $0.bwMix = [0.46, 0.42, 0.12]; $0.infrared = 1; $0.halation = 0.5; $0.halationRadius = 0.4
             }),
        film("fomapan100", "Foma", "Fomapan 100 Classic", 100, .blackWhite, tAll, "B/N",
             "Vecchia scuola: grana evidente per una 100 e luci che si allargano.", bw(100) {
                 $0.contrast = 1.20; $0.grain *= 1.3; $0.halation = 0.45
             }),
        film("fomapan200", "Foma", "Fomapan 200 Creative", 200, .blackWhite, tSheet, "B/N",
             "Via di mezzo boema, toni morbidi.", bw(200) { $0.contrast = 1.16; $0.grain *= 1.15; $0.halation = 0.4 }),
        film("fomapan400", "Foma", "Fomapan 400 Action", 400, .blackWhite, tSheet, "B/N",
             "Grana grossa, neri velati e aloni: sembra uscita dagli anni '60.", bw(400) {
                 $0.contrast = 1.16; $0.black = 0.03; $0.grain *= 1.25; $0.halation = 0.5
             }),
        film("retropan320", "Foma", "Retropan 320 Soft", 320, .blackWhite, t135_120, "B/N",
             "Contrasto bassissimo e grana larga, per stampe morbide d'altri tempi.", bw(320) {
                 $0.contrast = 1.0; $0.black = 0.04; $0.grain *= 1.3; $0.halation = 0.4
             }),
        film("cms20", "Adox", "CMS 20 II", 20, .blackWhite, tSheet, "B/N",
             "La pellicola più nitida al mondo: nessuna grana, contrasto altissimo.", bw(20) {
                 $0.contrast = 1.5; $0.grain *= 0.5; $0.acutance = 1.0
             }),
        film("silvermax", "Adox", "Silvermax 100", 100, .blackWhite, t135, "B/N",
             "Tanto argento e una scala tonale lunghissima.", discontinued: true, bw(100) {
                 $0.contrast = 1.10; $0.latOver = 10; $0.shoulder = 2.3
             }),
        film("pancro400", "Bergger", "Pancro 400", 400, .blackWhite, tAll, "B/N",
             "Doppia emulsione francese: morbida, granulosa, latitudine ampia.", bw(400) {
                 $0.contrast = 1.08; $0.grain *= 1.15
             }),
        film("streetpan", "JCH", "StreetPan 400", 400, .blackWhite, t135_120, "B/N",
             "Nata per la sorveglianza: rosso esteso, contrasto alto, neri decisi.", bw(400) {
                 $0.contrast = 1.34; $0.bwMix = [0.45, 0.40, 0.15]
             }),
        film("p30", "Ferrania", "P30", 80, .blackWhite, t135_120, "B/N",
             "Il bianco e nero del cinema italiano: neri profondissimi, grana finissima, contrasto da Fellini.", bw(80) {
                 $0.contrast = 1.42; $0.black = 0.008; $0.toe = 3.0; $0.grain *= 0.85
             }),
        film("orto50", "Ferrania", "Orto 50", 50, .blackWhite, t135, "B/N",
             "Ortocromatica italiana: rossi scuri, incarnati drammatici.", bw(50) {
                 $0.contrast = 1.34; $0.bwMix = [0.03, 0.57, 0.40]; $0.grain *= 0.85
             }),
        film("berlin400", "Lomography", "Berlin Kino 400", 400, .blackWhite, t135_120, "B/N",
             "Ispirata al cinema tedesco: grigi morbidi e grana presente.", bw(400) {
                 $0.contrast = 1.15; $0.grain *= 1.15; $0.halation = 0.25
             }),
        film("fantome8", "Lomography", "Fantôme Kino 8", 8, .blackWhite, t135, "B/N",
             "8 ISO: contrasto estremo, pochi grigi, ombre che spariscono.", bw(8) {
                 $0.contrast = 1.7; $0.toe = 3.2; $0.shoulder = 3.6; $0.latUnder = 3
             }),
        film("orca100", "Lomography", "Orca 100", 100, .blackWhite, ["110"], "B/N",
             "Il bianco e nero per le cartucce 110.", bw(100) { $0.contrast = 1.2; $0.grain *= 1.3; $0.halation = 0.4 }),
        film("scala50", "Adox", "Scala 50", 50, .blackWhite, t135, "B/N invertibile",
             "Diapositiva in bianco e nero: neri assoluti e luci cristalline, nessun margine d'errore.", bw(50) {
                 $0.norm = 0; $0.contrast = 1.5; $0.latOver = 5; $0.shoulder = 4; $0.black = 0.004; $0.white = 0.995
                 $0.chOffset = [0.25, 0.25, 0.25]; $0.grain *= 0.8
             }),
        film("hie", "Kodak", "High‑Speed Infrared HIE", 400, .blackWhite, t135, "B/N",
             "Infrarosso senza strato anti‑alone: luci che esplodono in un bagliore lattiginoso.", discontinued: true, bw(400) {
                 $0.contrast = 1.3; $0.bwMix = [0.46, 0.42, 0.12]; $0.infrared = 1; $0.grain *= 1.6
                 $0.halation = 0.7; $0.halationRadius = 0.45
             }),
        film("techpan", "Kodak", "Technical Pan", 25, .blackWhite, t135_120, "B/N",
             "Nata per usi scientifici: grana nulla, rosso esteso, contrasto durissimo.", discontinued: true, bw(25) {
                 $0.contrast = 1.5; $0.bwMix = [0.42, 0.42, 0.16]; $0.grain *= 0.6; $0.acutance = 1.0
             }),
    ]

    // ── Istantanee ──
    static let instants: [FilmStock] = [
        film("pol600", "Polaroid", "Color 600", 640, .instant, ["600", "itype"], "Integrale",
             "La Polaroid di oggi: colori lattiginosi, ombre bluastre, luci calde e nessuna certezza.", instant(640) {
                 $0.chOffset += [0.05, 0.08, -0.12]
                 $0.shadowTint = [0, 0.012, 0.030]; $0.highlightTint = [0.030, 0.020, -0.020]
                 $0.saturation = 0.85
                 $0.hue = [.red: H(4, 0.95, 0), .green: H(-8, 0.85, 0), .blue: H(-10, 0.8, 0)]
             }),
        film("polsx70", "Polaroid", "Color SX‑70", 160, .instant, ["sx70"], "Integrale",
             "Più lenta e più morbida della 600: toni caldi e pastello, serve tanta luce.", instant(160) {
                 $0.contrast = 1.16
                 $0.chOffset += [0.08, 0.08, -0.14]
                 $0.shadowTint = [0.004, 0.010, 0.026]; $0.highlightTint = [0.032, 0.022, -0.022]
                 $0.saturation = 0.88
                 $0.hue = [.green: H(-8, 0.85, 0), .blue: H(-10, 0.8, 0)]
             }),
        film("polbw600", "Polaroid", "B&W 600", 640, .instant, ["600", "itype"], "Integrale",
             "Bianco e nero istantaneo dal contrasto forte e dai neri caldi.", instant(640) {
                 $0.kind = .bw; $0.contrast = 1.32; $0.black = 0.06; $0.white = 0.93
                 $0.tone = [0.010, 0.002, -0.012]; $0.grainChroma = 0
             }),
        film("polbwsx70", "Polaroid", "B&W SX‑70", 160, .instant, ["sx70"], "Integrale",
             "Bianco e nero per SX‑70: morbido, con i grigi che virano al seppia.", instant(160) {
                 $0.kind = .bw; $0.contrast = 1.25; $0.black = 0.06; $0.white = 0.93
                 $0.tone = [0.014, 0.004, -0.016]; $0.grainChroma = 0
             }),
        film("timezero", "Polaroid", "Time‑Zero (d'epoca)", 150, .instant, ["sx70"], "Integrale",
             "L'originale degli anni '80, sbiadita dal tempo: neri marroni, luci gialle.", discontinued: true, instant(150) {
                 $0.contrast = 1.10; $0.black = 0.09; $0.saturation = 0.75
                 $0.chOffset += [0.10, 0.06, -0.20]
                 $0.shadowTint = [0.014, 0.006, 0]; $0.highlightTint = [0.035, 0.025, -0.030]
             }),
        film("instaxmini", "Fujifilm", "Instax Mini Color", 800, .instant, ["instax-mini"], "Integrale",
             "Nitida e fredda per un'istantanea: contrasto alto, luci che bruciano in fretta.", instant(800) {
                 $0.contrast = 1.3; $0.black = 0.04; $0.white = 0.97; $0.latOver = 3; $0.latUnder = 3; $0.norm = 0.2
                 $0.expSat = 1.15; $0.saturation = 1.0; $0.acutance = 0.5; $0.grainSize = 0.04
                 $0.chOffset += [-0.03, 0.03, 0.08]; $0.shadowTint = [-0.004, 0.004, 0.012]
                 $0.hue = [.orange: H(-2, 1.05, 0.02), .green: H(6, 1.05, 0)]
             }),
        film("instaxsquare", "Fujifilm", "Instax Square Color", 800, .instant, ["instax-square"], "Integrale",
             "Lo stesso carattere Instax in formato quadrato.", instant(800) {
                 $0.contrast = 1.3; $0.black = 0.04; $0.white = 0.97; $0.latOver = 3; $0.latUnder = 3; $0.norm = 0.2
                 $0.expSat = 1.15; $0.saturation = 1.0; $0.acutance = 0.5; $0.grainSize = 0.04
                 $0.chOffset += [-0.03, 0.03, 0.08]; $0.shadowTint = [-0.004, 0.004, 0.012]
                 $0.hue = [.orange: H(-2, 1.05, 0.02), .green: H(6, 1.05, 0)]
             }),
        film("instaxwide", "Fujifilm", "Instax Wide Color", 800, .instant, ["instax-wide"], "Integrale",
             "Instax grande e orizzontale: più superficie, stessi colori freschi.", instant(800) {
                 $0.contrast = 1.3; $0.black = 0.04; $0.white = 0.97; $0.latOver = 3; $0.latUnder = 3; $0.norm = 0.2
                 $0.expSat = 1.15; $0.saturation = 1.0; $0.acutance = 0.5; $0.grainSize = 0.04
                 $0.chOffset += [-0.03, 0.03, 0.08]; $0.shadowTint = [-0.004, 0.004, 0.012]
                 $0.hue = [.orange: H(-2, 1.05, 0.02), .green: H(6, 1.05, 0)]
             }),
        film("instaxmono", "Fujifilm", "Instax Mini Monochrome", 800, .instant, ["instax-mini"], "Integrale",
             "Instax in bianco e nero: contrasto secco e grigi freddi.", instant(800) {
                 $0.kind = .bw; $0.contrast = 1.35; $0.black = 0.05; $0.white = 0.96; $0.acutance = 0.5
                 $0.tone = [-0.004, 0, 0.006]; $0.grainChroma = 0
             }),
        film("fp100c", "Fujifilm", "FP‑100C", 100, .instant, ["pack"], "A strappo",
             "L'ultima pack film a colori: pulita, satura, verdi freddi. Fuori produzione dal 2016.", discontinued: true, instant(100) {
                 $0.contrast = 1.25; $0.black = 0.03; $0.white = 0.97; $0.latOver = 4; $0.latUnder = 4; $0.norm = 0.2
                 $0.expSat = 1.2; $0.saturation = 1.0; $0.acutance = 0.7; $0.grainSize = 0.03
                 $0.chOffset += [-0.02, 0.06, 0.04]
             }),
        film("fp3000b", "Fujifilm", "FP‑3000B", 3200, .instant, ["pack"], "A strappo",
             "Pack film bianco e nero da 3200 ISO: neri vellutati, stampe pronte in 15 secondi.", discontinued: true, instant(3200) {
                 $0.kind = .bw; $0.contrast = 1.35; $0.black = 0.03; $0.white = 0.97; $0.acutance = 0.7
                 $0.grain = 0.12; $0.grainSize = 0.03; $0.grainChroma = 0
             }),
    ]

    // ── Speciali ──
    static let specials: [FilmStock] = [
        film("lomopurple", "Lomography", "LomoChrome Purple", 400, .special, ["135", "120", "110"], "C‑41",
             "I verdi diventano viola, i blu virano al verde acqua, i rossi restano rossi.", neg(400) {
                 $0.contrast = 1.12; $0.expSat = 1.1
                 $0.preMix = [1.0, 0.3, -0.3, 0.2, -0.1, 0.9, 0.0, 1.2, -0.2]
                 $0.grain *= 1.2
             }),
        film("lomoturquoise", "Lomography", "LomoChrome Turquoise", 400, .special, ["135", "120", "110"], "C‑41",
             "Pelle turchese e cieli arancio: i colori caldi e freddi si scambiano di posto.", neg(400) {
                 $0.contrast = 1.12
                 $0.preMix = [0.1, 0.2, 0.7, 0.3, 0.7, 0.0, 0.9, 0.3, -0.2]
                 $0.grain *= 1.2
             }),
        film("lomometropolis", "Lomography", "LomoChrome Metropolis", 400, .special, ["135", "120", "110"], "C‑41",
             "Colori spenti, contrasto forte, toni da città sotto un cielo di piombo.", neg(400) {
                 $0.contrast = 1.26; $0.saturation = 0.55; $0.black = 0.03
                 $0.chOffset += [0.04, 0.06, -0.10]; $0.shadowTint = [-0.006, 0.002, 0.010]
                 $0.grain *= 1.2
             }),
        film("redscale", "Lomography", "Redscale XR 50‑200", 100, .special, ["135", "120", "110"], "C‑41",
             "Pellicola caricata al contrario: tutto diventa rosso, arancio e giallo.", neg(100) {
                 $0.contrast = 1.2; $0.saturation = 0.85
                 $0.chOffset += [1.0, -0.1, -2.2]; $0.grain *= 1.4
             }),
        film("aerochrome", "Kodak", "Aerochrome III 1443", 400, .special, t135_120, "E‑6",
             "Infrarosso a falsi colori: la vegetazione diventa rosa e magenta. Leggendaria e introvabile.",
             discontinued: true, slide(400) {
                 $0.contrast = 1.3; $0.expSat = 1.2
                 $0.preMix = [0.2, 1.6, -0.8, 1.0, 0.0, 0.0, 0.0, 1.0, 0.0]
             }),
    ]
}
