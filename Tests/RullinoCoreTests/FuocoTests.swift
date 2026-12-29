import XCTest
@testable import RullinoCore

/// La messa a fuoco a mano: la scala delle distanze, la tacca giusta, lo scarto.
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

    func testLaTaccaGiusta() {
        let stops: [Double] = [0.45, 0.5, 0.6, 0.7, 0.8, 1, 1.2, 1.5, 2, 2.5, 3, 4, 5, 7, 10, .infinity]
        XCTAssertEqual(ManualFocus.nearest(to: 1 / 1.5, in: stops), 1.5)
        XCTAssertEqual(ManualFocus.nearest(to: 0, in: stops), .infinity)
        XCTAssertEqual(ManualFocus.nearest(to: 1 / 40, in: stops), .infinity)
        XCTAssertEqual(ManualFocus.nearest(to: 10, in: stops), 0.45)        // più vicino della distanza minima: resta la prima
        XCTAssertEqual(ManualFocus.nearest(to: 1 / 0.47, in: stops), 0.45)
        // con la tacca di prima a portata, un soggetto a metà strada non la fa cambiare
        let between = (1 / 1.5 + 1 / 2.0) / 2
        XCTAssertEqual(ManualFocus.target(subject: between + 0.01, in: stops, previous: 2), 2)
        XCTAssertEqual(ManualFocus.target(subject: between - 0.01, in: stops, previous: 1.5), 1.5)
        // …ma quando il soggetto si sposta davvero, cambia
        XCTAssertEqual(ManualFocus.target(subject: 1 / 1.5, in: stops, previous: 2), 1.5)
        XCTAssertEqual(ManualFocus.target(subject: 1 / 1.5, in: stops, previous: nil), 1.5)
        XCTAssertEqual(ManualFocus.target(subject: 1 / 1.5, in: stops, previous: 0.33), 1.5)   // una tacca che non c'è più
    }

    func testLoScarto() {
        let stops: [Double] = [0.9, 1.2, 1.5, 2, 3, 5, 10, .infinity]
        XCTAssertEqual(ManualFocus.error(ring: 1.5, target: 1.5, in: stops), 0)
        XCTAssertEqual(ManualFocus.error(ring: .infinity, target: .infinity, in: stops), 0)
        // regolata più vicino del soggetto: positivo; più lontano: negativo
        XCTAssertEqual(ManualFocus.error(ring: 0.9, target: 1.5, in: stops), 1 / 0.9 - 1 / 1.5, accuracy: 1e-9)
        XCTAssertEqual(ManualFocus.error(ring: .infinity, target: 1.5, in: stops), -1 / 1.5, accuracy: 1e-9)
        XCTAssertGreaterThan(abs(ManualFocus.error(ring: 0.9, target: 3, in: stops)), abs(ManualFocus.error(ring: 2, target: 3, in: stops)))
        // a stima la tacca accanto va bene, due tacche più in là no
        XCTAssertEqual(ManualFocus.error(ring: 2, target: 1.5, in: stops, estimated: true), 0)
        XCTAssertEqual(ManualFocus.error(ring: 1.2, target: 1.5, in: stops, estimated: true), 0)
        XCTAssertNotEqual(ManualFocus.error(ring: 3, target: 1.5, in: stops, estimated: true), 0)
    }

    func testIlTelefonoComeTelemetro() {
        // lente all'infinito, alla distanza minima, a metà
        XCTAssertEqual(ManualFocus.subjectDiopters(lensPosition: 1, minimumFocus: 0.2), 0)
        XCTAssertEqual(ManualFocus.subjectDiopters(lensPosition: 0, minimumFocus: 0.2), 5)
        XCTAssertEqual(ManualFocus.subjectDiopters(lensPosition: 0.7, minimumFocus: 0.2), 1.5, accuracy: 1e-9)
        XCTAssertEqual(ManualFocus.subjectDiopters(lensPosition: 1.4, minimumFocus: 0.2), 0)
        XCTAssertEqual(ManualFocus.subjectDiopters(lensPosition: 0.5, minimumFocus: -1), 0)   // distanza minima ignota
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
