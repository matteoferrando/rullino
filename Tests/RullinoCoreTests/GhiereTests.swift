import XCTest
@testable import RullinoCore

/// Le ghiere sul Controllo fotocamera: la tacca più vicina, e chi ha mosso per ultimo.
final class GhiereTests: XCTestCase {
    func testLaTaccaPiuVicina() {
        let apertures = [1.4, 2, 2.8, 4, 5.6, 8, 11, 16]
        XCTAssertEqual(ControlRings.index(of: 5.6, in: apertures, kind: .aperture), 4)
        // fra due diaframmi conta la distanza in stop, non in numeri: 3,5 sta più vicino a 4 che a 2,8
        XCTAssertEqual(ControlRings.index(of: 3.5, in: apertures, kind: .aperture), 3)
        XCTAssertEqual(ControlRings.index(of: 22, in: apertures, kind: .aperture), 7)

        let shutters = [1.0 / 1000, 1.0 / 500, 1.0 / 250, 1.0 / 125, 1.0 / 60, 1, 4000]
        XCTAssertEqual(ControlRings.index(of: 1.0 / 125, in: shutters, kind: .shutter), 3)
        XCTAssertEqual(ControlRings.index(of: 1.0 / 100, in: shutters, kind: .shutter), 3)
        // la posa B è una tacca come le altre
        XCTAssertEqual(ControlRings.index(of: 4000, in: shutters, kind: .shutter), 6)

        // le distanze si confrontano in diottrie: 20 metri sono quasi infinito, non «vicino a 5»
        let distances = [0.45, 0.6, 1, 2, 5, Double.infinity]
        XCTAssertEqual(ControlRings.index(of: .infinity, in: distances, kind: .focus), 5)
        XCTAssertEqual(ControlRings.index(of: 20, in: distances, kind: .focus), 5)
        XCTAssertEqual(ControlRings.index(of: 0.5, in: distances, kind: .focus), 0)

        XCTAssertEqual(ControlRings.index(of: 0, in: ControlRings.compensations, kind: .compensation), 4)
        XCTAssertEqual(ControlRings.index(of: 50, in: [35, 50, 70], kind: .focal), 1)
        XCTAssertEqual(ControlRings.index(of: 5.6, in: [], kind: .aperture), 0)
    }

    func testLeCorrezioniComeSonoIncise() {
        XCTAssertEqual(ControlRings.compensations.map { ControlRings.label(compensation: $0) },
                       ["−2", "−1½", "−1", "−½", "0", "+½", "+1", "+1½", "+2"])
    }

    func testLaStessaGhieraConUnAltraTacca() {
        let a = ControlRing(kind: .aperture, title: "Diaframma", symbol: "camera.aperture", values: [2, 2.8, 4], labels: ["f/2", "f/2,8", "f/4"], selected: 0)
        var b = a
        b.selected = 2
        XCTAssertTrue(a.sameDial(as: b))
        XCTAssertNotEqual(a, b)
        let shorter = ControlRing(kind: .aperture, title: "Diaframma", symbol: "camera.aperture", values: [2.8, 4], labels: ["f/2,8", "f/4"], selected: 0)
        XCTAssertFalse(a.sameDial(as: shorter))
        let english = ControlRing(kind: .aperture, title: "Aperture", symbol: "camera.aperture", values: [2, 2.8, 4], labels: ["f/2", "f/2.8", "f/4"], selected: 0)
        XCTAssertFalse(a.sameDial(as: english))
    }

    func testLAppNonRiportaIndietroUnaGhieraCheIlDitoStaGirando() {
        var ledger = ControlLedger()
        // a riposo: l'app ha cambiato diaframma sullo schermo, il tasto la segue
        XCTAssertEqual(ledger.correction(.aperture, wanted: 3, shown: 2), 3)
        XCTAssertNil(ledger.correction(.aperture, wanted: 3, shown: 3))

        // il dito passa per 4, 5 e 6: finché l'app non ha dato conto dell'ultima mossa non si scrive niente
        ledger.moved(.aperture, to: 4)
        ledger.moved(.aperture, to: 5)
        ledger.moved(.aperture, to: 6)
        XCTAssertTrue(ledger.isBusy(.aperture))
        XCTAssertNil(ledger.correction(.aperture, wanted: 4, shown: 6))
        ledger.answered(.aperture, index: 4)
        XCTAssertNil(ledger.correction(.aperture, wanted: 4, shown: 6))
        ledger.answered(.aperture, index: 5)
        XCTAssertNil(ledger.correction(.aperture, wanted: 5, shown: 6))
        ledger.answered(.aperture, index: 6)
        XCTAssertFalse(ledger.isBusy(.aperture))
        XCTAssertNil(ledger.correction(.aperture, wanted: 6, shown: 6))

        // le altre ghiere non c'entrano
        ledger.moved(.shutter, to: 1)
        XCTAssertEqual(ledger.correction(.aperture, wanted: 2, shown: 6), 2)
        XCTAssertNil(ledger.correction(.shutter, wanted: 0, shown: 1))
    }

    func testSeLaMacchinaNonPuoIlTastoTornaDoveStaLei() {
        var ledger = ControlLedger()
        // il dito chiede la tacca 0, ma a questa focale lo zoom non apre tanto: la macchina resta sulla 1
        ledger.moved(.aperture, to: 0)
        ledger.answered(.aperture, index: 0)
        XCTAssertEqual(ledger.correction(.aperture, wanted: 1, shown: 0), 1)
    }

    func testUnaRispostaSaltataNonBloccaIlTasto() {
        var ledger = ControlLedger()
        ledger.moved(.focus, to: 2)
        ledger.moved(.focus, to: 3)
        // arriva solo la risposta all'ultima: quelle prima sono superate
        ledger.answered(.focus, index: 3)
        XCTAssertFalse(ledger.isBusy(.focus))
        // una risposta a una mossa mai fatta non cambia niente
        ledger.answered(.focus, index: 9)
        XCTAssertFalse(ledger.isBusy(.focus))
        // rifatte le ghiere, quello che era in viaggio non conta più
        ledger.moved(.focal, to: 1)
        ledger.forget()
        XCTAssertEqual(ledger.correction(.focal, wanted: 0, shown: 1), 0)
    }
}
