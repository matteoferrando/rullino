import Foundation

/// La copia di sicurezza su iCloud Drive: fotografie, negativi e archivio vanno nella cartella dell'app
/// sull'iCloud di chi la usa. È una copia in più: dal telefono non toglie mai niente.
@MainActor
final class CloudBackup: ObservableObject {
    enum Status: Equatable {
        case off
        /// iCloud non c'è: nessun account, iCloud Drive spento, o app senza il permesso.
        case unavailable
        case idle
        case working
        case done(Date)
        case failed(String)
    }

    @Published private(set) var status: Status = .off
    /// Fotografie che stanno nel backup e non su questo telefono (dopo una reinstallazione, per esempio).
    @Published private(set) var waiting = 0

    private weak var library: Library?
    private var enabled = false
    private var folder: URL?
    private var dirty = false
    private var running = false
    private let device: String = {
        let key = "icloud.dispositivo"
        if let id = UserDefaults.standard.string(forKey: key) { return id }
        let id = UUID().uuidString.prefix(8).lowercased()
        UserDefaults.standard.set(String(id), forKey: key)
        return String(id)
    }()

    func attach(_ library: Library, enabled: Bool) {
        self.library = library
        library.onChange = { [weak self] in self?.touch() }
        set(enabled: enabled)
    }

    func set(enabled on: Bool) {
        enabled = on
        guard on else {
            status = .off
            return
        }
        #if DEBUG
        // nelle prove l'archivio è finto: non deve finire su iCloud
        if ProcessInfo.processInfo.environment["RULLINO_DATA_DIR"] != nil {
            status = .unavailable
            return
        }
        #endif
        guard folder == nil else {
            touch()
            return
        }
        status = .idle
        Task {
            // trovare la cartella di iCloud può richiedere tempo: mai sul filo principale
            let found = await Task.detached(priority: .utility) { () -> URL? in
                guard let base = FileManager.default.url(forUbiquityContainerIdentifier: nil) else { return nil }
                let docs = base.appendingPathComponent("Documents", isDirectory: true)
                try? FileManager.default.createDirectory(at: docs, withIntermediateDirectories: true)
                return docs
            }.value
            guard enabled else { return }
            guard let found else {
                status = .unavailable
                return
            }
            folder = found
            await look()
            touch()
        }
    }

    /// Qualcosa nell'archivio è cambiato: fra poco si aggiorna la copia.
    private func touch() {
        guard enabled, folder != nil else { return }
        dirty = true
        guard !running else { return }
        running = true
        Task {
            while dirty, enabled {
                dirty = false
                try? await Task.sleep(nanoseconds: 3_000_000_000)
                await sync()
            }
            running = false
        }
    }

    private var ledgerURL: URL? { library?.root.appendingPathComponent("backup.json") }

    private func sync() async {
        guard enabled, let folder, let library, let ledgerURL else { return }
        let index = library.snapshot
        let root = library.root
        let name = "archivio-\(device).json"
        status = .working
        let problem = await Task.detached(priority: .utility) { () -> String? in
            let fm = FileManager.default
            let wanted = Set(Library.files(of: index).filter { fm.fileExists(atPath: root.appendingPathComponent($0).path) })
            var sent = Set((try? JSONDecoder().decode([String].self, from: Data(contentsOf: ledgerURL))) ?? [])
            var failure: String?
            for path in wanted.sorted() {
                let to = folder.appendingPathComponent(path)
                if fm.fileExists(atPath: to.path) || Self.placeholder(for: to) {
                    sent.insert(path)
                    continue
                }
                do {
                    try fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try fm.copyItem(at: root.appendingPathComponent(path), to: to)
                    sent.insert(path)
                } catch {
                    failure = error.localizedDescription
                }
            }
            // quello che questo telefono aveva copiato e che poi è stato buttato via se ne va anche dalla copia.
            // Mai con l'archivio vuoto: potrebbe essere un archivio andato perso, ed è proprio il caso in cui la copia serve.
            if !wanted.isEmpty {
                for path in sent.subtracting(wanted) {
                    try? fm.removeItem(at: folder.appendingPathComponent(path))
                    sent.remove(path)
                }
            }
            if let data = try? JSONEncoder().encode(index) {
                do { try data.write(to: folder.appendingPathComponent(name), options: .atomic) } catch { failure = error.localizedDescription }
            }
            if let data = try? JSONEncoder().encode(sent.sorted()) { try? data.write(to: ledgerURL, options: .atomic) }
            return failure
        }.value
        status = problem.map { .failed($0) } ?? .done(Date())
    }

    /// Un file non ancora scaricato da iCloud può comparire come «.nome.icloud».
    private nonisolated static func placeholder(for url: URL) -> Bool {
        let hidden = url.deletingLastPathComponent().appendingPathComponent("." + url.lastPathComponent + ".icloud")
        return FileManager.default.fileExists(atPath: hidden.path)
    }

    /// Legge un file di iCloud, aspettando che venga scaricato se serve.
    private nonisolated static func read(_ url: URL) -> Data? {
        try? FileManager.default.startDownloadingUbiquitousItem(at: url)
        var data: Data?
        var error: NSError?
        NSFileCoordinator().coordinate(readingItemAt: url, options: [], error: &error) { u in data = try? Data(contentsOf: u) }
        return data
    }

    /// Gli archivi che stanno nel backup (uno per telefono che ci ha scritto).
    private nonisolated static func indexes(in folder: URL) -> [Library.Index] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        return names.compactMap { raw -> Library.Index? in
            var name = raw
            if name.hasPrefix("."), name.hasSuffix(".icloud") { name = String(name.dropFirst().dropLast(7)) }
            guard name.hasPrefix("archivio-"), name.hasSuffix(".json"), let data = read(folder.appendingPathComponent(name)) else { return nil }
            return try? JSONDecoder().decode(Library.Index.self, from: data)
        }
    }

    /// Conta che cosa c'è nel backup che qui manca.
    func look() async {
        guard let folder, let library else { return }
        let have = Set(library.shots.map(\.id))
        let lost = await Task.detached(priority: .utility) {
            Set(Self.indexes(in: folder).flatMap(\.shots).map(\.id)).subtracting(have).count
        }.value
        waiting = lost
    }

    /// Riporta sul telefono quello che sta nel backup e qui non c'è. Non toglie e non sovrascrive niente.
    /// - Returns: quante fotografie sono tornate.
    func restore() async -> Int {
        guard let folder, let library else { return 0 }
        let root = library.root
        status = .working
        let found = await Task.detached(priority: .userInitiated) { () -> [Library.Index] in
            let fm = FileManager.default
            let all = Self.indexes(in: folder)
            for index in all {
                for path in Library.files(of: index) {
                    let to = root.appendingPathComponent(path)
                    guard !fm.fileExists(atPath: to.path), let data = Self.read(folder.appendingPathComponent(path)) else { continue }
                    try? fm.createDirectory(at: to.deletingLastPathComponent(), withIntermediateDirectories: true)
                    try? data.write(to: to, options: .atomic)
                }
            }
            return all
        }.value
        var back = 0
        for index in found { back += library.merge(index) }
        waiting = 0
        status = .done(Date())
        return back
    }
}
