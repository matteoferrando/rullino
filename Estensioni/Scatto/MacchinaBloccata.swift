import ExtensionKit
import Foundation
import LockedCameraCapture
import SwiftUI

/// La macchina di Rullino sulla schermata di blocco. È la stessa dell'app, col corredo che l'app le ha lasciato:
/// si inquadra, si regola, si scatta. Le pose restano latenti in una cartella che l'app ritira al primo avvio.
@main
struct MacchinaBloccata: LockedCameraCaptureExtension {
    var body: some LockedCameraCaptureExtensionScene {
        LockedCameraCaptureUIScene { session in
            MacchinaInMano(session: session)
        }
    }
}

private struct MacchinaInMano: View {
    let session: LockedCameraCaptureSession
    @State private var state: AppState?
    /// L'app non ha ancora lasciato un corredo.
    @State private var empty = false
    @Environment(\.scenePhase) private var phase

    var body: some View {
        ZStack {
            Ink.body.ignoresSafeArea()
            if let state {
                CameraScreen().environmentObject(state)
            } else if empty {
                senzaCorredo
            }
        }
        .preferredColorScheme(.dark)
        .tint(Ink.orange)
        .task { await prepara() }
        .onChange(of: phase) { _, new in
            switch new {
            case .active: state?.phone.resume()
            case .background: state?.phone.stop()
            default: break
            }
        }
    }

    @MainActor
    private func prepara() async {
        guard state == nil else { return }
        guard let kit = await LockScreen.kit() else {
            empty = true
            return
        }
        let session = session
        let made = AppState(locked: .init(folder: session.sessionContentURL, kit: kit,
                                          openApp: { Self.apri(session) }, leave: { LockScreen.leave($0) }))
        state = made
        made.phone.start()
    }

    /// Passa all'app vera: iOS chiede di sbloccare il telefono.
    private static func apri(_ session: LockedCameraCaptureSession) {
        Task { try? await session.openApplication(for: NSUserActivity(activityType: NSUserActivityTypeLockedCameraCapture)) }
    }

    private var senzaCorredo: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("La macchina è ancora nella borsa").font(.poster(22)).foregroundStyle(Ink.print)
            Text("Apri Rullino una volta, a telefono sbloccato: la macchina che lasci lì la ritrovi qui, carica e pronta.")
                .font(.typed(14)).foregroundStyle(Ink.print).lineSpacing(3)
                .fixedSize(horizontal: false, vertical: true)
            Button { Self.apri(session) } label: {
                Text("APRI RULLINO").font(.futura(13, bold: true)).tracking(1)
                    .padding(.horizontal, 14).padding(.vertical, 9)
                    .background(Ink.orange).foregroundStyle(.black)
            }
            .buttonStyle(.plain)
        }
        .padding(18)
        .frame(maxWidth: 310, alignment: .leading)
        .background(Ink.paper)
        .rotationEffect(.degrees(-1))
        .shadow(color: .black.opacity(0.55), radius: 8, y: 4)
        .padding(24)
    }
}
