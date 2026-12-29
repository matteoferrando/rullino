import AppIntents
import SwiftUI
import WidgetKit

/// I comandi di Rullino per la schermata di blocco, il Centro di Controllo e il tasto Azione.
@main
struct ComandiRullino: WidgetBundle {
    var body: some Widget {
        ComandoMacchina()
    }
}

/// Un tasto solo: apre la macchina.
struct ComandoMacchina: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "app.rullino.pellicola.comandi.macchina") {
            ControlWidgetButton(action: ApriMacchina()) {
                Label("Rullino", systemImage: "camera.aperture")
            }
        }
        .displayName("Macchina fotografica")
        .description("La macchina a pellicola che hai lasciato in Rullino, pronta a scattare anche dalla schermata di blocco.")
    }
}
