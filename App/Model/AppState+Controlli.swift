import Foundation

/// Le ghiere della macchina sul Controllo fotocamera dell'iPhone.
extension AppState {
    /// Le ghiere che il fotografo ha in mano in questo momento, dalla più usata: le stesse che stanno sotto il mirino.
    var controlRings: [ControlRing] {
        guard settings.controlRings, !showGuide else { return [] }
        var out: [ControlRing] = []
        func add(_ kind: ControlRing.Kind, _ title: String, _ symbol: String, _ values: [Double], _ current: Double, _ label: (Double) -> String) {
            // una ghiera con una tacca sola non è una ghiera
            guard values.count > 1 else { return }
            // in inglese i decimali vogliono il punto, come sulle ghiere a schermo
            out.append(ControlRing(kind: kind, title: tr(title), symbol: symbol, values: values, labels: values.map { Lingua.translate(label($0)) },
                                   selected: ControlRings.index(of: current, in: values, kind: kind)))
        }
        let m = mode
        if m == .manual || m == .aperturePriority {
            add(.aperture, "Diaframma", "camera.aperture", apertures, aperture) { Exposure.label(aperture: $0) }
        }
        if m == .manual || m == .shutterPriority {
            add(.shutter, "Tempi", "timer", shutters, shutter) { Exposure.label(shutter: $0) }
        }
        if m == .aperturePriority || m == .shutterPriority || m == .program {
            add(.compensation, "Correzione", "plusminus.circle", ControlRings.compensations, compensation) { ControlRings.label(compensation: $0) }
        }
        if lens.isZoom {
            add(.focal, "Focale", "plus.magnifyingglass", lens.zoomStops, lens.focal) { Exposure.ring(aperture: $0) + " mm" }
        }
        if hasFocusRing {
            add(.focus, "Distanza", "ruler", focusStops, focusRing) { $0.isFinite ? ManualFocus.label($0) + " m" : "∞" }
        }
        return out
    }

    /// Una ghiera è stata girata dal Controllo fotocamera: la macchina la segue come se l'avesse girata il dito sullo schermo.
    /// - Parameters:
    ///   - index: la tacca scelta sul tasto (serve a dargliene conto).
    ///   - value: il valore inciso su quella tacca.
    func turned(_ kind: ControlRing.Kind, index: Int, value: Double) {
        // la ghiera potrebbe non esserci più: cambiata macchina, o modo, mentre il dito era sul tasto
        if let ring = controlRings.first(where: { $0.kind == kind }) {
            let target = ring.values[ControlRings.index(of: value, in: ring.values, kind: kind)]
            var changed = false
            switch kind {
            case .aperture:
                if aperture != target { aperture = target; changed = true }
            case .shutter:
                if shutter != target { shutter = target; changed = true }
            case .compensation:
                if compensation != target { compensation = target; changed = true }
            case .focal:
                let before = lens.focal
                zoom(to: target)
                changed = lens.focal != before
            case .focus:
                if focusRing != target { focusDistance = target; changed = true }
            }
            // la tacca si ascolta come sempre; a farla sentire sotto il dito ci pensa già il tasto
            if changed { Feel.shared.detent(touch: false) }
        }
        phone.setControls(controlRings, answering: (kind, index))
    }

    /// Porta sul tasto le ghiere di adesso. Si può chiamare quanto si vuole: se non è cambiato niente non fa niente.
    func syncControls() {
        phone.setControls(controlRings)
    }
}
