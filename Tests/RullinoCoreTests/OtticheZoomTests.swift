import XCTest
@testable import RullinoCore

/// Le ottiche zoom: la corsa, le tacche, la luminosità che cala allungando.
final class OtticheZoomTests: XCTestCase {
    func lens(_ extra: String = "") -> Lens {
        let json = """
        {"id": "prova", "mount": "nikon-f", "brand": "Prova", "name": "Zoom di prova", "focal": 35, "maxAperture": 3.5, "minAperture": 22,
         "blades": 7, "year": 1983, "coating": "multi", "sharpness": 0.8, "softOpen": 0.3, "cornerSoft": 0.3, "vignette": 1.5,
         "distortion": 0.03, "ca": 0.3, "flare": 0.3, "swirl": 0, "contrast": 1, "warmth": 0, "blurb": "Prova."\(extra)}
        """
        return try! JSONDecoder().decode(Lens.self, from: Data(json.utf8))
    }

    func testUnaFocaleFissaNonSiMuove() {
        let fixed = lens()
        XCTAssertFalse(fixed.isZoom)
        XCTAssertEqual(fixed.zoomStops, [35])
        XCTAssertEqual(fixed.at(focal: 80), fixed)
        XCTAssertEqual(fixed.at(focal: 80).focal, 35)
        XCTAssertNil(fixed.at(focal: 80).wideEnd)
        XCTAssertEqual(fixed.focalShort, 35)
        XCTAssertEqual(fixed.focalEnd, 35)
    }

    func testLaCorsaDiUnoZoom() {
        let zoom = lens(", \"focalLong\": 105, \"maxApertureLong\": 4.5, \"distortionLong\": -0.02")
        XCTAssertTrue(zoom.isZoom)
        let stops = zoom.zoomStops
        XCTAssertEqual(stops.first, 35)
        XCTAssertEqual(stops.last, 105)
        XCTAssertEqual(stops, stops.sorted())
        XCTAssertEqual(stops, [35, 40, 45, 50, 60, 70, 85, 105])
        for (a, b) in zip(stops, stops.dropFirst()) {
            XCTAssertGreaterThan(b / a, 1.065, "tacche troppo fitte: \(a) e \(b)")
            XCTAssertLessThan(b / a, 1.30, "salto troppo lungo: \(a) e \(b)")
        }
        // altre corse d'epoca
        XCTAssertEqual(lens(", \"focalLong\": 70").zoomStops, [35, 40, 45, 50, 60, 70])
        var tele = try! JSONSerialization.jsonObject(with: JSONEncoder().encode(zoom)) as! [String: Any]
        tele["focal"] = 80.0
        tele["focalLong"] = 200.0
        tele["maxApertureLong"] = nil
        let long80 = try! JSONDecoder().decode(Lens.self, from: JSONSerialization.data(withJSONObject: tele))
        XCTAssertEqual(long80.zoomStops, [80, 90, 105, 120, 135, 150, 180, 200])

        // agli estremi i valori sono quelli della scheda
        let long = zoom.at(focal: 105)
        XCTAssertEqual(long.focal, 105)
        XCTAssertEqual(long.maxAperture, 4.5)
        XCTAssertEqual(long.distortion, -0.02, accuracy: 1e-9)
        XCTAssertEqual(long.focalShort, 35)
        XCTAssertEqual(long.focalEnd, 105)
        XCTAssertEqual(long.maxApertureShort, 3.5)
        XCTAssertEqual(long.zoomStops, stops, "regolato altrove, lo zoom ha le stesse tacche")
        let short = long.at(focal: 35)
        XCTAssertEqual(short.focal, 35)
        XCTAssertEqual(short.maxAperture, 3.5)
        XCTAssertEqual(short.distortion, 0.03, accuracy: 1e-9)
        XCTAssertEqual(short, zoom, "tornato alla focale corta è l'ottica del catalogo")
        XCTAssertEqual(zoom.at(focal: nil).focal, 35)

        // in mezzo: luminosità e distorsione stanno fra gli estremi, e calano con regolarità
        var lastOpen = 0.0
        for f in stops {
            let at = zoom.at(focal: f)
            XCTAssertEqual(at.focal, f)
            XCTAssertGreaterThanOrEqual(at.maxAperture, lastOpen)
            XCTAssertTrue((3.5...4.5).contains(at.maxAperture))
            XCTAssertTrue((-0.02 - 1e-9...0.03 + 1e-9).contains(at.distortion))
            XCTAssertEqual(Exposure.apertures(for: at).first, at.maxAperture)
            lastOpen = at.maxAperture
        }
        // la ghiera si ferma sulla tacca più vicina
        XCTAssertEqual(zoom.at(focal: 68).focal, 70)
        XCTAssertEqual(zoom.at(focal: 500).focal, 105)
        XCTAssertEqual(zoom.at(focal: 10).focal, 35)
        XCTAssertNotEqual(zoom.at(focal: 70), zoom)
    }

    func testLuminositàCostanteEScatti() {
        let constant = lens(", \"focalLong\": 70")
        XCTAssertEqual(constant.at(focal: 70).maxAperture, 3.5)
        XCTAssertEqual(constant.at(focal: 70).distortion, 0.03, accuracy: 1e-9)
        XCTAssertEqual(constant.maxApertureEnd, 3.5)

        // uno zoom a scatti si ferma solo sulle sue focali
        let stepped = lens(", \"focalLong\": 50, \"focalSteps\": [50, 35.0, 42]")
        XCTAssertEqual(stepped.zoomStops, [35, 42, 50])
        XCTAssertEqual(stepped.at(focal: 44).focal, 42)
    }

    func testLoZoomRegolatoSiSalvaESiRilegge() throws {
        let set = lens(", \"focalLong\": 105, \"maxApertureLong\": 4.5").at(focal: 85)
        let back = try JSONDecoder().decode(Lens.self, from: JSONEncoder().encode(set))
        XCTAssertEqual(back, set)
        XCTAssertEqual(back.focal, 85)
        XCTAssertEqual(back.wideEnd, set.wideEnd)
        XCTAssertEqual(back.focalShort, 35)
        XCTAssertEqual(back.maxAperture, set.maxAperture)
        XCTAssertEqual(back.at(focal: 35).maxAperture, 3.5)
    }

    func testGliZoomDelCatalogo() {
        // ogni zoom del catalogo regge tutta la corsa, e più si allunga più stringe sul telefono
        let main = 17.31 / 24
        for zoom in Catalog.shared.lenses where zoom.isZoom {
            var last = 0.0
            for f in zoom.zoomStops {
                let at = zoom.at(focal: f)
                XCTAssertEqual(at.focal, f, zoom.id)
                XCTAssertFalse(Exposure.apertures(for: at).isEmpty, zoom.id)
                let factor = PhoneZoom.factor(focal: f, format: Formats.get("135"), mainTan: main)
                XCTAssertGreaterThan(factor, last, zoom.id)
                last = factor
            }
        }
    }
}
