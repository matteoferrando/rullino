import SwiftUI

// Modi di esposizione, lettura dell'esposimetro e ciò che il mirino deve mostrare.

extension AppState {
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

    func makeSetup(_ reading: ExposureReading) -> ShotSetup {
        var s = ShotSetup(camera: camera, lens: lens, film: film, format: format, aperture: reading.aperture)
        s.exposureDelta = reading.delta
        s.eiStops = log2(Double(roll.ei) / Double(max(film.iso, 1)))
        s.development = roll.development
        s.expired = roll.expired
        s.filters = filters
        return s
    }

    func refreshPreview() {
        var s = makeSetup(reading)
        s.filmPreview = settings.filmPreview
        s.mirrorFinder = settings.mirrorFinder
        s.uprightRotation = Double(phone.extraRotation)
        s.finderQuarter = quarter
        s.seed = roll.seed &+ UInt64(roll.exposed)
        syncFocus()
        s.focusAid = focusAid
        s.focusError = focusError
        renderer?.update(setup: s, tanHalfLong: phone.tanHalfLong)
        if phone.status == .demo { showDemoFrame() }
    }

    /// Nella scena di prova il mirino mostra l'immagine così come la consegnerebbe il telefono (zoom compreso).
    func showDemoFrame() {
        guard let frame = phone.demoFrame, frame !== shownDemoFrame else { return }
        shownDemoFrame = frame
        renderer?.setStill(frame)
    }

    #if DEBUG
    /// Nelle prove: la luce della scena la decide la prova.
    func debugSet(sceneEV ev: Double) { sceneEV = ev }

    func debugRenderFinder() {
        guard let renderer, let img = phone.demoFrame else { return }
        var s = makeSetup(reading)
        s.filmPreview = settings.filmPreview
        s.mirrorFinder = settings.mirrorFinder
        s.uprightRotation = Double(phone.extraRotation)
        s.finderQuarter = quarter
        s.seed = roll.seed &+ UInt64(roll.exposed)
        syncFocus()
        s.focusAid = focusAid
        s.focusError = focusError
        let info = SourceInfo(width: img.width, height: img.height, tanHalfLong: phone.tanHalfLong)
        let recipe = RecipeBuilder.build(s, source: info, portrait: true)
        let h = 1400, w = max(16, Int(1400 * frameAspect))
        debugFinder = (try? renderer.engine.develop(img, recipe: recipe, width: w, height: h)).map { UIImage(cgImage: $0) }
    }
    #endif
}
