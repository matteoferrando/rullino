import Foundation
#if canImport(LockedCameraCapture) && !targetEnvironment(macCatalyst)
import AppIntents
import LockedCameraCapture
#endif

/// I contatti fra l'app e la macchina sulla schermata di blocco (da iOS 18; altrove non fanno niente).
/// L'estensione non può leggere le preferenze dell'app né scrivere nel suo archivio: il corredo le arriva
/// attraverso il comando che la apre, e le pose restano in una cartella che l'app ritira al primo avvio.
enum LockScreen {
    /// Su questo telefono la macchina si può aprire dalla schermata di blocco.
    static var available: Bool {
        #if targetEnvironment(macCatalyst)
        // sul Mac serve solo a poter fotografare la pagina delle Note nelle prove
        #if DEBUG
        return true
        #else
        return false
        #endif
        #else
        if #available(iOS 18.0, *) { return true }
        return false
        #endif
    }

    /// Lascia il corredo dove l'altra metà lo ritrova.
    static func leave(_ kit: Data) {
        #if canImport(LockedCameraCapture) && !targetEnvironment(macCatalyst)
        guard #available(iOS 18.0, *) else { return }
        Task { try? await ApriMacchina.updateAppContext(Consegna(corredo: kit)) }
        #endif
    }

    /// Il corredo lasciato dall'app, se ce n'è uno.
    static func kit() async -> Data? {
        #if canImport(LockedCameraCapture) && !targetEnvironment(macCatalyst)
        guard #available(iOS 18.0, *) else { return nil }
        return (try? await ApriMacchina.appContext)?.corredo
        #else
        return nil
        #endif
    }

    /// Le cartelle con le pose scattate dalla schermata di blocco e non ancora ritirate.
    static func waiting() -> [URL] {
        #if canImport(LockedCameraCapture) && !targetEnvironment(macCatalyst) && !RULLINO_ESTENSIONE
        guard #available(iOS 18.0, *) else { return [] }
        return LockedCameraCaptureManager.shared.sessionContentURLs
        #else
        return []
        #endif
    }

    /// Le pose sono in archivio: la cartella si può restituire a iOS.
    static func clear(_ folder: URL) {
        #if canImport(LockedCameraCapture) && !targetEnvironment(macCatalyst) && !RULLINO_ESTENSIONE
        guard #available(iOS 18.0, *) else { return }
        Task { try? await LockedCameraCaptureManager.shared.invalidateSessionContent(at: folder) }
        #endif
    }

    /// Avvisa quando compare una cartella nuova, anche con l'app già aperta.
    static func watch(_ found: @escaping @MainActor () -> Void) {
        #if canImport(LockedCameraCapture) && !targetEnvironment(macCatalyst) && !RULLINO_ESTENSIONE
        guard #available(iOS 18.0, *) else { return }
        Task {
            for await update in LockedCameraCaptureManager.shared.sessionContentUpdates {
                switch update {
                case .initial, .added: await found()
                default: break
                }
            }
        }
        #endif
    }
}
