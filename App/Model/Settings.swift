import Foundation

/// Cornice aggiunta attorno alla fotografia sviluppata.
enum BorderStyle: String, Codable, CaseIterable, Identifiable {
    case none, white, film
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: return "Nessuna"
        case .white: return "Bordo bianco"
        case .film: return "Bordo pellicola"
        }
    }
}

/// Quanto tiene un rullino il laboratorio prima di restituire le fotografie.
enum LabWait: String, Codable, CaseIterable, Identifiable {
    case minutes, hour, morning
    var id: String { rawValue }
    var title: String {
        switch self {
        case .minutes: return "10 minuti"
        case .hour: return "1 ora"
        case .morning: return "Domattina"
        }
    }

    /// Come lo dice il laboratorio al banco.
    func promise() -> String {
        switch self {
        case .minutes: return tr("fra dieci minuti")
        case .hour: return tr("fra un'ora")
        case .morning: return tr("domattina alle 9")
        }
    }

    /// Quando si ritira un rullino consegnato adesso.
    func ready(from now: Date = Date()) -> Date {
        switch self {
        case .minutes: return now.addingTimeInterval(600)
        case .hour: return now.addingTimeInterval(3600)
        case .morning:
            let cal = Calendar.current
            let tomorrow = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: now)) ?? now.addingTimeInterval(86_400)
            return cal.date(bySettingHour: 9, minute: 0, second: 0, of: tomorrow) ?? tomorrow
        }
    }
}

/// Preferenze dell'app, salvate tra un avvio e l'altro.
struct Settings: Codable, Equatable {
    /// Copia ogni fotografia sviluppata nel rullino di Foto.
    var saveToPhotos = false
    var border: BorderStyle = .none
    /// Stampa la data sulle fotocamere che hanno il dorso datario.
    var dateStamp = false
    /// true = nel mirino si vede già la resa della pellicola; false = mirino ottico, la resa si scopre dopo.
    var filmPreview = true
    /// Le fotografie compaiono in galleria solo quando il rullino è finito.
    var developWhenFinished = false
    /// Mirini a pozzetto e vetri smerigliati mostrano l'immagine specchiata, come nella realtà.
    var mirrorFinder = false
    /// Infiltrazioni di luce sulle fotocamere che ne soffrono.
    var lightLeaks = true
    var haptics = true
    /// Otturatore, leva, motore e ghiere si fanno sentire.
    var sounds = true
    /// Sulle fotocamere a leva la pellicola va fatta avanzare a mano dopo ogni scatto.
    var manualWind = true
    /// Programma e priorità anche sulle fotocamere che in origine erano solo manuali.
    var allModes = false
    /// Il rullino finito va al laboratorio e le fotografie tornano dopo un'attesa.
    var lab = false
    var labWait: LabWait = .hour
    /// I negativi restano in archivio: le fotografie si possono ristampare.
    var keepNegatives = true
    /// Lo sfondo si sfoca secondo il diaframma, la focale e il formato.
    var lensBlur = true
    /// Dove il telefono ha il LiDAR, lo sfocato usa le distanze misurate.
    var measuredBlur = true
    /// Le fotografie sviluppate vengono copiate nella cartella iCloud dell'app.
    var cloudBackup = true
    /// Il corredo si mostra senza marche: tipo, anno e dati tecnici.
    var plainNames = false
    /// Sulle macchine senza autofocus il fuoco si mette a mano, sulla ghiera delle distanze.
    var manualFocus = false
    /// Sotto il secondo il telefono espone davvero per il tempo scelto sulla ghiera: il mosso è quello vero.
    var trueShutter = false
    /// La pellicola riceve anche la luce che il telefono schiaccia sotto il bianco (la mappa delle alte luci dello scatto).
    var latitude = false
    /// A telefono coricato i comandi si ridispongono attorno al mirino largo.
    var wideBody = true
    /// Dove c'è il tasto Controllo fotocamera, ci si girano le ghiere della macchina.
    var controlRings = true
    /// Riavvolgere, caricare e sviluppare si vedono fare: una figura di un paio di secondi, che un tocco salta.
    var rites = true

    init() {}

    /// Legge anche le preferenze salvate da una versione precedente: ciò che manca resta al valore di fabbrica.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func flag(_ key: CodingKeys, _ path: WritableKeyPath<Settings, Bool>) {
            if let v = try? c.decodeIfPresent(Bool.self, forKey: key) { self[keyPath: path] = v }
        }
        flag(.saveToPhotos, \.saveToPhotos)
        flag(.dateStamp, \.dateStamp)
        flag(.filmPreview, \.filmPreview)
        flag(.developWhenFinished, \.developWhenFinished)
        flag(.mirrorFinder, \.mirrorFinder)
        flag(.lightLeaks, \.lightLeaks)
        flag(.haptics, \.haptics)
        flag(.sounds, \.sounds)
        flag(.manualWind, \.manualWind)
        flag(.allModes, \.allModes)
        flag(.lab, \.lab)
        flag(.keepNegatives, \.keepNegatives)
        flag(.lensBlur, \.lensBlur)
        flag(.measuredBlur, \.measuredBlur)
        flag(.cloudBackup, \.cloudBackup)
        flag(.plainNames, \.plainNames)
        flag(.manualFocus, \.manualFocus)
        flag(.trueShutter, \.trueShutter)
        flag(.latitude, \.latitude)
        flag(.wideBody, \.wideBody)
        flag(.controlRings, \.controlRings)
        flag(.rites, \.rites)
        if let w = try? c.decodeIfPresent(LabWait.self, forKey: .labWait) { labWait = w }
        if let b = try? c.decodeIfPresent(BorderStyle.self, forKey: .border) { border = b }
    }

    private static let key = "impostazioni.v1"

    static func load() -> Settings {
        guard let data = UserDefaults.standard.data(forKey: key),
              let s = try? JSONDecoder().decode(Settings.self, from: data) else { return Settings() }
        return s
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) { UserDefaults.standard.set(data, forKey: Self.key) }
    }
}
