import SwiftUI

// Dalla pressione del pulsante al negativo in archivio.

extension AppState {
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
        if rite != nil {
            // col dorso aperto non si scatta: il tasto del volume fa quello che farebbe un tocco, salta la figura
            endRite()
            return
        }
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
    func ready() -> Bool {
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

    func release() {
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

    func startTimer() {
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
    func openShutter(for seconds: Double?) {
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

    func closeShutter() {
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

    func flashSwitched() {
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
    func chargeFlash() {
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
    func finishPendingDouble() {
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
    func expose(long: Double?) {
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
            Feel.shared.advance(tail, after: 0.3)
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
        // il fuoco messo a mano resta quello di questo istante, anche se la ghiera si muove mentre si sviluppa
        let focus = focusShot
        noteFocus()
        let demo = phone.status == .demo
        // tempi veri: sotto il secondo, senza lampo e senza doppia esposizione (due pose con recuperi diversi non si sommano)
        let held: Double? = settings.trueShutter && long == nil && !withFlash && !first && pending == nil && reading.shutter < 1
            ? reading.shutter : nil
        // sulla schermata di blocco la memoria è poca: lì la fotografia resta quella normale
        let latitude = settings.latitude && locked == nil && Latitude.capable

        Task {
            // se il telefono viene bloccato subito dopo lo scatto, lo sviluppo ha ancora qualche secondo per finire
            let pass = BackgroundPass("sviluppo")
            defer { pass.end() }
            do {
                let photo = long == nil ? try await phone.capture(detail: zoom, quiet: quiet, flash: withFlash, shutter: held)
                                        : try await phone.endLongExposure()
                setup.sourceLift = photo.lift
                var exposed = try await darkroom.expose(photo, focal: setup.lens.focal, format: setup.format, latitude: latitude)
                if withFlash, demo { exposed.image = Darkroom.fakeFlash(exposed.image) }
                if focus != nil, let seen = exposed.depth?.median(around: CGPoint(x: 0.5, y: 0.5), half: 0.06) {
                    Diario.shared.note("fuoco a mano: al centro il sensore delle distanze misura \(ManualFocus.reading(ManualFocus.meters(Double(seen)))) m")
                }
                if blur || focus != nil {
                    exposed.image = await Defocus.apply(to: exposed.image, lens: setup.lens, format: setup.format,
                                                        aperture: reading.aperture, over: exposed.geometry.over,
                                                        depth: exposed.depth,
                                                        phoneTan: exposed.geometry.tanHalfLong * (exposed.geometry.zoom ?? 1),
                                                        focus: focus, background: blur)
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
    func bulbWasHeld(_ long: Double) -> Bool { openFor == nil && long > 0 }

    /// La posa è sulla pellicola: si archivia il negativo e, se le fotografie si vogliono subito, la si stampa.
    func finish(_ exposed: Exposed, setup: ShotSetup, reading: ExposureReading, delta: Double, roll rollNow: Roll, frame: Int,
                        date: Date, flash: Bool, double: Bool) async throws {
        let id = UUID()
        let folder = Library.folder(for: rollNow.id)
        try FileManager.default.createDirectory(at: library.url(folder), withIntermediateDirectories: true)
        // sulla schermata di blocco le pose restano latenti: le sviluppa l'app, quando le ritira
        let immediate = locked == nil && (!settings.developWhenFinished || setup.film.category == .instant)
        let keep = settings.keepNegatives || !immediate
        var negative = Negative(id: id, rollID: rollNow.id, frame: frame, date: date, cameraID: setup.camera.id, lensID: setup.lens.id,
                                filmID: setup.film.id, formatID: setup.format.id, aperture: reading.aperture, shutter: reading.shutter,
                                delta: delta, ei: rollNow.ei, expired: rollNow.expired, filters: setup.filters.map(\.id), leak: setup.leak,
                                seed: setup.seed, geometry: exposed.geometry,
                                file: "\(folder)/\(String(format: "%02d", frame))-\(id.uuidString.prefix(8))-n.heic",
                                flash: flash ? true : nil, double: double ? true : nil,
                                focal: setup.lens.isZoom ? setup.lens.focal : nil,
                                lift: setup.sourceLift > 0 ? setup.sourceLift : nil)
        if keep {
            let image = exposed.image
            let saved = await Task.detached(priority: .userInitiated) { Darkroom.negativeData(image) }.value
            guard let saved else { throw DarkroomError.encode }
            try saved.data.write(to: library.url(negative.file), options: .atomic)
            if saved.wide { negative.wide = true }
            library.add(negative)
        }
        guard immediate else { return }
        let development = library.roll(rollNow.id)?.development ?? rollNow.development
        let shot = try await printFrame(negative, image: exposed.image, development: development, printStops: 0, border: settings.border,
                                        replacing: nil, keepsNegative: keep)
        refreshLastPrint()
        if settings.saveToPhotos { copyToPhotos(shot) }
    }
}
