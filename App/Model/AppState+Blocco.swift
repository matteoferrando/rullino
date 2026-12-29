import SwiftUI

// La macchina sulla schermata di blocco, e il ritiro delle sue pose.

extension AppState {
    // MARK: - Schermata di blocco

    /// Il corredo com'è adesso, da lasciare alla macchina sulla schermata di blocco.
    func kitForLockScreen() -> Data? {
        try? JSONEncoder().encode(LockedKit(saved: saved, roll: roll, settings: settings))
    }

    /// Lascia il corredo dove l'altra metà (l'estensione, o l'app al ritorno) lo ritrova.
    func leaveKit() {
        kitTask?.cancel()
        // sulla schermata di blocco il telefono può spegnersi da un momento all'altro: lì si scrive subito
        let wait: UInt64 = locked == nil ? 400_000_000 : 0
        kitTask = Task { [weak self] in
            if wait > 0 { try? await Task.sleep(nanoseconds: wait) }
            guard let self, !Task.isCancelled, let data = self.kitForLockScreen() else { return }
            if let locked = self.locked { locked.leave(data) } else { LockScreen.leave(data) }
            self.leaveShowcase()
        }
    }

    func askForApp() {
        lockedPrompt = tr("Qui c'è la macchina così come l'hai lasciata. Per cambiare corredo o guardare i provini apri Rullino.")
    }

    /// Dalla schermata di blocco all'app vera.
    func openInApp() {
        lockedPrompt = nil
        guard let locked else { return }
        Task { [weak self] in
            // l'ultima posa deve essere al sicuro prima di passare la mano
            for _ in 0..<40 where (self?.developing ?? 0) > 0 { try? await Task.sleep(nanoseconds: 100_000_000) }
            locked.openApp()
        }
    }

    /// Guarda se la macchina sulla schermata di blocco ha lasciato delle pose, e le ritira.
    func collectLocked() {
        guard locked == nil else { return }
        for folder in LockScreen.waiting() {
            if absorb(sessionAt: folder) != nil { LockScreen.clear(folder) }
        }
    }

    /// Ritira le pose scattate dalla schermata di blocco: i negativi entrano in archivio, il contapose va avanti,
    /// e lo sviluppo segue le regole di sempre.
    /// - Returns: quante pose sono entrate; nil se l'elenco di quella cartella c'è ma non si legge (e allora non la si tocca).
    @discardableResult
    func absorb(sessionAt folder: URL) -> Int? {
        let fm = FileManager.default
        let list = folder.appendingPathComponent("archivio.json")
        guard fm.fileExists(atPath: list.path) else { return 0 }
        guard let data = try? Data(contentsOf: list), let index = try? JSONDecoder().decode(Library.Index.self, from: data) else { return nil }
        let have = Set(library.negatives.map(\.id))
        var taken = 0
        for theirs in index.rolls {
            var incoming = (index.negatives ?? [])
                .filter { $0.rollID == theirs.id && !have.contains($0.id) && fm.fileExists(atPath: folder.appendingPathComponent($0.file).path) }
                .sorted { $0.frame < $1.frame }
            guard !incoming.isEmpty else { continue }
            var mine: Roll
            if let existing = library.roll(theirs.id) {
                mine = existing
                // se nel frattempo l'app è andata avanti per conto suo, le pose in arrivo si accodano
                if let first = incoming.first, first.frame <= mine.exposed {
                    for i in incoming.indices { incoming[i].frame = mine.exposed + 1 + i }
                }
                mine.exposed = max(mine.exposed, incoming.last?.frame ?? 0)
            } else {
                // quel rullino nell'app non c'è più: torna come rullino finito, da sviluppare
                mine = theirs
                if mine.finishedAt == nil { mine.finishedAt = Date() }
            }
            try? fm.createDirectory(at: library.url(Library.folder(for: mine.id)), withIntermediateDirectories: true)
            var entered = 0
            for n in incoming {
                let to = library.url(n.file)
                if !fm.fileExists(atPath: to.path) {
                    guard (try? fm.copyItem(at: folder.appendingPathComponent(n.file), to: to)) != nil else { continue }
                }
                library.add(n)
                entered += 1
            }
            guard entered > 0 else { continue }
            taken += entered
            library.upsert(mine)
            if mine.id == roll.id {
                roll = mine
                // la pellicola è già avanzata dall'altra parte
                needsWind = false
            }
        }
        guard taken > 0 else { return 0 }
        notice = taken == 1 ? tr("Ritirata una posa scattata dalla schermata di blocco.")
                            : tr("Ritirate %@ pose scattate dalla schermata di blocco.", "\(taken)")
        resumeDevelopment()
        return taken
    }
}
