import SwiftUI

extension View {
    /// Allarga la zona che sente il dito senza cambiare né il disegno né l'ingombro: una targhetta alta venti punti
    /// si prende lo stesso, senza mirare. Va sull'etichetta del pulsante, dopo il suo disegno.
    func reach(top: CGFloat = 0, bottom: CGFloat = 0, sides: CGFloat = 0) -> some View {
        padding(EdgeInsets(top: top, leading: sides, bottom: bottom, trailing: sides))
            .contentShape(Rectangle())
            .padding(EdgeInsets(top: -top, leading: -sides, bottom: -bottom, trailing: -sides))
    }

    /// Lo stesso, sopra e sotto in parti uguali.
    func reach(_ vertical: CGFloat) -> some View { reach(top: vertical, bottom: vertical) }
}
