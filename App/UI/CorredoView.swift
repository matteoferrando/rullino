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
                        .reach(top: 9, bottom: 9, sides: 6)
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
        .paperSheet(item: $state.openSample) { SampleSheet(subject: $0) }
        .overlay { RiteOverlay() }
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
                        .reach(top: 10, bottom: 6)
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
        .frame(width: Self.side, height: Self.side)
    }

    static let side: CGFloat = 15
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
    if abs(t - t.rounded()) < 0.05 {
        let n = Int(t.rounded())
        return n == 1 ? tr("1 stop") : tr("%@ stop", "\(n)")
    }
    let whole = Int(t), frac = t - Double(whole), part = frac < 0.5 ? "1/3" : "2/3"
    return whole > 0 ? tr("%@ e %@ di stop", "\(whole)", part) : tr("%@ di stop", part)
}

// MARK: - Fotocamere

private struct CamerasPage: View {
    @EnvironmentObject private var state: AppState
    @State private var query = ""
    @State private var showKits = false

    var body: some View {
        let groups: [(String, [Camera])] = Camera.typeOrder.compactMap { type in
            let list = state.catalog.cameras
                .filter { $0.type == type && matches(query, Names.cameraBrand($0), Names.cameraModel($0), $0.typeTitle, "\($0.year)") }
                .sorted { (Names.plain ? "" : $0.brand, $0.year, $0.id) < (Names.plain ? "" : $1.brand, $1.year, $1.id) }
            return list.isEmpty ? nil : (list[0].typeTitle, list)
        }
        ScrollViewReader { proxy in
            kitsStrip
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    SearchLine(prompt: Names.plain ? "tipo, anno…" : "marca, modello, anno…", text: $query)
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

    /// I corredi stanno in cima, sempre in vista: da qui si apre il loro foglio.
    private var kitsStrip: some View {
        Button { showKits = true } label: {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text("CORREDI").font(.futura(12, bold: true)).tracking(2).foregroundStyle(Ink.spot)
                    Text(state.kits.isEmpty ? tr("%@ già pronti: macchina, ottica e pellicola scelte insieme", "\(Kits.builtin.count)")
                         : state.kits.count == 1 ? tr("%@ già pronti · 1 tuo", "\(Kits.builtin.count)")
                         : tr("%@ già pronti · %@ tuoi", "\(Kits.builtin.count)", "\(state.kits.count)"))
                        .font(.reading(12)).foregroundStyle(Ink.print)
                        .fixedSize(horizontal: false, vertical: true)
                }
                Spacer(minLength: 0)
                Text("APRI")
                    .font(.futura(11, bold: true)).tracking(1.4).foregroundStyle(Ink.print)
                    .padding(.horizontal, 12).padding(.vertical, 7)
                    .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.4))
                    .fixedSize()
            }
            .padding(.horizontal, 18).padding(.vertical, 9)
            .background(Ink.paperShade.opacity(0.75))
            .overlay(alignment: .bottom) { Rectangle().fill(Ink.print.opacity(0.3)).frame(height: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .paperSheet(isPresented: $showKits) {
            KitsSheet(taken: {
                showKits = false
                state.openBag = nil
            })
            .environmentObject(state)
        }
        #if DEBUG
        .onChange(of: state.debugKitsRequest) { _, _ in showKits = true }
        #endif
    }

    private var empty: some View {
        Text("Nessuna fotocamera con questo nome nel catalogo.")
            .font(.reading(14)).foregroundStyle(Ink.printSoft).padding(18)
    }

    private func row(_ cam: Camera) -> some View {
        let on = cam.id == state.camera.id
        return Button { state.select(camera: cam) } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .top, spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(verbatim: Names.cameraBrand(cam).uppercased())
                                .font(.futura(11, bold: true)).tracking(1.6).foregroundStyle(Ink.spot)
                            Text(String(cam.year)).font(.reading(12)).foregroundStyle(Ink.printSoft)
                        }
                        Text(verbatim: Names.cameraModel(cam) + "\u{00A0}")
                            .font(.name(25)).foregroundStyle(Ink.print)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(spec(cam))
                            .font(.caption(11)).foregroundStyle(Ink.printSoft)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                    CameraGlyph(camera: cam).padding(.top, 2)
                }
                Text(verbatim: Names.shownBlurb(cam.blurb))
                    .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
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
        .renamable("c", cam.id)
        .id(cam.id)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func spec(_ cam: Camera) -> String {
        var parts = [cam.formats.map { Formats.get($0).size }.joined(separator: " / ")]
        if let m = cam.mount {
            parts.append(tr("innesto %@", Names.mount(m)))
        } else if let l = cam.lens.flatMap({ state.catalog.lens($0) }) {
            parts.append(Names.lens(l))
        }
        if let fx = cam.fixedExposure {
            parts.append("esposizione fissa \(Exposure.label(shutter: fx.shutter)) \(Exposure.label(aperture: fx.aperture))")
        } else {
            parts.append("\(Exposure.label(shutter: cam.shutter.fastest))–\(Exposure.label(shutter: cam.shutter.slowest))")
            let canon = cam.brand == "Canon" || cam.brand == "Pentax"
            let names = ["P": "P", "A": canon ? "Av" : "A", "S": canon ? "Tv" : "S", "M": "M"]
            let modes = ["P", "A", "S", "M"].filter { cam.modes.contains($0) }.compactMap { names[$0] }
            parts.append(modes == ["M"] ? "solo manuale" : (modes == ["P"] ? "tutta automatica" : tr("modi %@", modes.joined(separator: " "))))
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
                        .font(.reading(13)).foregroundStyle(Ink.printSoft)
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
            return tr("Ottiche con innesto %@ per la %@.", Names.mount(m), Names.camera(state.camera))
        }
        return tr("La %@ ha l'ottica fissa: non si smonta.", Names.camera(state.camera))
    }

    private func groups(_ lenses: [Lens]) -> [(String, [Lens])] {
        let fmt = state.format
        var wide: [Lens] = [], normal: [Lens] = [], tele: [Lens] = [], zoom: [Lens] = []
        for l in lenses {
            if l.isZoom { zoom.append(l); continue }
            let e = fmt.equivFocal(l.focal)
            if e < 38 { wide.append(l) } else if e <= 70 { normal.append(l) } else { tele.append(l) }
        }
        return [("Grandangolari", wide), ("Normali", normal), ("Teleobiettivi", tele), ("Zoom", zoom)].filter { !$0.1.isEmpty }
    }

    private func row(_ l: Lens) -> some View {
        let on = l.id == state.lens.id
        // in catalogo uno zoom sta sulla focale più corta: sulla scheda si legge tutta la corsa
        let short = Int(state.format.equivFocal(l.focalShort).rounded()), long = Int(state.format.equivFocal(l.focalEnd).rounded())
        let equiv = l.isZoom ? Int((Double(short) * Double(long)).squareRoot().rounded()) : short
        let focalText = l.isZoom ? "\(Exposure.ring(aperture: l.focalShort))–\(Exposure.ring(aperture: l.focalEnd))" : Exposure.ring(aperture: l.focal)
        let variable = l.maxApertureEnd > l.maxApertureShort * 1.02
        let apertureText = variable ? "\(Exposure.ring(aperture: l.maxApertureShort))–\(Exposure.ring(aperture: l.maxApertureEnd))" : Exposure.ring(aperture: l.maxApertureShort)
        return VStack(alignment: .leading, spacing: 5) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(focalText)mm" + "\u{00A0}")
                        .font(.name(27)).foregroundStyle(Ink.print)
                    Text("1:\(apertureText)" + "\u{00A0}")
                        .font(.name(18)).foregroundStyle(Ink.spot)
                    Spacer()
                    Text(String(l.year)).font(.reading(12)).foregroundStyle(Ink.printSoft)
                }
                HStack(alignment: .center, spacing: 10) {
                    VStack(alignment: .leading, spacing: 5) {
                        Text(verbatim: Names.lens(l).unbroken)
                            .font(.title(13)).foregroundStyle(Ink.print)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: [tr("equivale a %@mm", l.isZoom ? "\(short)–\(long)" : "\(short)"), onPhone(l)].joined(separator: " · "))
                            .font(.caption(11)).foregroundStyle(Ink.printSoft)
                            .fixedSize(horizontal: false, vertical: true)
                        // senza lamelle e con una sola apertura il diaframma è fisso; senza lamelle e basta, il numero non è documentato
                        Text(verbatim: [l.blades > 0 ? tr("%@ lamelle", "\(l.blades)") : (l.maxApertureShort >= l.minAperture ? tr("diaframma fisso") : nil),
                                        Lingua.translate(coating(l.coating))].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption(11)).foregroundStyle(Ink.printSoft)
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
                // il campione a tutta apertura, e accanto quello che se ne dice
                HStack(alignment: .top, spacing: 11) {
                    SampleButton(spec: SampleSpec(setup: state.sampleSetup(lens: l, aperture: l.maxAperture)), width: 68) { state.sample(lens: l) }
                        .padding(.top, 2)
                    Text(verbatim: Names.shownBlurb(l.blurb))
                        .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(on ? Ink.paperShade.opacity(0.7) : .clear)
            .overlay(alignment: .topTrailing) {
                if on { Stamp(text: "MONTATA").padding(.trailing, 66).padding(.top, 14) }
            }
            .contentShape(Rectangle())
            .onTapGesture { state.select(lens: l) }
        .renamable("l", l.id)
        .id(l.id)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { state.select(lens: l) }
        .accessibilityAction(named: Text("Guarda il campione")) { state.openSample = state.sample(lens: l) }
    }

    /// A quale zoom del telefono corrisponde l'ottica sul formato in uso: è lo zoom che l'app chiede davvero alla fotocamera.
    private func onPhone(_ l: Lens) -> String {
        let fmt = state.format
        let reaches = state.phone.moduleTans.isEmpty || state.phone.moduleTans.contains {
            !RecipeBuilder.crop(focal: l.focal, format: fmt, portrait: true, source: SourceInfo(width: 3, height: 4, tanHalfLong: $0)).limited
        }
        guard reaches else { return tr("più ampia di quanto veda il telefono") }
        let wide = PhoneZoom.label(factor: PhoneZoom.factor(focal: l.focalShort, format: fmt, mainTan: state.phone.mainTan))
        guard l.isZoom else { return tr("sul telefono %@", wide) }
        let tele = PhoneZoom.label(factor: PhoneZoom.factor(focal: l.focalEnd, format: fmt, mainTan: state.phone.mainTan))
        return tr("sul telefono %@", "\(wide.dropLast())–\(tele)")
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
        .accessibilityLabel(tr("%@ %@ su 5", Lingua.translate(label).lowercased(), "\(n)"))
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
            let list = all.filter { $0.category == cat && matches(query, Names.filmBrand($0), Names.filmName($0), "\($0.iso)", cat.title, $0.process) }
            return list.isEmpty ? nil : (cat, list)
        }
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                    loaded
                    SearchLine(prompt: Names.plain ? "tipo, sensibilità…" : "nome, marca, sensibilità…", text: $query)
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
            Button(tr("Riavvolgi e carica %@", Names.filmName(f))) { state.load(film: f) }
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
                    Text(verbatim: Names.film(state.film)).font(.title(14)).foregroundStyle(Ink.print)
                    Text("\(state.roll.exposed) pose scattate su \(state.roll.frames) · \(Names.filmType(state.camera.filmType))")
                        .font(.reading(12)).foregroundStyle(Ink.printSoft)
                }
            }
            if state.catalog.isSealed(state.camera) {
                Text("Un'usa e getta esce dalla fabbrica già carica e sigillata: la pellicola è questa, e le pose sono \(state.roll.frames).")
                    .font(.reading(12)).foregroundStyle(Ink.print).lineSpacing(2)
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
                            Text(Names.format(f))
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
                    Button("Riavvolgi e passa al \(Names.format(Formats.get(id)))") { state.select(format: id) }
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
        let pick = {
            guard !on else { return }
            if state.roll.exposed > 0 { pending = f } else { state.load(film: f) }
        }
        return HStack(alignment: .top, spacing: 13) {
                VStack(spacing: 8) {
                    FilmLabel(film: f, width: 76)
                        .rotationEffect(.degrees(on ? -3 : 0))
                        .shadow(color: .black.opacity(0.18), radius: 1.5, y: 1)
                    SampleButton(spec: SampleSpec(setup: state.sampleSetup(film: f)), width: 76) { state.sample(film: f) }
                    if on { Stamp(text: "CARICATA").fixedSize().frame(width: 76).padding(.top, 2) }
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: Names.film(f) + "\u{00A0}")
                        .font(.name(20)).foregroundStyle(Ink.print)
                        .fixedSize(horizontal: false, vertical: true)
                    Text("ISO \(f.iso) · \(Names.process(f.process)) · \(f.types.map { Names.filmType($0) }.joined(separator: ", "))")
                        .font(.caption(11)).foregroundStyle(Ink.printSoft)
                        .fixedSize(horizontal: false, vertical: true)
                    if f.discontinued {
                        Text("FUORI PRODUZIONE").font(.futura(9, bold: true)).tracking(1.4).foregroundStyle(Ink.spot)
                    }
                    Text(verbatim: Names.shownBlurb(f.blurb))
                        .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18)
            .padding(.vertical, 12)
            .background(on ? Ink.paperShade.opacity(0.7) : .clear)
            .contentShape(Rectangle())
            .onTapGesture(perform: pick)
        .renamable("f", f.id)
        .id(f.id)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction(.default, pick)
        .accessibilityAction(named: Text("Guarda il campione")) { state.openSample = state.sample(film: f) }
    }
}

// MARK: - Filtri

private struct FiltersPage: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 0, pinnedViews: [.sectionHeaders]) {
                mounted
                ForEach(Filters.groups, id: \.self) { group in
                    let list = Filters.all.filter { $0.group == group }
                    Section {
                        if let note = mismatch(group) {
                            Text(verbatim: note)
                                .font(.reading(12)).foregroundStyle(Ink.printSoft)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.horizontal, 18).padding(.top, 10)
                        }
                        ForEach(list) { f in
                            row(f).id(f.id)
                            Hairline()
                        }
                    } header: {
                        SectionBar(title: group, note: "\(list.count)")
                    }
                }
            }
            .padding(.bottom, 30)
        }
        #if DEBUG
        .onAppear { if let a = state.debugNoteAnchor { proxy.scrollTo(a, anchor: .center) } }
        #endif
        }
    }

    /// I filtri di un gruppo nati per l'altro tipo di pellicola: i campioni sono giusti, ma va detto perché sono così.
    private func mismatch(_ group: String) -> String? {
        let mono = state.film.look.kind == .bw
        if group == "Bianco e nero", !mono { return tr("Nati per il bianco e nero: sulla pellicola a colori che hai in macchina danno una dominante.") }
        if group == "Conversione colore", mono { return tr("Nati per il colore: sul bianco e nero che hai in macchina cambiano poco o niente.") }
        return nil
    }

    private var mounted: some View {
        VStack(alignment: .leading, spacing: 6) {
            if state.filters.isEmpty {
                Text("Nessun filtro avvitato sull'ottica. Se ne possono impilare fino a tre: sui grandangoli, però, cominciano a entrare nell'inquadratura.")
                    .font(.reading(13)).foregroundStyle(Ink.printSoft)
            } else {
                HStack(spacing: 10) {
                    FilterGlass(filters: state.filters, size: 38)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("SULL'OTTICA").font(.futura(10, bold: true)).tracking(1.6).foregroundStyle(Ink.spot)
                        Text(state.filters.map(\.name).joined(separator: " + "))
                            .font(.title(13)).foregroundStyle(Ink.print)
                            .fixedSize(horizontal: false, vertical: true)
                        if state.filterStops > 0.05 {
                            Text("tolgono \(stops(state.filterStops)): l'esposimetro ne tiene già conto")
                                .font(.reading(12)).foregroundStyle(Ink.printSoft)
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
        return HStack(alignment: .top, spacing: 13) {
                VStack(spacing: 8) {
                    FilterGlass(filters: [f], size: 42)
                    SampleButton(spec: SampleSpec(setup: state.sampleSetup(filters: [f])), width: 66) { state.sample(filter: f) }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(f.name).font(.title(15)).foregroundStyle(Ink.print)
                    Text(f.stops > 0.05 ? "toglie \(stops(f.stops))" : "non toglie luce")
                        .font(.caption(11)).foregroundStyle(Ink.printSoft)
                    Text(f.blurb)
                        .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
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
            .onTapGesture { state.toggle(filter: f.id) }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
        .accessibilityAction { state.toggle(filter: f.id) }
        .accessibilityAction(named: Text("Guarda il campione")) { state.openSample = state.sample(filter: f) }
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
        VStack(spacing: 0) {
        proof
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("SCHEDA DI SVILUPPO" + "\u{00A0}").font(.poster(24)).foregroundStyle(Ink.print)
                    Text(tr("%@ nella %@ — %@ pose scattate", Names.film(film), Names.camera(state.camera), "\(state.roll.exposed)"))
                        .font(.reading(12)).foregroundStyle(Ink.printSoft)
                    Text(state.deferred ? "Le scelte valgono per tutto il rullino: lo sviluppi alla fine, tutto insieme."
                                        : "Le scelte valgono per gli scatti che farai da qui in avanti.")
                        .font(.reading(12)).foregroundStyle(Ink.printSoft)
                }
                .padding(.horizontal, 18).padding(.vertical, 14)

                if state.latentCount > 0, state.roll.isFinished || state.rollProgress[state.roll.id] != nil {
                    developNow
                }

                SectionBar(title: "1 · Esposizione", note: film.category == .instant ? "chiaro / scuro" : "ghiera ASA")
                asaBlock(film)

                if options.isEmpty {
                    SectionBar(title: "2 · Sviluppo")
                    Text(film.category == .instant
                         ? "Le pellicole istantanee si sviluppano da sole in mano: qui non c'è niente da decidere."
                         : "Questa pellicola aveva un trattamento tutto suo, che nessun laboratorio fa più: la sviluppiamo come si faceva allora.")
                        .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
                        .padding(18)
                } else {
                    SectionBar(title: "2 · Bagno", note: developer.map { "\(Names.developer($0)) \(Lingua.translate($0.dilution))" } ?? "")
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
                    .font(.reading(11)).foregroundStyle(Ink.printSoft)
                    .padding(.horizontal, 18).padding(.bottom, 30)
            }
        }
        }
    }

    /// Il provino della scheda: resta in vista mentre si sceglie, e cambia a ogni scelta.
    private var proof: some View {
        let standard = state.sheetIsStandard
        let a = state.format.aspect
        let width: CGFloat = a < 1.2 ? 56 : 84
        // accanto alla tavola intera, il particolare: è lì che si vedono grana e contrasto
        let house = TestCard.window(.house, aspect: a)
        func pair(_ setup: ShotSetup, _ title: String, marked: Bool, subject: @escaping () -> SampleSubject) -> some View {
            VStack(spacing: 4) {
                HStack(alignment: .center, spacing: 4) {
                    SampleButton(spec: SampleSpec(setup: setup), width: width, subject: subject)
                    SampleSwatch(spec: SampleSpec(setup: setup, long: 168, window: house), width: 56)
                }
                Text(title).font(.futura(8, bold: true)).tracking(1.2).foregroundStyle(marked ? Ink.spot : Ink.printSoft)
                    .lineLimit(1)
            }
            .fixedSize()
        }
        return HStack(alignment: .bottom, spacing: 14) {
            pair(state.sampleSetup(), "DI NORMA", marked: false) { state.sample(film: state.film) }
            pair(state.sheetSetup, "QUESTA SCHEDA", marked: !standard) { state.sampleOfSheet() }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).padding(.vertical, 9)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Ink.paperShade.opacity(0.75))
        .overlay(alignment: .bottom) { Rectangle().fill(Ink.print.opacity(0.55)).frame(height: 1) }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Guarda il campione")) { state.openSample = state.sampleOfSheet() }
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
            note += "\n\nLa \(Names.cameraModel(state.camera)) non ha regolazioni: scatta sempre con lo stesso tempo e lo stesso diaframma, qualunque numero tu metta qui. Cambiarlo serve solo a decidere lo sviluppo."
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
                        Text("torna a \(film.iso)").font(.reading(12)).underline().foregroundStyle(Ink.spot)
                    }
                    .buttonStyle(.plain)
                }
            }
            Text(note).font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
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
                        Text(verbatim: Names.developer(d)).font(.title(15)).foregroundStyle(Ink.print)
                        Text(d.dilution).font(.caption(11)).foregroundStyle(Ink.printSoft)
                        Spacer(minLength: 0)
                        Text(Names.developerMaker(d)).font(.typed(10)).foregroundStyle(Ink.printSoft).lineLimit(1)
                    }
                    if !native, !outcome.isEmpty {
                        Text(outcome).font(.reading(12, bold: true)).foregroundStyle(Ink.spot).lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Text(verbatim: Names.shownBlurb(d.blurb)).font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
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
                .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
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

    /// Il rullino è finito e aspetta: lo si sviluppa con le scelte di questa scheda.
    private var developNow: some View {
        let progress = state.rollProgress[state.roll.id]
        return VStack(alignment: .leading, spacing: 8) {
            Button { state.developRoll(state.roll.id, shown: true) } label: {
                Text(progress.map { tr("IN SVILUPPO · %@%%", "\(Int(($0 * 100).rounded()))") } ?? tr("SVILUPPA IL RULLINO"))
                    .font(.futura(13, bold: true)).tracking(2).foregroundStyle(Ink.paper)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(progress == nil ? Ink.spot : Ink.printSoft)
            }
            .buttonStyle(.plain)
            .disabled(progress != nil)
            Text(state.settings.lab
                 ? tr("Il rullino è finito: %@ pose aspettano. Scegli qui sotto come svilupparlo, poi portalo al laboratorio: lo riconsegna %@.", "\(state.latentCount)", state.settings.labWait.promise())
                 : tr("Il rullino è finito: %@ pose aspettano. Scegli qui sotto come svilupparlo, poi premi.", "\(state.latentCount)"))
                .font(.reading(12)).foregroundStyle(Ink.print).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18).padding(.bottom, 14)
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
                .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(18)
    }

    private func choice(_ title: String, _ detail: String, on: Bool, round: Bool = true, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(alignment: .top, spacing: 11) {
                Tick(on: on, round: round).padding(.top, 3)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.title(14)).foregroundStyle(Ink.print)
                    Text(detail).font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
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
    @State private var confirmDiscard = false
    @State private var importing = false
    @State private var exporting = false
    @State private var restoring = false
    @State private var report: SharedFile?
    @State private var pickingSound = false
    @State private var soundSlot = SoundSlot.shot
    /// Le spiegazioni lunghe stanno piegate sotto il loro interruttore: si aprono a richiesta.
    @State private var unfolded = Set<String>()

    var body: some View {
      ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                index(proxy)
                SectionBar(title: "Mirino").id("mirino")
                toggle("Anteprima della pellicola", "Nel mirino vedi già colori e grana del rullino. Spenta, il risultato lo scopri dopo.", \.filmPreview)
                toggle("Mirino specchiato", "Pozzetti e vetri smerigliati mostrano l'immagine ribaltata, come dal vero.", \.mirrorFinder)
                toggle("Macchina in orizzontale", "Girando il telefono, i comandi si dispongono attorno al mirino largo. Spento, gira soltanto la fotografia.", \.wideBody)

                SectionBar(title: "Come una volta", note: "per chi vuole fare tutto a mano").id("unavolta")
                toggle("Fuoco a mano", "Sulle macchine senza autofocus il fuoco lo metti tu, con la ghiera delle distanze. Se sbagli, la fotografia viene sfocata.",
                       more: "Nelle reflex guardi lo stigmometro al centro del mirino: quando le due metà dell'immagine combaciano, sei a fuoco. Nelle macchine a telemetro fai coincidere le due immagini nel riquadro; su pozzetti e banchi ottici guardi quando il vetro smerigliato è nitido. Nelle macchine a stima scegli la distanza a occhio. Il tratto colorato sopra i numeri è la profondità di campo: le distanze lì sotto vengono nitide. Messo il fuoco puoi spostare l'inquadratura: resta dov'era.", \.manualFocus)
                toggle("Tempi veri", "Il telefono espone davvero per il tempo che scegli: a 1/15 chi si muove viene mosso, a 1/1000 resta fermo.",
                       more: "La luce la pareggia la sensibilità del sensore; se il tempo è troppo lungo o troppo breve per la luce che c'è, il telefono si ferma al più vicino che regge. Vale sotto il secondo e senza flash: dal secondo in su il mosso c'è già. Lo scatto parte un attimo dopo.", \.trueShutter)

                SectionBar(title: "Meccanica").id("meccanica")
                if state.phone.controlsSupported {
                    toggle("Ghiere sul Controllo fotocamera", "Il tasto Controllo fotocamera dell'iPhone gira le ghiere della macchina. Premuto a fondo scatta, come sempre.",
                           more: "Sfioralo per aprire una ghiera, sfioralo due volte per sceglierne un'altra, scorri col dito per girarla. Sono le stesse che vedi sotto il mirino: diaframma, tempi, correzione, focale, distanza.", \.controlRings)
                }
                toggle("Leva di carica", "Sulle macchine senza motore la pellicola si fa avanzare a mano dopo ogni scatto: trascina la leva, o toccala.", \.manualWind)
                toggle("Automatismi su ogni macchina", "Programma e priorità anche sulle macchine nate solo manuali. Spento, ognuna ha i modi che aveva davvero.", \.allModes)
                toggle("Sfocato dell'ottica", "Lo sfondo si sfoca come con quell'ottica a quel diaframma: molto a tutta apertura, niente a f/11.",
                       more: "Conta anche il formato: più è grande, più sfoca. Il telefono deve riconoscere il soggetto, e non sempre ci azzecca.", \.lensBlur)
                if state.phone.canMeasureDepth, state.settings.lensBlur {
                    toggle("Distanze misurate", "Il LiDAR di questo iPhone misura le distanze: lo sfocato cresce davanti e dietro il piano a fuoco, come dal vero.",
                           more: "Il fuoco sta sul soggetto, oppure dove tocchi il mirino. Oltre i cinque metri circa il LiDAR non arriva più. Spento, si torna al solo riconoscimento del soggetto.", \.measuredBlur)
                }
                toggle("Latitudine di posa", "Sottoesponendo tornano le nuvole e i riflessi; un negativo sovraesposto regge come reggeva davvero.",
                       more: "La pellicola riceve anche la luce che il telefono di solito schiaccia sotto il bianco. Se uno scatto non porta con sé quella luce, si sviluppa come sempre. I negativi occupano un po' di più.", \.latitude)
                    .id("latitudine")
                toggle("Infiltrazioni di luce", "Le fotocamere dalla tenuta incerta ogni tanto bruciano un bordo del fotogramma.", \.lightLeaks)
                toggle("Rumori della meccanica", "Otturatore, specchio, leva e ghiere si fanno sentire, ogni macchina con la sua voce. In silenzioso tacciono.", \.sounds)
                    .id("rumori")
                if state.settings.sounds { ownSounds }
                toggle("Vibrazioni", "Un colpetto sotto le dita a ogni scatto e a ogni tacca delle ghiere.", \.haptics)
                toggle("I gesti della pellicola", "Cambiando rullino e sviluppando si vedono i gesti di una volta: riavvolgere, caricare, la tank. Un tocco li salta.",
                       more: "Durano un paio di secondi. Con «Riduci movimento» acceso nelle impostazioni del telefono non compaiono.", \.rites)
                    .id("gesti")

                SectionBar(title: "Sviluppo").id("sviluppo")
                toggle("Sviluppa solo a rullino finito", "Le pose si sviluppano tutte insieme a fine rullino, col bagno che scegli allora. Spento, ogni fotografia è pronta subito.", \.developWhenFinished)
                toggle("Attesa del laboratorio", "Il rullino finito va al laboratorio e le fotografie tornano dopo un po', con un avviso. Spento, le hai subito.", \.lab)
                if state.settings.lab { labWait }
                toggle("Conserva i negativi", "Ogni posa resta in archivio com'è uscita dall'ottica: così la puoi ristampare più chiara, più scura, su un'altra carta.", \.keepNegatives)
                negatives

                SectionBar(title: "Stampa").id("stampa")
                toggle("Datario", "Stampa la data in cifre arancioni sulle fotocamere che hanno il dorso datario.", \.dateStamp)
                ForEach(BorderStyle.allCases) { b in
                    Button { state.settings.border = b } label: {
                        HStack(alignment: .top, spacing: 11) {
                            Tick(on: state.settings.border == b, round: true).padding(.top, 3)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(b.title).font(.title(14)).foregroundStyle(Ink.print)
                                Text(borderNote(b)).font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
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

                if LockScreen.available {
                    SectionBar(title: "Fuori dall'app").id("blocco")
                    outside("La macchina a telefono bloccato", "Tieni premuto sulla schermata di blocco, tocca Personalizza e metti «Rullino» al posto di uno dei due comandi in basso. Le pose scattate da lì si sviluppano quando riapri l'app.")
                    outside("Altri modi di aprirla", "Lo stesso comando c'è per il Centro di Controllo e per il tasto Azione; Rullino si può scegliere anche nelle impostazioni del Controllo fotocamera.")
                    outside("Il contapose sulla Home", "Tieni premuto sulla Home, tocca Modifica e poi Aggiungi widget: cerca Rullino. Lo stesso widget c'è per la schermata di blocco.")
                    outside("Il tagliando del laboratorio", "Se l'attesa del laboratorio è di dieci minuti o di un'ora, finché il rullino è via il tagliando con l'ora del ritiro resta sulla schermata di blocco.")
                }

                SectionBar(title: "Archivio").id("archivio")
                toggle("Copia su iCloud", "Fotografie e negativi vengono copiati nella cartella dell'app su iCloud Drive. È una copia in più: dal telefono non toglie niente.", \.cloudBackup)
                cloud
                toggle("Copia in Foto", "Ogni fotografia sviluppata finisce anche nella libreria del telefono.", \.saveToPhotos)

                SectionBar(title: "Nomi").id("nomi")
                if Names.forced {
                    Text("In questa versione il corredo è descritto per quello che è: tipo di macchina, anno, focale, sensibilità. Tieni premuto su una scheda per darle il nome che vuoi, oppure importa un file di nomi.")
                        .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(18)
                } else {
                    toggle("Nomi descrittivi", "Il corredo si mostra senza marche: tipo di macchina, anno, focale, sensibilità. Tenendo premuto su una scheda le dai il nome che vuoi.", \.plainNames)
                }
                if Names.plain { names }

                Button {
                    state.openBag = nil
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { state.showGuide = true }
                } label: {
                    outlined("RILEGGI IL LIBRETTO D'ISTRUZIONI")
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 18).padding(.vertical, 14)

                SectionBar(title: "Diagnostica").id("diagnostica")
                VStack(alignment: .leading, spacing: 12) {
                    Text("Se qualcosa non torna, qui si prepara un rapporto: telefono, corredo montato, numeri della fotocamera, ultimi fatti dell'app. Niente fotografie, posizioni o nomi. Resta sul telefono: decidi tu se mandarlo, e a chi.")
                        .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    Button {
                        if let url = Diagnostica.file(state) { report = SharedFile(url: url) }
                    } label: {
                        outlined("PREPARA UN RAPPORTO")
                    }
                    .buttonStyle(.plain)
                }
                .padding(18)

                SectionBar(title: "Onestà")
                Text("Rullino imita la resa di pellicole, ottiche e bagni con modelli messi a punto a occhio, non con misure di laboratorio: è un omaggio, non una perizia. Lo sfocato è ricostruito, e così i rumori: se hai la macchina vera, puoi metterci i suoi.")
                    .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(3)
                    .padding(18)

                SectionBar(title: "Gratis")
                Text("Rullino Fotografico è gratuita, tutta e per sempre: niente acquisti, niente abbonamenti, niente pubblicità, niente raccolta di dati.")
                    .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(3)
                    .padding(18)

                SectionBar(title: "Marchi")
                Text("I nomi di fotocamere, ottiche, pellicole, filtri e prodotti chimici sono marchi dei rispettivi proprietari. Qui servono soltanto a dire quale attrezzatura l'app prova a imitare.\n\nRullino Fotografico è un progetto indipendente: non è affiliato a quei produttori, non è approvato né sponsorizzato da loro e non ne usa i loghi.")
                    .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(3)
                    .padding(18)
                Text("\(state.catalog.cameras.count) fotocamere · \(state.catalog.lenses.count) ottiche · \(Films.all.count) pellicole · \(Filters.all.count) filtri · \(Developers.all.count) bagni")
                    .font(.futura(10, bold: true)).tracking(1).foregroundStyle(Ink.printSoft)
                    .padding(.horizontal, 18).padding(.bottom, 30)
            }
        }
        #if DEBUG
        .onAppear {
            if let open = state.debugNoteOpen { unfolded.insert(open) }
            if let a = state.debugNoteAnchor { proxy.scrollTo(a, anchor: .top) }
        }
        #endif
      }
        .confirmationDialog("Buttare i negativi già stampati?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Butta i negativi", role: .destructive) { state.library.discardDevelopedNegatives() }
            Button("Annulla", role: .cancel) {}
        } message: {
            Text("Le fotografie restano. Non potrai più ristamparle con un'altra carta o un altro viraggio.")
        }
        .fileImporter(isPresented: $importing, allowedContentTypes: [.json]) { result in
            guard let url = try? result.get() else { return }
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let n = (try? Data(contentsOf: url)).map { Names.importing($0) } ?? 0
            state.namesChanged()
            state.notice = n > 0 ? tr("%@ nomi importati.", "\(n)") : tr("In quel file non ho trovato nomi da importare.")
        }
        .fileExporter(isPresented: $exporting, document: NamesFile(data: Names.exporting()), contentType: .json, defaultFilename: "nomi-rullino") { _ in }
        .sheet(item: $report) { ActivityView(url: $0.url) }
    }

    private func outlined(_ text: String) -> some View {
        Text(text)
            .font(.futura(11, bold: true)).tracking(1.4).foregroundStyle(Ink.print)
            .padding(.horizontal, 12).padding(.vertical, 8)
            .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.4))
            .fixedSize(horizontal: false, vertical: true)
            .reach(7)
    }

    /// Quanto tiene il rullino il laboratorio.
    private var labWait: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 0) {
                ForEach(LabWait.allCases) { w in
                    let on = state.settings.labWait == w
                    Button { state.settings.labWait = w } label: {
                        Text(w.title)
                            .font(.futura(12, bold: true))
                            .foregroundStyle(on ? Ink.paper : Ink.print)
                            .frame(maxWidth: .infinity)
                            .frame(height: 34)
                            .background(on ? Ink.print : .clear)
                            .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 0.7))
                            .reach(5)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            }
            Text("Le istantanee non passano dal laboratorio: si sviluppano in mano.")
                .font(.reading(12)).foregroundStyle(Ink.printSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18).padding(.top, 4).padding(.bottom, 12)
        .overlay(alignment: .bottom) { Hairline() }
    }

    /// I rumori della macchina vera, per chi ce l'ha e l'ha registrata.
    private var ownSounds: some View {
        VStack(alignment: .leading, spacing: 11) {
            Text(tr("Hai la %@ vera? Importa una registrazione del suo scatto e della sua carica, per esempio un memo vocale salvato in File: qui suonerà con la sua voce. Resta sul telefono.", Names.camera(state.camera)))
                .font(.reading(12)).foregroundStyle(Ink.printSoft).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            ForEach(SoundSlot.allCases) { slot in
                let has = state.ownSounds.contains(slot)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(slot.title).font(.title(13)).foregroundStyle(Ink.print)
                        Text(has ? "registrazione tua" : "di fabbrica").font(.reading(12)).foregroundStyle(has ? Ink.spot : Ink.printSoft)
                    }
                    HStack(spacing: 8) {
                        Button { state.hearSound(slot) } label: { outlined("ASCOLTA") }.buttonStyle(.plain)
                        Button {
                            soundSlot = slot
                            pickingSound = true
                        } label: { outlined(has ? "CAMBIA" : "IMPORTA") }.buttonStyle(.plain)
                        if has { Button { state.removeSound(slot) } label: { outlined("TOGLI") }.buttonStyle(.plain) }
                    }
                }
                .accessibilityElement(children: .contain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.top, 2).padding(.bottom, 13)
        .overlay(alignment: .bottom) { Hairline() }
        .fileImporter(isPresented: $pickingSound, allowedContentTypes: [.audio]) { result in
            guard let url = try? result.get() else { return }
            if let why = state.importSound(url, as: soundSlot) {
                state.notice = why
            } else {
                state.notice = tr("La %@ adesso ha la sua voce.", Names.camera(state.camera))
                state.hearSound(soundSlot)
            }
        }
    }

    /// Lo spazio che occupano i negativi già stampati, e come liberarlo.
    @ViewBuilder private var negatives: some View {
        let bytes = state.library.developedNegativeBytes
        if bytes > 0 {
            HStack(alignment: .center, spacing: 12) {
                Text(tr("I negativi già stampati occupano %@.", ByteCountFormatter.string(fromByteCount: Int64(bytes), countStyle: .file)))
                    .font(.reading(12)).foregroundStyle(Ink.printSoft)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button { confirmDiscard = true } label: { outlined("LIBERA SPAZIO") }
                    .buttonStyle(.plain)
            }
            .padding(.horizontal, 18).padding(.vertical, 10)
            Hairline()
        }
    }

    /// Come sta la copia su iCloud.
    @ViewBuilder private var cloud: some View {
        if state.settings.cloudBackup {
            CloudStatus(backup: state.backup, restoring: $restoring)
            Hairline()
        }
    }

    private var names: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Button { importing = true } label: { outlined("IMPORTA NOMI") }.buttonStyle(.plain)
                Button { exporting = true } label: { outlined("ESPORTA") }.buttonStyle(.plain)
                if !Names.custom.isEmpty {
                    Button {
                        Names.clearCustom()
                        state.namesChanged()
                    } label: { outlined("AZZERA") }.buttonStyle(.plain)
                }
            }
            Text("Un file di nomi è un elenco che puoi scrivere o farti passare: l'app lo legge e chiama ogni pezzo come c'è scritto lì.")
                .font(.reading(12)).foregroundStyle(Ink.printSoft).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 18).padding(.vertical, 12)
    }

    private func borderNote(_ b: BorderStyle) -> String {
        switch b {
        case .none: return "Solo l'immagine, a vivo."
        case .white: return "Il margine bianco delle stampe da laboratorio."
        case .film: return "Il pezzo di pellicola attorno al fotogramma: perforazioni, scritte di bordo, numero della posa."
        }
    }

    /// L'indice in cima alle Note: una fila di linguette che porta alla sezione.
    private func index(_ proxy: ScrollViewProxy) -> some View {
        var entries: [(String, String)] = [("mirino", "Mirino"), ("unavolta", "Come una volta"), ("meccanica", "Meccanica"),
                                           ("sviluppo", "Sviluppo"), ("stampa", "Stampa")]
        if LockScreen.available { entries.append(("blocco", "Fuori dall'app")) }
        entries += [("archivio", "Archivio"), ("nomi", "Nomi"), ("diagnostica", "Diagnostica")]
        return ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 7) {
                ForEach(entries, id: \.0) { entry in
                    Button {
                        withAnimation(.easeInOut(duration: 0.3)) { proxy.scrollTo(entry.0, anchor: .top) }
                    } label: {
                        // scritta come sulla fascia della sezione, così in inglese dicono la stessa parola
                        Text(entry.1.uppercased())
                            .font(.futura(10, bold: true)).tracking(1.2).foregroundStyle(Ink.print)
                            .padding(.horizontal, 10).frame(height: 30)
                            .overlay(Rectangle().strokeBorder(Ink.print.opacity(0.55), lineWidth: 0.9))
                            .frame(height: 44)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityHint("Porta a questa sezione")
                }
            }
            .padding(.horizontal, 18)
        }
        .padding(.vertical, 3)
    }

    /// Una cosa che si fa fuori dall'app: che cos'è, e come ci si arriva.
    private func outside(_ title: String, _ steps: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.title(14)).foregroundStyle(Ink.print)
                Text(steps).font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18).padding(.vertical, 10)
            .accessibilityElement(children: .combine)
            Hairline()
        }
    }

    private func toggle(_ title: String, _ detail: String, more: String? = nil, _ key: WritableKeyPath<Settings, Bool>) -> some View {
        let on = state.settings[keyPath: key]
        let open = unfolded.contains(title)
        return VStack(alignment: .leading, spacing: 0) {
            Button { state.settings[keyPath: key].toggle() } label: {
                HStack(alignment: .top, spacing: 11) {
                    Tick(on: on).padding(.top, 3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(title).font(.title(14)).foregroundStyle(Ink.print)
                        Text(detail).font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, more == nil ? 10 : 2)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(on ? .isSelected : [])
            if let more {
                // la spiegazione lunga non accende e non spegne niente: si apre e si richiude
                Button {
                    withAnimation(.easeOut(duration: 0.18)) {
                        if open { unfolded.remove(title) } else { unfolded.insert(title) }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(open ? "CHIUDI LA SPIEGAZIONE" : "COME FUNZIONA")
                            .font(.futura(9.5, bold: true)).tracking(1.3)
                        Triangle().frame(width: 7, height: 5).rotationEffect(.degrees(open ? 0 : 180))
                        Spacer(minLength: 0)
                    }
                    .foregroundStyle(Ink.printSoft)
                    .padding(.leading, Self.textInset).padding(.trailing, 18)
                    .frame(height: 36)
                    .reach(4)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(open ? tr("Chiudi la spiegazione di %@", Lingua.translate(title)) : tr("Come funziona %@", Lingua.translate(title)))
                if open {
                    Text(more).font(.reading(12.5)).foregroundStyle(Ink.print.opacity(0.82)).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.leading, Self.textInset).padding(.trailing, 18).padding(.bottom, 12)
                        .transition(.opacity)
                }
            }
            Hairline()
        }
    }

    /// Dove comincia il testo di un interruttore: dopo il margine, la casella e il suo spazio.
    private static let textInset: CGFloat = 18 + Tick.side + 11
}

/// Lo stato della copia su iCloud, e il ripristino.
private struct CloudStatus: View {
    @EnvironmentObject private var state: AppState
    @ObservedObject var backup: CloudBackup
    @Binding var restoring: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(line)
                .font(.reading(12)).foregroundStyle(backup.status == .unavailable ? Ink.spot : Ink.printSoft).lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            if backup.waiting > 0 {
                Button {
                    restoring = true
                    Task {
                        let n = await backup.restore()
                        restoring = false
                        state.notice = n > 0 ? tr("%@ fotografie tornate dal backup.", "\(n)") : tr("Nel backup non c'era niente che qui mancasse.")
                    }
                } label: {
                    Text(restoring ? tr("LE STO RIPORTANDO…") : tr("RIPORTA QUI %@ FOTOGRAFIE", "\(backup.waiting)"))
                        .font(.futura(11, bold: true)).tracking(1.4).foregroundStyle(Ink.paper)
                        .padding(.horizontal, 12).padding(.vertical, 9)
                        .background(restoring ? Ink.printSoft : Ink.spot)
                }
                .buttonStyle(.plain)
                .disabled(restoring)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 18).padding(.vertical, 10)
    }

    private var line: String {
        switch backup.status {
        case .off: return ""
        case .unavailable: return tr("iCloud non è disponibile: controlla in Impostazioni di aver fatto l'accesso e che iCloud Drive sia acceso. Finché non lo è, le fotografie restano solo sul telefono.")
        case .idle: return tr("Copia su iCloud accesa.")
        case .working: return tr("Sto copiando su iCloud…")
        case .done(let date): return tr("Ultima copia: %@.", date.formatted(Date.FormatStyle(date: .abbreviated, time: .shortened, locale: Lingua.locale)))
        case .failed(let why): return tr("L'ultima copia non è riuscita: %@", why)
        }
    }
}
