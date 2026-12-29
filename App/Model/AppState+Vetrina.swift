import SwiftUI
#if !RULLINO_ESTENSIONE
import WidgetKit
#endif

// Quello che l'app lascia in vista fuori da sé: il contapose, per il widget. Sono nomi, numeri e colori;
// le fotografie restano dove sono.

extension Tinta {
    init(_ color: Color) {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(color).getRed(&r, green: &g, blue: &b, alpha: &a)
        self.init(Double(r), Double(g), Double(b))
    }
}

extension AppState {
    /// Il rullino in macchina com'è adesso, con i materiali della macchina e i colori della sua etichetta.
    func showcase() -> Vetrina {
        let skin = Skin.of(camera)
        let box = film.box
        var v = Vetrina(macchina: Names.camera(camera), marca: Names.filmTag(film), pellicola: Names.filmName(film),
                        iso: roll.ei, scattate: roll.exposed, pose: roll.frames)
        v.modello = Names.cameraModel(camera)
        v.riavvolge = Rite.medium(of: Formats.get(roll.formatID), film: film) == .cassette
        v.spinta = roll.ei != film.iso
        switch skin.redWindow ? CounterStyle.plain : camera.counterStyle {
        case .start: v.conta = .partenza
        case .plain: v.conta = .semplice
        case .countdown: v.conta = .rovescia
        }
        switch skin.plate {
        case .chrome(let tint):
            v.calotta = .cromo
            v.fondo = Tinta(tint)
        case .paint(let c):
            v.calotta = .vernice
            v.fondo = Tinta(c)
        case .plastic(let c):
            v.calotta = .plastica
            v.fondo = Tinta(c)
        case .wood:
            v.calotta = .legno
        case .paper(let c):
            v.calotta = .cartone
            v.fondo = Tinta(c)
        }
        v.scritta = Tinta(skin.plateInk)
        switch skin.deck {
        case .leather(let c):
            v.dorso = Tinta(c)
            v.pelle = true
        case .plastic(let c), .paper(let c):
            v.dorso = Tinta(c)
            v.pelle = false
        case .wood:
            v.pelle = false
        }
        v.etichetta = Tinta(box.ground)
        v.testo = Tinta(box.text)
        v.accento = Tinta(box.accent)
        v.suAccento = Tinta(box.onAccent)
        if settings.lab {
            // il primo ritiro che manca: se l'ora è già passata, il widget dice che le fotografie sono pronte
            v.ritiro = library.rolls.filter { $0.labDelivered != true }.compactMap(\.labReadyAt).min()
        }
        return v
    }

    /// Lascia in vista il contapose, se da quando lo si è lasciato è cambiato qualcosa.
    func leaveShowcase() {
        #if !RULLINO_ESTENSIONE
        // nelle prove automatiche non si lascia niente fuori dall'app
        guard locked == nil, !LabDesk.muted else { return }
        let v = showcase()
        guard v != lastShowcase else { return }
        lastShowcase = v
        v.lascia()
        WidgetCenter.shared.reloadTimelines(ofKind: Vetrina.widget)
        #endif
    }
}
