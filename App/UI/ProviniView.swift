import SwiftUI

/// I provini a contatto: ogni rullino stampato a strisce su un foglio nero.
struct ProviniView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var open: Shot?

    var body: some View {
        let library = state.library
        let rolls = library.rollsNewestFirst.filter { !library.shots(in: $0.id).isEmpty }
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
                        RollSheet(roll: roll, shots: library.shots(in: roll.id), width: geo.size.width - 20,
                                  hidden: state.settings.developWhenFinished && roll.finishedAt == nil && !roll.isFinished,
                                  active: roll.id == state.roll.id) { open = $0 }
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
        #if DEBUG
        .onChange(of: state.debugViewerRequest) { _, _ in open = state.library.shots.last }
        #endif
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text("PROVINI A CONTATTO" + "\u{00A0}")
                    .font(.poster(28)).foregroundStyle(Ink.enamel)
                Text(state.library.shots.count == 1 ? "1 fotografia" : "\(state.library.shots.count) fotografie")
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

/// Un rullino: l'etichetta scritta a macchina e le sue strisce.
private struct RollSheet: View {
    @EnvironmentObject private var state: AppState
    let roll: Roll
    let shots: [Shot]
    let width: CGFloat
    let hidden: Bool
    let active: Bool
    let open: (Shot) -> Void

    private let frameHeight: CGFloat = 104
    private let gap: CGFloat = 5

    var body: some View {
        let film = Films.get(roll.filmID)
        let format = Formats.get(roll.formatID)
        let instant = film?.category == .instant
        VStack(alignment: .leading, spacing: 9) {
            label(film: film)
            if instant {
                ForEach(Array(rows(format: format, instant: true).enumerated()), id: \.offset) { _, row in
                    HStack(alignment: .top, spacing: 8) {
                        ForEach(row) { shot in
                            frame(shot, width: frameWidth(shot, format: format, instant: true), height: frameHeight + 30)
                                .shadow(color: .black, radius: 3, y: 2)
                        }
                    }
                }
            } else {
                ForEach(Array(rows(format: format, instant: false).enumerated()), id: \.offset) { _, row in
                    strip(row, film: film, format: format)
                }
            }
        }
    }

    private func label(film: FilmStock?) -> some View {
        let camera = state.catalog.camera(roll.cameraID)
        let day = roll.loadedAt.formatted(.dateTime.day().month(.abbreviated).year())
        var notes = [shots.count == 1 ? "1 posa" : "\(shots.count) pose", "EI \(roll.ei)"]
        if let film, let dev = Developers.resolve(roll.development, film: film) {
            notes.append("\(dev.name) \(dev.dilution) \(Developers.label(n: roll.development.n))")
        }
        return HStack(alignment: .center, spacing: 10) {
            VStack(alignment: .leading, spacing: 1) {
                Text("\(film?.fullName ?? "Pellicola") — \(camera?.name ?? "")")
                    .font(.typed(13, bold: true))
                Text("\(day) · \(notes.joined(separator: " · "))")
                    .font(.typed(11))
            }
            .foregroundStyle(Ink.print)
            .padding(.horizontal, 9).padding(.vertical, 5)
            .background(Ink.paper)
            .rotationEffect(.degrees(-0.5))
            Spacer(minLength: 0)
            if hidden {
                Stamp(text: "DA SVILUPPARE", color: Ink.orange)
            } else if active {
                Stamp(text: "IN MACCHINA", color: Ink.orange)
            }
        }
    }

    private func frameWidth(_ shot: Shot, format: FilmFormat, instant: Bool) -> CGFloat {
        let h = instant ? frameHeight + 30 : frameHeight
        if instant { return h * CGFloat(shot.width) / CGFloat(max(shot.height, 1)) }
        let tall = shot.height >= shot.width
        return h * CGFloat(tall ? format.h / format.w : format.w / format.h)
    }

    private func rows(format: FilmFormat, instant: Bool) -> [[Shot]] {
        var out: [[Shot]] = []
        var row: [Shot] = []
        var used: CGFloat = 0
        let room = width - (instant ? 0 : 12)
        let space = instant ? 8 : gap
        for shot in shots {
            let w = frameWidth(shot, format: format, instant: instant)
            if !row.isEmpty, used + space + w > room {
                out.append(row); row = []; used = 0
            }
            used += (row.isEmpty ? 0 : space) + w
            row.append(shot)
        }
        if !row.isEmpty { out.append(row) }
        return out
    }

    /// Una striscia di pellicola stampata a contatto: base quasi nera, scritte di bordo chiare.
    private func strip(_ row: [Shot], film: FilmStock?, format: FilmFormat) -> some View {
        let perforated = format.id.hasPrefix("135") || format.id == "half" || format.id == "xpan"
        let ink = film?.category == .blackWhite ? Ink.enamel.opacity(0.78) : Ink.edgeOrange.opacity(0.9)
        let edge = "\(film?.brand.uppercased() ?? "")  \(film?.name.uppercased() ?? "")"
        return VStack(alignment: .leading, spacing: 0) {
            if perforated { Perforations().frame(height: 9).padding(.top, 3) }
            HStack(spacing: gap) {
                ForEach(row) { shot in
                    Text("\(shot.frame)")
                        .font(.din(10)).foregroundStyle(ink)
                        .frame(width: frameWidth(shot, format: format, instant: false), height: 12, alignment: .leading)
                }
            }
            HStack(spacing: gap) {
                ForEach(row) { shot in
                    frame(shot, width: frameWidth(shot, format: format, instant: false), height: frameHeight)
                }
            }
            HStack(spacing: 0) {
                Text("▸ \(edge)")
                    .font(.din(10)).tracking(1).foregroundStyle(ink)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text("\(row.first?.frame ?? 0)A")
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

    @ViewBuilder private func frame(_ shot: Shot, width: CGFloat, height: CGFloat) -> some View {
        if hidden {
            ZStack {
                Color(white: 0.13)
                Din("LATENTE", size: 10, color: Ink.enamel.opacity(0.3), tracking: 1.5)
            }
            .frame(width: width, height: height)
            .accessibilityLabel("Posa \(shot.frame), non ancora sviluppata")
        } else {
            Button { open(shot) } label: {
                Thumb(shot: shot)
                    .frame(width: width, height: height)
                    .clipped()
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Posa \(shot.frame)")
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
    @State private var image: UIImage?

    var body: some View {
        ZStack {
            Color(white: 0.12)
            if let image {
                Image(uiImage: image).resizable().scaledToFill()
            }
        }
        .task(id: shot.id) {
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
                    Din("POSA \(shot.frame)", size: 17, color: Ink.orange, tracking: 1.5)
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
            Text("Il negativo non esiste: una volta eliminata non si può ristampare.")
        }
    }

    private func caption(_ shot: Shot) -> some View {
        let camera = state.catalog.camera(shot.cameraID)
        let lens = state.catalog.lens(shot.lensID)
        let film = Films.get(shot.filmID)
        let roll = state.library.roll(shot.rollID)
        let filters = shot.filters.compactMap { Filters.get($0)?.name }
        var line2 = "\(Exposure.label(shutter: shot.shutter))  \(Exposure.label(aperture: shot.aperture))"
        if abs(shot.delta) >= 0.3 { line2 += "  (\(String(format: "%+.1f", shot.delta)) stop)" }
        if let roll { line2 += "  EI \(roll.ei)" }
        var line3: [String] = []
        if let roll, let film, let dev = Developers.resolve(roll.development, film: film) {
            line3.append("\(dev.name) \(dev.dilution) \(Developers.label(n: roll.development.n))")
        }
        if !filters.isEmpty { line3.append(filters.joined(separator: " + ")) }
        line3.append(shot.date.formatted(.dateTime.day().month(.abbreviated).year().hour().minute()))
        return VStack(alignment: .leading, spacing: 3) {
            Text("\(camera?.name ?? "") · \(lens?.name ?? "")")
                .font(.typed(13, bold: true))
            Text("\(film?.fullName ?? "")  —  \(line2)")
                .font(.typed(12))
            Text(line3.joined(separator: " · "))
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
        HStack(spacing: 10) {
            ShareLink(item: state.library.url(shot.file)) {
                action("CONDIVIDI")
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
                action(saved ? "SALVATA" : "SALVA IN FOTO")
            }
            .buttonStyle(.plain)
            Spacer()
            Button { confirmDelete = true } label: {
                Text("ELIMINA").font(.futura(11, bold: true)).tracking(1.3).foregroundStyle(Ink.red)
                    .padding(.horizontal, 10).padding(.vertical, 8)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private func action(_ text: String) -> some View {
        Text(text)
            .font(.futura(11, bold: true)).tracking(1.3)
            .foregroundStyle(Ink.enamel)
            .padding(.horizontal, 10).padding(.vertical, 8)
            .overlay(Rectangle().strokeBorder(Ink.enamel.opacity(0.8), lineWidth: 1.2))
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
