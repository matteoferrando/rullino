#if DEBUG
import SwiftUI

// La prova delle cose che servono a capirsi: quanto resta in vista un avviso, e i suggerimenti detti poche volte.
extension Selftest {
    static func usability(_ state: AppState, check: (Bool, @autoclosure () -> String) -> Void) {
        // un avviso corto resta il minimo, uno lungo il tempo di leggerlo, nessuno più di nove secondi
        let short = NoticeStrip.seconds(for: "Salvata in Foto")
        let long = NoticeStrip.seconds(for: "Doppia esposizione: i prossimi due scatti finiscono sullo stesso fotogramma.\nChiudi di uno stop ciascuno, o verrà troppo chiara.")
        check(short == 3.2, "avviso corto: \(short) s")
        check(long > 5 && long <= 9, "avviso lungo: \(long) s")
        check(NoticeStrip.seconds(for: String(repeating: "parola ", count: 80)) == 9, "un avviso lunghissimo resta oltre i nove secondi")

        // un suggerimento si dà le volte che si è detto, poi basta; nelle prove tace
        let key = "prova." + UUID().uuidString
        let muted = LabDesk.muted
        LabDesk.muted = false
        let said = (0..<4).map { _ in Hint.due(key, times: 2) }
        LabDesk.muted = true
        let silent = Hint.due(key + ".muto", times: 2)
        LabDesk.muted = muted
        UserDefaults.standard.removeObject(forKey: "suggerimento." + key)
        check(said == [true, true, false, false], "suggerimento detto \(said)")
        check(!silent, "un suggerimento detto durante le prove")

        // i testi da leggere crescono col testo del telefono fino a un terzo in più, e non rimpiccioliscono mai
        check(Reading.scale(for: 0.8) == 1, "testo piccolo: scala \(Reading.scale(for: 0.8))")
        check(Reading.scale(for: 1.2) == 1.2, "testo grande: scala \(Reading.scale(for: 1.2))")
        check(Reading.scale(for: 3.1) == Reading.most, "testo enorme: scala \(Reading.scale(for: 3.1))")
        let sized = Reading.sized(13)
        check(sized >= 13 && sized <= 13 * Reading.most + 0.5 && (sized * 2).rounded() == sized * 2, "corpo 13 portato a \(sized)")
    }
}
#endif
