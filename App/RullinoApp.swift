import SwiftUI

@main
struct RullinoApp: App {
    @StateObject private var state = AppState()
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
                    case .active: state.phone.resume()
                    case .background: state.phone.stop()
                    default: break
                    }
                }
        }
    }
}
