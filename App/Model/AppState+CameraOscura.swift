import SwiftUI

// Sviluppo, stampa, laboratorio e copia in Foto.

extension AppState {
    /// Sviluppa e stampa un negativo. Se `old` c'è, la nuova stampa prende il suo posto.
    @discardableResult
    func printFrame(_ n: Negative, image: CGImage?, development: Development, printStops: Double, border: BorderStyle,
                            replacing old: Shot?, keepsNegative: Bool = true,
                            crop: PrintCrop? = nil, mask: PrintMask? = nil) async throws -> Shot {
        let source: CGImage
        if let image {
            source = image
        } else {
            let url = library.url(n.file)
            guard let loaded = await Task.detached(priority: .userInitiated, operation: { Darkroom.loadNegative(url, wide: n.wide == true) }).value else {
                throw DarkroomError.lostNegative
            }
            source = loaded
        }
        guard var job = printJob(n, image: source, development: development, printStops: printStops, border: border) else {
            throw DarkroomError.lostNegative
        }
        // un'istantanea non passa dall'ingranditore
        if job.setup.film.category != .instant {
            job.crop = crop.flatMap { $0.isFull ? nil : $0.clamped() }
            job.mask = mask.flatMap { $0.isNeutral ? nil : $0 }
        }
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
        shot.focal = n.focal
        shot.crop = job.activeCrop
        shot.mask = job.mask
        // il segno e l'appunto stanno sul provino, non sulla stampa: restano
        // (si leggono dall'archivio: chi ristampa può avere in mano una copia di prima che venissero messi)
        let kept = old.flatMap { o in library.shots.first { s in s.id == o.id } } ?? old
        shot.marked = kept?.marked
        shot.note = kept?.note
        if old != nil { library.replace(shot) } else { library.add(shot) }
        return shot
    }

    /// Tutto quello che serve alla camera oscura per stampare questo negativo.
    func printJob(_ n: Negative, image source: CGImage, development: Development, printStops: Double, border: BorderStyle) -> PrintJob? {
        // uno zoom va rimesso sulla focale che aveva allo scatto
        guard let cam = catalog.camera(n.cameraID), let lens = catalog.lens(n.lensID)?.at(focal: n.focal), let film = Films.get(n.filmID) else {
            return nil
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
        s.sourceLift = n.lift ?? 0
        return PrintJob(image: source, geometry: n.geometry, setup: s, frame: n.frame, date: n.date, aperture: n.aperture,
                        shutter: n.shutter, ei: n.ei, border: border, dateStamp: settings.dateStamp, flash: n.flash ?? false)
    }

    /// Sviluppa una posa. In secondo piano iOS toglie la scheda grafica: se lo sviluppo fallisce,
    /// si riprova una volta quando l'app è di nuovo davanti.
    func develop(_ job: PrintJob) async throws -> DevelopedPhoto {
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
    /// - Parameter shown: lo si è chiesto adesso, col dito: si vede la tank, o la busta del laboratorio.
    func developRoll(_ id: UUID, shown: Bool = false) {
        guard rollProgress[id] == nil, var r = library.roll(id) else { return }
        let pending = library.latent(in: id)
        guard !pending.isEmpty else { return }
        let instant = Films.get(r.filmID)?.category == .instant
        if settings.lab, !instant, r.labReadyAt == nil {
            let ready = settings.labWait.ready()
            r.labReadyAt = ready
            r.labDelivered = false
            LabDesk.schedule(roll: r, at: ready)
            LabDesk.receipt(roll: r, film: Films.get(r.filmID).map { Names.film($0) } ?? tr("rullino"), ready: ready)
        }
        if r.developedAt == nil { r.developedAt = Date() }
        library.upsert(r)
        if r.id == roll.id { roll = r }
        leaveShowcase()
        if shown, let rite = riteOfDeveloping(r) { enqueue(rite) }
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

    func refreshLastPrint() {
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
        // i tagliandi dei rullini ritirati si buttano; il widget smette di aspettarli
        LabDesk.clearReceipts(keeping: Set(library.rolls.filter { isAtLab($0) }.map(\.id)))
        leaveShowcase()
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

    /// Ristampa una fotografia dal suo negativo: altra carta, altro viraggio, più chiara o più scura,
    /// tutta o in parte, con le sue mascherature.
    func reprint(_ shot: Shot, grade: Int, toning: Toning, printStops: Double, border: BorderStyle,
                 crop: PrintCrop? = nil, mask: PrintMask? = nil) async -> Bool {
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
            try await printFrame(n, image: nil, development: dev, printStops: printStops, border: border, replacing: shot,
                                 crop: crop, mask: mask)
            refreshLastPrint()
            return true
        } catch {
            notice = error.localizedDescription
            return false
        }
    }

    // MARK: - Foto del telefono

    /// Copia in Foto la posa appena stampata.
    func copyToPhotos(_ shot: Shot) {
        guard settings.saveToPhotos else { return }
        Task {
            guard let data = try? Data(contentsOf: library.url(shot.file)) else { return }
            if let problem = await PhotoSaver.save(data) { notice = problem } else { library.markInPhotos(shot.id) }
        }
    }

    /// Le pose di un rullino sviluppato tutto insieme arrivano in Foto quando si possono guardare.
    func releaseToPhotos(roll id: UUID) {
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

    // MARK: - Matita rossa

    /// Segna (o non segna più) una posa a matita rossa sul foglio dei provini.
    func mark(_ id: UUID, _ on: Bool) {
        library.setMarked(id, on)
        objectWillChange.send()
    }

    /// L'appunto a matita di una posa.
    func note(_ id: UUID, _ text: String) {
        library.setNote(id, text)
        objectWillChange.send()
    }

    /// Butta via una fotografia e aggiorna il provino che spunta dal dorso.
    func delete(_ shot: Shot) {
        library.delete(shot)
        refreshLastPrint()
    }
}
