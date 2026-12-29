import SwiftUI

/// I provini a contatto: ogni rullino stampato a strisce su un foglio nero.
struct ProviniView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var open: Shot?
    @State private var sharing: SharedFile?

    var body: some View {
        let library = state.library
        let waiting = library.rollsWithLatent
        let rolls = library.rollsNewestFirst.filter { !library.shots(in: $0.id).isEmpty || waiting.contains($0.id) }
        GeometryReader { geo in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    header
                    if rolls.isEmpty {
                        VStack(alignment: .leading, spacing: 8) {
                            Text("Il foglio è ancora vuoto." + "\u{00A0}")
                                .font(.poster(24)).foregroundStyle(Ink.enamel)
                            Text("Scatta la prima posa: le fotografie sviluppate finiscono qui, rullino per rullino, come sui provini che tornavano dal laboratorio.")
                                .font(.typed(14)).foregroundStyle(Ink.enamel.opacity(0.7)).lineSpacing(3)
                        }
                        .padding(.horizontal, 16)
                        .padding(.top, 30)
                    }
                    ForEach(rolls) { roll in
                        RollSheet(roll: roll, shots: library.shots(in: roll.id), latent: library.latent(in: roll.id),
                                  width: geo.size.width - 20, atLab: state.isAtLab(roll), progress: state.rollProgress[roll.id],
                                  active: roll.id == state.roll.id, open: { open = $0 }, share: { share(roll, width: geo.size.width - 20) })
                            .padding(.horizontal, 10)
                    }
                }
                .padding(.bottom, 40)
            }
        }
        .background(Ink.sheet.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        .fullScreenCover(item: $open) { shot in
            PhotoViewer(start: shot).environmentObject(state)
        }
        .sheet(item: $sharing) { ActivityView(url: $0.url) }
        .overlay(alignment: .top) { NoticeStrip() }
        #if DEBUG
        .onChange(of: state.debugViewerRequest) { _, _ in open = state.visibleShots.last }
        #endif
    }

    /// Il foglio di un rullino diventa un'immagine da mandare in giro.
    private func share(_ roll: Roll, width: CGFloat) {
        let shots = state.library.shots(in: roll.id)
        var cache: [UUID: UIImage] = [:]
        for s in shots { cache[s.id] = state.library.thumbnail(s) }
        let sheet = RollSheet(roll: roll, shots: shots, latent: [], width: width, atLab: false, progress: nil, active: false,
                              open: { _ in }, share: nil)
            .environment(\.thumbCache, cache)
            .environmentObject(state)
            .padding(14)
            .background(Ink.sheet)
            .environment(\.colorScheme, .dark)
        let renderer = ImageRenderer(content: sheet)
        renderer.scale = 3
        guard let image = renderer.uiImage, let data = image.jpegData(compressionQuality: 0.92) else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("provini-\(roll.id.uuidString.prefix(8)).jpg")
        guard (try? data.write(to: url, options: .atomic)) != nil else { return }
        sharing = SharedFile(url: url)
    }

    private var header: some View {
        let n = state.visibleShots.count
        return HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("PROVINI A CONTATTO" + "\u{00A0}")
                    .font(.poster(28)).foregroundStyle(Ink.enamel)
                Text(n == 1 ? "1 fotografia" : "\(n) fotografie")
                    .font(.typed(12)).foregroundStyle(Ink.enamel.opacity(0.55))
            }
            Spacer()
            Button { dismiss() } label: {
                Text("CHIUDI")
                    .font(.futura(11, bold: true)).tracking(1.5)
                    .foregroundStyle(Ink.sheet)
                    .padding(.horizontal, 10).padding(.vertical, 6)
                    .background(Ink.enamel)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 16)
    }
}

/// Un file pronto da passare al foglio di condivisione.
struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL
}

/// Il foglio di condivisione del telefono.
struct ActivityView: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }
    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}

private struct ThumbCacheKey: EnvironmentKey {
    static let defaultValue: [UUID: UIImage] = [:]
}

extension EnvironmentValues {
    /// Miniature già in memoria: servono quando il foglio va disegnato in un colpo solo, per farne un'immagine.
    var thumbCache: [UUID: UIImage] {
        get { self[ThumbCacheKey.self] }
        set { self[ThumbCacheKey.self] = newValue }
    }
}

/// Un rullino: l'etichetta scritta a macchina e le sue strisce.
private struct RollSheet: View {
    @EnvironmentObject private var state: AppState
    let roll: Roll
    let shots: [Shot]
    /// Pose ancora da sviluppare.
    let latent: [Negative]
    let width: CGFloat
    /// Il rullino è dal laboratorio: le fotografie non si possono ancora guardare.
    let atLab: Bool
    /// La camera oscura lo sta sviluppando: quanta parte è fatta.
    let progress: Double?
    let active: Bool
    let open: (Shot) -> Void
    /// nil = il foglio è già un'immagine da condividere.
    let share: (() -> Void)?

    private let frameHeight: CGFloat = 104
    private let gap: CGFloat = 5

    /// Una posa sul foglio: stampata, oppure ancora latente.
    private struct Frame: Identifiable {
        let number: Int
        let shot: Shot?
        /// Larghezza / altezza della posa così come la si guarda.
        let aspect: CGFloat
        var id: Int { number * 2 + (shot == nil ? 1 : 0) }
    }

    private func frames(format: FilmFormat, instant: Bool) -> [Frame] {
        var out = shots.map { s -> Frame in
            let tall = s.height >= s.width
            let a = instant ? CGFloat(s.width) / CGFloat(max(s.height, 1)) : CGFloat(tall ? format.h / format.w : format.w / format.h)
            return Frame(number: s.frame, shot: atLab ? nil : s, aspect: a)
        }
        out += latent.map { n in
            let turned = n.geometry.rotation == 90 || n.geometry.rotation == 270
            return Frame(number: n.frame, shot: nil, aspect: CGFloat(turned ? format.w / format.h : format.h / format.w))
        }
        return out.sorted { $0.number < $1.number }
    }

    var body: some View {
        let film = Films.get(roll.filmID)
        let format = Formats.get(roll.formatID)
        let instant = film?.category == .instant
        let all = frames(format: format, instant: instant)
        VStack(alignment: .leading, spacing: 9) {
            label(film: film)
            status
            if instant {
                ForEach(Array(rows(all, instant: true).enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(row) { f in
                            frame(f, width: (frameHeight + 30) * f.aspect, height: frameHeight + 30)
                                .shadow(color: .black, radius: 3, y: 2)
                        }
                    }
                }
            } else {
                ForEach(Array(rows(all, instant: false).enumerated()), id: \.offset) { _, row in
                    strip(row, film: film, format: format)
                }
            }
        }
    }

    private func label(film: FilmStock?) -> some View {
        let camera = state.catalog.camera(roll.cameraID)
        let day = roll.loadedAt.formatted(.dateTime.day().month(.abbreviated).year().locale(Lingua.locale))
        let count = shots.count + latent.count
        var notes = [count == 1 ? tr("1 posa") : tr("%@ pose", "\(count)"), "EI \(roll.ei)"]
        if let film, let dev = Developers.resolve(roll.development, film: film) {
            notes.append("\(Names.developer(dev)) \(dev.dilution) \(Developers.label(n: roll.development.n))")
        }
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text(verbatim: "\(film.map { Names.film($0) } ?? tr("Pellicola")) — \(camera.map { Names.camera($0) } ?? "")")
                    .font(.typed(13, bold: true))
                Text(verbatim: "\(day) · \(notes.joined(separator: " · "))")
                    .font(.typed(11))
            }
            .foregroundStyle(Ink.print)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(Ink.paper)
            .rotationEffect(.degrees(-0.5))
            Spacer(minLength: 0)
            if atLab {
                Stamp(text: "AL LABORATORIO", color: Ink.orange)
            } else if progress != nil {
                Stamp(text: "IN SVILUPPO", color: Ink.orange)
            } else if !latent.isEmpty {
                Stamp(text: "DA SVILUPPARE", color: Ink.orange)
            } else if active {
                Stamp(text: "IN MACCHINA", color: Ink.orange)
            }
        }
    }

    /// Che cosa sta succedendo al rullino, e che cosa ci si può fare.
    @ViewBuilder private var status: some View {
        if atLab, let ready = roll.labReadyAt {
            note(tr("Le fotografie sono dal laboratorio. Pronte %@.", Self.when(ready)))
        } else if let progress {
            note(tr("La camera oscura sta sviluppando: %@%%.", "\(Int((progress * 100).rounded()))"))
        } else if !latent.isEmpty {
            HStack(alignment: .center, spacing: 10) {
                note(active && !roll.isFinished
                     ? tr("%@ pose ancora latenti. Si sviluppano quando finisci o riavvolgi il rullino.", "\(latent.count)")
                     : tr("%@ pose ancora da sviluppare.", "\(latent.count)"))
                if !(active && !roll.isFinished), share != nil {
                    Button { state.developRoll(roll.id) } label: { chip("SVILUPPA", filled: true) }
                        .buttonStyle(.plain)
                }
            }
        } else if let share, !shots.isEmpty {
            Button(action: share) { chip("CONDIVIDI IL FOGLIO", filled: false) }
                .buttonStyle(.plain)
        }
    }

    private func note(_ text: String) -> some View {
        Text(verbatim: text)
            .font(.typed(12)).foregroundStyle(Ink.enamel.opacity(0.72)).lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func chip(_ text: String, filled: Bool) -> some View {
        Text(text)
            .font(.futura(10, bold: true)).tracking(1.3)
            .foregroundStyle(filled ? Ink.sheet : Ink.enamel.opacity(0.85))
            .padding(.horizontal, 9).padding(.vertical, 6)
            .background(filled ? Ink.orange : .clear)
            .overlay(Rectangle().strokeBorder(filled ? .clear : Ink.enamel.opacity(0.6), lineWidth: 1))
            .fixedSize()
    }

    /// «oggi alle 18:30», «domani alle 9:00».
    static func when(_ date: Date) -> String {
        let time = date.formatted(Date.FormatStyle(date: .omitted, time: .shortened, locale: Lingua.locale))
        let cal = Calendar.current
        if cal.isDateInToday(date) { return tr("oggi alle %@", time) }
        if cal.isDateInTomorrow(date) { return tr("domani alle %@", time) }
        return date.formatted(.dateTime.day().month(.abbreviated).hour().minute().locale(Lingua.locale))
    }

    private func rows(_ all: [Frame], instant: Bool) -> [[Frame]] {
        var out: [[Frame]] = []
        var row: [Frame] = []
        var used: CGFloat = 0
        let room = width - (instant ? 0 : 12)
        let space = instant ? 8 : gap
        let h = instant ? frameHeight + 30 : frameHeight
        for f in all {
            let w = h * f.aspect
            if !row.isEmpty, used + space + w > room {
                out.append(row); row = []; used = 0
            }
            used += (row.isEmpty ? 0 : space) + w
            row.append(f)
        }
        if !row.isEmpty { out.append(row) }
        return out
    }

    /// Una striscia di pellicola stampata a contatto: base quasi nera, scritte di bordo chiare.
    private func strip(_ row: [Frame], film: FilmStock?, format: FilmFormat) -> some View {
        let perforated = format.id.hasPrefix("135") || format.id == "half" || format.id == "xpan"
        let ink = film?.category == .blackWhite ? Ink.enamel.opacity(0.78) : Ink.edgeOrange.opacity(0.9)
        let edge = film.map { Names.film($0).uppercased() } ?? ""
        return VStack(alignment: .leading, spacing: 0) {
            if perforated { Perforations().frame(height: 9).padding(.top, 3) }
            HStack(spacing: gap) {
                ForEach(row) { f in
                    Text(verbatim: "\(f.number)")
                        .font(.din(10)).foregroundStyle(ink)
                        .frame(width: frameHeight * f.aspect, height: 12, alignment: .leading)
                }
            }
            HStack(spacing: gap) {
                ForEach(row) { f in
                    frame(f, width: frameHeight * f.aspect, height: frameHeight)
                }
            }
            HStack(spacing: 0) {
                Text(verbatim: "▸ \(edge)")
                    .font(.din(10)).tracking(1).foregroundStyle(ink)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(verbatim: "\(row.first?.number ?? 0)A")
                    .font(.din(10)).foregroundStyle(ink)
            }
            .frame(height: 12)
            if perforated { Perforations().frame(height: 9).padding(.bottom, 3) }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, perforated ? 0 : 3)
        .background(Color(white: 0.085))
        .fixedSize(horizontal: true, vertical: false)
    }

    @ViewBuilder private func frame(_ f: Frame, width: CGFloat, height: CGFloat) -> some View {
        if let shot = f.shot {
            Button { open(shot) } label: {
                Thumb(shot: shot)
                    .frame(width: width, height: height)
                    .clipped()
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Posa %@", "\(f.number)"))
        } else {
            ZStack {
                Color(white: 0.13)
                Din(atLab ? "LAB" : "LATENTE", size: 10, color: Ink.enamel.opacity(0.3), tracking: 1.5)
            }
            .frame(width: width, height: height)
            .accessibilityLabel(tr("Posa %@, non ancora sviluppata", "\(f.number)"))
        }
    }
}

/// Fori di trascinamento: sul provino sono rettangolini neri pieni.
private struct Perforations: View {
    var body: some View {
        Canvas { ctx, size in
            let pitch: CGFloat = 11.6, w: CGFloat = 6.6
            var x: CGFloat = 2
            while x + w < size.width {
                ctx.fill(Path(roundedRect: CGRect(x: x, y: 0, width: w, height: size.height), cornerRadius: 1.6), with: .color(.black))
                x += pitch
            }
        }
    }
}

/// Miniatura caricata dal disco fuori dal filo principale.
private struct Thumb: View {
    @EnvironmentObject private var state: AppState
    let shot: Shot
    @Environment(\.thumbCache) private var cache
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(white: 0.12)
            if let image = cache[shot.id] ?? image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        // la ristampa cambia il file: la miniatura va riletta
        .task(id: shot.thumb) {
            let url = state.library.url(shot.thumb)
            image = await Task.detached(priority: .userInitiated) { UIImage(contentsOfFile: url.path) }.value
        }
    }
}

// MARK: - Visore

/// Una fotografia alla volta, con i dati di scatto battuti a macchina sotto.
struct PhotoViewer: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var current: UUID?
    @State private var confirmDelete = false
    @State private var saved = false
    @State private var reprinting: Shot?
    @State private var sharing: SharedFile?
    /// La fotografia è ingrandita: trascinandola la si esplora, non si cambia pagina.
    @State private var zoomed = false
    private let rollID: UUID

    init(start: Shot) {
        rollID = start.rollID
        _current = State(initialValue: start.id)
    }

    var body: some View {
        let shots = state.library.shots(in: rollID)
        let shot = shots.first { $0.id == current } ?? shots.first
        VStack(spacing: 0) {
            HStack {
                Button { dismiss() } label: {
                    Text("‹ PROVINI").font(.futura(12, bold: true)).tracking(1.4).foregroundStyle(Ink.enamel)
                        .padding(.vertical, 8)
                }
                .buttonStyle(.plain)
                Spacer()
                if let shot {
                    Din(tr("POSA %@", "\(shot.frame)"), size: 17, color: Ink.orange, tracking: 1.5)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)

            TabView(selection: $current) {
                ForEach(shots) { s in
                    ZoomablePhoto(url: state.library.url(s.file)) { zoomed = $0 }
                        .tag(Optional(s.id))
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            .scrollDisabled(zoomed)

            if let shot {
                caption(shot)
                actions(shot)
            }
        }
        .background(Ink.sheet.ignoresSafeArea())
        .environment(\.colorScheme, .dark)
        // gli avvisi (per esempio il permesso di Foto negato) si vedono anche qui
        .overlay(alignment: .top) { NoticeStrip() }
        .onChange(of: current) { _, _ in zoomed = false }
        .onChange(of: shots.count) { _, n in if n == 0 { dismiss() } }
        .paperSheet(item: $reprinting) { ReprintSheet(shot: $0).environmentObject(state) }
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
            line3.append("\(Names.developer(dev)) \(dev.dilution) \(Developers.label(n: development.n))")
        }
        if shot.flash == true { line3.append(tr("flash")) }
        if shot.double == true { line3.append(tr("doppia esposizione")) }
        if !filters.isEmpty { line3.append(filters.joined(separator: " + ")) }
        line3.append(shot.date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute().locale(Lingua.locale)))
        let gear = [camera.map { Names.camera($0) }, lens.map { Names.lens($0) }].compactMap { $0 }.joined(separator: " · ")
        return [gear, "\(film.map { Names.film($0) } ?? "")  —  \(line2)", line3.joined(separator: " · ")]
    }

    private func caption(_ shot: Shot) -> some View {
        let lines = Self.lines(for: shot, state: state)
        return VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: lines[0])
                .font(.typed(13, bold: true))
            Text(verbatim: Lingua.translate(lines[1]))
                .font(.typed(12))
            Text(verbatim: lines[2])
                .font(.typed(11))
                .opacity(0.7)
        }
        .foregroundStyle(Ink.enamel)
        .lineLimit(2)
        .minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.top, 10)
    }

    private func actions(_ shot: Shot) -> some View {
        // su un telefono stretto le scritte si accorciano invece di tagliarsi
        ViewThatFits(in: .horizontal) {
            row(shot, short: false)
            row(shot, short: true)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private func row(_ shot: Shot, short: Bool) -> some View {
        HStack(spacing: short ? 7 : 10) {
            Menu {
                Button("La fotografia") { sharing = SharedFile(url: state.library.url(shot.file)) }
                Button("La scheda con i dati di scatto") { shareCard(shot) }
            } label: {
                action(short ? "INVIA" : "CONDIVIDI")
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
                action(saved ? "SALVATA" : short ? "IN FOTO" : "SALVA IN FOTO")
            }
            .buttonStyle(.plain)
            if shot.negativeID != nil {
                Button { reprinting = shot } label: { action("RISTAMPA") }
                    .buttonStyle(.plain)
            }
            Spacer(minLength: 0)
            Button { confirmDelete = true } label: {
                Text("ELIMINA").font(.futura(11, bold: true)).tracking(1.3).foregroundStyle(Ink.red)
                    .padding(.horizontal, short ? 4 : 10).padding(.vertical, 8)
                    .fixedSize()
            }
            .buttonStyle(.plain)
        }
    }

    private func action(_ text: String) -> some View {
        Text(text)
            .font(.futura(11, bold: true)).tracking(1.3)
            .foregroundStyle(Ink.enamel)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .overlay(Rectangle().strokeBorder(Ink.enamel.opacity(0.8), lineWidth: 1.2))
            .fixedSize()
    }

    /// La fotografia su un cartoncino, con i dati di scatto battuti a macchina sotto.
    private func shareCard(_ shot: Shot) {
        guard let photo = state.library.image(shot) else { return }
        let card = ShotCard(photo: photo, frame: shot.frame, lines: Self.lines(for: shot, state: state))
        let renderer = ImageRenderer(content: card)
        renderer.scale = 3
        guard let image = renderer.uiImage, let data = image.jpegData(compressionQuality: 0.93) else { return }
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("scheda-\(shot.id.uuidString.prefix(8)).jpg")
        guard (try? data.write(to: url, options: .atomic)) != nil else { return }
        sharing = SharedFile(url: url)
    }
}

/// La scheda da condividere: la fotografia incollata su un cartoncino, coi dati scritti sotto.
struct ShotCard: View {
    let photo: UIImage
    let frame: Int
    let lines: [String]

    var body: some View {
        let side: CGFloat = 400
        let tall = photo.size.height >= photo.size.width
        let w: CGFloat = tall ? side * 0.74 : side - 44
        VStack(alignment: .leading, spacing: 0) {
            Image(uiImage: photo)
                .resizable()
                .scaledToFit()
                .frame(width: w)
                .padding(6)
                .background(Color(white: 0.97))
                .shadow(color: .black.opacity(0.28), radius: 4, y: 2)
                .rotationEffect(.degrees(-0.6))
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
                .padding(.bottom, 18)
            VStack(alignment: .leading, spacing: 3) {
                Text(verbatim: lines[0]).font(.typed(13, bold: true))
                Text(verbatim: Lingua.translate(lines[1])).font(.typed(12))
                Text(verbatim: lines[2]).font(.typed(11)).opacity(0.7)
            }
            .foregroundStyle(Ink.print)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 22)
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "RULLINO FOTOGRAFICO").font(.futura(8.5, bold: true)).tracking(2).foregroundStyle(Ink.printSoft)
                Spacer()
                Din(tr("POSA %@", "\(frame)"), size: 13, color: Ink.spot, tracking: 1.4)
            }
            .padding(.horizontal, 22)
            .padding(.top, 14)
            .padding(.bottom, 18)
        }
        .frame(width: side)
        .background(Paper())
    }
}

// MARK: - Ristampa

/// Il negativo torna sotto l'ingranditore: si cambia la stampa, non lo sviluppo.
private struct ReprintSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let shot: Shot
    @State private var grade: Int
    @State private var toning: Toning
    @State private var stops: Double
    @State private var border: BorderStyle
    @State private var working = false

    private static let densities: [(Double, String)] = [(-1, "−1"), (-0.5, "−½"), (0, "0"), (0.5, "+½"), (1, "+1")]

    init(shot: Shot) {
        self.shot = shot
        _grade = State(initialValue: shot.development?.paperGrade ?? 2)
        _toning = State(initialValue: shot.development?.toning ?? Toning.none)
        _stops = State(initialValue: shot.printStops ?? 0)
        _border = State(initialValue: shot.border ?? BorderStyle.none)
    }

    var body: some View {
        let film = Films.get(shot.filmID)
        let development = shot.development ?? Development()
        let monochrome = film.map { $0.look.kind == .bw || Developers.resolve(development, film: $0)?.family == .bw } ?? false
        let instant = film?.category == .instant
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("RISTAMPA" + "\u{00A0}").font(.poster(30)).foregroundStyle(Ink.print)
                Text(tr("posa %@", "\(shot.frame)")).font(.typed(12)).foregroundStyle(Ink.printSoft)
                Spacer()
                Button { dismiss() } label: {
                    Text("CHIUDI").font(.futura(11, bold: true)).tracking(1.5).foregroundStyle(Ink.paper)
                        .padding(.horizontal, 10).padding(.vertical, 6).background(Ink.print)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 10)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    Text("Il negativo torna sotto l'ingranditore. Bagno e tempo di sviluppo restano quelli che ha avuto: qui si cambia solo la stampa.")
                        .font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(18)

                    bar("Esposizione in stampa", stops == 0 ? "com'era" : stops > 0 ? "più chiara" : "più scura")
                    segments(Self.densities.map { d in (d.0 == stops, d.1, { stops = d.0 }) })
                        .padding(18)

                    if monochrome {
                        bar("Carta", tr("grado %@", "\(grade)"))
                        segments((0...5).map { g in (g == grade, "\(g)", { grade = g }) })
                            .padding(.horizontal, 18).padding(.top, 18)
                        Text("0 e 1 morbide, 2 normale, da 3 a 5 sempre più contrastate.")
                            .font(.typed(12)).foregroundStyle(Ink.printSoft)
                            .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 16)

                        bar("Viraggio", toning.title.lowercased())
                        ForEach(Toning.allCases) { t in
                            pick(t.title, t.detail, on: toning == t) { toning = t }
                        }
                    }

                    if !instant {
                        bar("Margine", "")
                        ForEach(BorderStyle.allCases) { b in
                            pick(b.title, "", on: border == b) { border = b }
                        }
                    }

                    Button {
                        working = true
                        Task {
                            let done = await state.reprint(shot, grade: grade, toning: toning, printStops: stops, border: border)
                            working = false
                            if done { dismiss() }
                        }
                    } label: {
                        Text(working ? "IN CAMERA OSCURA…" : "STAMPA")
                            .font(.futura(13, bold: true)).tracking(2).foregroundStyle(Ink.paper)
                            .frame(maxWidth: .infinity).padding(.vertical, 13)
                            .background(working ? Ink.printSoft : Ink.print)
                    }
                    .buttonStyle(.plain)
                    .disabled(working)
                    .padding(18)
                    Text("La stampa nuova prende il posto di quella che c'è.")
                        .font(.typed(12)).foregroundStyle(Ink.printSoft)
                        .padding(.horizontal, 18).padding(.bottom, 30)
                }
            }
            .background(Paper())
        }
        .background(Paper(color: Ink.paperShade).ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .presentationCornerRadius(4)
    }

    private func bar(_ title: String, _ note: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(Lingua.translate(title).uppercased()).font(.futura(12, bold: true)).tracking(2)
            Spacer()
            Text(note).font(.typed(11))
        }
        .foregroundStyle(Ink.paper)
        .padding(.horizontal, 18).padding(.vertical, 6)
        .background(Ink.print)
    }

    private func segments(_ items: [(Bool, String, () -> Void)]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Button(action: item.2) {
                    Din(item.1, size: 20, color: item.0 ? Ink.paper : Ink.print, tracking: 0)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(item.0 ? Ink.print : .clear)
                        .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 0.7))
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item.0 ? .isSelected : [])
            }
        }
    }

    private func pick(_ title: String, _ detail: String, on: Bool, action: @escaping () -> Void) -> some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(alignment: .top, spacing: 11) {
                    ZStack {
                        Circle().strokeBorder(Ink.print, lineWidth: 1.2)
                        if on { Circle().fill(Ink.spot).padding(3.5) }
                    }
                    .frame(width: 15, height: 15)
                    .padding(.top, 3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.futura(14, bold: true)).foregroundStyle(Ink.print)
                        if !detail.isEmpty {
                            Text(detail).font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .background(on ? Ink.paperShade.opacity(0.7) : .clear)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            Rectangle().fill(Ink.print.opacity(0.22)).frame(height: 1).padding(.horizontal, 18)
        }
    }
}

/// Fotografia che si ingrandisce con due dita o con un doppio tocco.
private struct ZoomablePhoto: View {
    let url: URL
    /// Avvisa quando la fotografia entra o esce dall'ingrandimento.
    var onZoom: (Bool) -> Void = { _ in }
    @State private var image: UIImage?
    @State private var scale: CGFloat = 1
    @State private var base: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero

    var body: some View {
        GeometryReader { geo in
            ZStack {
                if let image {
                    Image(uiImage: image)
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(scale)
                        .offset(offset)
                        .gesture(
                            MagnificationGesture()
                                .onChanged { v in scale = min(6, max(1, base * v)) }
                                .onEnded { _ in
                                    base = scale
                                    if scale <= 1.01 { reset() }
                                }
                        )
                        .simultaneousGesture(
                            scale > 1.01
                                ? DragGesture()
                                    .onChanged { g in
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
                        .onTapGesture(count: 2) {
                            withAnimation(.easeInOut(duration: 0.22)) {
                                if scale > 1.01 { reset() } else { scale = 2.5; base = 2.5 }
                            }
                        }
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .padding(.horizontal, 8)
        // dopo una ristampa il file è un altro: la fotografia va riletta
        .task(id: url) {
            let u = url
            image = await Task.detached(priority: .userInitiated) { UIImage(contentsOfFile: u.path) }.value
        }
        .onChange(of: scale > 1.01) { _, big in onZoom(big) }
        .onDisappear {
            // cambiata pagina, la fotografia torna intera
            if scale > 1.01 {
                reset()
                onZoom(false)
            }
        }
    }

    private func reset() {
        scale = 1; base = 1; offset = .zero; baseOffset = .zero
    }
}
