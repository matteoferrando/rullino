import Foundation
import UIKit

/// Un rullino (o un pacco di pellicole) caricato in una fotocamera.
struct Roll: Codable, Identifiable, Hashable {
    var id = UUID()
    var filmID: String
    var cameraID: String
    var formatID: String
    var frames: Int
    /// Sensibilità impostata sulla ghiera della fotocamera (può differire da quella della scatola).
    var ei: Int
    /// Scelte di camera oscura per questo rullino.
    var development = Development()
    /// 0 = fresca, 1 = scaduta da decenni.
    var expired = 0.0
    var loadedAt = Date()
    var finishedAt: Date?
    /// Pose già scattate.
    var exposed = 0
    var seed: UInt64 = .random(in: 1...UInt64.max)
    /// Consegnato al laboratorio: le fotografie si ritirano da quest'ora in poi.
    var labReadyAt: Date?
    /// Quando è stato sviluppato tutto insieme (manca se le pose sono state sviluppate una per una).
    var developedAt: Date?
    /// Le fotografie tornate dal laboratorio sono già state consegnate (e copiate in Foto, se richiesto).
    var labDelivered: Bool?

    var isFinished: Bool { exposed >= frames }
    var remaining: Int { max(0, frames - exposed) }
    /// Il numero della busta con cui il laboratorio lo ritira: sempre lo stesso per lo stesso rullino.
    var ticket: Int { Int(seed % 9000) + 1000 }
}

/// Come una zona conservata dello scatto sta dentro il fotogramma del telefono.
struct NegativeGeometry: Codable, Hashable {
    var srcW: Int
    var srcH: Int
    /// Tangente di metà campo sul lato lungo dell'obiettivo del telefono usato.
    var tanHalfLong: Double
    /// Centro e semi-estensione del fotogramma dentro la zona conservata.
    var over: [Float]
    var outW: Int
    var outH: Int
    /// Rotazione oraria, in gradi, che raddrizza l'immagine.
    var rotation: Int
    /// Zoom che il telefono aveva già applicato allo scatto (vuoto = nessuno): `tanHalfLong` è il campo che ne resta.
    var zoom: Double? = nil
}

/// Il negativo di una posa: la luce arrivata sulla pellicola, prima di ogni bagno.
/// Finché esiste, la fotografia si può sviluppare e ristampare.
struct Negative: Codable, Identifiable, Hashable {
    var id = UUID()
    var rollID: UUID
    var frame: Int
    var date: Date
    var cameraID: String
    var lensID: String
    var filmID: String
    var formatID: String
    var aperture: Double
    var shutter: Double
    /// Errore di esposizione in stop rispetto all'esposimetro.
    var delta: Double
    /// Sensibilità impostata sulla ghiera al momento dello scatto.
    var ei: Int
    var expired: Double
    var filters: [String]
    var leak: Double
    var seed: UInt64
    var geometry: NegativeGeometry
    var file: String
    var flash: Bool?
    /// Due esposizioni sullo stesso fotogramma.
    var double: Bool?
    /// La focale su cui era regolato lo zoom. Manca con le ottiche a focale fissa.
    var focal: Double?
    /// Il file conserva la luce oltre il bianco (HEIF a dieci bit): va riletto in virgola mobile.
    var wide: Bool?
    /// Tempi veri: di quanti stop lo scatto è arrivato più scuro del dovuto. Li recupera il laboratorio a ogni stampa.
    var lift: Double?
}

/// Una fotografia sviluppata.
struct Shot: Codable, Identifiable, Hashable {
    var id = UUID()
    var rollID: UUID
    var frame: Int
    var date: Date
    var cameraID: String
    var lensID: String
    var filmID: String
    var formatID: String
    var aperture: Double
    var shutter: Double
    /// Errore di esposizione in stop.
    var delta: Double
    var filters: [String]
    var width: Int
    var height: Int
    var file: String
    var thumb: String
    /// Già copiata nella libreria Foto del telefono. Manca nelle fotografie più vecchie.
    var inPhotos: Bool?
    /// Il negativo da cui è stampata. Manca nelle fotografie scattate prima che i negativi venissero conservati.
    var negativeID: UUID?
    /// Lo sviluppo e la stampa che ha avuto davvero.
    var development: Development?
    var ei: Int?
    /// Correzione data in stampa, in stop (+ = più chiara).
    var printStops: Double?
    var border: BorderStyle?
    var flash: Bool?
    var double: Bool?
    /// La focale su cui era regolato lo zoom. Manca con le ottiche a focale fissa.
    var focal: Double?
    /// Ristampa: la parte del negativo che è finita sul foglio. Manca se c'è tutto.
    var crop: PrintCrop?
    /// Ristampa: mascherature e bruciature date sotto l'ingranditore. Mancano se non ce ne sono.
    var mask: PrintMask?
    /// Segnata a matita rossa sul foglio dei provini.
    var marked: Bool?
    /// Appunto a matita sul foglio dei provini.
    var note: String?

    /// La posa è verticale sul negativo, anche se la stampa ne ha ritagliato un pezzo di un'altra forma.
    var frameIsTall: Bool {
        guard let crop, !crop.isFull else { return height >= width }
        return Double(height) / max(crop.h, 1e-6) >= Double(width) / max(crop.w, 1e-6)
    }
}

/// Archivio su disco di rullini e fotografie.
@MainActor
final class Library: ObservableObject {
    @Published private(set) var rolls: [Roll] = []
    @Published private(set) var shots: [Shot] = []
    @Published private(set) var negatives: [Negative] = []
    /// Chiamata dopo ogni scrittura dell'archivio (il backup la ascolta).
    var onChange: (() -> Void)?

    struct Index: Codable {
        var rolls: [Roll]
        var shots: [Shot]
        var negatives: [Negative]?
    }

    /// L'archivio così com'è adesso, pronto da copiare altrove.
    var snapshot: Index { Index(rolls: rolls, shots: shots, negatives: negatives) }

    /// Ogni file che l'archivio nomina (percorsi relativi).
    nonisolated static func files(of index: Index) -> [String] {
        index.shots.flatMap { [$0.file, $0.thumb] } + (index.negatives ?? []).map(\.file)
    }

    /// Aggiunge quello che un altro archivio ha in più (ripristino dal backup): non toglie e non sovrascrive niente.
    /// - Returns: quante fotografie e pose da sviluppare sono tornate.
    @discardableResult
    func merge(_ other: Index) -> Int {
        let haveRolls = Set(rolls.map(\.id)), haveShots = Set(shots.map(\.id)), haveNegatives = Set(negatives.map(\.id))
        let exists: (String) -> Bool = { FileManager.default.fileExists(atPath: self.url($0).path) }
        let newShots = other.shots.filter { !haveShots.contains($0.id) && exists($0.file) && exists($0.thumb) }
        let newNegatives = (other.negatives ?? []).filter { !haveNegatives.contains($0.id) && exists($0.file) }
        let needed = Set(newShots.map(\.rollID)).union(newNegatives.map(\.rollID))
        let newRolls = other.rolls.filter { !haveRolls.contains($0.id) && needed.contains($0.id) }.map { r -> Roll in
            // un rullino che torna dal backup non è più in macchina
            var r = r
            if r.finishedAt == nil { r.finishedAt = Date() }
            return r
        }
        guard !(newShots.isEmpty && newNegatives.isEmpty && newRolls.isEmpty) else { return 0 }
        rolls += newRolls
        shots += newShots
        negatives += newNegatives
        // una stampa tornata senza il suo negativo non si può ristampare
        let kept = Set(negatives.map(\.id))
        for i in shots.indices { if let n = shots[i].negativeID, !kept.contains(n) { shots[i].negativeID = nil } }
        persist()
        let printed = Set(shots.compactMap(\.negativeID))
        return newShots.count + newNegatives.filter { !printed.contains($0.id) }.count
    }

    let root: URL
    private var indexURL: URL { root.appendingPathComponent("archivio.json") }

    /// - Parameter root: una cartella diversa da quella dell'app (la usa la macchina sulla schermata di blocco).
    init(root other: URL? = nil) {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var folder = base.appendingPathComponent("Rullino", isDirectory: true)
        #if DEBUG
        // nelle prove l'archivio può stare altrove, per non mescolarsi a quello vero
        if let dir = ProcessInfo.processInfo.environment["RULLINO_DATA_DIR"] { folder = URL(fileURLWithPath: dir, isDirectory: true) }
        #endif
        if let other { folder = other }
        root = folder
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: indexURL) {
            if let idx = try? JSONDecoder().decode(Index.self, from: data) {
                rolls = idx.rolls
                shots = idx.shots
                negatives = idx.negatives ?? []
            } else {
                // l'indice c'è ma non si legge: lo si mette da parte invece di scriverci sopra,
                // così le fotografie che elenca non vanno perse
                let aside = root.appendingPathComponent("archivio-illeggibile-\(Int(Date().timeIntervalSince1970)).json")
                try? FileManager.default.moveItem(at: indexURL, to: aside)
            }
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(Index(rolls: rolls, shots: shots, negatives: negatives)) else { return }
        try? data.write(to: indexURL, options: .atomic)
        onChange?()
    }

    /// Rimette in memoria l'archivio dopo che un ripristino lo ha riscritto sul disco.
    func reload() {
        guard let data = try? Data(contentsOf: indexURL), let idx = try? JSONDecoder().decode(Index.self, from: data) else { return }
        rolls = idx.rolls
        shots = idx.shots
        negatives = idx.negatives ?? []
    }

    func url(_ relative: String) -> URL { root.appendingPathComponent(relative) }

    func roll(_ id: UUID) -> Roll? { rolls.first { $0.id == id } }

    func shots(in roll: UUID) -> [Shot] {
        shots.filter { $0.rollID == roll }.sorted { $0.frame < $1.frame }
    }

    /// Rullini dal più recente, solo quelli con almeno una posa o ancora in macchina.
    var rollsNewestFirst: [Roll] { rolls.sorted { $0.loadedAt > $1.loadedAt } }

    func upsert(_ roll: Roll) {
        if let i = rolls.firstIndex(where: { $0.id == roll.id }) { rolls[i] = roll } else { rolls.append(roll) }
        persist()
    }

    /// Toglie i rullini rimasti vuoti e non più in uso.
    func prune(keeping active: Set<UUID>) {
        let used = Set(shots.map(\.rollID)).union(negatives.map(\.rollID))
        let before = rolls.count
        // un rullino con pose scattate resta: le sue fotografie possono essere ancora in sviluppo
        rolls.removeAll { !used.contains($0.id) && !active.contains($0.id) && $0.exposed == 0 }
        if rolls.count != before { persist() }
    }

    /// Cartella relativa dei file di un rullino.
    nonisolated static func folder(for roll: UUID) -> String { "rullini/\(roll.uuidString)" }

    func add(_ shot: Shot) {
        shots.append(shot)
        persist()
    }

    func markInPhotos(_ id: UUID) {
        guard let i = shots.firstIndex(where: { $0.id == id }), shots[i].inPhotos != true else { return }
        shots[i].inPhotos = true
        persist()
    }

    /// Il segno a matita rossa sul provino: messo o tolto.
    func setMarked(_ id: UUID, _ on: Bool) {
        guard let i = shots.firstIndex(where: { $0.id == id }), (shots[i].marked == true) != on else { return }
        shots[i].marked = on ? true : nil
        persist()
    }

    /// L'appunto a matita di una posa. Vuoto = cancellato.
    func setNote(_ id: UUID, _ text: String) {
        guard let i = shots.firstIndex(where: { $0.id == id }) else { return }
        let clean = String(text.trimmingCharacters(in: .whitespacesAndNewlines).prefix(Self.noteLimit))
        let new: String? = clean.isEmpty ? nil : clean
        guard shots[i].note != new else { return }
        shots[i].note = new
        persist()
    }

    /// Un appunto a matita sta in una riga.
    nonisolated static let noteLimit = 60

    func delete(_ shot: Shot) {
        try? FileManager.default.removeItem(at: url(shot.file))
        try? FileManager.default.removeItem(at: url(shot.thumb))
        shots.removeAll { $0.id == shot.id }
        // col negativo ancora in archivio la posa tornerebbe «da sviluppare»: se ne va anche lui
        if let id = shot.negativeID, let n = negative(id) {
            try? FileManager.default.removeItem(at: url(n.file))
            negatives.removeAll { $0.id == id }
        }
        persist()
    }

    /// Sostituisce una fotografia con la sua ristampa.
    func replace(_ shot: Shot) {
        guard let i = shots.firstIndex(where: { $0.id == shot.id }) else { return }
        let old = shots[i]
        shots[i] = shot
        if old.file != shot.file { try? FileManager.default.removeItem(at: url(old.file)) }
        if old.thumb != shot.thumb { try? FileManager.default.removeItem(at: url(old.thumb)) }
        persist()
    }

    // MARK: - Negativi

    func negative(_ id: UUID) -> Negative? { negatives.first { $0.id == id } }

    func add(_ negative: Negative) {
        negatives.append(negative)
        persist()
    }

    /// Le pose di un rullino ancora da sviluppare, in ordine.
    func latent(in roll: UUID) -> [Negative] {
        let printed = Set(shots.compactMap(\.negativeID))
        return negatives.filter { $0.rollID == roll && !printed.contains($0.id) }.sorted { $0.frame < $1.frame }
    }

    /// Rullini con pose ancora da sviluppare.
    var rollsWithLatent: Set<UUID> {
        let printed = Set(shots.compactMap(\.negativeID))
        return Set(negatives.filter { !printed.contains($0.id) }.map(\.rollID))
    }

    func remove(_ negative: Negative) {
        try? FileManager.default.removeItem(at: url(negative.file))
        negatives.removeAll { $0.id == negative.id }
        persist()
    }

    /// Spazio occupato dai negativi già stampati, in byte.
    var developedNegativeBytes: Int {
        let printed = Set(shots.compactMap(\.negativeID))
        return negatives.filter { printed.contains($0.id) }.reduce(0) { sum, n in
            sum + ((try? url(n.file).resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
    }

    /// Butta i negativi delle pose già stampate: le fotografie restano, ma non si potranno più ristampare.
    func discardDevelopedNegatives() {
        let printed = Set(shots.compactMap(\.negativeID))
        for n in negatives where printed.contains(n.id) { try? FileManager.default.removeItem(at: url(n.file)) }
        negatives.removeAll { printed.contains($0.id) }
        for i in shots.indices where shots[i].negativeID != nil && negative(shots[i].negativeID!) == nil { shots[i].negativeID = nil }
        persist()
    }

    func thumbnail(_ shot: Shot) -> UIImage? { UIImage(contentsOfFile: url(shot.thumb).path) }
    func image(_ shot: Shot) -> UIImage? { UIImage(contentsOfFile: url(shot.file).path) }
}
