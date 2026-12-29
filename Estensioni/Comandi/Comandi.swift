import AppIntents
import SwiftUI
import WidgetKit

/// Quello che Rullino mette fuori dall'app: il comando per la schermata di blocco, il Centro di Controllo e il tasto Azione,
/// il widget del contapose e il tagliando del laboratorio.
@main
struct ComandiRullino: WidgetBundle {
    var body: some Widget {
        ComandoMacchina()
        WidgetContapose()
        WidgetAttesa()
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
