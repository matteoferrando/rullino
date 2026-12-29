import AppIntents
import Foundation

#if canImport(LockedCameraCapture) && !targetEnvironment(macCatalyst)

/// Quello che l'app lascia alla macchina sulla schermata di blocco: il corredo com'era, chiuso in una busta.
/// Chi lo apre sa che cosa c'è dentro; qui basta che viaggi.
struct Consegna: Codable, Sendable {
    var versione = 1
    var corredo: Data
}

/// Il comando che apre la macchina: dalla schermata di blocco, dal Centro di Controllo,
/// dal tasto Azione e dal Controllo Fotocamera.
@available(iOS 18.0, *)
struct ApriMacchina: CameraCaptureIntent {
    typealias AppContext = Consegna

    static let title: LocalizedStringResource = "Apri la macchina fotografica"
    static let description = IntentDescription("Apre Rullino con la macchina in mano, pronta a scattare.")

    @MainActor
    func perform() async throws -> some IntentResult {
        .result()
    }
}

#endif
