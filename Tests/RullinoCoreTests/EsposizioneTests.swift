import XCTest
@testable import RullinoCore

final class EsposizioneTests: XCTestCase {
    func testRegolaDelSedici() {
        // sole pieno, ISO 100: f/16 a 1/125 è quasi esatto (EV 15)
        XCTAssertEqual(Exposure.ev(aperture: 16, shutter: 1.0 / 125), 14.97, accuracy: 0.01)
        let delta = Exposure.meterDelta(sceneEV: 15, ei: 100, aperture: 16, shutter: 1.0 / 125, filterStops: 0)
        XCTAssertEqual(delta, 0, accuracy: 0.05)
    }

    func testIlTempoGiustoAzzeraLAgo() {
        for ev in stride(from: 2.0, through: 16, by: 1.5) {
            for ei in [25.0, 100, 400, 3200] {
                let t = Exposure.idealShutter(sceneEV: ev, ei: ei, aperture: 5.6, filterStops: 1, compensation: 0)
                XCTAssertEqual(Exposure.meterDelta(sceneEV: ev, ei: ei, aperture: 5.6, shutter: t, filterStops: 1), 0, accuracy: 1e-9)
            }
        }
    }

    func testFiltriESensibilitàSpostanoDiStopInteri() {
        let base = Exposure.idealShutter(sceneEV: 12, ei: 100, aperture: 8, filterStops: 0, compensation: 0)
        XCTAssertEqual(Exposure.idealShutter(sceneEV: 12, ei: 100, aperture: 8, filterStops: 3, compensation: 0), base * 8, accuracy: 1e-9)
        XCTAssertEqual(Exposure.idealShutter(sceneEV: 12, ei: 400, aperture: 8, filterStops: 0, compensation: 0), base / 4, accuracy: 1e-9)
        XCTAssertEqual(Exposure.idealShutter(sceneEV: 12, ei: 100, aperture: 8, filterStops: 0, compensation: 1), base * 2, accuracy: 1e-9)
        XCTAssertEqual(Exposure.exposureIndex(iso: 400, push: 1), 800)
        XCTAssertEqual(Exposure.exposureIndex(iso: 400, push: -1), 200)
    }

    func testLeGhiereSonoInOrdine() {
        for camera in Catalog.shared.cameras {
            let list = Exposure.shutters(for: camera)
            XCTAssertEqual(list, list.sorted(), "\(camera.id): tempi non in ordine")
            XCTAssertEqual(Set(list).count, list.count, "\(camera.id): un tempo compare due volte")
            XCTAssertEqual(list.contains(where: Exposure.isBulb), camera.shutter.bulb, "\(camera.id): posa B")
            for t in list where !Exposure.isBulb(t) {
                XCTAssertGreaterThanOrEqual(t, camera.shutter.fastest * 0.97, camera.id)
                XCTAssertLessThanOrEqual(t, camera.shutter.slowest * 1.03, camera.id)
            }
        }
        for lens in Catalog.shared.lenses {
            let list = Exposure.apertures(for: lens)
            XCTAssertEqual(list, list.sorted(), "\(lens.id): diaframmi non in ordine")
            XCTAssertEqual(list.first, lens.maxAperture, lens.id)
            XCTAssertLessThanOrEqual(list.last ?? 0, lens.minAperture * 1.05, lens.id)
        }
    }

    func testScritteDelleGhiere() {
        XCTAssertEqual(Exposure.label(shutter: 1.0 / 125), "1/125")
        XCTAssertEqual(Exposure.ring(shutter: 1.0 / 125), "125")
        XCTAssertEqual(Exposure.label(shutter: 2), "2″")
        XCTAssertEqual(Exposure.label(shutter: Exposure.bulb), "B")
        XCTAssertEqual(Exposure.nearest(1.0 / 100, in: [1.0 / 250, 1.0 / 125, 1.0 / 60]), 1.0 / 125)
    }

    func testIlRitaglioSegueLaFocale() {
        let phone = SourceInfo(width: 4032, height: 3024, equivFocal: 26)
        let f135 = Formats.get("135")
        let normal = RecipeBuilder.crop(focal: 50, format: f135, portrait: false, source: phone)
        XCTAssertFalse(normal.limited)
        XCTAssertEqual(Double(normal.crop.z), 0.5 * (18.0 / 50) / (17.31 / 26), accuracy: 1e-4)
        XCTAssertEqual(Double(normal.crop.w), 0.5 * (12.0 / 50) / (17.31 / 26 * 0.75), accuracy: 1e-4)
        let tele = RecipeBuilder.crop(focal: 135, format: f135, portrait: false, source: phone)
        XCTAssertLessThan(tele.crop.z, normal.crop.z)
        // un 20 mm vede più del telefono: si prende tutto e lo si dichiara
        let wide = RecipeBuilder.crop(focal: 20, format: f135, portrait: false, source: phone)
        XCTAssertTrue(wide.limited)
        XCTAssertLessThanOrEqual(wide.crop.z, 0.5); XCTAssertLessThanOrEqual(wide.crop.w, 0.5)
        // stesso angolo: l'80 mm sul 6×6 inquadra come un 50 scarso sul 35 mm
        XCTAssertEqual(Formats.get("66").equivFocal(80), 43.7, accuracy: 0.3)
    }
}
