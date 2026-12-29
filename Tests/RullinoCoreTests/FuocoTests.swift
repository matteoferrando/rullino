import XCTest
@testable import RullinoCore

/// La messa a fuoco a mano: la scala delle distanze, il telefono che fa da telemetro, lo scarto.
final class FuocoTests: XCTestCase {
    let catalog = Catalog.shared

    func format(_ camera: Camera) -> FilmFormat { Formats.get(camera.formats[0]) }

    func testOgniMacchinaHaUnaScalaSensata() {
        for camera in catalog.cameras {
            let fmt = format(camera)
            for lens in catalog.lenses(for: camera) {
                let stops = ManualFocus.stops(lens: lens, camera: camera, format: fmt)
                let tag = "\(camera.id) · \(lens.id)"
                XCTAssertEqual(stops.last, .infinity, tag)
                XCTAssertGreaterThanOrEqual(stops.count, 5, tag)
                XCTAssertLessThanOrEqual(stops.count, 20, tag)
                XCTAssertEqual(stops, stops.sorted(), tag)
                XCTAssertEqual(Set(stops).count, stops.count, tag)
                XCTAssertEqual(stops.first, ManualFocus.closest(lens: lens, camera: camera, format: fmt), tag)
                XCTAssertGreaterThanOrEqual(stops[0], 0.2, tag)
                XCTAssertLessThanOrEqual(stops[0], 4, tag)
                // la scala arriva almeno a tre metri prima dell'infinito, salvo le ottiche che partono più lontano
                XCTAssertGreaterThanOrEqual(stops[stops.count - 2], min(3, 30), tag)
            }
        }
    }

    func testLeDistanzeMinimeSomiglianoAQuelleVere() {
        func closest(_ cameraID: String, where pick: (Lens) -> Bool) -> Double? {
            guard let camera = catalog.camera(cameraID), let lens = catalog.lenses(for: camera).first(where: pick) else { return nil }
            return ManualFocus.closest(lens: lens, camera: camera, format: format(camera))
        }
        // un 50 mm da reflex arriva a 45 cm, un 50 mm a telemetro a 70
        let reflex = catalog.cameras.first { $0.viewfinder == "slr" && $0.focusing == .manual && format($0).id == "135" }
        let telemetro = catalog.cameras.first { $0.viewfinder == "rangefinder" && $0.focusing == .manual && format($0).id == "135" && $0.mount != nil }
        XCTAssertNotNil(reflex)
        XCTAssertNotNil(telemetro)
        if let reflex, let d = closest(reflex.id, where: { !$0.isZoom && $0.focal == 50 && !$0.name.lowercased().contains("macro") && !$0.name.lowercased().contains("micro") }) {
            XCTAssertEqual(d, 0.45)
        }
        if let telemetro, let d = closest(telemetro.id, where: { !$0.isZoom && $0.focal == 50 }) {
            XCTAssertEqual(d, 0.7)
        }
        // un macro arriva più vicino di un normale della stessa focale
        for camera in catalog.cameras where camera.focusing == .manual {
            for lens in catalog.lenses(for: camera) where lens.name.lowercased().contains("macro") || lens.name.lowercased().contains("micro") {
                XCTAssertLessThanOrEqual(ManualFocus.closest(lens: lens, camera: camera, format: format(camera)), max(0.5, lens.focal * 0.006),
                                         "\(camera.id) · \(lens.id)")
            }
        }
    }

    func testLeEtichette() {
        XCTAssertEqual(ManualFocus.label(0.45), "0,45")
        XCTAssertEqual(ManualFocus.label(0.5), "0,5")
        XCTAssertEqual(ManualFocus.label(1.2), "1,2")
        XCTAssertEqual(ManualFocus.label(1), "1")
        XCTAssertEqual(ManualFocus.label(2.5), "2,5")
        XCTAssertEqual(ManualFocus.label(10), "10")
        XCTAssertEqual(ManualFocus.label(.infinity), "∞")
        // nessuna tacca ha un'etichetta uguale a un'altra
        let labels = ManualFocus.engraved.map(ManualFocus.label)
        XCTAssertEqual(Set(labels).count, labels.count)
    }

    func testLaTaccaPiuVicina() {
        let stops: [Double] = [0.45, 0.5, 0.6, 0.7, 0.8, 1, 1.2, 1.5, 2, 2.5, 3, 4, 5, 7, 10, .infinity]
        XCTAssertEqual(ManualFocus.nearest(to: 1 / 1.5, in: stops), 1.5)
        XCTAssertEqual(ManualFocus.nearest(to: 0, in: stops), .infinity)
        XCTAssertEqual(ManualFocus.nearest(to: 1 / 40, in: stops), .infinity)
        XCTAssertEqual(ManualFocus.nearest(to: 10, in: stops), 0.45)        // più vicino della distanza minima: resta la prima
        XCTAssertEqual(ManualFocus.nearest(to: 1 / 0.47, in: stops), 0.45)
        XCTAssertEqual(ManualFocus.meters(0), .infinity)
        XCTAssertEqual(ManualFocus.meters(0.5), 2)
        XCTAssertEqual(ManualFocus.diopters(.infinity), 0)
    }

    func testLoScarto() {
        let t = 0.11
        // sul soggetto: zero. Regolata più vicino del soggetto: positivo; più lontano: negativo
        XCTAssertEqual(ManualFocus.miss(ring: 1 / 1.5, subject: 1 / 1.5, tolerance: t, forgiving: false), 0)
        XCTAssertEqual(ManualFocus.miss(ring: 1 / 0.9, subject: 1 / 1.5, tolerance: t, forgiving: false), 1 / 0.9 - 1 / 1.5, accuracy: 1e-9)
        XCTAssertEqual(ManualFocus.miss(ring: 0, subject: 1 / 1.5, tolerance: t, forgiving: false), -1 / 1.5, accuracy: 1e-9)
        // lo scarto è continuo: cresce piano allontanandosi dal soggetto, senza gradini
        var last = 0.0
        for step in 1...40 {
            let e = ManualFocus.miss(ring: 0.5 + 0.01 * Double(step), subject: 0.5, tolerance: t, forgiving: false)
            XCTAssertEqual(e - last, 0.01, accuracy: 1e-9)
            last = e
        }
        // sulla fotografia l'incertezza del telefono va a favore di chi fotografa; nel mirino no
        XCTAssertEqual(ManualFocus.miss(ring: 0.58, subject: 0.5, tolerance: t, forgiving: true), 0)
        XCTAssertEqual(ManualFocus.miss(ring: 0.42, subject: 0.5, tolerance: t, forgiving: true), 0)
        XCTAssertEqual(ManualFocus.miss(ring: 0.58, subject: 0.5, tolerance: t, forgiving: false), 0.08, accuracy: 1e-9)
        XCTAssertEqual(ManualFocus.miss(ring: 0.8, subject: 0.5, tolerance: t, forgiving: true), 0.8 - 0.5 - t, accuracy: 1e-9)
        XCTAssertEqual(ManualFocus.miss(ring: 0.2, subject: 0.5, tolerance: t, forgiving: true), 0.2 - (0.5 - t), accuracy: 1e-9)
        // quello che il telefono non distingue dall'infinito è a fuoco da lì all'infinito
        XCTAssertEqual(ManualFocus.miss(ring: 0, subject: 0.07, tolerance: t, forgiving: false), 0)
        XCTAssertEqual(ManualFocus.miss(ring: 0.05, subject: 0.07, tolerance: t, forgiving: false), 0)
        XCTAssertEqual(ManualFocus.miss(ring: 0.3, subject: 0.07, tolerance: t, forgiving: false), 0.23, accuracy: 1e-9)
        XCTAssertEqual(ManualFocus.miss(ring: 0, subject: 0, tolerance: t, forgiving: false), 0)
        // …ma un obiettivo che le distanze le distingue non regala niente
        XCTAssertEqual(ManualFocus.miss(ring: 0, subject: 0.07, tolerance: 0.04, forgiving: false), -0.07, accuracy: 1e-9)
        // a stima la distanza accanto va bene, due più in là no
        XCTAssertEqual(ManualFocus.miss(ring: 1 / 2.0, subject: 1 / 1.5, tolerance: t, forgiving: false, estimated: true), 0)
        XCTAssertEqual(ManualFocus.miss(ring: 1 / 1.2, subject: 1 / 1.5, tolerance: t, forgiving: false, estimated: true), 0)
        XCTAssertNotEqual(ManualFocus.miss(ring: 1 / 3.0, subject: 1 / 1.5, tolerance: t, forgiving: false, estimated: true), 0)
        XCTAssertNotEqual(ManualFocus.miss(ring: 1 / 0.9, subject: 1 / 1.5, tolerance: t, forgiving: false, estimated: true), 0)
    }

    func testLaLetturaCheNonTrema() {
        XCTAssertEqual(ManualFocus.hold(previous: nil, new: 0.5, tolerance: 0.11), 0.5)
        XCTAssertEqual(ManualFocus.hold(previous: 0.5, new: 0.54, tolerance: 0.11), 0.5)
        XCTAssertEqual(ManualFocus.hold(previous: 0.5, new: 0.46, tolerance: 0.11), 0.5)
        XCTAssertEqual(ManualFocus.hold(previous: 0.5, new: 0.6, tolerance: 0.11), 0.6)
        // l'obiettivo principale, che arriva a venti centimetri, distingue poco; un tele che parte da un metro di più
        XCTAssertEqual(ManualFocus.tolerance(minimumFocus: 0.2), 0.11, accuracy: 1e-9)
        XCTAssertEqual(ManualFocus.tolerance(minimumFocus: 1), 0.04, accuracy: 1e-9)
        XCTAssertEqual(ManualFocus.tolerance(minimumFocus: 0.02), 1.1, accuracy: 1e-9)
        XCTAssertGreaterThan(ManualFocus.tolerance(minimumFocus: 0), 0)
    }

    func testIlTelefonoComeTelemetro() {
        // finché non ha visto niente, l'infinito sta dove sta sugli iPhone recenti: non a fine corsa
        var scale = LensScale()
        XCTAssertEqual(scale.infinity, LensScale.prior)
        XCTAssertEqual(scale.diopters(position: LensScale.prior, minimumFocus: 0.2), 0)
        XCTAssertEqual(scale.diopters(position: 1, minimumFocus: 0.2), 0)
        XCTAssertEqual(scale.diopters(position: 0, minimumFocus: 0.2), 5)
        XCTAssertEqual(scale.diopters(position: 0.41, minimumFocus: 0.2), 2.5, accuracy: 1e-9)
        XCTAssertEqual(scale.diopters(position: 0.5, minimumFocus: -1), 0)   // distanza minima ignota
        // col vecchio conto (infinito a fine corsa) un paesaggio risultava a poco più di un metro
        XCTAssertEqual(LensScale.diopters(position: 0.82, minimumFocus: 0.2, infinity: 1), 0.9, accuracy: 1e-9)

        // guardando lavorare l'autofocus si impara dove cade: il mucchio più avanzato su cui la lente torna a fermarsi
        for i in 0..<400 { scale.observe(i % 2 == 0 ? 0.865 : 0.875) }      // cose lontane
        for _ in 0..<300 { scale.observe(0.555) }                            // una persona a un metro
        for _ in 0..<3 { scale.observe(0.955) }                              // la lente di passaggio: non conta
        XCTAssertEqual(scale.infinity, 0.88, accuracy: 1e-9)
        XCTAssertEqual(scale.diopters(position: 0.87, minimumFocus: 0.2), 0.0568, accuracy: 0.001)
        XCTAssertEqual(scale.diopters(position: 0.9, minimumFocus: 0.2), 0)
        XCTAssertEqual(scale.diopters(position: 0.44, minimumFocus: 0.2), 2.5, accuracy: 1e-9)

        // poche letture non bastano; un soggetto vicino guardato a lungo non diventa l'infinito
        var few = LensScale()
        for _ in 0..<80 { few.observe(0.905) }
        XCTAssertEqual(few.infinity, LensScale.prior)
        var close = LensScale()
        for _ in 0..<2000 { close.observe(0.455) }
        XCTAssertEqual(close.infinity, LensScale.prior)
        // un telefono su cui l'infinito sta proprio a fine corsa
        var end = LensScale()
        for _ in 0..<500 { end.observe(1) }
        XCTAssertEqual(end.infinity, 0.995, accuracy: 1e-9)
        XCTAssertEqual(end.diopters(position: 1, minimumFocus: 0.2), 0)

        // le letture vecchie pesano via via di meno, e la scala si salva e si rilegge uguale
        var long = LensScale()
        for _ in 0..<30_000 { long.observe(0.805) }
        XCTAssertLessThan(long.total, 24_001)
        for _ in 0..<20_000 { long.observe(0.845) }
        XCTAssertEqual(long.infinity, 0.85, accuracy: 1e-9)
        let data = try? JSONEncoder().encode(long)
        XCTAssertNotNil(data)
        if let data { XCTAssertEqual(try? JSONDecoder().decode(LensScale.self, from: data), long) }
        // valori senza senso non la rompono
        long.observe(.nan)
        long.observe(-3)
        long.observe(7)
        XCTAssertTrue(long.infinity.isFinite)
    }

    func testIlSensoreDelleDistanze() {
        // una parete a due metri, con un po' di rumore
        let wall = (0..<121).map { Float(0.5 + 0.002 * Double($0 % 5 - 2)) }
        XCTAssertEqual(ManualFocus.sensed(wall) ?? -1, 0.5, accuracy: 0.003)
        // un bordo attraversa la finestrella: vince quello che ne occupa di più, non una via di mezzo
        let edge = (0..<121).map { Float($0 < 80 ? 0.667 : 0.05) }
        XCTAssertEqual(ManualFocus.sensed(edge) ?? -1, 0.667, accuracy: 1e-3)
        // buchi (vetro, cielo): con pochi si legge ancora, con troppi no
        let fewHoles = (0..<121).map { $0 % 4 == 0 ? Float.nan : Float(1) }
        XCTAssertEqual(ManualFocus.sensed(fewHoles) ?? -1, 1, accuracy: 1e-6)
        let holes = (0..<121).map { $0 % 2 == 0 ? Float.nan : Float(1) }
        XCTAssertNil(ManualFocus.sensed(holes))
        XCTAssertNil(ManualFocus.sensed([Float](repeating: 0, count: 121)))
        XCTAssertNil(ManualFocus.sensed([]))
        // da vicino il sensore misura bene; oltre i dieci metri quello che dice vale come infinito
        XCTAssertEqual(ManualFocus.sensorTolerance(0.667), 0.03, accuracy: 1e-9)
        XCTAssertEqual(ManualFocus.sensorTolerance(2.5), 0.1, accuracy: 1e-9)
        XCTAssertEqual(ManualFocus.sensorTolerance(0.15), 0.0425, accuracy: 1e-9)
        let far = 0.07
        XCTAssertEqual(ManualFocus.miss(ring: 0, subject: far, tolerance: ManualFocus.sensorTolerance(far), forgiving: false), 0)
        // a un metro e mezzo il sensore non perdona un fuoco messo a due metri, neanche sulla fotografia
        XCTAssertLessThan(ManualFocus.miss(ring: 0.5, subject: 0.667, tolerance: ManualFocus.sensorTolerance(0.667), forgiving: true), -0.1)
    }

    func testLeDistanzeInciseSullaGhieraCheScorre() {
        let room = 46.0 / 900
        // un 50 mm da reflex: la scala che si legge sulle ottiche vere
        XCTAssertEqual(ManualFocus.engravings(near: 0.45, room: room), [0.45, 0.5, 0.6, 0.7, 0.8, 1, 1.2, 1.5, 2, 3, 7, .infinity])
        // una scala a stima, da un metro
        XCTAssertEqual(ManualFocus.engravings(near: 1, estimated: true, room: room), [1, 1.2, 1.5, 2, 3, 5, 10, .infinity])
        for camera in catalog.cameras where ManualFocus.hasRing(camera) {
            let fmt = format(camera)
            for lens in catalog.lenses(for: camera) {
                let near = ManualFocus.closest(lens: lens, camera: camera, format: fmt)
                let marks = ManualFocus.engravings(near: near, estimated: camera.focusing == .scale, room: room)
                let tag = "\(camera.id) · \(lens.id)"
                XCTAssertEqual(marks.first, near, tag)
                XCTAssertEqual(marks.last, .infinity, tag)
                XCTAssertEqual(marks, marks.sorted(), tag)
                XCTAssertGreaterThanOrEqual(marks.count, 4, tag)
                // fra un numero e l'altro c'è il posto per leggerli
                let places = marks.map { 1 - ManualFocus.diopters($0) / ManualFocus.diopters(near) }
                for (a, b) in zip(places, places.dropFirst()) { XCTAssertGreaterThanOrEqual(b - a, room - 1e-9, tag) }
            }
        }
    }

    func testLaProfonditaDiCampoSullaGhiera() {
        let film = Formats.get("135")
        // un 50 mm a f/8 sul 24×36: l'iperfocale è a poco meno di undici metri
        let half = ManualFocus.depth(focal: 50, aperture: 8, format: film)
        XCTAssertEqual(1 / half, 10.8, accuracy: 0.2)
        // chiudendo di due diaframmi raddoppia; un grandangolo ne ha molta di più
        XCTAssertEqual(ManualFocus.depth(focal: 50, aperture: 16, format: film) / half, 2, accuracy: 1e-9)
        XCTAssertGreaterThan(ManualFocus.depth(focal: 28, aperture: 8, format: film), half * 3)
        XCTAssertEqual(ManualFocus.depth(focal: 0, aperture: 8, format: film), 0)
    }

    func testComeSiDiceUnaDistanza() {
        XCTAssertEqual(ManualFocus.reading(1.5), "1,5")
        XCTAssertEqual(ManualFocus.reading(1.37), "1,37")
        XCTAssertEqual(ManualFocus.reading(1), "1")
        XCTAssertEqual(ManualFocus.reading(4.23), "4,2")
        XCTAssertEqual(ManualFocus.reading(3), "3")
        XCTAssertEqual(ManualFocus.reading(12.4), "12")
        XCTAssertEqual(ManualFocus.reading(.infinity), "∞")
        XCTAssertEqual(ManualFocus.reading(300), "∞")
    }

    func testIlFuocoFissoEIlCerchioDiConfusione() {
        for camera in catalog.cameras where camera.focusing == .fixed {
            guard let lens = catalog.defaultLens(for: camera) else { continue }
            let plane = ManualFocus.fixedPlane(lens: lens, format: format(camera))
            XCTAssertGreaterThanOrEqual(plane, 1.5, camera.id)
            XCTAssertLessThanOrEqual(plane, 3, camera.id)
        }
        // un 50 mm a f/1,4 fuori di mezza diottria: 0,89 mm di cerchio sulla pellicola. A f/8 quasi sei volte meno.
        XCTAssertEqual(ManualFocus.circle(focal: 50, aperture: 1.4, error: 0.5), 0.893, accuracy: 0.001)
        XCTAssertEqual(ManualFocus.circle(focal: 50, aperture: 8, error: -0.5), 0.156, accuracy: 0.001)
        XCTAssertEqual(ManualFocus.circle(focal: 50, aperture: 8, error: 0), 0)
    }

    func testChiHaLaGhieraEQualeAiuto() {
        var rings = 0, split = 0, patch = 0, glass = 0
        for camera in catalog.cameras {
            let aid = ManualFocus.aid(for: camera)
            if ManualFocus.hasRing(camera) { rings += 1 }
            switch aid {
            case .split: split += 1
            case .patch: patch += 1
            case .glass: glass += 1
            case .none: break
            }
            // chi mette a fuoco da sola o ha il fuoco fisso non ha né ghiera né aiuto
            if camera.focusing == .auto || camera.focusing == .fixed {
                XCTAssertFalse(ManualFocus.hasRing(camera), camera.id)
                XCTAssertEqual(aid, .none, camera.id)
            }
            // a stima c'è la ghiera ma non l'aiuto
            if camera.focusing == .scale {
                XCTAssertTrue(ManualFocus.hasRing(camera), camera.id)
                XCTAssertEqual(aid, .none, camera.id)
            }
        }
        XCTAssertGreaterThan(rings, 60)
        XCTAssertGreaterThan(split, 20)
        XCTAssertGreaterThan(patch, 8)
        XCTAssertGreaterThan(glass, 5)
    }
}
