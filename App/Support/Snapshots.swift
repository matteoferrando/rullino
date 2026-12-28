#if DEBUG
import SwiftUI
import UIKit

/// Solo per lo sviluppo. Avviata con RULLINO_SNAPSHOTS=<cartella>, l'app percorre le proprie schermate,
/// le salva come PNG in quella cartella e si chiude. Serve a controllare l'aspetto senza un telefono.
@MainActor
enum Snapshots {
    /// Vero anche durante la prova automatica (RULLINO_SELFTEST): niente rumori, niente libretto, dati puliti.
    nonisolated static let active = ProcessInfo.processInfo.environment["RULLINO_SNAPSHOTS"] != nil
        || ProcessInfo.processInfo.environment["RULLINO_SELFTEST"] != nil

    static func run(_ state: AppState) async {
        guard let path = ProcessInfo.processInfo.environment["RULLINO_SNAPSHOTS"] else { return }
        let folder = URL(fileURLWithPath: path, isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        await pause(1.0)
        guard let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first,
              let window = scene.windows.first(where: \.isKeyWindow) ?? scene.windows.first else { exit(2) }

        // la finestra prende le misure di un iPhone, con i suoi margini di sicurezza
        // RULLINO_SNAPSHOT_SIZE=375x667 e RULLINO_SNAPSHOT_INSETS=20,0 provano gli altri telefoni
        let env = ProcessInfo.processInfo.environment
        let wh = (env["RULLINO_SNAPSHOT_SIZE"] ?? "393x852").split(separator: "x").compactMap { Double($0) }
        let size = wh.count == 2 ? CGSize(width: wh[0], height: wh[1]) : CGSize(width: 393, height: 852)
        let insets = (env["RULLINO_SNAPSHOT_INSETS"] ?? "59,34").split(separator: ",").compactMap { Double($0) }
        let top = insets.count == 2 ? insets[0] : 59, bottom = insets.count == 2 ? insets[1] : 34
        scene.sizeRestrictions?.minimumSize = size
        scene.sizeRestrictions?.maximumSize = size
        #if targetEnvironment(macCatalyst)
        scene.requestGeometryUpdate(.Mac(systemFrame: CGRect(x: 80, y: 60, width: size.width, height: size.height)))
        #endif
        // sul Mac la barra del titolo occupa già una parte del margine superiore
        let bar = window.safeAreaInsets.top
        window.rootViewController?.additionalSafeAreaInsets = UIEdgeInsets(top: max(0, top - bar), left: 0, bottom: bottom, right: 0)
        await pause(1.5)
        print("finestra", window.bounds.size, "stato", state.phone.status)

        func shot(_ name: String) async {
            state.debugRenderFinder()
            await pause(0.9)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 2
            let all = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
                .sorted { $0.windowLevel.rawValue < $1.windowLevel.rawValue }
            let image = UIGraphicsImageRenderer(bounds: window.bounds, format: format).image { _ in
                for w in all where !w.isHidden { w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
            }
            if ProcessInfo.processInfo.environment["RULLINO_SNAPSHOT_DEBUG"] != nil {
                print("  finestre:", all.map { "\(type(of: $0)) \($0.bounds.size) liv \($0.windowLevel.rawValue)" },
                      "presentato:", window.rootViewController?.presentedViewController.map { "\(type(of: $0))" } ?? "niente")
            }
            try? image.pngData()?.write(to: folder.appendingPathComponent(name + ".png"))
            print("scritta", name)
        }
        func expose(_ n: Int) async {
            for _ in 0..<n {
                state.shoot()
                for _ in 0..<120 {
                    await pause(0.1)
                    if state.developing == 0 { break }
                }
                state.wind()
                await pause(0.15)
            }
        }
        func bag(_ tab: BagTab, _ name: String) async {
            state.openBag = tab
            await pause(1.1)
            await shot(name)
            state.openBag = nil
            await pause(0.9)
        }
        func pick(_ id: String) {
            if let c = state.catalog.camera(id) { state.select(camera: c) } else { print("manca la fotocamera", id) }
        }

        let only = ProcessInfo.processInfo.environment["RULLINO_SNAPSHOT_ONLY"]
        func wanted(_ key: String) -> Bool { only == nil || only!.split(separator: ",").contains(Substring(key)) }

        // 1 · reflex manuale
        if wanted("reflex") {
            await shot("01-reflex-manuale")
            await expose(3)
            await shot("02-dopo-tre-scatti")
        } else {
            await expose(2)
        }

        // 2 · il corredo
        if wanted("corredo") {
            await bag(.camera, "03-corredo-macchine")
            await bag(.lens, "04-corredo-ottiche")
            await bag(.film, "05-corredo-pellicole")
            await bag(.filters, "06-corredo-filtri")
            await bag(.darkroom, "07-sviluppo-colore")
            await bag(.settings, "08-note")
        }

        // 3 · bianco e nero tirato, con filtro
        if let trix = Films.get("trix400") { state.load(film: trix) }
        state.toggle(filter: "o21")
        state.updateRoll {
            $0.ei = 800
            $0.development.developerID = "rodinal50"
            $0.development.n = 1
            $0.development.toning = .selenium
        }
        if wanted("bn") {
            await shot("09-bianco-e-nero")
            await expose(2)
            await bag(.darkroom, "10-sviluppo-bn")
        } else {
            await expose(1)
        }
        state.clearFilters()

        // 4 · altri tipi di fotocamera
        if wanted("macchine") {
            pick("leica-m7")
            state.select(mode: .aperturePriority)
            await pause(0.4)
            await shot("11-telemetro-priorita")
            await expose(1)

            pick("rolleiflex-2.8f")
            await pause(0.4)
            await shot("12-biottica")
            await expose(2)

            pick("polaroid-sx-70")
            await pause(0.4)
            await shot("13-istantanea")
            await expose(2)

            pick("holga-120n")
            await pause(0.4)
            await shot("14-giocattolo")
            await expose(1)

            pick("olympus-mju-ii")
            await pause(0.4)
            await shot("15-compatta")
        }

        // 5 · i materiali delle diverse famiglie di fotocamere
        if wanted("materiali") {
            let tour: [(String, ExposureMode?)] = [
                ("canon-a-1", .shutterPriority), ("nikon-f3", .aperturePriority), ("pentax-k1000", nil), ("contax-t2", nil),
                ("leica-iiif", nil), ("hasselblad-500cm", nil), ("deardorff-8x10", nil), ("polaroid-now", nil),
                ("kodak-funsaver", nil), ("instax-mini-12", nil), ("nikon-f100", .program), ("diana-f-plus", nil),
            ]
            for (i, item) in tour.enumerated() {
                pick(item.0)
                if let m = item.1 { state.select(mode: m) }
                await pause(0.4)
                await shot(String(format: "2%d-%@", i, item.0))
            }
        }

        // 6 · i nomi più lunghi del catalogo: niente deve finire tagliato
        if wanted("lunghi") {
            let cases: [(String, String?, String?)] = [
                ("graflex-speed-graphic", "petzval-portrait-210-3.6", "hie"),
                ("instax-mini-90", nil, "instaxmono"),
                ("fuji-gw690-iii", nil, "lomometropolis"),
                ("zeiss-super-ikonta-532-16", nil, "fomapan200"),
                ("pentax-spotmatic", "smc-takumar-55-1.8", "lomoturquoise"),
                ("sprocket-rocket", nil, "max800"),
                ("voigtlander-bessa-r3a", nil, nil),
                ("lomo-instant-automat", nil, nil),
                ("linhof-technorama-617-s-iii", nil, nil),
            ]
            for (i, item) in cases.enumerated() {
                pick(item.0)
                if let l = item.1.flatMap({ state.catalog.lens($0) }), state.lensOptions.contains(l) { state.select(lens: l) }
                if let f = item.2.flatMap({ Films.get($0) }), state.catalog.films(for: state.camera).contains(f) { state.load(film: f) }
                state.updateRoll {
                    $0.development.developerID = "dektol"
                    $0.development.n = 2
                    $0.development.bleachBypass = true
                    $0.development.toning = .selenium
                }
                await pause(0.4)
                await shot(String(format: "3%d-%@", i, item.0))
            }
            pick("graflex-speed-graphic")
            await bag(.camera, "39-corredo-nomi-lunghi")
            await bag(.lens, "39-ottiche-nomi-lunghi")
        }

        // 7 · il libretto d'istruzioni
        if wanted("guida") {
            pick("canon-a-1")
            await pause(0.3)
            state.showGuide = true
            await pause(0.8)
            await shot("40-libretto")
            state.showGuide = false
            await pause(0.4)
        }

        // 8 · provini e visore
        if wanted("provini") {
            state.showProvini = true
            await pause(1.4)
            await shot("16-provini")
            state.debugViewerRequest += 1
            await pause(1.4)
            await shot("17-visore")
        }
        exit(0)
    }

    private static func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
#endif
