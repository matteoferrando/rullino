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
            check(state.hiddenUntilDeveloped, "\(cam.id): con «sviluppa a rullino finito» le pose dovrebbero restare nascoste")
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

        // 6 · l'archivio regge il riavvio, e una fotografia si può buttare
        print("— archivio")
        let again = Library()
        check(again.shots.count == state.library.shots.count && again.rolls.count == state.library.rolls.count,
              "l'archivio riletto dal disco ha \(again.shots.count) fotografie e \(again.rolls.count) rullini, in memoria \(state.library.shots.count) e \(state.library.rolls.count)")
        check(again.shots.allSatisfy { FileManager.default.fileExists(atPath: again.url($0.file).path) }, "in archivio ci sono fotografie senza file")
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
