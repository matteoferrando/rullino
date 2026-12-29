import SwiftUI

extension AppState {
    /// Com'è tenuta la macchina: 0 in piedi; +1 coricata con la cima del telefono a sinistra, −1 con la cima a destra.
    /// Lo dice lo stesso angolo che poi raddrizza la fotografia: comandi e stampa non possono trovarsi in disaccordo.
    /// A testa in giù la macchina resta com'è, e con il libretto aperto anche: le sue frecce sono pensate in piedi.
    var quarter: Int {
        guard settings.wideBody, !showGuide else { return 0 }
        switch phone.extraRotation {
        case 270: return 1
        case 90: return -1
        default: return 0
        }
    }

    #if DEBUG
    /// Nelle prove: gira il telefono di un quarto di giro (vedi `CameraController.debugTurn`).
    func debugTurn(_ quarter: Int) {
        phone.debugTurn(quarter)
        shownDemoFrame = nil
        refreshPreview()
        objectWillChange.send()
    }
    #endif
}
