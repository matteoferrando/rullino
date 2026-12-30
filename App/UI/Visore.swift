import SwiftUI

/// Una fotografia alla volta, appoggiata sul piano: la stampa con la sua ombra, la diapositiva nel telaietto
/// sul piano luminoso. Sotto, l'etichetta coi dati di scatto e l'appunto a matita.
struct PhotoViewer: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var current: UUID?
    @State private var confirmDelete = false
    @State private var saved = false
    @State private var reprinting: Shot?
    @State private var sharing: SharedFile?
    /// La fotografia è ingrandita, o ci si sta passando sopra il lentino: trascinando non si cambia pagina.
    @State private var zoomed = false
    @State private var writing = false
    @State private var draft = ""
    @FocusState private var noteFocus: Bool
    private let rollID: UUID

    init(start: Shot) {
        rollID = start.rollID
        _current = State(initialValue: start.id)
    }

    /// Il lentino non ha un tasto: lo si dice le prime volte che si apre il visore.
    static var loupeHint: String { tr("Tieni premuto sulla fotografia per il lentino; due tocchi la ingrandiscono.") }

    /// Una diapositiva si guarda nel telaietto, sul piano luminoso: purché sia rimasta com'è uscita dal suo bagno.
    /// Con un margine, ritagliata o sviluppata in un altro bagno è una stampa come le altre.
    static func onLightTable(_ shot: Shot, state: AppState) -> Bool {
        guard let film = Films.get(shot.filmID), film.category == .slide else { return false }
        guard (shot.border ?? BorderStyle.none) == .none, shot.crop == nil else { return false }
        let development = shot.development ?? state.library.roll(shot.rollID)?.development ?? Development()
        if let dev = Developers.resolve(development, film: film), dev.family != .e6 { return false }
        return true
    }

    /// Le due pose del mezzo formato che stanno sullo stesso pezzo di pellicola, in ordine.
    static func pair(of shot: Shot, in shots: [Shot]) -> (first: Shot, second: Shot)? {
        guard shot.formatID == "135-half" else { return nil }
        let byFrame = Dictionary(shots.map { ($0.frame, $0) }, uniquingKeysWith: { a, _ in a })
        // le pose vanno a coppie: 1 e 2, 3 e 4… Se la compagna non c'è, va bene la vicina dall'altra parte.
        let natural = shot.frame % 2 == 1 ? shot.frame + 1 : shot.frame - 1
        let other = byFrame[natural] ?? byFrame[shot.frame % 2 == 1 ? shot.frame - 1 : shot.frame + 1]
        guard let other else { return nil }
        return other.frame > shot.frame ? (shot, other) : (other, shot)
    }

    /// La scheda col bordo della pellicola ha senso solo per una stampa intera e senza margine bianco.
    static func canWearFilm(_ shot: Shot) -> Bool {
        guard let film = Films.get(shot.filmID), film.category != .instant else { return false }
        return shot.crop == nil && (shot.border ?? BorderStyle.none) != .white
    }

    var body: some View {
        let shots = state.library.shots(in: rollID)
        let shot = shots.first { $0.id == current } ?? shots.first
        let light = shot.map { Self.onLightTable($0, state: state) } ?? false
        let ink = light ? Ink.print : Ink.enamel
        VStack(spacing: 0) {
            HStack(spacing: 14) {
                Button { dismiss() } label: {
                    Text("‹ PROVINI").font(.futura(12, bold: true)).tracking(1.4).foregroundStyle(ink)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                Spacer()
                if let shot {
                    markButton(shot, light: light)
                    Din(tr("POSA %@", "\(shot.frame)"), size: 17, color: light ? Ink.spot : Ink.orange, tracking: 1.5)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            TabView(selection: $current) {
                ForEach(shots) { s in
                    ViewedPhoto(shot: s, url: state.library.url(s.file), slide: Self.onLightTable(s, state: state)) { zoomed = $0 }
                        .tag(Optional(s.id))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .scrollDisabled(zoomed)

            if let shot {
                label(shot)
                actions(shot, shots: shots, light: light)
            }
        }
        .background {
            ZStack {
                PrintTable()
                LightTable().opacity(light ? 1 : 0)
            }
            .ignoresSafeArea()
        }
        .animation(.easeInOut(duration: 0.25), value: light)
        .environment(\.colorScheme, light ? .light : .dark)
        // gli avvisi (per esempio il permesso di Foto negato) si vedono anche qui
        .overlay(alignment: .top) { NoticeStrip() }
        .onChange(of: current) { old, _ in
            zoomed = false
            // cambiando pagina, l'appunto che si stava scrivendo resta sulla sua posa
            if writing, let old { state.note(old, draft) }
            writing = false
        }
        .onChange(of: shots.count) { _, n in if n == 0 { dismiss() } }
        .onAppear {
            // i gesti che non si vedono si dicono, le prime volte
            if Hint.due("visore.lentino", times: 2) {
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    withAnimation { state.notice = Self.loupeHint }
                }
            }
        }
        .onDisappear {
            // chiuso il visore, il suggerimento non ha più niente da dire
            if state.notice == Self.loupeHint { state.notice = nil }
        }
        .fullScreenCover(item: $reprinting) { ReprintBench(shot: $0, state: state).environmentObject(state) }
        .sheet(item: $sharing) { ActivityView(url: $0.url) }
        #if DEBUG
        .onChange(of: state.debugReprintRequest) { _, _ in reprinting = shots.last { $0.negativeID != nil } }
        #endif
        .confirmationDialog("Buttare via questa fotografia?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Elimina", role: .destructive) {
                guard let shot else { return }
                let i = shots.firstIndex(of: shot) ?? 0
                let next = shots.count > 1 ? shots[i == shots.count - 1 ? i - 1 : i + 1].id : nil
                state.delete(shot)
                current = next
            }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text(shot?.negativeID != nil
                 ? "Se ne va anche il negativo: una volta eliminata non si può ristampare."
                 : "Il negativo non esiste: una volta eliminata non si può ristampare.")
        }
    }

    /// Le tre righe dei dati di scatto, uguali sotto la fotografia e sulla scheda da condividere.
    static func lines(for shot: Shot, state: AppState) -> [String] {
        let camera = state.catalog.camera(shot.cameraID)
        let lens = state.catalog.lens(shot.lensID)
        let film = Films.get(shot.filmID)
        let roll = state.library.roll(shot.rollID)
        let development = shot.development ?? roll?.development
        let filters = shot.filters.compactMap { Filters.get($0).map { Lingua.translate($0.name) } }
        var line2 = "\(Exposure.label(shutter: shot.shutter))  \(Exposure.label(aperture: shot.aperture))"
        // con uno zoom conta anche a che focale era
        if let focal = shot.focal { line2 = "\(Exposure.ring(aperture: focal))mm  " + line2 }
        if abs(shot.delta) >= 0.3 { line2 += "  (\(String(format: "%+.1f", shot.delta)) stop)" }
        if let ei = shot.ei ?? roll?.ei { line2 += "  EI \(ei)" }
        var line3: [String] = []
        if let development, let film, let dev = Developers.resolve(development, film: film) {
            line3.append("\(Names.developer(dev)) \(Lingua.translate(dev.dilution)) \(Developers.label(n: development.n))")
        }
        if shot.flash == true { line3.append(tr("flash")) }
        if shot.double == true { line3.append(tr("doppia esposizione")) }
        if !filters.isEmpty { line3.append(filters.joined(separator: " + ")) }
        line3.append(shot.date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().locale(Lingua.locale)))
        let gear = [camera.map { Names.camera($0) }, lens.map { Names.lens($0) }].compactMap { $0 }.joined(separator: " · ")
        return [gear, "\(film.map { Names.film($0) } ?? "")  —  \(line2)", line3.joined(separator: " · ")]
    }

    // MARK: Il segno a matita rossa

    private func markButton(_ shot: Shot, light: Bool) -> some View {
        let on = shot.marked == true
        let red = light ? Ink.spot : Ink.pencil
        return Button { state.mark(shot.id, !on) } label: {
            Text(on ? "SEGNATA" : "SEGNA")
                .font(.futura(11, bold: true)).tracking(1.3)
                .foregroundStyle(red)
                .padding(.horizontal, 13).padding(.vertical, 8)
                .overlay {
                    if on {
                        PencilRing(seed: shot.id.seed).pencilStroke(2)
                    } else {
                        Capsule().strokeBorder(red.opacity(0.6), style: StrokeStyle(lineWidth: 1, dash: [3, 3]))
                    }
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(on ? "Togli il segno a matita rossa" : "Segna a matita rossa")
    }

    // MARK: L'etichetta

    /// Un'etichetta di carta appoggiata sotto la fotografia: i dati di scatto a macchina, l'appunto a matita.
    private func label(_ shot: Shot) -> some View {
        let lines = Self.lines(for: shot, state: state)
        return VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: lines[0])
                .font(.typed(13, bold: true))
            Text(verbatim: Lingua.translate(lines[1]))
                .font(.typed(12))
            Text(verbatim: lines[2])
                .font(.typed(11))
                .opacity(0.7)
            note(shot)
                .padding(.top, 2)
        }
        .foregroundStyle(Ink.print)
        .lineLimit(2)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12).padding(.top, 9).padding(.bottom, 7)
        .background(Paper())
        .shadow(color: .black.opacity(0.38), radius: 4, y: 3)
        .rotationEffect(.degrees(-0.4))
        .padding(.horizontal, 14)
        .padding(.top, 4)
    }

    @ViewBuilder private func note(_ shot: Shot) -> some View {
        if writing {
            HStack(spacing: 8) {
                TextField("", text: $draft)
                    .font(.pencil(17))
                    .foregroundStyle(Ink.spot)
                    .tint(Ink.spot)
                    .focused($noteFocus)
                    .submitLabel(.done)
                    .onSubmit { commit(shot) }
                    .onChange(of: draft) { _, new in
                        if new.count > Library.noteLimit { draft = String(new.prefix(Library.noteLimit)) }
                    }
                    .onAppear { noteFocus = true }
                    .accessibilityLabel("Appunto a matita")
                Button { commit(shot) } label: {
                    Text("FATTO").font(.futura(10, bold: true)).tracking(1.2).foregroundStyle(Ink.paper)
                        .padding(.horizontal, 8).padding(.vertical, 6).background(Ink.print)
                }
                .buttonStyle(.plain)
            }
        } else {
            Button {
                draft = shot.note ?? ""
                writing = true
            } label: {
                HStack(spacing: 0) {
                    if let note = shot.note, !note.isEmpty {
                        Text(verbatim: note).font(.pencil(17)).foregroundStyle(Ink.spot)
                    } else {
                        Text("Scrivi un appunto a matita").font(.pencil(15)).foregroundStyle(Ink.spot.opacity(0.6))
                    }
                    Spacer(minLength: 0)
                }
                .frame(minHeight: 24)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Appunto a matita")
            .accessibilityValue(shot.note ?? "")
        }
    }

    private func commit(_ shot: Shot) {
        state.note(shot.id, draft)
        writing = false
        noteFocus = false
    }

    // MARK: I tasti

    private func actions(_ shot: Shot, shots: [Shot], light: Bool) -> some View {
        // su un telefono stretto le scritte si accorciano invece di tagliarsi
        ViewThatFits(in: .horizontal) {
            row(shot, shots: shots, short: false, light: light)
            row(shot, shots: shots, short: true, light: light)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private func row(_ shot: Shot, shots: [Shot], short: Bool, light: Bool) -> some View {
        let ink = light ? Ink.print : Ink.enamel
        return HStack(spacing: short ? 7 : 10) {
            Menu {
                Button("La fotografia") { sharing = SharedFile(url: state.library.url(shot.file)) }
                Button("La scheda con i dati di scatto") { shareCard(shot, story: false) }
                Button("La scheda in piedi, per le storie") { shareCard(shot, story: true) }
                if Self.canWearFilm(shot) {
                    Button("La scheda col bordo della pellicola") { shareFilmCard(shot) }
                }
                if let pair = Self.pair(of: shot, in: shots) {
                    Button(tr("Il dittico con la posa %@", "\(pair.first.id == shot.id ? pair.second.frame : pair.first.frame)")) { shareDiptych(pair.first, pair.second) }
                }
                if light {
                    Button("La diapositiva nel telaietto") { shareMount(shot) }
                }
            } label: {
                action(short ? "INVIA" : "CONDIVIDI", ink: ink)
            }
            .buttonStyle(.plain)
            Button {
                let url = state.library.url(shot.file)
                Task {
                    guard let data = try? Data(contentsOf: url) else { return }
                    if let problem = await PhotoSaver.save(data) {
                        withAnimation { state.notice = problem }
                    } else {
                        state.library.markInPhotos(shot.id)
                        saved = true
                        try? await Task.sleep(nanoseconds: 1_600_000_000)
                        saved = false
                    }
                }
            } label: {
                action(saved ? "SALVATA" : short ? "IN FOTO" : "SALVA IN FOTO", ink: ink)
            }
            .buttonStyle(.plain)
            if shot.negativeID != nil {
                Button { reprinting = shot } label: { action("RISTAMPA", ink: ink) }
                    .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            Button { confirmDelete = true } label: {
                Text("ELIMINA").font(.futura(11, bold: true)).tracking(1.3).foregroundStyle(light ? Ink.spot : Ink.red)
                    .padding(.horizontal, short ? 4 : 10).padding(.vertical, 8)
                    .fixedSize()
            }
            .buttonStyle(.plain)
        }
    }

    private func action(_ text: String, ink: Color) -> some View {
        Text(text)
            .font(.futura(11, bold: true)).tracking(1.3)
            .foregroundStyle(ink)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .overlay(Rectangle().strokeBorder(ink.opacity(0.8), lineWidth: 1.2))
            .fixedSize()
            .reach(7)
    }

    // MARK: Da mandare in giro

    private func send<V: View>(_ view: V, name: String) {
        let renderer = ImageRenderer(content: view)
        renderer.scale = 3
        guard let image = renderer.uiImage, let data = image.jpegData(compressionQuality: 0.93) else { return }
        send(data, name: name)
    }

    private func send(_ data: Data, name: String) {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        guard (try? data.write(to: url, options: .atomic)) != nil else { return }
        sharing = SharedFile(url: url)
    }

    /// La fotografia su un cartoncino, con i dati di scatto battuti a macchina sotto.
    private func shareCard(_ shot: Shot, story: Bool) {
        guard let photo = state.library.image(shot) else { return }
        let lines = Self.lines(for: shot, state: state)
        let stem = String(shot.id.uuidString.prefix(8))
        if story {
            send(StoryCard(photo: photo, frame: shot.frame, lines: lines), name: "scheda-in-piedi-\(stem).jpg")
        } else {
            send(ShotCard(photo: photo, frame: shot.frame, lines: lines), name: "scheda-\(stem).jpg")
        }
    }

    /// Come sopra, ma la fotografia ha attorno il suo pezzo di pellicola.
    private func shareFilmCard(_ shot: Shot) {
        guard let photo = Self.filmFramed(shot, state: state) else { return }
        send(ShotCard(photo: photo, frame: shot.frame, lines: Self.lines(for: shot, state: state), bare: true),
             name: "scheda-pellicola-\(shot.id.uuidString.prefix(8)).jpg")
    }

    /// La stampa col bordo della pellicola attorno: se ce l'ha già resta com'è, altrimenti glielo si mette.
    static func filmFramed(_ shot: Shot, state: AppState) -> UIImage? {
        guard canWearFilm(shot), let photo = state.library.image(shot), let film = Films.get(shot.filmID) else { return nil }
        if shot.border == .film { return photo }
        guard let cg = photo.cgImage else { return nil }
        return UIImage(cgImage: FrameDecor.filmBorder(cg, film: film, format: Formats.get(shot.formatID), frame: shot.frame))
    }

    private func shareDiptych(_ first: Shot, _ second: Shot) {
        guard let a = state.library.image(first)?.cgImage, let b = state.library.image(second)?.cgImage,
              let both = FrameDecor.diptych(a, b), let data = UIImage(cgImage: both).jpegData(compressionQuality: 0.93) else { return }
        send(data, name: "dittico-\(first.frame)-\(second.frame)-\(first.rollID.uuidString.prefix(8)).jpg")
    }

    private func shareMount(_ shot: Shot) {
        guard let photo = state.library.image(shot) else { return }
        send(MountedSlideCard(photo: photo, frame: shot.frame, date: shot.date), name: "diapositiva-\(shot.id.uuidString.prefix(8)).jpg")
    }
}

// MARK: - La fotografia sul piano

/// La fotografia appoggiata sul piano. Si ingrandisce con due dita o con un doppio tocco;
/// tenendoci il dito sopra compare il lentino.
private struct ViewedPhoto: View {
    @EnvironmentObject private var state: AppState
    let shot: Shot
    let url: URL
    /// È una diapositiva: sta nel suo telaietto.
    let slide: Bool
    /// Avvisa quando la fotografia entra o esce dall'ingrandimento (o dal lentino).
    var onZoom: (Bool) -> Void = { _ in }
    @State private var image: UIImage?
    @State private var scale: CGFloat = 1
    @State private var base: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero
    /// Dove sta il lentino, quando c'è.
    @State private var loupe: CGPoint?
    @State private var touch: CGPoint = .zero
    @State private var pressStart: CGPoint?
    @State private var pressTask: Task<Void, Never>?
    @State private var gaveUp = false

    private struct Layout {
        var photo: CGRect
        var mount: CGRect?
    }

    private func layout(_ size: CGSize, image: UIImage) -> Layout {
        let aspect = image.size.width / max(image.size.height, 1)
        if slide {
            let side = max(40, min(size.width - 24, size.height - 24))
            let mount = CGRect(x: (size.width - side) / 2, y: (size.height - side) / 2, width: side, height: side)
            let window = SlideMount.window(aspect: aspect, side: side)
            return Layout(photo: window.offsetBy(dx: mount.minX, dy: mount.minY), mount: mount)
        }
        let room = CGRect(x: 14, y: 14, width: max(40, size.width - 28), height: max(40, size.height - 36))
        var w = room.width, h = w / max(aspect, 0.01)
        if h > room.height { h = room.height; w = h * aspect }
        return Layout(photo: CGRect(x: room.midX - w / 2, y: room.midY - h / 2, width: w, height: h), mount: nil)
    }

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .topLeading) {
                Color.clear
                if let image {
                    let lay = layout(geo.size, image: image)
                    ZStack(alignment: .topLeading) {
                        Color.clear
                        if let mount = lay.mount {
                            SlideMount(photo: image, frame: shot.frame, date: shot.date)
                                .frame(width: mount.width, height: mount.height)
                                .shadow(color: .black.opacity(0.30), radius: 8, y: 6)
                                .offset(x: mount.minX, y: mount.minY)
                        } else {
                            Image(uiImage: image)
                                .resizable()
                                .frame(width: lay.photo.width, height: lay.photo.height)
                                // il filo di luce sul taglio della carta
                                .overlay(Rectangle().strokeBorder(.white.opacity(0.10), lineWidth: 0.5))
                                .shadow(color: .black.opacity(0.65), radius: 9, x: 0, y: 7)
                                .offset(x: lay.photo.minX, y: lay.photo.minY)
                        }
                    }
                    .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                    .scaleEffect(scale)
                    .offset(offset)
                    if let loupe {
                        // la fotografia dov'è adesso sullo schermo, ingrandita e spostata
                        let cx = geo.size.width / 2, cy = geo.size.height / 2
                        let seen = CGRect(x: cx + (lay.photo.minX - cx) * scale + offset.width,
                                          y: cy + (lay.photo.minY - cy) * scale + offset.height,
                                          width: lay.photo.width * scale, height: lay.photo.height * scale)
                        Loupe(image: image, photo: seen, at: loupe, size: geo.size, light: slide)
                    }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .contentShape(Rectangle())
            .gesture(
                MagnificationGesture()
                    .onChanged { v in
                        dropLoupe()
                        gaveUp = true
                        scale = min(6, max(1, base * v))
                    }
                    .onEnded { _ in
                        base = scale
                        if scale <= 1.01 { reset() }
                    }
            )
            .simultaneousGesture(
                scale > 1.01
                    ? DragGesture()
                        .onChanged { g in
                            guard loupe == nil else { return }
                            offset = CGSize(width: baseOffset.width + g.translation.width, height: baseOffset.height + g.translation.height)
                        }
                        .onEnded { _ in
                            let mx = geo.size.width * (scale - 1) / 2, my = geo.size.height * (scale - 1) / 2
                            withAnimation(.easeOut(duration: 0.2)) {
                                offset = CGSize(width: min(mx, max(-mx, offset.width)), height: min(my, max(-my, offset.height)))
                            }
                            baseOffset = offset
                        }
                    : nil
            )
            .simultaneousGesture(press)
            .onTapGesture(count: 2) {
                withAnimation(.easeInOut(duration: 0.22)) {
                    if scale > 1.01 { reset() } else { scale = 2.5; base = 2.5 }
                }
            }
            #if DEBUG
            .onChange(of: state.debugLoupe) { _, on in
                loupe = on ? CGPoint(x: geo.size.width * 0.56, y: geo.size.height * 0.60) : nil
            }
            #endif
        }
        // dopo una ristampa il file è un altro: la fotografia va riletta
        .task(id: url) {
            let u = url
            image = await Task.detached(priority: .userInitiated) { UIImage(contentsOfFile: u.path) }.value
        }
        .onChange(of: scale > 1.01) { _, big in onZoom(big) }
        .onDisappear {
            // cambiata pagina, la fotografia torna intera
            dropLoupe()
            if scale > 1.01 {
                reset()
                onZoom(false)
            }
        }
        .accessibilityLabel(tr("Posa %@", "\(shot.frame)"))
    }

    /// Il dito fermo sulla fotografia per un momento: compare il lentino, e finché non lo si alza lo si porta in giro.
    private var press: some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                touch = g.location
                if pressStart != g.startLocation {
                    // un tocco nuovo: quello di prima può essere finito senza avvisare
                    pressStart = g.startLocation
                    dropLoupe()
                    gaveUp = false
                }
                if loupe != nil {
                    loupe = g.location
                    return
                }
                guard !gaveUp else { return }
                if hypot(g.translation.width, g.translation.height) > 9 {
                    // il dito si è mosso: sta sfogliando, o spostando la fotografia ingrandita
                    cancelPress()
                    gaveUp = true
                    return
                }
                if pressTask == nil {
                    pressTask = Task { @MainActor in
                        try? await Task.sleep(nanoseconds: 360_000_000)
                        guard !Task.isCancelled else { return }
                        loupe = touch
                        onZoom(true)
                        UISelectionFeedbackGenerator().selectionChanged()
                    }
                }
            }
            .onEnded { _ in
                pressStart = nil
                gaveUp = false
                dropLoupe()
            }
    }

    private func cancelPress() {
        pressTask?.cancel()
        pressTask = nil
    }

    private func dropLoupe() {
        cancelPress()
        if loupe != nil {
            loupe = nil
            onZoom(scale > 1.01)
        }
    }

    private func reset() {
        scale = 1; base = 1; offset = .zero; baseOffset = .zero
    }
}

/// Il lentino: una lente tonda cerchiata di metallo, sopra il dito.
private struct Loupe: View {
    let image: UIImage
    /// Dove sta la fotografia sullo schermo in questo momento.
    let photo: CGRect
    let at: CGPoint
    let size: CGSize
    let light: Bool

    var body: some View {
        let d: CGFloat = 150, power: CGFloat = 2.6, lift: CGFloat = 104
        // sopra il dito; se in alto non c'è posto, sotto. E mai fuori dallo schermo.
        let cx = min(max(at.x, d / 2 + 4), size.width - d / 2 - 4)
        let cy = at.y - lift < d / 2 + 4 ? min(at.y + lift, size.height - d / 2 - 4) : at.y - lift
        ZStack(alignment: .topLeading) {
            light ? Color(red: 0.90, green: 0.92, blue: 0.93) : Color(red: 0.05, green: 0.048, blue: 0.045)
            Image(uiImage: image)
                .resizable()
                .interpolation(.high)
                .frame(width: photo.width * power, height: photo.height * power)
                .offset(x: d / 2 - (at.x - photo.minX) * power, y: d / 2 - (at.y - photo.minY) * power)
        }
        .frame(width: d, height: d, alignment: .topLeading)
        .clipShape(Circle())
        // un velo di riflesso sul vetro
        .overlay(Circle().fill(LinearGradient(colors: [.white.opacity(0.14), .clear], startPoint: .topLeading, endPoint: .center)).padding(7))
        .overlay(Circle().strokeBorder(LinearGradient(colors: [Color(white: 0.94), Color(white: 0.42), Color(white: 0.80)],
                                                      startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 7))
        .overlay(Circle().strokeBorder(.black.opacity(0.75), lineWidth: 1).padding(7))
        .overlay(Circle().strokeBorder(.black.opacity(0.55), lineWidth: 0.8))
        .shadow(color: .black.opacity(0.55), radius: 10, y: 6)
        .position(x: cx, y: cy)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
