import AVFoundation

/// Le ghiere della macchina sul Controllo fotocamera dell'iPhone: sfiorando il tasto si apre una ghiera,
/// scorrendo la si gira. Tutto quello che c'è qui dentro si tocca soltanto dalla coda della sessione.
@available(iOS 18.0, *)
final class ControlDeck: NSObject, AVCaptureSessionControlsDelegate {
    private let session: AVCaptureSession
    private let queue: DispatchQueue
    /// Una ghiera è stata girata dal tasto: quale, su che tacca, e il valore inciso su quella tacca.
    private let turned: (ControlRing.Kind, Int, Double) -> Void

    /// Le ghiere che l'app vuole sul tasto adesso.
    private var wanted: [ControlRing] = []
    /// Quelle che ci sono davvero, ciascuna col suo comando.
    private var built: [(ring: ControlRing, picker: AVCaptureIndexPicker)] = []
    private var ledger = ControlLedger()
    /// Il dito è sulle ghiere.
    private var active = false
    private var lastTouch = Date.distantPast
    /// Le ghiere sono cambiate mentre il dito c'era sopra: si rifanno quando le lascia.
    private var stale = false
    private var turns = 0
    private var used = false

    /// Quante ghiere regge il tasto.
    let limit: Int

    init(session: AVCaptureSession, queue: DispatchQueue, turned: @escaping (ControlRing.Kind, Int, Double) -> Void) {
        self.session = session
        self.queue = queue
        self.turned = turned
        limit = max(0, session.maxControlsCount)
        super.init()
        session.setControlsDelegate(self, queue: queue)
    }

    /// Le ghiere da tenere sul tasto.
    /// - Parameter answering: la mossa del dito di cui l'app sta dando conto, se è per quella che chiama.
    func set(_ rings: [ControlRing], answering: (kind: ControlRing.Kind, index: Int)?) {
        if let answering { ledger.answered(answering.kind, index: answering.index) }
        wanted = Array(rings.prefix(limit))
        refresh()
    }

    private func refresh() {
        // il telefono non ha detto che il dito se n'è andato, ma è passato troppo tempo: se n'è andato
        if active, Date().timeIntervalSince(lastTouch) > 30 { active = false }
        let same = wanted.count == built.count && zip(wanted, built).allSatisfy { $0.sameDial(as: $1.ring) }
        if !same {
            // mentre il dito è sulle ghiere non gliele si cambia sotto: si aspetta che le lasci
            if active { stale = true } else { rebuild() }
        }
        for entry in built {
            guard let ring = wanted.first(where: { $0.sameDial(as: entry.ring) }),
                  let index = ledger.correction(ring.kind, wanted: ring.selected, shown: entry.picker.selectedIndex),
                  ring.labels.indices.contains(index) else { continue }
            _ = RLTentare { entry.picker.selectedIndex = index }
        }
    }

    private func rebuild() {
        stale = false
        ledger.forget()
        var fresh: [(ring: ControlRing, picker: AVCaptureIndexPicker)] = []
        let refused = RLTentare {
            for ring in self.wanted where !ring.labels.isEmpty {
                let picker = AVCaptureIndexPicker(ring.title, symbolName: ring.symbol, localizedIndexTitles: ring.labels)
                picker.accessibilityIdentifier = "rullino.ghiera." + ring.kind.rawValue
                picker.setActionQueue(self.queue) { [weak self] index in self?.moved(ring, to: index) }
                if ring.labels.indices.contains(ring.selected) { picker.selectedIndex = ring.selected }
                fresh.append((ring, picker))
            }
            self.session.beginConfiguration()
            for old in self.session.controls { self.session.removeControl(old) }
            fresh = fresh.filter { entry in
                guard self.session.canAddControl(entry.picker) else { return false }
                self.session.addControl(entry.picker)
                return true
            }
            self.session.commitConfiguration()
        }
        if let refused {
            Diario.shared.note("controllo fotocamera: ghiere rifiutate (\(refused))")
            // la configurazione può essere rimasta a metà: la si chiude, e si tiene quello che è entrato
            _ = RLTentare { self.session.commitConfiguration() }
            let inside = session.controls
            fresh = fresh.filter { entry in inside.contains { $0 === entry.picker } }
        }
        built = fresh
        report()
    }

    private func moved(_ ring: ControlRing, to index: Int) {
        guard ring.values.indices.contains(index) else { return }
        lastTouch = Date()
        ledger.moved(ring.kind, to: index)
        turns += 1
        if turns == 1 || turns % 25 == 0 { report() }
        turned(ring.kind, index, ring.values[index])
    }

    /// Una riga per il rapporto di diagnostica: che cosa c'è sul tasto e quanto lo si è usato.
    private func report() {
        let names = built.map(\.ring.kind.name).joined(separator: ", ")
        Diario.shared.fact("controllo fotocamera", "fino a \(limit) ghiere · adesso: \(names.isEmpty ? "nessuna" : names) · tacche girate: \(turns)")
    }

    // MARK: - Il telefono dice quando il dito è sulle ghiere

    func sessionControlsDidBecomeActive(_ session: AVCaptureSession) {
        active = true
        lastTouch = Date()
        if !used {
            used = true
            Diario.shared.note("controllo fotocamera: ghiere in mano per la prima volta")
        }
    }

    func sessionControlsWillEnterFullscreenAppearance(_ session: AVCaptureSession) {}

    func sessionControlsWillExitFullscreenAppearance(_ session: AVCaptureSession) {}

    func sessionControlsDidBecomeInactive(_ session: AVCaptureSession) {
        active = false
        if stale { refresh() }
    }
}
