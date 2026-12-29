#if DEBUG
import SwiftUI

// La prova di quello che l'app lascia fuori da sé: il contapose del widget e il tagliando del laboratorio.
extension Selftest {
    static func showcase(_ state: AppState, check: (Bool, @autoclosure () -> String) -> Void) async {
        let start = state.camera
        var styles = Set<String>(), plates = Set<String>()
        for cam in state.catalog.cameras {
            state.select(camera: cam)
            let v = state.showcase()
            styles.insert(v.conta.rawValue)
            plates.insert(v.calotta.rawValue)
            check(!v.macchina.isEmpty && !v.modello.isEmpty && v.modello.count <= v.macchina.count,
                  "vetrina \(cam.id): nome «\(v.macchina)», modello «\(v.modello)»")
            check(v.pose == state.roll.frames && v.scattate == state.roll.exposed && v.pose > 0,
                  "vetrina \(cam.id): \(v.scattate) su \(v.pose), il rullino dice \(state.roll.exposed) su \(state.roll.frames)")
            check(v.iso == state.roll.ei && !v.pellicola.isEmpty && !v.marca.isEmpty && v.spinta == (state.roll.ei != state.film.iso),
                  "vetrina \(cam.id): etichetta «\(v.marca)» «\(v.pellicola)» \(v.iso)")
            // la finestrella rossa conta in avanti, le istantanee alla rovescia
            if Skin.of(cam).redWindow { check(v.conta == .semplice, "vetrina \(cam.id): finestrella rossa che conta \(v.conta)") }
            else if cam.counterStyle == .countdown { check(v.conta == .rovescia, "vetrina \(cam.id): non conta alla rovescia") }
            // il numero sotto l'indice, a rullino nuovo, a metà, alla fine e oltre
            for n in [0, 1, v.pose - 1, v.pose, v.pose + 3] {
                var w = v
                w.scattate = n
                let expected = v.conta == .rovescia ? max(0, v.pose - n) : min(n, v.pose)
                check(w.numero == expected && w.finito == (n >= v.pose), "vetrina \(cam.id): a \(n) scatti segna \(w.numero)")
                check(!w.conteggio.isEmpty && !w.conteggio.contains("%") && !w.frazione.contains("%"),
                      "vetrina \(cam.id): a \(n) scatti dice «\(w.conteggio)» «\(w.frazione)»")
            }
            // con una sola posa il verbo è al singolare
            var one = v
            one.scattate = v.conta == .rovescia ? v.pose - 1 : 1
            if !one.finito {
                check(one.conteggio.hasPrefix("1 ") && !one.conteggio.hasPrefix(Lingua.english ? "1 SHOTS" : (v.conta == .rovescia ? "1 RIMASTE" : "1 SCATTATE")),
                      "vetrina \(cam.id): «\(one.conteggio)»")
            }
            let back = (try? JSONEncoder().encode(v)).flatMap { try? JSONDecoder().decode(Vetrina.self, from: $0) }
            check(back == v, "vetrina \(cam.id): riletta non è più la stessa")
        }
        state.select(camera: start)
        check(styles == ["partenza", "semplice", "rovescia"], "vetrina: i contapose sono \(styles.sorted())")
        check(plates.count == 5, "vetrina: le calotte sono \(plates.sorted())")

        // quello che ha lasciato una versione più vecchia si legge ancora
        let old = try? JSONDecoder().decode(Vetrina.self, from: Data("{\"macchina\":\"A\",\"marca\":\"B\",\"pellicola\":\"C\",\"iso\":400,\"scattate\":3,\"pose\":36}".utf8))
        check(old?.numero == 3 && old?.conta == .partenza && old?.ritiro == nil && old?.riavvolge == true, "vetrina: una vetrina vecchia non si legge")
        check((try? JSONDecoder().decode(Vetrina.self, from: Data("{\"macchina\":\"A\"}".utf8))) == nil, "vetrina: si legge anche una vetrina senza rullino")

        // il laboratorio: senza attesa non c'è ritiro; con l'attesa, il primo che manca
        let lab = state.settings.lab
        state.settings.lab = false
        check(state.showcase().ritiro == nil, "vetrina: ritiro senza laboratorio")
        state.settings.lab = true
        let due = state.library.rolls.filter { $0.labDelivered != true }.compactMap(\.labReadyAt).min()
        check(state.showcase().ritiro == due, "vetrina: il ritiro non è il primo che manca")
        state.settings.lab = lab

        // la busta ha sempre lo stesso numero, di quattro cifre
        for film in ["hp5", "portra400", "gold200"] {
            let roll = Roll(filmID: film, cameraID: state.camera.id, formatID: "135", frames: 36, ei: 400)
            check((1000...9999).contains(roll.ticket) && roll.ticket == roll.ticket, "vetrina: busta numero \(roll.ticket)")
            let again = (try? JSONEncoder().encode(roll)).flatMap { try? JSONDecoder().decode(Roll.self, from: $0) }
            check(again?.ticket == roll.ticket, "vetrina: la busta cambia numero se il rullino si rilegge")
        }

        // le due tavole delle parole hanno le stesse frasi, e nessuna è rimasta senza
        func table(_ code: String) -> [String: String] {
            guard let path = Bundle.main.path(forResource: code, ofType: "lproj"),
                  let all = NSDictionary(contentsOfFile: path + "/Localizable.strings") as? [String: String] else { return [:] }
            return all
        }
        let it = table("it"), en = table("en")
        check(!it.isEmpty && Set(it.keys) == Set(en.keys), "vetrina: frasi solo in una lingua \(Set(it.keys).symmetricDifference(Set(en.keys)).sorted())")
        check(it.allSatisfy { $0.key == $0.value }, "vetrina: frasi italiane cambiate nella tavola")
        for (key, value) in en {
            let holes = { (s: String) in s.components(separatedBy: "%").count }
            check(holes(key) == holes(value), "vetrina: «\(key)» in inglese ha altri segnaposto")
        }
        _ = Vetrina.esempio.conteggio
        check(Parole.mancanti.isEmpty, "vetrina: frasi senza tavola \(Parole.mancanti.sorted())")
    }
}
#endif
