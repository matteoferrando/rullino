import SwiftUI
import Combine

/// Come la fotocamera sta decidendo l'esposizione.
enum ExposureMode {
    case manual, aperturePriority, shutterPriority, program, fixed

    var letter: String {
        switch self {
        case .manual: return "M"
        case .aperturePriority: return "A"
        case .shutterPriority: return "S"
        case .program: return "P"
        case .fixed: return "•"
        }
    }

    var title: String {
        switch self {
        case .manual: return "Manuale"
        case .aperturePriority: return "Priorità di diaframma"
        case .shutterPriority: return "Priorità dei tempi"
        case .program: return "Programma"
        case .fixed: return "Esposizione fissa"
        }
    }

    /// Che cosa fa, in una riga.
    var hint: String {
        switch self {
        case .manual: return "tempo e diaframma li scegli tu"
        case .aperturePriority: return "tu il diaframma, la macchina il tempo"
        case .shutterPriority: return "tu il tempo, la macchina il diaframma"
        case .program: return "tempo e diaframma li sceglie la macchina"
        case .fixed: return "un solo tempo e un solo diaframma"
        }
    }
}

/// Tempo, diaframma ed errore di esposizione nel momento presente.
struct ExposureReading: Equatable {
    var aperture: Double
    var shutter: Double
    /// Stop di errore rispetto all'esposimetro (+ = sovraesposto).
    var delta: Double
}

extension Camera {
    var canAuto: Bool { fixedExposure == nil && (modes.contains("A") || modes.contains("S") || modes.contains("P")) }
    var canManual: Bool { fixedExposure == nil && modes.contains("M") }
    var hasMeter: Bool { meter != "none" }

    /// La pellicola va fatta avanzare a mano dopo ogni scatto?
    var manualAdvance: Bool {
        if Self.motorDriven.contains(id) { return false }
        switch type {
        case "instant": return false
        case "compact": return Self.handWound.contains(id)
        case "slr": return !(year >= 1987 && modes.contains("P"))
        default: return true
        }
    }

    /// Macchine col motore di trascinamento incorporato che la regola qui sopra non riconosce.
    private static let motorDriven: Set<String> = ["canon-t90", "contax-g2", "konica-hexar-rf", "hasselblad-xpan-ii",
                                                   "pentax-645n", "contax-645", "fuji-ga645"]
    /// Le compatte senza motore.
    private static let handWound: Set<String> = ["rollei-35-s", "olympus-xa", "olympus-xa2", "olympus-trip-35", "lomo-lc-a", "minox-35-gt"]
    private static let wheels: Set<String> = ["olympus-xa", "olympus-xa2", "olympus-trip-35", "lomo-lc-a", "olympus-pen-ee-3", "olympus-pen-d3",
                                              "kodak-ektar-h35"]

    /// Che rumore fa l'otturatore.
    var shutterVoice: ShutterVoice {
        switch type {
        case "slr": return .slr
        case "mf-slr": return .big
        // a ottiche intercambiabili c'è una tendina sul piano focale; con l'ottica fissa, lamelle dentro l'obiettivo
        case "rangefinder", "panoramic": return hasInterchangeableLenses ? .cloth : .leaf
        case "toy", "disposable", "pocket": return .toy
        default: return .leaf
        }
    }

    /// Come conta le pose: le istantanee alla rovescia, il 35mm da «S», le altre da zero.
    var counterStyle: CounterStyle {
        if type == "instant" { return .countdown }
        return filmType == "135" ? .start : .plain
    }

    /// Ha l'autoscatto.
    var hasSelfTimer: Bool { !["disposable", "toy", "pocket"].contains(type) }

    /// Si possono fare due esposizioni sullo stesso fotogramma.
    var allowsDouble: Bool {
        switch type {
        case "disposable": return false
        case "instant": return Self.instantDouble.contains(id)
        default: return true
        }
    }

    private static let instantDouble: Set<String> = ["polaroid-now", "polaroid-i-2", "polaroid-onestep-plus", "polaroid-land-180",
                                                     "instax-mini-90", "instax-square-sq6", "lomo-instant-automat"]

    /// Il tempo più rapido che il flash riesce a sincronizzare: le tendine sul piano focale non vanno oltre.
    /// Gli otturatori centrali (e quello rotante della Pen F) sincronizzano a tutti i tempi.
    var flashSync: Double? {
        if let known = Self.syncDenominator[id] { return known > 0 ? 1.0 / known : nil }
        switch shutter.kind {
        case "focal-metal": return 1.0 / 125
        case "focal-cloth": return 1.0 / 60
        default: return nil
        }
    }

    /// Il tempo di sincro delle macchine che non seguono la regola generale (0 = a tutti i tempi).
    private static let syncDenominator: [String: Double] = [
        "nikon-fm2": 250, "nikon-fe2": 250, "nikon-fm3a": 250, "nikon-f100": 250, "nikon-f6": 250, "canon-t90": 250,
        "canon-eos-1v": 250, "contax-s2": 250, "contax-g2": 200,
        "nikon-f2": 80, "nikon-f3": 80, "pentax-lx": 75, "minolta-xd-7": 100, "leica-r6": 100, "leicaflex-sl": 100,
        "nikon-f": 60, "canon-f-1": 60, "contax-rts-ii": 60, "canon-p": 60, "canon-7": 60, "pentax-645n": 60,
        "leica-iiif": 50, "leica-m3": 50, "leica-m2": 50, "leica-m4": 50, "leica-m6": 50, "leica-mp": 50, "leica-m7": 50,
        "contax-iia": 50,
        "zorki-4": 30, "fed-2": 30, "zenit-e": 30, "pentax-67": 30, "kiev-88": 30, "pentacon-six-tl": 30, "rolleiflex-sl66": 30,
        "kiev-4": 25,
        "olympus-pen-f": 0, "graflex-speed-graphic": 0,
    ]

    /// Non ha un flash suo, ma un lampeggiatore ci si monta: slitta a contatto caldo, presa sincro o attacco per i cubi.
    /// Restano fuori le macchine senza contatto (anteguerra, panoramiche a obiettivo rotante) e quelle sigillate.
    var takesFlash: Bool {
        !flash && type != "disposable" && !Self.noSync.contains(id)
    }

    private static let noSync: Set<String> = ["zeiss-super-ikonta-532-16", "diana-baby-110", "widelux-f7", "horizon-202"]

    /// Si può accendere un flash, suo o montato.
    var canFlash: Bool { flash || takesFlash }

    /// La pellicola avanza con una rotella da far girare col pollice, non con una leva.
    var hasThumbWheel: Bool { ["disposable", "toy", "pocket"].contains(type) || Self.wheels.contains(id) }

    var typeTitle: String {
        switch type {
        case "slr": return "Reflex 35mm"
        case "rangefinder": return "Telemetro"
        case "compact": return "Compatte"
        case "half-frame": return "Mezzo formato"
        case "panoramic": return "Panoramiche"
        case "tlr": return "Biottiche"
        case "mf-slr": return "Reflex medio formato"
        case "mf-rangefinder": return "Telemetro medio formato"
        case "folding": return "A soffietto"
        case "large-format": return "Grande formato"
        case "toy": return "Giocattolo"
        case "instant": return "Istantanee"
        case "disposable": return "Usa e getta"
        case "pocket": return "Pocket 110"
        default: return type.capitalized
        }
    }

    static let typeOrder = ["slr", "rangefinder", "compact", "half-frame", "panoramic", "tlr", "mf-slr", "mf-rangefinder",
                            "folding", "large-format", "instant", "toy", "disposable", "pocket"]
}

/// Lo stato dell'app: che cosa c'è in mano (macchina, ottica, rullino), come è regolata, che luce c'è.
@MainActor
final class AppState: ObservableObject {
    let catalog = Catalog.shared
    let library: Library
    let phone = CameraController()
    let darkroom = Darkroom()
    let renderer: PreviewRenderer?

    @Published private(set) var camera: Camera
    @Published private(set) var lens: Lens
    @Published private(set) var roll: Roll { didSet { if roll != oldValue { leaveKit() } } }
    @Published var aperture: Double { didSet { saved.aperture = aperture } }
    @Published var shutter: Double { didSet { saved.shutter = shutter } }
    /// Il modo di esposizione scelto su ciascuna fotocamera (lettera P, A, S o M).
    @Published private var modeByCamera: [String: String] { didSet { saved.modeByCamera = modeByCamera } }
    @Published var compensation: Double = 0
    @Published private(set) var filterIDs: [String]
    @Published var settings = Settings.load() {
        didSet {
            guard !settingUp, locked == nil else { return }
            leaveKit()
            // l'attesa del laboratorio riguarda un rullino intero: va insieme allo sviluppo a rullino finito
            if settings.lab, !settings.developWhenFinished {
                if oldValue.developWhenFinished { settings.lab = false } else { settings.developWhenFinished = true }
            }
            settings.save()
            Names.chosen = settings.plainNames
            Feel.shared.sounds = settings.sounds
            Feel.shared.haptics = settings.haptics
            // tolta la leva di carica, non resta niente da caricare
            if !settings.manualWind, needsWind { needsWind = false }
            // le fotografie si vogliono subito: quello che era rimasto latente si sviluppa adesso
            if !settings.developWhenFinished, oldValue.developWhenFinished {
                for id in library.rollsWithLatent { developRoll(id) }
            }
            if settings.lab != oldValue.lab {
                if settings.lab { LabDesk.ask() } else { LabDesk.cancelAll() }
                watchLab()
            }
            if settings.cloudBackup != oldValue.cloudBackup { backup.set(enabled: settings.cloudBackup) }
            if settings.lensBlur != oldValue.lensBlur || settings.measuredBlur != oldValue.measuredBlur { syncDepth() }
        }
    }
    /// Luminosità della scena, EV a ISO 100.
    @Published private(set) var sceneEV: Double = 12
    /// La pellicola deve ancora essere fatta avanzare.
    @Published private(set) var needsWind = false
    @Published private(set) var developing = 0
    /// Rullini che la camera oscura sta sviluppando per intero: quanta parte è fatta (0…1).
    @Published private(set) var rollProgress: [UUID: Double] = [:]
    /// Il flash è acceso, e la spia dice se il condensatore è carico.
    @Published var flashOn = false { didSet { if flashOn != oldValue { flashSwitched() } } }
    @Published private(set) var flashReady = false
    /// L'autoscatto è armato; mentre corre, i secondi che mancano.
    @Published var selfTimer = false
    @Published private(set) var countdown: Int?
    /// La leva delle esposizioni multiple: la prossima posa non fa avanzare la pellicola.
    @Published var doubleExposure = false { didSet { if !doubleExposure, oldValue { finishPendingDouble() } } }
    /// La prima esposizione è fatta: si aspetta la seconda sullo stesso fotogramma.
    @Published private(set) var doublePending = false
    /// L'otturatore è aperto (posa B o tempi lunghi), e da quando.
    @Published private(set) var shutterOpen = false
    private(set) var openedAt: Date?
    /// I corredi salvati da chi usa l'app.
    @Published private(set) var kits: [Kit] = Kits.loadCustom() { didSet { Kits.saveCustom(kits) } }
    /// Al primo avvio si propone di scegliere un corredo.
    @Published var showKits = false
    @Published private(set) var lastPrint: UIImage?
    @Published var notice: String?
    /// Cambia a ogni scatto: fa partire l'oscuramento del mirino.
    @Published private(set) var shutterTick = 0
    /// Cambia quando si preme lo scatto senza aver caricato l'otturatore.
    @Published private(set) var windNudge = 0
    @Published var rollFinishedPrompt = false {
        didSet {
            guard locked != nil, rollFinishedPrompt else { return }
            rollFinishedPrompt = false
            lockedPrompt = tr("Rullino finito: hai scattato tutte le %@ pose. Per caricarne un altro apri Rullino.", "\(roll.frames)")
        }
    }
    /// Sezione del corredo aperta, se c'è.
    @Published var openBag: BagTab? {
        didSet {
            guard locked != nil, openBag != nil else { return }
            openBag = nil
            askForApp()
        }
    }
    @Published var showProvini = false {
        didSet {
            guard locked != nil, showProvini else { return }
            showProvini = false
            askForApp()
        }
    }
    /// Sulla schermata di blocco: il cartellino che propone di aprire l'app.
    @Published var lockedPrompt: String?
    /// Il libretto d'istruzioni sopra la fotocamera: compare al primo avvio.
    @Published var showGuide = false
    #if DEBUG
    /// Nelle prove: immagine fissa al posto del mirino, per poter fotografare la schermata.
    @Published var debugFinder: UIImage?
    @Published var debugViewerRequest = 0
    @Published var debugReprintRequest = 0
    @Published var debugKitsRequest = 0
    var debugNoteAnchor: String?
    #endif
    /// L'ottica è più grandangolare di quanto il telefono riesca a inquadrare.
    @Published private(set) var fovLimited = false

    private struct Saved: Codable {
        var cameraID = "nikon-fm2"
        var lensByCamera: [String: String] = [:]
        var rollByCamera: [String: UUID] = [:]
        var filterIDs: [String] = []
        var modeByCamera: [String: String]? = nil
        var aperture = 5.6
        var shutter = 1.0 / 125
    }
    private var saved: Saved { didSet { persistSaved() } }
    private static let savedKey = "corredo.v1"

    /// La macchina aperta dalla schermata di blocco: lavora in una cartella sua, non apre il corredo
    /// e lascia le pose latenti, perché sia l'app a ritirarle e svilupparle.
    struct Locked {
        /// Dove finiscono le pose (la sola cartella in cui iOS lascia scrivere l'estensione).
        var folder: URL
        /// Il corredo com'era nell'app (vedi `kitForLockScreen`).
        var kit: Data?
        /// Porta nell'app vera: iOS chiede prima di sbloccare il telefono.
        var openApp: () -> Void = {}
        /// Lascia all'app il corredo aggiornato: il contapose, soprattutto.
        var leave: (Data) -> Void = { _ in }
    }
    let locked: Locked?
    var isLocked: Bool { locked != nil }

    /// Quello che passa fra l'app e la macchina sulla schermata di blocco.
    private struct LockedKit: Codable {
        var saved: Saved
        var roll: Roll
        var settings: Settings
    }
    private var kitTask: Task<Void, Never>?
    /// Mentre si prepara la macchina le preferenze si posano e basta, senza conseguenze.
    private var settingUp = false
    private var bag = Set<AnyCancellable>()
    /// Rullini le cui pose stanno andando in Foto in questo momento.
    private var releasing = Set<UUID>()
    private var timerTask: Task<Void, Never>?
    private var closeTask: Task<Void, Never>?
    private var labTask: Task<Void, Never>?
    private var openFor: Double?
    private var bulbHeld = false
    private var flashTurn = 0
    private var doubleBusy = false
    /// La prima metà di una doppia esposizione, in attesa della seconda.
    private struct PendingDouble {
        var exposed: Exposed
        var setup: ShotSetup
        var reading: ExposureReading
        var roll: Roll
        var date: Date
        var flash: Bool
    }
    private var pendingDouble: PendingDouble?
    let backup = CloudBackup()

    init(locked: Locked? = nil) {
        self.locked = locked
        let cat = Catalog.shared
        let library = Library(root: locked?.folder)
        self.library = library
        var s = Saved()
        var carried: LockedKit?
        if let locked {
            carried = locked.kit.flatMap { try? JSONDecoder().decode(LockedKit.self, from: $0) }
            if let carried { s = carried.saved }
        } else if let data = UserDefaults.standard.data(forKey: Self.savedKey), let d = try? JSONDecoder().decode(Saved.self, from: data) {
            s = d
        }
        let cam = cat.camera(s.cameraID) ?? cat.camera("nikon-fm2") ?? cat.cameras[0]
        let ln = s.lensByCamera[cam.id].flatMap { cat.lens($0) }.flatMap { l in cat.lenses(for: cam).contains(l) ? l : nil }
            ?? cat.defaultLens(for: cam) ?? cat.lenses[0]
        var r: Roll
        if let carried, carried.roll.cameraID == cam.id {
            // il rullino è quello lasciato in macchina dall'app, col suo contapose
            r = carried.roll
            if let mine = library.roll(r.id) { r.exposed = max(r.exposed, mine.exposed) }
        } else if let id = s.rollByCamera[cam.id], let existing = library.roll(id), existing.cameraID == cam.id,
           Self.stillFits(existing, cam, cat) {
            r = existing
        } else {
            let film = cat.defaultFilm(for: cam)
            let fmt = Formats.get(cam.formats.first ?? "135")
            r = Roll(filmID: film.id, cameraID: cam.id, formatID: fmt.id, frames: cat.frames(for: cam, format: fmt), ei: film.iso)
            s.rollByCamera[cam.id] = r.id
        }
        s.cameraID = cam.id
        camera = cam
        lens = ln
        roll = r
        aperture = Exposure.nearest(s.aperture, in: Exposure.apertures(for: ln))
        shutter = Exposure.nearest(s.shutter, in: Exposure.shutters(for: cam))
        modeByCamera = s.modeByCamera ?? [:]
        filterIDs = s.filterIDs.filter { Filters.get($0) != nil }
        saved = s
        let renderer = (try? FilmEngine()).map { PreviewRenderer(engine: $0) }
        self.renderer = renderer
        if let carried {
            settingUp = true
            settings = carried.settings
            settingUp = false
        }

        library.upsert(r)
        lastPrint = visibleShots.last.flatMap { library.thumbnail($0) }

        phone.onFrame = { [weak renderer] pb in renderer?.push(pb) }
        phone.onMeter = { [weak self] ev in
            DispatchQueue.main.async {
                guard let self else { return }
                let next = self.sceneEV * 0.55 + ev * 0.45
                if abs(next - self.sceneEV) > 0.02 { self.sceneEV = next }
            }
        }
        phone.$moduleTans.sink { [weak self] _ in DispatchQueue.main.async { self?.syncPhoneLens() } }.store(in: &bag)
        phone.$status.sink { [weak self] st in
            DispatchQueue.main.async {
                guard let self else { return }
                if st == .demo { self.renderer?.setStill(self.phone.demoImage) }
            }
        }.store(in: &bag)
        // qualsiasi cambiamento (compresa la luce) aggiorna ciò che il mirino deve mostrare
        objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.refreshPreview() }.store(in: &bag)
        phone.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.refreshPreview() }.store(in: &bag)
        refreshPreview()
        Feel.shared.sounds = settings.sounds
        Feel.shared.haptics = settings.haptics
        Names.chosen = settings.plainNames
        #if DEBUG
        Feel.shared.muted = Snapshots.active
        LabDesk.muted = Snapshots.active || ProcessInfo.processInfo.environment["RULLINO_SELFTEST"] != nil
        #endif
        Feel.shared.warmUp()
        // sulla schermata di blocco c'è la macchina e basta: niente libretto, niente backup, niente camera oscura
        guard locked == nil else { return }
        #if DEBUG
        showGuide = !Snapshots.active && !UserDefaults.standard.bool(forKey: Self.guideKey)
        #else
        showGuide = !UserDefaults.standard.bool(forKey: Self.guideKey)
        #endif
        // il rullino appena caricato va ricordato subito, anche se non si tocca nessuna ghiera
        persistSaved()
        backup.attach(library, enabled: settings.cloudBackup)
        collectLocked()
        Task { [weak self] in self?.resumeDevelopment() }
        LockScreen.watch { [weak self] in self?.collectLocked() }
    }

    private static let guideKey = "libretto.visto"

    /// Un rullino lasciato in macchina si ritrova com'era. Se però è ancora vergine e la sua pellicola
    /// in quella fotocamera non può stare (il catalogo è cambiato), se ne carica uno giusto.
    private static func stillFits(_ roll: Roll, _ camera: Camera, _ catalog: Catalog) -> Bool {
        roll.exposed > 0 || catalog.films(for: camera).contains { $0.id == roll.filmID }
    }

    func closeGuide() {
        let first = !UserDefaults.standard.bool(forKey: Self.guideKey)
        showGuide = false
        UserDefaults.standard.set(true, forKey: Self.guideKey)
        // la prima volta, chiuso il libretto, si sceglie da dove cominciare
        if first, library.shots.isEmpty, roll.exposed == 0 { showKits = true }
    }

    private func persistSaved() {
        leaveKit()
        guard locked == nil else { return }
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: Self.savedKey) }
    }

    // MARK: - Schermata di blocco

    /// Il corredo com'è adesso, da lasciare alla macchina sulla schermata di blocco.
    func kitForLockScreen() -> Data? {
        try? JSONEncoder().encode(LockedKit(saved: saved, roll: roll, settings: settings))
    }

    /// Lascia il corredo dove l'altra metà (l'estensione, o l'app al ritorno) lo ritrova.
    private func leaveKit() {
        kitTask?.cancel()
        // sulla schermata di blocco il telefono può spegnersi da un momento all'altro: lì si scrive subito
        let wait: UInt64 = locked == nil ? 400_000_000 : 0
        kitTask = Task { [weak self] in
            if wait > 0 { try? await Task.sleep(nanoseconds: wait) }
            guard let self, !Task.isCancelled, let data = self.kitForLockScreen() else { return }
            if let locked = self.locked { locked.leave(data) } else { LockScreen.leave(data) }
        }
    }

    private func askForApp() {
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

    // MARK: - Ciò che è montato

    var film: FilmStock { Films.get(roll.filmID) ?? Films.all[0] }
    var format: FilmFormat { Formats.get(roll.formatID) }
    var filters: [LensFilter] { filterIDs.compactMap { Filters.get($0) } }
    var lensOptions: [Lens] { catalog.lenses(for: camera) }
    var apertures: [Double] { Exposure.apertures(for: lens) }
    var shutters: [Double] { Exposure.shutters(for: camera) }
    var developer: Developer? { Developers.resolve(roll.development, film: film) }
    /// Rapporto larghezza / altezza del fotogramma a telefono dritto.
    var frameAspect: CGFloat { CGFloat(format.h / format.w) }
    /// Le pose restano latenti finché non si sviluppa il rullino intero. Mai con le istantanee, che si sviluppano da sé.
    var deferred: Bool { settings.developWhenFinished && film.category != .instant }
    /// Pose del rullino in macchina ancora da sviluppare.
    var latentCount: Int { library.latent(in: roll.id).count }
    /// Le fotografie del rullino in macchina non si possono ancora guardare.
    var hiddenUntilDeveloped: Bool { latentCount > 0 || isAtLab(roll) }

    /// I modi di esposizione che questa fotocamera offre, nell'ordine del selettore.
    var availableModes: [ExposureMode] {
        if camera.fixedExposure != nil { return [.fixed] }
        let all: [ExposureMode] = [.program, .aperturePriority, .shutterPriority, .manual]
        if settings.allModes { return all }
        let native = all.filter { camera.modes.contains($0.letter) }
        return native.isEmpty ? [.program] : native
    }

    var mode: ExposureMode {
        let all = availableModes
        if let letter = modeByCamera[camera.id], let chosen = all.first(where: { $0.letter == letter }) { return chosen }
        // la prima volta: il modo per cui la macchina è nata
        return all.first { camera.modes.first == $0.letter } ?? all[0]
    }

    func select(mode new: ExposureMode) {
        guard availableModes.contains(new), new != mode else { return }
        modeByCamera[camera.id] = new.letter
        compensation = 0
    }

    /// Come questa marca chiamava il modo sulla ghiera.
    func label(for m: ExposureMode) -> String {
        let canonStyle = camera.brand == "Canon" || camera.brand == "Pentax"
        switch m {
        case .aperturePriority: return canonStyle ? "Av" : "A"
        case .shutterPriority: return canonStyle ? "Tv" : "S"
        default: return m.letter
        }
    }

    /// Luce tolta dai filtri montati, in stop.
    var filterStops: Double { filters.reduce(0) { $0 + $1.stops } }

    /// Tempo, diaframma ed errore di esposizione con la luce di adesso.
    var reading: ExposureReading {
        let ei = Double(roll.ei), fs = filterStops, ev = sceneEV
        let sh = camera.shutter
        let longest = max(sh.slowest, 8)
        switch mode {
        case .fixed:
            let fx = camera.fixedExposure!
            return .init(aperture: fx.aperture, shutter: fx.shutter,
                         delta: Exposure.meterDelta(sceneEV: ev, ei: ei, aperture: fx.aperture, shutter: fx.shutter, filterStops: fs))
        case .manual:
            // in posa B il tempo lo decide il dito: finché non si scatta, l'esposimetro non ha niente da dire
            if Exposure.isBulb(shutter) { return .init(aperture: aperture, shutter: shutter, delta: 0) }
            return .init(aperture: aperture, shutter: shutter,
                         delta: Exposure.meterDelta(sceneEV: ev, ei: ei, aperture: aperture, shutter: shutter, filterStops: fs))
        case .aperturePriority:
            let ideal = Exposure.idealShutter(sceneEV: ev, ei: ei, aperture: aperture, filterStops: fs, compensation: compensation)
            let t = min(max(ideal, sh.fastest), longest)
            return .init(aperture: aperture, shutter: t, delta: compensation + log2(t / ideal))
        case .shutterPriority:
            // la posa B è solo del manuale: qui vale il tempo più lungo della ghiera
            let shutter = Exposure.isBulb(self.shutter) ? sh.slowest : self.shutter
            let need = pow(2, ev - fs + log2(ei / 100) - compensation)
            let ideal = (shutter * need).squareRoot()
            let n = min(max(ideal, lens.maxAperture), lens.minAperture)
            return .init(aperture: n, shutter: shutter, delta: compensation + 2 * log2(ideal / n))
        case .program:
            let need = pow(2, ev - fs + log2(ei / 100) - compensation)
            let n = min(max((need / 125).squareRoot(), lens.maxAperture), lens.minAperture)
            let ideal = n * n / need
            let t = min(max(ideal, sh.fastest), longest)
            return .init(aperture: n, shutter: t, delta: compensation + log2(t / ideal))
        }
    }

    private func makeSetup(_ reading: ExposureReading) -> ShotSetup {
        var s = ShotSetup(camera: camera, lens: lens, film: film, format: format, aperture: reading.aperture)
        s.exposureDelta = reading.delta
        s.eiStops = log2(Double(roll.ei) / Double(max(film.iso, 1)))
        s.development = roll.development
        s.expired = roll.expired
        s.filters = filters
        return s
    }

    private func refreshPreview() {
        var s = makeSetup(reading)
        s.filmPreview = settings.filmPreview
        s.mirrorFinder = settings.mirrorFinder
        s.uprightRotation = Double(phone.extraRotation)
        s.seed = roll.seed &+ UInt64(roll.exposed)
        renderer?.update(setup: s, tanHalfLong: phone.tanHalfLong)
    }

    #if DEBUG
    /// Nelle prove: la luce della scena la decide la prova.
    func debugSet(sceneEV ev: Double) { sceneEV = ev }

    func debugRenderFinder() {
        guard let renderer, let img = phone.demoImage else { return }
        var s = makeSetup(reading)
        s.filmPreview = settings.filmPreview
        s.mirrorFinder = settings.mirrorFinder
        s.seed = roll.seed &+ UInt64(roll.exposed)
        let info = SourceInfo(width: img.width, height: img.height, tanHalfLong: phone.tanHalfLong)
        let recipe = RecipeBuilder.build(s, source: info, portrait: true)
        let h = 1400, w = max(16, Int(1400 * frameAspect))
        debugFinder = (try? renderer.engine.develop(img, recipe: recipe, width: w, height: h)).map { UIImage(cgImage: $0) }
    }
    #endif

    /// Sceglie l'obiettivo del telefono: il più stretto che contiene ancora tutto il campo dell'ottica simulata.
    private func syncPhoneLens() {
        let tans = phone.moduleTans
        guard !tans.isEmpty else { return }
        let fits = tans.filter {
            !RecipeBuilder.crop(focal: lens.focal, format: format, portrait: true,
                                source: SourceInfo(width: 3, height: 4, tanHalfLong: $0)).limited
        }
        let limited = fits.isEmpty
        if fovLimited != limited { fovLimited = limited }
        phone.use(tan: fits.min() ?? tans.max()!)
        syncDepth()
    }

    /// Le distanze si misurano solo se servono: sfocato acceso e un'ottica che, tutta aperta, sfocherebbe davvero.
    private func syncDepth() {
        phone.measureDepth(settings.lensBlur && settings.measuredBlur && Defocus.worthMeasuring(lens: lens, format: format))
    }

    // MARK: - Scelte

    func select(camera new: Camera) {
        guard new.id != camera.id else { return }
        putDown()
        // il lampeggiatore resta sulla macchina che si posa
        flashOn = false
        saved.cameraID = new.id
        camera = new
        let ln = saved.lensByCamera[new.id].flatMap { catalog.lens($0) }.flatMap { l in catalog.lenses(for: new).contains(l) ? l : nil }
            ?? catalog.defaultLens(for: new) ?? lens
        lens = ln
        if let id = saved.rollByCamera[new.id], let existing = library.roll(id), Self.stillFits(existing, new, catalog) {
            roll = existing
        } else {
            let film = catalog.films(for: new).contains(self.film) ? self.film : catalog.defaultFilm(for: new)
            let fmt = Formats.get(new.formats.first ?? "135")
            let r = Roll(filmID: film.id, cameraID: new.id, formatID: fmt.id, frames: catalog.frames(for: new, format: fmt), ei: film.iso)
            roll = r
            saved.rollByCamera[new.id] = r.id
            library.upsert(r)
        }
        aperture = Exposure.nearest(aperture, in: Exposure.apertures(for: ln))
        shutter = Exposure.nearest(shutter, in: Exposure.shutters(for: new))
        compensation = 0
        needsWind = false
        syncPhoneLens()
    }

    func select(lens new: Lens) {
        guard new.id != lens.id else { return }
        lens = new
        saved.lensByCamera[camera.id] = new.id
        aperture = Exposure.nearest(aperture, in: Exposure.apertures(for: new))
        syncPhoneLens()
    }

    /// Riavvolge il rullino in macchina e ne carica uno nuovo.
    func load(film new: FilmStock, format formatID: String? = nil) {
        putDown()
        var old = roll
        if old.exposed > 0 {
            old.finishedAt = Date()
            library.upsert(old)
            // riavvolto: quello che c'è sopra va a sviluppare
            developRoll(old.id)
        }
        let fmt = Formats.get(formatID ?? roll.formatID)
        var r = Roll(filmID: new.id, cameraID: camera.id, formatID: fmt.id, frames: catalog.frames(for: camera, format: fmt), ei: new.iso)
        if new.id == old.filmID {
            // stessa pellicola: si tengono le abitudini di sviluppo
            r.ei = old.ei
            r.development = old.development
            r.expired = old.expired
        }
        roll = r
        saved.rollByCamera[camera.id] = r.id
        library.upsert(r)
        library.prune(keeping: Set(saved.rollByCamera.values))
        needsWind = false
        refreshLastPrint()
        syncPhoneLens()
    }

    /// Cambia dorso/formato: a rullino iniziato significa caricarne un altro.
    func select(format id: String) {
        guard id != roll.formatID, camera.formats.contains(id) else { return }
        if roll.exposed > 0 {
            load(film: film, format: id)
        } else {
            let fmt = Formats.get(id)
            roll.formatID = id
            roll.frames = catalog.frames(for: camera, format: fmt)
            library.upsert(roll)
            syncPhoneLens()
        }
    }

    func updateRoll(_ change: (inout Roll) -> Void) {
        var r = roll
        change(&r)
        if r.development.developerID != nil, Developers.get(r.development.developerID!) == nil { r.development.developerID = nil }
        roll = r
        library.upsert(r)
    }

    func toggle(filter id: String) {
        if let i = filterIDs.firstIndex(of: id) {
            filterIDs.remove(at: i)
        } else {
            if filterIDs.count >= 3 { filterIDs.removeFirst() }   // più di tre filtri impilati non si avvitano
            filterIDs.append(id)
        }
        saved.filterIDs = filterIDs
    }

    func clearFilters() {
        filterIDs = []
        saved.filterIDs = []
    }

    func setFilters(_ ids: [String]) {
        filterIDs = Array(ids.filter { Filters.get($0) != nil }.prefix(3))
        saved.filterIDs = filterIDs
    }

    // MARK: - Corredi

    /// Tutti i corredi: prima quelli pronti, poi quelli salvati da chi usa l'app.
    var allKits: [Kit] { Kits.builtin + kits }

    /// Prendere questo corredo vorrebbe dire riavvolgere un rullino già iniziato?
    func kitRewinds(_ kit: Kit) -> Bool {
        guard let id = kit.cameraID == camera.id ? roll.id : saved.rollByCamera[kit.cameraID], let r = library.roll(id) else { return false }
        return r.exposed > 0 && (r.filmID != kit.filmID || (kit.formatID != nil && kit.formatID != r.formatID))
    }

    /// Mette in mano un corredo. Con `keepRoll` il rullino che c'è in macchina resta dov'è.
    func take(_ kit: Kit, keepRoll: Bool = false) {
        guard let cam = catalog.camera(kit.cameraID) else { return }
        select(camera: cam)
        if let id = kit.lensID, let l = catalog.lens(id), catalog.lenses(for: cam).contains(l) { select(lens: l) }
        setFilters(kit.filterIDs)
        guard !keepRoll, let film = Films.get(kit.filmID), catalog.films(for: cam).contains(where: { $0.id == film.id }) else { return }
        let fmt = kit.formatID.flatMap { cam.formats.contains($0) ? $0 : nil } ?? roll.formatID
        if roll.filmID != film.id || fmt != roll.formatID || roll.exposed > 0 { load(film: film, format: fmt) }
        updateRoll { r in
            r.ei = kit.ei ?? film.iso
            r.development = kit.development ?? Development()
        }
    }

    /// Salva come corredo quello che si ha in mano adesso.
    func saveKit(named name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let kit = Kit(id: UUID().uuidString, name: clean.isEmpty ? Names.camera(camera) : String(clean.prefix(40)), note: "",
                      cameraID: camera.id, lensID: lens.id, filmID: film.id, formatID: roll.formatID, filterIDs: filterIDs,
                      development: roll.development.isStandard ? nil : roll.development, ei: roll.ei == film.iso ? nil : roll.ei)
        kits.append(kit)
    }

    func rename(kit id: String, to name: String) {
        let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let i = kits.firstIndex(where: { $0.id == id }) else { return }
        kits[i].name = String(clean.prefix(40))
    }

    func delete(kit id: String) { kits.removeAll { $0.id == id } }

    /// I nomi scritti a mano sono cambiati: le schede vanno ridisegnate.
    func namesChanged() { objectWillChange.send() }

    /// Il corredo che corrisponde a quello che si ha in mano, se ce n'è uno.
    var kitInHand: Kit? {
        allKits.first { $0.cameraID == camera.id && $0.filmID == film.id && ($0.lensID == nil || $0.lensID == lens.id) }
    }

    /// Prima di cambiare macchina o rullino: si ferma l'autoscatto, si richiude l'otturatore,
    /// e una doppia esposizione rimasta a metà resta una posa sola.
    private func putDown() {
        cancelTimer()
        if shutterOpen { closeShutter() }
        if doubleExposure { doubleExposure = false } else { finishPendingDouble() }
    }

    // MARK: - Scatto

    func wind() {
        guard needsWind else { return }
        needsWind = false
        Feel.shared.wound(sheet: camera.type == "large-format")
    }

    /// Una pressione e un rilascio insieme.
    func shoot() {
        shutterDown()
        shutterUp()
    }

    /// Il pulsante di scatto va giù.
    func shutterDown() {
        if countdown != nil {
            // l'autoscatto sta correndo: una seconda pressione lo ferma
            cancelTimer()
            return
        }
        guard !shutterOpen, ready() else { return }
        if selfTimer, camera.hasSelfTimer {
            startTimer()
        } else if mode == .manual, Exposure.isBulb(shutter) {
            openShutter(for: nil)
        } else {
            release()
        }
    }

    /// Il pulsante di scatto torna su: in posa B l'otturatore si richiude.
    func shutterUp() {
        if shutterOpen, bulbHeld { closeShutter() }
    }

    /// Si può scattare adesso? Se no, dice perché.
    private func ready() -> Bool {
        if roll.isFinished {
            rollFinishedPrompt = true
            return false
        }
        if needsWind {
            if camera.manualAdvance, settings.manualWind {
                windNudge += 1
                Feel.shared.refuse()
                return false
            }
            // non c'è una leva da tirare: lo scatto non può restare bloccato
            needsWind = false
        }
        guard phone.status == .running || phone.status == .demo else {
            notice = "La fotocamera non è pronta."
            return false
        }
        // la prima metà di una doppia esposizione sta ancora arrivando sulla pellicola
        return !doubleBusy
    }

    private func release() {
        let t = reading.shutter
        if Exposure.isBulb(t) {
            // con l'autoscatto nessuno tiene premuto: la posa B dura un secondo
            openShutter(for: 1)
        } else if t >= 1 {
            openShutter(for: t)
        } else {
            expose(long: nil)
        }
    }

    // MARK: Autoscatto

    private func startTimer() {
        countdown = 10
        Feel.shared.play(.timer)
        timerTask = Task { [weak self] in
            for left in stride(from: 9, through: 0, by: -1) {
                try? await Task.sleep(nanoseconds: 1_000_000_000)
                guard let self, !Task.isCancelled, self.countdown != nil else { return }
                self.countdown = left
            }
            guard let self, !Task.isCancelled else { return }
            self.countdown = nil
            self.selfTimer = false
            if self.ready() { self.release() }
        }
    }

    func cancelTimer() {
        guard countdown != nil else { return }
        timerTask?.cancel()
        timerTask = nil
        countdown = nil
        Feel.shared.hush()
    }

    // MARK: Posa B e tempi lunghi

    /// Apre l'otturatore e lo lascia aperto: per `seconds`, oppure finché si tiene premuto (posa B).
    private func openShutter(for seconds: Double?) {
        shutterOpen = true
        bulbHeld = seconds == nil
        openedAt = Date()
        openFor = seconds
        Feel.shared.play(.open)
        phone.beginLongExposure()
        // la posa B non resta aperta all'infinito: dopo due minuti si richiude da sé
        let limit = seconds ?? 120
        closeTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(limit * 1_000_000_000))
            guard !Task.isCancelled else { return }
            self?.closeShutter()
        }
    }

    private func closeShutter() {
        guard shutterOpen, let openedAt else { return }
        closeTask?.cancel()
        closeTask = nil
        let held = openFor ?? max(0.1, Date().timeIntervalSince(openedAt))
        shutterOpen = false
        bulbHeld = false
        self.openedAt = nil
        Feel.shared.play(.close)
        expose(long: held)
    }

    // MARK: Flash

    private func flashSwitched() {
        flashTurn += 1
        flashReady = false
        guard flashOn else { return }
        if camera.takesFlash {
            // un lampeggiatore montato sulla slitta: la prima cosa da sapere è fino a che tempo sincronizza
            if let sync = camera.flashSync {
                notice = tr("Lampeggiatore sulla slitta. Le tendine sincronizzano fino a %@: con un tempo più rapido la macchina scende lì.",
                            Exposure.label(shutter: sync))
            } else {
                notice = tr("Lampeggiatore montato. L'otturatore centrale sincronizza a tutti i tempi.")
            }
        }
        chargeFlash()
    }

    /// Il condensatore si carica: il fischio sale, poi si accende la spia.
    private func chargeFlash() {
        let turn = flashTurn
        Feel.shared.play(.flashCharge)
        Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_500_000_000)
            guard let self, self.flashOn, self.flashTurn == turn else { return }
            self.flashReady = true
        }
    }

    // MARK: Doppia esposizione

    /// La leva è tornata a riposo (o si cambia rullino) con una sola esposizione fatta: resta una posa normale.
    private func finishPendingDouble() {
        guard let p = pendingDouble else { return }
        pendingDouble = nil
        doublePending = false
        guard roll.id == p.roll.id, !roll.isFinished else { return }
        let frame = roll.exposed + 1
        roll.exposed = frame
        library.upsert(roll)
        developing += 1
        Task {
            do {
                try await finish(p.exposed, setup: p.setup, reading: p.reading, delta: p.reading.delta, roll: p.roll, frame: frame,
                                 date: p.date, flash: p.flash, double: false)
            } catch {
                notice = error.localizedDescription
            }
            developing -= 1
        }
    }

    // MARK: Esposizione

    /// Lo scatto vero e proprio.
    /// - Parameter long: l'otturatore è rimasto aperto per questi secondi (posa B, tempi lunghi); nil = scatto normale.
    private func expose(long: Double?) {
        var reading = self.reading
        if let long, Exposure.isBulb(reading.shutter) || bulbWasHeld(long) {
            // in posa B il tempo lo decide il dito: l'errore di esposizione si conosce solo adesso
            reading.shutter = long
            reading.delta = Exposure.meterDelta(sceneEV: sceneEV, ei: Double(roll.ei), aperture: reading.aperture, shutter: long,
                                                filterStops: filterStops)
        }
        let withFlash = flashOn && flashReady && long == nil
        if withFlash {
            if let sync = camera.flashSync, reading.shutter < sync {
                // la tendina non sincronizza più in fretta di così: il tempo sale da solo al sincro
                reading.delta += log2(sync / reading.shutter)
                reading.shutter = sync
            }
            // il lampo porta comunque il soggetto all'esposizione giusta
            reading.delta = max(reading.delta, compensation)
        }

        var setup = makeSetup(reading)
        setup.seed = UInt64.random(in: 1...UInt64.max)
        if settings.lightLeaks, camera.lightLeak > 0, Double.random(in: 0...1) < camera.lightLeak * 1.4 {
            setup.leak = camera.lightLeak * Double.random(in: 0.4...1)
        }

        // doppia esposizione: la prima non fa avanzare la pellicola, la seconda chiude il fotogramma
        let pending = pendingDouble
        let first = pending == nil && doubleExposure && camera.allowsDouble
        if pending != nil {
            pendingDouble = nil
            doublePending = false
            doubleExposure = false
        }
        let rollNow = roll
        let frame = roll.exposed + 1
        if first {
            doubleBusy = true
        } else {
            roll.exposed = frame
            library.upsert(roll)
        }
        if camera.manualAdvance, settings.manualWind, first || !roll.isFinished { needsWind = true }

        // dopo lo scatto: l'istantanea esce, il motore trascina, oppure la pellicola avanza da sé
        let tail: MechSound? = first ? nil
            : camera.type == "instant" ? .eject
            : !camera.manualAdvance ? .motor
            : !settings.manualWind ? (camera.type == "large-format" ? .sheet : .stroke)
            : nil
        if long == nil {
            shutterTick += 1
            Feel.shared.shot(voice: camera.shutterVoice, seconds: reading.shutter, then: tail)
        } else if let tail {
            Feel.shared.play(tail, after: 0.3)
        }
        if withFlash {
            Feel.shared.play(.flashPop)
            flashReady = false
            flashTurn += 1
            let turn = flashTurn
            Task { [weak self] in
                try? await Task.sleep(nanoseconds: 500_000_000)
                guard let self, self.flashOn, self.flashTurn == turn else { return }
                self.chargeFlash()
            }
        }
        developing += 1

        let detail = RecipeBuilder.crop(focal: lens.focal, format: format, portrait: true,
                                        source: SourceInfo(width: 3, height: 4, tanHalfLong: phone.tanHalfLong)).crop
        let zoom = 0.5 / Double(max(detail.z, detail.w))
        // con i rumori accesi parla la macchina, non il telefono (dove iOS lo permette)
        let quiet = settings.sounds
        let blur = settings.lensBlur
        let demo = phone.status == .demo

        Task {
            // se il telefono viene bloccato subito dopo lo scatto, lo sviluppo ha ancora qualche secondo per finire
            let pass = BackgroundPass("sviluppo")
            defer { pass.end() }
            do {
                let photo = long == nil ? try await phone.capture(detail: zoom, quiet: quiet, flash: withFlash)
                                        : try await phone.endLongExposure()
                var exposed = try await darkroom.expose(photo, focal: setup.lens.focal, format: setup.format)
                if withFlash, demo { exposed.image = Darkroom.fakeFlash(exposed.image) }
                if blur {
                    exposed.image = await Defocus.apply(to: exposed.image, lens: setup.lens, format: setup.format,
                                                        aperture: reading.aperture, over: exposed.geometry.over,
                                                        depth: exposed.depth, phoneTan: exposed.geometry.tanHalfLong)
                    exposed.depth = nil
                }
                let date = Date()
                if first {
                    pendingDouble = PendingDouble(exposed: exposed, setup: setup, reading: reading, roll: rollNow, date: date, flash: withFlash)
                    doublePending = true
                    doubleBusy = false
                    developing -= 1
                    return
                }
                var delta = reading.delta
                if let p = pending {
                    // la luce delle due esposizioni si somma sul fotogramma
                    let ga = pow(2, p.reading.delta), gb = pow(2, delta)
                    let a = p.exposed.image, b = exposed.image
                    let mixed = await Task.detached(priority: .userInitiated) { Darkroom.blend(a, b, weight: gb / (ga + gb)) }.value
                    if let mixed {
                        exposed = Exposed(image: mixed, geometry: p.exposed.geometry)
                        delta = log2(ga + gb)
                    }
                }
                setup.exposureDelta = delta
                try await finish(exposed, setup: setup, reading: reading, delta: delta, roll: rollNow, frame: frame, date: date,
                                 flash: withFlash || (pending?.flash ?? false), double: pending != nil)
            } catch {
                doubleBusy = false
                // lo scatto non è riuscito: la posa non va persa
                if !first, roll.id == rollNow.id, roll.exposed == frame {
                    roll.exposed = frame - 1
                    library.upsert(roll)
                    needsWind = false
                }
                notice = error.localizedDescription
            }
            developing -= 1
        }
    }

    /// Un tempo lungo scelto sulla ghiera non è una posa B: lì l'errore di esposizione è già quello letto.
    private func bulbWasHeld(_ long: Double) -> Bool { openFor == nil && long > 0 }

    /// La posa è sulla pellicola: si archivia il negativo e, se le fotografie si vogliono subito, la si stampa.
    private func finish(_ exposed: Exposed, setup: ShotSetup, reading: ExposureReading, delta: Double, roll rollNow: Roll, frame: Int,
                        date: Date, flash: Bool, double: Bool) async throws {
        let id = UUID()
        let folder = Library.folder(for: rollNow.id)
        try FileManager.default.createDirectory(at: library.url(folder), withIntermediateDirectories: true)
        // sulla schermata di blocco le pose restano latenti: le sviluppa l'app, quando le ritira
        let immediate = locked == nil && (!settings.developWhenFinished || setup.film.category == .instant)
        let keep = settings.keepNegatives || !immediate
        let negative = Negative(id: id, rollID: rollNow.id, frame: frame, date: date, cameraID: setup.camera.id, lensID: setup.lens.id,
                                filmID: setup.film.id, formatID: setup.format.id, aperture: reading.aperture, shutter: reading.shutter,
                                delta: delta, ei: rollNow.ei, expired: rollNow.expired, filters: setup.filters.map(\.id), leak: setup.leak,
                                seed: setup.seed, geometry: exposed.geometry,
                                file: "\(folder)/\(String(format: "%02d", frame))-\(id.uuidString.prefix(8))-n.heic",
                                flash: flash ? true : nil, double: double ? true : nil)
        if keep {
            let image = exposed.image
            let data = await Task.detached(priority: .userInitiated) { Darkroom.negativeData(image) }.value
            guard let data else { throw DarkroomError.encode }
            try data.write(to: library.url(negative.file), options: .atomic)
            library.add(negative)
        }
        guard immediate else { return }
        let development = library.roll(rollNow.id)?.development ?? rollNow.development
        let shot = try await printFrame(negative, image: exposed.image, development: development, printStops: 0, border: settings.border,
                                        replacing: nil, keepsNegative: keep)
        refreshLastPrint()
        if settings.saveToPhotos { copyToPhotos(shot) }
    }

    /// Sviluppa e stampa un negativo. Se `old` c'è, la nuova stampa prende il suo posto.
    @discardableResult
    private func printFrame(_ n: Negative, image: CGImage?, development: Development, printStops: Double, border: BorderStyle,
                            replacing old: Shot?, keepsNegative: Bool = true) async throws -> Shot {
        guard let cam = catalog.camera(n.cameraID), let lens = catalog.lens(n.lensID), let film = Films.get(n.filmID) else {
            throw DarkroomError.lostNegative
        }
        let source: CGImage
        if let image {
            source = image
        } else {
            let url = library.url(n.file)
            guard let loaded = await Task.detached(priority: .userInitiated, operation: { Darkroom.loadNegative(url) }).value else {
                throw DarkroomError.lostNegative
            }
            source = loaded
        }
        var s = ShotSetup(camera: cam, lens: lens, film: film, format: Formats.get(n.formatID), aperture: n.aperture)
        s.exposureDelta = n.delta
        s.eiStops = log2(Double(n.ei) / Double(max(film.iso, 1)))
        s.development = development
        s.expired = n.expired
        s.filters = n.filters.compactMap { Filters.get($0) }
        s.leak = n.leak
        s.seed = n.seed
        s.uprightRotation = Double(n.geometry.rotation)
        s.printStops = printStops
        let job = PrintJob(image: source, geometry: n.geometry, setup: s, frame: n.frame, date: n.date, aperture: n.aperture,
                           shutter: n.shutter, ei: n.ei, border: border, dateStamp: settings.dateStamp, flash: n.flash ?? false)
        let result = try await develop(job)

        let folder = Library.folder(for: n.rollID)
        try FileManager.default.createDirectory(at: library.url(folder), withIntermediateDirectories: true)
        let stem = "\(folder)/\(String(format: "%02d", n.frame))-\(UUID().uuidString.prefix(8))"
        try result.jpeg.write(to: library.url(stem + ".jpg"), options: .atomic)
        try result.thumb.write(to: library.url(stem + "-p.jpg"), options: .atomic)
        var shot = Shot(id: old?.id ?? UUID(), rollID: n.rollID, frame: n.frame, date: n.date, cameraID: n.cameraID, lensID: n.lensID,
                        filmID: n.filmID, formatID: n.formatID, aperture: n.aperture, shutter: n.shutter, delta: n.delta,
                        filters: n.filters, width: result.width, height: result.height, file: stem + ".jpg", thumb: stem + "-p.jpg")
        shot.negativeID = keepsNegative ? n.id : nil
        shot.development = development
        shot.ei = n.ei
        shot.printStops = printStops == 0 ? nil : printStops
        shot.border = border
        shot.flash = n.flash
        shot.double = n.double
        if old != nil { library.replace(shot) } else { library.add(shot) }
        return shot
    }

    /// Sviluppa una posa. In secondo piano iOS toglie la scheda grafica: se lo sviluppo fallisce,
    /// si riprova una volta quando l'app è di nuovo davanti.
    private func develop(_ job: PrintJob) async throws -> DevelopedPhoto {
        do {
            return try await darkroom.develop(job)
        } catch {
            #if !RULLINO_ESTENSIONE
            while UIApplication.shared.applicationState != .active {
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
            #endif
            return try await darkroom.develop(job)
        }
    }

    // MARK: - Sviluppo del rullino

    /// Sviluppa tutte le pose ancora latenti di un rullino, con le scelte di camera oscura che ha in questo momento.
    /// Con l'attesa del laboratorio accesa, le fotografie si vedono solo all'ora del ritiro.
    func developRoll(_ id: UUID) {
        guard rollProgress[id] == nil, var r = library.roll(id) else { return }
        let pending = library.latent(in: id)
        guard !pending.isEmpty else { return }
        let instant = Films.get(r.filmID)?.category == .instant
        if settings.lab, !instant, r.labReadyAt == nil {
            let ready = settings.labWait.ready()
            r.labReadyAt = ready
            r.labDelivered = false
            LabDesk.schedule(roll: r, at: ready)
        }
        if r.developedAt == nil { r.developedAt = Date() }
        library.upsert(r)
        if r.id == roll.id { roll = r }
        rollProgress[id] = 0
        let development = r.development
        let border = settings.border
        Task {
            let pass = BackgroundPass("sviluppo del rullino")
            defer { pass.end() }
            var done = 0
            for n in pending {
                do {
                    try await printFrame(n, image: nil, development: development, printStops: 0, border: border, replacing: nil)
                    if !settings.keepNegatives, let stored = library.negative(n.id) {
                        // i negativi non si conservano: resta la stampa
                        library.remove(stored)
                    }
                } catch {
                    notice = error.localizedDescription
                    break
                }
                done += 1
                rollProgress[id] = Double(done) / Double(pending.count)
            }
            rollProgress[id] = nil
            watchLab()
            releaseToPhotos(roll: id)
        }
    }

    /// Il rullino è dal laboratorio e non è ancora l'ora del ritiro.
    func isAtLab(_ r: Roll) -> Bool {
        guard settings.lab, let ready = r.labReadyAt else { return false }
        return ready > Date()
    }

    /// Le fotografie che si possono già guardare.
    var visibleShots: [Shot] {
        let away = Set(library.rolls.filter { isAtLab($0) }.map(\.id))
        return away.isEmpty ? library.shots : library.shots.filter { !away.contains($0.rollID) }
    }

    private func refreshLastPrint() {
        lastPrint = visibleShots.last.flatMap { library.thumbnail($0) }
    }

    /// Tiene d'occhio l'ora del prossimo ritiro, e consegna ciò che è già pronto.
    func watchLab() {
        labTask?.cancel()
        labTask = nil
        var delivered = 0
        for r in library.rolls where r.labReadyAt != nil && r.labDelivered != true && !isAtLab(r) && rollProgress[r.id] == nil {
            var done = r
            done.labDelivered = true
            library.upsert(done)
            if done.id == roll.id { roll = done }
            releaseToPhotos(roll: r.id)
            if settings.lab { delivered += 1 }
        }
        refreshLastPrint()
        if delivered > 0 { notice = "Il laboratorio ha consegnato le fotografie." }
        guard settings.lab, let next = library.rolls.compactMap(\.labReadyAt).filter({ $0 > Date() }).min() else { return }
        labTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: UInt64(max(1, next.timeIntervalSinceNow + 0.5) * 1_000_000_000))
            guard let self, !Task.isCancelled else { return }
            self.objectWillChange.send()
            self.watchLab()
        }
    }

    /// Riprende quello che era rimasto a metà: sviluppi interrotti, rullini riavvolti e mai sviluppati.
    func resumeDevelopment() {
        for id in library.rollsWithLatent {
            guard let r = library.roll(id) else { continue }
            if !settings.developWhenFinished || r.developedAt != nil || r.finishedAt != nil { developRoll(id) }
        }
        watchLab()
    }

    /// Ristampa una fotografia dal suo negativo: altra carta, altro viraggio, più chiara o più scura.
    func reprint(_ shot: Shot, grade: Int, toning: Toning, printStops: Double, border: BorderStyle) async -> Bool {
        guard let id = shot.negativeID, let n = library.negative(id) else {
            notice = DarkroomError.lostNegative.errorDescription
            return false
        }
        var dev = shot.development ?? library.roll(shot.rollID)?.development ?? Development()
        dev.paperGrade = grade
        dev.toning = toning
        developing += 1
        defer { developing -= 1 }
        do {
            try await printFrame(n, image: nil, development: dev, printStops: printStops, border: border, replacing: shot)
            refreshLastPrint()
            return true
        } catch {
            notice = error.localizedDescription
            return false
        }
    }

    // MARK: - Foto del telefono

    /// Copia in Foto la posa appena stampata.
    private func copyToPhotos(_ shot: Shot) {
        guard settings.saveToPhotos else { return }
        Task {
            guard let data = try? Data(contentsOf: library.url(shot.file)) else { return }
            if let problem = await PhotoSaver.save(data) { notice = problem } else { library.markInPhotos(shot.id) }
        }
    }

    /// Le pose di un rullino sviluppato tutto insieme arrivano in Foto quando si possono guardare.
    private func releaseToPhotos(roll id: UUID) {
        guard settings.saveToPhotos, !releasing.contains(id), let r = library.roll(id), !isAtLab(r) else { return }
        releasing.insert(id)
        Task {
            defer { releasing.remove(id) }
            // si rilegge l'elenco a ogni giro: nel frattempo può essere finita di sviluppare un'altra posa
            while let shot = library.shots(in: id).first(where: { $0.inPhotos != true }) {
                if let data = try? Data(contentsOf: library.url(shot.file)), let problem = await PhotoSaver.save(data) {
                    notice = problem
                    return
                }
                library.markInPhotos(shot.id)
            }
        }
    }

    /// Butta via una fotografia e aggiorna il provino che spunta dal dorso.
    func delete(_ shot: Shot) {
        library.delete(shot)
        refreshLastPrint()
    }
}
