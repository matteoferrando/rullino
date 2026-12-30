import SwiftUI

/// I provini a contatto: ogni rullino stampato a strisce su un foglio nero.
struct ProviniView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var open: Shot?
    @State private var sharing: SharedFile?
    /// La matita rossa in mano: toccando una posa la si segna, invece di aprirla.
    @State private var pencil = false
    /// Sul foglio restano solo le pose segnate.
    @State private var onlyMarked = false

    var body: some View {
        let library = state.library
        let waiting = library.rollsWithLatent
        let marked = Set(state.visibleShots.filter { $0.marked == true }.map(\.rollID))
        let picking = onlyMarked && !marked.isEmpty
        let rolls = library.rollsNewestFirst.filter {
            picking ? marked.contains($0.id) : !library.shots(in: $0.id).isEmpty || waiting.contains($0.id)
        }
        GeometryReader { geo in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 26) {
                    header
                    if !state.visibleShots.isEmpty { tools(anyMarked: !marked.isEmpty) }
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
                        let shots = library.shots(in: roll.id).filter { !picking || $0.marked == true }
                        RollSheet(roll: roll, shots: shots, latent: picking ? [] : library.latent(in: roll.id),
                                  width: geo.size.width - 20, atLab: state.isAtLab(roll), progress: state.rollProgress[roll.id],
                                  active: roll.id == state.roll.id, pencil: pencil,
                                  open: { shot in
                                      if pencil { state.mark(shot.id, shot.marked != true) } else { open = shot }
                                  },
                                  share: { share(roll, shots: shots, width: geo.size.width - 20) })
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
        .overlay { RiteOverlay() }
        #if DEBUG
        .onChange(of: state.debugViewerRequest) { _, _ in
            open = state.debugViewerShot.flatMap { id in state.visibleShots.first { $0.id == id } } ?? state.visibleShots.last
        }
        .onChange(of: state.debugProvini) { _, mode in
            pencil = mode == "matita"
            onlyMarked = mode == "segnate"
        }
        #endif
    }

    /// Il foglio di un rullino diventa un'immagine da mandare in giro: coi segni e gli appunti a matita che ha,
    /// e con le sole pose segnate se si stanno guardando quelle.
    private func share(_ roll: Roll, shots: [Shot], width: CGFloat) {
        var cache: [UUID: UIImage] = [:]
        for s in shots { cache[s.id] = state.library.thumbnail(s) }
        let sheet = RollSheet(roll: roll, shots: shots, latent: [], width: width, atLab: false, progress: nil, active: false,
                              pencil: false, open: { _ in }, share: nil)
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

    /// La matita rossa e il filtro delle pose segnate.
    private func tools(anyMarked: Bool) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 9) {
                Button { pencil.toggle() } label: { tool("MATITA ROSSA", on: pencil) }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(pencil ? .isSelected : [])
                if anyMarked {
                    Button { onlyMarked.toggle() } label: { tool("SOLO LE SEGNATE", on: onlyMarked) }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(onlyMarked ? .isSelected : [])
                }
                Spacer(minLength: 0)
            }
            if pencil {
                Text("Tocca una posa per segnarla, toccala ancora per togliere il segno.")
                    .font(.typed(12)).foregroundStyle(Ink.enamel.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, -12)
        .onChange(of: anyMarked) { _, any in if !any { onlyMarked = false } }
    }

    private func tool(_ title: String, on: Bool) -> some View {
        Text(title)
            .font(.futura(10, bold: true)).tracking(1.3)
            .lineLimit(1).minimumScaleFactor(0.8)
            .foregroundStyle(on ? Ink.sheet : Ink.pencil)
            .padding(.horizontal, 10).padding(.vertical, 7)
            .background(on ? Ink.pencil : .clear)
            .overlay(Rectangle().strokeBorder(Ink.pencil.opacity(on ? 0 : 0.8), lineWidth: 1))
            .reach(9)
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
                    .reach(top: 9, bottom: 9, sides: 6)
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
    /// La matita rossa è in mano: toccando una posa la si segna.
    let pencil: Bool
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
            let tall = s.frameIsTall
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
            notes
        }
    }

    /// Gli appunti a matita, sotto le strisce: il numero della posa e due parole.
    @ViewBuilder private var notes: some View {
        let written = atLab ? [] : shots.filter { !($0.note ?? "").isEmpty }
        if !written.isEmpty {
            VStack(alignment: .leading, spacing: 1) {
                ForEach(written) { s in
                    Text(verbatim: "\(s.frame) — \(s.note ?? "")")
                        .font(.pencil(16))
                        .foregroundStyle(Ink.pencil)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: width - 8, alignment: .leading)
            .padding(.leading, 4)
            .rotationEffect(.degrees(-0.7), anchor: .leading)
        }
    }

    private func label(film: FilmStock?) -> some View {
        let camera = state.catalog.camera(roll.cameraID)
        let day = roll.loadedAt.formatted(.dateTime.day().month(.abbreviated).year().locale(Lingua.locale))
        let count = shots.count + latent.count
        var notes = [count == 1 ? tr("1 posa") : tr("%@ pose", "\(count)"), "EI \(roll.ei)"]
        if let film, let dev = Developers.resolve(roll.development, film: film) {
            notes.append("\(Names.developer(dev)) \(Lingua.translate(dev.dilution)) \(Developers.label(n: roll.development.n))")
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
                    Button { state.developRoll(roll.id, shown: true) } label: { chip("SVILUPPA", filled: true) }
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
            .reach(10)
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
                    // il taglio deciso in ristampa, segnato sul provino come si faceva a mano
                    .overlay {
                        if let crop = shot.crop, !crop.isFull {
                            PencilBox(seed: shot.id.seed, crop: crop).pencilStroke(1.7)
                        }
                    }
                    .overlay {
                        if shot.marked == true {
                            PencilRing(seed: shot.id.seed).pencilStroke(2.4).padding(-5)
                        }
                    }
            }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Posa %@", "\(f.number)"))
            .accessibilityValue(shot.marked == true ? "segnata a matita rossa" : "")
            .accessibilityHint(pencil ? "Tocca per segnarla o togliere il segno" : "")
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
