import XCTest
@testable import RullinoCore

/// I tempi veri: che cosa si chiede al telefono per esporre davvero per il tempo scelto.
final class TempiTests: XCTestCase {
    /// Un obiettivo come quello principale di un telefono: da 1/50000 a 1 secondo, da 50 a 6400 ISO.
    private func plan(_ wanted: Double, now t: Double, iso: Double, offset: Double = 0) -> TrueShutter.Plan? {
        TrueShutter.plan(wanted: wanted, nowDuration: t, nowISO: iso, offset: offset,
                         minDuration: 1.0 / 50000, maxDuration: 1, minISO: 50, maxISO: 6400)
    }

    func testIlTempoChiestoSiPareggiaConLaSensibilita() throws {
        // il telefono stava a 1/120 e 200 ISO: a 1/500 servono circa 833 ISO, a 1/30 ne bastano 50
        let fast = try XCTUnwrap(plan(1.0 / 500, now: 1.0 / 120, iso: 200))
        XCTAssertEqual(fast.duration, 1.0 / 500, accuracy: 1e-9)
        XCTAssertEqual(fast.iso, 200 * 500 / 120, accuracy: 0.01)
        XCTAssertEqual(fast.lift, 0)
        XCTAssertFalse(fast.bent)
        let slow = try XCTUnwrap(plan(1.0 / 30, now: 1.0 / 120, iso: 200))
        XCTAssertEqual(slow.duration, 1.0 / 30, accuracy: 1e-9)
        XCTAssertEqual(slow.iso, 50, accuracy: 0.01)
        XCTAssertEqual(slow.lift, 0)
        // la luce raccolta è sempre la stessa
        for p in [fast, slow] { XCTAssertEqual(p.duration * p.iso, 200.0 / 120, accuracy: 1e-6) }
    }

    func testTroppaLuceIlTempoSiAccorcia() throws {
        // pieno sole: 1/2000 a 50 ISO. A 1/15 la sensibilità non scende più: il tempo resta quello che non brucia
        let p = try XCTUnwrap(plan(1.0 / 15, now: 1.0 / 2000, iso: 50))
        XCTAssertEqual(p.iso, 50)
        XCTAssertEqual(p.duration, 1.0 / 2000, accuracy: 1e-9)
        XCTAssertEqual(p.lift, 0)
        XCTAssertTrue(p.bent)
    }

    func testPocaLuceRecuperaIlLaboratorioFinDoveSiPuo() throws {
        // interno: 1/30 a 1600 ISO. A 1/250 servirebbero 13333 ISO: ne mancano poco più di uno stop
        let near = try XCTUnwrap(plan(1.0 / 250, now: 1.0 / 30, iso: 1600))
        XCTAssertEqual(near.iso, 6400)
        XCTAssertEqual(near.duration, 1.0 / 250, accuracy: 1e-9)
        XCTAssertEqual(near.lift, log2(13333.333 / 6400), accuracy: 0.01)
        XCTAssertFalse(near.bent)
        // a 1/4000 ne mancherebbero cinque: il tempo si allunga finché ne mancano due
        let far = try XCTUnwrap(plan(1.0 / 4000, now: 1.0 / 30, iso: 1600))
        XCTAssertEqual(far.iso, 6400)
        XCTAssertEqual(far.lift, TrueShutter.reach, accuracy: 0.01)
        XCTAssertTrue(far.bent)
        XCTAssertGreaterThan(far.duration, 1.0 / 4000)
        XCTAssertLessThan(far.duration, 1.0 / 30)
    }

    func testLAutomatismoNonAncoraArrivato() throws {
        // il telefono sta ancora esponendo uno stop di troppo: la luce giusta è la metà
        let p = try XCTUnwrap(plan(1.0 / 125, now: 1.0 / 60, iso: 400, offset: 1))
        XCTAssertEqual(p.duration * p.iso, 400.0 / 60 / 2, accuracy: 1e-6)
    }

    func testITempiFuoriDaiLimitiDellObiettivo() throws {
        // 1/8000 su un obiettivo che arriva a 1/2000
        let p = try XCTUnwrap(TrueShutter.plan(wanted: 1.0 / 8000, nowDuration: 1.0 / 1000, nowISO: 100, offset: 0,
                                               minDuration: 1.0 / 2000, maxDuration: 0.5, minISO: 25, maxISO: 3200))
        XCTAssertEqual(p.duration, 1.0 / 2000, accuracy: 1e-9)
        XCTAssertTrue(p.bent)
        XCTAssertEqual(p.lift, 0)
    }

    func testNumeriSenzaSensoNienteTempiVeri() {
        XCTAssertNil(plan(1.0 / 125, now: 0, iso: 100))
        XCTAssertNil(plan(1.0 / 125, now: .nan, iso: 100))
        XCTAssertNil(plan(0, now: 1.0 / 60, iso: 100))
        XCTAssertNil(TrueShutter.plan(wanted: 0.01, nowDuration: 0.01, nowISO: 100, offset: 0, minDuration: 1, maxDuration: 0.5, minISO: 25, maxISO: 3200))
        // uno scarto non finito si ignora, non blocca lo scatto
        XCTAssertNotNil(plan(1.0 / 125, now: 1.0 / 60, iso: 100, offset: .infinity))
    }

    func testOgniTempoDelleGhiereDaUnPianoSensato() throws {
        // tutti i tempi sotto il secondo, in tre luci diverse: mai più di due stop da recuperare, mai sensibilità fuori dai limiti
        let scenes: [(Double, Double)] = [(1.0 / 3000, 50), (1.0 / 120, 100), (1.0 / 15, 3200)]
        var t = 1.0 / 8000
        while t < 1 {
            for (now, iso) in scenes {
                let p = try XCTUnwrap(plan(t, now: now, iso: iso))
                XCTAssertGreaterThanOrEqual(p.iso, 50)
                XCTAssertLessThanOrEqual(p.iso, 6400)
                XCTAssertGreaterThanOrEqual(p.lift, 0)
                XCTAssertLessThanOrEqual(p.lift, TrueShutter.reach + 0.01)
                // senza recupero la luce raccolta è quella che il telefono voleva, mai di più
                XCTAssertLessThanOrEqual(p.duration * p.iso, now * iso * 1.001)
            }
            t *= 2
        }
    }
}
