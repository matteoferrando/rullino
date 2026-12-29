import Foundation

/// Il controllo di coerenza del catalogo: quello che un refuso in un file JSON romperebbe in silenzio.
///
/// Lo usano l'autotest dell'app, `rullino-render --check` e i test del pacchetto.
extension Catalog {
    static let cameraTypes: Set<String> = ["slr", "rangefinder", "compact", "half-frame", "panoramic", "tlr", "mf-slr", "mf-rangefinder",
                                           "folding", "large-format", "toy", "instant", "disposable", "pocket"]
    static let viewfinders: Set<String> = ["slr", "rangefinder", "waist", "ground-glass", "direct"]
    static let meters: Set<String> = ["none", "center", "matrix", "cds", "spot", "selenium"]
    static let sounds: Set<String> = ["slr", "slr-heavy", "rangefinder", "compact", "leaf", "click", "instant"]
    static let shutterKinds: Set<String> = ["focal-metal", "focal-cloth", "leaf", "electronic", "simple"]
    static let coatings: Set<String> = ["none", "single", "multi"]
    /// Pellicole che non passano da un bagno: si sviluppano da sole o non si sviluppano più.
    static let selfDeveloping: Set<String> = ["sx70", "600", "itype", "instax-mini", "instax-square", "instax-wide", "pack"]

    public func problems() -> [String] {
        var out = CatalogData.loadProblems

        func doubles(_ ids: [String], _ what: String) {
            var seen = Set<String>()
            for id in ids where !seen.insert(id).inserted { out.append("\(what): l'id «\(id)» compare due volte") }
            for id in ids where id.isEmpty || id.contains(" ") { out.append("\(what): id vuoto o con spazi, «\(id)»") }
        }
        doubles(cameras.map(\.id), "fotocamere")
        doubles(lenses.map(\.id), "ottiche")
        doubles(Films.all.map(\.id), "pellicole")
        doubles(Filters.all.map(\.id), "filtri")
        doubles(Developers.all.map(\.id), "bagni")
        doubles(Formats.all.map(\.id), "formati")

        if Films.all.isEmpty { out.append("pellicole: l'elenco è vuoto") }
        if Filters.all.isEmpty { out.append("filtri: l'elenco è vuoto") }
        if Developers.all.isEmpty { out.append("bagni: l'elenco è vuoto") }

        let formatIDs = Set(Formats.all.map(\.id))
        let lensIDs = Set(lenses.map(\.id))
        var usedFixed = Set<String>(), usedMounts = Set<String>()

        // ── Fotocamere ──
        for c in cameras {
            let who = "fotocamera \(c.id)"
            if c.brand.isEmpty || c.model.isEmpty || c.blurb.isEmpty { out.append("\(who): marca, modello o descrizione mancante") }
            if !(1880...2030).contains(c.year) { out.append("\(who): anno \(c.year)") }
            if !Self.cameraTypes.contains(c.type) { out.append("\(who): tipo sconosciuto «\(c.type)»") }
            if !Self.viewfinders.contains(c.viewfinder) { out.append("\(who): mirino sconosciuto «\(c.viewfinder)»") }
            if !Self.meters.contains(c.meter) { out.append("\(who): esposimetro sconosciuto «\(c.meter)»") }
            if !Self.sounds.contains(c.sound) { out.append("\(who): rumore sconosciuto «\(c.sound)»") }
            if !Self.shutterKinds.contains(c.shutter.kind) { out.append("\(who): otturatore sconosciuto «\(c.shutter.kind)»") }
            if FilmTypes.names[c.filmType] == nil { out.append("\(who): tipo di pellicola sconosciuto «\(c.filmType)»") }
            if c.formats.isEmpty { out.append("\(who): nessun formato") }
            for f in c.formats where !formatIDs.contains(f) { out.append("\(who): formato sconosciuto «\(f)»") }
            if c.shutter.fastest <= 0 || c.shutter.fastest > c.shutter.slowest {
                out.append("\(who): tempi dell'otturatore incoerenti (\(c.shutter.fastest)…\(c.shutter.slowest))")
            }
            if c.modes.isEmpty || !Set(c.modes).isSubset(of: ["P", "A", "S", "M"]) || Set(c.modes).count != c.modes.count {
                out.append("\(who): modi \(c.modes)")
            }
            if let fx = c.fixedExposure, fx.aperture <= 0 || fx.shutter <= 0 { out.append("\(who): esposizione fissa senza valori") }
            if !(0...1).contains(c.lightLeak) { out.append("\(who): infiltrazioni di luce fuori scala (\(c.lightLeak))") }
            switch (c.mount, c.lens) {
            case (let m?, nil):
                usedMounts.insert(m)
                if mounts[m] == nil { out.append("\(who): innesto sconosciuto «\(m)»") }
                if lenses(for: c).isEmpty { out.append("\(who): nessuna ottica per l'innesto «\(m)»") }
            case (nil, let l?):
                usedFixed.insert(l)
                if !lensIDs.contains(l) { out.append("\(who): l'ottica fissa «\(l)» non esiste") }
                else if lens(l)?.mount != "fixed" { out.append("\(who): l'ottica fissa «\(l)» ha un innesto") }
            default:
                out.append("\(who): deve avere o un innesto o un'ottica fissa, non entrambi né nessuno")
            }
            if defaultLens(for: c) == nil { out.append("\(who): nessuna ottica montabile") }
            if films(for: c).isEmpty { out.append("\(who): nessuna pellicola caricabile") }
            if Exposure.shutters(for: c).isEmpty { out.append("\(who): nessun tempo sulla ghiera") }
        }
        for (id, film) in Self.preloaded {
            if camera(id) == nil { out.append("usa e getta: la fotocamera «\(id)» non esiste") }
            if Films.get(film) == nil { out.append("usa e getta: la pellicola «\(film)» non esiste") }
            else if let c = camera(id), let f = Films.get(film), !f.types.contains(c.filmType) {
                out.append("usa e getta: «\(film)» non esiste nel formato di «\(id)»")
            }
        }

        // ── Ottiche ──
        for l in lenses {
            let who = "ottica \(l.id)"
            if l.brand.isEmpty || l.name.isEmpty || l.blurb.isEmpty { out.append("\(who): marca, nome o descrizione mancante") }
            if l.mount == "fixed" {
                if !usedFixed.contains(l.id) { out.append("\(who): ottica fissa che nessuna fotocamera monta") }
            } else {
                if mounts[l.mount] == nil { out.append("\(who): innesto sconosciuto «\(l.mount)»") }
                if !usedMounts.contains(l.mount) { out.append("\(who): nessuna fotocamera ha l'innesto «\(l.mount)»") }
            }
            if !(4...1200).contains(l.focal) { out.append("\(who): focale \(l.focal)") }
            if l.maxAperture < 0.7 || l.maxAperture > l.minAperture || l.minAperture > 128 {
                out.append("\(who): diaframmi incoerenti (f/\(l.maxAperture)…f/\(l.minAperture))")
            }
            if !(0...24).contains(l.blades) { out.append("\(who): \(l.blades) lamelle") }
            if !(1840...2030).contains(l.year) { out.append("\(who): anno \(l.year)") }
            if !Self.coatings.contains(l.coating) { out.append("\(who): trattamento sconosciuto «\(l.coating)»") }
            let unit: [(String, Double)] = [("sharpness", l.sharpness), ("softOpen", l.softOpen), ("cornerSoft", l.cornerSoft),
                                            ("ca", l.ca), ("flare", l.flare), ("swirl", l.swirl)]
            for (name, v) in unit where !(0...1).contains(v) { out.append("\(who): \(name) fuori da 0…1 (\(v))") }
            if !(0...5).contains(l.vignette) { out.append("\(who): vignettatura \(l.vignette) stop") }
            if abs(l.distortion) > 0.3 { out.append("\(who): distorsione \(l.distortion)") }
            if !(0.6...1.4).contains(l.contrast) { out.append("\(who): contrasto \(l.contrast)") }
            if abs(l.warmth) > 0.6 { out.append("\(who): dominante \(l.warmth)") }
            if Exposure.apertures(for: l).isEmpty { out.append("\(who): nessun diaframma sulla ghiera") }
            // gli zoom: la corsa va dalla focale corta alla lunga, e allungandosi non diventano più luminosi
            if l.wideEnd != nil { out.append("\(who): in catalogo uno zoom sta sulla focale più corta, senza «wideEnd»") }
            if let long = l.focalLong {
                if long <= l.focal * 1.02 || long > 1200 || long > l.focal * 12 { out.append("\(who): corsa dello zoom \(l.focal)…\(long)") }
                let stops = l.zoomStops
                if stops.count < 2 || stops.first != l.focal || stops.last != long || stops != stops.sorted() || Set(stops).count != stops.count {
                    out.append("\(who): tacche dello zoom \(stops)")
                }
                for f in stops {
                    let at = l.at(focal: f)
                    if at.focal != f || at.maxAperture < l.maxAperture - 0.001 || at.maxAperture > l.minAperture {
                        out.append("\(who): a \(f) mm diventa f/\(at.maxAperture)")
                    }
                }
            } else if l.maxApertureLong != nil || l.distortionLong != nil || l.focalSteps != nil || l.powerZoom != nil {
                out.append("\(who): dati da zoom su un'ottica a focale fissa")
            }
            if let open = l.maxApertureLong, open < l.maxAperture || open > l.minAperture { out.append("\(who): luminosità alla focale lunga f/\(open)") }
            if let d = l.distortionLong, abs(d) > 0.3 { out.append("\(who): distorsione alla focale lunga \(d)") }
            if let steps = l.focalSteps, let long = l.focalLong, steps.count < 2 || steps.min() != l.focal || steps.max() != long {
                out.append("\(who): scatti dello zoom \(steps) fuori dalla corsa")
            }
        }
        for m in mounts.keys where !usedMounts.contains(m) { out.append("innesto «\(m)»: nessuna fotocamera lo usa") }

        // ── Pellicole ──
        let loadable = Set(cameras.map(\.filmType))
        for f in Films.all {
            let who = "pellicola \(f.id)"
            if f.brand.isEmpty || f.name.isEmpty || f.blurb.isEmpty { out.append("\(who): marca, nome o descrizione mancante") }
            if !(1...6400).contains(f.iso) { out.append("\(who): sensibilità \(f.iso)") }
            if f.types.isEmpty { out.append("\(who): nessun formato fisico") }
            for t in f.types where FilmTypes.names[t] == nil { out.append("\(who): formato fisico sconosciuto «\(t)»") }
            if Set(f.types).isDisjoint(with: loadable) { out.append("\(who): nessuna fotocamera la può caricare") }
            let instant = !Set(f.types).isDisjoint(with: Self.selfDeveloping)
            if instant != (f.category == .instant) { out.append("\(who): categoria e formato fisico non vanno d'accordo") }
            if Developers.nativeFamily(of: f) == nil {
                // senza bagno restano solo le istantanee e le pellicole che nessuno sviluppa più
                if !instant && !f.discontinued { out.append("\(who): il trattamento «\(f.process)» non porta a nessun bagno") }
            } else if Developers.standard(for: f) == nil || Developers.options(for: f).isEmpty {
                out.append("\(who): manca il bagno di norma")
            }
            if f.category == .blackWhite && f.look.kind != .bw { out.append("\(who): bianco e nero con resa a colori") }
            let k = f.look
            if !(k.black >= 0 && k.black < k.mid && k.mid < k.white && k.white <= 1) { out.append("\(who): nero, grigio medio e bianco fuori ordine") }
            if !(0.4...3).contains(k.contrast) || k.toe <= 0 || k.shoulder <= 0 { out.append("\(who): curva di stampa fuori scala") }
            if k.latUnder <= 0 || k.latOver <= 0 || !(0...1).contains(k.norm) { out.append("\(who): latitudine fuori scala") }
            if k.grain < 0 || k.grainSize <= 0 || !(0...1).contains(k.grainChroma) || !(0...1).contains(k.acutance) {
                out.append("\(who): grana o nitidezza fuori scala")
            }
            if k.halation < 0 || k.halationRadius <= 0 || !(0...1).contains(k.infrared) { out.append("\(who): alone o infrarosso fuori scala") }
            if let m = k.preMix, m.count != 9 { out.append("\(who): la matrice di ripresa deve avere 9 numeri") }
            if k.expSat < 0 || k.saturation < 0 { out.append("\(who): saturazione negativa") }
        }
        for id in ["portra400"] where Films.get(id) == nil { out.append("pellicole: manca «\(id)», quella con cui parte ogni corredo") }

        // ── Filtri ──
        for f in Filters.all {
            let who = "filtro \(f.id)"
            if f.name.isEmpty || f.blurb.isEmpty { out.append("\(who): nome o descrizione mancante") }
            if !Filters.groups.contains(f.group) { out.append("\(who): gruppo sconosciuto «\(f.group)»") }
            if !(0...12).contains(f.stops) { out.append("\(who): fattore filtro \(f.stops) stop") }
            let channels = [f.rgb.x, f.rgb.y, f.rgb.z] + (f.grad.map { [$0.x, $0.y, $0.z] } ?? [])
            if channels.contains(where: { !(0...1).contains($0) }) { out.append("\(who): trasmissione fuori da 0…1") }
            if ![0, 4, 6, 8].contains(f.star) { out.append("\(who): \(f.star) raggi") }
            for (name, v) in [("mist", f.mist), ("corner", f.corner), ("veil", f.veil), ("polar", f.polar)] where !(0...1).contains(v) {
                out.append("\(who): \(name) fuori da 0…1 (\(v))")
            }
        }
        for g in Filters.groups where !Filters.all.contains(where: { $0.group == g }) { out.append("filtri: il gruppo «\(g)» è vuoto") }

        // ── Bagni ──
        for d in Developers.all {
            let who = "bagno \(d.id)"
            if d.name.isEmpty || d.maker.isEmpty || d.dilution.isEmpty || d.blurb.isEmpty { out.append("\(who): nome, casa, diluizione o descrizione mancante") }
            if !(0.5...120).contains(d.minutes) { out.append("\(who): \(d.minutes) minuti") }
            if !(15...45).contains(d.celsius) { out.append("\(who): \(d.celsius) °C") }
            if !(0.3...3).contains(d.grain) || !(0.3...3).contains(d.grainSize) || !(0.4...2).contains(d.contrast) { out.append("\(who): grana o contrasto fuori scala") }
            if abs(d.speed) > 3 || !(0...1).contains(d.compensating) || !(0...0.5).contains(d.fog) || abs(d.acutance) > 1 {
                out.append("\(who): sensibilità, compensazione, velo o nitidezza fuori scala")
            }
        }
        // i bagni che il codice chiama per nome
        for id in ["d76", "c41", "e6", "ecn2", "rodinal50"] where Developers.get(id) == nil { out.append("bagni: manca «\(id)», che l'app usa di norma") }
        for family in [Developer.Family.bw, .c41, .e6, .ecn2] where !Developers.all.contains(where: { $0.family == family }) {
            out.append("bagni: nessun bagno della famiglia \(family.rawValue)")
        }

        return out
    }
}
