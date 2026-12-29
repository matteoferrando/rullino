#if DEBUG
import SwiftUI
import UIKit

// La parte dell'autotest che riguarda il banco di ristampa: ritaglio, mascherature, segni e appunti a matita,
// e quello che di una fotografia si manda in giro (dittico, telaietto, bordo della pellicola).

extension Selftest {
    static func bench(_ state: AppState, check: (Bool, @autoclosure () -> String) -> Void, expose: (String) async -> Shot?) async {
        let cat = state.catalog
        let old = state.settings
        defer { state.settings = old }
        state.settings.developWhenFinished = false
        state.settings.keepNegatives = true
        state.settings.border = .none
        state.settings.dateStamp = false

        func live(_ id: UUID) -> Shot? { state.library.shots.first { $0.id == id } }
        func ratio(_ s: Shot) -> Double { Double(s.width) / Double(max(s.height, 1)) }
        func picture(_ s: Shot?) -> CGImage? { s.flatMap { state.library.image($0)?.cgImage } }
        func light(_ image: CGImage?, _ zone: CGRect) -> Double { image.flatMap { Latitude.light($0, zone) } ?? -1 }
        /// L'immagine ridotta a pochi pixel: quanto basta per confrontarne due.
        func small(_ image: CGImage?) -> [UInt8]? {
            guard let image else { return nil }
            let w = 40, h = 40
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
        func text(_ v: Double) -> String { String(format: "%.3f", v) }

        // i segni a matita di una posa sono sempre gli stessi
        if let a = UUID(uuidString: "00000000-0000-4000-8000-000000000001"), let b = UUID(uuidString: "00000000-0000-4000-8000-000000000002") {
            let rect = CGRect(x: 0, y: 0, width: 120, height: 80)
            let ring = PencilRing(seed: a.seed).path(in: rect)
            check(a.seed != b.seed && a.seed != 0 && a.seed == a.seed, "matita: due pose hanno lo stesso seme")
            check(ring == PencilRing(seed: a.seed).path(in: rect), "matita: l'ovale della stessa posa cambia da una volta all'altra")
            check(ring != PencilRing(seed: b.seed).path(in: rect), "matita: due pose hanno lo stesso identico ovale")
            let box = ring.boundingRect
            check(box.width > 100 && box.width < 150 && box.height > 64 && box.height < 106 && abs(box.midX - 60) < 12 && abs(box.midY - 40) < 10,
                  "matita: l'ovale non sta attorno alla posa (\(box))")
            let cut = PencilBox(seed: a.seed, crop: PrintCrop(x: 0.2, y: 0.1, w: 0.5, h: 0.6)).path(in: rect).boundingRect
            check(abs(cut.minX - 24) < 9 && abs(cut.maxX - 84) < 9 && abs(cut.minY - 8) < 9 && abs(cut.maxY - 56) < 9, "matita: i tagli non seguono il ritaglio (\(cut))")
        }

        // il telaietto tiene la finestra dentro il cartone, qualunque forma abbia la diapositiva
        for aspect in [1.5, 2.0 / 3, 1, 2.7, 0.37] {
            let w = SlideMount.window(aspect: aspect, side: 300)
            check(w.minX >= 20 && w.minY >= 20 && w.maxX <= 280 && w.maxY <= 280 && abs(Double(w.width / w.height) - aspect) < 0.01,
                  "telaietto: con proporzioni \(text(aspect)) la finestra è \(w)")
        }

        guard let cam = cat.camera("nikon-fm2"), let film = Films.get("trix400") else {
            check(false, "banco: manca la macchina di prova")
            return
        }
        state.select(camera: cam)
        if let fixed = cat.lenses(for: cam).first(where: { !$0.isZoom }) { state.select(lens: fixed) }
        state.load(film: film)
        if state.needsWind { state.wind() }

        if let shot = await expose("banco"), shot.negativeID != nil {
            let id = shot.id
            let bench = PrintBench(shot: shot, state: state)
            let frame = bench.frameAspect
            check(abs(frame - ratio(shot)) < 0.02, "banco: il fotogramma è \(text(frame)), la stampa \(text(ratio(shot)))")
            check(!bench.isCropped && bench.mask.isNeutral && !bench.canUndo && !bench.instant && bench.monochrome, "banco: appena aperto ha già del lavoro fatto")

            // il provino somiglia alla stampa che c'è
            let proof = await bench.proofNow()
            if let p = proof?.cgImage {
                check(abs(Double(p.width) / Double(p.height) - frame) < 0.03, "banco: il provino ha proporzioni \(p.width)x\(p.height)")
                let d = distance(small(p), small(picture(shot)))
                check(d < 12, "banco: il provino non somiglia alla stampa (\(text(d)) livelli)")
            } else {
                check(false, "banco: il provino non esce")
            }

            // il foglio e l'ingrandimento
            bench.choose(.s24x30)
            let paper = PrintBench.paperAspect(.s24x30, turned: false, frame: frame)
            check((paper < 1) == (frame < 1), "banco: il foglio non è nel verso del negativo")
            check(bench.isCropped && bench.canTurn && abs(bench.crop.aspect(frame: frame) - paper) < 0.01, "banco: scelto il 24×30, il ritaglio ha proporzioni \(text(bench.crop.aspect(frame: frame)))")
            bench.turnSheet()
            check(bench.turned && abs(bench.crop.aspect(frame: frame) - 1 / paper) < 0.01, "banco: girato il foglio, il ritaglio ha proporzioni \(text(bench.crop.aspect(frame: frame)))")
            bench.turnSheet()
            bench.setEnlargement(1.6)
            bench.move(dx: 2, dy: 2)
            check(abs(bench.crop.x + bench.crop.w - 1) < 0.001 && abs(bench.crop.y + bench.crop.h - 1) < 0.001, "banco: spinto in basso a destra, il ritaglio non si ferma al bordo")
            bench.move(dx: -0.05, dy: 0)
            check(bench.crop.x + bench.crop.w < 0.96, "banco: dopo il fondo corsa il ritaglio non torna indietro subito")
            bench.setEnlargement(99)
            check(bench.enlargement <= PrintCrop.maxEnlargement + 0.001 && bench.crop.enlargement <= PrintCrop.maxEnlargement + 0.001, "banco: l'ingrandimento passa il fondo corsa (\(text(bench.enlargement)))")
            bench.step(-1)
            check(bench.enlargement < PrintCrop.maxEnlargement - 0.05, "banco: un gradino in giù non abbassa la testa")
            bench.setEnlargement(1.6)
            bench.move(dx: -2, dy: -2)
            let crop = bench.crop
            check(crop.x < 0.001 && crop.y < 0.001, "banco: spinto in alto a sinistra, il ritaglio resta a \(text(crop.x)), \(text(crop.y))")
            let read = PrintBench.read(crop, frame: frame)
            check(read.size == .s24x30 && !read.turned && abs(read.enlargement - 1.6) < 0.02, "banco: riletto il ritaglio, il foglio è \(read.size.label) a ×\(text(read.enlargement))")
            bench.choose(.square)
            check(!bench.canTurn && abs(bench.crop.aspect(frame: frame) - 1) < 0.01, "banco: il foglio quadrato non è quadrato")
            bench.choose(.whole)
            check(!bench.isCropped && bench.enlargement == 1, "banco: tornando a tutto il negativo resta un ritaglio")
            bench.choose(.s24x30)
            bench.setEnlargement(1.6)
            bench.move(dx: -2, dy: -2)
            check(abs(bench.crop.x - crop.x) < 1e-6 && abs(bench.crop.w - crop.w) < 1e-6 && abs(bench.crop.h - crop.h) < 1e-6, "banco: rifatto lo stesso ritaglio, viene diverso")

            // tre passate di bruciatura in alto a sinistra di quello che si vede
            bench.tool = .burn
            bench.brush = .large
            for _ in 0..<3 {
                bench.paint(at: CGPoint(x: 0.25, y: 0.25))
                bench.endStroke()
            }
            let u = crop.x + 0.25 * crop.w, v = crop.y + 0.25 * crop.h
            check(abs(bench.mask.stops(u: u, v: v) + 1) < 0.06, "banco: tre passate di bruciatura danno \(text(bench.mask.stops(u: u, v: v))) stop")
            check(bench.mask.stops(u: crop.x + 0.92 * crop.w, v: crop.y + 0.92 * crop.h) == 0, "banco: la bruciatura arriva dove il dito non è passato")
            check(bench.canUndo, "banco: dopo tre passate non c'è niente da annullare")
            bench.undoStroke()
            check(abs(bench.mask.stops(u: u, v: v) + 2.0 / 3) < 0.06, "banco: annullata una passata restano \(text(bench.mask.stops(u: u, v: v))) stop")
            // insistere senza alzare il dito vale una passata sola
            for _ in 0..<6 { bench.paint(at: CGPoint(x: 0.25, y: 0.25)) }
            bench.endStroke()
            check(abs(bench.mask.stops(u: u, v: v) + 1) < 0.06, "banco: insistendo senza alzare il dito si arriva a \(text(bench.mask.stops(u: u, v: v))) stop")
            let mask = bench.mask
            bench.clearMasks()
            check(bench.mask.isNeutral && bench.canUndo, "banco: «togli tutto» lascia delle mascherature")
            bench.undoStroke()
            check(bench.mask == mask, "banco: annullato «togli tutto», le mascherature non tornano")

            // la stampa
            let ok = await bench.makePrint()
            check(ok, "banco: la stampa non riesce: \(state.notice ?? "")")
            let spot = CGRect(x: 0.15, y: 0.15, width: 0.2, height: 0.2), away = CGRect(x: 0.72, y: 0.72, width: 0.2, height: 0.2)
            if ok, let made = live(id) {
                check(made.crop.map { abs($0.x - crop.x) < 1e-6 && abs($0.y - crop.y) < 1e-6 && abs($0.w - crop.w) < 1e-6 && abs($0.h - crop.h) < 1e-6 } == true,
                      "banco: il ritaglio non resta scritto sulla stampa")
                check(made.mask == mask, "banco: le mascherature non restano scritte sulla stampa")
                check(abs(ratio(made) - paper) < 0.02, "banco: la stampa ritagliata ha proporzioni \(text(ratio(made))), il foglio \(text(paper))")
                check(made.frameIsTall == shot.frameIsTall, "banco: ritagliata, la posa cambia verso sul foglio dei provini")
                if let thumb = state.library.thumbnail(made) {
                    check(abs(Double(thumb.size.width / max(thumb.size.height, 1)) - frame) < 0.05, "banco: il provino di una stampa ritagliata non mostra tutto il negativo")
                } else {
                    check(false, "banco: la stampa ritagliata non ha il provino")
                }
                let cropped = picture(made)
                let burned = light(cropped, spot), far = light(cropped, away)

                // la stessa stampa senza bruciatura: lì è più chiara, altrove uguale
                let okPlain = await state.reprint(made, grade: bench.grade, toning: bench.toning, printStops: 0, border: .none, crop: crop, mask: nil)
                check(okPlain, "banco: la ristampa senza mascherature non riesce")
                let plain = picture(live(id))
                let before = light(plain, spot), farBefore = light(plain, away)
                check(live(id)?.mask == nil, "banco: tolte le mascherature, restano scritte")
                if before > 0.02 {
                    check(burned < before * 0.9, "banco: uno stop di bruciatura non scurisce (\(text(burned)) contro \(text(before)))")
                }
                check(abs(far - farBefore) <= max(farBefore, 0.02) * 0.08, "banco: fuori dalla bruciatura la stampa cambia (\(text(far)) contro \(text(farBefore)))")

                // il ritaglio è proprio quel pezzo della stampa intera
                let okWhole = await state.reprint(made, grade: bench.grade, toning: bench.toning, printStops: 0, border: .none, crop: nil, mask: nil)
                check(okWhole, "banco: la ristampa di tutto il negativo non riesce")
                if let whole = live(id), let cg = picture(whole) {
                    check(whole.crop == nil && abs(ratio(whole) - frame) < 0.02, "banco: tolto il ritaglio, la stampa ha proporzioni \(text(ratio(whole)))")
                    let w = Double(cg.width), h = Double(cg.height)
                    let piece = cg.cropping(to: CGRect(x: crop.x * w, y: crop.y * h, width: crop.w * w, height: crop.h * h))
                    let d = distance(small(plain), small(piece))
                    check(d < 12, "banco: il ritaglio non è il pezzo giusto del negativo (\(text(d)) livelli)")
                    let wrong = cg.cropping(to: CGRect(x: (1 - crop.w) * w, y: (1 - crop.h) * h, width: crop.w * w, height: crop.h * h))
                    let other = distance(small(plain), small(wrong))
                    if other < d * 1.5 { print("  (la scena di prova è troppo uniforme per distinguere i ritagli: \(text(d)) e \(text(other)))") }
                    check(PhotoViewer.canWearFilm(whole), "banco: una stampa intera e senza margine non può avere il bordo della pellicola")
                    if let framed = PhotoViewer.filmFramed(whole, state: state) {
                        check(framed.size.width > CGFloat(cg.width) && framed.size.height >= CGFloat(cg.height), "banco: il bordo della pellicola non allarga la stampa")
                    } else {
                        check(false, "banco: il bordo della pellicola non si mette")
                    }
                    check(!PhotoViewer.onLightTable(whole, state: state), "banco: una stampa in bianco e nero finisce sul piano luminoso")
                }
            }

            // segno e appunto a matita
            state.mark(id, true)
            state.note(id, "  più chiara  ")
            check(live(id)?.marked == true && live(id)?.note == "più chiara", "matita: segno e appunto non restano (\(live(id)?.note ?? "—"))")
            state.note(id, String(repeating: "a", count: 200))
            check(live(id)?.note?.count == Library.noteLimit, "matita: un appunto lunghissimo non viene accorciato")
            state.note(id, "taglia a destra")
            // si ristampa partendo da una copia vecchia della fotografia: segno e appunto stanno sul provino, e restano
            let okAgain = await state.reprint(shot, grade: 3, toning: .none, printStops: 0.5, border: .white, crop: crop, mask: mask)
            check(okAgain && live(id)?.marked == true && live(id)?.note == "taglia a destra", "matita: ristampando si perdono segno e appunto")
            let stored = Library().shots.first { $0.id == id }
            check(stored?.crop != nil && stored?.mask == mask && stored?.marked == true && stored?.note == "taglia a destra", "banco: ritaglio, maschere, segno e appunto non reggono il riavvio")
            if let now = live(id) {
                let reopened = PrintBench(shot: now, state: state)
                check(reopened.size == .s24x30 && !reopened.turned && abs(reopened.enlargement - 1.6) < 0.02 && reopened.mask == mask,
                      "banco: riaperto, non ritrova il lavoro fatto (\(reopened.size.label) ×\(text(reopened.enlargement)))")
                check(reopened.border == .white && reopened.stops == 0.5 && reopened.grade == 3, "banco: riaperto, non ritrova carta e margine")
                check(!PhotoViewer.canWearFilm(now), "banco: a una stampa ritagliata si offre il bordo della pellicola")
                // il bordo della pellicola di una stampa ritagliata non si vede più: esce senza
                let okFilm = await state.reprint(now, grade: 2, toning: .none, printStops: 0, border: .film, crop: crop, mask: nil)
                check(okFilm, "banco: la ristampa ritagliata col bordo della pellicola non riesce")
                if let filmed = live(id) {
                    check(abs(ratio(filmed) - paper) < 0.02, "banco: una stampa ritagliata esce col bordo della pellicola (\(text(ratio(filmed))))")
                }
            }
            state.note(id, "   ")
            state.mark(id, false)
            check(live(id)?.note == nil && live(id)?.marked != true, "matita: segno e appunto non si tolgono")
        } else {
            check(false, "banco: lo scatto di prova non ha lasciato il negativo")
        }

        // una diapositiva sta nel telaietto finché resta com'è uscita dal bagno
        if let slide = Films.get("provia100f") {
            state.load(film: slide)
            if state.needsWind { state.wind() }
            if let s = await expose("banco, diapositiva") {
                check(PhotoViewer.onLightTable(s, state: state), "telaietto: una diapositiva appena sviluppata non va sul piano luminoso")
                if s.negativeID != nil {
                    let ok = await state.reprint(s, grade: 2, toning: .none, printStops: 0, border: .white)
                    check(ok, "telaietto: la ristampa della diapositiva non riesce")
                    if let framed = live(s.id) {
                        check(!PhotoViewer.onLightTable(framed, state: state), "telaietto: una diapositiva stampata col margine bianco resta nel telaietto")
                    }
                }
            }
        } else {
            check(false, "telaietto: manca la pellicola di prova")
        }

        // un'istantanea non passa dall'ingranditore
        if let instant = state.library.shots.first(where: { Films.get($0.filmID)?.category == .instant }) {
            let b = PrintBench(shot: instant, state: state)
            b.choose(.square)
            b.setEnlargement(2)
            b.paint(at: CGPoint(x: 0.5, y: 0.5))
            b.endStroke()
            check(b.instant && !b.isCropped && b.mask.isNeutral, "banco: un'istantanea si lascia ritagliare o mascherare")
            check(!PhotoViewer.canWearFilm(instant), "banco: a un'istantanea si offre il bordo della pellicola")
        }

        // il mezzo formato: due pose vicine fanno un dittico
        if let pen = cat.camera("olympus-pen-f"), let gold = Films.get("gold200") {
            state.select(camera: pen)
            state.load(film: gold)
            var halves: [Shot] = []
            for i in 1...3 {
                if state.needsWind { state.wind() }
                if let s = await expose("banco, mezzo formato \(i)") { halves.append(s) }
            }
            if halves.count == 3 {
                let roll = state.library.shots(in: halves[0].rollID)
                let p1 = PhotoViewer.pair(of: halves[0], in: roll), p2 = PhotoViewer.pair(of: halves[1], in: roll), p3 = PhotoViewer.pair(of: halves[2], in: roll)
                check(p1?.first.id == halves[0].id && p1?.second.id == halves[1].id, "dittico: la prima posa non si accoppia con la seconda")
                check(p2?.first.id == halves[0].id && p2?.second.id == halves[1].id, "dittico: la seconda posa non si accoppia con la prima")
                check(p3?.first.id == halves[1].id && p3?.second.id == halves[2].id, "dittico: la terza posa, senza la quarta, non ripiega sulla seconda")
                check(PhotoViewer.pair(of: halves[0], in: [halves[0]]) == nil, "dittico: una posa sola fa coppia con sé stessa")
                if let a = picture(halves[0]), let b = picture(halves[1]), let both = FrameDecor.diptych(a, b) {
                    let stacked = a.width > a.height && b.width > b.height
                    if stacked {
                        check(both.width == min(a.width, b.width) && both.height > a.height + b.height, "dittico: due pose larghe non stanno una sopra l'altra (\(both.width)x\(both.height))")
                    } else {
                        check(both.height == min(a.height, b.height) && both.width > a.width + b.width && both.width < a.width + b.width + a.height / 20 + 2,
                              "dittico: misura \(both.width)x\(both.height) da due pose di \(a.width)x\(a.height)")
                        let left = both.cropping(to: CGRect(x: 0, y: 0, width: a.width, height: both.height))
                        let right = both.cropping(to: CGRect(x: both.width - b.width, y: 0, width: b.width, height: both.height))
                        check(distance(small(left), small(a)) < 2 && distance(small(right), small(b)) < 2, "dittico: le due pose non sono al loro posto")
                    }
                } else {
                    check(false, "dittico: non esce")
                }
            } else {
                check(false, "dittico: le pose di prova non sono tre")
            }
        } else {
            check(false, "dittico: manca la macchina a mezzo formato")
        }
        if let full = state.library.shots.first(where: { $0.formatID == "135" }) {
            check(PhotoViewer.pair(of: full, in: state.library.shots(in: full.rollID)) == nil, "dittico: offerto a una posa di formato pieno")
        }
        state.select(camera: cam)
        if state.needsWind { state.wind() }
    }
}
#endif
