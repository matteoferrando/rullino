#if DEBUG
import SwiftUI
import UIKit

// La parte dell'autotest che riguarda il catalogo illustrato: le sagome delle macchine, la tavola di prova
// e i campioni di resa che il motore stampa per pellicole, ottiche, filtri e schede di sviluppo.

extension Selftest {
    static func samples(_ state: AppState, check: (Bool, @autoclosure () -> String) -> Void) async {
        let cat = state.catalog
        let room = state.darkroom

        /// L'immagine ridotta a pochi pixel: quanto basta per confrontarne due.
        func small(_ image: CGImage?) -> [UInt8]? {
            guard let image else { return nil }
            let w = 36, h = 24
            var px = [UInt8](repeating: 0, count: w * h * 4)
            guard let ctx = CGContext(data: &px, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                      space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return nil }
            ctx.interpolationQuality = .high
            ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
            return px
        }
        /// Differenza media fra due immagini ridotte, in livelli su 255.
        func distance(_ a: CGImage?, _ b: CGImage?) -> Double {
            guard let a = small(a), let b = small(b), a.count == b.count else { return 255 }
            var sum = 0.0
            for i in 0..<a.count where i % 4 != 3 { sum += abs(Double(a[i]) - Double(b[i])) }
            return sum / Double(a.count * 3 / 4)
        }
        /// Quanto colore c'è: distanza media fra i tre canali, in livelli su 255. Un bianco e nero dà zero.
        func colour(_ image: CGImage?) -> Double {
            guard let p = small(image) else { return -1 }
            var sum = 0.0
            for i in stride(from: 0, to: p.count, by: 4) {
                sum += abs(Double(p[i]) - Double(p[i + 1])) + abs(Double(p[i + 1]) - Double(p[i + 2]))
            }
            return sum / Double(p.count / 4 * 2)
        }
        /// Scarto fra il punto più chiaro e il più scuro, fra 0 e 1.
        func spread(_ image: CGImage?) -> Double {
            guard let p = small(image) else { return -1 }
            var low = 765.0, high = 0.0
            for i in stride(from: 0, to: p.count, by: 4) {
                let v = Double(p[i]) + Double(p[i + 1]) + Double(p[i + 2])
                low = min(low, v); high = max(high, v)
            }
            return (high - low) / 765
        }
        func text(_ v: Double) -> String { String(format: "%.2f", v) }
        func make(_ setup: ShotSetup, long: Int = SampleSpec.small, window: SIMD4<Float>? = nil) async -> CGImage? {
            try? await room.sample(SampleSpec(setup: setup, long: long, window: window))
        }

        // 1 · le sagome: ogni macchina ha la sua, dentro misure che stanno nel riquadro, e non sono tutte uguali
        var drawings = Set<String>()
        for cam in cat.cameras {
            let form = CameraForm.of(cam, lens: cat.defaultLens(for: cam))
            check(form.w >= 24 && form.w <= 84 && form.h >= 12 && form.h <= 52 && form.lens >= 3 && form.lens <= 24 && form.size > 0.5 && form.size <= 1.01,
                  "sagoma \(cam.id): misure fuori dal riquadro (\(form.w) × \(form.h), ottica \(form.lens), scala \(form.size))")
            drawings.insert(String(describing: form) + String(describing: Skin.of(cam).plate))
        }
        check(drawings.count >= 70, "sagome: solo \(drawings.count) disegni diversi per \(cat.cameras.count) macchine")
        print("  sagome diverse:", drawings.count, "su", cat.cameras.count)

        // 2 · la tavola di prova: ha le proporzioni chieste, è sempre la stessa, e i particolari stanno dentro
        for aspect in [1.0, 1.25, 1.5, 2.83] {
            let card = TestCard.image(aspect: aspect, height: 240)
            check(card.map { abs(Double($0.width) / Double($0.height) - aspect) < 0.02 } ?? false, "tavola: proporzioni \(text(aspect)) non rispettate")
            check(distance(card, TestCard.image(aspect: aspect, height: 240)) == 0, "tavola: due disegni delle stesse proporzioni \(text(aspect)) sono diversi")
            check(spread(card) > 0.7, "tavola \(text(aspect)): non ha né neri né bianchi (\(text(spread(card))))")
            for spot in [TestCard.Spot.house, .corner, .lights, .sun] {
                let w = TestCard.window(spot, aspect: aspect)
                let inside = w.x - w.z / 2 >= -0.001 && w.x + w.z / 2 <= 1.001 && w.y - w.w / 2 >= -0.001 && w.y + w.w / 2 <= 1.001
                check(inside && abs(Double(w.z) * aspect - Double(w.w)) < 0.002, "tavola \(text(aspect)): il particolare \(spot) esce o non è quadrato (\(w))")
                if let card { check(TestCard.crop(card, to: w) != nil, "tavola \(text(aspect)): il particolare \(spot) non si ritaglia") }
            }
        }

        // 3 · i campioni: una reflex 35mm con un normale luminoso
        guard let cam = cat.camera("nikon-fm2"), let colourFilm = Films.get("portra400"), let bw = Films.get("trix400") else {
            check(false, "campioni: mancano la macchina o le pellicole di prova")
            return
        }
        state.select(camera: cam)
        if state.film.id != colourFilm.id { state.load(film: colourFilm) }
        let plain = state.sampleSetup(film: colourFilm)
        let base = await make(plain)
        check(base.map { $0.width == SampleSpec.small && $0.height == 176 } ?? false, "campione: misura sbagliata (\(base?.width ?? 0) × \(base?.height ?? 0))")
        check(spread(base) > 0.5, "campione: piatto (\(text(spread(base))))")
        check(colour(base) > 12, "campione a colori: senza colore (\(text(colour(base))))")
        check(distance(base, await make(plain)) < 0.01, "campione: lo stesso corredo dà due stampe diverse")
        check(SampleSpec(setup: plain).key == SampleSpec(setup: state.sampleSetup(film: colourFilm)).key, "campione: la stessa stampa ha due chiavi")

        // bianco e nero
        let grey = await make(state.sampleSetup(film: bw))
        check(colour(grey) < 1.5, "campione in bianco e nero: ha del colore (\(text(colour(grey))))")
        check(distance(base, grey) > 10, "campione: colore e bianco e nero si somigliano (\(text(distance(base, grey))))")
        check(SampleSpec(setup: plain).key != SampleSpec(setup: state.sampleSetup(film: bw)).key, "campione: due pellicole, una chiave sola")

        // ogni pellicola del catalogo si stampa, e non viene né nera né piatta
        var seen: [String: CGImage] = [:]
        for f in Films.all {
            let image = await make(state.sampleSetup(film: f))
            check(image != nil, "campione \(f.id): non si stampa")
            check(spread(image) > 0.3, "campione \(f.id): piatto (\(text(spread(image))))")
            if let image { seen[f.id] = image }
        }
        // due pellicole di famiglie lontane non danno la stessa stampa
        if let a = seen["velvia50"], let b = seen["portra160"] { check(distance(a, b) > 4, "campioni: Velvia e Portra si somigliano troppo (\(text(distance(a, b))))") }

        // ogni formato: il campione ha le proporzioni del fotogramma
        for fmt in Formats.all {
            var s = plain
            s.format = fmt
            let image = await make(s)
            check(image.map { abs(Double($0.width) / Double($0.height) - fmt.w / fmt.h) < 0.03 } ?? false, "campione \(fmt.id): proporzioni sbagliate")
            let detail = await make(s, long: 120, window: TestCard.window(.house, aspect: fmt.w / fmt.h))
            check(detail.map { $0.width == 120 && abs($0.height - 120) <= 1 } ?? false, "campione \(fmt.id): il particolare non è quadrato (\(detail?.width ?? 0) × \(detail?.height ?? 0))")
        }

        // i filtri: ognuno si stampa; quelli colorati e quelli a effetto cambiano la stampa
        for f in Filters.all {
            let image = await make(state.sampleSetup(filters: [f]))
            check(image != nil, "campione col filtro \(f.id): non si stampa")
            if ["r25", "o21", "80a", "85b", "fog", "gnd"].contains(f.id) {
                check(distance(base, image) > 1.2, "campione col filtro \(f.id): uguale a quello senza (\(text(distance(base, image))))")
            }
        }
        // i raggi di un cross screen sono sottili: si vedono nel particolare attorno al sole, ed è quello che il foglio ingrandisce
        if let star = Filters.get("star6") {
            check(state.sample(filter: star).spots == [.house, .sun], "foglio di prova del cross screen: non ingrandisce il sole")
            let lights = TestCard.window(.sun, aspect: 1.5)
            // con l'ottica di serie: una che vignetta molto porta il sole sotto la soglia dei raggi, e il confronto non direbbe niente
            let normal = cat.defaultLens(for: cam)
            let with = await make(state.sampleSetup(lens: normal, filters: [star]), long: 400, window: lights)
            let without = await make(state.sampleSetup(lens: normal), long: 400, window: lights)
            check(distance(with, without) > 1.2, "campione col filtro star6: attorno al sole è uguale a quello senza (\(text(distance(with, without))))")
        }
        // il digradante scurisce il cielo, non il prato
        if let gnd = Filters.get("gnd"), let with = await make(state.sampleSetup(filters: [gnd])), let base {
            let sky = CGRect(x: 0.3, y: 0.02, width: 0.2, height: 0.12), field = CGRect(x: 0.6, y: 0.72, width: 0.2, height: 0.1)
            /// Luminosità media di una zona (in frazioni dell'immagine), fra 0 e 1.
            func light(_ image: CGImage, _ zone: CGRect) -> Double {
                let w = Double(image.width), h = Double(image.height)
                guard let p = small(image.cropping(to: CGRect(x: zone.minX * w, y: zone.minY * h, width: zone.width * w, height: zone.height * h))) else { return -1 }
                var sum = 0.0
                for i in stride(from: 0, to: p.count, by: 4) { sum += Double(p[i]) + Double(p[i + 1]) + Double(p[i + 2]) }
                return sum / Double(p.count / 4) / 765
            }
            let dSky = light(base, sky) - light(with, sky), dField = light(base, field) - light(with, field)
            check(dSky > 0.02 && dSky > dField * 2, "digradante: non scurisce il cielo più del campo (cielo \(text(dSky)), campo \(text(dField)))")
        }

        // le ottiche della macchina: tutte si stampano; a tutta apertura un luminoso è diverso da chiuso
        for l in state.lensOptions {
            check(await make(state.sampleSetup(lens: l, aperture: l.maxAperture)) != nil, "campione dell'ottica \(l.id): non si stampa")
            let subject = state.sample(lens: l)
            check(!subject.title.isEmpty && !subject.caption.isEmpty && subject.spots == [.house, .corner], "foglio di prova dell'ottica \(l.id): incompleto")
            if case .setup(let other, _) = subject.reference {
                check(other.aperture > l.maxAperture * 1.39 && other.lens.id == l.id, "ottica \(l.id): il confronto non è la stessa ottica chiusa")
            } else {
                check(AppState.workingAperture(l) < l.maxAperture * 1.4, "ottica \(l.id): manca il confronto a diaframma chiuso")
            }
        }
        if let fast = state.lensOptions.first(where: { $0.maxAperture <= 1.5 }) {
            let open = await make(state.sampleSetup(lens: fast, aperture: fast.maxAperture), long: 400, window: TestCard.window(.corner, aspect: 1.5))
            let shut = await make(state.sampleSetup(lens: fast, aperture: 8), long: 400, window: TestCard.window(.corner, aspect: 1.5))
            check(distance(open, shut) > 0.6, "ottica \(fast.id): l'angolo a tutta apertura è uguale a f/8 (\(text(distance(open, shut))))")
        }

        // la scheda di sviluppo: di norma si confronta con la tavola, cambiata si confronta con la norma
        state.updateRoll { $0.development = Development(); $0.ei = colourFilm.iso; $0.expired = 0 }
        check(state.sheetIsStandard, "scheda di norma: non risulta di norma")
        if case .card = state.sampleOfSheet().reference {} else { check(false, "scheda di norma: il confronto non è la tavola") }
        check(SampleSpec(setup: state.sheetSetup).key == SampleSpec(setup: state.sampleSetup()).key, "scheda di norma: il provino non è quello di norma")
        var changed = 0
        for d in Developers.options(for: colourFilm) where d.family != Developers.nativeFamily(of: colourFilm) {
            state.updateRoll { $0.development.developerID = d.id }
            check(!state.sheetIsStandard, "scheda con \(d.id): risulta ancora di norma")
            let image = await make(state.sheetSetup)
            check(distance(base, image) > 3, "scheda con \(d.id): il provino è uguale a quello di norma (\(text(distance(base, image))))")
            if case .setup(let other, _) = state.sampleOfSheet().reference {
                check(other.development.isStandard && other.eiStops == 0, "scheda con \(d.id): il confronto non è il trattamento di norma")
            } else {
                check(false, "scheda con \(d.id): manca il confronto con la norma")
            }
            changed += 1
        }
        check(changed > 0, "scheda: nessun bagno diverso da provare per \(colourFilm.id)")
        state.updateRoll { $0.development = Development(); $0.ei = colourFilm.iso * 4; $0.development.n = 2 }
        let pushed = await make(state.sheetSetup, long: 400, window: TestCard.window(.house, aspect: 1.5))
        let normal = await make(state.sampleSetup(), long: 400, window: TestCard.window(.house, aspect: 1.5))
        check(distance(pushed, normal) > 0.8, "scheda tirata di due stop: il particolare è uguale a quello di norma (\(text(distance(pushed, normal))))")
        state.updateRoll { $0.development = Development(); $0.ei = colourFilm.iso; $0.expired = 1 }
        check(!state.sheetIsStandard, "pellicola di soffitta: la scheda risulta di norma")
        let old = await make(state.sheetSetup)
        check(distance(base, old) > 3, "pellicola di soffitta: il provino è uguale a quello fresco (\(text(distance(base, old))))")
        state.updateRoll { $0.development = Development(); $0.ei = colourFilm.iso; $0.expired = 0 }

        // i fogli di prova di pellicole e filtri
        let filmSheet = state.sample(film: bw)
        check(filmSheet.setup.film.id == bw.id && filmSheet.setup.development.isStandard && filmSheet.setup.filters.isEmpty, "foglio di prova della pellicola: non è la pellicola da sola")
        if case .card = filmSheet.reference {} else { check(false, "foglio di prova della pellicola: il confronto non è la tavola") }
        if let f = Filters.get("r25") {
            let sheet = state.sample(filter: f)
            check(sheet.setup.filters.map(\.id) == ["r25"], "foglio di prova del filtro: non monta quel filtro solo")
            if case .setup(let other, _) = sheet.reference { check(other.filters.isEmpty, "foglio di prova del filtro: il confronto ha un filtro") }
            else { check(false, "foglio di prova del filtro: manca il confronto senza filtro") }
        }

        // i riquadri restano in memoria, le stampe grandi no; e sgomberate le tavole si stampa ancora
        let spec = SampleSpec(setup: plain)
        SampleBank.shared.forget()
        check(SampleBank.shared.ready(spec) == nil, "banca dei campioni: non si svuota")
        let banked = await SampleBank.shared.image(spec, darkroom: room)
        check(banked != nil && SampleBank.shared.ready(spec) != nil, "banca dei campioni: il riquadro non resta")
        let big = SampleSpec(setup: plain, long: 900)
        let large = await SampleBank.shared.image(big, darkroom: room)
        check(large.map { $0.width == 900 } ?? false, "banca dei campioni: la stampa grande non si fa")
        check(SampleBank.shared.ready(big) == nil, "banca dei campioni: tiene in memoria anche le stampe grandi")
        await room.clearSamples()
        check(await make(plain) != nil, "campioni: sgomberate le tavole non si stampa più")
        SampleBank.shared.forget()
    }
}
#endif
