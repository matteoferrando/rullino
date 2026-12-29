import Foundation

// La messa a fuoco a mano: la ghiera delle distanze, il telefono che fa da telemetro, lo scarto fra i due.

extension AppState {
    /// Su questa macchina il fuoco non lo mette il telefono (interruttore nelle Note acceso, macchina senza autofocus).
    var focusByHand: Bool { settings.manualFocus && camera.focusing != .auto }
    /// C'è una ghiera delle distanze da girare.
    var hasFocusRing: Bool { settings.manualFocus && ManualFocus.hasRing(camera) }
    /// L'aiuto che il mirino di questa macchina dà a chi mette a fuoco.
    var focusAid: ManualFocus.Aid { settings.manualFocus ? ManualFocus.aid(for: camera) : .none }
    /// Le distanze incise sulla ghiera di quest'ottica.
    var focusStops: [Double] { ManualFocus.stops(lens: lens, camera: camera, format: format) }
    /// La tacca su cui sta la ghiera: cambiando ottica resta sulla distanza più vicina a quella di prima.
    var focusRing: Double { ManualFocus.nearest(to: ManualFocus.diopters(focusDistance), in: focusStops) }

    /// Il telefono dice a che distanza ha messo a fuoco: da lì si ricava la tacca giusta.
    func subject(at diopters: Double?) {
        subjectDiopters = diopters
        let next = focusByHand ? diopters.map { ManualFocus.target(subject: $0, in: focusStops, previous: focusTarget) } : nil
        if next != focusTarget { focusTarget = next }
    }

    /// Di quanto si è fuori fuoco adesso, in diottrie: positivo se la ghiera è regolata più vicino del soggetto.
    /// Zero quando il fuoco lo mette il telefono, o quando il telefono non sa dire la distanza.
    var focusError: Double {
        guard focusByHand else { return 0 }
        switch camera.focusing {
        case .auto:
            return 0
        case .fixed:
            guard let subject = subjectDiopters else { return 0 }
            return ManualFocus.diopters(ManualFocus.fixedPlane(lens: lens, format: format)) - subject
        case .manual, .scale:
            let stops = focusStops
            guard let target = focusTarget, stops.contains(target) else { return 0 }
            // più vicino della distanza minima l'ottica non arriva: lì il soggetto resta fuori fuoco comunque
            if let subject = subjectDiopters, subject > ManualFocus.diopters(stops[0]) * 1.25 + 0.15 {
                return ManualFocus.diopters(focusRing) - subject
            }
            return ManualFocus.error(ring: focusRing, target: target, in: stops, estimated: camera.focusing == .scale)
        }
    }

    /// Il fuoco com'era al momento dello scatto, per la fotografia. Vuoto se lo ha messo il telefono.
    var focusShot: Defocus.FocusShot? {
        guard focusByHand else { return nil }
        let plane = camera.focusing == .fixed ? ManualFocus.diopters(ManualFocus.fixedPlane(lens: lens, format: format)) : nil
        return Defocus.FocusShot(error: focusError, plane: plane)
    }

    /// Tiene allineati il telefono e la tacca giusta con la macchina che si ha in mano.
    func syncFocus() {
        phone.setManualFocus(focusByHand)
        #if DEBUG
        if phone.status == .demo, subjectDiopters == nil { subjectDiopters = Self.demoSubject }
        #endif
        // cambiata l'ottica cambiano le tacche: quella giusta si ricalcola
        subject(at: subjectDiopters)
    }

    #if DEBUG
    /// Nelle prove senza fotocamera: il soggetto sta a un metro e mezzo, oppure dove dice RULLINO_DEMO_FOCUS (in metri).
    static var demoSubject: Double {
        let meters = ProcessInfo.processInfo.environment["RULLINO_DEMO_FOCUS"].flatMap(Double.init) ?? 1.5
        return ManualFocus.diopters(meters)
    }

    func debugSet(subjectMeters: Double) { subject(at: ManualFocus.diopters(subjectMeters)) }
    #endif

    /// Una riga di diario per ogni scatto messo a fuoco a mano: serve a tarare le distanze sul telefono vero.
    func noteFocus() {
        guard focusByHand else { return }
        let subject = subjectDiopters.map { $0 > 0 ? String(format: "%.2f m", 1 / $0) : "infinito" } ?? "ignota"
        let ring = hasFocusRing ? ManualFocus.label(focusRing) + " m" : "fuoco fisso"
        Diario.shared.note("fuoco a mano: ghiera \(ring), telefono \(subject), scarto \(String(format: "%+.2f", focusError)) diottrie")
    }
}
