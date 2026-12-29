import Foundation

// La messa a fuoco a mano: la ghiera delle distanze, il telefono che fa da telemetro, lo scarto fra i due.

extension AppState {
    /// Su questa macchina il fuoco non lo mette il telefono (interruttore nelle Note acceso, macchina senza autofocus).
    var focusByHand: Bool { settings.manualFocus && camera.focusing != .auto }
    /// C'è una ghiera delle distanze da girare.
    var hasFocusRing: Bool { settings.manualFocus && ManualFocus.hasRing(camera) }
    /// L'aiuto che il mirino di questa macchina dà a chi mette a fuoco.
    var focusAid: ManualFocus.Aid { settings.manualFocus ? ManualFocus.aid(for: camera) : .none }
    /// Le distanze su cui la ghiera si ferma quando la si gira a tacche: dal Controllo fotocamera, o con VoiceOver.
    var focusStops: [Double] { ManualFocus.stops(lens: lens, camera: camera, format: format) }
    /// La distanza minima di quest'ottica, in metri: il fondo corsa della ghiera.
    var focusNear: Double { ManualFocus.closest(lens: lens, camera: camera, format: format) }
    /// Dove sta la ghiera, in diottrie: da zero (infinito) alla distanza minima dell'ottica.
    /// Cambiando ottica resta dov'era, fin dove la nuova arriva.
    var focusDiopters: Double { min(max(ManualFocus.diopters(focusDistance), 0), ManualFocus.diopters(focusNear)) }
    /// La tacca più vicina a dove sta la ghiera.
    var focusRing: Double { ManualFocus.nearest(to: focusDiopters, in: focusStops) }
    /// Metà della profondità di campo al diaframma di adesso, in diottrie: la scala accanto al punto di fede.
    var focusDepth: Double { ManualFocus.depth(focal: lens.focal, aperture: reading.aperture, format: format) }

    /// Il telefono dice a che distanza ha messo a fuoco, e di quanto può sbagliarla.
    func subject(at diopters: Double?, tolerance: Double? = nil) {
        subjectDiopters = diopters
        if let tolerance { focusTolerance = tolerance }
        // finché la lettura somiglia a quella di prima si tiene quella: l'aiuto nel mirino non deve tremare
        let next = focusByHand ? diopters.map { ManualFocus.hold(previous: focusSubject, new: $0, tolerance: focusTolerance) } : nil
        if next != focusSubject { focusSubject = next }
        noteAlignment()
    }

    /// Di quanto si è fuori fuoco, in diottrie: positivo se la ghiera è regolata più vicino del soggetto.
    /// Zero quando il fuoco lo mette il telefono, o quando il telefono non sa dire la distanza.
    /// - Parameter forgiving: sulla fotografia l'incertezza del telefono va a favore di chi fotografa.
    func focusMiss(forgiving: Bool) -> Double {
        guard focusByHand, let subject = focusSubject else { return 0 }
        switch camera.focusing {
        case .auto:
            return 0
        case .fixed:
            return ManualFocus.miss(ring: ManualFocus.diopters(ManualFocus.fixedPlane(lens: lens, format: format)), subject: subject,
                                    tolerance: focusTolerance, forgiving: forgiving)
        case .manual, .scale:
            // più vicino della distanza minima la ghiera non arriva: lì il soggetto resta fuori fuoco comunque
            return ManualFocus.miss(ring: focusDiopters, subject: subject, tolerance: focusTolerance, forgiving: forgiving,
                                    estimated: camera.focusing == .scale)
        }
    }

    /// Lo scarto che si vede nel mirino: l'aiuto scatta a fuoco in un punto preciso della ghiera.
    var focusError: Double { focusMiss(forgiving: false) }

    /// La ghiera è a fuoco su quello che sta al centro: se ne prende nota, per chi poi ricompone l'inquadratura.
    func noteAlignment(now: Date = Date()) {
        guard hasFocusRing, focusSubject != nil, focusMiss(forgiving: true) == 0 else { return }
        focusAligned = (now, focusDiopters)
    }

    /// Si è messo a fuoco su qualcosa da pochi secondi (dieci) e da allora la ghiera non si è mossa: chi ha spostato
    /// l'inquadratura per comporre è ancora a fuoco su quello, anche se al centro adesso c'è altro.
    func focusHeld(now: Date = Date()) -> Bool {
        guard hasFocusRing, let aligned = focusAligned else { return false }
        return abs(aligned.ring - focusDiopters) < 0.003 && now.timeIntervalSince(aligned.at) < 10
    }

    /// Il fuoco com'era al momento dello scatto, per la fotografia. Vuoto se lo ha messo il telefono.
    var focusShot: Defocus.FocusShot? {
        guard focusByHand else { return nil }
        let plane = camera.focusing == .fixed ? ManualFocus.diopters(ManualFocus.fixedPlane(lens: lens, format: format)) : nil
        return Defocus.FocusShot(error: focusMiss(forgiving: true), plane: plane, held: focusHeld())
    }

    /// Tiene allineati il telefono e la distanza del soggetto con la macchina che si ha in mano.
    func syncFocus() {
        phone.setManualFocus(focusByHand)
        #if DEBUG
        if phone.status == .demo, subjectDiopters == nil { subjectDiopters = Self.demoSubject }
        #endif
        // acceso o spento il fuoco a mano, o cambiata macchina: la distanza tenuta per buona si rifà
        if focusByHand ? (focusSubject == nil && subjectDiopters != nil) : focusSubject != nil { subject(at: subjectDiopters) }
    }

    #if DEBUG
    /// Nelle prove senza fotocamera: il soggetto sta a un metro e mezzo, oppure dove dice RULLINO_DEMO_FOCUS (in metri).
    static var demoSubject: Double {
        let meters = ProcessInfo.processInfo.environment["RULLINO_DEMO_FOCUS"].flatMap(Double.init) ?? 1.5
        return ManualFocus.diopters(meters)
    }

    /// Nelle prove: il soggetto al centro sta a questa distanza, letta di netto.
    func debugSet(subjectMeters: Double, tolerance: Double? = nil) {
        focusSubject = nil
        subject(at: ManualFocus.diopters(subjectMeters), tolerance: tolerance)
    }
    #endif

    /// Una riga di diario per ogni scatto messo a fuoco a mano: serve a tarare le distanze sul telefono vero.
    func noteFocus() {
        guard focusByHand else { return }
        let subject = focusSubject.map { ManualFocus.reading(ManualFocus.meters($0)) + " m" } ?? "ignota"
        let ring = hasFocusRing ? ManualFocus.reading(ManualFocus.meters(focusDiopters)) + " m" : "fuoco fisso"
        var text = "fuoco a mano: ghiera \(ring), soggetto \(subject) (±\(String(format: "%.2f", focusTolerance)) diottrie), "
        text += "scarto nel mirino \(String(format: "%+.2f", focusError)), sulla fotografia \(String(format: "%+.2f", focusMiss(forgiving: true)))"
        if focusHeld(), focusMiss(forgiving: true) != 0 { text += ", ricomposta" }
        if let phone = phone.focusReport { text += " · " + phone }
        Diario.shared.note(text)
    }
}
