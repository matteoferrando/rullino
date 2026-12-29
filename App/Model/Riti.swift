import SwiftUI

/// I gesti che la pellicola chiede fra un rullino e l'altro: riavvolgere, caricare, sviluppare.
/// L'app potrebbe saltarli. Con i «Riti» accesi li fa vedere: una figura da libretto d'istruzioni,
/// un paio di secondi, e con un tocco si passa oltre.
struct Rite: Identifiable, Equatable {
    enum Kind: String {
        /// La pellicola 35mm torna nel caricatore.
        case rewind
        /// Il rullo 120 finisce di avvolgersi sul rocchetto ricevente, e si sigilla.
        case windOff
        /// Un rullino nuovo: la coda nel rocchetto, il dorso chiuso, gli scatti a vuoto.
        case load
        /// Una cartuccia, un pacco di istantanee o uno châssis: entrano e basta.
        case dropIn
        /// Lo sviluppo nella tank.
        case tank
        /// La busta lasciata al laboratorio.
        case lab
    }

    /// Che cosa si carica: da qui dipende il disegno.
    enum Medium: String { case cassette, rollfilm, cartridge, pack, holder }

    let id = UUID()
    var kind: Kind
    var title: String
    var caption: String
    var medium: Medium = .cassette
    /// Pose da far tornare indietro, o pose del rullino nuovo.
    var frames = 0
    /// I colori dell'etichetta del rullino.
    var ground = Color(red: 0.90, green: 0.66, blue: 0.22)
    var accent = Color(red: 0.66, green: 0.19, blue: 0.11)
    /// La macchina fa da sé, col motore.
    var motor = false
    /// Il numero sulla busta del laboratorio.
    var ticket = ""
    /// Il bagno nella tank ha il suo colore: ambra il rivelatore del bianco e nero, più scuro quello del colore.
    var bath = Color(red: 0.78, green: 0.56, blue: 0.22)
    /// Si vede subito, anche dentro il corredo o fra i provini: è lì che si è chiesto di sviluppare.
    var anywhere = false

    /// Quanto dura la figura.
    var seconds: Double {
        switch kind {
        case .rewind, .windOff: return 2.6
        case .load: return 2.8
        case .dropIn: return 2.0
        case .tank: return 3.0
        case .lab: return 2.4
        }
    }

    static func == (a: Rite, b: Rite) -> Bool { a.id == b.id }

    static func medium(of format: FilmFormat, film: FilmStock) -> Medium {
        if film.category == .instant { return .pack }
        switch format.id {
        case "135", "135-half", "135-pano": return .cassette
        case "110": return .cartridge
        case "4x5", "8x10": return .holder
        case "polaroid", "instax-mini", "instax-square", "instax-wide", "pack": return .pack
        default: return .rollfilm
        }
    }
}

extension AppState {
    /// I riti si vedono con la macchina in mano: mai sulla schermata di blocco, nelle prove o con «Riduci movimento».
    var ritesOn: Bool {
        guard settings.rites, locked == nil else { return false }
        if ritesForced { return true }
        return !Feel.shared.muted && !UIAccessibility.isReduceMotionEnabled
    }

    /// C'è qualcosa aperto sopra la macchina: la figura aspetta.
    var handsBusy: Bool { openBag != nil || showProvini || showKits || showGuide || rollFinishedPrompt || lockedPrompt != nil }

    /// Mette in fila un rito. Si vedrà appena la macchina torna in mano.
    func enqueue(_ rite: Rite) {
        guard ritesOn else { return }
        if rite.kind == .load || rite.kind == .dropIn {
            // sfogliando il catalogo si caricano tre pellicole di fila: si vede caricare soltanto l'ultima
            riteQueue.removeAll { $0.kind == .load || $0.kind == .dropIn }
        }
        riteQueue.append(rite)
        nextRite()
    }

    /// Fa partire il prossimo rito in fila, se la macchina è in mano.
    func nextRite() {
        guard rite == nil, !riteQueue.isEmpty else { return }
        guard ritesOn else { riteQueue = []; return }
        guard let first = riteQueue.first, first.anywhere || !handsBusy else { return }
        let next = riteQueue.removeFirst()
        rite = next
        play(next)
        guard riteFrozen == nil else { return }
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(next.seconds * 1_000_000_000))
            self?.endRite(next.id)
        }
    }

    /// La figura è finita, oppure è stata saltata con un tocco.
    func endRite(_ id: UUID? = nil) {
        guard let current = rite, id == nil || id == current.id else { return }
        if id == nil { Feel.shared.hush() }
        rite = nil
        // un attimo di respiro fra una figura e l'altra
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 180_000_000)
            self?.nextRite()
        }
    }

    /// Salta tutto: la figura in corso e quelle in fila.
    func skipRites() {
        riteQueue = []
        endRite()
    }

    private func play(_ r: Rite) {
        let feel = Feel.shared
        switch r.kind {
        case .rewind:
            feel.play(r.motor ? .rewindMotor : .rewind, after: 0.15)
        case .windOff:
            feel.play(r.motor ? .motor : .stroke, after: 0.15)
            feel.play(r.motor ? .motor : .stroke, after: 0.85)
            feel.play(.tear, after: 1.75)
        case .load:
            feel.play(.back, after: 1.25)
            feel.play(r.motor ? .motor : .stroke, after: 1.6)
            feel.play(r.motor ? .motor : .stroke, after: 2.15)
        case .dropIn:
            feel.play(.sheet, after: 0.55)
            if r.medium == .pack { feel.play(.eject, after: 0.95) } else { feel.play(.back, after: 1.2) }
        case .tank:
            feel.play(.slosh, after: 1.0)
        case .lab:
            feel.play(.tear, after: 1.05)
        }
    }

    // MARK: - Quali riti, e con che parole

    /// Il rullino in macchina è iniziato e si toglie: torna nel caricatore, o finisce di avvolgersi.
    func riteOfUnloading(_ old: Roll) -> Rite? {
        guard old.exposed > 0, let film = Films.get(old.filmID), let cam = catalog.camera(old.cameraID), !catalog.isSealed(cam) else { return nil }
        let medium = Rite.medium(of: Formats.get(old.formatID), film: film)
        let box = film.box
        switch medium {
        case .cassette:
            let caption = old.exposed == 1 ? tr("Una posa torna nel caricatore, al buio.") : tr("%@ pose tornano nel caricatore, al buio.", "\(old.exposed)")
            return Rite(kind: .rewind, title: tr("RIAVVOLGIMENTO"), caption: caption, medium: medium, frames: old.exposed,
                        ground: box.ground, accent: box.accent, motor: !cam.manualAdvance)
        case .rollfilm:
            return Rite(kind: .windOff, title: tr("FINE DEL RULLO"), caption: tr("La carta si avvolge fino in fondo, poi la fascetta lo sigilla."),
                        medium: medium, frames: old.exposed, ground: box.ground, accent: box.accent, motor: !cam.manualAdvance)
        case .cartridge, .pack, .holder:
            return nil
        }
    }

    /// Una pellicola nuova entra in macchina.
    func riteOfLoading(_ film: FilmStock, format: FilmFormat, frames: Int) -> Rite? {
        guard !catalog.isSealed(camera) else { return nil }
        let medium = Rite.medium(of: format, film: film)
        let box = film.box
        let name = Names.filmName(film)
        var r = Rite(kind: .load, title: "", caption: "", medium: medium, frames: frames, ground: box.ground, accent: box.accent, motor: !camera.manualAdvance)
        switch medium {
        case .cassette:
            r.title = tr("PELLICOLA NUOVA")
            r.caption = camera.manualAdvance ? tr("%@: la coda nel rocchetto, il dorso chiuso, due scatti a vuoto.", name)
                                             : tr("%@: la coda sul segno, il dorso chiuso, e il motore fa il resto.", name)
        case .rollfilm:
            r.title = tr("RULLO NUOVO")
            r.caption = tr("%@: la carta nel rocchetto vuoto, la freccia sul segno, e si avanza fino all'1.", name)
        case .cartridge:
            r.kind = .dropIn
            r.title = tr("CARTUCCIA NUOVA")
            r.caption = tr("%@: entra in un verso solo. Si chiude e si avanza.", name)
        case .pack:
            r.kind = .dropIn
            r.title = tr("PACCO NUOVO")
            r.caption = tr("%@: %@ pose nel pacco. La macchina sputa il cartoncino nero.", name, "\(frames)")
        case .holder:
            r.kind = .dropIn
            r.title = tr("CHÂSSIS CARICATO")
            r.caption = tr("%@: una lastra per lato, caricate al buio.", name)
        }
        return r
    }

    /// Il rullino va a sviluppare: nella tank di casa, o in una busta al laboratorio.
    func riteOfDeveloping(_ r: Roll) -> Rite? {
        guard let film = Films.get(r.filmID), film.category != .instant else { return nil }
        let box = film.box
        if let ready = r.labReadyAt, r.labDelivered != true, ready > Date() {
            let n = Int(r.seed % 9000) + 1000
            return Rite(kind: .lab, title: tr("AL LABORATORIO"), caption: tr("Busta n. %@. Ritiro: %@.", "\(n)", settings.labWait.promise()),
                        ground: box.ground, accent: box.accent, ticket: "\(n)", anywhere: true)
        }
        let developer = Developers.resolve(r.development, film: film)
        var caption = tr("Rivelatore, arresto, fissaggio, lavaggio.")
        if let developer {
            let time = Developers.timeText(film: film, development: r.development)
            let what = [developer.name, Lingua.translate(developer.dilution)].filter { !$0.isEmpty }.joined(separator: " ")
            caption = time.map { tr("%@: %@, capovolgendo la tank ogni minuto.", what, $0) } ?? tr("%@, capovolgendo la tank ogni minuto.", what)
        }
        var rite = Rite(kind: .tank, title: tr("NELLA TANK"), caption: caption, ground: box.ground, accent: box.accent, anywhere: true)
        if let developer, developer.family != .bw { rite.bath = Color(red: 0.45, green: 0.22, blue: 0.16) }
        return rite
    }
}
