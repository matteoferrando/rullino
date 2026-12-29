import Foundation

/// Il diario di bordo: gli ultimi fatti tecnici dell'app, per capire dal telefono che cosa è successo.
///
/// Resta sul telefono e non parte da solo: lo si legge o lo si manda solo da Corredo › Note › Diagnostica.
/// Dentro ci sono numeri della fotocamera e dell'app, mai fotografie, posizioni o dati della persona.
final class Diario {
    static let shared = Diario()

    private let lock = NSLock()
    private var lines: [String] = []
    private var facts: [(key: String, value: String)] = []
    private let limit = 400
    /// I fatti dell'avvio precedente: servono a capire che cosa è successo prima di una chiusura improvvisa.
    private(set) var previous: [String] = []
    private var file: FileHandle?
    private let disk = DispatchQueue(label: "rullino.diario", qos: .utility)
    private let clock: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "HH:mm:ss.SSS"
        return f
    }()

    /// Tiene il diario anche su disco, in quella cartella: all'avvio dopo si ritrovano i fatti di prima.
    func open(in folder: URL) {
        let url = folder.appendingPathComponent("diario.txt")
        lock.lock()
        defer { lock.unlock() }
        guard file == nil else { return }
        if let old = try? String(contentsOf: url, encoding: .utf8) {
            previous = Array(old.split(separator: "\n").suffix(150).map(String.init))
        }
        FileManager.default.createFile(atPath: url.path, contents: nil)
        file = try? FileHandle(forWritingTo: url)
        let backlog = lines
        if let file, !backlog.isEmpty {
            disk.async { try? file.write(contentsOf: Data((backlog.joined(separator: "\n") + "\n").utf8)) }
        }
    }

    /// Un fatto accaduto adesso (un errore, un rifiuto, un cambio).
    func note(_ text: String) {
        let line = clock.string(from: Date()) + "  " + text
        lock.lock()
        lines.append(line)
        if lines.count > limit { lines.removeFirst(lines.count - limit) }
        let file = self.file
        lock.unlock()
        if let file { disk.async { try? file.write(contentsOf: Data((line + "\n").utf8)) } }
        #if DEBUG
        if ProcessInfo.processInfo.environment["RULLINO_DIARIO"] != nil { print("diario ·", text) }
        #endif
    }

    /// Uno stato che vale finché non cambia (per esempio il campo misurato di un obiettivo): resta l'ultimo valore.
    func fact(_ key: String, _ value: String) {
        lock.lock()
        if let i = facts.firstIndex(where: { $0.key == key }) {
            facts[i].value = value
        } else {
            facts.append((key, value))
        }
        lock.unlock()
    }

    func value(_ key: String) -> String? {
        lock.lock(); defer { lock.unlock() }
        return facts.first { $0.key == key }?.value
    }

    /// Stati e fatti, dal più vecchio al più recente.
    func snapshot() -> (facts: [(key: String, value: String)], lines: [String]) {
        lock.lock(); defer { lock.unlock() }
        return (facts, lines)
    }

    /// Per le prove.
    func clear() {
        lock.lock()
        lines.removeAll(); facts.removeAll()
        lock.unlock()
    }
}
