#if DEBUG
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
