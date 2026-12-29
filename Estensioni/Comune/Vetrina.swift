import Foundation
import SwiftUI

/// Le parole di widget e ricevuta nella lingua dell'app: italiano a chi ha il telefono in italiano, inglese a tutti gli altri.
/// È la stessa regola di `Lingua`, che qui non c'è: le estensioni non compilano la cartella dell'app.
enum Parole {
    static let inglese: Bool = {
        #if DEBUG
        if let forced = ProcessInfo.processInfo.environment["RULLINO_LANG"] { return forced != "it" }
        #endif
        return !(Locale.preferredLanguages.first ?? "it").lowercased().hasPrefix("it")
    }()

    private static let tavola: Bundle = {
        guard let path = Bundle.main.path(forResource: inglese ? "en" : "it", ofType: "lproj"), let found = Bundle(path: path) else { return .main }
        return found
    }()

    #if DEBUG
    /// Le frasi chieste che nella tavola non ci sono: le prove le elencano.
    static var mancanti = Set<String>()
    #endif

    static func dette(_ frase: String) -> String {
        let trovata = tavola.localizedString(forKey: frase, value: "\u{1}", table: nil)
        guard trovata != "\u{1}" else {
            #if DEBUG
            mancanti.insert(frase)
            #endif
            return frase
        }
        return trovata
    }

    static func dette(_ frase: String, _ valori: CVarArg...) -> String { String(format: dette(frase), arguments: valori) }
}

/// Un colore che si può mettere da parte e rileggere.
struct Tinta: Codable, Equatable {
    var r: Double
    var g: Double
    var b: Double

    init(_ r: Double, _ g: Double, _ b: Double) { self.r = r; self.g = g; self.b = b }

    var colore: Color { Color(red: r, green: g, blue: b) }
    var chiara: Bool { 0.299 * r + 0.587 * g + 0.114 * b > 0.55 }
    func scurita(_ quanto: Double) -> Tinta { Tinta(r * quanto, g * quanto, b * quanto) }
}

/// Quello che l'app lascia in vista fuori da sé: il rullino che c'è in macchina, per il widget del contapose.
/// Sono solo nomi e numeri: nessuna fotografia esce dall'app.
struct Vetrina: Codable, Equatable {
    /// Come conta quella macchina: da «S», da zero, o alla rovescia come le istantanee.
    enum Conta: String, Codable { case partenza, semplice, rovescia }
    /// Di che cosa è fatta la calotta.
    enum Calotta: String, Codable { case cromo, vernice, plastica, legno, cartone }

    var macchina: String
    /// Il nome senza la marca, per dove quello intero non ci sta.
    var modello = ""
    /// È un caricatore 135: finito il rullino, va riavvolto.
    var riavvolge = true
    /// La riga piccola dell'etichetta (la marca, o il tipo di pellicola con i nomi descrittivi).
    var marca: String
    var pellicola: String
    var iso: Int
    /// La sensibilità impostata non è quella della scatola.
    var spinta = false
    var scattate: Int
    var pose: Int
    var conta = Conta.partenza
    var calotta = Calotta.cromo
    var fondo = Tinta(0.80, 0.80, 0.80)
    var scritta = Tinta(0.16, 0.16, 0.16)
    /// Il dorso: di che colore, e se è similpelle.
    var dorso = Tinta(0.072, 0.070, 0.066)
    var pelle = true
    var etichetta = Tinta(0.90, 0.66, 0.22)
    var testo = Tinta(0.11, 0.10, 0.09)
    var accento = Tinta(0.66, 0.19, 0.11)
    var suAccento = Tinta(1, 1, 1)
    /// Il prossimo ritiro dal laboratorio, se c'è un rullino in attesa.
    var ritiro: Date?

    enum CodingKeys: String, CodingKey {
        case macchina, modello, riavvolge, marca, pellicola, iso, spinta, scattate, pose, conta, calotta, fondo, scritta, dorso, pelle
        case etichetta, testo, accento, suAccento, ritiro
    }

    var finito: Bool { scattate >= pose }
    /// Il numero sotto l'indice del contapose.
    var numero: Int { conta == .rovescia ? max(0, pose - scattate) : min(scattate, pose) }

    static let gruppo = "group.app.rullino.pellicola"
    static let widget = "app.rullino.pellicola.comandi.contapose"
    private static let chiave = "vetrina"

    /// Quello che si vede finché l'app non ha lasciato niente, e nella galleria dei widget.
    static let esempio = Vetrina(macchina: "RULLINO", marca: Parole.dette("NEGATIVO COLORE"), pellicola: Parole.dette("Colore 400"),
                                 iso: 400, scattate: 13, pose: 36)

    static func leggi() -> Vetrina? {
        guard let data = UserDefaults(suiteName: gruppo)?.data(forKey: chiave) else { return nil }
        return try? JSONDecoder().decode(Vetrina.self, from: data)
    }

    func lascia() {
        guard let data = try? JSONEncoder().encode(self) else { return }
        UserDefaults(suiteName: Vetrina.gruppo)?.set(data, forKey: Vetrina.chiave)
    }
}

extension Vetrina {
    /// Quello che ha lasciato una versione più vecchia dell'app si legge lo stesso: ciò che manca resta com'è di fabbrica.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(macchina: try c.decode(String.self, forKey: .macchina), marca: try c.decode(String.self, forKey: .marca),
                  pellicola: try c.decode(String.self, forKey: .pellicola), iso: try c.decode(Int.self, forKey: .iso),
                  scattate: try c.decode(Int.self, forKey: .scattate), pose: try c.decode(Int.self, forKey: .pose))
        func se<T: Decodable>(_ chiave: CodingKeys, _ dove: WritableKeyPath<Vetrina, T>) {
            if let valore = try? c.decodeIfPresent(T.self, forKey: chiave) { self[keyPath: dove] = valore }
        }
        se(.modello, \.modello); se(.riavvolge, \.riavvolge); se(.spinta, \.spinta); se(.conta, \.conta); se(.calotta, \.calotta)
        se(.fondo, \.fondo); se(.scritta, \.scritta); se(.dorso, \.dorso); se(.pelle, \.pelle); se(.etichetta, \.etichetta)
        se(.testo, \.testo); se(.accento, \.accento); se(.suAccento, \.suAccento)
        ritiro = try? c.decodeIfPresent(Date.self, forKey: .ritiro)
    }
}

/// La ricevuta del laboratorio: quello che c'è scritto sul tagliando mentre il rullino è via.
struct Ricevuta: Codable, Hashable {
    var busta: Int
    var pellicola: String
    var pose: Int
    var consegna: Date
    var ritiro: Date
}

#if canImport(ActivityKit) && !targetEnvironment(macCatalyst)
import ActivityKit

/// L'attesa del laboratorio come attività in corso: il tagliando resta sulla schermata di blocco fino all'ora del ritiro.
struct AttesaLaboratorio: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var ritiro: Date
    }

    /// Il rullino che è via.
    var rullino: String
    var busta: Int
    var pellicola: String
    var pose: Int
    var consegna: Date

    func ricevuta(_ stato: ContentState) -> Ricevuta {
        Ricevuta(busta: busta, pellicola: pellicola, pose: pose, consegna: consegna, ritiro: stato.ritiro)
    }
}
#endif
