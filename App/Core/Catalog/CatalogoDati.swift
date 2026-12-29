import Foundation
import simd

/// Pellicole, filtri e bagni scritti come dati: `films.json`, `filters.json` e `developers.json` nelle risorse.
///
/// Una pellicola parte da una famiglia di base (negativo colore, diapositiva, bianco e nero, istantanea)
/// e nel file porta solo ciò che la distingue: così una voce si legge e si corregge a mano.
/// Qui c'è sia la lettura sia la scrittura, perché il catalogo si possa riordinare senza toccarlo a mano
/// (`rullino-render --catalog-export CARTELLA`).
public enum CatalogData {
    /// Quello che non si è riuscito a leggere, per `Catalog.problems()`.
    public private(set) static var loadProblems: [String] = []
    private static let lock = NSLock()

    private static func complain(_ text: String) {
        lock.lock(); loadProblems.append(text); lock.unlock()
    }

    // MARK: - Lettura

    static func objects(_ name: String) -> [[String: Any]] {
        guard let url = Catalog.bundle.url(forResource: name, withExtension: "json"), let data = try? Data(contentsOf: url) else {
            complain("\(name).json: manca tra le risorse")
            return []
        }
        return objects(data, name: name)
    }

    public static func objects(_ data: Data, name: String) -> [[String: Any]] {
        guard let list = (try? JSONSerialization.jsonObject(with: data)) as? [[String: Any]] else {
            complain("\(name).json: non è un elenco di voci leggibile")
            return []
        }
        return list
    }

    private static func int(_ v: Any?) -> Int? { (v as? NSNumber)?.intValue }
    private static func dbl(_ v: Any?) -> Double? { (v as? NSNumber)?.doubleValue }
    private static func flt(_ v: Any?) -> Float? { (v as? NSNumber).map { Float($0.doubleValue) } }
    private static func d3(_ v: Any?) -> SIMD3<Double>? {
        guard let a = v as? [NSNumber], a.count == 3 else { return nil }
        return SIMD3(a[0].doubleValue, a[1].doubleValue, a[2].doubleValue)
    }
    private static func f3(_ v: Any?) -> SIMD3<Float>? { d3(v).map { SIMD3(Float($0.x), Float($0.y), Float($0.z)) } }

    public static func films(_ list: [[String: Any]], file: String = "films") -> [FilmStock] {
        var out: [FilmStock] = []
        for (i, o) in list.enumerated() {
            guard let id = o["id"] as? String, let brand = o["brand"] as? String, let name = o["name"] as? String,
                  let iso = int(o["iso"]), let cat = (o["category"] as? String).flatMap(FilmStock.Category.init(rawValue:)),
                  let types = o["types"] as? [String], let process = o["process"] as? String, let blurb = o["blurb"] as? String,
                  let baseName = o["base"] as? String, var look = FilmLook.base(baseName, iso: int(o["baseISO"]) ?? iso) else {
                complain("\(file).json: la voce \(i + 1) (\(o["id"] as? String ?? "senza id")) non si legge")
                continue
            }
            if let over = o["look"] as? [String: Any] {
                for key in look.apply(over) { complain("\(file).json: \(id) ha una voce di resa sconosciuta o scritta male, «\(key)»") }
            }
            let known: Set<String> = ["id", "brand", "name", "iso", "category", "types", "process", "discontinued", "blurb", "base", "baseISO", "look"]
            for key in o.keys where !known.contains(key) { complain("\(file).json: \(id) ha una voce sconosciuta, «\(key)»") }
            out.append(FilmStock(id: id, brand: brand, name: name, iso: iso, category: cat, types: types, process: process,
                                 discontinued: o["discontinued"] as? Bool ?? false, blurb: blurb, look: look))
        }
        return out
    }

    public static func filters(_ list: [[String: Any]], file: String = "filters") -> [LensFilter] {
        var out: [LensFilter] = []
        for (i, o) in list.enumerated() {
            guard let id = o["id"] as? String, let name = o["name"] as? String, let group = o["group"] as? String,
                  let stops = dbl(o["stops"]), let rgb = f3(o["rgb"]), let blurb = o["blurb"] as? String else {
                complain("\(file).json: la voce \(i + 1) (\(o["id"] as? String ?? "senza id")) non si legge")
                continue
            }
            let known: Set<String> = ["id", "name", "group", "stops", "rgb", "mist", "grad", "star", "corner", "veil", "polar", "infrared", "blurb"]
            for key in o.keys where !known.contains(key) { complain("\(file).json: \(id) ha una voce sconosciuta, «\(key)»") }
            out.append(LensFilter(id: id, name: name, group: group, stops: stops, rgb: rgb, mist: flt(o["mist"]) ?? 0, grad: f3(o["grad"]),
                                  star: int(o["star"]) ?? 0, corner: flt(o["corner"]) ?? 0, veil: flt(o["veil"]) ?? 0,
                                  polar: flt(o["polar"]) ?? 0, infrared: o["infrared"] as? Bool ?? false, blurb: blurb))
        }
        return out
    }

    public static func developers(_ list: [[String: Any]], file: String = "developers") -> [Developer] {
        var out: [Developer] = []
        for (i, o) in list.enumerated() {
            guard let id = o["id"] as? String, let name = o["name"] as? String, let maker = o["maker"] as? String,
                  let family = (o["family"] as? String).flatMap(Developer.Family.init(rawValue:)), let dilution = o["dilution"] as? String,
                  let minutes = dbl(o["minutes"]), let celsius = dbl(o["celsius"]), let blurb = o["blurb"] as? String else {
                complain("\(file).json: la voce \(i + 1) (\(o["id"] as? String ?? "senza id")) non si legge")
                continue
            }
            let known: Set<String> = ["id", "name", "maker", "family", "dilution", "minutes", "celsius", "fixedTime", "grain", "grainSize",
                                      "acutance", "contrast", "speed", "compensating", "fog", "stain", "blurb"]
            for key in o.keys where !known.contains(key) { complain("\(file).json: \(id) ha una voce sconosciuta, «\(key)»") }
            out.append(Developer(id: id, name: name, maker: maker, family: family, dilution: dilution, minutes: minutes, celsius: celsius,
                                 fixedTime: o["fixedTime"] as? Bool ?? false, grain: flt(o["grain"]) ?? 1, grainSize: flt(o["grainSize"]) ?? 1,
                                 acutance: flt(o["acutance"]) ?? 0, contrast: dbl(o["contrast"]) ?? 1, speed: dbl(o["speed"]) ?? 0,
                                 compensating: dbl(o["compensating"]) ?? 0, fog: dbl(o["fog"]) ?? 0, stain: d3(o["stain"]) ?? .zero, blurb: blurb))
        }
        return out
    }

    // MARK: - La resa di una pellicola, voce per voce

    fileprivate enum Field {
        case f(WritableKeyPath<FilmLook, Float>)
        case d(WritableKeyPath<FilmLook, Double>)
        case f3(WritableKeyPath<FilmLook, SIMD3<Float>>)
        case d3(WritableKeyPath<FilmLook, SIMD3<Double>>)
        case kind, preMix, hue
    }

    /// Tutte le voci di `FilmLook`, nell'ordine in cui si scrivono.
    fileprivate static let lookFields: [(String, Field)] = [
        ("kind", .kind), ("preMix", .preMix), ("bwMix", .f3(\.bwMix)), ("infrared", .f(\.infrared)),
        ("latUnder", .f(\.latUnder)), ("latOver", .f(\.latOver)), ("latOverRGB", .f3(\.latOverRGB)), ("norm", .f(\.norm)),
        ("contrast", .d(\.contrast)), ("mid", .d(\.mid)), ("black", .d(\.black)), ("white", .d(\.white)),
        ("toe", .d(\.toe)), ("shoulder", .d(\.shoulder)), ("chContrast", .d3(\.chContrast)), ("chOffset", .d3(\.chOffset)),
        ("expSat", .d(\.expSat)), ("saturation", .d(\.saturation)), ("shadowTint", .d3(\.shadowTint)),
        ("highlightTint", .d3(\.highlightTint)), ("hue", .hue), ("tone", .d3(\.tone)),
        ("grain", .f(\.grain)), ("grainSize", .f(\.grainSize)), ("grainChroma", .f(\.grainChroma)),
        ("halation", .f(\.halation)), ("halationColor", .f3(\.halationColor)), ("halationRadius", .f(\.halationRadius)),
        ("acutance", .f(\.acutance)),
    ]

    fileprivate static let bandNames: [(String, HueBand)] = [
        ("red", .red), ("orange", .orange), ("yellow", .yellow), ("green", .green), ("cyan", .cyan), ("blue", .blue), ("magenta", .magenta),
    ]

    // MARK: - Scrittura

    /// I numeri con la virgola doppia si scrivono a sei decimali: oltre, è solo rumore dei conti.
    static func tidy(_ x: Double) -> Double { (x * 1e6).rounded() / 1e6 + 0 }
    static func num(_ x: Double) -> String {
        let r = tidy(x)
        return r == r.rounded() && abs(r) < 1e15 ? String(Int(r)) : "\(r)"
    }
    static func num(_ x: Float) -> String { x == x.rounded() && abs(x) < 1e7 ? String(Int(x)) : "\(x)" }
    static func num(_ v: SIMD3<Double>) -> String { "[\(num(v.x)), \(num(v.y)), \(num(v.z))]" }
    static func num(_ v: SIMD3<Float>) -> String { "[\(num(v.x)), \(num(v.y)), \(num(v.z))]" }
    static func str(_ s: String) -> String {
        let enc = JSONEncoder()
        enc.outputFormatting = [.withoutEscapingSlashes]
        return (try? enc.encode(s)).flatMap { String(data: $0, encoding: .utf8) } ?? "\"\""
    }
    private static func list(_ a: [String]) -> String { "[" + a.map(str).joined(separator: ", ") + "]" }

    /// Le voci in cui `look` si distingue dalla base, già scritte.
    private static func overrides(_ look: FilmLook, from base: FilmLook) -> [(String, String)] {
        var out: [(String, String)] = []
        for (name, field) in lookFields {
            switch field {
            case .f(let k): if look[keyPath: k] != base[keyPath: k] { out.append((name, num(look[keyPath: k]))) }
            case .d(let k): if tidy(look[keyPath: k]) != tidy(base[keyPath: k]) { out.append((name, num(look[keyPath: k]))) }
            case .f3(let k): if look[keyPath: k] != base[keyPath: k] { out.append((name, num(look[keyPath: k]))) }
            case .d3(let k):
                let a = look[keyPath: k], b = base[keyPath: k]
                if tidy(a.x) != tidy(b.x) || tidy(a.y) != tidy(b.y) || tidy(a.z) != tidy(b.z) { out.append((name, num(a))) }
            case .kind:
                if look.kind != base.kind { out.append((name, str(look.kind == .bw ? "bw" : "color"))) }
            case .preMix:
                if look.preMix != base.preMix, let m = look.preMix { out.append((name, "[" + m.map { num($0) }.joined(separator: ", ") + "]")) }
            case .hue:
                guard look.hue != base.hue else { continue }
                let bands = bandNames.compactMap { n, b in look.hue[b].map { "\(str(n)): [\(num($0.shift)), \(num($0.sat)), \(num($0.lum))]" } }
                out.append((name, "{" + bands.joined(separator: ", ") + "}"))
            }
        }
        return out
    }

    public static func filmsJSON(_ films: [FilmStock]) -> String {
        var entries: [String] = []
        for f in films {
            // la base è quella da cui la pellicola si distingue di meno
            var best: (String, [(String, String)])?
            for name in FilmLook.baseNames {
                guard let base = FilmLook.base(name, iso: f.iso) else { continue }
                let o = overrides(f.look, from: base)
                if best == nil || o.count < best!.1.count { best = (name, o) }
            }
            guard let (base, over) = best else { continue }
            var lines = [
                "    \"id\": \(str(f.id)), \"brand\": \(str(f.brand)), \"name\": \(str(f.name)), \"iso\": \(f.iso), \"category\": \(str(f.category.rawValue)),",
                "    \"types\": \(list(f.types)), \"process\": \(str(f.process)),\(f.discontinued ? " \"discontinued\": true," : "")",
                "    \"blurb\": \(str(f.blurb)),",
            ]
            if over.isEmpty {
                lines.append("    \"base\": \(str(base))")
            } else {
                lines.append("    \"base\": \(str(base)),")
                lines.append("    \"look\": {")
                lines.append(over.map { "      \(str($0.0)): \($0.1)" }.joined(separator: ",\n"))
                lines.append("    }")
            }
            entries.append("  {\n" + lines.joined(separator: "\n") + "\n  }")
        }
        return "[\n" + entries.joined(separator: ",\n") + "\n]\n"
    }

    public static func filtersJSON(_ filters: [LensFilter]) -> String {
        let entries = filters.map { f -> String in
            var parts = ["\"id\": \(str(f.id))", "\"name\": \(str(f.name))", "\"group\": \(str(f.group))", "\"stops\": \(num(f.stops))", "\"rgb\": \(num(f.rgb))"]
            if f.mist != 0 { parts.append("\"mist\": \(num(f.mist))") }
            if let g = f.grad { parts.append("\"grad\": \(num(g))") }
            if f.star != 0 { parts.append("\"star\": \(f.star)") }
            if f.corner != 0 { parts.append("\"corner\": \(num(f.corner))") }
            if f.veil != 0 { parts.append("\"veil\": \(num(f.veil))") }
            if f.polar != 0 { parts.append("\"polar\": \(num(f.polar))") }
            if f.infrared { parts.append("\"infrared\": true") }
            return "  {\n    " + parts.joined(separator: ", ") + ",\n    \"blurb\": \(str(f.blurb))\n  }"
        }
        return "[\n" + entries.joined(separator: ",\n") + "\n]\n"
    }

    public static func developersJSON(_ devs: [Developer]) -> String {
        let entries = devs.map { d -> String in
            let a = ["\"id\": \(str(d.id))", "\"name\": \(str(d.name))", "\"maker\": \(str(d.maker))", "\"family\": \(str(d.family.rawValue))"]
            var b = ["\"dilution\": \(str(d.dilution))", "\"minutes\": \(num(d.minutes))", "\"celsius\": \(num(d.celsius))"]
            if d.fixedTime { b.append("\"fixedTime\": true") }
            if d.grain != 1 { b.append("\"grain\": \(num(d.grain))") }
            if d.grainSize != 1 { b.append("\"grainSize\": \(num(d.grainSize))") }
            if d.acutance != 0 { b.append("\"acutance\": \(num(d.acutance))") }
            if d.contrast != 1 { b.append("\"contrast\": \(num(d.contrast))") }
            if d.speed != 0 { b.append("\"speed\": \(num(d.speed))") }
            if d.compensating != 0 { b.append("\"compensating\": \(num(d.compensating))") }
            if d.fog != 0 { b.append("\"fog\": \(num(d.fog))") }
            if d.stain != .zero { b.append("\"stain\": \(num(d.stain))") }
            return "  {\n    " + a.joined(separator: ", ") + ",\n    " + b.joined(separator: ", ") + ",\n    \"blurb\": \(str(d.blurb))\n  }"
        }
        return "[\n" + entries.joined(separator: ",\n") + "\n]\n"
    }
}

extension FilmLook {
    /// Posa sulla resa le voci di un oggetto JSON.
    /// - Returns: le chiavi che non conosce o che sono scritte male.
    @discardableResult
    mutating func apply(_ o: [String: Any]) -> [String] {
        var bad: [String] = []
        let fields = Dictionary(uniqueKeysWithValues: CatalogData.lookFields.map { ($0.0, $0.1) })
        for (key, value) in o {
            guard let field = fields[key] else { bad.append(key); continue }
            let n = (value as? NSNumber)?.doubleValue
            let v = (value as? [NSNumber]).map { $0.map(\.doubleValue) }
            switch field {
            case .f(let k): if let n { self[keyPath: k] = Float(n) } else { bad.append(key) }
            case .d(let k): if let n { self[keyPath: k] = n } else { bad.append(key) }
            case .f3(let k): if let v, v.count == 3 { self[keyPath: k] = SIMD3(Float(v[0]), Float(v[1]), Float(v[2])) } else { bad.append(key) }
            case .d3(let k): if let v, v.count == 3 { self[keyPath: k] = SIMD3(v[0], v[1], v[2]) } else { bad.append(key) }
            case .kind:
                switch value as? String {
                case "bw": kind = .bw
                case "color": kind = .color
                default: bad.append(key)
                }
            case .preMix:
                if let v, v.count == 9 { preMix = v.map { Float($0) } } else { bad.append(key) }
            case .hue:
                guard let bands = value as? [String: Any] else { bad.append(key); continue }
                var out: [HueBand: HueAdjust] = [:]
                for (name, raw) in bands {
                    guard let band = CatalogData.bandNames.first(where: { $0.0 == name })?.1,
                          let a = (raw as? [NSNumber])?.map(\.doubleValue), a.count == 3 else { bad.append("hue.\(name)"); continue }
                    out[band] = HueAdjust(a[0], a[1], a[2])
                }
                hue = out
            }
        }
        return bad
    }
}

extension CatalogData {
    /// Riscrive i tre file nello stile di casa, partendo dal catalogo caricato.
    public static func exportAll(to dir: URL) throws {
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try filmsJSON(Films.all).write(to: dir.appendingPathComponent("films.json"), atomically: true, encoding: .utf8)
        try filtersJSON(Filters.all).write(to: dir.appendingPathComponent("filters.json"), atomically: true, encoding: .utf8)
        try developersJSON(Developers.all).write(to: dir.appendingPathComponent("developers.json"), atomically: true, encoding: .utf8)
    }
}
