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

    var isFinished: Bool { exposed >= frames }
    var remaining: Int { max(0, frames - exposed) }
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
}

/// Archivio su disco di rullini e fotografie.
@MainActor
final class Library: ObservableObject {
    @Published private(set) var rolls: [Roll] = []
    @Published private(set) var shots: [Shot] = []

    private struct Index: Codable {
        var rolls: [Roll]
        var shots: [Shot]
    }

    let root: URL
    private var indexURL: URL { root.appendingPathComponent("archivio.json") }

    init() {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        var folder = base.appendingPathComponent("Rullino", isDirectory: true)
        #if DEBUG
        // nelle prove l'archivio può stare altrove, per non mescolarsi a quello vero
        if let dir = ProcessInfo.processInfo.environment["RULLINO_DATA_DIR"] { folder = URL(fileURLWithPath: dir, isDirectory: true) }
        #endif
        root = folder
        try? FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        if let data = try? Data(contentsOf: indexURL) {
            if let idx = try? JSONDecoder().decode(Index.self, from: data) {
                rolls = idx.rolls
                shots = idx.shots
            } else {
                // l'indice c'è ma non si legge: lo si mette da parte invece di scriverci sopra,
                // così le fotografie che elenca non vanno perse
                let aside = root.appendingPathComponent("archivio-illeggibile-\(Int(Date().timeIntervalSince1970)).json")
                try? FileManager.default.moveItem(at: indexURL, to: aside)
            }
        }
    }

    private func persist() {
        guard let data = try? JSONEncoder().encode(Index(rolls: rolls, shots: shots)) else { return }
        try? data.write(to: indexURL, options: .atomic)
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
        let used = Set(shots.map(\.rollID))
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

    func delete(_ shot: Shot) {
        try? FileManager.default.removeItem(at: url(shot.file))
        try? FileManager.default.removeItem(at: url(shot.thumb))
        shots.removeAll { $0.id == shot.id }
        persist()
    }

    func thumbnail(_ shot: Shot) -> UIImage? { UIImage(contentsOfFile: url(shot.thumb).path) }
    func image(_ shot: Shot) -> UIImage? { UIImage(contentsOfFile: url(shot.file).path) }
}
