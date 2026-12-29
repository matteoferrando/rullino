#if DEBUG
import ImageIO
import SwiftUI
import UIKit

/// Solo per lo sviluppo. Avviata con RULLINO_SELFTEST=<file>, l'app prova da sola tutto il catalogo
/// (ogni fotocamera con ogni sua ottica, ogni pellicola con i suoi sviluppi, ogni filtro, ogni modo di esposizione)
/// e il giro completo scatto → sviluppo → archivio. Scrive in quel file che cosa non torna e si chiude.
@MainActor
enum Selftest {
    static func run(_ state: AppState) async {
        guard let path = ProcessInfo.processInfo.environment["RULLINO_SELFTEST"] else { return }
        var faults: [String] = []
        var notes: [String] = []
        var checks = 0
        func check(_ ok: Bool, _ what: @autoclosure () -> String) {
            checks += 1
            if !ok {
                let text = what()
                faults.append(text)
                print("✗", text)
            }
        }
        func pause(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }
        /// Luminosità media e scarto di un'immagine, fra 0 e 1: un fotogramma tutto nero o tutto uguale è un guasto.
        func tone(_ image: CGImage?) -> (mean: Double, spread: Double)? {
            guard let image else { return nil }
            let n = 24
            var px = [UInt8](repeating: 0, count: n * n * 4)
            guard let ctx = CGContext(data: &px, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: n, height: n))
            var sum = 0.0, low = 1.0, high = 0.0
            for i in 0..<(n * n) {
                let v = (Double(px[i * 4]) + Double(px[i * 4 + 1]) + Double(px[i * 4 + 2])) / 765
                sum += v; low = min(low, v); high = max(high, v)
            }
            return (sum / Double(n * n), high - low)
        }
        func sane(_ r: ExposureReading) -> Bool {
            r.aperture.isFinite && r.aperture > 0 && r.shutter.isFinite && r.shutter > 0 && r.delta.isFinite
        }
        func finder(_ tag: String) {
            state.debugRenderFinder()
            guard let t = tone(state.debugFinder?.cgImage) else {
                check(false, "\(tag): il mirino non si disegna")
                return
            }
            checks += 1
            if t.spread < 0.04 { notes.append("\(tag): mirino piatto (media \(String(format: "%.2f", t.mean)), errore \(String(format: "%+.1f", state.reading.delta)) stop)") }
        }

        for _ in 0..<60 where state.phone.status != .demo { await pause(0.1) }
        check(state.phone.status == .demo, "la fotocamera di prova non è partita: \(state.phone.status)")
        let cat = state.catalog
        let source = SourceInfo(width: 3, height: 4, tanHalfLong: state.phone.tanHalfLong)

        // 1 · ogni fotocamera, con ogni sua ottica, ogni formato e ogni modo
        print("— fotocamere e ottiche")
        var mounted = Set<String>()
        for cam in cat.cameras {
            let tag = cam.id
            state.select(camera: cam)
            check(state.camera.id == cam.id, "\(tag): non si seleziona")
            let lenses = state.lensOptions
            check(!lenses.isEmpty, "\(tag): nessuna ottica")
            check(lenses.contains(state.lens), "\(tag): l'ottica montata \(state.lens.id) non è fra le sue")
            check(cat.films(for: cam).contains(state.film), "\(tag): la pellicola \(state.film.id) non le va")
            // concetto: ogni pellicola offerta esiste davvero nel formato che la macchina carica
            let offered = cat.films(for: cam)
            check(!offered.isEmpty && offered.allSatisfy { $0.types.contains(cam.filmType) }, "\(tag): offre pellicole che non esistono in \(cam.filmType)")
            check(offered.contains(cat.defaultFilm(for: cam)), "\(tag): la pellicola di partenza non è fra quelle caricabili")
            check(state.roll.frames == cat.frames(for: cam, format: state.format), "\(tag): \(state.roll.frames) pose, attese \(cat.frames(for: cam, format: state.format))")
            if cat.isSealed(cam) {
                check(offered.count == 1 && state.roll.frames == 27, "\(tag): usa e getta con \(offered.count) pellicole e \(state.roll.frames) pose")
            }
            if cam.type == "instant" {
                check(offered.allSatisfy { $0.category == .instant }, "\(tag): istantanea con pellicole da sviluppare")
                check(!cam.manualAdvance, "\(tag): istantanea con la leva di carica")
            } else {
                check(offered.allSatisfy { $0.category != .instant }, "\(tag): pellicole istantanee su una macchina a rullino")
            }
            check(cam.lens != nil || cam.mount != nil, "\(tag): né ottica fissa né innesto")
            check(lenses.allSatisfy { cam.lens == $0.id || $0.mount == cam.mount }, "\(tag): ottiche di un altro innesto")
            check(!cam.formats.isEmpty && cam.formats.contains(state.roll.formatID), "\(tag): formato \(state.roll.formatID) non suo")
            check(state.roll.frames > 0, "\(tag): rullino da \(state.roll.frames) pose")
            check(!state.shutters.isEmpty && state.shutters.contains(state.shutter), "\(tag): tempo \(state.shutter) fuori scala")
            check(state.shutters.allSatisfy { $0.isFinite && $0 > 0 && !Exposure.ring(shutter: $0).isEmpty }, "\(tag): scala dei tempi guasta")
            check(Set(state.shutters).count == state.shutters.count, "\(tag): tempi ripetuti sulla ghiera")
            _ = Skin.of(cam)
            _ = cam.counterStyle; _ = cam.shutterVoice; _ = cam.typeTitle

            for every in [true, false] {
                state.settings.allModes = every
                let modes = state.availableModes
                check(!modes.isEmpty && modes.contains(state.mode), "\(tag): modo \(state.mode.letter) non fra i suoi")
                for m in modes {
                    state.select(mode: m)
                    check(state.mode == m, "\(tag): il modo \(m.letter) non si seleziona")
                    check(!state.label(for: m).isEmpty, "\(tag): modo senza nome")
                    for ev in [-6.0, -1, 4, 9, 12, 16, 21] {
                        for comp in [-2.0, 0, 2] {
                            state.debugSet(sceneEV: ev)
                            state.compensation = comp
                            let r = state.reading
                            check(sane(r), "\(tag) modo \(m.letter) EV \(ev) corr \(comp): lettura \(r)")
                            if m == .program || m == .shutterPriority {
                                check(r.aperture >= state.lens.maxAperture - 0.001 && r.aperture <= state.lens.minAperture + 0.001,
                                      "\(tag) modo \(m.letter) EV \(ev): diaframma \(r.aperture) fuori dall'ottica")
                            }
                        }
                    }
                }
            }
            state.compensation = 0
            state.debugSet(sceneEV: 12)

            for lens in lenses {
                let both = "\(tag) + \(lens.id)"
                state.select(lens: lens)
                mounted.insert(lens.id)
                check(state.lens.id == lens.id, "\(both): non si monta")
                let stops = state.apertures
                check(!stops.isEmpty && stops.contains(state.aperture), "\(both): diaframma \(state.aperture) fuori scala \(stops)")
                check(stops.allSatisfy { $0.isFinite && $0 > 0 && !Exposure.ring(aperture: $0).isEmpty }, "\(both): scala dei diaframmi guasta")
                check(Set(stops).count == stops.count, "\(both): diaframmi ripetuti sulla ghiera")
                check(lens.focal > 0 && lens.maxAperture > 0 && lens.minAperture >= lens.maxAperture, "\(both): dati dell'ottica incoerenti")
                for f in cam.formats {
                    state.select(format: f)
                    check(state.roll.formatID == f && state.roll.frames > 0, "\(both): il formato \(f) non si carica")
                    let a = Double(state.frameAspect)
                    check(a.isFinite && a > 0.2 && a < 5, "\(both) \(f): proporzioni \(a)")
                    let c = RecipeBuilder.crop(focal: lens.focal, format: state.format, portrait: true, source: source).crop
                    check(c.z.isFinite && c.z > 0 && c.w.isFinite && c.w > 0 && c.x.isFinite && c.y.isFinite, "\(both) \(f): ritaglio \(c)")
                    check(state.format.equivFocal(lens.focal).isFinite, "\(both) \(f): focale equivalente")
                }
                finder(both)
            }
            state.select(format: cam.formats.first ?? state.roll.formatID)
        }
        let orphans = cat.lenses.filter { !mounted.contains($0.id) }.map(\.id)
        check(orphans.isEmpty, "ottiche che nessuna fotocamera può montare: \(orphans)")

        // 1b · i file del catalogo: niente refusi, niente voci orfane
        print("— coerenza del catalogo")
        let problems = cat.problems()
        check(problems.isEmpty, "catalogo: " + problems.joined(separator: " · "))

        // 2 · ogni pellicola, con i suoi sviluppi
        print("— pellicole e sviluppi")
        for film in Films.all {
            guard let cam = cat.cameras.first(where: { cat.films(for: $0).contains(film) }) else {
                check(false, "\(film.id): nessuna fotocamera la accetta")
                continue
            }
            state.select(camera: cam)
            state.load(film: film)
            check(state.film.id == film.id && state.roll.exposed == 0, "\(film.id): non si carica su \(cam.id)")
            check(film.iso > 0 && state.roll.ei > 0, "\(film.id): sensibilità \(film.iso)")
            // concetto: ogni pellicola va nei bagni del suo processo, e in nessun altro
            let native = Developers.nativeFamily(of: film)
            let options = Developers.options(for: film)
            check(Developers.standard(for: film)?.family == native, "\(film.id): il bagno di norma non è quello del suo processo (\(film.process))")
            check((native == nil) == options.isEmpty, "\(film.id): processo \(film.process) e \(options.count) bagni possibili")
            check(options.first?.family == native, "\(film.id): il primo bagno proposto non è quello di norma")
            if film.category == .instant || film.process.contains("K") {
                check(native == nil && Developers.minutes(film: film, development: Development()) == nil, "\(film.id): non dovrebbe potersi sviluppare")
            }
            if native == .bw { check(options.allSatisfy { $0.family == .bw }, "\(film.id): bianco e nero in un bagno colore") }
            // un bagno rimasto da un'altra pellicola e non adatto a questa viene ignorato
            for stray in Developers.all where !options.contains(stray) {
                var d = Development()
                d.developerID = stray.id
                check(Developers.resolve(d, film: film)?.id == Developers.standard(for: film)?.id, "\(film.id): accetta il bagno \(stray.id) che non le va")
            }
            for dev in options {
                for n in [-1, 0, 2] {
                    state.updateRoll { $0.development.developerID = dev.id; $0.development.n = n }
                    if let m = Developers.minutes(film: film, development: state.roll.development) {
                        check(m.isFinite && m > 0, "\(film.id) in \(dev.id) N\(n): \(m) minuti")
                    }
                    _ = Developers.timeText(film: film, development: state.roll.development)
                    check(sane(state.reading), "\(film.id) in \(dev.id) N\(n): lettura \(state.reading)")
                }
                _ = Developers.outcome(film: film, developer: dev)
            }
            if let last = options.last {
                state.updateRoll {
                    $0.development.developerID = last.id
                    $0.development.n = 2
                    $0.development.bleachBypass = true
                    $0.expired = 1
                    $0.ei = film.iso * 4
                }
                finder("\(film.id) tirata in \(last.id)")
            }
            state.updateRoll {
                $0.development = Development()
                $0.expired = 0
                $0.ei = film.iso
            }
            finder(film.id)
        }

        // 3 · ogni filtro
        print("— filtri")
        if let fm2 = cat.camera("nikon-fm2") { state.select(camera: fm2) }
        for filter in Filters.all {
            state.clearFilters()
            state.toggle(filter: filter.id)
            check(state.filters.map(\.id) == [filter.id], "\(filter.id): non si monta")
            check(state.filterStops.isFinite && sane(state.reading), "\(filter.id): lettura \(state.reading)")
            finder("filtro \(filter.id)")
        }
        for filter in Filters.all.prefix(5) { state.toggle(filter: filter.id) }
        check(state.filters.count <= 3, "più di tre filtri impilati: \(state.filters.count)")
        state.clearFilters()
        check(state.filters.isEmpty, "i filtri non si tolgono")

        // 4 · una fotografia vera con ogni fotocamera
        print("— uno scatto per fotocamera")
        state.settings.manualWind = true
        func expose(_ tag: String) async -> Shot? {
            let before = state.library.shots.count, exposed = state.roll.exposed
            state.notice = nil
            state.shoot()
            for _ in 0..<300 {
                await pause(0.05)
                if state.developing == 0 { break }
            }
            check(state.developing == 0, "\(tag): lo sviluppo non finisce")
            check(state.notice == nil, "\(tag): avviso «\(state.notice ?? "")»")
            check(state.roll.exposed == exposed + 1, "\(tag): il contapose è a \(state.roll.exposed), non a \(exposed + 1)")
            guard state.library.shots.count == before + 1, let shot = state.library.shots.last else {
                check(false, "\(tag): la fotografia non è in archivio")
                return nil
            }
            let image = state.library.image(shot)
            check(image != nil && shot.width > 0 && shot.height > 0, "\(tag): il file della fotografia non si apre")
            if let cg = image?.cgImage {
                check(cg.width == shot.width && cg.height == shot.height, "\(tag): misure \(cg.width)x\(cg.height), in archivio \(shot.width)x\(shot.height)")
                if let t = tone(cg), t.spread < 0.04 {
                    notes.append("\(tag): fotografia piatta (media \(String(format: "%.2f", t.mean)), errore \(String(format: "%+.1f", shot.delta)) stop)")
                }
            }
            check(state.library.thumbnail(shot) != nil, "\(tag): manca il provino")
            check(shot.frame == exposed + 1 && shot.rollID == state.roll.id, "\(tag): posa \(shot.frame) sul rullino sbagliato")
            return shot
        }
        for cam in cat.cameras {
            state.select(camera: cam)
            if state.roll.isFinished { state.load(film: state.film) }
            // l'esposizione giusta, per quanto la macchina lo permette
            if state.availableModes.contains(.manual) {
                state.select(mode: .manual)
                state.shutter = Exposure.nearest(Exposure.idealShutter(sceneEV: 12, ei: Double(state.roll.ei), aperture: state.aperture,
                                                                    filterStops: 0, compensation: 0), in: state.shutters)
            }
            guard await expose(cam.id) != nil else { continue }
            let wants = cam.manualAdvance && !state.roll.isFinished
            check(state.needsWind == wants, "\(cam.id): dopo lo scatto la carica è \(state.needsWind), attesa \(wants)")
            if state.needsWind {
                let exposed = state.roll.exposed, nudge = state.windNudge
                state.shoot()
                check(state.roll.exposed == exposed && state.windNudge == nudge + 1, "\(cam.id): ha scattato senza caricare")
                state.wind()
                check(!state.needsWind, "\(cam.id): la carica non libera lo scatto")
            }
        }

        // 4b · l'ottica e lo zoom del telefono: stringere il campo con lo zoom vero non deve cambiare l'inquadratura
        print("— ottiche e zoom del telefono")
        /// L'immagine ridotta a pochi pixel: quanto basta per confrontare due inquadrature.
        func small(_ image: CGImage?, _ w: Int = 48, _ h: Int = 72) -> [UInt8]? {
            guard let image else { return nil }
            var px = [UInt8](repeating: 0, count: w * h * 4)
            guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return px
        }
        /// Differenza media fra due immagini ridotte, in livelli su 255.
        func distance(_ a: [UInt8]?, _ b: [UInt8]?) -> Double {
            guard let a, let b, a.count == b.count, !a.isEmpty else { return 255 }
            var sum = 0.0
            for i in 0..<a.count where i % 4 != 3 { sum += abs(Double(a[i]) - Double(b[i])) }
            return sum / Double(a.count * 3 / 4)
        }
        /// La parte dello scatto che finisce nel fotogramma.
        func frame(of e: Exposed) -> CGImage? {
            let o = e.geometry.over
            guard o.count == 4 else { return nil }
            let w = Double(e.image.width), h = Double(e.image.height)
            let cx = Double(o[0]), cy = Double(o[1]), hw = Double(o[2]), hh = Double(o[3])
            let rect = CGRect(x: (cx - hw) * w, y: (cy - hh) * h, width: hw * 2 * w, height: hh * 2 * h)
            return e.image.cropping(to: rect)
        }
        var zoomCases: [(Camera, Lens)] = []
        if let fm2 = cat.camera("nikon-fm2") {
            let all = cat.lenses(for: fm2)
            for focal in [24.0, 28, 35, 50, 85, 105, 135, 200] {
                if let l = all.min(by: { abs($0.focal - focal) < abs($1.focal - focal) }), !zoomCases.contains(where: { $0.1.id == l.id }) { zoomCases.append((fm2, l)) }
            }
        }
        for type in ["mf-slr", "half-frame", "tlr", "large-format", "panoramic", "instant", "compact"] {
            if let cam = cat.cameras.first(where: { $0.type == type }), let l = cat.defaultLens(for: cam) { zoomCases.append((cam, l)) }
        }
        var lastFinder: [UInt8]?
        var zoomed = 0
        for (cam, lens) in zoomCases {
            let tag = "\(cam.id) + \(lens.id)"
            state.select(camera: cam)
            state.select(lens: lens)
            state.phone.debugSimulateZoom(false)
            state.syncPhoneLens()
            check(abs(state.phone.zoom - 1) < 1e-9 && abs(state.phone.tanHalfLong - 17.31 / 26) < 1e-9, "\(tag): senza zoom il campo non è quello pieno")
            state.debugRenderFinder()
            let finderA = small(state.debugFinder?.cgImage)
            let shotA = try? await state.darkroom.expose(try await state.phone.capture(detail: 1), focal: lens.focal, format: state.format)

            state.phone.debugSimulateZoom(true)
            state.syncPhoneLens()
            let z = state.phone.zoom
            let fit = PhoneZoom.fit(focal: lens.focal, format: state.format, moduleTan: 17.31 / 26)
            check(z >= 1 && z <= fit + 0.01, "\(tag): zoom \(z) oltre il pieno riempimento \(fit)")
            if fit > 1.2 { check(z > 1.05, "\(tag): il telefono non stringe (zoom \(z), pieno a \(fit))"); zoomed += 1 }
            check(abs(state.phone.tanHalfLong * z - 17.31 / 26) < 1e-6, "\(tag): campo e zoom non tornano")
            state.debugRenderFinder()
            let finderB = small(state.debugFinder?.cgImage)
            let d = distance(finderA, finderB)
            check(d < 3, "\(tag): con lo zoom \(String(format: "%.2f", z)) il mirino inquadra altro (differenza \(String(format: "%.1f", d)))")
            let shotB = try? await state.darkroom.expose(try await state.phone.capture(detail: 1), focal: lens.focal, format: state.format)
            if let shotA, let shotB {
                let dd = distance(small(frame(of: shotA)), small(frame(of: shotB)))
                check(dd < 3, "\(tag): con lo zoom \(String(format: "%.2f", z)) la fotografia inquadra altro (differenza \(String(format: "%.1f", dd)))")
                check((shotB.geometry.zoom ?? 1) > 1.001 ? abs((shotB.geometry.zoom ?? 1) - z) < 1e-6 : z < 1.002, "\(tag): il negativo non ricorda lo zoom")
                check(abs(shotB.geometry.tanHalfLong * (shotB.geometry.zoom ?? 1) - 17.31 / 26) < 1e-6, "\(tag): il negativo ha perso il campo pieno dell'obiettivo")
                check(shotA.geometry.zoom == nil, "\(tag): zoom segnato su uno scatto che non ne aveva")
            } else {
                check(false, "\(tag): lo scatto di prova non riesce")
            }
            // il confronto deve saper vedere un'inquadratura diversa: due ottiche diverse non si somigliano
            if let lastFinder, let finderA, cam.id == "nikon-fm2" {
                check(distance(lastFinder, finderA) > 6, "\(tag): il confronto non distingue quest'ottica dalla precedente")
            }
            if cam.id == "nikon-fm2" { lastFinder = finderA }
        }
        check(zoomed >= 6, "lo zoom è stato provato solo su \(zoomed) ottiche")
        state.phone.debugSimulateZoom(false)
        state.syncPhoneLens()

        // 4c · gli zoom: ogni tacca della corsa cambia davvero focale, luminosità e inquadratura, e lo scatto se la ricorda
        print("— ottiche zoom")
        let zooms = cat.lenses.filter(\.isZoom)
        check(zooms.count >= 12, "in catalogo ci sono solo \(zooms.count) zoom")
        var zoomShots = 0
        for z in zooms {
            guard let cam = cat.cameras.first(where: { z.mount == "fixed" ? $0.lens == z.id : $0.mount == z.mount }) else {
                check(false, "zoom \(z.id): nessuna fotocamera lo monta")
                continue
            }
            state.select(camera: cam)
            if cam.hasInterchangeableLenses { state.select(lens: z) }
            guard state.lens.id == z.id, state.lens.isZoom else {
                check(false, "zoom \(z.id): sulla \(cam.id) non si monta")
                continue
            }
            let stops = state.lens.zoomStops
            check(stops.count >= 2 && stops.first == z.focal && stops.last == z.focalLong, "zoom \(z.id): tacche \(stops)")
            var lastFactor = 0.0
            var ends: [[UInt8]?] = []
            for f in stops {
                state.zoom(to: f)
                check(state.lens.focal == f, "zoom \(z.id): chiesti \(f) mm, è a \(state.lens.focal)")
                check(state.apertures.first == state.lens.maxAperture && state.apertures.contains(state.aperture),
                      "zoom \(z.id) a \(f) mm: diaframma \(state.aperture) fuori dalla ghiera \(state.apertures)")
                // alla focale più corta, se non si è mai mosso, non c'è nulla da ricordare
                check((state.saved.zoomByLens?[z.id] ?? z.focal) == f, "zoom \(z.id): la focale non resta in memoria")
                let factor = PhoneZoom.factor(focal: f, format: state.format, mainTan: state.phone.mainTan)
                check(factor > lastFactor, "zoom \(z.id) a \(f) mm: sul telefono non stringe (\(factor) dopo \(lastFactor))")
                lastFactor = factor
                if f == stops.first || f == stops.last {
                    state.debugRenderFinder()
                    ends.append(small(state.debugFinder?.cgImage))
                }
            }
            if ends.count == 2 {
                let d = distance(ends[0], ends[1])
                check(d > 3, "zoom \(z.id): ai due estremi il mirino inquadra uguale (differenza \(String(format: "%.1f", d)))")
            }
            check(!state.zoomStep(1), "zoom \(z.id): va oltre la focale più lunga")
            check(state.zoomStep(-1) && state.lens.focal == stops[stops.count - 2], "zoom \(z.id): il passo indietro non torna alla tacca prima")
            // uno scatto a metà corsa: fotografia e negativo ricordano la focale, e la ristampa la ritrova
            if zoomShots < 3 {
                zoomShots += 1
                let middle = stops[stops.count / 2]
                state.zoom(to: middle)
                if state.roll.isFinished { state.load(film: state.film) }
                if state.needsWind { state.wind() }
                if let shot = await expose("zoom \(z.id)") {
                    check(shot.focal == middle, "zoom \(z.id): la fotografia segna \(String(describing: shot.focal)) mm, non \(middle)")
                    if let n = shot.negativeID.flatMap({ id in state.library.negatives.first { $0.id == id } }) {
                        check(n.focal == middle, "zoom \(z.id): il negativo segna \(String(describing: n.focal)) mm")
                    }
                    let lines = PhotoViewer.lines(for: shot, state: state)
                    check(lines.count > 1 && lines[1].contains("\(Exposure.ring(aperture: middle))mm"), "zoom \(z.id): la scheda non dice la focale")
                }
            }
            // posata e ripresa, l'ottica è dove la si era lasciata
            if cam.hasInterchangeableLenses, let other = cat.lenses(for: cam).first(where: { $0.id != z.id }) {
                let left = state.lens.focal
                state.select(lens: other)
                check(state.lens.id == other.id, "zoom \(z.id): non si smonta")
                state.select(lens: z)
                check(state.lens.focal == left, "zoom \(z.id): rimontato è a \(state.lens.focal) mm, non a \(left)")
            }
        }
        // le ottiche a focale fissa non hanno ghiera dello zoom e non segnano focali
        if let fm2 = cat.camera("nikon-fm2"), let fixed = cat.lenses(for: fm2).first(where: { !$0.isZoom }) {
            state.select(camera: fm2)
            state.select(lens: fixed)
            state.zoom(to: 200)
            check(state.lens.focal == fixed.focal && !state.zoomStep(1), "una focale fissa si è messa a zoomare")
        }

        // 5 · un rullino dall'inizio alla fine, poi quello nuovo
        print("— un rullino intero")
        if let cam = cat.cameras.filter({ $0.type == "instant" }).min(by: { Formats.get($0.formats.first ?? "").frames < Formats.get($1.formats.first ?? "").frames }) {
            state.select(camera: cam)
            state.load(film: state.film)
            state.settings.developWhenFinished = true
            check(!state.deferred && !state.hiddenUntilDeveloped, "\(cam.id): un'istantanea si sviluppa in mano, non aspetta la fine del rullino")
            let total = state.roll.frames, old = state.roll.id
            for i in 0..<total {
                _ = await expose("\(cam.id) posa \(i + 1)")
                state.wind()
            }
            check(state.roll.isFinished && state.roll.remaining == 0, "\(cam.id): dopo \(total) pose il rullino non è finito")
            check(!state.hiddenUntilDeveloped, "\(cam.id): a rullino finito le pose restano nascoste")
            check(!state.needsWind, "\(cam.id): chiede di caricare a rullino finito")
            state.rollFinishedPrompt = false
            state.shoot()
            check(state.rollFinishedPrompt && state.roll.exposed == total, "\(cam.id): a rullino finito lo scatto non chiede di cambiarlo")
            state.rollFinishedPrompt = false
            state.load(film: state.film)
            check(state.roll.id != old && state.roll.exposed == 0 && !state.roll.isFinished, "\(cam.id): il rullino nuovo non parte da zero")
            check(state.library.roll(old)?.finishedAt != nil, "\(cam.id): il rullino vecchio non risulta riavvolto")
            check(state.library.shots(in: old).count == total, "\(cam.id): nel rullino vecchio ci sono \(state.library.shots(in: old).count) pose su \(total)")
            state.settings.developWhenFinished = false
            _ = await expose("\(cam.id) rullino nuovo")
        }

        // 5b · pose latenti, sviluppo a rullino finito, ristampa, laboratorio
        print("— sviluppo a rullino finito")
        func settle(_ tag: String) async {
            for _ in 0..<600 {
                await pause(0.05)
                if state.developing == 0 && state.rollProgress.isEmpty { break }
            }
            check(state.developing == 0 && state.rollProgress.isEmpty, "\(tag): la camera oscura non finisce")
            check(state.notice == nil, "\(tag): avviso «\(state.notice ?? "")»")
        }
        if let cam = cat.camera("nikon-fm2"), let film = Films.get("trix400") {
            state.select(camera: cam)
            state.load(film: film)
            state.settings.developWhenFinished = true
            check(state.deferred, "con «sviluppa a rullino finito» un negativo dovrebbe aspettare")
            let id = state.roll.id, before = state.library.shots.count
            for i in 0..<3 {
                state.shoot()
                await settle("posa latente \(i + 1)")
                state.wind()
            }
            check(state.library.shots.count == before, "le pose latenti sono state stampate subito")
            check(state.latentCount == 3 && state.hiddenUntilDeveloped, "pose latenti: \(state.latentCount) su 3")
            check(state.library.latent(in: id).allSatisfy { FileManager.default.fileExists(atPath: state.library.url($0.file).path) },
                  "ci sono negativi senza file")
            // lo sviluppo si decide alla fine: vale quello scelto in quel momento
            state.updateRoll {
                $0.development.n = 1
                $0.development.toning = .selenium
            }
            state.load(film: film)
            await settle("sviluppo del rullino")
            let printed = state.library.shots(in: id)
            check(printed.count == 3 && state.library.latent(in: id).isEmpty, "dopo lo sviluppo: \(printed.count) fotografie, \(state.library.latent(in: id).count) latenti")
            check(printed.allSatisfy { $0.development?.n == 1 && $0.development?.toning == .selenium && $0.negativeID != nil },
                  "le fotografie non portano lo sviluppo scelto alla fine")
            check(Set(printed.map(\.frame)) == [1, 2, 3], "numeri di posa \(printed.map(\.frame))")
            if let first = printed.first {
                let ok = await state.reprint(first, grade: 4, toning: .sepia, printStops: 0.5, border: .white)
                check(ok, "la ristampa non riesce: \(state.notice ?? "")")
                let all = state.library.shots(in: id), again = all.first { $0.frame == first.frame }
                check(all.count == 3, "la ristampa ha lasciato \(all.count) fotografie invece di 3")
                check(again?.development?.toning == .sepia && again?.development?.paperGrade == 4 && again?.printStops == 0.5 && again?.border == .white,
                      "la ristampa non porta le scelte nuove")
                check(again.map { FileManager.default.fileExists(atPath: state.library.url($0.file).path) && state.library.thumbnail($0) != nil } ?? false,
                      "la ristampa non ha il suo file")
                check(again?.negativeID == first.negativeID, "la ristampa ha perso il negativo")
            }

            // il laboratorio: le fotografie ci sono, ma non si guardano prima del ritiro
            state.settings.lab = true
            state.settings.labWait = .minutes
            check(state.settings.developWhenFinished, "il laboratorio senza sviluppo a rullino finito")
            let lab = state.roll.id
            state.shoot()
            await settle("posa per il laboratorio")
            state.wind()
            state.load(film: film)
            await settle("rullino al laboratorio")
            if let r = state.library.roll(lab) {
                check(state.isAtLab(r) && r.labReadyAt != nil, "il rullino non risulta al laboratorio")
                check(state.library.shots(in: lab).count == 1, "al laboratorio il rullino non è stato sviluppato")
                check(!state.visibleShots.contains { $0.rollID == lab }, "le fotografie al laboratorio si vedono già")
                state.settings.lab = false
                check(!state.isAtLab(r) && state.visibleShots.contains { $0.rollID == lab }, "spenta l'attesa, le fotografie restano al laboratorio")
            } else {
                check(false, "il rullino del laboratorio non è in archivio")
            }
            state.settings.developWhenFinished = false
            check(!state.settings.lab, "spento lo sviluppo a rullino finito, il laboratorio resta acceso")

            // senza conservare i negativi resta solo la stampa
            state.settings.keepNegatives = false
            if let s = await expose("senza negativo") { check(s.negativeID == nil && state.library.negatives.allSatisfy { $0.id != s.negativeID }, "il negativo è rimasto in archivio") }
            state.wind()
            state.settings.keepNegatives = true
        }

        // 5c · doppia esposizione, posa B, flash, autoscatto
        print("— accessori")
        if let cam = cat.camera("nikon-fm2") {
            state.select(camera: cam)
            if state.roll.isFinished { state.load(film: state.film) }
            state.select(mode: .manual)
            check(cam.allowsDouble && cam.hasSelfTimer, "la reflex di prova non ha doppia esposizione o autoscatto")
            let exposed = state.roll.exposed, count = state.library.shots.count
            state.doubleExposure = true
            state.shoot()
            await settle("doppia, prima esposizione")
            check(state.doublePending && state.roll.exposed == exposed && state.library.shots.count == count, "la prima esposizione ha già chiuso il fotogramma")
            state.wind()
            state.shoot()
            await settle("doppia, seconda esposizione")
            check(!state.doublePending && !state.doubleExposure && state.roll.exposed == exposed + 1, "la doppia esposizione non chiude il fotogramma")
            check(state.library.shots.count == count + 1 && state.library.shots.last?.double == true, "la doppia esposizione non è in archivio come tale")
            state.wind()

            // posa B: l'otturatore resta aperto finché si tiene premuto
            check(state.shutters.contains { Exposure.isBulb($0) }, "sulla ghiera manca la posa B")
            state.shutter = Exposure.bulb
            state.shutterDown()
            check(state.shutterOpen, "in posa B l'otturatore non resta aperto")
            await pause(0.7)
            state.shutterUp()
            check(!state.shutterOpen, "in posa B l'otturatore non si richiude")
            await settle("posa B")
            if let s = state.library.shots.last {
                check(s.shutter > 0.4 && s.shutter < 3, "posa B: tempo registrato \(s.shutter) s")
            }
            state.wind()
            state.shutter = 1.0 / 125

            // autoscatto: parte, e una seconda pressione lo ferma
            let n = state.roll.exposed
            state.selfTimer = true
            state.shutterDown()
            state.shutterUp()
            check(state.countdown != nil, "l'autoscatto non parte")
            state.shutterDown()
            state.shutterUp()
            check(state.countdown == nil && state.roll.exposed == n, "l'autoscatto non si ferma")
            state.selfTimer = false
        }
        if let cam = cat.cameras.first(where: { $0.flash && $0.type != "instant" && $0.type != "disposable" }) {
            state.select(camera: cam)
            if state.roll.isFinished { state.load(film: state.film) }
            state.flashOn = true
            check(!state.flashReady, "\(cam.id): il flash è pronto senza caricarsi")
            await pause(2.8)
            check(state.flashReady, "\(cam.id): il flash non si carica")
            if let s = await expose("\(cam.id) col flash") { check(s.flash == true, "\(cam.id): la posa col flash non è segnata") }
            check(!state.flashReady, "\(cam.id): dopo il lampo il flash risulta ancora carico")
            state.flashOn = false
            state.wind()
        } else {
            check(false, "nessuna fotocamera col flash")
        }
        // il lampeggiatore sulla slitta: si monta dove c'è un contatto, e la tendina detta il tempo di sincro
        for c in cat.cameras {
            check(!(c.flash && c.takesFlash), "\(c.id): ha il flash incorporato e anche quello montato")
            if c.type == "disposable" { check(!c.takesFlash, "\(c.id): una usa e getta non prende un flash esterno") }
            if let sync = c.flashSync {
                check(c.shutter.kind.hasPrefix("focal"), "\(c.id): tempo di sincro su un otturatore che non è a tendina")
                check(sync >= c.shutter.fastest && sync <= 1.0 / 20, "\(c.id): tempo di sincro fuori scala (1/\(Int((1 / sync).rounded())))")
            }
        }
        if let cam = cat.camera("nikon-fm2") {
            state.select(camera: cam)
            if state.roll.isFinished { state.load(film: state.film) }
            check(cam.takesFlash && cam.flashSync == 1.0 / 250, "nikon-fm2: flash a slitta e sincro a 1/250")
            state.shutter = 1.0 / 1000
            state.flashOn = true
            check(state.notice != nil, "nikon-fm2: montando il lampeggiatore non compare l'avviso del sincro")
            state.notice = nil
            await pause(2.8)
            check(state.flashReady, "nikon-fm2: il lampeggiatore non si carica")
            if let s = await expose("nikon-fm2 col lampeggiatore") {
                check(s.flash == true, "nikon-fm2: la posa col lampeggiatore non è segnata")
                check(abs(s.shutter - 1.0 / 250) < 1e-6, "nikon-fm2: col flash il tempo non scende al sincro (1/\(Int((1 / s.shutter).rounded())))")
            }
            state.wind()
            if let other = cat.camera("pentax-k1000") {
                state.select(camera: other)
                check(!state.flashOn, "cambiando macchina il lampeggiatore resta acceso")
            }
            state.flashOn = false
        }
        if let cam = cat.camera("widelux-f7") { check(!cam.canFlash, "widelux-f7: non ha contatto per il flash") }

        // 5d · i corredi
        print("— corredi")
        for kit in Kits.builtin {
            guard let cam = cat.camera(kit.cameraID), let film = Films.get(kit.filmID) else {
                check(false, "corredo \(kit.id): manca la macchina o la pellicola")
                continue
            }
            check(cat.films(for: cam).contains(film), "corredo \(kit.id): \(film.id) non entra nella \(cam.id)")
            state.take(kit)
            check(state.camera.id == kit.cameraID && state.film.id == kit.filmID, "corredo \(kit.id): in mano c'è \(state.camera.id) con \(state.film.id)")
            if let l = kit.lensID { check(state.lens.id == l, "corredo \(kit.id): ottica \(state.lens.id) invece di \(l)") }
            if let f = kit.formatID { check(state.format.id == f, "corredo \(kit.id): formato \(state.format.id) invece di \(f)") }
            if let e = kit.ei { check(state.roll.ei == e, "corredo \(kit.id): EI \(state.roll.ei) invece di \(e)") }
            check(state.filters.map(\.id) == kit.filterIDs.filter { id in state.filters.contains { $0.id == id } } && state.filters.count == kit.filterIDs.count,
                  "corredo \(kit.id): filtri \(state.filters.map(\.id))")
            check(state.kitInHand?.id == kit.id, "corredo \(kit.id): non risulta in mano")
            check(sane(state.reading), "corredo \(kit.id): lettura \(state.reading)")
        }
        let mine = state.kits.count
        state.saveKit(named: "Prova")
        check(state.kits.count == mine + 1 && state.kits.last?.name == "Prova" && state.kits.last?.builtin == false, "il corredo personale non si salva")
        if let k = state.kits.last {
            state.rename(kit: k.id, to: "Prova due")
            check(state.kits.last?.name == "Prova due", "il corredo personale non cambia nome")
            check(Kits.loadCustom().contains { $0.id == k.id }, "il corredo personale non resta in memoria")
            state.delete(kit: k.id)
            check(state.kits.count == mine, "il corredo personale non si elimina")
        }

        // 5e · i nomi descrittivi: nessuna marca, nessun doppione
        print("— nomi descrittivi")
        let chosen = Names.chosen
        Names.chosen = true
        func clean(_ text: String, _ brand: String, _ tag: String) {
            guard brand.count >= 3 else { return }
            check(!text.localizedCaseInsensitiveContains(brand), "\(tag): «\(text)» porta ancora la marca \(brand)")
        }
        for c in cat.cameras {
            clean(Names.camera(c), c.brand, c.id)
            clean(Names.blurb(c.blurb), c.brand, "\(c.id), descrizione")
            check(!Names.camera(c).trimmingCharacters(in: .whitespaces).isEmpty, "\(c.id): nome descrittivo vuoto")
        }
        for l in cat.lenses {
            clean(Names.lens(l), l.brand, l.id)
            clean(Names.blurb(l.blurb), l.brand, "\(l.id), descrizione")
        }
        for f in Films.all {
            clean(Names.film(f), f.brand, f.id)
            clean(Names.blurb(f.blurb), f.brand, "\(f.id), descrizione")
        }
        for d in Developers.all { clean(Names.developer(d), d.maker, d.id) }
        let silent = cat.cameras.filter { Names.blurb($0.blurb).isEmpty }.count
        print("  descrizioni di fotocamere rimaste senza testo:", silent, "su", cat.cameras.count)
        check(Set(cat.cameras.map { Names.camera($0) }).count == cat.cameras.count, "due fotocamere con lo stesso nome descrittivo")
        check(Set(Films.all.map { Names.film($0) }).count == Films.all.count, "due pellicole con lo stesso nome descrittivo")
        check(Set(Developers.all.map { Names.developer($0) }).count == Developers.all.count, "due bagni con lo stesso nome descrittivo")
        for (mount, list) in Dictionary(grouping: cat.lenses, by: \.mount) {
            check(Set(list.map { Names.lens($0) }).count == list.count, "innesto \(mount): due ottiche con lo stesso nome descrittivo")
        }
        if let c = cat.cameras.first {
            Names.set("La mia", kind: "c", id: c.id)
            check(Names.camera(c) == "La mia", "il nome dato a mano non vale")
            let out = Names.exporting()
            Names.clearCustom()
            check(Names.camera(c) != "La mia", "i nomi dati a mano non si azzerano")
            let read = Names.importing(out)
            check(read == 1 && Names.camera(c) == "La mia" && Names.custom.count == 1, "il file dei nomi non si rilegge: \(read) voci, \(Names.custom.count) nomi")
            Names.clearCustom()
        }
        Names.chosen = false
        if let c = cat.camera("nikon-fm2") { check(Names.camera(c).contains("Nikon"), "coi nomi veri la marca manca") }
        Names.chosen = chosen

        // 5f · lo sfocato dalle distanze misurate
        print("— sfocato dalle distanze")
        do {
            let w = 900, h = 1200
            /// Quanto è «mosso» un riquadro: lo scarto medio fra un punto e quello di fianco. Sfocando, crolla.
            func crisp(_ image: CGImage, _ box: CGRect) -> Double {
                var px = [UInt8](repeating: 0, count: w * h * 4)
                guard image.width == w, image.height == h,
                      let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { return -1 }
                ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
                var sum = 0.0, n = 0.0
                // la prima riga della bitmap è quella in alto
                for y in Int(box.minY)..<Int(box.maxY) {
                    for x in Int(box.minX)..<Int(box.maxX) {
                        sum += abs(Double(px[(y * w + x) * 4]) - Double(px[(y * w + x + 1) * 4]))
                        n += 1
                    }
                }
                return sum / max(n, 1)
            }
            // una scacchiera fitta
            var px = [UInt8](repeating: 255, count: w * h * 4)
            for y in 0..<h {
                for x in 0..<w {
                    let v: UInt8 = ((x / 5) + (y / 5)) % 2 == 0 ? 225 : 30
                    px[(y * w + x) * 4] = v; px[(y * w + x) * 4 + 1] = v; px[(y * w + x) * 4 + 2] = v
                }
            }
            let board = px.withUnsafeMutableBytes { raw -> CGImage? in
                CGContext(data: raw.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage()
            }
            let above = CGRect(x: 200, y: 120, width: 500, height: 300), below = CGRect(x: 200, y: 780, width: 500, height: 300)
            if let board {
                let sharp = crisp(board, above)
                check(sharp > 20, "sfocato: la scacchiera di prova non è nitida (\(sharp))")
                // metà di sopra a due metri, metà di sotto a venti
                let dw = 60, dh = 80
                var values = [Float](repeating: 0.5, count: dw * dh)
                for i in (dh / 2 * dw)..<(dh * dw) { values[i] = 0.05 }
                let film = Formats.get("135")
                func gain(_ n: Double) -> Double { Defocus.circle(focal: 50, aperture: n, format: film) / 2 }
                // a fuoco sopra: sotto si sfoca, sopra no
                let up = DepthMap(width: dw, height: dh, values: values, chosen: CGPoint(x: 0.5, y: 0.25))
                var openBelow = 0.0
                if let out = Defocus.measured(board, depth: up, gain: gain(1.4), frameLong: Double(h), recognise: false) {
                    let a = crisp(out, above), b = crisp(out, below)
                    openBelow = b
                    check(a > sharp * 0.9, "sfocato misurato: il piano a fuoco non resta nitido (\(a) su \(sharp))")
                    check(b < sharp * 0.25, "sfocato misurato: lo sfondo lontano non si sfoca (\(b) su \(sharp))")
                } else {
                    check(false, "sfocato misurato: nessun risultato")
                }
                // a fuoco sotto: il contrario, cioè la mappa non è capovolta e si sfoca anche davanti
                let down = DepthMap(width: dw, height: dh, values: values, chosen: CGPoint(x: 0.5, y: 0.75))
                if let out = Defocus.measured(board, depth: down, gain: gain(1.4), frameLong: Double(h), recognise: false) {
                    check(crisp(out, below) > sharp * 0.9, "sfocato misurato: a fuoco sotto, sotto non è nitido")
                    check(crisp(out, above) < sharp * 0.25, "sfocato misurato: a fuoco sotto, sopra non si sfoca")
                }
                // chiudendo il diaframma si sfoca di meno
                if let out = Defocus.measured(board, depth: up, gain: gain(5.6), frameLong: Double(h), recognise: false) {
                    let b = crisp(out, below)
                    check(b > openBelow * 1.5 && b < sharp * 0.95, "sfocato misurato: f/5,6 non sta fra f/1,4 e il nitido (\(b), \(openBelow), \(sharp))")
                }
                // a f/16 la differenza non si vedrebbe: lo scatto resta com'è
                if let out = Defocus.measured(board, depth: up, gain: gain(16), frameLong: Double(h), recognise: false) {
                    check(crisp(out, below) > sharp * 0.98, "sfocato misurato: a f/16 lo sfondo si sfoca lo stesso")
                }
                // un'ottica che sfoca meno del telefono non aggiunge niente
                check(Defocus.measured(board, depth: up, gain: 0, frameLong: Double(h), recognise: false) === board,
                      "sfocato misurato: con guadagno zero lo scatto cambia")
                // una mappa guasta non deve far danni
                check(Defocus.measured(board, depth: DepthMap(width: 4, height: 4, values: [Float](repeating: 1, count: 16)),
                                       gain: gain(1.4), frameLong: Double(h), recognise: false) == nil,
                      "sfocato misurato: una mappa troppo piccola viene accettata")
                // il ritaglio della mappa segue quello della fotografia, punto di fuoco compreso
                if let cut = up.cropped(to: CGRect(x: 0.25, y: 0, width: 0.5, height: 0.5)) {
                    check(cut.width == 30 && cut.height == 40, "mappa delle distanze: ritaglio \(cut.width)x\(cut.height)")
                    check(cut.values.allSatisfy { $0 == 0.5 }, "mappa delle distanze: il ritaglio prende la metà sbagliata")
                    check(cut.chosen.map { abs($0.x - 0.5) < 0.01 && abs($0.y - 0.5) < 0.01 } == true, "mappa delle distanze: il punto di fuoco non segue il ritaglio")
                } else {
                    check(false, "mappa delle distanze: il ritaglio fallisce")
                }
                check(up.cropped(to: CGRect(x: 0, y: 0.6, width: 1, height: 0.4))?.chosen == nil, "mappa delle distanze: resta un punto di fuoco fuori dal ritaglio")

                // ── il fuoco messo a mano, con le distanze misurate ──
                // tutto a due metri: sulla tacca giusta la fotografia resta com'è, mezza diottria più in là si sfoca
                let flat = DepthMap(width: dw, height: dh, values: [Float](repeating: 0.5, count: dw * dh))
                func missed(_ n: Double, _ shift: Float) -> Double {
                    Defocus.measured(board, depth: flat, gain: gain(n), frameLong: Double(h), recognise: false, shift: shift).map { crisp($0, above) } ?? -1
                }
                let onTarget = missed(1.4, 0), off = missed(1.4, 0.5), offBehind = missed(1.4, -0.4), offClosed = missed(11, 0.5)
                check(onTarget > sharp * 0.98, "fuoco a mano: sulla tacca giusta la fotografia si sfoca (\(onTarget) su \(sharp))")
                check(off >= 0 && off < sharp * 0.4, "fuoco a mano: mezza diottria fuori a f/1,4 e la fotografia resta nitida (\(off) su \(sharp))")
                check(offBehind >= 0 && offBehind < sharp * 0.5, "fuoco a mano: il fuoco caduto dietro non sfoca (\(offBehind) su \(sharp))")
                check(offClosed > off * 1.5, "fuoco a mano: a f/11 lo stesso errore si vede quanto a f/1,4 (\(offClosed), \(off))")
                // fuoco a mano, a fuoco su quello che sta al centro: è lui che resta nitido, e lo sfondo si sfoca
                // (qui i due metri arrivano fino a sotto il centro, così al centro non ci sono dubbi)
                var middle = [Float](repeating: 0.5, count: dw * dh)
                for i in (dh * 3 / 5 * dw)..<(dh * dw) { middle[i] = 0.05 }
                let centred = DepthMap(width: dw, height: dh, values: middle)
                if let out = Defocus.measured(board, depth: centred, gain: gain(1.4), frameLong: Double(h), recognise: false, manual: true) {
                    check(crisp(out, above) > sharp * 0.9 && crisp(out, below) < sharp * 0.4, "fuoco a mano con le distanze: non resta nitido quello che sta al centro")
                } else {
                    check(false, "fuoco a mano con le distanze: nessun risultato")
                }
                // la ghiera più in là di quasi mezza diottria, cioè sullo sfondo: nitido lo sfondo, sfocato il centro
                if let out = Defocus.measured(board, depth: centred, gain: gain(1.4), frameLong: Double(h), recognise: false, shift: -0.45, manual: true) {
                    check(crisp(out, below) > sharp * 0.9 && crisp(out, above) < sharp * 0.4, "fuoco a mano con le distanze: la ghiera sullo sfondo non lo rende nitido")
                } else {
                    check(false, "fuoco a mano con le distanze: nessun risultato con la ghiera sullo sfondo")
                }
                // fuoco fisso sullo sfondo: resta nitido quello che sta là, non quello che sta a due metri
                let both = DepthMap(width: dw, height: dh, values: values)
                if let out = Defocus.measured(board, depth: both, gain: gain(1.4), frameLong: Double(h), recognise: false, plane: 0.05) {
                    check(crisp(out, below) > sharp * 0.9, "fuoco fisso: il piano a fuoco non resta nitido")
                    check(crisp(out, above) < sharp * 0.4, "fuoco fisso: il primo piano non si sfoca")
                } else {
                    check(false, "fuoco fisso: nessun risultato")
                }
                // senza distanze misurate: la scacchiera non ha un soggetto, quindi si sfoca tutta
                if let fast = cat.lenses.first(where: { $0.focal == 50 && $0.maxAperture <= 1.4 }) {
                    let film = Formats.get("135"), whole: [Float] = [0.5, 0.5, 0.5, 0.5]
                    let same = await Defocus.apply(to: board, lens: fast, format: film, aperture: fast.maxAperture, over: whole,
                                                   focus: .init(error: 0), background: false)
                    check(same === board, "fuoco a mano: a fuoco e senza sfocato dell'ottica, lo scatto cambia")
                    let soft = await Defocus.apply(to: board, lens: fast, format: film, aperture: fast.maxAperture, over: whole,
                                                   focus: .init(error: 0.5), background: false)
                    // errori piccoli, per confrontarli: con quelli grandi la scacchiera è già tutta grigia
                    let slight = await Defocus.apply(to: board, lens: fast, format: film, aperture: fast.maxAperture, over: whole,
                                                     focus: .init(error: 0.05), background: false)
                    let more = await Defocus.apply(to: board, lens: fast, format: film, aperture: fast.maxAperture, over: whole,
                                                   focus: .init(error: -0.15), background: false)
                    let closed = await Defocus.apply(to: board, lens: fast, format: film, aperture: 11, over: whole,
                                                     focus: .init(error: 0.5), background: false)
                    let a = crisp(soft, above), c = crisp(closed, above)
                    let small = crisp(slight, above), larger = crisp(more, above)
                    check(a < sharp * 0.5, "fuoco a mano senza distanze: mezza diottria fuori e la fotografia resta nitida (\(a) su \(sharp))")
                    check(small < sharp * 0.98 && larger < small * 0.8, "fuoco a mano senza distanze: più si sbaglia e meno si sfoca (\(larger), \(small), \(sharp))")
                    check(c > a * 1.5, "fuoco a mano senza distanze: a f/11 lo stesso errore pesa quanto a f/1,4 (\(c), \(a))")
                }
            } else {
                check(false, "sfocato: non riesco a preparare la scacchiera di prova")
            }
            // le ottiche lente su formato piccolo non accendono il LiDAR; un 50 luminoso sì
            if let fast = cat.lenses.first(where: { $0.focal == 50 && $0.maxAperture <= 1.4 }) {
                check(Defocus.worthMeasuring(lens: fast, format: Formats.get("135")), "\(fast.id): non varrebbe la pena misurare le distanze")
            }
            if let cam = cat.camera("kodak-funsaver"), let slow = cat.defaultLens(for: cam) {
                check(!Defocus.worthMeasuring(lens: slow, format: Formats.get("135")), "\(slow.id): un'usa e getta accenderebbe il LiDAR")
            }
            // la scena di prova con la sua mappa finta: si guarda a occhio che non ci siano cuciture
            if let demo = ProcessInfo.processInfo.environment["RULLINO_DEMO_IMAGE"],
               let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: demo) as CFURL, nil),
               let cg = CGImageSourceCreateImageAtIndex(src, 0, nil),
               let fast = cat.lenses.first(where: { $0.focal == 50 && $0.maxAperture <= 1.4 }) {
                let out = await Defocus.apply(to: cg, lens: fast, format: Formats.get("135"), aperture: fast.maxAperture,
                                              over: [0.5, 0.5, 0.5, 0.5], depth: DepthMap.demo(), phoneTan: 17.31 / 26)
                check(out !== cg, "sfocato misurato: la scena di prova esce intatta")
                let url = URL(fileURLWithPath: path).deletingLastPathComponent().appendingPathComponent("sfocato-misurato.png")
                if let dest = CGImageDestinationCreateWithURL(url as CFURL, "public.png" as CFString, 1, nil) {
                    CGImageDestinationAddImage(dest, out, nil)
                    CGImageDestinationFinalize(dest)
                }
            }
        }

        // 5f bis · il fuoco a mano: chi ha la ghiera, la tacca giusta, il mirino che lo fa vedere
        print("— fuoco a mano")
        do {
            let before = state.settings.manualFocus
            // spento: nessuna macchina ha la ghiera, e niente cambia
            state.settings.manualFocus = false
            for cam in cat.cameras.prefix(12) {
                state.select(camera: cam)
                check(!state.hasFocusRing && state.focusAid == .none && state.focusError == 0 && state.focusShot == nil,
                      "\(cam.id): fuoco a mano spento, ma la macchina si comporta come se fosse acceso")
            }
            state.settings.manualFocus = true
            var seen = Set<String>()
            for cam in cat.cameras {
                state.select(camera: cam)
                let tag = cam.id
                let stops = state.focusStops
                check(state.hasFocusRing == (cam.focusing == .manual || cam.focusing == .scale), "\(tag): ghiera delle distanze fuori posto")
                check(state.focusByHand == (cam.focusing != .auto), "\(tag): fuoco a mano fuori posto")
                check(stops.contains(state.focusRing), "\(tag): la ghiera sta su una tacca che non c'è (\(state.focusRing))")
                guard cam.focusing != .auto else {
                    check(state.focusShot == nil && state.focusError == 0, "\(tag): autofocus, ma c'è un errore di fuoco")
                    continue
                }
                // il soggetto a un metro e mezzo (o alla distanza minima, se l'ottica non arriva così vicino), poi lontanissimo
                for subject in [max(1.5, stops[0]), 400.0] {
                    state.debugSet(subjectMeters: subject, tolerance: 0.11)
                    if cam.focusing == .fixed {
                        check(state.focusShot?.plane != nil, "\(tag): fuoco fisso senza piano")
                        check(state.focusError.isFinite, "\(tag): fuoco fisso, errore non finito")
                        continue
                    }
                    check(state.focusSubject != nil, "\(tag): nessuna distanza per il soggetto a \(subject) m")
                    // la ghiera portata sul soggetto è a fuoco: nel mirino e sulla fotografia
                    state.focusDistance = subject > 100 ? .infinity : subject
                    check(state.focusError == 0 && state.focusShot?.error == 0,
                          "\(tag): con la ghiera sul soggetto a \(subject) m c'è ancora un errore (\(state.focusError))")
                    check(state.focusDiopters <= ManualFocus.diopters(stops[0]) + 1e-9, "\(tag): la ghiera va oltre la distanza minima")
                    // dall'altra parte della scala l'errore c'è, e ha il segno giusto
                    let far = subject > 100 ? stops[0] : .infinity
                    state.focusDistance = far
                    let e = state.focusError
                    check(e != 0 && e.isFinite && (e > 0) == (subject > 100), "\(tag): errore \(e) con la ghiera su \(far) e il soggetto a \(subject) m")
                }
                // il mirino lo fa vedere: un esempio per tipo di macchina
                let kind = cam.viewfinder + "/" + (cam.focus ?? "")
                if cam.focusing == .manual, seen.insert(kind).inserted {
                    state.debugSet(subjectMeters: 1.5)
                    state.focusDistance = 1.5
                    state.debugRenderFinder()
                    let sharp = state.debugFinder?.pngData()
                    state.focusDistance = .infinity
                    state.debugRenderFinder()
                    let soft = state.debugFinder?.pngData()
                    check(sharp != nil && soft != nil && sharp != soft, "\(tag): fuori fuoco il mirino resta identico")
                    let recipe = RecipeBuilder.build({ var s = state.makeSetup(state.reading); s.focusAid = state.focusAid; s.focusError = state.focusError; return s }(),
                                                     source: source, portrait: true)
                    switch state.focusAid {
                    case .split: check(recipe.aidKind == 1 && recipe.aidOffset != 0 && recipe.viewBlur > 0, "\(tag): stigmometro fermo fuori fuoco")
                    case .patch: check(recipe.aidKind == 2 && recipe.aidOffset != 0 && recipe.viewBlur == 0, "\(tag): telemetro fermo fuori fuoco")
                    case .glass: check(recipe.aidKind == 0 && recipe.viewBlur > 0, "\(tag): vetro smerigliato nitido fuori fuoco")
                    case .none: check(false, "\(tag): macchina a fuoco manuale senza aiuto nel mirino")
                    }
                    // la ricetta dello scatto non porta mai l'aiuto sulla pellicola
                    let print = RecipeBuilder.build(state.makeSetup(state.reading), source: source, portrait: true)
                    check(print.aidKind == 0 && print.aidOffset == 0 && print.viewBlur == 0, "\(tag): l'aiuto di messa a fuoco finirebbe sulla fotografia")
                }
            }
            check(seen.count >= 3, "fuoco a mano: provati solo \(seen.count) tipi di mirino")
            if let reflex = cat.camera("nikon-fm2") {
                state.select(camera: reflex)
                // la ghiera scorre senza scatti: girandola verso il soggetto lo scarto cala piano fino a zero
                state.debugSet(subjectMeters: 2, tolerance: 0.11)
                var last = Double.infinity, steady = true
                for step in 0...20 {
                    state.focusDistance = ManualFocus.meters(1.0 - 0.025 * Double(step))
                    let e = state.focusError
                    if e < -1e-9 || e > last + 1e-9 { steady = false }
                    last = e
                }
                check(steady && abs(last) < 1e-6, "fuoco a mano: girando verso il soggetto lo scarto non cala fino a zero (\(last))")
                // un filo fuori: il mirino lo fa vedere, ma sulla fotografia l'incertezza del telefono va a favore di chi fotografa
                state.focusDistance = ManualFocus.meters(0.58)
                check(state.focusError > 0.05 && state.focusShot?.error == 0, "fuoco a mano: un filo fuori, mirino \(state.focusError), fotografia \(state.focusShot?.error ?? -1)")
                state.focusDistance = ManualFocus.meters(0.8)
                check((state.focusShot?.error ?? 0) > 0.15, "fuoco a mano: fuori di parecchio e la fotografia resta nitida")
                // lontano: quello che il telefono non distingue dall'infinito è a fuoco da lì all'infinito
                state.debugSet(subjectMeters: 14, tolerance: 0.11)
                state.focusDistance = .infinity
                check(state.focusError == 0, "fuoco a mano: un soggetto a 14 m non è a fuoco con la ghiera all'infinito (\(state.focusError))")
                state.focusDistance = 30
                check(state.focusError == 0, "fuoco a mano: un soggetto a 14 m non è a fuoco con la ghiera a 30 m")
                state.focusDistance = 3
                check(state.focusError > 0.2, "fuoco a mano: un soggetto a 14 m risulta a fuoco con la ghiera a 3 m")
                // un tele distingue meglio le distanze: lì quattordici metri non sono l'infinito
                state.debugSet(subjectMeters: 14, tolerance: 0.04)
                state.focusDistance = .infinity
                check(state.focusError < 0, "fuoco a mano: con un obiettivo che distingue le distanze, 14 m valgono l'infinito")
                // mettere a fuoco e ricomporre: il fuoco resta dov'era finché non si tocca la ghiera
                state.debugSet(subjectMeters: 2, tolerance: 0.11)
                state.focusDistance = 2
                check(state.focusShot?.held == true && state.focusShot?.error == 0, "fuoco a mano: a fuoco, ma non se ne prende nota")
                state.debugSet(subjectMeters: 30, tolerance: 0.11)
                check(state.focusShot?.held == true && (state.focusShot?.error ?? 0) > 0, "fuoco a mano: ricomposta l'inquadratura, il fuoco di prima è dimenticato")
                check(!state.focusHeld(now: Date().addingTimeInterval(20)), "fuoco a mano: il fuoco di prima vale ancora dopo venti secondi")
                state.focusDistance = 1.2
                check(state.focusShot?.held == false, "fuoco a mano: girata la ghiera, vale ancora il fuoco di prima")
                // la lettura del telefono trema: finché somiglia a quella di prima si tiene quella
                state.debugSet(subjectMeters: 2, tolerance: 0.11)
                state.subject(at: 0.5 + 0.04, tolerance: 0.11)
                check(state.focusSubject == 0.5, "fuoco a mano: una lettura appena diversa sposta il soggetto (\(state.focusSubject ?? -1))")
                state.subject(at: 0.5 + 0.2, tolerance: 0.11)
                check(state.focusSubject == 0.7, "fuoco a mano: il soggetto si è spostato davvero, ma la distanza resta quella di prima")
                // la scala della profondità di campo: più si chiude, più si allarga
                let wide = ManualFocus.depth(focal: 50, aperture: 2, format: Formats.get("135"))
                let closed = ManualFocus.depth(focal: 50, aperture: 16, format: Formats.get("135"))
                check(wide > 0 && abs(closed / wide - 8) < 0.01, "fuoco a mano: la profondità di campo non segue il diaframma (\(wide), \(closed))")
                state.debugSet(subjectMeters: 1.5, tolerance: 0.11)
            }
            // le distanze incise sulla ghiera che scorre: dalla minima all'infinito, in ordine, con lo spazio per leggerle
            for cam in cat.cameras where ManualFocus.hasRing(cam) {
                let fmt = Formats.get(cam.formats[0])
                for lens in cat.lenses(for: cam) {
                    let near = ManualFocus.closest(lens: lens, camera: cam, format: fmt)
                    let room = Double(FocusDial.room / FocusDial.travel)
                    let marks = ManualFocus.engravings(near: near, estimated: cam.focusing == .scale, room: room)
                    let places = marks.map { 1 - ManualFocus.diopters($0) / ManualFocus.diopters(near) }
                    let apart = zip(places, places.dropFirst()).allSatisfy { $1 - $0 >= room - 1e-9 }
                    check(marks.first == near && marks.last == .infinity && marks.count >= 4 && apart,
                          "\(cam.id) · \(lens.id): distanze incise male sulla ghiera (\(marks.map(ManualFocus.label)))")
                }
            }
            // più vicino della distanza minima non si mette a fuoco, su nessuna tacca
            if let reflex = cat.camera("nikon-fm2") {
                state.select(camera: reflex)
                let stops = state.focusStops
                state.debugSet(subjectMeters: stops[0] * 0.4)
                state.focusDistance = stops[0]
                check(state.focusError < 0, "fuoco a mano: a \(stops[0] * 0.4) m, sotto la distanza minima, risulta a fuoco")
                state.debugSet(subjectMeters: 1.5)
            }
            state.settings.manualFocus = before
            state.focusDistance = .infinity
        }

        // 5g · la macchina sulla schermata di blocco, e il ritiro delle sue pose
        print("— schermata di blocco")
        do {
            let base = URL(fileURLWithPath: path).deletingLastPathComponent()
            func session(_ name: String) -> URL {
                let u = base.appendingPathComponent(name, isDirectory: true)
                try? FileManager.default.removeItem(at: u)
                return u
            }
            func ready(_ s: AppState) async {
                s.phone.start()
                for _ in 0..<60 where s.phone.status != .demo { await pause(0.1) }
            }
            func click(_ s: AppState) async {
                s.shoot()
                for _ in 0..<300 {
                    await pause(0.05)
                    if s.developing == 0 { break }
                }
                s.wind()
            }
            if let cam = cat.camera("nikon-fm2") { state.select(camera: cam) }
            if state.roll.remaining < 6 { state.load(film: state.film) }
            state.wind()
            state.flashOn = false
            let rollID = state.roll.id, before = state.roll.exposed
            let shotsBefore = state.library.shots(in: rollID).count, latentBefore = state.library.latent(in: rollID).count
            let kit = state.kitForLockScreen()
            check(kit != nil, "blocco: il corredo non si lascia impacchettare")

            // la macchina bloccata parte dal corredo dell'app
            var left: Data?
            var opened = 0
            let first = session("blocco-1")
            let locked = AppState(locked: .init(folder: first, kit: kit, openApp: { opened += 1 }, leave: { left = $0 }))
            await ready(locked)
            check(locked.isLocked && locked.phone.status == .demo, "blocco: la macchina non parte")
            check(locked.camera.id == state.camera.id && locked.lens.id == state.lens.id && locked.film.id == state.film.id,
                  "blocco: corredo diverso da quello dell'app (\(locked.camera.id), \(locked.lens.id), \(locked.film.id))")
            check(locked.roll.id == rollID && locked.roll.exposed == before, "blocco: rullino o contapose diversi (\(locked.roll.exposed) invece di \(before))")
            check(locked.aperture == state.aperture && locked.shutter == state.shutter, "blocco: ghiere diverse da quelle dell'app")
            check(!locked.showGuide && !locked.showKits, "blocco: compaiono il libretto o i corredi")
            // corredo, provini e cambio rullino non si aprono: compare il cartellino
            locked.openBag = .film
            check(locked.openBag == nil && locked.lockedPrompt != nil, "blocco: il corredo si apre")
            locked.lockedPrompt = nil
            locked.showProvini = true
            check(!locked.showProvini && locked.lockedPrompt != nil, "blocco: i provini si aprono")
            locked.lockedPrompt = nil
            locked.rollFinishedPrompt = true
            check(!locked.rollFinishedPrompt && locked.lockedPrompt != nil, "blocco: si propone di cambiare rullino")
            locked.openInApp()
            await pause(0.3)
            check(opened == 1 && locked.lockedPrompt == nil, "blocco: il passaggio all'app non parte")
            // due scatti: restano latenti nella cartella della sessione, e il contapose va avanti
            await click(locked)
            await click(locked)
            check(locked.notice == nil, "blocco: avviso «\(locked.notice ?? "")»")
            check(locked.roll.exposed == before + 2, "blocco: contapose a \(locked.roll.exposed), non a \(before + 2)")
            check(locked.library.shots.isEmpty, "blocco: le pose vengono sviluppate sulla schermata di blocco")
            check(locked.library.negatives.count == 2, "blocco: \(locked.library.negatives.count) negativi invece di 2")
            check(locked.library.negatives.allSatisfy { FileManager.default.fileExists(atPath: first.appendingPathComponent($0.file).path) },
                  "blocco: un negativo non è nella cartella della sessione")
            check(FileManager.default.fileExists(atPath: first.appendingPathComponent("archivio.json").path), "blocco: manca l'elenco delle pose")
            await pause(0.3)
            check(left != nil, "blocco: il contapose non viene lasciato all'app")
            // una seconda uscita, senza passare dall'app, riparte da dove era arrivata la prima
            if let left {
                let again = AppState(locked: .init(folder: session("blocco-2"), kit: left))
                check(again.roll.id == rollID && again.roll.exposed == before + 2, "blocco: la seconda uscita riparte da \(again.roll.exposed)")
            }

            // l'app ritira le pose
            let taken = state.absorb(sessionAt: first)
            check(taken == 2, "ritiro: entrate \(taken.map { "\($0)" } ?? "nessuna") pose invece di 2")
            check(state.roll.id == rollID && state.roll.exposed == before + 2, "ritiro: contapose a \(state.roll.exposed), non a \(before + 2)")
            check(state.notice != nil, "ritiro: nessun avviso")
            state.notice = nil
            for _ in 0..<400 {
                await pause(0.05)
                if state.rollProgress[rollID] == nil, state.developing == 0 { break }
            }
            if state.settings.developWhenFinished {
                check(state.library.latent(in: rollID).count == latentBefore + 2, "ritiro: le pose non restano latenti come vuole l'impostazione")
            } else {
                check(state.library.shots(in: rollID).count == shotsBefore + 2,
                      "ritiro: \(state.library.shots(in: rollID).count - shotsBefore) fotografie sviluppate invece di 2")
                check(state.library.latent(in: rollID).isEmpty, "ritiro: restano pose latenti")
            }
            // ritirare due volte la stessa cartella non raddoppia niente
            check(state.absorb(sessionAt: first) == 0, "ritiro: la stessa cartella entra due volte")
            check(state.roll.exposed == before + 2, "ritiro: il secondo ritiro sposta il contapose")

            // un corredo vecchio (l'app è andata avanti per conto suo): le pose si accodano, senza numeri doppi
            let stale = session("blocco-3")
            let late = AppState(locked: .init(folder: stale, kit: kit))
            await ready(late)
            check(late.roll.exposed == before, "blocco: il corredo vecchio non parte dal contapose vecchio")
            await click(late)
            check(state.absorb(sessionAt: stale) == 1, "ritiro: la posa col numero doppio non entra")
            check(state.roll.exposed == before + 3, "ritiro: dopo l'accodamento il contapose è a \(state.roll.exposed), non a \(before + 3)")
            for _ in 0..<400 {
                await pause(0.05)
                if state.rollProgress[rollID] == nil, state.developing == 0 { break }
            }
            let frames = (state.library.shots(in: rollID).map(\.frame) + state.library.latent(in: rollID).map(\.frame)).filter { $0 > before }
            check(Set(frames).count == frames.count && frames.count == 3, "ritiro: numeri di posa doppi o mancanti \(frames.sorted())")
            state.notice = nil

            // una cartella senza elenco è vuota; una con l'elenco rovinato non si tocca
            let empty = session("blocco-4")
            try? FileManager.default.createDirectory(at: empty, withIntermediateDirectories: true)
            check(state.absorb(sessionAt: empty) == 0, "ritiro: una cartella vuota dà un risultato strano")
            try? Data("non è un elenco".utf8).write(to: empty.appendingPathComponent("archivio.json"))
            check(state.absorb(sessionAt: empty) == nil, "ritiro: un elenco rovinato viene dato per letto")
            // senza corredo la macchina bloccata non deve comunque cadere
            let bare = AppState(locked: .init(folder: session("blocco-5"), kit: nil))
            check(bare.isLocked && bare.roll.exposed == 0, "blocco: senza corredo la macchina non si prepara")
            state.wind()
        }

        // 5h · la latitudine di posa: la luce oltre il bianco arriva alla pellicola, al negativo e alla ristampa
        print("— latitudine di posa")
        if let wide = Latitude.ramp(width: 600, height: 800, peak: 6), let plain = Latitude.plain(wide) {
            /// Una fascia verticale della parte alta (la rampa), e la banda di grigio medio in basso.
            func strip(_ x: Double) -> CGRect { CGRect(x: x - 0.04, y: 0.1, width: 0.08, height: 0.5) }
            let band = CGRect(x: 0.3, y: 0.82, width: 0.4, height: 0.12)
            func light(_ image: CGImage?, _ zone: CGRect) -> Double { image.flatMap { Latitude.light($0, zone) } ?? -1 }
            func near(_ a: Double, _ b: Double, _ tolerance: Double) -> Bool { abs(a - b) <= tolerance * max(abs(b), 0.02) }

            // la scena di prova è quella che ci si aspetta
            check(Latitude.isWide(wide) && !Latitude.isWide(plain), "latitudine: la scena di prova non è in virgola mobile")
            check(near(light(wide, strip(0.5)), 3, 0.05) && near(light(wide, strip(0.9)), 5.4, 0.05) && near(light(wide, band), 0.18, 0.05),
                  "latitudine: la scena di prova ha \(light(wide, strip(0.5))), \(light(wide, strip(0.9))), \(light(wide, band))")
            check(light(plain, strip(0.5)) < 1.02 && light(plain, strip(0.9)) < 1.02 && near(light(plain, band), 0.18, 0.06),
                  "latitudine: la copia normale tiene luce oltre il bianco (\(light(plain, strip(0.9))))")

            // il controllo dei mezzi toni: passa quando le due letture raccontano la stessa fotografia, e solo allora
            let ciWide = CIImage(cgImage: wide), ciPlain = CIImage(cgImage: plain)
            if case .success(let stops) = Latitude.agree(ciWide, ciPlain) {
                check(stops > 2.2 && stops < 2.7, "latitudine: \(stops) stop oltre il bianco, invece di circa 2,5")
            } else {
                check(false, "latitudine: due letture che combaciano vengono rifiutate")
            }
            let brighter = ciWide.applyingFilter("CIColorMatrix", parameters: [
                "inputRVector": CIVector(x: 1.5, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 1.5, z: 0, w: 0),
                "inputBVector": CIVector(x: 0, y: 0, z: 1.5, w: 0)])
            if case .success = Latitude.agree(brighter, ciPlain) { check(false, "latitudine: mezzi toni più chiari del 50% e nessuno se ne accorge") }
            if case .success = Latitude.agree(ciPlain, ciPlain) { check(false, "latitudine: senza luce oltre il bianco si passa lo stesso alla virgola mobile") }
            if case .wide(let small, _) = Latitude.decode(wide: ciWide, plain: ciPlain, maxPixel: 400) {
                check(Latitude.isWide(small) && max(small.width, small.height) == 400 && near(light(small, strip(0.9)), 5.4, 0.06),
                      "latitudine: la lettura ridotta è \(small.width)x\(small.height) con \(light(small, strip(0.9)))")
            } else {
                check(false, "latitudine: la lettura con la luce vera non riesce")
            }
            if let ordinary = Darkroom.negativeData(plain) {
                check(!ordinary.wide, "latitudine: un negativo normale risulta a dieci bit")
                if case .wide = Latitude.decode(ordinary.data, maxPixel: 400) { check(false, "latitudine: un file senza mappa delle alte luci viene letto come se l'avesse") }
            }

            // il negativo a dieci bit: andata e ritorno
            let temp = FileManager.default.temporaryDirectory.appendingPathComponent("latitudine-\(UUID().uuidString).heic")
            if let saved = Darkroom.negativeData(wide), saved.wide, (try? saved.data.write(to: temp)) != nil {
                let back = Darkroom.loadNegative(temp, wide: true)
                check(back.map(Latitude.isWide) == true && back?.width == wide.width && back?.height == wide.height, "latitudine: il negativo riletto non è in virgola mobile")
                for (x, v) in [(0.1, 0.6), (0.5, 3.0), (0.9, 5.4)] {
                    check(near(light(back, strip(x)), v, 0.06), "latitudine: nel negativo riletto \(light(back, strip(x))) invece di \(v)")
                }
                check(near(light(back, band), 0.18, 0.06), "latitudine: nel negativo riletto il grigio medio è \(light(back, band))")
                try? FileManager.default.removeItem(at: temp)
            } else {
                check(false, "latitudine: il negativo a dieci bit non si salva")
            }

            // la pellicola: sottoesposta di due stop, con la luce vera le alte luci hanno ancora un disegno
            if let cam = cat.camera("nikon-fm2"), let film = Films.get("portra400"), let lens = cat.defaultLens(for: cam), let engine = try? FilmEngine() {
                var setup = ShotSetup(camera: cam, lens: lens, film: film, format: Formats.get("135"), aperture: 8)
                func printed(_ image: CGImage, _ delta: Double) -> CGImage? {
                    setup.exposureDelta = delta
                    let recipe = RecipeBuilder.build(setup, source: SourceInfo(width: 600, height: 800, tanHalfLong: 0.6), portrait: true,
                                                     cropOverride: SIMD4<Float>(0.5, 0.5, 0.5, 0.5))
                    return try? engine.develop(image, recipe: recipe, width: 450, height: 600)
                }
                let underWide = printed(wide, -3), underPlain = printed(plain, -3)
                let a = light(underWide, strip(0.3)), b = light(underWide, strip(0.88)), c = light(underPlain, strip(0.3)), d = light(underPlain, strip(0.88))
                // sulla stampa la spalla della carta schiaccia: basta che il disegno ci sia, dove senza la luce vera è piatto
                check(a > 0 && b > a * 1.08, "latitudine: sottoesposta, con la luce vera le alte luci restano piatte (\(a), \(b))")
                check(c > 0 && abs(d - c) < c * 0.06, "latitudine: senza la luce vera le alte luci dovrebbero essere piatte (\(c), \(d))")
                check(b > d * 1.08, "latitudine: sottoesposta, la luce vera non dà più luce alla stampa (\(b) contro \(d))")
                // i mezzi toni restano quelli: a esposizione giusta la banda di grigio viene uguale, o quasi (la luce in più vela un poco)
                let greyWide = light(printed(wide, 0), band), greyPlain = light(printed(plain, 0), band)
                check(greyPlain > 0 && abs(greyWide - greyPlain) < greyPlain * 0.2, "latitudine: il grigio medio cambia (\(greyWide) contro \(greyPlain))")
                // tempi veri: quello che manca allo scatto si recupera prima della pellicola, e la stampa torna uguale
                let dim = CIImage(cgImage: plain).applyingFilter("CIColorMatrix", parameters: [
                    "inputRVector": CIVector(x: 0.5, y: 0, z: 0, w: 0), "inputGVector": CIVector(x: 0, y: 0.5, z: 0, w: 0),
                    "inputBVector": CIVector(x: 0, y: 0, z: 0.5, w: 0)])
                if let half = CIContext().createCGImage(dim, from: dim.extent, format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB)) {
                    setup.sourceLift = 1
                    let lifted = light(printed(half, 0), band)
                    setup.sourceLift = 0
                    let dark = light(printed(half, 0), band)
                    check(abs(lifted - greyPlain) < greyPlain * 0.08, "tempi veri: lo stop recuperato non riporta il grigio dov'era (\(lifted) contro \(greyPlain))")
                    check(dark < greyPlain * 0.8, "tempi veri: senza recupero lo scatto scuro dovrebbe restare scuro (\(dark) contro \(greyPlain))")
                }
            } else {
                check(false, "latitudine: il motore non parte")
            }

            // sfocato e doppia esposizione non tagliano la luce
            if let fast = cat.lenses.first(where: { $0.focal == 50 && $0.maxAperture <= 1.4 }) {
                let soft = await Defocus.apply(to: wide, lens: fast, format: Formats.get("135"), aperture: fast.maxAperture, over: [0.5, 0.5, 0.5, 0.5],
                                               focus: .init(error: 0.5), background: false)
                check(soft !== wide && Latitude.isWide(soft) && light(soft, strip(0.85)) > 4, "latitudine: lo sfocato taglia la luce oltre il bianco (\(light(soft, strip(0.85))))")
            }
            let twice = Darkroom.blend(wide, wide, weight: 0.5), mixed = Darkroom.blend(wide, plain, weight: 0.5)
            check(twice.map(Latitude.isWide) == true && near(light(twice, strip(0.5)), 3, 0.05), "latitudine: la doppia esposizione taglia la luce (\(light(twice, strip(0.5))))")
            check(near(light(mixed, strip(0.5)), 2, 0.06), "latitudine: una posa con la luce vera e una senza danno \(light(mixed, strip(0.5))) invece di 2")

            // il giro intero: scatto, negativo in archivio, ristampa dal file
            if let cam = cat.camera("nikon-fm2") {
                state.select(camera: cam)
                let wait = state.settings.developWhenFinished, keeps = state.settings.keepNegatives
                state.settings.developWhenFinished = false
                state.settings.keepNegatives = true
                if state.roll.isFinished, let film = Films.get("portra400") { state.load(film: film) }
                if state.needsWind { state.wind() }
                state.phone.debugScene = wide
                let shot = await expose("latitudine")
                state.phone.debugScene = nil
                if let shot, let negative = state.library.negatives.first(where: { $0.id == shot.negativeID }) {
                    check(negative.wide == true, "latitudine: il negativo in archivio non conserva la luce oltre il bianco")
                    let stored = Darkroom.loadNegative(state.library.url(negative.file), wide: true)
                    check(stored.map(Latitude.isWide) == true, "latitudine: il negativo in archivio non si rilegge in virgola mobile")
                    let ok = await state.reprint(shot, grade: 2, toning: .none, printStops: -1, border: .none)
                    check(ok, "latitudine: la ristampa dal negativo a dieci bit non riesce: \(state.notice ?? "")")
                } else {
                    check(false, "latitudine: lo scatto di prova non ha lasciato il negativo")
                }
                if state.needsWind { state.wind() }
                state.settings.developWhenFinished = wait
                state.settings.keepNegatives = keeps
            }
        } else {
            check(false, "latitudine: la scena di prova non si costruisce")
        }

        // 5i · la macchina coricata: comandi, mirino e stampa girano dalla stessa parte
        print("— macchina coricata")
        do {
            // il tocco sul mirino largo torna al punto giusto del mirino in piedi
            let finder = CGSize(width: 300, height: 200), stood = CGSize(width: 200, height: 300)
            let corner = Quarter.upright(.zero, in: finder, quarter: 1), other = Quarter.upright(.zero, in: finder, quarter: -1)
            check(corner.point == CGPoint(x: 200, y: 0) && corner.size == stood, "coricata: l'angolo in alto a sinistra finisce in \(corner.point)")
            check(other.point == CGPoint(x: 0, y: 300) && other.size == stood, "coricata dall'altra parte: l'angolo in alto a sinistra finisce in \(other.point)")
            check(Quarter.upright(CGPoint(x: 150, y: 100), in: finder, quarter: 1).point == CGPoint(x: 100, y: 150), "coricata: il centro non resta al centro")
            check(Quarter.upright(CGPoint(x: 40, y: 30), in: finder, quarter: 0).point == CGPoint(x: 40, y: 30), "in piedi: il tocco viene spostato")
        }
        if let cam = cat.camera("nikon-fm2"), let film = Films.get("portra400") {
            state.select(camera: cam)
            let wait = state.settings.developWhenFinished, border = state.settings.border
            state.settings.developWhenFinished = false
            state.settings.border = .none
            func ready() {
                if state.roll.isFinished { state.load(film: film) }
                if state.needsWind { state.wind() }
            }
            /// La luce delle sedici caselle del quadrato centrale della stampa.
            func squares(_ image: CGImage) -> [Double] {
                let w = Double(image.width), h = Double(image.height), side = min(w, h)
                let x0 = (w - side) / 2 / w, y0 = (h - side) / 2 / h, sx = side / w / 4, sy = side / h / 4
                return (0..<16).map { i in
                    Latitude.light(image, CGRect(x: x0 + Double(i % 4) * sx, y: y0 + Double(i / 4) * sy, width: sx, height: sy)) ?? -1
                }
            }
            func apart(_ a: [Double], _ b: [Double]) -> Double { zip(a, b).map { abs($0 - $1) }.reduce(0, +) / Double(max(a.count, 1)) }
            state.debugTurn(0)
            check(state.quarter == 0, "in piedi la macchina risulta coricata")
            ready()
            let tall = await expose("in piedi").flatMap { state.library.image($0)?.cgImage }
            check(tall.map { $0.height > $0.width } == true, "in piedi la stampa non è per l'alto")
            for side in [1, -1] {
                let name = side > 0 ? "coricata" : "coricata dall'altra parte"
                state.debugTurn(side)
                check(state.quarter == side, "\(name): la macchina non si corica (\(state.quarter))")
                ready()
                let wide = await expose(name).flatMap { state.library.image($0)?.cgImage }
                check(wide.map { $0.width > $0.height } == true, "\(name): la stampa non è per il lungo")
                if let tall, let wide, wide.width > wide.height {
                    // il quadrato al centro è lo stesso pezzo di mondo: deve combaciare dritto, non capovolto
                    let a = squares(tall), b = squares(wide)
                    let straight = apart(a, b), upsideDown = apart(a, b.reversed())
                    check(straight < 0.05 && straight < upsideDown * 0.5,
                          "\(name): la stampa non è dritta (scarto \(straight) dritta, \(upsideDown) capovolta)")
                }
                // spento nelle Note, i comandi restano in piedi; a libretto aperto anche
                state.settings.wideBody = false
                check(state.quarter == 0, "\(name): con l'interruttore spento la macchina si corica lo stesso")
                state.settings.wideBody = true
            }
            // lo stigmometro e il pozzetto seguono la macchina
            var setup = ShotSetup(camera: cam, lens: state.lens, film: film, format: Formats.get("135"), aperture: 8)
            setup.focusAid = .split
            setup.focusError = 0.4
            let source = SourceInfo(width: 600, height: 800, tanHalfLong: 0.6)
            check(RecipeBuilder.build(setup, source: source, portrait: true).aidTurn == SIMD2<Float>(1, 0), "in piedi lo stigmometro è girato")
            setup.finderQuarter = 1
            check(RecipeBuilder.build(setup, source: source, portrait: true).aidTurn == SIMD2<Float>(0, 1), "coricata: lo stigmometro non gira con la macchina")
            if let tlr = cat.cameras.first(where: { $0.viewfinder == "waist" }) {
                var mirrored = ShotSetup(camera: tlr, lens: state.lens, film: film, format: Formats.get("66"), aperture: 8)
                mirrored.mirrorFinder = true
                check(RecipeBuilder.build(mirrored, source: source, portrait: true).flip == SIMD2<Float>(-1, 1), "pozzetto in piedi: non scambia destra e sinistra")
                mirrored.finderQuarter = -1
                check(RecipeBuilder.build(mirrored, source: source, portrait: true).flip == SIMD2<Float>(1, -1), "pozzetto coricato: lo scambio non segue chi guarda")
            }
            state.debugTurn(0)
            ready()
            state.settings.developWhenFinished = wait
            state.settings.border = border
        } else {
            check(false, "coricata: manca la macchina di prova")
        }

        // 5j · le ghiere sul Controllo fotocamera: sono quelle della macchina, e girano nei due sensi
        print("— controllo fotocamera")
        if let cam = cat.camera("nikon-fm2") {
            let old = state.settings
            state.settings.manualFocus = false
            state.settings.allModes = true
            state.settings.controlRings = true
            state.select(camera: cam)
            if let fixed = cat.lenses(for: cam).first(where: { !$0.isZoom }) { state.select(lens: fixed) }
            func kinds() -> [ControlRing.Kind] { state.controlRings.map(\.kind) }
            func ring(_ kind: ControlRing.Kind) -> ControlRing? { state.controlRings.first { $0.kind == kind } }
            func onButton(_ kind: ControlRing.Kind) -> ControlRing? { state.phone.debugControls.first { $0.kind == kind } }

            state.select(mode: .manual)
            check(kinds() == [.aperture, .shutter], "controllo fotocamera: in manuale le ghiere sono \(kinds())")
            if let a = ring(.aperture), let s = ring(.shutter) {
                check(a.values == state.apertures && a.labels == state.apertures.map { Exposure.label(aperture: $0) } && a.values[a.selected] == state.aperture,
                      "controllo fotocamera: la ghiera dei diaframmi non è quella dell'ottica")
                check(s.values == state.shutters && s.values[s.selected] == state.shutter, "controllo fotocamera: la ghiera dei tempi non è quella della macchina")
                check(!a.title.isEmpty && !a.symbol.isEmpty && a.labels.allSatisfy { !$0.isEmpty }, "controllo fotocamera: ghiera senza nome")
            }
            // il dito gira dal tasto: la macchina segue, e al tasto torna la tacca giusta
            state.syncControls()
            let last = state.apertures.count - 1
            state.phone.debugTurnControl(.aperture, index: last)
            check(state.aperture == state.apertures[last], "controllo fotocamera: girato il diaframma dal tasto, la macchina resta a f/\(state.aperture)")
            check(onButton(.aperture)?.selected == last, "controllo fotocamera: al tasto non torna la tacca del diaframma")
            state.phone.debugTurnControl(.shutter, index: 0)
            check(state.shutter == state.shutters[0], "controllo fotocamera: girati i tempi dal tasto, la macchina resta a \(state.shutter)")
            // …e girando sullo schermo, il tasto segue
            state.aperture = state.apertures[0]
            state.syncControls()
            check(onButton(.aperture)?.selected == 0, "controllo fotocamera: girato il diaframma a schermo, il tasto non segue")
            // una tacca che non c'è non fa niente
            state.phone.debugTurnControl(.aperture, index: 99)
            check(state.aperture == state.apertures[0], "controllo fotocamera: una tacca inesistente sposta il diaframma")

            state.select(mode: .aperturePriority)
            check(kinds() == [.aperture, .compensation], "controllo fotocamera: a priorità di diaframma le ghiere sono \(kinds())")
            state.syncControls()
            state.phone.debugTurnControl(.compensation, index: 0)
            check(state.compensation == -2, "controllo fotocamera: la correzione dal tasto dà \(state.compensation)")
            // i tempi non sono più in mano al fotografo: una mossa arrivata in ritardo non li tocca
            let kept = state.shutter
            state.turned(.shutter, index: 0, value: state.shutters.last ?? kept)
            check(state.shutter == kept, "controllo fotocamera: a priorità di diaframma il tasto cambia i tempi")
            state.compensation = 0
            state.select(mode: .shutterPriority)
            check(kinds() == [.shutter, .compensation], "controllo fotocamera: a priorità di tempi le ghiere sono \(kinds())")
            state.select(mode: .program)
            check(kinds() == [.compensation], "controllo fotocamera: in programma le ghiere sono \(kinds())")
            state.select(mode: .manual)

            // il fuoco a mano porta la ghiera delle distanze
            state.settings.manualFocus = true
            check(kinds() == [.aperture, .shutter, .focus], "controllo fotocamera: col fuoco a mano le ghiere sono \(kinds())")
            if let f = ring(.focus) {
                check(f.values == state.focusStops && f.labels.last == "∞", "controllo fotocamera: la ghiera delle distanze non è quella dell'ottica")
                state.syncControls()
                state.phone.debugTurnControl(.focus, index: 0)
                check(state.focusRing == state.focusStops[0], "controllo fotocamera: la distanza dal tasto dà \(state.focusRing)")
                state.phone.debugTurnControl(.focus, index: f.values.count - 1)
                check(!state.focusRing.isFinite, "controllo fotocamera: dal tasto non si arriva all'infinito")
            }
            state.settings.manualFocus = false

            // uno zoom porta la ghiera delle focali; se si chiude mentre si allunga, il diaframma lo segue
            if let zoom = cat.lenses(for: cam).first(where: { $0.isZoom }) {
                state.select(lens: zoom)
                check(kinds() == [.aperture, .shutter, .focal], "controllo fotocamera: con uno zoom le ghiere sono \(kinds())")
                state.syncControls()
                let far = state.lens.zoomStops.count - 1
                state.phone.debugTurnControl(.focal, index: far)
                check(state.lens.focal == state.lens.zoomStops[far], "controllo fotocamera: la focale dal tasto dà \(state.lens.focal)")
                check(state.apertures.contains(state.aperture), "controllo fotocamera: dopo lo zoom dal tasto il diaframma \(state.aperture) non è sulla ghiera")
                check(onButton(.focal)?.selected == far, "controllo fotocamera: al tasto non torna la tacca della focale")
                if let fixed = cat.lenses(for: cam).first(where: { !$0.isZoom }) { state.select(lens: fixed) }
            } else {
                check(false, "controllo fotocamera: la macchina di prova non ha uno zoom")
            }

            // spento nelle Note, sul tasto non resta niente
            state.settings.controlRings = false
            state.syncControls()
            check(state.controlRings.isEmpty && state.phone.debugControls.isEmpty, "controllo fotocamera: spento nelle Note, le ghiere restano sul tasto")
            state.settings.controlRings = true

            // le macchine a esposizione fissa non hanno ghiere da girare
            if let box = cat.cameras.first(where: { c in c.fixedExposure != nil && !(cat.defaultLens(for: c)?.isZoom ?? false) }) {
                state.select(camera: box)
                check(kinds().isEmpty, "controllo fotocamera: la \(box.id) a esposizione fissa ha le ghiere \(kinds())")
            }
            // e in tutto il corredo ogni ghiera ha la tacca dentro la scala
            for c in cat.cameras {
                state.select(camera: c)
                for r in state.controlRings {
                    check(r.values.count > 1 && r.values.count == r.labels.count && r.values.indices.contains(r.selected),
                          "controllo fotocamera: \(c.id), ghiera \(r.kind.name) con \(r.values.count) tacche e la \(r.selected) scelta")
                }
            }
            state.select(camera: cam)
            state.settings = old
        } else {
            check(false, "controllo fotocamera: manca la macchina di prova")
        }

        // 5k · il banco di ristampa: ritaglio, mascherature, segni a matita, dittico e telaietto
        print("— banco di ristampa")
        await bench(state, check: check, expose: expose)

        // 5l · il catalogo illustrato: le sagome delle macchine, la tavola di prova, i campioni di resa
        print("— campioni di resa")
        await samples(state, check: check)

        // 5m · i riti: riavvolgere, caricare, sviluppare
        print("— riti")
        await rites(state, check: check)

        // 5n · quello che si vede fuori dall'app: il widget del contapose
        print("— widget")
        await showcase(state, check: check)

        // 5o · le cose che servono a capirsi: avvisi e suggerimenti
        print("— uso")
        usability(state, check: check)

        // 6 · l'archivio regge il riavvio, e una fotografia si può buttare
        print("— archivio")
        let again = Library()
        check(again.shots.count == state.library.shots.count && again.rolls.count == state.library.rolls.count,
              "l'archivio riletto dal disco ha \(again.shots.count) fotografie e \(again.rolls.count) rullini, in memoria \(state.library.shots.count) e \(state.library.rolls.count)")
        check(again.shots.allSatisfy { FileManager.default.fileExists(atPath: again.url($0.file).path) }, "in archivio ci sono fotografie senza file")
        check(again.negatives.count == state.library.negatives.count, "l'archivio riletto ha \(again.negatives.count) negativi, in memoria \(state.library.negatives.count)")
        check(again.negatives.allSatisfy { FileManager.default.fileExists(atPath: again.url($0.file).path) }, "in archivio ci sono negativi senza file")
        check(state.library.shots.allSatisfy { s in s.negativeID == nil || state.library.negative(s.negativeID!) != nil }, "fotografie che puntano a un negativo che non c'è")
        check(UserDefaults.standard.data(forKey: "corredo.v1") != nil, "le scelte del corredo non sono state salvate")
        if let last = state.library.shots.last {
            let count = state.library.shots.count
            state.library.delete(last)
            check(state.library.shots.count == count - 1 && !FileManager.default.fileExists(atPath: state.library.url(last.file).path),
                  "la fotografia eliminata è ancora lì")
        }

        // 6b · il rapporto di diagnostica: c'è, dice il corredo e la fotocamera, e non porta con sé nulla della persona
        print("— diagnostica")
        Diario.shared.note("prova del diario")
        let diagnosis = Diagnostica.report(state)
        check(diagnosis.contains("— corredo montato") && diagnosis.contains(state.camera.id) && diagnosis.contains(state.lens.id), "rapporto: manca il corredo")
        check(diagnosis.contains("— fotocamera del telefono") && diagnosis.contains("zoom"), "rapporto: manca la fotocamera")
        check(diagnosis.contains("prova del diario"), "rapporto: mancano gli ultimi fatti")
        print(diagnosis)
        check(!diagnosis.contains("/Users/") && !diagnosis.contains("/var/"), "rapporto: contiene un percorso")
        check(!diagnosis.contains(NSUserName()), "rapporto: contiene il nome dell'utente")
        // il nome dato al dispositivo è della persona; quello generico («iPhone», «iPad») è solo il tipo
        let deviceName = UIDevice.current.name
        if !["iPhone", "iPad", "Mac"].contains(deviceName) {
            check(!diagnosis.contains(deviceName), "rapporto: contiene il nome del dispositivo")
        }
        check(diagnosis.count < 60_000, "rapporto: troppo lungo (\(diagnosis.count) caratteri)")
        if let url = Diagnostica.file(state) {
            check((try? String(contentsOf: url, encoding: .utf8))?.hasPrefix("RULLINO FOTOGRAFICO") == true, "rapporto: il file non si rilegge")
        } else {
            check(false, "rapporto: il file non si scrive")
        }
        let effortBefore = state.renderer?.frameRate
        state.syncEffort()
        check(state.renderer == nil || state.renderer?.frameRate == effortBefore, "il passo del mirino cambia senza motivo")

        // 7 · i rumori
        print("— rumori")
        for sound in MechSound.allCases {
            let s = SoundSynth.render(sound)
            check(!s.isEmpty && s.allSatisfy { $0.isFinite && abs($0) <= 1.001 }, "rumore \(sound.rawValue): campioni guasti")
        }
        for voice in ShutterVoice.allCases {
            for t in [0, 0.0005, 1.0 / 60, 0.5, 1, 30] {
                let s = SoundSynth.shutter(voice, seconds: t)
                check(!s.isEmpty && s.allSatisfy { $0.isFinite && abs($0) <= 1.001 }, "scatto \(voice.rawValue) a \(t) s: campioni guasti")
            }
        }

        var report = "controlli: \(checks)\ndifetti: \(faults.count)\n"
        report += faults.map { "✗ \($0)" }.joined(separator: "\n")
        report += "\n\nda guardare: \(notes.count)\n" + notes.map { "· \($0)" }.joined(separator: "\n") + "\n"
        try? report.write(toFile: path, atomically: true, encoding: .utf8)
        print("controlli", checks, "difetti", faults.count, "da guardare", notes.count)
        exit(faults.isEmpty ? 0 : 1)
    }
}
#endif
