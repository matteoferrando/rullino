import SwiftUI

// Quello che si ha in mano: macchina, ottica, rullino, filtri, corredi.

extension AppState {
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

    /// Sceglie l'obiettivo del telefono: il più stretto che contiene ancora tutto il campo dell'ottica simulata.
    func syncPhoneLens() {
        let tans = phone.moduleTans
        guard !tans.isEmpty else { return }
        let fits = tans.filter {
            !RecipeBuilder.crop(focal: lens.focal, format: format, portrait: true,
                                source: SourceInfo(width: 3, height: 4, tanHalfLong: $0)).limited
        }
        let limited = fits.isEmpty
        if fovLimited != limited { fovLimited = limited }
        // l'obiettivo più stretto che contiene ancora il fotogramma, poi lo zoom vero del telefono fino all'inquadratura
        let tan = fits.min() ?? tans.max()!
        phone.use(tan: tan, fit: PhoneZoom.fit(focal: lens.focal, format: format, moduleTan: tan))
        syncDepth()
    }

    /// Le distanze si misurano solo se servono: sfocato acceso e un'ottica che, tutta aperta, sfocherebbe davvero;
    /// oppure il fuoco messo a mano, per il quale il sensore delle distanze fa da telemetro.
    func syncDepth() {
        let blur = settings.lensBlur && Defocus.worthMeasuring(lens: lens, format: format)
        phone.measureDepth(settings.measuredBlur && !depthResting && (blur || focusByHand))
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
        lens = ln.at(focal: saved.zoomByLens?[ln.id])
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
        aperture = Exposure.nearest(aperture, in: Exposure.apertures(for: lens))
        shutter = Exposure.nearest(shutter, in: Exposure.shutters(for: new))
        compensation = 0
        needsWind = false
        syncPhoneLens()
    }

    func select(lens new: Lens) {
        guard new.id != lens.id else { return }
        lens = new.at(focal: saved.zoomByLens?[new.id])
        saved.lensByCamera[camera.id] = new.id
        aperture = Exposure.nearest(aperture, in: Exposure.apertures(for: lens))
        syncPhoneLens()
    }

    /// Gira la ghiera dello zoom (o preme il bilanciere) fino a quella focale.
    func zoom(to focal: Double) {
        guard lens.isZoom else { return }
        let set = lens.at(focal: focal)
        guard set.focal != lens.focal else { return }
        lens = set
        var kept = saved.zoomByLens ?? [:]
        kept[set.id] = set.focal
        saved.zoomByLens = kept
        // uno zoom a luminosità variabile si chiude mentre si allunga
        aperture = Exposure.nearest(aperture, in: Exposure.apertures(for: set))
        syncPhoneLens()
    }

    /// Un passo di zoom verso il tele (+1) o verso il grandangolo (−1). Dice se si è mosso.
    @discardableResult
    func zoomStep(_ direction: Int) -> Bool {
        let stops = lens.zoomStops
        guard let i = stops.firstIndex(of: lens.focal), stops.indices.contains(i + direction) else { return false }
        zoom(to: stops[i + direction])
        return true
    }

    /// Riavvolge il rullino in macchina e ne carica uno nuovo.
    func load(film new: FilmStock, format formatID: String? = nil) {
        putDown()
        var old = roll
        if old.exposed > 0 {
            old.finishedAt = Date()
            library.upsert(old)
            if let rite = riteOfUnloading(old) { enqueue(rite) }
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
        if let rite = riteOfLoading(new, format: fmt, frames: r.frames) { enqueue(rite) }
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
    func namesChanged() {
        objectWillChange.send()
        leaveShowcase()
    }

    /// Il corredo che corrisponde a quello che si ha in mano, se ce n'è uno.
    var kitInHand: Kit? {
        allKits.first { $0.cameraID == camera.id && $0.filmID == film.id && ($0.lensID == nil || $0.lensID == lens.id) }
    }

    /// Prima di cambiare macchina o rullino: si ferma l'autoscatto, si richiude l'otturatore,
    /// e una doppia esposizione rimasta a metà resta una posa sola.
    func putDown() {
        cancelTimer()
        if shutterOpen { closeShutter() }
        if doubleExposure { doubleExposure = false } else { finishPendingDouble() }
    }
}
