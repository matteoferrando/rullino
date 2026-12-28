import SwiftUI

/// Il corredo: un catalogo di carta da sfogliare, con le linguette come in uno schedario.
struct CorredoView: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var tab: BagTab

    init(start: BagTab) { _tab = State(initialValue: start) }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("CORREDO" + "\u{00A0}")
                    .font(.poster(30))
                    .foregroundStyle(Ink.print)
                Text("catalogo generale")
                    .font(.typed(12))
                    .foregroundStyle(Ink.printSoft)
                Spacer()
                Button { dismiss() } label: {
                    Text("CHIUDI")
                        .font(.futura(11, bold: true))
                        .tracking(1.5)
                        .foregroundStyle(Ink.paper)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Ink.print)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18)
            .padding(.top, 18)
            .padding(.bottom, 10)

            IndexTabs(tab: $tab)

            Group {
                switch tab {
                case .camera: CamerasPage()
                case .lens: LensesPage()
                case .film: FilmsPage()
                case .filters: FiltersPage()
                case .darkroom: DarkroomPage()
                case .settings: SettingsPage()
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Paper())
        }
        .background(Paper(color: Ink.paperShade).ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(4)
    }
}

private struct IndexTabs: View {
    @Binding var tab: BagTab

    var body: some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(BagTab.allCases) { t in
                let on = t == tab
                Button { tab = t } label: {
                    Din(t.title.uppercased(), size: 14, color: on ? Ink.print : Ink.printSoft, tracking: 0.5)
                        .frame(maxWidth: .infinity)
                        .frame(height: on ? 32 : 27)
                        .background(
                            UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5)
                                .fill(on ? Ink.paper : Ink.paperShade)
                        )
                        .overlay(
                            UnevenRoundedRectangle(topLeadingRadius: 5, topTrailingRadius: 5)
                                .strokeBorder(Ink.print.opacity(on ? 0.9 : 0.35), lineWidth: 1)
                        )
                        .overlay(alignment: .bottom) {
                            Rectangle().fill(on ? Ink.paper : Ink.print).frame(height: on ? 2 : 1).padding(.horizontal, on ? 1 : 0)
                        }
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(.horizontal, 10)
        .background(alignment: .bottom) { Rectangle().fill(Ink.print).frame(height: 1) }
    }
}

// MARK: - Elementi di pagina

private struct SectionBar: View {
    let title: String
    var note: String = ""

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title.uppercased())
                .font(.futura(12, bold: true))
                .tracking(2)
            Spacer()
            Text(note).font(.typed(11))
        }
        .foregroundStyle(Ink.paper)
        .padding(.horizontal, 18)
        .padding(.vertical, 6)
        .background(Ink.print)
    }
}

private struct SearchLine: View {
    let prompt: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            Text("cerca:")
                .font(.typed(13))
                .foregroundStyle(Ink.printSoft)
            TextField("", text: $text, prompt: Text(prompt).foregroundColor(Ink.print.opacity(0.3)))
                .font(.typed(15))
                .foregroundStyle(Ink.print)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .submitLabel(.search)
            if !text.isEmpty {
                Button { text = "" } label: { Text("×").font(.futura(18, bold: true)).foregroundStyle(Ink.spot) }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Cancella la ricerca")
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 12)
        .padding(.bottom, 6)
        .overlay(alignment: .bottom) { Rectangle().fill(Ink.print.opacity(0.5)).frame(height: 1).padding(.horizontal, 18) }
        .padding(.bottom, 8)
    }
}

private struct Hairline: View {
    var body: some View { Rectangle().fill(Ink.print.opacity(0.22)).frame(height: 1).padding(.horizontal, 18) }
}

/// Casella da spuntare a penna rossa.
private struct Tick: View {
    let on: Bool
    var round = false

    var body: some View {
        ZStack {
            if round {
                Circle().strokeBorder(Ink.print, lineWidth: 1.2)
                if on { Circle().fill(Ink.spot).padding(3.5) }
            } else {
                Rectangle().strokeBorder(Ink.print, lineWidth: 1.2)
                if on {
                    Path { p in
                        p.move(to: CGPoint(x: 2, y: 8)); p.addLine(to: CGPoint(x: 6.5, y: 13)); p.addLine(to: CGPoint(x: 17, y: -2))
                    }
                    .stroke(Ink.spot, style: StrokeStyle(lineWidth: 2.4, lineCap: .round, lineJoin: .round))
                }
            }
        }
        .frame(width: 15, height: 15)
    }
}

private func matches(_ query: String, _ fields: String...) -> Bool {
    let q = query.trimmingCharacters(in: .whitespaces)
    if q.isEmpty { return true }
    let hay = fields.joined(separator: " ").folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
    return q.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: nil)
        .split(separator: " ").allSatisfy { hay.contains($0) }
}

private func stops(_ v: Double) -> String {
    let t = (v * 3).rounded() / 3
    if abs(t - t.rounded()) < 0.05 { return "\(Int(t.rounded())) stop" }
    let whole = Int(t), frac = t - Double(whole)
    return (whole > 0 ? "\(whole) e " : "") + (frac < 0.5 ? "1/3" : "2/3") + " di stop"
}

// MARK: - Fotocamere

private struct CamerasPage: View {
    @EnvironmentObject private var state: AppState
    @State private var query = ""

    var body: some View {
        let groups: [(String, [Camera])] = Camera.typeOrder.compactMap { type in
            let list = state.catalog.cameras
                .filter { $0.type == type && matches(query, $0.brand, $0.model, $0.typeTitle, "\($0.year)") }
                .sorted { ($0.brand, $0.year) < ($1.brand, $1.year) }
            return list.isEmpty ? nil : (list[0].typeTitle, list)
        }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    SearchLine(prompt: "marca, modello, anno…", text: $query)
                    ForEach(groups, id: \.0) { title, list in
                        Section {
                            ForEach(list) { cam in
                                row(cam)
                                Hairline()
                            }
                        } header: {
                            SectionBar(title: title, note: "\(list.count)")
                        }
                    }
                    if groups.isEmpty { empty }
                }
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.immediately)
            .onAppear { proxy.scrollTo(state.camera.id, anchor: .center) }
        }
    }

    private var empty: some View {
        Text("Nessuna fotocamera con questo nome nel catalogo.")
            .font(.typed(14)).foregroundStyle(Ink.printSoft).padding(18)
    }

    private func row(_ cam: Camera) -> some View {
        let on = cam.id == state.camera.id
        return Button { state.select(camera: cam) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(cam.brand.uppercased())
                                .font(.futura(11, bold: true)).tracking(1.6).foregroundStyle(Ink.spot)
                            Text(String(cam.year)).font(.typed(12)).foregroundStyle(Ink.printSoft)
                        }
                        Text(cam.model + "\u{00A0}")
                            .font(.poster(25)).foregroundStyle(Ink.print)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(spec(cam))
                            .font(.futura(11)).foregroundStyle(Ink.printSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    CameraGlyph(camera: cam).padding(.top, 2)
                }
                Text(cam.blurb)
                    .font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.top, 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(on ? Ink.paperShade.opacity(0.7) : .clear)
            .overlay(alignment: .topTrailing) {
                if on { Stamp(text: "IN MANO").padding(.trailing, 22).padding(.top, 74) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(cam.id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func spec(_ cam: Camera) -> String {
        var parts = [cam.formats.map { Formats.get($0).size }.joined(separator: " / ")]
        if let m = cam.mount {
            parts.append("innesto \(state.catalog.mountName(m))")
        } else if let l = cam.lens.flatMap({ state.catalog.lens($0) }) {
            parts.append(l.name)
        }
        if let fx = cam.fixedExposure {
            parts.append("esposizione fissa \(Exposure.label(shutter: fx.shutter)) \(Exposure.label(aperture: fx.aperture))")
        } else {
            parts.append("\(Exposure.label(shutter: cam.shutter.fastest))–\(Exposure.label(shutter: cam.shutter.slowest))")
            let canon = cam.brand == "Canon" || cam.brand == "Pentax"
            let names = ["P": "P", "A": canon ? "Av" : "A", "S": canon ? "Tv" : "S", "M": "M"]
            let modes = ["P", "A", "S", "M"].filter { cam.modes.contains($0) }.compactMap { names[$0] }
            parts.append(modes == ["M"] ? "solo manuale" : (modes == ["P"] ? "tutta automatica" : "modi " + modes.joined(separator: " ")))
        }
        parts.append(cam.hasMeter ? "esposimetro" : "senza esposimetro")
        return parts.joined(separator: " · ")
    }
}

// MARK: - Ottiche

private struct LensesPage: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        let lenses = state.lensOptions
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    Text(intro)
                        .font(.typed(13)).foregroundStyle(Ink.printSoft)
                        .padding(.horizontal, 18).padding(.vertical, 12)
                    ForEach(groups(lenses), id: \.0) { title, list in
                        Section {
                            ForEach(list) { l in
                                row(l)
                                Hairline()
                            }
                        } header: {
                            SectionBar(title: title, note: "\(list.count)")
                        }
                    }
                }
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.immediately)
            .onAppear { proxy.scrollTo(state.lens.id, anchor: .center) }
        }
    }

    private var intro: String {
        if let m = state.camera.mount {
            return "Ottiche con innesto \(state.catalog.mountName(m)) per la \(state.camera.name)."
        }
        return "La \(state.camera.name) ha l'ottica fissa: non si smonta."
    }

    private func groups(_ lenses: [Lens]) -> [(String, [Lens])] {
        let fmt = state.format
        var wide: [Lens] = [], normal: [Lens] = [], tele: [Lens] = []
        for l in lenses {
            let e = fmt.equivFocal(l.focal)
            if e < 38 { wide.append(l) } else if e <= 70 { normal.append(l) } else { tele.append(l) }
        }
        return [("Grandangolari", wide), ("Normali", normal), ("Teleobiettivi", tele)].filter { !$0.1.isEmpty }
    }

    private func row(_ l: Lens) -> some View {
        let on = l.id == state.lens.id
        let equiv = Int(state.format.equivFocal(l.focal).rounded())
        return Button { state.select(lens: l) } label: {
            VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(Exposure.ring(aperture: l.focal))mm" + "\u{00A0}")
                        .font(.poster(27)).foregroundStyle(Ink.print)
                    Text("1:\(Exposure.ring(aperture: l.maxAperture))" + "\u{00A0}")
                        .font(.poster(18)).foregroundStyle(Ink.spot)
                    Spacer()
                    Text(String(l.year)).font(.typed(12)).foregroundStyle(Ink.printSoft)
                }
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(l.name)
                            .font(.futura(13, bold: true)).foregroundStyle(Ink.print)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("equivale a \(equiv)mm · \(l.blades > 0 ? "\(l.blades) lamelle" : "diaframma fisso") · \(coating(l.coating))")
                            .font(.futura(11)).foregroundStyle(Ink.printSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    LensGlyph(lens: l, equivalent: Double(equiv), chrome: BarrelFinish.of(l, camera: state.camera) == .chrome)
                }
                HStack(spacing: 12) {
                    dots("NITIDEZZA", l.sharpness)
                    dots("MORBIDEZZA", l.softOpen)
                    dots("VIGNETTA", l.vignette / 2.5)
                }
                .padding(.vertical, 2)
                Text(l.blurb)
                    .font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(on ? Ink.paperShade.opacity(0.7) : .clear)
            .overlay(alignment: .topTrailing) {
                if on { Stamp(text: "MONTATA").padding(.trailing, 66).padding(.top, 14) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(l.id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func coating(_ c: String) -> String {
        switch c {
        case "none": return "lenti non trattate"
        case "single": return "trattamento singolo"
        default: return "trattamento multistrato"
        }
    }

    private func dots(_ label: String, _ value: Double) -> some View {
        let n = Int((min(max(value, 0), 1) * 5).rounded())
        return HStack(spacing: 2.5) {
            Text(label).font(.futura(8, bold: true)).tracking(0.6).foregroundStyle(Ink.printSoft)
            ForEach(0..<5, id: \.self) { i in
                Circle()
                    .fill(i < n ? Ink.print : .clear)
                    .overlay(Circle().strokeBorder(Ink.print.opacity(0.7), lineWidth: 0.8))
                    .frame(width: 5.5, height: 5.5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label.lowercased()) \(n) su 5")
    }
}

// MARK: - Pellicole

private struct FilmsPage: View {
    @EnvironmentObject private var state: AppState
    @State private var query = ""
    @State private var pending: FilmStock?
    /// Il dorso scelto a rullino iniziato: prima di riavvolgere si chiede conferma.
    @State private var pendingFormat: String?

    var body: some View {
        let all = state.catalog.films(for: state.camera)
        let groups: [(FilmStock.Category, [FilmStock])] = FilmStock.Category.allCases.compactMap { cat in
            let list = all.filter { $0.category == cat && matches(query, $0.brand, $0.name, "\($0.iso)", cat.title, $0.process) }
            return list.isEmpty ? nil : (cat, list)
        }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    loaded
                    SearchLine(prompt: "nome, marca, sensibilità…", text: $query)
                    ForEach(groups, id: \.0) { cat, list in
                        Section {
                            ForEach(list) { f in
                                row(f)
                                Hairline()
                            }
                        } header: {
                            SectionBar(title: cat.title, note: "\(list.count)")
                        }
                    }
                }
                .padding(.bottom, 30)
            }
            .scrollDismissesKeyboard(.immediately)
            .onAppear { proxy.scrollTo(state.film.id, anchor: .center) }
        }
        .confirmationDialog("Riavvolgere il rullino?", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            titleVisibility: .visible, presenting: pending) { f in
            Button("Riavvolgi e carica \(f.name)") { state.load(film: f) }
            Button("Annulla", role: .cancel) {}
        } message: { _ in
            Text("Hai scattato \(state.roll.exposed) pose su \(state.roll.frames). Le fotografie restano nei provini, le pose rimaste vanno perse.")
        }
    }

    private var loaded: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                FilmLabel(film: state.film, ei: state.roll.ei, width: 88)
                VStack(alignment: .leading, spacing: 2) {
                    Text("IN MACCHINA").font(.futura(10, bold: true)).tracking(1.6).foregroundStyle(Ink.spot)
                    Text(state.film.fullName).font(.futura(14, bold: true)).foregroundStyle(Ink.print)
                    Text("\(state.roll.exposed) pose scattate su \(state.roll.frames) · \(FilmTypes.names[state.camera.filmType] ?? state.camera.filmType)")
                        .font(.typed(12)).foregroundStyle(Ink.printSoft)
                }
            }
            if state.catalog.isSealed(state.camera) {
                Text("Un'usa e getta esce dalla fabbrica già carica e sigillata: la pellicola è questa, e le pose sono \(state.roll.frames).")
                    .font(.typed(12)).foregroundStyle(Ink.print).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if state.roll.exposed > 0 {
                Button { state.load(film: state.film) } label: {
                    Text(state.catalog.isSealed(state.camera) ? "PRENDINE UN'ALTRA UGUALE" : "RIAVVOLGI E CARICANE UN'ALTRA UGUALE")
                        .font(.futura(10, bold: true)).tracking(1.2)
                        .foregroundStyle(Ink.print)
                        .padding(.horizontal, 9).padding(.vertical, 6)
                        .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.2))
                }
                .buttonStyle(.plain)
            }
            if state.camera.formats.count > 1 {
                HStack(spacing: 6) {
                    Text("DORSO").font(.futura(10, bold: true)).tracking(1.6).foregroundStyle(Ink.printSoft)
                    ForEach(state.camera.formats, id: \.self) { id in
                        let f = Formats.get(id)
                        let on = id == state.roll.formatID
                        Button {
                            if state.roll.exposed > 0, id != state.roll.formatID { pendingFormat = id } else { state.select(format: id) }
                        } label: {
                            Text(f.name)
                                .font(.futura(12, bold: true))
                                .foregroundStyle(on ? Ink.paper : Ink.print)
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(on ? Ink.print : .clear)
                                .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.2))
                        }
                        .buttonStyle(.plain)
                    }
                }
                // cambiare dorso a rullino iniziato vuol dire riavvolgerlo: si chiede prima
                .confirmationDialog("Cambiare dorso?", isPresented: Binding(get: { pendingFormat != nil }, set: { if !$0 { pendingFormat = nil } }),
                                    titleVisibility: .visible, presenting: pendingFormat) { id in
                    Button("Riavvolgi e passa al \(Formats.get(id).name)") { state.select(format: id) }
                    Button("Annulla", role: .cancel) {}
                } message: { _ in
                    Text("Hai scattato \(state.roll.exposed) pose su \(state.roll.frames). Le fotografie restano nei provini, le pose rimaste vanno perse.")
                }
            }
        }
        .padding(.horizontal, 18)
        .padding(.top, 14)
    }

    private func row(_ f: FilmStock) -> some View {
        let on = f.id == state.film.id
        return Button {
            guard !on else { return }
            if state.roll.exposed > 0 { pending = f } else { state.load(film: f) }
        } label: {
            HStack(alignment: .top, spacing: 13) {
                FilmLabel(film: f, width: 76)
                    .rotationEffect(.degrees(on ? -3 : 0))
                    .shadow(color: .black.opacity(0.18), radius: 1.5, y: 1)
                VStack(alignment: .leading, spacing: 4) {
                    Text(f.fullName + "\u{00A0}")
                        .font(.poster(20)).foregroundStyle(Ink.print)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("ISO \(f.iso) · \(f.process) · \(f.types.compactMap { FilmTypes.names[$0] }.joined(separator: ", "))")
                        .font(.futura(11)).foregroundStyle(Ink.printSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    if f.discontinued {
                        Text("FUORI PRODUZIONE").font(.futura(9, bold: true)).tracking(1.4).foregroundStyle(Ink.spot)
                    }
                    Text(f.blurb)
                        .font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(on ? Ink.paperShade.opacity(0.7) : .clear)
            .overlay(alignment: .bottomLeading) {
                if on { Stamp(text: "CARICATA").padding(.leading, 20).padding(.bottom, 12) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .id(f.id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Filtri

private struct FiltersPage: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                mounted
                ForEach(Filters.groups, id: \.self) { group in
                    let list = Filters.all.filter { $0.group == group }
                    Section {
                        ForEach(list) { f in
                            row(f)
                            Hairline()
                        }
                    } header: {
                        SectionBar(title: group, note: "\(list.count)")
                    }
                }
            }
            .padding(.bottom, 30)
        }
    }

    private var mounted: some View {
        VStack(alignment: .leading, spacing: 6) {
            if state.filters.isEmpty {
                Text("Nessun filtro avvitato sull'ottica. Se ne possono impilare fino a tre: sui grandangoli, però, cominciano a entrare nell'inquadratura.")
                    .font(.typed(13)).foregroundStyle(Ink.printSoft)
            } else {
                HStack(spacing: 10) {
                    FilterGlass(filters: state.filters, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SULL'OTTICA").font(.futura(10, bold: true)).tracking(1.6).foregroundStyle(Ink.spot)
                        Text(state.filters.map(\.name).joined(separator: " + "))
                            .font(.futura(13, bold: true)).foregroundStyle(Ink.print)
                            .fixedSize(horizontal: false, vertical: true)
                        if state.filterStops > 0.05 {
                            Text("tolgono \(stops(state.filterStops)): l'esposimetro ne tiene già conto")
                                .font(.typed(12)).foregroundStyle(Ink.printSoft)
                        }
                    }
                }
                Button { state.clearFilters() } label: {
                    Text("SVITA TUTTO")
                        .font(.futura(10, bold: true)).tracking(1.2)
                        .foregroundStyle(Ink.print)
                        .padding(.horizontal, 9).padding(.vertical, 6)
                        .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.2))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 14)
    }

    private func row(_ f: LensFilter) -> some View {
        let on = state.filterIDs.contains(f.id)
        return Button { state.toggle(filter: f.id) } label: {
            HStack(alignment: .top, spacing: 13) {
                FilterGlass(filters: [f], size: 42)
                VStack(alignment: .leading, spacing: 3) {
                    Text(f.name).font(.futura(15, bold: true)).foregroundStyle(Ink.print)
                    Text(f.stops > 0.05 ? "toglie \(stops(f.stops))" : "non toglie luce")
                        .font(.futura(11)).foregroundStyle(Ink.printSoft)
                    Text(f.blurb)
                        .font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 11)
            .background(on ? Ink.paperShade.opacity(0.7) : .clear)
            .overlay(alignment: .topTrailing) {
                if on { Stamp(text: "MONTATO").padding(.trailing, 20).padding(.top, 10) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Camera oscura

private struct DarkroomPage: View {
    @EnvironmentObject private var state: AppState

    private static let asa: [Int] = [6, 12, 25, 32, 40, 50, 64, 80, 100, 125, 160, 200, 250, 320, 400, 500, 640, 800,
                                     1000, 1250, 1600, 2000, 2500, 3200, 6400, 12800]
    private static let ages: [(Double, String, String)] = [
        (0, "Fresca", "appena uscita dal frigorifero"),
        (0.35, "Scaduta da qualche anno", "un po' di velo, colori appena spenti"),
        (0.7, "Scaduta da decenni", "contrasto basso, grana grossa, dominanti"),
        (1.0, "Trovata in soffitta", "quello che viene, viene"),
    ]

    var body: some View {
        let film = state.film
        let dev = state.roll.development
        let developer = state.developer
        let options = Developers.options(for: film)
        let monochrome = film.look.kind == .bw || developer?.family == .bw
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("SCHEDA DI SVILUPPO" + "\u{00A0}").font(.poster(24)).foregroundStyle(Ink.print)
                    Text("\(film.fullName) nella \(state.camera.name) — \(state.roll.exposed) pose scattate")
                        .font(.typed(12)).foregroundStyle(Ink.printSoft)
                    Text("Le scelte valgono per gli scatti che farai da qui in avanti.")
                        .font(.typed(12)).foregroundStyle(Ink.printSoft)
                }
                .padding(.horizontal, 18).padding(.vertical, 14)

                SectionBar(title: "1 · Esposizione", note: film.category == .instant ? "chiaro / scuro" : "ghiera ASA")
                asaBlock(film)

                if options.isEmpty {
                    SectionBar(title: "2 · Sviluppo")
                    Text(film.category == .instant
                         ? "Le pellicole istantanee si sviluppano da sole in mano: qui non c'è niente da decidere."
                         : "Questa pellicola aveva un trattamento tutto suo, che nessun laboratorio fa più: la sviluppiamo come si faceva allora.")
                        .font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                        .padding(18)
                } else {
                    SectionBar(title: "2 · Bagno", note: developer.map { "\($0.name) \($0.dilution)" } ?? "")
                    ForEach(options) { d in
                        developerRow(d, film: film, selected: d.id == developer?.id)
                        Hairline()
                    }

                    SectionBar(title: "3 · Tempo", note: Developers.label(n: dev.n))
                    timeBlock(film, dev)

                    if developer?.family == .bw {
                        SectionBar(title: "4 · Agitazione", note: dev.agitation.title.lowercased())
                        ForEach(Agitation.allCases) { a in
                            choice(a.title, a.detail, on: dev.agitation == a) { state.updateRoll { $0.development.agitation = a } }
                            Hairline()
                        }
                    } else if !monochrome {
                        SectionBar(title: "4 · Sbianca")
                        choice("Salta la sbianca", "Bleach bypass: l'argento resta sopra i coloranti. Colori spenti, neri pesanti, contrasto e grana da film di guerra.",
                               on: dev.bleachBypass, round: false) { state.updateRoll { $0.development.bleachBypass.toggle() } }
                    }

                    if monochrome {
                        SectionBar(title: "5 · Stampa", note: "carta grado \(dev.paperGrade)")
                        gradeBlock(dev)
                        ForEach(Toning.allCases) { t in
                            choice(t == .none ? "Nessun viraggio" : t.title, t.detail, on: dev.toning == t) {
                                state.updateRoll { $0.development.toning = t }
                            }
                            Hairline()
                        }
                    }
                }

                SectionBar(title: "Età della pellicola")
                ForEach(Self.ages, id: \.0) { value, title, detail in
                    choice(title, detail, on: abs(state.roll.expired - value) < 0.05) { state.updateRoll { $0.expired = value } }
                    Hairline()
                }

                Button {
                    state.updateRoll { $0.development = Development(); $0.expired = 0; $0.ei = film.iso }
                } label: {
                    Text("RIPORTA TUTTO AL TRATTAMENTO DI NORMA")
                        .font(.futura(10, bold: true)).tracking(1.2)
                        .foregroundStyle(Ink.print)
                        .padding(.horizontal, 9).padding(.vertical, 7)
                        .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.2))
                }
                .buttonStyle(.plain)
                .padding(18)

                Text("I tempi sono indicativi, per farsi un'idea: per sviluppare un rullino vero vale sempre il foglio del fabbricante.")
                    .font(.typed(11)).foregroundStyle(Ink.printSoft)
                    .padding(.horizontal, 18).padding(.bottom, 30)
            }
        }
    }

    private func asaBlock(_ film: FilmStock) -> some View {
        let ei = state.roll.ei
        let list = Self.asa
        let diff = log2(Double(ei) / Double(max(film.iso, 1)))
        // che cosa comporta dipende dalla pellicola: un negativo perdona, una diapositiva no, un'istantanea non si sviluppa
        let family = Developers.nativeFamily(of: film)
        var note: String
        if abs(diff) < 0.15 {
            note = "Sensibilità nominale: quella stampata sulla scatola."
        } else if family == nil {
            let why = film.category == .instant ? "un'istantanea si sviluppa da sola" : "il suo trattamento non si può allungare"
            note = diff > 0
                ? "Esposta \(stops(diff)) in meno del dovuto: esce più scura e più densa. Non si recupera: \(why)."
                : "Esposta \(stops(-diff)) in più: esce più chiara e slavata, e le luci si bruciano presto."
        } else if family == .e6 {
            note = diff > 0
                ? "Esposta \(stops(diff)) in meno del dovuto. La diapositiva perdona poco: mezzo stop si vede già. Si recupera allungando il primo sviluppo, con più contrasto e più grana."
                : "Esposta \(stops(-diff)) in più. Su una diapositiva le luci bruciate non tornano: accorciare lo sviluppo aiuta poco."
        } else if diff > 0 {
            note = "Esposta \(stops(diff)) in meno del dovuto. Per recuperare si allunga lo sviluppo (tiraggio): più contrasto, più grana, ombre vuote."
        } else {
            note = "Esposta \(stops(-diff)) in più. Con un negativo si guadagnano ombre piene e colori pastello; accorciando lo sviluppo cala il contrasto."
        }
        if state.camera.fixedExposure != nil {
            note += "\n\nLa \(state.camera.model) non ha regolazioni: scatta sempre con lo stesso tempo e lo stesso diaframma, qualunque numero tu metta qui. Cambiarlo serve solo a decidere lo sviluppo."
        }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 14) {
                // dal valore di adesso al primo dell'elenco più basso (o più alto): vale anche per le sensibilità fuori elenco
                step("−") { if let v = list.last(where: { $0 < ei }) { state.updateRoll { $0.ei = v } } }
                VStack(spacing: -2) {
                    Text("\(ei)" + "\u{00A0}").font(.poster(34)).foregroundStyle(Ink.print).lineLimit(1).minimumScaleFactor(0.6)
                    Text("ASA / ISO").font(.futura(9, bold: true)).tracking(1.4).foregroundStyle(Ink.printSoft)
                }
                .frame(width: 96)
                step("+") { if let v = list.first(where: { $0 > ei }) { state.updateRoll { $0.ei = v } } }
                Spacer()
                if abs(diff) >= 0.15 {
                    Button { state.updateRoll { $0.ei = film.iso } } label: {
                        Text("torna a \(film.iso)").font(.typed(12)).underline().foregroundStyle(Ink.spot)
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(note).font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
    }

    private func step(_ s: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(s).font(.futura(22, bold: true)).foregroundStyle(Ink.print)
                .frame(width: 40, height: 40)
                .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.4))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(s == "+" ? "Aumenta la sensibilità" : "Riduci la sensibilità")
    }

    private func developerRow(_ d: Developer, film: FilmStock, selected: Bool) -> some View {
        let standard = Developers.standard(for: film)?.id == d.id
        let outcome = Developers.outcome(film: film, developer: d)
        let native = Developers.nativeFamily(of: film) == d.family
        return Button {
            state.updateRoll { $0.development.developerID = standard ? nil : d.id }
        } label: {
            HStack(alignment: .top, spacing: 11) {
                Tick(on: selected, round: true).padding(.top, 3)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(d.name).font(.futura(15, bold: true)).foregroundStyle(Ink.print)
                        Text(d.dilution).font(.futura(11)).foregroundStyle(Ink.printSoft)
                        Spacer(minLength: 0)
                        Text(d.maker).font(.typed(10)).foregroundStyle(Ink.printSoft).lineLimit(1)
                    }
                    if !native, !outcome.isEmpty {
                        Text(outcome).font(.typed(12, bold: true)).foregroundStyle(Ink.spot).lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(d.blurb).font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18).padding(.vertical, 10)
            .background(selected ? Ink.paperShade.opacity(0.7) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func timeBlock(_ film: FilmStock, _ dev: Development) -> some View {
        let fixed = state.developer?.fixedTime == true || (dev.agitation == .stand && state.developer?.family == .bw)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 0) {
                ForEach(-2...3, id: \.self) { n in
                    let on = dev.n == n
                    Button { state.updateRoll { $0.development.n = n } } label: {
                        Din(Developers.label(n: n), size: 19, color: on ? Ink.paper : Ink.print, tracking: 0.3)
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(on ? Ink.print : .clear)
                            .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Sviluppo \(Developers.label(n: n))")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            if let t = Developers.timeText(film: film, development: dev) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(t).font(.typed(20, bold: true)).foregroundStyle(Ink.print)
                    if state.developer?.family == .e6 { Text("primo sviluppo").font(.typed(11)).foregroundStyle(Ink.printSoft) }
                }
            }
            Text(timeNote(dev.n, fixed: fixed))
                .font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
    }

    private func timeNote(_ n: Int, fixed: Bool) -> String {
        if fixed { return "Con questo metodo il tempo sul cronometro non cambia: qui scegli solo quanto spingere il risultato." }
        switch n {
        case ..<0: return "Sviluppo accorciato (trattenuto): contrasto più basso, luci salvate. Va di pari passo con un'esposizione abbondante."
        case 0: return "N: il tempo normale. Contrasto e grana come li ha pensati il fabbricante."
        case 1: return "N+1: un po' più a lungo. Più contrasto, grana più evidente; recupera circa uno stop di sottoesposizione."
        default: return "Tiraggio deciso: contrasto alto, grana grossa, ombre che si chiudono. È il look delle foto di concerti e di strada di notte."
        }
    }

    private func gradeBlock(_ dev: Development) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                ForEach(0...5, id: \.self) { g in
                    let on = dev.paperGrade == g
                    Button { state.updateRoll { $0.development.paperGrade = g } } label: {
                        Din("\(g)", size: 20, color: on ? Ink.paper : Ink.print, tracking: 0)
                            .frame(maxWidth: .infinity)
                            .frame(height: 36)
                            .background(on ? Ink.print : .clear)
                            .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 0.7))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Carta grado \(g)")
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Text("Gradazione della carta: 0 e 1 morbide per negativi duri, 2 normale, da 3 a 5 sempre più contrastate, fino al bianco e nero grafico.")
                .font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
    }

    private func choice(_ title: String, _ detail: String, on: Bool, round: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 11) {
                Tick(on: on, round: round).padding(.top, 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.futura(14, bold: true)).foregroundStyle(Ink.print)
                    Text(detail).font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18).padding(.vertical, 10)
            .background(on ? Ink.paperShade.opacity(0.7) : .clear)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

// MARK: - Note (impostazioni)

private struct SettingsPage: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                SectionBar(title: "Mirino")
                toggle("Anteprima della pellicola", "Nel mirino vedi già colori, grana e contrasto del rullino. Spenta, guardi attraverso l'ottica e basta: il risultato lo scopri dopo.",
                       \.filmPreview)
                toggle("Mirino specchiato", "Pozzetti e vetri smerigliati mostrano l'immagine ribaltata, come dal vero.", \.mirrorFinder)

                SectionBar(title: "Meccanica")
                toggle("Leva di carica", "Sulle fotocamere senza motore la pellicola va fatta avanzare a mano dopo ogni scatto: trascina la leva, oppure toccala e basta.", \.manualWind)
                toggle("Automatismi su ogni macchina", "Programma, priorità dei tempi e di diaframma anche sulle fotocamere nate solo manuali. Spento, ogni macchina ha soltanto i modi che aveva davvero.", \.allModes)
                toggle("Infiltrazioni di luce", "Le fotocamere dalla tenuta incerta ogni tanto bruciano un bordo del fotogramma.", \.lightLeaks)
                toggle("Rumori della meccanica", "Otturatore, specchio, leva di carica, motore e ghiere si fanno sentire, ogni macchina con la sua voce. Con l'iPhone in silenzioso tacciono.", \.sounds)
                toggle("Vibrazioni", "Un colpetto sotto le dita a ogni scatto e a ogni tacca delle ghiere.", \.haptics)

                SectionBar(title: "Sviluppo e stampa")
                toggle("Sviluppa solo a rullino finito", "Le fotografie non si vedono finché non hai scattato l'ultima posa. Come una volta.", \.developWhenFinished)
                toggle("Datario", "Stampa la data in cifre arancioni sulle fotocamere che hanno il dorso datario.", \.dateStamp)
                ForEach(BorderStyle.allCases) { b in
                    Button { state.settings.border = b } label: {
                        HStack(alignment: .top, spacing: 11) {
                            Tick(on: state.settings.border == b, round: true).padding(.top, 3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.title).font(.futura(14, bold: true)).foregroundStyle(Ink.print)
                                Text(borderNote(b)).font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 18).padding(.vertical, 10)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    Hairline()
                }
                toggle("Copia in Foto", "Ogni fotografia sviluppata finisce anche nella libreria del telefono.", \.saveToPhotos)

                Button {
                    state.openBag = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { state.showGuide = true }
                } label: {
                    Text("RILEGGI IL LIBRETTO D'ISTRUZIONI")
                        .font(.futura(12, bold: true)).tracking(1.6).foregroundStyle(Ink.print)
                        .padding(.horizontal, 14).padding(.vertical, 9)
                        .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.5))
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 18).padding(.vertical, 14)

                SectionBar(title: "Onestà")
                Text("Rullino imita la resa di pellicole, ottiche e bagni con modelli messi a punto a occhio, non con misure di laboratorio: è un omaggio, non una perizia. La profondità di campo resta quella del telefono e i tempi lenti non danno ancora il mosso. Anche i rumori sono ricostruiti, non registrati dalle macchine vere.")
                    .font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(3)
                    .padding(18)

                SectionBar(title: "Marchi")
                Text("I nomi di fotocamere, ottiche, pellicole, filtri e prodotti chimici sono marchi dei rispettivi proprietari. Qui servono soltanto a dire quale attrezzatura l'app prova a imitare.\n\nRullino Fotografico è un progetto indipendente: non è affiliato a quei produttori, non è approvato né sponsorizzato da loro e non ne usa i loghi.")
                    .font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(3)
                    .padding(18)
                Text("\(state.catalog.cameras.count) fotocamere · \(state.catalog.lenses.count) ottiche · \(Films.all.count) pellicole · \(Filters.all.count) filtri · \(Developers.all.count) bagni")
                    .font(.futura(10, bold: true)).tracking(1).foregroundStyle(Ink.printSoft)
                    .padding(.horizontal, 18).padding(.bottom, 30)
            }
        }
    }

    private func borderNote(_ b: BorderStyle) -> String {
        switch b {
        case .none: return "Solo l'immagine, a vivo."
        case .white: return "Il margine bianco delle stampe da laboratorio."
        case .film: return "Il pezzo di pellicola attorno al fotogramma: perforazioni, scritte di bordo, numero della posa."
        }
    }

    private func toggle(_ title: String, _ detail: String, _ key: WritableKeyPath<Settings, Bool>) -> some View {
        let on = state.settings[keyPath: key]
        return VStack(spacing: 0) {
            Button { state.settings[keyPath: key].toggle() } label: {
                HStack(alignment: .top, spacing: 11) {
                    Tick(on: on).padding(.top, 3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.futura(14, bold: true)).foregroundStyle(Ink.print)
                        Text(detail).font(.typed(13)).foregroundStyle(Ink.print).lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18).padding(.vertical, 10)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            Hairline()
        }
    }
}
