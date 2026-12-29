import SwiftUI
import Combine

/// Lo stato dell'app: che cosa c'è in mano (macchina, ottica, rullino), come è regolata, che luce c'è.
@MainActor
final class AppState: ObservableObject {
    let catalog = Catalog.shared
    let library: Library
    let phone = CameraController()
    let darkroom = Darkroom()
    let renderer: PreviewRenderer?

    @Published var camera: Camera { didSet { if camera.id != oldValue.id { refreshOwnSounds() } } }
    /// I rumori che la macchina in mano ha di suo, registrati da chi usa l'app.
    @Published var ownSounds: Set<SoundSlot> = []
    @Published var lens: Lens
    @Published var roll: Roll { didSet { if roll != oldValue { leaveKit() } } }
    @Published var aperture: Double { didSet { saved.aperture = aperture } }
    @Published var shutter: Double { didSet { saved.shutter = shutter } }
    /// Il modo di esposizione scelto su ciascuna fotocamera (lettera P, A, S o M).
    @Published var modeByCamera: [String: String] { didSet { saved.modeByCamera = modeByCamera } }
    @Published var compensation: Double = 0
    /// Messa a fuoco a mano: la distanza scelta sulla ghiera, in metri (infinito compreso).
    @Published var focusDistance: Double {
        didSet {
            saved.focusDiopters = ManualFocus.diopters(focusDistance)
            noteAlignment()
        }
    }
    /// La distanza del soggetto che si tiene per buona, in diottrie: è quella su cui lavora l'aiuto nel mirino.
    /// Vuota finché il telefono non sa dirla.
    @Published var focusSubject: Double?
    /// L'ultima distanza letta dal telefono, in diottrie, e di quanto può sbagliarla.
    var subjectDiopters: Double?
    var focusTolerance = ManualFocus.tolerance(minimumFocus: 0.2)
    /// L'ultima volta che la ghiera è stata a fuoco su quello che stava al centro, e dove stava.
    var focusAligned: (at: Date, ring: Double)?
    @Published var filterIDs: [String]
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
            if settings.lensBlur != oldValue.lensBlur || settings.measuredBlur != oldValue.measuredBlur
                || settings.manualFocus != oldValue.manualFocus { syncDepth() }
        }
    }
    /// Luminosità della scena, EV a ISO 100.
    @Published var sceneEV: Double = 12
    /// La pellicola deve ancora essere fatta avanzare.
    @Published var needsWind = false
    @Published var developing = 0
    /// Rullini che la camera oscura sta sviluppando per intero: quanta parte è fatta (0…1).
    @Published var rollProgress: [UUID: Double] = [:]
    /// Il flash è acceso, e la spia dice se il condensatore è carico.
    @Published var flashOn = false { didSet { if flashOn != oldValue { flashSwitched() } } }
    @Published var flashReady = false
    /// L'autoscatto è armato; mentre corre, i secondi che mancano.
    @Published var selfTimer = false
    @Published var countdown: Int?
    /// La leva delle esposizioni multiple: la prossima posa non fa avanzare la pellicola.
    @Published var doubleExposure = false { didSet { if !doubleExposure, oldValue { finishPendingDouble() } } }
    /// La prima esposizione è fatta: si aspetta la seconda sullo stesso fotogramma.
    @Published var doublePending = false
    /// L'otturatore è aperto (posa B o tempi lunghi), e da quando.
    @Published var shutterOpen = false
    var openedAt: Date?
    /// I corredi salvati da chi usa l'app.
    @Published var kits: [Kit] = Kits.loadCustom() { didSet { Kits.saveCustom(kits) } }
    /// Al primo avvio si propone di scegliere un corredo.
    @Published var showKits = false
    @Published var lastPrint: UIImage?
    @Published var notice: String?
    /// Cambia a ogni scatto: fa partire l'oscuramento del mirino.
    @Published var shutterTick = 0
    /// Cambia quando si preme lo scatto senza aver caricato l'otturatore.
    @Published var windNudge = 0
    @Published var rollFinishedPrompt = false {
        didSet {
            guard locked != nil, rollFinishedPrompt else { return }
            rollFinishedPrompt = false
            lockedPrompt = tr("Rullino finito: hai scattato tutte le %@ pose. Per caricarne un altro apri Rullino.", "\(roll.frames)")
        }
    }
    /// Il campione aperto sul foglio di prova, se c'è.
    @Published var openSample: SampleSubject?
    /// Nelle prove: il foglio di prova si apre già sul termine di confronto.
    var debugCompare = false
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
    /// Il rito che si sta guardando (riavvolgere, caricare, sviluppare), e quelli in fila.
    @Published var rite: Rite?
    var riteQueue: [Rite] = []
    /// Il contapose com'è stato lasciato in vista l'ultima volta, per il widget.
    var lastShowcase: Vetrina?
    /// Nelle prove: la figura ferma a un punto del gesto (0…1).
    var riteFrozen: Double?
    /// Nelle prove: i riti si fanno anche a macchina zitta.
    var ritesForced = false
    #if DEBUG
    /// Nelle prove: immagine fissa al posto del mirino, per poter fotografare la schermata.
    @Published var debugFinder: UIImage?
    @Published var debugViewerRequest = 0
    /// Nelle prove: la fotografia da aprire nel visore (vuoto = l'ultima).
    var debugViewerShot: UUID?
    @Published var debugReprintRequest = 0
    /// Nelle prove: il banco di ristampa già al lavoro («ritaglio», «maschere»).
    @Published var debugBench: String?
    /// Nelle prove: il foglio dei provini con la matita in mano («matita») o con le sole pose segnate («segnate»).
    @Published var debugProvini: String?
    /// Nelle prove: il lentino sopra la fotografia del visore.
    @Published var debugLoupe = false
    @Published var debugKitsRequest = 0
    var debugNoteAnchor: String?
    /// Nelle prove: l'interruttore delle Note con la spiegazione già aperta.
    var debugNoteOpen: String?
    #endif
    /// L'ottica è più grandangolare di quanto il telefono riesca a inquadrare.
    @Published var fovLimited = false
    var lastEffort = ""
    /// Il telefono scotta: per ora le distanze non si misurano.
    var depthResting = false
    /// L'immagine di prova mostrata adesso nel mirino (solo senza fotocamera).
    var shownDemoFrame: CGImage?

    struct Saved: Codable {
        var cameraID = "nikon-fm2"
        var lensByCamera: [String: String] = [:]
        var rollByCamera: [String: UUID] = [:]
        var filterIDs: [String] = []
        var modeByCamera: [String: String]? = nil
        /// Su che focale è rimasto ogni zoom.
        var zoomByLens: [String: Double]? = nil
        /// Dov'è rimasta la ghiera delle distanze, in diottrie (0 = infinito).
        var focusDiopters: Double? = nil
        var aperture = 5.6
        var shutter = 1.0 / 125
    }
    var saved: Saved { didSet { persistSaved() } }
    static let savedKey = "corredo.v1"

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
    struct LockedKit: Codable {
        var saved: Saved
        var roll: Roll
        var settings: Settings
    }
    var kitTask: Task<Void, Never>?
    /// Mentre si prepara la macchina le preferenze si posano e basta, senza conseguenze.
    var settingUp = false
    var bag = Set<AnyCancellable>()
    /// Rullini le cui pose stanno andando in Foto in questo momento.
    var releasing = Set<UUID>()
    var timerTask: Task<Void, Never>?
    var closeTask: Task<Void, Never>?
    var labTask: Task<Void, Never>?
    var openFor: Double?
    var bulbHeld = false
    var flashTurn = 0
    var doubleBusy = false
    /// La prima metà di una doppia esposizione, in attesa della seconda.
    struct PendingDouble {
        var exposed: Exposed
        var setup: ShotSetup
        var reading: ExposureReading
        var roll: Roll
        var date: Date
        var flash: Bool
    }
    var pendingDouble: PendingDouble?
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
        // uno zoom si ritrova sulla focale su cui lo si era lasciato
        let set = ln.at(focal: s.zoomByLens?[ln.id])
        lens = set
        roll = r
        aperture = Exposure.nearest(s.aperture, in: Exposure.apertures(for: set))
        shutter = Exposure.nearest(s.shutter, in: Exposure.shutters(for: cam))
        modeByCamera = s.modeByCamera ?? [:]
        focusDistance = s.focusDiopters.map { $0 > 0 ? 1 / $0 : .infinity } ?? .infinity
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

        phone.onFrame = { [weak renderer] pb, tan in renderer?.push(pb, tan: tan) }
        phone.onMeter = { [weak self] ev in
            DispatchQueue.main.async {
                guard let self else { return }
                let next = self.sceneEV * 0.55 + ev * 0.45
                if abs(next - self.sceneEV) > 0.02 { self.sceneEV = next }
            }
        }
        phone.onFocus = { [weak self] diopters, tolerance in
            DispatchQueue.main.async { self?.subject(at: diopters, tolerance: tolerance) }
        }
        // il Controllo fotocamera gira le ghiere, e le ghiere sul tasto seguono la macchina
        phone.onControl = { [weak self] kind, index, value in self?.turned(kind, index: index, value: value) }
        objectWillChange.throttle(for: .milliseconds(200), scheduler: RunLoop.main, latest: true)
            .sink { [weak self] _ in self?.syncControls() }.store(in: &bag)
        DispatchQueue.main.async { [weak self] in self?.syncControls() }
        phone.$moduleTans.sink { [weak self] _ in DispatchQueue.main.async { self?.syncPhoneLens() } }.store(in: &bag)
        // il campo dell'obiettivo principale, una volta misurato, cambia il «N×» scritto sulle schede delle ottiche
        phone.$mainTan.removeDuplicates().dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.objectWillChange.send() } }.store(in: &bag)
        // il telefono si è girato: la macchina si corica o si rialza
        phone.$extraRotation.removeDuplicates().dropFirst().sink { [weak self] _ in DispatchQueue.main.async { self?.objectWillChange.send() } }.store(in: &bag)
        phone.$status.sink { [weak self] st in
            DispatchQueue.main.async {
                guard let self else { return }
                if st == .demo { self.showDemoFrame() }
            }
        }.store(in: &bag)
        // qualsiasi cambiamento (compresa la luce) aggiorna ciò che il mirino deve mostrare
        objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.refreshPreview() }.store(in: &bag)
        phone.objectWillChange.receive(on: RunLoop.main).sink { [weak self] in self?.refreshPreview() }.store(in: &bag)
        refreshPreview()
        Diario.shared.open(in: library.root)
        Diario.shared.note(locked == nil ? "avvio dell'app" : "avvio dalla schermata di blocco")
        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .merge(with: NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange))
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in self?.syncEffort() }.store(in: &bag)
        syncEffort()
        Feel.shared.sounds = settings.sounds
        Feel.shared.haptics = settings.haptics
        Names.chosen = settings.plainNames
        #if DEBUG
        Feel.shared.muted = Snapshots.active
        LabDesk.muted = Snapshots.active || ProcessInfo.processInfo.environment["RULLINO_SELFTEST"] != nil
        #endif
        Feel.shared.warmUp()
        refreshOwnSounds()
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
        Diagnostica.listen()
    }

    /// Il telefono scalda o risparmia batteria: il mirino si ridisegna meno spesso e, se scotta, il LiDAR riposa.
    func syncEffort() {
        let info = ProcessInfo.processInfo
        let hot = info.thermalState == .serious || info.thermalState == .critical
        let effort = Diagnostica.effort(info)
        if effort != lastEffort {
            lastEffort = effort
            Diario.shared.note("telefono: " + effort)
        }
        renderer?.frameRate = hot || info.isLowPowerModeEnabled ? 20 : 30
        let rest = info.thermalState == .critical
        if rest != depthResting {
            depthResting = rest
            syncDepth()
        }
    }

    static let guideKey = "libretto.visto"

    /// Un rullino lasciato in macchina si ritrova com'era. Se però è ancora vergine e la sua pellicola
    /// in quella fotocamera non può stare (il catalogo è cambiato), se ne carica uno giusto.
    static func stillFits(_ roll: Roll, _ camera: Camera, _ catalog: Catalog) -> Bool {
        roll.exposed > 0 || catalog.films(for: camera).contains { $0.id == roll.filmID }
    }

    func closeGuide() {
        let first = !UserDefaults.standard.bool(forKey: Self.guideKey)
        showGuide = false
        UserDefaults.standard.set(true, forKey: Self.guideKey)
        // la prima volta, chiuso il libretto, si sceglie da dove cominciare
        if first, library.shots.isEmpty, roll.exposed == 0 { showKits = true }
    }

    func persistSaved() {
        leaveKit()
        guard locked == nil else { return }
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: Self.savedKey) }
    }
}
