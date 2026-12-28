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
    @Published private(set) var roll: Roll
    @Published var aperture: Double { didSet { saved.aperture = aperture } }
    @Published var shutter: Double { didSet { saved.shutter = shutter } }
    /// Il modo di esposizione scelto su ciascuna fotocamera (lettera P, A, S o M).
    @Published private var modeByCamera: [String: String] { didSet { saved.modeByCamera = modeByCamera } }
    @Published var compensation: Double = 0
    @Published private(set) var filterIDs: [String]
    @Published var settings = Settings.load() {
        didSet {
            settings.save()
            Feel.shared.sounds = settings.sounds
            Feel.shared.haptics = settings.haptics
            // tolta la leva di carica, non resta niente da caricare
            if !settings.manualWind, needsWind { needsWind = false }
        }
    }
    /// Luminosità della scena, EV a ISO 100.
    @Published private(set) var sceneEV: Double = 12
    /// La pellicola deve ancora essere fatta avanzare.
    @Published private(set) var needsWind = false
    @Published private(set) var developing = 0
    @Published private(set) var lastPrint: UIImage?
    @Published var notice: String?
    /// Cambia a ogni scatto: fa partire l'oscuramento del mirino.
    @Published private(set) var shutterTick = 0
    /// Cambia quando si preme lo scatto senza aver caricato l'otturatore.
    @Published private(set) var windNudge = 0
    @Published var rollFinishedPrompt = false
    /// Sezione del corredo aperta, se c'è.
    @Published var openBag: BagTab?
    @Published var showProvini = false
    /// Il libretto d'istruzioni sopra la fotocamera: compare al primo avvio.
    @Published var showGuide = false
    #if DEBUG
    /// Nelle prove: immagine fissa al posto del mirino, per poter fotografare la schermata.
    @Published var debugFinder: UIImage?
    @Published var debugViewerRequest = 0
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
    private var bag = Set<AnyCancellable>()
    /// Rullini le cui pose stanno andando in Foto in questo momento.
    private var releasing = Set<UUID>()

    init() {
        let cat = Catalog.shared
        let library = Library()
        self.library = library
        var s = Saved()
        if let data = UserDefaults.standard.data(forKey: Self.savedKey), let d = try? JSONDecoder().decode(Saved.self, from: data) {
            s = d
        }
        let cam = cat.camera(s.cameraID) ?? cat.camera("nikon-fm2") ?? cat.cameras[0]
        let ln = s.lensByCamera[cam.id].flatMap { cat.lens($0) }.flatMap { l in cat.lenses(for: cam).contains(l) ? l : nil }
            ?? cat.defaultLens(for: cam) ?? cat.lenses[0]
        var r: Roll
        if let id = s.rollByCamera[cam.id], let existing = library.roll(id), existing.cameraID == cam.id,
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

        library.upsert(r)
        if let last = library.shots.last { lastPrint = library.thumbnail(last) }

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
        #if DEBUG
        Feel.shared.muted = Snapshots.active
        #endif
        Feel.shared.warmUp()
        #if DEBUG
        showGuide = !Snapshots.active && !UserDefaults.standard.bool(forKey: Self.guideKey)
        #else
        showGuide = !UserDefaults.standard.bool(forKey: Self.guideKey)
        #endif
        // il rullino appena caricato va ricordato subito, anche se non si tocca nessuna ghiera
        persistSaved()
    }

    private static let guideKey = "libretto.visto"

    /// Un rullino lasciato in macchina si ritrova com'era. Se però è ancora vergine e la sua pellicola
    /// in quella fotocamera non può stare (il catalogo è cambiato), se ne carica uno giusto.
    private static func stillFits(_ roll: Roll, _ camera: Camera, _ catalog: Catalog) -> Bool {
        roll.exposed > 0 || catalog.films(for: camera).contains { $0.id == roll.filmID }
    }

    func closeGuide() {
        showGuide = false
        UserDefaults.standard.set(true, forKey: Self.guideKey)
    }

    private func persistSaved() {
        if let data = try? JSONEncoder().encode(saved) { UserDefaults.standard.set(data, forKey: Self.savedKey) }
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
    var hiddenUntilDeveloped: Bool { settings.developWhenFinished && !roll.isFinished }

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
            return .init(aperture: aperture, shutter: shutter,
                         delta: Exposure.meterDelta(sceneEV: ev, ei: ei, aperture: aperture, shutter: shutter, filterStops: fs))
        case .aperturePriority:
            let ideal = Exposure.idealShutter(sceneEV: ev, ei: ei, aperture: aperture, filterStops: fs, compensation: compensation)
            let t = min(max(ideal, sh.fastest), longest)
            return .init(aperture: aperture, shutter: t, delta: compensation + log2(t / ideal))
        case .shutterPriority:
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
    }

    // MARK: - Scelte

    func select(camera new: Camera) {
        guard new.id != camera.id else { return }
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
        var old = roll
        if old.exposed > 0 {
            old.finishedAt = Date()
            library.upsert(old)
            releaseToPhotos(roll: old.id)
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
        if let last = library.shots.last { lastPrint = library.thumbnail(last) }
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

    // MARK: - Scatto

    func wind() {
        guard needsWind else { return }
        needsWind = false
        Feel.shared.wound(sheet: camera.type == "large-format")
    }

    func shoot() {
        if roll.isFinished {
            rollFinishedPrompt = true
            return
        }
        if needsWind {
            if camera.manualAdvance, settings.manualWind {
                windNudge += 1
                Feel.shared.refuse()
                return
            }
            // non c'è una leva da tirare: lo scatto non può restare bloccato
            needsWind = false
        }
        guard phone.status == .running || phone.status == .demo else {
            notice = "La fotocamera non è pronta."
            return
        }
        let reading = self.reading
        var setup = makeSetup(reading)
        setup.seed = UInt64.random(in: 1...UInt64.max)
        if settings.lightLeaks, camera.lightLeak > 0, Double.random(in: 0...1) < camera.lightLeak * 1.4 {
            setup.leak = camera.lightLeak * Double.random(in: 0.4...1)
        }
        let frame = roll.exposed + 1
        let rollNow = roll
        roll.exposed = frame
        library.upsert(roll)
        if camera.manualAdvance, settings.manualWind, !roll.isFinished { needsWind = true }
        shutterTick += 1
        // dopo lo scatto: l'istantanea esce, il motore trascina, oppure la pellicola avanza da sé
        let tail: MechSound? = camera.type == "instant" ? .eject
            : !camera.manualAdvance ? .motor
            : !settings.manualWind ? (camera.type == "large-format" ? .sheet : .stroke)
            : nil
        Feel.shared.shot(voice: camera.shutterVoice, seconds: reading.shutter, then: tail)
        developing += 1

        let detail = RecipeBuilder.crop(focal: lens.focal, format: format, portrait: true,
                                        source: SourceInfo(width: 3, height: 4, tanHalfLong: phone.tanHalfLong)).crop
        let zoom = 0.5 / Double(max(detail.z, detail.w))
        let border = settings.border, stamp = settings.dateStamp, toPhotos = settings.saveToPhotos
        let ei = roll.ei
        // con i rumori accesi parla la macchina, non il telefono (dove iOS lo permette)
        let quiet = settings.sounds

        Task {
            // se il telefono viene bloccato subito dopo lo scatto, lo sviluppo ha ancora qualche secondo per finire
            let pass = BackgroundPass("sviluppo")
            defer { pass.end() }
            do {
                let photo = try await phone.capture(detail: zoom, quiet: quiet)
                setup.uprightRotation = Double(photo.extraRotation)
                let date = Date()
                let job = DevelopJob(photo: photo, setup: setup, frame: frame, date: date, aperture: reading.aperture,
                                     shutter: reading.shutter, ei: ei, border: border, dateStamp: stamp)
                let result = try await develop(job)
                let id = UUID()
                let folder = Library.folder(for: rollNow.id)
                try FileManager.default.createDirectory(at: library.url(folder), withIntermediateDirectories: true)
                let file = "\(folder)/\(String(format: "%02d", frame))-\(id.uuidString.prefix(8)).jpg"
                let thumb = "\(folder)/\(String(format: "%02d", frame))-\(id.uuidString.prefix(8))-p.jpg"
                try result.jpeg.write(to: library.url(file), options: .atomic)
                try result.thumb.write(to: library.url(thumb), options: .atomic)
                let shot = Shot(id: id, rollID: rollNow.id, frame: frame, date: date, cameraID: setup.camera.id,
                                lensID: setup.lens.id, filmID: setup.film.id, formatID: setup.format.id,
                                aperture: reading.aperture, shutter: reading.shutter, delta: reading.delta,
                                filters: setup.filters.map(\.id), width: result.width, height: result.height,
                                file: file, thumb: thumb)
                library.add(shot)
                lastPrint = UIImage(data: result.thumb)
                if toPhotos { copyToPhotos(shot) }
            } catch {
                // lo scatto non è riuscito: la posa non va persa
                if roll.id == rollNow.id, roll.exposed == frame {
                    roll.exposed = frame - 1
                    library.upsert(roll)
                    needsWind = false
                }
                notice = error.localizedDescription
            }
            developing -= 1
        }
    }

    /// Sviluppa una posa. In secondo piano iOS toglie la scheda grafica: se lo sviluppo fallisce,
    /// si riprova una volta quando l'app è di nuovo davanti.
    private func develop(_ job: DevelopJob) async throws -> DevelopedPhoto {
        do {
            return try await darkroom.develop(job)
        } catch {
            while UIApplication.shared.applicationState != .active {
                try? await Task.sleep(nanoseconds: 300_000_000)
            }
            return try await darkroom.develop(job)
        }
    }

    // MARK: - Foto del telefono

    /// Copia in Foto la posa appena sviluppata, se le Note lo chiedono.
    private func copyToPhotos(_ shot: Shot) {
        guard settings.saveToPhotos else { return }
        if settings.developWhenFinished {
            releaseToPhotos(roll: shot.rollID)
            return
        }
        Task {
            guard let data = try? Data(contentsOf: library.url(shot.file)) else { return }
            if let problem = await PhotoSaver.save(data) { notice = problem } else { library.markInPhotos(shot.id) }
        }
    }

    /// Con «sviluppa a rullino finito» le pose arrivano in Foto tutte insieme, quando il rullino è finito o riavvolto.
    private func releaseToPhotos(roll id: UUID) {
        guard settings.saveToPhotos, settings.developWhenFinished, !releasing.contains(id),
              let r = library.roll(id), r.isFinished || r.finishedAt != nil else { return }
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
        lastPrint = library.shots.last.flatMap { library.thumbnail($0) }
    }
}
