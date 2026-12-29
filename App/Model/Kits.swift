import Foundation

/// Un corredo: macchina, ottica, pellicola, filtri e sviluppo già scelti insieme.
struct Kit: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var note: String
    var cameraID: String
    var lensID: String?
    var filmID: String
    var formatID: String?
    var filterIDs: [String] = []
    var development: Development?
    var ei: Int?
    var builtin = false
}

enum Kits {
    private static func push(_ n: Int, developer: String? = nil) -> Development {
        var d = Development()
        d.n = n
        d.developerID = developer
        return d
    }

    /// I corredi pronti: sei modi diversi di cominciare.
    static let builtin: [Kit] = [
        Kit(id: "reportage", name: "Reportage anni '70", note: "Reflex meccanica, cinquanta millimetri, bianco e nero tirato di uno stop.",
            cameraID: "nikon-f", lensID: "nikkor-h-50-2", filmID: "trix400", development: push(1, developer: "d76"), ei: 800, builtin: true),
        Kit(id: "strada", name: "Per strada", note: "Telemetro silenzioso e un trentacinque: si scatta senza farsi notare.",
            cameraID: "leica-m6", lensID: "summicron-35-2-v4", filmID: "hp5", builtin: true),
        Kit(id: "vacanze", name: "Vacanze anni '90", note: "Compatta in tasca, flash, negativo colore caldo: le foto dell'album di famiglia.",
            cameraID: "olympus-mju-ii", filmID: "gold200", builtin: true),
        Kit(id: "ritratto", name: "Ritratto in studio", note: "Medio formato a pozzetto, tele corto e una pellicola che ama la pelle.",
            cameraID: "hasselblad-500cm", lensID: "sonnar-150-4-c", filmID: "portra400", formatID: "66", builtin: true),
        Kit(id: "paesaggio", name: "Paesaggio in diapositiva", note: "Sei per sette, grandangolo, polarizzatore e colori saturi.",
            cameraID: "pentax-67", lensID: "smc-pentax-67-55-4", filmID: "velvia50", formatID: "67", filterIDs: ["pl"], builtin: true),
        Kit(id: "istantanea", name: "Istantanea", note: "Premi, esce la fotografia: si guarda mentre compare.",
            cameraID: "polaroid-sx-70", filmID: "polsx70", builtin: true),
        Kit(id: "notte", name: "Notte al neon", note: "Pellicola da cinema per la luce artificiale, ottica luminosa, aloni rossi attorno alle luci.",
            cameraID: "canon-a-1", lensID: "canon-fd-50-1.4-ssc", filmID: "cs800t", builtin: true),
        Kit(id: "festa", name: "Festa", note: "Usa e getta di cartone col suo flash: niente da regolare.",
            cameraID: "kodak-funsaver", filmID: "max800", builtin: true),
    ].filter { Catalog.shared.camera($0.cameraID) != nil && Films.get($0.filmID) != nil }

    private static let key = "corredi.v1"

    static func loadCustom() -> [Kit] {
        guard let data = UserDefaults.standard.data(forKey: key), let list = try? JSONDecoder().decode([Kit].self, from: data) else { return [] }
        return list
    }

    static func saveCustom(_ kits: [Kit]) {
        if let data = try? JSONEncoder().encode(kits) { UserDefaults.standard.set(data, forKey: key) }
    }
}
