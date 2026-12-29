import SwiftUI

#if !RULLINO_ESTENSIONE
@main
struct RullinoApp: App {
    @StateObject private var state = RullinoApp.boot()
    @Environment(\.scenePhase) private var phase

    init() {
        #if DEBUG
        // le prove partono sempre da zero
        if Snapshots.active, let id = Bundle.main.bundleIdentifier {
            UserDefaults.standard.removePersistentDomain(forName: id)
        }
        #endif
    }

    var body: some Scene {
        WindowGroup {
            CameraScreen()
                .environmentObject(state)
                .preferredColorScheme(.dark)
                .tint(Ink.orange)
                .onAppear { state.phone.start() }
                #if DEBUG
                .task { await Snapshots.run(state) }
                .task { await Selftest.run(state) }
                #endif
                .onChange(of: phase) { _, new in
                    switch new {
                    case .active:
                        state.phone.resume()
                        // se nel frattempo si è scattato dalla schermata di blocco, le pose entrano adesso
                        state.collectLocked()
                    case .background: state.phone.stop()
                    default: break
                    }
                }
        }
    }

    @MainActor
    private static func boot() -> AppState {
        #if DEBUG
        // nelle prove: la macchina com'è sulla schermata di blocco, con le pose in quella cartella
        if let dir = ProcessInfo.processInfo.environment["RULLINO_LOCKED"] {
            return AppState(locked: .init(folder: URL(fileURLWithPath: dir, isDirectory: true), kit: nil))
        }
        #endif
        return AppState()
    }
}
#endif
