import XCTest
@testable import RullinoCore

/// Il catalogo: tutto ciò che un refuso in un file JSON romperebbe in silenzio.
final class CatalogoTests: XCTestCase {
    let catalog = Catalog.shared

    func testIlCatalogoÈCoerente() {
        let problems = catalog.problems()
        XCTAssertTrue(problems.isEmpty, "\n" + problems.joined(separator: "\n"))
    }

    func testNonSiÈPersoNiente() {
        XCTAssertGreaterThanOrEqual(catalog.cameras.count, 155)
        XCTAssertGreaterThanOrEqual(catalog.lenses.count, 328)
        XCTAssertGreaterThanOrEqual(Films.all.count, 96)
        XCTAssertGreaterThanOrEqual(Filters.all.count, 36)
        XCTAssertGreaterThanOrEqual(Developers.all.count, 18)
    }

    func testOgniMacchinaPuòScattare() {
        for camera in catalog.cameras {
            guard let lens = catalog.defaultLens(for: camera) else { XCTFail("\(camera.id): senza ottica"); continue }
            let film = catalog.defaultFilm(for: camera)
            XCTAssertTrue(film.types.contains(camera.filmType), "\(camera.id): la pellicola di partenza non entra")
            XCTAssertFalse(Exposure.shutters(for: camera).isEmpty, camera.id)
            XCTAssertFalse(Exposure.apertures(for: lens).isEmpty, lens.id)
            for id in camera.formats {
                XCTAssertGreaterThan(catalog.frames(for: camera, format: Formats.get(id)), 0, "\(camera.id) · \(id)")
            }
        }
    }

    func testOgniPellicolaHaIlSuoBagnoOSiSviluppaDaSola() {
        for film in Films.all {
            let options = Developers.options(for: film)
            if let standard = Developers.standard(for: film) {
                XCTAssertEqual(options.first, standard, "\(film.id): il bagno di norma deve essere il primo")
                XCTAssertNotNil(Developers.minutes(film: film, development: Development()), film.id)
            } else {
                XCTAssertTrue(options.isEmpty, film.id)
            }
        }
    }

    /// Scrivere il catalogo e rileggerlo deve dare esattamente le stesse rese.
    func testIFileSiRileggonoIdentici() throws {
        let films = CatalogData.films(CatalogData.objects(Data(CatalogData.filmsJSON(Films.all).utf8), name: "films"))
        XCTAssertEqual(films.count, Films.all.count)
        for (a, b) in zip(films, Films.all) {
            XCTAssertEqual(a.id, b.id)
            XCTAssertEqual(a.look, b.look, "resa di \(b.id)")
            XCTAssertEqual([a.brand, a.name, a.process, a.blurb], [b.brand, b.name, b.process, b.blurb], b.id)
            XCTAssertEqual(a.types, b.types, b.id)
            XCTAssertEqual(a.iso, b.iso, b.id)
            XCTAssertEqual(a.discontinued, b.discontinued, b.id)
        }
        let filters = CatalogData.filters(CatalogData.objects(Data(CatalogData.filtersJSON(Filters.all).utf8), name: "filters"))
        XCTAssertEqual(filters.count, Filters.all.count)
        for (a, b) in zip(filters, Filters.all) {
            XCTAssertEqual(a.id, b.id)
            XCTAssertEqual(a.rgb, b.rgb, b.id); XCTAssertEqual(a.grad, b.grad, b.id)
            XCTAssertEqual([a.mist, a.corner, a.veil, a.polar], [b.mist, b.corner, b.veil, b.polar], b.id)
            XCTAssertEqual(a.stops, b.stops, b.id); XCTAssertEqual(a.star, b.star, b.id); XCTAssertEqual(a.infrared, b.infrared, b.id)
        }
        let devs = CatalogData.developers(CatalogData.objects(Data(CatalogData.developersJSON(Developers.all).utf8), name: "developers"))
        XCTAssertEqual(devs.count, Developers.all.count)
        for (a, b) in zip(devs, Developers.all) {
            XCTAssertEqual(a.id, b.id)
            XCTAssertEqual([a.grain, a.grainSize, a.acutance], [b.grain, b.grainSize, b.acutance], b.id)
            XCTAssertEqual([a.minutes, a.celsius, a.contrast, a.speed, a.compensating, a.fog], [b.minutes, b.celsius, b.contrast, b.speed, b.compensating, b.fog], b.id)
            XCTAssertEqual(a.stain, b.stain, b.id); XCTAssertEqual(a.fixedTime, b.fixedTime, b.id); XCTAssertEqual(a.family, b.family, b.id)
        }
    }

    /// I tre file restano nella bella copia che scrive `rullino-render --catalog-export App/Core/Resources`.
    func testIFileSonoInBellaCopia() throws {
        let pairs = [("films", CatalogData.filmsJSON(Films.all)), ("filters", CatalogData.filtersJSON(Filters.all)),
                     ("developers", CatalogData.developersJSON(Developers.all))]
        for (name, canonical) in pairs {
            let url = try XCTUnwrap(Catalog.bundle.url(forResource: name, withExtension: "json"))
            let onDisk = try String(contentsOf: url, encoding: .utf8)
            XCTAssertEqual(onDisk, canonical, "\(name).json non è in bella copia: lancia «swift run rullino-render --catalog-export App/Core/Resources»")
        }
    }

    func testUnRefusoVieneSegnalato() {
        let bad = #"[{"id": "prova", "brand": "X", "name": "Y", "iso": 100, "category": "colorNegative", "types": ["135"], "process": "C‑41", "blurb": "…", "base": "negative", "look": {"contrasto": 1.2}}]"#
        var look = FilmLook()
        XCTAssertEqual(look.apply(["contrasto": 1.2]), ["contrasto"])
        XCTAssertEqual(look.apply(["contrast": 1.2, "hue": ["viola": [0, 1, 0]]]), ["hue.viola"])
        XCTAssertEqual(look.contrast, 1.2)
        XCTAssertEqual(CatalogData.objects(Data(bad.utf8), name: "prova").count, 1)
        XCTAssertNil(FilmLook.base("inesistente", iso: 100))
    }
}
