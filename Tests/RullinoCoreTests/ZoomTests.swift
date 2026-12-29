import XCTest
@testable import RullinoCore

/// L'ottica scelta e lo zoom del telefono devono inquadrare la stessa cosa.
final class ZoomTests: XCTestCase {
    /// Un telefono con ultragrandangolare 13 mm, principale 24 mm e tele 100 mm (equivalenti).
    let ultra = 17.31 / 13, main = 17.31 / 24, tele = 17.31 / 100
    let f135 = Formats.get("135")
    let sensor48 = PhoneZoom.Limits(min: 1, max: 30, natives: [2], photoLong: 8064)

    func testIlCinquantaÈIlDuePerDelTelefono() {
        // 50 mm sul 24×36 = 48 mm equivalenti sul lato lungo: il 2× dell'app Fotocamera
        XCTAssertEqual(PhoneZoom.factor(focal: 50, format: f135, mainTan: main), 2.0, accuracy: 0.01)
        XCTAssertEqual(PhoneZoom.label(factor: PhoneZoom.factor(focal: 50, format: f135, mainTan: main)), "2×")
        XCTAssertEqual(PhoneZoom.label(factor: PhoneZoom.factor(focal: 100, format: f135, mainTan: main)), "4×")
        XCTAssertEqual(PhoneZoom.label(factor: PhoneZoom.factor(focal: 135, format: f135, mainTan: main)), "5,4×")
        XCTAssertEqual(PhoneZoom.label(factor: PhoneZoom.factor(focal: 35, format: f135, mainTan: main)), "1,4×")
        XCTAssertEqual(PhoneZoom.label(factor: PhoneZoom.factor(focal: 20, format: f135, mainTan: main)), "0,8×")
        // l'80 mm sul 6×6 è un normale: il lato corto del telefono comanda
        XCTAssertEqual(PhoneZoom.factor(focal: 80, format: Formats.get("66"), mainTan: main), 1.55, accuracy: 0.02)
    }

    func testIlNumeroSullaSchedaÈLoZoomCheSiChiede() {
        // su ogni formato e a ogni focale, il «N×» scritto sulla scheda è lo zoom che riempie il fotogramma
        for format in Formats.all {
            for focal in [20.0, 28, 45, 50, 80, 105, 150, 300] {
                let factor = PhoneZoom.factor(focal: focal, format: format, mainTan: main)
                let fit = PhoneZoom.fit(focal: focal, format: format, moduleTan: main)
                XCTAssertEqual(max(1, factor), fit, accuracy: 0.002, "\(format.id) a \(focal) mm")
            }
        }
    }

    func testLoZoomRiempieIlFotogrammaConUnFiloDiMargine() {
        for focal in [28.0, 35, 40, 58, 85, 90] {
            let fit = PhoneZoom.fit(focal: focal, format: f135, moduleTan: main)
            let plan = PhoneZoom.plan(fit: fit, limits: PhoneZoom.Limits(min: 1, max: 30))
            XCTAssertEqual(plan.depth, .none)
            XCTAssertGreaterThanOrEqual(plan.zoom, 1)
            XCTAssertLessThanOrEqual(plan.zoom, fit, "\(focal) mm: lo zoom non deve mai tagliare il fotogramma")
            XCTAssertEqual(plan.residual, fit / plan.zoom, accuracy: 1e-9)
            if fit > PhoneZoom.margin { XCTAssertEqual(plan.residual, PhoneZoom.margin, accuracy: 1e-9, "\(focal) mm") }
            // dopo lo zoom il fotogramma occupa quasi tutto il lato che comanda
            let c = RecipeBuilder.crop(focal: focal, format: f135, portrait: true,
                                       source: SourceInfo(width: 3, height: 4, tanHalfLong: main / plan.zoom))
            XCTAssertFalse(c.limited)
            XCTAssertEqual(Double(max(c.crop.z, c.crop.w)) * 2, 1 / plan.residual, accuracy: 1e-4)
        }
    }

    func testIlCinquantaSiAgganciaAlDuePerNativo() {
        let fit = PhoneZoom.fit(focal: 50, format: f135, moduleTan: main)
        XCTAssertEqual(fit, 2.0, accuracy: 0.01)
        // senza fattore nativo: margine pieno
        XCTAssertEqual(PhoneZoom.plan(fit: 2.08, limits: PhoneZoom.Limits(min: 1, max: 30)).zoom, 2.08 / 1.10, accuracy: 1e-9)
        // con il 2× nativo a portata (tra il 3 e il 16% di margine) si usa quello
        XCTAssertEqual(PhoneZoom.plan(fit: 2.08, limits: sensor48).zoom, 2.0)
        XCTAssertEqual(PhoneZoom.plan(fit: 2.30, limits: sensor48).zoom, 2.0)
        // troppo vicino o troppo lontano: niente aggancio
        XCTAssertEqual(PhoneZoom.plan(fit: 2.02, limits: sensor48).zoom, 2.02 / 1.10, accuracy: 1e-9)
        XCTAssertEqual(PhoneZoom.plan(fit: 2.60, limits: sensor48).zoom, 2.60 / 1.10, accuracy: 1e-9)
        // mai oltre i limiti della fotocamera
        XCTAssertEqual(PhoneZoom.plan(fit: 40, limits: PhoneZoom.Limits(min: 1, max: 12)).zoom, 12)
        XCTAssertEqual(PhoneZoom.plan(fit: 0.7, limits: sensor48).zoom, 1)
    }

    func testCinquePerCentoDiTolleranzaSulCampo() {
        func module(_ focal: Double) -> Double? {
            [ultra, main, tele].filter {
                !RecipeBuilder.crop(focal: focal, format: f135, portrait: true, source: SourceInfo(width: 3, height: 4, tanHalfLong: $0)).limited
            }.min()
        }
        // il 24 mm vede il 4% in più dell'obiettivo principale: resta lì, non va sull'ultragrandangolare
        XCTAssertEqual(module(24), main)
        XCTAssertEqual(module(21), ultra)
        XCTAssertEqual(module(28), main)
        XCTAssertEqual(module(90), main)
        // il 100 e il 105 vanno sul tele, che è un 100 equivalente
        XCTAssertEqual(module(100), tele)
        XCTAssertEqual(module(105), tele)
        XCTAssertEqual(module(200), tele)
        // più ampio di tutto: nessun obiettivo basta
        XCTAssertNil(module(12))
    }

    func testConLeDistanzeSiRestaDentroGliIntervalli() {
        let twin = PhoneZoom.Limits(min: 1, max: 15, natives: [2], photoLong: 4032)
        let open = PhoneZoom.Depth(ranges: [1...6], outside: true)
        // dentro l'intervallo: zoom pieno, distanze tenute
        XCTAssertEqual(PhoneZoom.plan(fit: 2.08, limits: twin, depth: open, plainPhotoLong: 8064), .init(zoom: 2, depth: .kept, residual: 1.04))
        // nessun limite dichiarato: come senza distanze, ma tenendole
        XCTAssertEqual(PhoneZoom.plan(fit: 3.3, limits: twin, depth: .init(ranges: [], outside: false)).depth, .kept)
        // l'85 mm con il 2× nativo a disposizione: stessi pixel veri della fotocamera semplice, le distanze restano
        let p85 = PhoneZoom.plan(fit: 3.54, limits: twin, depth: open, plainPhotoLong: 8064)
        XCTAssertEqual(p85.depth, .kept)
        XCTAssertEqual(p85.zoom, 3.54 / 1.10, accuracy: 1e-9)
        // solo zoom 1 con le distanze e niente nativo: il 35 mm le tiene, l'85 no
        let fixed = PhoneZoom.Depth(ranges: [1...1], outside: false)
        let noNative = PhoneZoom.Limits(min: 1, max: 15, natives: [], photoLong: 4032)
        let p35 = PhoneZoom.plan(fit: 1.46, limits: noNative, depth: fixed, plainPhotoLong: 8064)
        XCTAssertEqual(p35, .init(zoom: 1, depth: .kept, residual: 1.46))
        XCTAssertEqual(PhoneZoom.plan(fit: 2.08, limits: noNative, depth: fixed, plainPhotoLong: 8064).depth, .kept, "il normale tiene le distanze")
        XCTAssertEqual(PhoneZoom.plan(fit: 3.54, limits: noNative, depth: fixed, plainPhotoLong: 8064).depth, .leave)
        // stesso caso, ma fuori dagli intervalli lo zoom è permesso: le distanze si sospendono e lo zoom è pieno
        let suspended = PhoneZoom.plan(fit: 3.54, limits: noNative, depth: .init(ranges: [1...1], outside: true), plainPhotoLong: 8064)
        XCTAssertEqual(suspended.depth, .suspended)
        XCTAssertEqual(suspended.zoom, 3.54 / 1.10, accuracy: 1e-9)
        // intervalli che partono sopra lo zoom voluto
        XCTAssertEqual(PhoneZoom.plan(fit: 1.3, limits: twin, depth: .init(ranges: [2...4], outside: false)).depth, .leave)
        XCTAssertEqual(PhoneZoom.plan(fit: 1.3, limits: twin, depth: .init(ranges: [2...4], outside: true)).depth, .suspended)
        // un telefono con il sensore da 12 megapixel: le distanze non costano nulla che la fotocamera semplice darebbe
        XCTAssertEqual(PhoneZoom.plan(fit: 3.54, limits: noNative, depth: fixed, plainPhotoLong: 4032).depth, .kept)
    }

    func testLaGrandezzaDellaFotografia() {
        let sizes = [4032.0, 5712, 8064]
        // 24 mm senza zoom: bastano i 12 megapixel
        XCTAssertEqual(PhoneZoom.photoLong(options: sizes, zoom: 1, residual: 1, natives: [2]), 4032)
        // 35 mm a 1,33×: i pixel sommati ingranditi non bastano, si passa a 24
        XCTAssertEqual(PhoneZoom.photoLong(options: sizes, zoom: 1.33, residual: 1.1, natives: [2]), 5712)
        // 50 mm al 2× nativo: il sensore dà 12 megapixel veri
        XCTAssertEqual(PhoneZoom.photoLong(options: sizes, zoom: 2, residual: 1.04, natives: [2]), 4032)
        // 85 mm: più grande non porterebbe un pixel vero in più
        XCTAssertEqual(PhoneZoom.photoLong(options: sizes, zoom: 3.2, residual: 1.1, natives: [2]), 4032)
        // zoom bloccato dalle distanze e molto da ritagliare: la più grande che c'è
        XCTAssertEqual(PhoneZoom.photoLong(options: sizes, zoom: 1, residual: 2.2, natives: [2]), 8064)
        XCTAssertEqual(PhoneZoom.photoLong(options: [4032], zoom: 1, residual: 2.2, natives: []), 4032)
        XCTAssertNil(PhoneZoom.photoLong(options: [], zoom: 1, residual: 1, natives: []))
    }
}
