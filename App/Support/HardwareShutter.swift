import SwiftUI
#if !targetEnvironment(macCatalyst)
import AVKit
#endif

/// I pulsanti veri del telefono (volume, Controllo Fotocamera) fanno da pulsante di scatto,
/// con la pressione e il rilascio distinti: così in posa B si tiene premuto davvero.
struct HardwareShutter: UIViewRepresentable {
    var down: () -> Void
    var up: () -> Void

    final class Coordinator {
        var down: () -> Void = {}
        var up: () -> Void = {}
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        #if !targetEnvironment(macCatalyst)
        if #available(iOS 17.2, *) {
            let c = context.coordinator
            let interaction = AVCaptureEventInteraction { event in
                switch event.phase {
                case .began: c.down()
                case .ended, .cancelled: c.up()
                @unknown default: break
                }
            }
            view.addInteraction(interaction)
        }
        #endif
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        context.coordinator.down = down
        context.coordinator.up = up
    }
}
