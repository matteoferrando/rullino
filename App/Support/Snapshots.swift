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
        let wh = (env["RULLINO_SNAPSHOT_SIZE"] ?? "394x854").split(separator: "x").compactMap { Double($0) }
        let size = wh.count == 2 ? CGSize(width: wh[0], height: wh[1]) : CGSize(width: 394, height: 854)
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
            // SCALE=3 per le schermate dello Store alla misura esatta in pixel
            format.scale = CGFloat(Double(ProcessInfo.processInfo.environment["RULLINO_SCALE"] ?? "") ?? 2)
            let all = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
                .sorted { $0.windowLevel.rawValue < $1.windowLevel.rawValue }
            // il Mac arrotonda la finestra a modo suo (402×874 diventa 403×875): l'immagine esce alla misura chiesta,
            // lasciando fuori il punto in più a destra e in basso
            let grown = window.bounds.size
            let exact = grown.width >= size.width && grown.height >= size.height
                && grown.width - size.width <= 3 && grown.height - size.height <= 3
            let frame = exact ? CGRect(origin: .zero, size: size) : window.bounds
            var image = UIGraphicsImageRenderer(bounds: frame, format: format).image { _ in
                for w in all where !w.isHidden { w.drawHierarchy(in: w.bounds, afterScreenUpdates: true) }
            }
            // a macchina coricata la schermata si salva già dritta, com'è per chi tiene il telefono girato
            if state.quarter != 0, let cg = image.cgImage {
                image = UIImage(cgImage: Darkroom.rotate(cg, clockwise: state.quarter > 0 ? 270 : 90))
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

        // ORIENT=sinistra (o destra): tutto il giro si fa col telefono girato di un quarto di giro
        let turned: Int = { switch env["RULLINO_ORIENT"] { case "sinistra": return 1; case "destra": return -1; default: return 0 } }()
        if turned != 0 {
            state.debugTurn(turned)
            await pause(0.8)
        }

        let only = ProcessInfo.processInfo.environment["RULLINO_SNAPSHOT_ONLY"]
        func wanted(_ key: String) -> Bool { only == nil || only!.split(separator: ",").contains(Substring(key)) }

        // la tavola di prova dei campioni, com'è prima di passare dal motore
        if only == "tavola" {
            for (name, aspect) in [("3x2", 1.5), ("quadrata", 1.0), ("617", 2.83)] {
                if let card = TestCard.image(aspect: aspect) {
                    try? UIImage(cgImage: card).pngData()?.write(to: folder.appendingPathComponent("41-tavola-\(name).png"))
                    print("scritta 41-tavola-\(name)", card.width, "x", card.height)
                }
            }
            exit(0)
        }

        // la tavola di tutte le sagome del catalogo, per guardarle una accanto all'altra
        if only == "sagome" {
            let all = state.catalog.cameras.sorted { ($0.type, $0.year, $0.id) < ($1.type, $1.year, $1.id) }
            let columns = 6, perPage = 42
            var page = 0
            for start in stride(from: 0, to: all.count, by: perPage) {
                page += 1
                let list = Array(all[start..<min(start + perPage, all.count)])
                let rows = (list.count + columns - 1) / columns
                let sheet = VStack(alignment: .leading, spacing: 8) {
                    ForEach(0..<rows, id: \.self) { r in
                        HStack(alignment: .top, spacing: 6) {
                            ForEach(0..<columns, id: \.self) { c in
                                let i = r * columns + c
                                VStack(spacing: 2) {
                                    if i < list.count {
                                        CameraGlyph(camera: list[i], scale: 1.5)
                                        Text(verbatim: list[i].id).font(.system(size: 8)).foregroundStyle(Ink.print).lineLimit(1)
                                    }
                                }
                                .frame(width: 132)
                            }
                        }
                    }
                }
                .padding(12)
                .background(Ink.paper)
                let renderer = ImageRenderer(content: sheet)
                renderer.scale = 2
                try? renderer.uiImage?.pngData()?.write(to: folder.appendingPathComponent("40-sagome-\(page).png"))
                print("scritta 40-sagome-\(page)")
            }
            exit(0)
        }

        // la rassegna dei campioni: ogni riquadro che il catalogo mette accanto a una scelta, su fogli con la didascalia
        if only == "rassegna" {
            typealias Cell = (label: String, image: CGImage?)
            func make(_ setup: ShotSetup) async -> CGImage? { try? await state.darkroom.sample(SampleSpec(setup: setup, long: 360)) }
            func write(_ name: String, _ cells: [Cell], columns: Int = 6, rows perPage: Int = 5) {
                var page = 0
                for start in stride(from: 0, to: cells.count, by: columns * perPage) {
                    page += 1
                    let list = Array(cells[start..<min(start + columns * perPage, cells.count)])
                    let rows = (list.count + columns - 1) / columns
                    let sheet = VStack(alignment: .leading, spacing: 6) {
                        ForEach(0..<rows, id: \.self) { r in
                            HStack(alignment: .top, spacing: 4) {
                                ForEach(0..<columns, id: \.self) { c in
                                    let i = r * columns + c
                                    VStack(alignment: .leading, spacing: 1) {
                                        if i < list.count {
                                            if let cg = list[i].image {
                                                Image(decorative: cg, scale: 1).resizable().aspectRatio(contentMode: .fit)
                                            } else {
                                                Color.red.frame(height: 40)
                                            }
                                            Text(verbatim: list[i].label).font(.system(size: 9, weight: .medium)).foregroundStyle(Ink.print)
                                                .lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                        }
                                    }
                                    .frame(width: 180, alignment: .topLeading)
                                }
                            }
                        }
                    }
                    .padding(8)
                    .background(Ink.paper)
                    let renderer = ImageRenderer(content: sheet)
                    renderer.scale = 2
                    try? renderer.uiImage?.jpegData(compressionQuality: 0.9)?.write(to: folder.appendingPathComponent("\(name)-\(page).jpg"))
                    print("scritta \(name)-\(page)")
                }
            }
            let color = Films.get("portra400") ?? state.film
            let mono = Films.get("trix400") ?? state.film
            let wanted = env["RULLINO_RASSEGNA"].map { Set($0.split(separator: ",").map(String.init)) }
            func part(_ key: String) -> Bool { wanted?.contains(key) ?? true }

            // 1 · i filtri: ognuno su una pellicola a colori e su una in bianco e nero
            if part("filtri") {
                var cells: [Cell] = []
                cells.append(("SENZA FILTRO · colore", await make(state.sampleSetup(film: color))))
                cells.append(("SENZA FILTRO · B/N", await make(state.sampleSetup(film: mono))))
                for f in Filters.all {
                    cells.append(("\(f.id) · \(f.name) · colore", await make(state.sampleSetup(film: color, filters: [f]))))
                    cells.append(("\(f.id) · B/N", await make(state.sampleSetup(film: mono, filters: [f]))))
                }
                if let ir = Films.all.first(where: { $0.look.infrared >= 1 }) {
                    cells.append(("\(ir.id) · SENZA FILTRO", await make(state.sampleSetup(film: ir))))
                    for id in ["y8", "o21", "r25", "r72"] {
                        if let f = Filters.get(id) { cells.append(("\(ir.id) · \(id)", await make(state.sampleSetup(film: ir, filters: [f])))) }
                    }
                }
                if let slide = Films.get("provia100f") {
                    cells.append(("provia100f · SENZA FILTRO", await make(state.sampleSetup(film: slide))))
                    for id in ["81c", "80a", "pl", "sepia", "gsun"] {
                        if let f = Filters.get(id) { cells.append(("provia100f · \(id)", await make(state.sampleSetup(film: slide, filters: [f])))) }
                    }
                }
                write("r1-filtri", cells, rows: 4)
            }

            // 1b · i vetri: il disegno di ogni filtro accanto al suo nome, e qualcuno impilato
            if part("vetri") {
                let stacks: [[String]] = [["y8", "pl"], ["81a", "nd4"], ["o21", "gnd"], ["star4", "mist14"], ["r25", "nd8", "pl"]]
                let sheet = VStack(alignment: .leading, spacing: 10) {
                    ForEach(0..<((Filters.all.count + 5) / 6), id: \.self) { r in
                        HStack(alignment: .top, spacing: 8) {
                            ForEach(Filters.all.dropFirst(r * 6).prefix(6)) { f in
                                VStack(spacing: 4) {
                                    FilterGlass(filters: [f], size: 42)
                                    Text(verbatim: f.name).font(.system(size: 9, weight: .medium)).foregroundStyle(Ink.print)
                                        .multilineTextAlignment(.center).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                                }
                                .frame(width: 96)
                            }
                        }
                    }
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(stacks, id: \.self) { ids in
                            VStack(spacing: 4) {
                                FilterGlass(filters: ids.compactMap { Filters.get($0) }, size: 42)
                                Text(verbatim: ids.joined(separator: " + ")).font(.system(size: 9, weight: .medium)).foregroundStyle(Ink.print)
                            }
                            .frame(width: 96)
                        }
                    }
                }
                .padding(12)
                .background(Ink.paper)
                let renderer = ImageRenderer(content: sheet)
                renderer.scale = 3
                try? renderer.uiImage?.jpegData(compressionQuality: 0.92)?.write(to: folder.appendingPathComponent("r1b-vetri.jpg"))
            }

            // 2 · lo sviluppo: ogni scelta della scheda, una alla volta, per le tre famiglie
            if part("sviluppo") {
                for id in ["portra400", "provia100f", "trix400"] {
                    guard let film = Films.get(id) else { continue }
                    var cells: [Cell] = []
                    func add(_ label: String, ei: Int? = nil, expired: Double = 0, _ change: (inout Development) -> Void = { _ in }) async {
                        var d = Development()
                        change(&d)
                        cells.append((label, await make(state.sampleSetup(film: film, development: d, ei: ei, expired: expired))))
                    }
                    await add("\(id) · DI NORMA")
                    for n in [-2, -1, 1, 2, 3] {
                        let ei = Int((Double(film.iso) * pow(2, Double(n))).rounded())
                        await add("EI \(ei) · \(Developers.label(n: n))", ei: ei) { $0.n = n }
                    }
                    for n in [-2, 2] { await add("EI nominale · \(Developers.label(n: n))") { $0.n = n } }
                    for stops in [-2.0, 2.0] {
                        let ei = Int((Double(film.iso) * pow(2, stops)).rounded())
                        await add("EI \(ei) · N (sviluppo normale)", ei: ei)
                    }
                    for dev in Developers.options(for: film).dropFirst() { await add("bagno \(dev.id)") { $0.developerID = dev.id } }
                    for a in Agitation.allCases where a != .normal { await add("agitazione \(a.rawValue)") { $0.agitation = a } }
                    await add("senza sbianca") { $0.bleachBypass = true }
                    for g in [0, 1, 3, 4, 5] { await add("carta grado \(g)") { $0.paperGrade = g } }
                    for t in Toning.allCases where t != .none { await add("viraggio \(t.rawValue)") { $0.toning = t } }
                    for e in [0.5, 1.0] { await add("scaduta \(e)", expired: e) }
                    if film.look.kind != .bw {
                        // una pellicola a colori in un rivelatore B/N si stampa come un bianco e nero: carta e viraggi devono valere
                        await add("d76 + carta 5") { $0.developerID = "d76"; $0.paperGrade = 5 }
                        await add("d76 + carta 0") { $0.developerID = "d76"; $0.paperGrade = 0 }
                        await add("d76 + seppia") { $0.developerID = "d76"; $0.toning = .sepia }
                        await add("d76 + stand") { $0.developerID = "d76"; $0.agitation = .stand }
                    }
                    write("r2-sviluppo-\(id)", cells)
                }
            }

            // 3 · tutte le pellicole, accanto alla tavola com'è
            if part("pellicole") {
                var cells: [Cell] = [("LA TAVOLA", TestCard.image(aspect: state.format.w / state.format.h, height: 240))]
                for f in Films.all { cells.append(("\(f.id) · \(f.iso) · \(f.category.rawValue)", await make(state.sampleSetup(film: f)))) }
                write("r3-pellicole", cells)
            }

            // 4 · le ottiche: quelle della macchina in mano e, del catalogo, le più estreme per ogni difetto
            if part("ottiche") {
                let all = state.catalog.lenses
                var picked: [(String, Lens)] = state.lensOptions.prefix(6).map { ("in mano", $0) }
                func top(_ what: String, _ n: Int = 4, _ key: (Lens) -> Double) {
                    for l in all.sorted(by: { key($0) > key($1) }).prefix(n) where !picked.contains(where: { $0.1.id == l.id }) {
                        picked.append((what + String(format: " %.2f", abs(key(l))), l))
                    }
                }
                top("vignetta") { $0.vignette }
                top("morbida aperta") { $0.softOpen }
                top("angoli molli") { $0.cornerSoft }
                top("barile") { $0.distortion }
                top("cuscinetto") { -$0.distortion }
                top("aberr. cromatica") { $0.ca }
                top("riflessi") { $0.flare }
                top("vortice") { $0.swirl }
                top("poco contrasto") { -$0.contrast }
                top("calda") { $0.warmth }
                top("fredda") { -$0.warmth }
                top("poco nitida") { -$0.sharpness }
                top("nitidissima", 2) { $0.sharpness }
                var cells: [Cell] = []
                for (why, l) in picked {
                    cells.append(("\(l.id) f/\(Exposure.ring(aperture: l.maxAperture)) · \(why)", await make(state.sampleSetup(film: color, lens: l, aperture: l.maxAperture))))
                    let stop = AppState.workingAperture(l)
                    if stop >= l.maxAperture * 1.4 {
                        cells.append(("\(l.id) chiusa a f/\(Exposure.ring(aperture: stop))", await make(state.sampleSetup(film: color, lens: l, aperture: stop))))
                    }
                }
                write("r4-ottiche", cells)
            }
            exit(0)
        }

        // i riti: tutte le figure a quattro momenti del gesto, poi sopra la macchina, nel corredo e fra i provini
        if only == "riti" {
            func used(_ film: String, _ format: String, _ exposed: Int) -> Roll {
                var r = Roll(filmID: film, cameraID: state.camera.id, formatID: format, frames: max(exposed, 12), ei: 400)
                r.exposed = exposed
                return r
            }
            let instant = Films.all.first { $0.category == .instant }
            var rites: [(String, Rite)] = []
            func add(_ name: String, _ rite: Rite?) { if let rite { rites.append((name, rite)) } else { print("manca il rito", name) } }
            add("riavvolgere", state.riteOfUnloading(used("portra400", "135", 36)))
            add("fine-rullo", state.riteOfUnloading(used("hp5", "66", 12)))
            if let f = Films.get("trix400") { add("caricare-135", state.riteOfLoading(f, format: Formats.get("135"), frames: 36)) }
            if let f = Films.get("provia100f") { add("caricare-120", state.riteOfLoading(f, format: Formats.get("66"), frames: 12)) }
            if let f = Films.get("gold200") { add("cartuccia", state.riteOfLoading(f, format: Formats.get("110"), frames: 24)) }
            if let f = instant { add("pacco", state.riteOfLoading(f, format: Formats.get("polaroid"), frames: 8)) }
            if let f = Films.get("hp5") { add("chassis", state.riteOfLoading(f, format: Formats.get("4x5"), frames: 2)) }
            add("tank", state.riteOfDeveloping(used("trix400", "135", 36)))
            add("tank-colore", state.riteOfDeveloping(used("portra400", "135", 36)))
            var atLab = used("gold200", "135", 24)
            atLab.labReadyAt = Date().addingTimeInterval(3600)
            add("busta", state.riteOfDeveloping(atLab))

            let moments: [Double] = [0.12, 0.4, 0.66, 0.96]
            for half in [rites.prefix(5), rites.dropFirst(5)] where !half.isEmpty {
                let page = Array(half)
                let sheet = VStack(alignment: .leading, spacing: 26) {
                    ForEach(0..<page.count, id: \.self) { i in
                        HStack(alignment: .top, spacing: 22) {
                            ForEach(0..<moments.count, id: \.self) { m in
                                RiteCard(rite: page[i].1, frozen: moments[m]).frame(width: 344)
                            }
                        }
                    }
                }
                .padding(30)
                .background(Color(white: 0.2))
                let renderer = ImageRenderer(content: sheet)
                renderer.scale = 2
                let name = "60-riti-\(page.first?.0 ?? "")"
                try? renderer.uiImage?.pngData()?.write(to: folder.appendingPathComponent(name + ".png"))
                print("scritta", name)
            }

            func show(_ name: String, at moment: Double) {
                state.riteFrozen = moment
                state.rite = rites.first { $0.0 == name }?.1
            }
            show("caricare-135", at: 0.4)
            await pause(0.8)
            await shot("61-rito-sulla-macchina")
            show("riavvolgere", at: 0.5)
            await pause(0.6)
            await shot("62-rito-riavvolgere")
            state.rite = nil
            state.openBag = .darkroom
            await pause(1.1)
            show("tank", at: 0.7)
            await pause(0.6)
            await shot("63-rito-nel-corredo")
            state.rite = nil
            state.openBag = nil
            await pause(0.9)
            state.showProvini = true
            await pause(1.1)
            show("busta", at: 0.8)
            await pause(0.6)
            await shot("64-rito-fra-i-provini")
            state.rite = nil
            state.showProvini = false
            await pause(0.9)
            state.debugNoteAnchor = "gesti"
            await bag(.settings, "65-note-gesti")
            // i rumori registrati: la macchina in mano ha lo scatto suo
            try? OwnSounds.save(SoundSynth.render(.cock), state.camera.id, .shot, in: state.library.root)
            state.refreshOwnSounds()
            state.debugNoteAnchor = "rumori"
            await bag(.settings, "66-note-rumori")
            state.removeSound(.shot)
            if Lingua.english {
                try? Lingua.missing.sorted().joined(separator: "\n").write(to: folder.appendingPathComponent("non-tradotti.txt"), atomically: true, encoding: .utf8)
            }
            exit(0)
        }

        // il widget del contapose e il tagliando del laboratorio, disegnati con le stesse facce che usa l'estensione
        if only == "widget" {
            let now = Date()
            func face(_ id: String, exposed: Int, lab: Date? = nil) -> Vetrina {
                pick(id)
                var v = state.showcase()
                v.scattate = min(exposed, v.pose)
                v.ritiro = lab
                return v
            }
            func tile<V: View>(_ view: V, _ w: CGFloat, _ h: CGFloat) -> some View {
                view.frame(width: w, height: h).background(Ink.body).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
            }
            func write<V: View>(_ view: V, _ name: String) {
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                try? renderer.uiImage?.pngData()?.write(to: folder.appendingPathComponent(name + ".png"))
                print("scritta", name)
            }
            let wall = LinearGradient(colors: [Color(red: 0.22, green: 0.27, blue: 0.33), Color(red: 0.10, green: 0.11, blue: 0.14)],
                                      startPoint: .top, endPoint: .bottom)
            let faces: [Vetrina] = [
                face("nikon-fm2", exposed: 13),
                face("nikon-f3", exposed: 0),
                face("contax-t2", exposed: 999),
                face("instax-wide-300", exposed: 4, lab: now.addingTimeInterval(40 * 60)),
                face("polaroid-sx-70", exposed: 3, lab: LabWait.morning.ready(from: now)),
                face("instax-mini-12", exposed: 10),
                face("kodak-funsaver", exposed: 26, lab: now.addingTimeInterval(-60)),
                face("deardorff-8x10", exposed: 1),
                face("diana-f-plus", exposed: 7),
            ]
            for (page, list) in [Array(faces.prefix(5)), Array(faces.dropFirst(5))].enumerated() {
                let sheet = VStack(alignment: .leading, spacing: 18) {
                    ForEach(0..<list.count, id: \.self) { i in
                        HStack(spacing: 18) {
                            tile(FacciaPiccola(v: list[i]), 170, 170)
                            tile(FacciaLarga(v: list[i], ora: now), 364, 170)
                            tile(FacciaPiccola(v: list[i]), 155, 155)
                        }
                    }
                }
                .padding(24)
                .background(wall)
                write(sheet, "80-widget-home-\(page + 1)")
            }

            // la schermata di blocco, la Home di un colore solo, il tagliando
            let one = faces[0], away = faces[3]
            let receipt = Ricevuta(busta: 9841, pellicola: away.pellicola, pose: 36, consegna: now.addingTimeInterval(-20 * 60),
                                   ritiro: now.addingTimeInterval(40 * 60))
            let lock = VStack(alignment: .leading, spacing: 22) {
                Text(verbatim: one.frazione + " · " + one.pellicola).font(.system(size: 15, weight: .semibold))
                HStack(spacing: 16) {
                    FacciaTonda(v: one).frame(width: 76, height: 76).background(Circle().fill(.white.opacity(0.16)))
                    FacciaTonda(v: faces[1]).frame(width: 76, height: 76).background(Circle().fill(.white.opacity(0.16)))
                    FacciaTonda(v: faces[2]).frame(width: 76, height: 76).background(Circle().fill(.white.opacity(0.16)))
                    FacciaTonda(v: faces[4]).frame(width: 76, height: 76).background(Circle().fill(.white.opacity(0.16)))
                }
                HStack(spacing: 16) {
                    FacciaRiga(v: one, ora: now).frame(width: 172, height: 76)
                    FacciaRiga(v: away, ora: now).frame(width: 172, height: 76)
                }
                HStack(spacing: 16) {
                    FacciaRiga(v: faces[6], ora: now).frame(width: 172, height: 76)
                    FacciaRiga(v: faces[7], ora: now).frame(width: 172, height: 76)
                }
                HStack(spacing: 18) {
                    FacciaSemplice(v: one, ora: now, larga: false).frame(width: 170, height: 170)
                        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white.opacity(0.12)))
                    FacciaSemplice(v: away, ora: now, larga: true).frame(width: 364, height: 170)
                        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white.opacity(0.12)))
                }
                HStack(spacing: 18) {
                    FacciaSemplice(v: faces[2], ora: now, larga: true).frame(width: 364, height: 170)
                        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(.white.opacity(0.12)))
                    FacciaVuota().frame(width: 170, height: 170)
                        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Ink.body))
                }
                Tagliando(r: receipt, pronte: false).frame(width: 370)
                    .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Smalto.carta))
                Tagliando(r: receipt, pronte: true).frame(width: 370)
                    .background(RoundedRectangle(cornerRadius: 26, style: .continuous).fill(Smalto.carta))
                HStack(spacing: 14) {
                    Caricatore().frame(width: 14, height: 18)
                    Caricatore().frame(width: 56, height: 72)
                }
                .padding(12)
                .background(Capsule().fill(.black))
            }
            .foregroundStyle(.white)
            .padding(24)
            .background(wall)
            .environment(\.colorScheme, .dark)
            write(lock, "81-widget-blocco")
            if !Parole.mancanti.isEmpty {
                try? Parole.mancanti.sorted().joined(separator: "\n").write(to: folder.appendingPathComponent("non-tradotti.txt"), atomically: true, encoding: .utf8)
                print("frasi senza tavola", Parole.mancanti.sorted())
            }
            exit(0)
        }

        // 0 · la macchina com'è sulla schermata di blocco (l'app è partita con RULLINO_LOCKED)
        if state.isLocked {
            await shot("70-blocco-macchina")
            await expose(1)
            state.openBag = .film
            await pause(0.8)
            await shot("71-blocco-cartellino")
            state.lockedPrompt = nil
            await pause(0.5)
            state.rollFinishedPrompt = true
            await pause(0.8)
            await shot("72-blocco-rullino-finito")
            if Lingua.english {
                try? Lingua.missing.sorted().joined(separator: "\n").write(to: folder.appendingPathComponent("non-tradotti.txt"), atomically: true, encoding: .utf8)
            }
            exit(0)
        }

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
            state.debugNoteAnchor = "diagnostica"
            await bag(.settings, "08-note-diagnostica")
            state.debugNoteAnchor = nil
        }

        // 2b · i campioni di resa: le pagine del catalogo coi riquadri, i fogli di prova, e le stampe com'escono dal motore
        if wanted("campioni") {
            func page(_ tab: BagTab, _ name: String, sample: SampleSubject? = nil, compare: Bool = false) async {
                state.openBag = tab
                await pause(2.6)
                if let sample {
                    state.debugCompare = compare
                    state.openSample = sample
                    await pause(compare ? 5.2 : 3.6)
                }
                await shot(name)
                if sample != nil {
                    state.openSample = nil
                    state.debugCompare = false
                    await pause(0.9)
                }
                state.openBag = nil
                await pause(0.9)
            }
            await page(.film, "42-campioni-pellicole")
            await page(.lens, "43-campioni-ottiche")
            await page(.filters, "44-campioni-filtri")
            // la lista dei filtri è lunga: la si guarda anche più giù, un gruppo alla volta
            for (n, id) in ["85b", "o21", "r72", "gtob", "mist1", "star6", "sepia"].enumerated() {
                state.debugNoteAnchor = id
                await page(.filters, "44\(Character(UnicodeScalar(UInt8(98 + n))))-campioni-filtri-\(id)")
            }
            state.debugNoteAnchor = nil
            if let sepia = Filters.get("sepia") {
                await page(.filters, "48c-foglio-filtro-seppia", sample: state.sample(filter: sepia))
            }
            await page(.film, "46-foglio-pellicola", sample: state.sample(film: state.film))
            await page(.lens, "47-foglio-ottica", sample: state.sample(lens: state.lens))
            if let star = Filters.get("star6") {
                await page(.filters, "48-foglio-filtro", sample: state.sample(filter: star))
                await page(.filters, "48b-foglio-filtro-confronto", sample: state.sample(filter: star), compare: true)
            }
            await page(.film, "46b-foglio-pellicola-confronto", sample: state.sample(film: state.film), compare: true)
            let nominal = state.film.iso
            state.updateRoll { $0.ei = nominal * 4; $0.development.n = 2 }
            await page(.darkroom, "45-campioni-sviluppo")
            await page(.darkroom, "49-foglio-sviluppo", sample: state.sampleOfSheet())
            state.updateRoll { $0.ei = nominal; $0.development = Development() }

            // le stampe grezze: tre pellicole per famiglia, intere e nel particolare
            if env["RULLINO_RAW"] != nil {
                func write(_ image: CGImage?, _ name: String) {
                    guard let image else { print("campione mancato:", name); return }
                    try? UIImage(cgImage: image).pngData()?.write(to: folder.appendingPathComponent(name + ".png"))
                }
                let films = state.catalog.films(for: state.camera)
                let a = state.format.w / state.format.h
                var n = 0
                for category in FilmStock.Category.allCases {
                    for f in films.filter({ $0.category == category }).prefix(3) {
                        n += 1
                        let setup = state.sampleSetup(film: f)
                        write(try? await state.darkroom.sample(SampleSpec(setup: setup, long: 720)), String(format: "50-resa-%02d-%@", n, f.id))
                        write(try? await state.darkroom.sample(SampleSpec(setup: setup, long: 480, window: TestCard.window(.house, aspect: a))),
                              String(format: "51-particolare-%02d-%@", n, f.id))
                        write(try? await state.darkroom.sample(SampleSpec(setup: setup, long: 480, window: TestCard.window(.lights, aspect: a))),
                              String(format: "52-luci-%02d-%@", n, f.id))
                    }
                }
                for id in ["pl", "o21", "r25", "gnd", "mist1", "star6", "calza", "sepia"] {
                    guard let f = Filters.get(id) else { continue }
                    write(try? await state.darkroom.sample(SampleSpec(setup: state.sampleSetup(filters: [f]), long: 720)), "53-filtro-\(id)")
                }
                for l in state.lensOptions.prefix(8) {
                    let setup = state.sampleSetup(lens: l, aperture: l.maxAperture)
                    write(try? await state.darkroom.sample(SampleSpec(setup: setup, long: 720)), "54-ottica-\(l.id)")
                    write(try? await state.darkroom.sample(SampleSpec(setup: setup, long: 480, window: TestCard.window(.corner, aspect: a))), "55-angolo-\(l.id)")
                }
            }
            await state.darkroom.clearSamples()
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
            // i filtri visti con un bianco e nero in macchina: quelli da colore, e il seppia
            for (n, id) in ["81a", "y15", "sepia"].enumerated() {
                state.debugNoteAnchor = id
                await bag(.filters, "10\(Character(UnicodeScalar(UInt8(98 + n))))-filtri-bn-\(id)")
            }
            state.debugNoteAnchor = nil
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

        // 7b · le funzioni nuove: corredi, accessori, pose latenti, laboratorio
        if wanted("nuovi") {
            pick("nikon-fm2")
            state.showKits = true
            await pause(1.2)
            await shot("50-primo-avvio-corredi")
            state.showKits = false
            await pause(0.8)
            if let kit = Kits.builtin.first { state.take(kit) }
            state.saveKit(named: "Domenica al mare")
            await bag(.camera, "51-macchine-con-corredi")
            state.openBag = .camera
            await pause(1.0)
            state.debugKitsRequest += 1
            await pause(1.2)
            await shot("51-corredi")
            state.openBag = nil
            await pause(1.0)

            pick("olympus-mju-ii")
            state.flashOn = true
            state.selfTimer = true
            await pause(2.8)
            await shot("52-flash-autoscatto")
            state.flashOn = false
            state.selfTimer = false

            pick("nikon-fm2")
            state.select(mode: .manual)
            state.doubleExposure = true
            state.shoot()
            for _ in 0..<80 { await pause(0.1); if state.developing == 0 { break } }
            await shot("53-doppia-in-attesa")
            state.wind()
            state.shoot()
            for _ in 0..<80 { await pause(0.1); if state.developing == 0 { break } }
            state.wind()
            state.shutter = Exposure.bulb
            state.shutterDown()
            await pause(1.2)
            await shot("54-posa-b-aperta")
            state.shutterUp()
            for _ in 0..<80 { await pause(0.1); if state.developing == 0 { break } }
            state.wind()
            state.shutter = 1.0 / 125

            // pose latenti e rullino finito da sviluppare
            state.settings.developWhenFinished = true
            if let f = Films.get("hp5") { state.load(film: f) }
            for _ in 0..<4 {
                state.shoot()
                for _ in 0..<80 { await pause(0.1); if state.developing == 0 { break } }
                state.wind()
            }
            await shot("55-pose-latenti")
            state.updateRoll { $0.exposed = $0.frames }
            await bag(.darkroom, "56-sviluppa-il-rullino")
            state.settings.lab = true
            state.settings.labWait = .morning
            state.debugNoteAnchor = "sviluppo"
            await bag(.settings, "57-note-laboratorio")
            state.debugNoteAnchor = "archivio"
            await bag(.settings, "57-note-archivio")
            state.debugNoteAnchor = "blocco"
            await bag(.settings, "57-note-blocco")
            state.debugNoteAnchor = "meccanica"
            await bag(.settings, "57-note-meccanica")
            state.debugNoteAnchor = nil
            state.showProvini = true
            await pause(1.4)
            await shot("58-provini-latenti")
            state.developRoll(state.roll.id)
            for _ in 0..<200 { await pause(0.1); if state.rollProgress.isEmpty { break } }
            await pause(0.6)
            await shot("59-provini-al-laboratorio")
            state.showProvini = false
            await pause(0.8)
            state.settings.lab = false
            state.settings.developWhenFinished = false
            state.settings.plainNames = true
            await pause(0.4)
            await shot("60-nomi-descrittivi")
            await bag(.camera, "61-corredo-nomi-descrittivi")
            await bag(.film, "62-pellicole-nomi-descrittivi")
            await bag(.lens, "63-ottiche-nomi-descrittivi")
            await bag(.darkroom, "64-sviluppo-nomi-descrittivi")
            if ProcessInfo.processInfo.environment["RULLINO_NEUTRAL"] == nil { state.settings.plainNames = false }
            await pause(0.3)
            // il lampeggiatore sulla slitta di una reflex che non ha un flash suo
            pick("nikon-fm2")
            state.flashOn = true
            await pause(0.7)
            await shot("65-lampeggiatore-a-slitta")
            state.flashOn = false
            state.notice = nil
            await pause(0.3)
        }

        // 7b · gli zoom: la ghiera delle focali su una reflex, il bilanciere su una compatta, le schede nel corredo
        if wanted("zoom") {
            let cat = state.catalog
            for (i, id) in ["nikon-fm2", "canon-a-1", "leica-m6"].enumerated() {
                guard let cam = cat.camera(id), let zoom = cat.lenses(for: cam).first(where: \.isZoom) else { continue }
                state.select(camera: cam)
                // nel giro completo si arriva qui a rullino finito: se ne carica uno nuovo, per vedere il mirino
                if i == 0, let trix = Films.get("trix400") { state.load(film: trix) }
                state.select(lens: zoom)
                let stops = state.lens.zoomStops
                state.zoom(to: stops[stops.count / 2])
                await pause(0.7)
                await shot("8\(i)-zoom-\(id)")
                if i == 0 {
                    await bag(.lens, "83-zoom-corredo")
                    state.zoom(to: stops[stops.count - 1])
                    await pause(0.6)
                    await shot("84-zoom-tutto-tele")
                }
            }
            let compacts = cat.cameras.filter { c in c.type == "compact" && (c.lens.flatMap { cat.lens($0) }?.isZoom ?? false) }
            for (i, cam) in compacts.prefix(2).enumerated() {
                state.select(camera: cam)
                state.zoom(to: state.lens.focalShort)
                await pause(0.7)
                await shot("85-zoom-compatta-\(i)-grandangolo")
                state.zoom(to: state.lens.focalEnd)
                await pause(0.7)
                await shot("86-zoom-compatta-\(i)-tele")
                if i == 0 { await bag(.lens, "87-zoom-compatta-corredo") }
            }
            pick("nikon-fm2")
        }

        // 7c · il fuoco a mano: l'interruttore nelle Note, stigmometro, telemetro, vetro smerigliato, scala a stima
        if wanted("fuoco") {
            let cat = state.catalog
            state.settings.manualFocus = true
            state.debugNoteAnchor = "unavolta"
            state.debugNoteOpen = "Fuoco a mano"
            await bag(.settings, "90-fuoco-note")
            state.debugNoteOpen = nil
            state.debugNoteAnchor = "latitudine"
            await bag(.settings, "90-latitudine-note")
            state.debugNoteAnchor = nil
            pick("nikon-fm2")
            // nel giro completo si arriva qui a rullino finito: se ne carica uno nuovo, per vedere il mirino
            if let trix = Films.get("trix400") { state.load(film: trix) }
            if let normal = cat.defaultLens(for: state.camera) { state.select(lens: normal) }
            state.aperture = state.apertures.first ?? state.aperture
            state.debugSet(subjectMeters: 1.5)
            // la ghiera scorre senza scatti: a fuoco, appena fuori (fra due numeri), all'infinito
            for (name, distance) in [("91-fuoco-reflex-a-fuoco", 1.5), ("92-fuoco-reflex-una-tacca", 1.72), ("93-fuoco-reflex-infinito", Double.infinity)] {
                state.focusDistance = distance
                await pause(0.7)
                await shot(name)
            }
            // chiuso il diaframma, sul punto di fede si allarga la scala della profondità di campo
            if state.mode != .manual { state.select(mode: .manual) }
            state.aperture = state.apertures.last ?? state.aperture
            state.focusDistance = 3
            await pause(0.7)
            await shot("93-fuoco-reflex-profondita")
            state.aperture = state.apertures.first ?? state.aperture
            if let zoom = cat.lenses(for: state.camera).first(where: \.isZoom) {
                state.select(lens: zoom)
                state.focusDistance = 3
                await pause(0.7)
                await shot("94-fuoco-zoom-due-ghiere")
            }
            pick("leica-m6")
            for (name, distance) in [("95-fuoco-telemetro-a-fuoco", 1.5), ("96-fuoco-telemetro-fuori", 3.0)] {
                state.focusDistance = distance
                await pause(0.7)
                await shot(name)
            }
            if let waist = cat.cameras.first(where: { $0.viewfinder == "waist" && $0.focusing == .manual }) {
                state.select(camera: waist)
                state.focusDistance = .infinity
                await pause(0.7)
                await shot("97-fuoco-pozzetto-fuori")
            }
            if let scale = cat.cameras.first(where: { $0.focusing == .scale }) {
                state.select(camera: scale)
                state.focusDistance = 3
                await pause(0.7)
                await shot("98-fuoco-a-stima")
            }
            // una fotografia scattata fuori fuoco, da guardare nei provini
            pick("nikon-fm2")
            if let normal = cat.defaultLens(for: state.camera) { state.select(lens: normal) }
            state.aperture = state.apertures.first ?? state.aperture
            state.focusDistance = 0.6
            await pause(0.5)
            await expose(1)
            state.focusDistance = 1.5
            await pause(0.3)
            state.settings.manualFocus = false
            await pause(0.5)
        }

        // 7d · gli accessori sulla spalla: slitta e lampeggiatore, flash incorporato, autoscatto, doppia esposizione
        if wanted("accessori") {
            let cat = state.catalog
            func rest() { state.flashOn = false; state.selfTimer = false; state.doubleExposure = false; state.countdown = nil; state.notice = nil }
            pick("nikon-fm2")
            if let trix = Films.get("trix400") { state.load(film: trix) }
            rest()
            await pause(0.8)
            await shot("a0-accessori-a-riposo")
            state.flashOn = true
            state.selfTimer = true
            state.notice = nil
            await pause(0.8)
            await shot("a1-flash-in-carica-autoscatto-armato")
            await pause(2.6)
            state.doubleExposure = true
            state.notice = nil
            await pause(0.6)
            await shot("a2-flash-pronto-doppia")
            state.countdown = 6
            await pause(1.2)
            await shot("a3-autoscatto-che-conta")
            rest()
            // le altre minuterie: vernice nera, ottone, plastica col flash incorporato, istantanea
            let others: [(String, Camera?)] = [
                ("a4-nera", cat.cameras.first { Skin.of($0).hardware == .black && $0.takesFlash && $0.hasSelfTimer }),
                ("a5-ottone", cat.cameras.first { Skin.of($0).hardware == .brass }),
                ("a6-flash-incorporato", cat.cameras.first { $0.flash && $0.type == "compact" }),
                ("a7-istantanea", cat.cameras.first { $0.flash && $0.type == "instant" }),
                ("a8-usa-e-getta", cat.cameras.first { $0.type == "disposable" && $0.flash }),
            ]
            for (name, camera) in others {
                guard let camera else { continue }
                state.select(camera: camera)
                rest()
                await pause(0.8)
                await shot(name + "-riposo")
                if camera.canFlash { state.flashOn = true }
                if camera.hasSelfTimer { state.selfTimer = true }
                if camera.allowsDouble { state.doubleExposure = true }
                state.notice = nil
                await pause(3.2)
                state.notice = nil
                await pause(0.2)
                await shot(name + "-accesi")
                rest()
            }
            pick("nikon-fm2")
            await pause(0.4)
        }

        // 7e · la macchina coricata: il telefono girato di un quarto di giro (ORIENT=destra lo gira dall'altra parte)
        if wanted("orizzontale") {
            let cat = state.catalog
            let side = turned == 0 ? 1 : turned
            func rest() { state.flashOn = false; state.selfTimer = false; state.doubleExposure = false; state.countdown = nil; state.notice = nil }
            pick("nikon-fm2")
            if let trix = Films.get("trix400") { state.load(film: trix) }
            rest()
            state.debugTurn(side)
            await pause(1.0)
            await shot("o0-reflex-coricata")
            state.flashOn = true
            state.selfTimer = true
            state.doubleExposure = true
            state.notice = nil
            await pause(3.2)
            state.notice = nil
            state.countdown = 6
            await pause(1.0)
            await shot("o1-accessori-accesi")
            rest()
            state.notice = tr("Doppia esposizione: i prossimi due scatti finiscono sullo stesso fotogramma.\nChiudi di uno stop ciascuno, o verrà troppo chiara.")
            await pause(0.8)
            await shot("o2-avviso")
            state.notice = nil
            // il fuoco a mano aggiunge la ghiera delle distanze: il mirino si abbassa
            state.settings.manualFocus = true
            state.debugSet(subjectMeters: 3)
            state.focusDistance = 1.5
            await pause(0.8)
            await shot("o3-fuoco-a-mano")
            if let zoom = cat.lenses(for: state.camera).first(where: \.isZoom) {
                state.select(lens: zoom)
                await pause(0.8)
                await shot("o4-zoom-e-fuoco")
            }
            state.settings.manualFocus = false
            // lo scatto: la stampa esce per il lungo
            pick("nikon-fm2")
            if let gold = Films.get("gold200") ?? Films.get("portra400") { state.load(film: gold) }
            await expose(1)
            await pause(0.6)
            await shot("o5-dopo-lo-scatto")
            // le altre macchine: telemetro, pozzetto, panoramica, mezzo formato, compatta, istantanea, grande formato…
            state.settings.mirrorFinder = true
            let others = ["leica-m3", "rolleiflex-2.8f", "hasselblad-xpan-ii", "olympus-pen-f", "contax-t2", "polaroid-sx-70",
                          "linhof-master-technika", "kodak-funsaver", "voigtlander-bessa-ii", "holga-120n", "pentax-67", "hasselblad-500cm"]
            for id in others {
                guard cat.camera(id) != nil else { print("manca la fotocamera", id); continue }
                pick(id)
                rest()
                await pause(0.9)
                await shot("o6-\(id)")
            }
            state.settings.mirrorFinder = false
            pick("nikon-fm2")
            state.debugTurn(turned)
            await pause(0.6)
        }

        // 8 · provini e visore
        if wanted("provini") {
            // un foglio vissuto: pose segnate a matita rossa, un appunto, una stampa ritagliata
            let prints = state.visibleShots
            if prints.count >= 2, let last = prints.last {
                state.mark(last.id, true)
                state.mark(prints[0].id, true)
                state.mark(prints[1].id, true)
                state.note(last.id, tr("più chiara, taglia a destra"))
                let crop = PrintCrop.fitted(aspect: last.frameIsTall ? 0.8 : 1.25, frame: last.frameIsTall ? 2.0 / 3 : 1.5,
                                            enlargement: 1.5, centre: (0.45, 0.48))
                _ = await state.reprint(prints[1], grade: prints[1].development?.paperGrade ?? 2, toning: prints[1].development?.toning ?? .none,
                                        printStops: 0, border: .white, crop: crop, mask: nil)
            }
            let printShot = state.visibleShots.last?.id
            let croppedShot = state.visibleShots.first { $0.crop != nil }?.id
            // un rullino di diapositive e due pose di mezzo formato
            pick("nikon-fm2")
            if let slide = Films.get("provia100f") { state.load(film: slide) }
            await expose(2)
            let slideShot = state.visibleShots.last?.id
            pick("olympus-pen-f")
            if let gold = Films.get("gold200") ?? Films.get("portra400") { state.load(film: gold) }
            await expose(2)
            let halfShot = state.visibleShots.last
            pick("nikon-fm2")
            await pause(0.5)

            state.showProvini = true
            await pause(1.6)
            await shot("16-provini")
            state.debugProvini = "segnate"
            await pause(0.9)
            await shot("16b-provini-segnate")
            state.debugProvini = "matita"
            await pause(0.9)
            await shot("16c-provini-matita")
            state.debugProvini = nil
            await pause(0.5)
            state.debugViewerShot = croppedShot
            state.debugViewerRequest += 1
            await pause(1.6)
            await shot("17d-visore-ritagliata")
            state.debugViewerShot = slideShot
            state.debugViewerRequest += 1
            await pause(1.6)
            await shot("17c-visore-diapositiva")
            state.debugViewerShot = printShot
            state.debugViewerRequest += 1
            await pause(2.2)
            await shot("17-visore")
            state.notice = PhotoViewer.loupeHint
            await pause(0.6)
            await shot("17a-visore-suggerimento")
            state.notice = nil
            await pause(0.4)
            state.debugLoupe = true
            await pause(0.7)
            await shot("17b-lentino")
            state.debugLoupe = false
            state.debugReprintRequest += 1
            await pause(1.8)
            await shot("18-ristampa")
            state.debugBench = "ritaglio"
            await pause(1.2)
            await shot("18b-ristampa-ritaglio")
            state.debugBench = "maschere"
            await pause(1.4)
            await shot("18c-ristampa-maschere")
            state.debugBench = nil

            // quello che si manda in giro, disegnato fuori schermo come quando lo si manda
            func write<V: View>(_ view: V, _ name: String) {
                let renderer = ImageRenderer(content: view)
                renderer.scale = 2
                try? renderer.uiImage?.pngData()?.write(to: folder.appendingPathComponent(name + ".png"))
                print("scritta", name)
            }
            if let id = printShot, let s = state.visibleShots.first(where: { $0.id == id }), let photo = state.library.image(s) {
                let lines = PhotoViewer.lines(for: s, state: state)
                write(StoryCard(photo: photo, frame: s.frame, lines: lines), "19b-scheda-in-piedi")
                if let framed = PhotoViewer.filmFramed(s, state: state) {
                    write(ShotCard(photo: framed, frame: s.frame, lines: lines, bare: true), "19c-scheda-pellicola")
                } else {
                    print("niente bordo pellicola per la posa", s.frame)
                }
            }
            if let id = slideShot, let s = state.visibleShots.first(where: { $0.id == id }), let photo = state.library.image(s) {
                write(MountedSlideCard(photo: photo, frame: s.frame, date: s.date), "19d-diapositiva-nel-telaietto")
            }
            if let h = halfShot, let pair = PhotoViewer.pair(of: h, in: state.library.shots(in: h.rollID)),
               let a = state.library.image(pair.first)?.cgImage, let b = state.library.image(pair.second)?.cgImage,
               let both = FrameDecor.diptych(a, b) {
                try? UIImage(cgImage: both).jpegData(compressionQuality: 0.85)?.write(to: folder.appendingPathComponent("19e-dittico.jpg"))
                print("scritta 19e-dittico", both.width, "x", both.height)
            } else {
                print("niente dittico")
            }
        }
        // 9 · la scheda da condividere, disegnata fuori schermo come quando la si manda
        if wanted("provini") || wanted("nuovi"), let last = state.visibleShots.last, let photo = state.library.image(last) {
            let card = ShotCard(photo: photo, frame: last.frame, lines: PhotoViewer.lines(for: last, state: state))
            let renderer = ImageRenderer(content: card)
            renderer.scale = 2
            try? renderer.uiImage?.pngData()?.write(to: folder.appendingPathComponent("19-scheda-da-condividere.png"))
            print("scritta 19-scheda-da-condividere")
        }
        if Lingua.english {
            // quello che è passato dalla tavola ed è rimasto com'era: lì dentro si cercano le frasi ancora in italiano
            try? Lingua.missing.sorted().joined(separator: "\n").write(to: folder.appendingPathComponent("non-tradotti.txt"), atomically: true, encoding: .utf8)
        }
        exit(0)
    }

    private static func pause(_ seconds: Double) async {
        try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
    }
}
#endif
