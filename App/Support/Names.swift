import Foundation

/// Come si chiamano, sullo schermo, macchine, ottiche, pellicole e bagni.
/// Di norma col loro nome vero. Con i «nomi descrittivi» ogni cosa è detta per quello che è
/// (tipo, anno, dati tecnici), senza marche; e chi vuole può scrivere i nomi di suo pugno.
enum Names {
    /// Il catalogo è stato compilato senza marche (chiave `RullinoNomiNeutri` di Info.plist): non si possono riaccendere.
    static let forced: Bool = {
        #if DEBUG
        if ProcessInfo.processInfo.environment["RULLINO_NEUTRAL"] == "1" { return true }
        #endif
        switch Bundle.main.object(forInfoDictionaryKey: "RullinoNomiNeutri") {
        case let b as Bool: return b
        case let s as String: return ["YES", "1", "TRUE"].contains(s.uppercased())
        default: return false
        }
    }()

    /// Scelta dell'utente (Note › Nomi descrittivi).
    static var chosen = false { didSet { if chosen != oldValue { stamp += 1 } } }
    /// Cambia a ogni modifica dei nomi: le viste che non guardano altro lo usano per ridisegnarsi.
    private(set) static var stamp = 0
    static var plain: Bool { forced || chosen }

    // MARK: Nomi scritti dall'utente

    private static let key = "nomi.v1"
    private(set) static var custom: [String: String] = (UserDefaults.standard.dictionary(forKey: key) as? [String: String]) ?? [:]

    static func customName(_ kind: String, _ id: String) -> String? { custom["\(kind):\(id)"] }

    static func set(_ name: String?, kind: String, id: String) {
        let clean = name?.trimmingCharacters(in: .whitespacesAndNewlines)
        custom["\(kind):\(id)"] = (clean?.isEmpty ?? true) ? nil : String(clean!.prefix(48))
        UserDefaults.standard.set(custom, forKey: key)
        stamp += 1
    }

    static func clearCustom() {
        custom = [:]
        UserDefaults.standard.removeObject(forKey: key)
        stamp += 1
    }

    /// Un file di nomi: `{ "c:<id>": "nome", "l:<id>": "nome", "f:<id>": "nome", "d:<id>": "nome" }`.
    @discardableResult
    static func importing(_ data: Data) -> Int {
        guard let dict = try? JSONDecoder().decode([String: String].self, from: data) else { return 0 }
        var n = 0
        for (k, v) in dict {
            let parts = k.split(separator: ":", maxSplits: 1).map(String.init)
            guard parts.count == 2, ["c", "l", "f", "d"].contains(parts[0]), let now = shown(parts[0], parts[1]) else { continue }
            // una voce lasciata com'era non è un nome nuovo
            guard v.trimmingCharacters(in: .whitespacesAndNewlines) != now else { continue }
            set(v, kind: parts[0], id: parts[1])
            n += 1
        }
        return n
    }

    /// Il file da riempire: ogni voce con il nome che ha adesso sullo schermo.
    static func exporting() -> Data {
        var out: [String: String] = [:]
        for c in Catalog.shared.cameras { out["c:\(c.id)"] = camera(c) }
        for l in Catalog.shared.lenses { out["l:\(l.id)"] = lens(l) }
        for f in Films.all { out["f:\(f.id)"] = film(f) }
        for d in Developers.all { out["d:\(d.id)"] = developer(d) }
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        return (try? enc.encode(out)) ?? Data()
    }

    /// Il nome che una voce ha adesso sullo schermo; nil se nel catalogo non c'è.
    private static func shown(_ kind: String, _ id: String) -> String? {
        switch kind {
        case "c": return Catalog.shared.camera(id).map { camera($0) }
        case "l": return Catalog.shared.lens(id).map { lens($0) }
        case "f": return Films.get(id).map { film($0) }
        default: return Developers.get(id).map { developer($0) }
        }
    }

    // MARK: Macchine

    private static let cameraKind: [String: String] = [
        "slr": "Reflex", "rangefinder": "Telemetro", "compact": "Compatta", "half-frame": "Mezzo formato", "panoramic": "Panoramica",
        "tlr": "Biottica", "mf-slr": "Reflex 120", "mf-rangefinder": "Telemetro 120", "folding": "Soffietto",
        "large-format": "Banco ottico", "toy": "Giocattolo", "instant": "Istantanea", "disposable": "Usa e getta", "pocket": "Pocket 110",
    ]

    /// Nomi descrittivi: «Reflex 1982», e una lettera quando lo stesso anno ne ha più d'una.
    private static let neutralCameras: [String: (kind: String, model: String)] = {
        var groups: [String: [Camera]] = [:]
        for c in Catalog.shared.cameras { groups["\(c.type)-\(c.year)", default: []].append(c) }
        var out: [String: (String, String)] = [:]
        for (_, list) in groups {
            for (i, c) in list.sorted(by: { $0.id < $1.id }).enumerated() {
                out[c.id] = (cameraKind[c.type] ?? "Fotocamera", list.count > 1 ? "\(c.year) \(letter(i))" : "\(c.year)")
            }
        }
        return out
    }()

    private static func letter(_ i: Int) -> String { String(UnicodeScalar(UInt8(65 + i % 26))) }

    /// La riga piccola sopra il modello (la marca, o il tipo di macchina).
    static func cameraBrand(_ c: Camera) -> String {
        guard plain else { return c.brand }
        return customName("c", c.id) != nil ? "" : Lingua.translate(neutralCameras[c.id]?.kind ?? "Fotocamera")
    }

    static func cameraModel(_ c: Camera) -> String {
        guard plain else { return c.model }
        return customName("c", c.id) ?? neutralCameras[c.id]?.model ?? "\(c.year)"
    }

    static func camera(_ c: Camera) -> String {
        guard plain else { return c.name }
        return [cameraBrand(c), cameraModel(c)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    // MARK: Ottiche

    private static let neutralLenses: [String: String] = {
        var groups: [String: [Lens]] = [:]
        for l in Catalog.shared.lenses { groups["\(l.mount)-\(l.focal)-\(l.focalEnd)-\(l.maxAperture)", default: []].append(l) }
        var out: [String: String] = [:]
        for (_, list) in groups {
            for (i, l) in list.sorted(by: { ($0.year, $0.id) < ($1.year, $1.id) }).enumerated() {
                var mm = l.focal == l.focal.rounded() ? "\(Int(l.focal))" : String(format: "%.1f", l.focal).replacingOccurrences(of: ".", with: ",")
                var stop = Exposure.label(aperture: l.maxAperture)
                if l.isZoom {
                    // uno zoom si descrive con tutta la corsa: «Zoom 35–105 mm f/3,5–4,5»
                    mm = "Zoom \(mm)–\(Exposure.ring(aperture: l.focalEnd))"
                    if l.maxApertureEnd > l.maxApertureShort * 1.02 { stop += "–" + Exposure.ring(aperture: l.maxApertureEnd) }
                }
                let base = "\(mm) mm \(stop)"
                out[l.id] = list.count > 1 ? "\(base) \(letter(i))" : base
            }
        }
        return out
    }()

    static func lensBrand(_ l: Lens) -> String { plain ? "" : l.brand }

    static func lens(_ l: Lens) -> String {
        guard plain else { return Lingua.name(l.name) }
        return customName("l", l.id) ?? Lingua.translate(neutralLenses[l.id] ?? "\(Int(l.focal)) mm")
    }

    static func mount(_ id: String) -> String {
        guard plain else { return Lingua.name(Catalog.shared.mountName(id)) }
        let all = Catalog.shared.mounts.keys.sorted()
        return tr("n° %@", "\((all.firstIndex(of: id) ?? 0) + 1)")
    }

    // MARK: Pellicole

    private static let neutralFilms: [String: String] = {
        var groups: [String: [FilmStock]] = [:]
        for f in Films.all { groups["\(f.category.rawValue)-\(f.iso)", default: []].append(f) }
        var out: [String: String] = [:]
        for (_, list) in groups {
            for (i, f) in list.enumerated() { out[f.id] = list.count > 1 ? "\(f.iso) \(letter(i))" : "\(f.iso)" }
        }
        return out
    }()

    static func filmBrand(_ f: FilmStock) -> String {
        guard plain else { return f.brand }
        return customName("f", f.id) != nil ? "" : Lingua.translate(f.category.title)
    }

    /// La riga piccola in cima all'etichetta: la marca, oppure il tipo di pellicola in una parola.
    static func filmTag(_ f: FilmStock) -> String {
        guard plain else { return f.brand }
        switch f.category {
        case .colorNegative: return tr("Colore")
        case .slide: return tr("Dia")
        case .blackWhite: return tr("B/N")
        case .instant: return tr("Istantanea")
        case .special: return tr("Speciale")
        }
    }

    /// Il formato del fotogramma: quelli delle istantanee portano il nome di chi li ha inventati.
    static func format(_ f: FilmFormat) -> String {
        guard plain else { return f.name }
        switch f.id {
        case "polaroid": return tr("Istantanea quadrata grande")
        case "instax-mini": return tr("Istantanea piccola")
        case "instax-square": return tr("Istantanea quadrata")
        case "instax-wide": return tr("Istantanea larga")
        default: return f.name
        }
    }

    /// Il tipo di pellicola che entra nella macchina.
    static func filmType(_ id: String) -> String {
        let real = Lingua.translate(FilmTypes.names[id] ?? id)
        guard plain else { return real }
        switch id {
        case "sx70": return tr("Cartuccia istantanea n° 1")
        case "600": return tr("Cartuccia istantanea n° 2")
        case "itype": return tr("Cartuccia istantanea n° 3")
        case "instax-mini": return tr("Cartuccia istantanea piccola")
        case "instax-square": return tr("Cartuccia istantanea quadrata")
        case "instax-wide": return tr("Cartuccia istantanea larga")
        default: return real
        }
    }

    static func filmName(_ f: FilmStock) -> String {
        guard plain else { return Lingua.name(f.name) }
        return customName("f", f.id) ?? neutralFilms[f.id] ?? "\(f.iso)"
    }

    static func film(_ f: FilmStock) -> String {
        guard plain else { return Lingua.name(f.fullName) }
        return [filmBrand(f), filmName(f)].filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Il trattamento che vuole la pellicola. Le sigle sono nomi dati da una marca: coi nomi descrittivi
    /// si dice a parole, con le stesse parole del bagno che le corrisponde.
    static func process(_ p: String) -> String {
        guard plain else { return p }
        switch p.replacingOccurrences(of: "\u{2011}", with: "-") {
        case "C-41": return tr("Cromogeno negativo")
        case "E-6": return tr("Invertibile")
        case "ECN-2": return tr("Cinematografico")
        case "K-14": return tr("Invertibile, colori nel bagno")
        default: return p
        }
    }

    // MARK: Bagni di sviluppo

    static func developer(_ d: Developer) -> String {
        guard plain else { return d.name }
        if let own = customName("d", d.id) { return own }
        switch d.family {
        case .c41: return tr("Cromogeno negativo")
        case .e6: return tr("Invertibile")
        case .ecn2: return tr("Cinematografico")
        case .bw:
            let all = Developers.all.filter { $0.family == .bw }
            return tr("Rivelatore %@", letter(all.firstIndex(of: d) ?? 0))
        }
    }

    static func developerMaker(_ d: Developer) -> String { plain ? "" : d.maker }

    // MARK: Testi

    /// Marche e nomi propri del catalogo, per riconoscere le frasi che ne parlano.
    private static let marks: [String] = {
        var words = Set<String>()
        let generic: Set<String> = ["color", "colour", "plus", "super", "auto", "pro", "mini", "wide", "square", "pan", "classic", "action",
                                    "creative", "soft", "retro", "kino", "negative", "the", "one", "now", "pocket", "instant", "automat",
                                    "simple", "use", "single", "flash", "baby", "macro", "asph", "pre", "rigid", "zoom", "black", "white",
                                    "monochrome", "infrared", "ortho", "orto", "pellicola", "film", "speed", "high", "technical", "max",
                                    "mat", "big", "sprocket", "rocket", "master", "star", "image", "time", "zero", "vista", "gold", "tiger"]
        func add(_ s: String) {
            for w in s.components(separatedBy: CharacterSet.alphanumerics.inverted) {
                let low = w.lowercased()
                guard low.count >= 3, low.contains(where: \.isLetter), !generic.contains(low) else { continue }
                words.insert(low)
            }
        }
        for c in Catalog.shared.cameras { add(c.brand); add(c.model) }
        for l in Catalog.shared.lenses { add(l.brand); add(l.name.components(separatedBy: " ").first ?? "") }
        for f in Films.all { add(f.brand); add(f.name) }
        for d in Developers.all { add(d.name); add(d.maker.components(separatedBy: " · ").joined(separator: " ")) }
        // parole comuni finite nei nomi dei rivelatori («fatto in casa», «trattamento negativo colore»)
        for w in ["fatto", "casa", "trattamento", "negativo", "colore", "invertibile", "cinematografico", "developer", "monobagno",
                  "carta", "pyro"] { words.remove(w) }
        return Array(words)
    }()

    /// Le marche vere e proprie: valgono anche come inizio di parola («lomografia», «rolleiflex»).
    private static let stems: [String] = {
        var words = Set<String>()
        func add(_ s: String) {
            for w in s.components(separatedBy: CharacterSet.alphanumerics.inverted) where w.count >= 4 { words.insert(w.lowercased()) }
        }
        for c in Catalog.shared.cameras { add(c.brand) }
        for l in Catalog.shared.lenses { add(l.brand) }
        for f in Films.all { add(f.brand) }
        for w in ["film", "color", "colour", "photo", "foto", "camera", "optical", "works", "company", "santa"] { words.remove(w) }
        return Array(words)
    }()

    /// Sigle di modello («F3», «OM‑1», «HC‑110»): una lettera o più, poi delle cifre.
    private static let code = try! NSRegularExpression(pattern: "(?<![\\p{L}\\d/])[A-Z]{1,4}[\u{2011}-]?\\d{1,4}[A-Za-z]{0,3}(?![\\p{L}\\d])")
    private static let plainCodes: Set<String> = ["C41", "E6", "ECN2", "RA4"]
    /// Parole con la maiuscola che non sono nomi di qualcuno.
    private static let plainCapitals: Set<String> = ["Japanese", "German", "Soviet", "Russian", "American", "British", "Italian", "French", "Swedish",
                                                     "Chinese", "Czech", "Swiss", "European", "East", "West", "Europe", "Japan", "Germany", "Italy"]

    /// La frase nomina qualcuno o qualcosa per nome: una sigla di modello, oppure un nome proprio a metà frase.
    /// Coi nomi descrittivi è più prudente lasciarla fuori, anche quando il nome non è nel catalogo.
    private static func named(_ sentence: String) -> Bool {
        let ns = sentence as NSString
        for m in code.matches(in: sentence, range: NSRange(location: 0, length: ns.length)) {
            let hit = ns.substring(with: m.range).replacingOccurrences(of: "\u{2011}", with: "").replacingOccurrences(of: "-", with: "")
            if !plainCodes.contains(hit.uppercased()) { return true }
        }
        var first = true
        var found = false
        sentence.enumerateSubstrings(in: sentence.startIndex..., options: .byWords) { word, _, _, stop in
            defer { first = false }
            guard let word, !first, word.count >= 3, let head = word.unicodeScalars.first else { return }
            guard CharacterSet.uppercaseLetters.contains(head),
                  word.unicodeScalars.dropFirst().allSatisfy({ CharacterSet.lowercaseLetters.contains($0) }) else { return }
            if !plainCapitals.contains(word) {
                found = true
                stop = true
            }
        }
        return found
    }

    /// Una descrizione del catalogo pronta da mostrare: nella lingua giusta e, se serve, senza marche.
    static func blurb(_ s: String) -> String { plain ? text(Lingua.translate(s)) : s }

    /// La descrizione pronta per essere impaginata: tradotta, e senza a capo dentro «f/2,8» o «35–70mm».
    static func shownBlurb(_ s: String) -> String { (plain ? blurb(s) : Lingua.translate(s)).unbroken }

    private static var textCache: [String: String] = [:]

    /// Una descrizione del catalogo. Con i nomi descrittivi restano solo le frasi che non nominano marche.
    static func text(_ s: String) -> String {
        guard plain, !s.isEmpty else { return s }
        if let hit = textCache[s] { return hit }
        var kept: [String] = []
        s.enumerateSubstrings(in: s.startIndex..., options: .bySentences) { sentence, _, _, _ in
            guard let sentence else { return }
            let words = Set(sentence.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted))
            if marks.contains(where: words.contains) { return }
            if words.contains(where: { w in w.count >= 4 && stems.contains { w.hasPrefix($0) } }) { return }
            if named(sentence) { return }
            kept.append(sentence)
        }
        let out = kept.joined().trimmingCharacters(in: .whitespacesAndNewlines)
        textCache[s] = out
        return out
    }
}

extension String {
    /// Per l'impaginazione: niente a capo dentro un'apertura («f/2,8») o una corsa («35–70mm»).
    var unbroken: String {
        replacingOccurrences(of: "f/", with: "f/\u{2060}").replacingOccurrences(of: "–", with: "\u{2060}–\u{2060}")
    }
}
