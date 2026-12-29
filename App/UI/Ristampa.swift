import SwiftUI

// MARK: - Il lavoro sul banco

/// Il banco di ristampa: il negativo sotto l'ingranditore, il foglio sul marginatore, e quello che gli si fa.
/// Tiene le scelte e rifà il provino ogni volta che ne cambia una.
@MainActor
final class PrintBench: ObservableObject {
    enum Tab: String, CaseIterable, Identifiable {
        case paper, crop, masks
        var id: String { rawValue }
        var title: String {
            switch self {
            case .paper: return "CARTA"
            case .crop: return "RITAGLIO"
            case .masks: return "MASCHERE"
            }
        }
    }

    /// I fogli di carta di una volta, in centimetri.
    enum PaperSize: String, CaseIterable, Identifiable {
        case whole, s10x15, s13x18, s18x24, s24x30, square
        var id: String { rawValue }
        var label: String {
            switch self {
            case .whole: return "TUTTO"
            case .s10x15: return "10×15"
            case .s13x18: return "13×18"
            case .s18x24: return "18×24"
            case .s24x30: return "24×30"
            case .square: return "1:1"
            }
        }
        /// Lato corto / lato lungo. Vuoto = le proporzioni del negativo.
        var ratio: Double? {
            switch self {
            case .whole: return nil
            case .s10x15: return 10.0 / 15
            case .s13x18: return 13.0 / 18
            case .s18x24: return 18.0 / 24
            case .s24x30: return 24.0 / 30
            case .square: return 1
            }
        }
        var note: String {
            switch self {
            case .whole: return "le proporzioni del negativo"
            case .square: return "foglio quadrato"
            default: return label + " cm"
            }
        }
    }

    enum Brush: Int, CaseIterable, Identifiable {
        case small, medium, large
        var id: Int { rawValue }
        var title: String {
            switch self {
            case .small: return "PICCOLA"
            case .medium: return "MEDIA"
            case .large: return "GRANDE"
            }
        }
        /// Raggio, in frazioni del lato corto di quello che si vede sul marginatore.
        var fraction: Double {
            switch self {
            case .small: return 0.09
            case .medium: return 0.17
            case .large: return 0.30
            }
        }
    }

    let shot: Shot
    let negative: Negative?
    /// Larghezza / altezza del fotogramma, dritto davanti a chi guarda.
    let frameAspect: Double
    let monochrome: Bool
    let instant: Bool

    @Published var tab: Tab = .paper
    @Published var grade: Int { didSet { if grade != oldValue { refresh() } } }
    @Published var toning: Toning { didSet { if toning != oldValue { refresh() } } }
    @Published var stops: Double { didSet { if stops != oldValue { refresh() } } }
    @Published var border: BorderStyle
    @Published private(set) var size: PaperSize
    /// Il foglio è messo di traverso rispetto al negativo.
    @Published private(set) var turned: Bool
    @Published private(set) var enlargement: Double
    @Published private(set) var centre: CGPoint
    @Published private(set) var mask: PrintMask
    @Published var tool: MaskStroke.Tool = .dodge
    @Published var brush: Brush = .medium
    /// Il provino: tutto il fotogramma, con la carta e le mascherature del momento.
    @Published private(set) var proof: UIImage?
    @Published private(set) var printing = false

    private unowned let state: AppState
    private var image: CGImage?
    private var loading = false
    private var rendering = false
    private var stale = false
    private var stroke: MaskStroke?
    private var history: [PrintMask] = []

    init(shot: Shot, state: AppState) {
        self.shot = shot
        self.state = state
        let film = Films.get(shot.filmID)
        let development = shot.development ?? Development()
        monochrome = film.map { $0.look.kind == .bw || Developers.resolve(development, film: $0)?.family == .bw } ?? false
        let isInstant = film?.category == .instant
        instant = isInstant
        let n = shot.negativeID.flatMap { state.library.negative($0) }
        negative = n
        var aspect = shot.frameIsTall ? 2.0 / 3 : 1.5
        if let g = n?.geometry, g.outW > 0, g.outH > 0 {
            let sideways = g.rotation == 90 || g.rotation == 270
            aspect = sideways ? Double(g.outH) / Double(g.outW) : Double(g.outW) / Double(g.outH)
        }
        frameAspect = aspect
        grade = shot.development?.paperGrade ?? 2
        toning = shot.development?.toning ?? Toning.none
        stops = shot.printStops ?? 0
        border = shot.border ?? BorderStyle.none
        mask = shot.mask.flatMap { $0.isValid ? $0 : nil } ?? PrintMask(aspect: aspect)
        let read = Self.read(isInstant ? nil : shot.crop, frame: aspect)
        size = read.size
        turned = read.turned
        enlargement = read.enlargement
        centre = read.centre
        // finché il provino non è pronto si guarda la stampa che c'è
        proof = isInstant ? nil : state.library.thumbnail(shot)
    }

    // MARK: Ritaglio

    static func paperAspect(_ size: PaperSize, turned: Bool, frame: Double) -> Double {
        guard let r = size.ratio else { return frame }
        let wide = (frame >= 1) != turned
        return wide ? 1 / r : r
    }

    /// Da un ritaglio già fatto, il foglio e l'ingrandimento che lo danno.
    static func read(_ crop: PrintCrop?, frame: Double) -> (size: PaperSize, turned: Bool, enlargement: Double, centre: CGPoint) {
        guard let crop, !crop.isFull else { return (.whole, false, 1, CGPoint(x: 0.5, y: 0.5)) }
        let aspect = crop.aspect(frame: frame)
        let c = CGPoint(x: crop.centre.x, y: crop.centre.y)
        for size in PaperSize.allCases {
            for turned in [false, true] {
                let a = paperAspect(size, turned: turned, frame: frame)
                guard abs(log(a / aspect)) < 0.025 else { continue }
                let whole = PrintCrop.fitted(aspect: a, frame: frame)
                let e = max(whole.w, whole.h) / max(crop.w, crop.h, 1e-6)
                return (size, turned, min(max(e, 1), PrintCrop.maxEnlargement), c)
            }
        }
        return (.whole, false, min(max(crop.enlargement, 1), PrintCrop.maxEnlargement), c)
    }

    /// La parte del negativo che finisce sul foglio.
    var crop: PrintCrop {
        if instant || (size == .whole && enlargement <= 1.001) { return .full }
        return PrintCrop.fitted(aspect: Self.paperAspect(size, turned: turned, frame: frameAspect), frame: frameAspect,
                                enlargement: enlargement, centre: (Double(centre.x), Double(centre.y)))
    }

    var isCropped: Bool { !crop.isFull }

    /// Il foglio si può mettere di traverso solo se non è quadrato né fatto come il negativo.
    var canTurn: Bool { size.ratio != nil && size != .square }

    private func settle() {
        // il centro resta dove il ritaglio è davvero finito, così trascinando non si accumula corsa a vuoto
        let c = crop
        if !c.isFull { centre = CGPoint(x: c.centre.x, y: c.centre.y) }
    }

    func choose(_ new: PaperSize) {
        size = new
        if !canTurn { turned = false }
        if new == .whole { enlargement = 1; centre = CGPoint(x: 0.5, y: 0.5) }
        settle()
    }

    func turnSheet() {
        guard canTurn else { return }
        turned.toggle()
        settle()
    }

    func setEnlargement(_ e: Double) {
        guard !instant else { return }
        enlargement = min(max(e, 1), PrintCrop.maxEnlargement)
        settle()
    }

    /// Un gradino in su o in giù sulla colonna dell'ingranditore.
    func step(_ direction: Int) {
        setEnlargement(((enlargement + 0.1 * Double(direction)) * 10).rounded() / 10)
    }

    /// Il ritaglio si sposta di tanto (frazioni del fotogramma).
    func move(dx: Double, dy: Double) {
        guard isCropped else { return }
        centre = CGPoint(x: Double(centre.x) + dx, y: Double(centre.y) + dy)
        settle()
    }

    // MARK: Mascherature

    var canUndo: Bool { !history.isEmpty }

    /// Il raggio dell'attrezzo sul fotogramma intero (frazioni del lato corto).
    private var strokeRadius: Double {
        let c = crop
        let cw = c.w * (frameAspect >= 1 ? frameAspect : 1), ch = c.h * (frameAspect < 1 ? 1 / frameAspect : 1)
        return max(brush.fraction * min(cw, ch), 1.3 / Double(max(1, min(mask.w, mask.h))))
    }

    /// Il dito passa sul provino. `p` è in frazioni di quello che si vede sul marginatore.
    func paint(at p: CGPoint) {
        guard !instant else { return }
        if stroke == nil {
            history.append(mask)
            if history.count > 16 { history.removeFirst() }
            stroke = MaskStroke(on: mask, tool: tool, radius: strokeRadius)
        }
        let c = crop
        stroke?.touch(u: c.x + Double(p.x) * c.w, v: c.y + Double(p.y) * c.h)
        if let done = stroke?.result, done != mask {
            mask = done
            refresh()
        }
    }

    func endStroke() {
        guard stroke != nil else { return }
        stroke = nil
        // una passata che non ha cambiato niente non conta
        if history.last == mask { history.removeLast() }
    }

    func undoStroke() {
        guard let last = history.popLast() else { return }
        stroke = nil
        mask = last
        refresh()
    }

    func clearMasks() {
        guard !mask.isNeutral else { return }
        history.append(mask)
        mask = PrintMask(w: mask.w, h: mask.h)
        refresh()
    }

    // MARK: Provino e stampa

    private var development: Development {
        var dev = shot.development ?? state.library.roll(shot.rollID)?.development ?? Development()
        dev.paperGrade = grade
        dev.toning = toning
        return dev
    }

    /// Il negativo va sul banco: lo si carica una volta, poi si fanno i provini.
    func open() {
        guard image == nil, !loading, let n = negative else { return }
        loading = true
        let url = state.library.url(n.file), wide = n.wide == true
        Task {
            image = await Task.detached(priority: .userInitiated) { Darkroom.loadNegative(url, wide: wide) }.value
            loading = false
            if image == nil { state.notice = DarkroomError.lostNegative.errorDescription }
            refresh()
        }
    }

    func close() {
        let darkroom = state.darkroom
        Task { await darkroom.clearBench() }
    }

    private func refresh() {
        guard image != nil else { return }
        if rendering { stale = true; return }
        rendering = true
        Task {
            repeat {
                stale = false
                if let made = await makeProof() { proof = made }
            } while stale
            rendering = false
        }
    }

    private func makeProof() async -> UIImage? {
        guard let image, let n = negative,
              var job = state.printJob(n, image: image, development: development, printStops: stops, border: .none) else { return nil }
        job.mask = mask.isNeutral ? nil : mask
        guard let cg = try? await state.darkroom.proof(job, id: n.id) else { return nil }
        return UIImage(cgImage: cg)
    }

    /// Nelle prove: il provino, subito, senza aspettare il giro dell'interfaccia.
    func proofNow() async -> UIImage? {
        if image == nil, let n = negative {
            let url = state.library.url(n.file), wide = n.wide == true
            image = await Task.detached(priority: .userInitiated) { Darkroom.loadNegative(url, wide: wide) }.value
        }
        let made = await makeProof()
        if let made { proof = made }
        return made
    }

    /// Si espone il foglio: la stampa nuova prende il posto di quella che c'è.
    func makePrint() async -> Bool {
        printing = true
        defer { printing = false }
        let c = crop
        return await state.reprint(shot, grade: grade, toning: toning, printStops: stops, border: border,
                                   crop: c.isFull ? nil : c, mask: mask.isNeutral ? nil : mask)
    }

    #if DEBUG
    /// Nelle prove: il banco già al lavoro, per fotografarlo.
    func debugPose(_ pose: String?) {
        guard !instant else { return }
        switch pose {
        case "ritaglio":
            tab = .crop
            choose(.s24x30)
            centre = CGPoint(x: 0.44, y: 0.46)
            setEnlargement(1.6)
        case "maschere":
            tab = .masks
            tool = .burn; brush = .large
            for i in 0...12 { paint(at: CGPoint(x: Double(i) / 12, y: 0.10)) }
            endStroke()
            for i in 0...12 { paint(at: CGPoint(x: Double(i) / 12, y: 0.12)) }
            endStroke()
            tool = .dodge; brush = .medium
            for i in 0...6 { paint(at: CGPoint(x: 0.38 + Double(i) / 30, y: 0.56)) }
            endStroke()
        default:
            tab = .paper
        }
    }
    #endif
}

// MARK: - La pagina

/// Il negativo torna sotto l'ingranditore: si cambia la stampa, non lo sviluppo.
struct ReprintBench: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    @StateObject private var bench: PrintBench

    private static let densities: [(Double, String)] = [(-1, "−1"), (-0.5, "−½"), (0, "0"), (0.5, "+½"), (1, "+1")]

    init(shot: Shot, state: AppState) {
        _bench = StateObject(wrappedValue: PrintBench(shot: shot, state: state))
    }

    var body: some View {
        GeometryReader { geo in
            VStack(spacing: 0) {
                header
                BenchTable(bench: bench)
                    .frame(height: min(max(geo.size.height * 0.40, 190), 400))
                if !bench.instant { tabs }
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        switch bench.tab {
                        case .paper: paper
                        case .crop: crop
                        case .masks: masks
                        }
                    }
                    .padding(.bottom, 14)
                }
                .background(Paper())
                footer
            }
        }
        .background(Paper(color: Ink.paperShade).ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .overlay(alignment: .top) { NoticeStrip() }
        .onAppear {
            bench.open()
            #if DEBUG
            if state.debugBench != nil { bench.debugPose(state.debugBench) }
            #endif
        }
        .onDisappear { bench.close() }
        #if DEBUG
        .onChange(of: state.debugBench) { _, pose in bench.debugPose(pose) }
        #endif
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            Text("RISTAMPA" + "\u{00A0}").font(.poster(30)).foregroundStyle(Ink.print)
            Text(tr("posa %@", "\(bench.shot.frame)")).font(.typed(12)).foregroundStyle(Ink.printSoft)
            Spacer()
            Button { dismiss() } label: {
                Text("CHIUDI").font(.futura(11, bold: true)).tracking(1.5).foregroundStyle(Ink.paper)
                    .padding(.horizontal, 10).padding(.vertical, 6).background(Ink.print)
                    .reach(top: 9, bottom: 9, sides: 6)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 10)
    }

    private var tabs: some View {
        HStack(spacing: 0) {
            ForEach(PrintBench.Tab.allCases) { t in
                let on = bench.tab == t
                Button { withAnimation(.easeInOut(duration: 0.28)) { bench.tab = t } } label: {
                    HStack(spacing: 5) {
                        Text(t.title).font(.futura(11.5, bold: true)).tracking(1.6)
                            .lineLimit(1).minimumScaleFactor(0.7)
                        // un puntino rosso dove c'è già del lavoro fatto
                        if (t == .crop && bench.isCropped) || (t == .masks && !bench.mask.isNeutral) {
                            Circle().fill(Ink.spot).frame(width: 5, height: 5)
                        }
                    }
                    .foregroundStyle(on ? Ink.paper : Ink.print)
                    .padding(.horizontal, 7)
                    .frame(maxWidth: .infinity).frame(height: 38)
                    .background(on ? Ink.print : Ink.paperShade)
                    .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 0.7))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var footer: some View {
        VStack(spacing: 6) {
            Button {
                Task { if await bench.makePrint() { dismiss() } }
            } label: {
                Text(bench.printing ? "IN CAMERA OSCURA…" : "STAMPA")
                    .font(.futura(13, bold: true)).tracking(2).foregroundStyle(Ink.paper)
                    .frame(maxWidth: .infinity).padding(.vertical, 13)
                    .background(bench.printing ? Ink.printSoft : Ink.print)
            }
            .buttonStyle(.plain)
            .disabled(bench.printing)
            Text("La stampa nuova prende il posto di quella che c'è.")
                .font(.typed(11.5)).foregroundStyle(Ink.printSoft)
                .lineLimit(2).minimumScaleFactor(0.85)
        }
        .padding(.horizontal, 18).padding(.top, 10).padding(.bottom, 10)
        .frame(maxWidth: .infinity)
        .background(Paper(color: Ink.paperShade))
        .overlay(alignment: .top) { Rectangle().fill(Ink.print.opacity(0.3)).frame(height: 1) }
    }

    // MARK: Carta

    @ViewBuilder private var paper: some View {
        text("Il negativo torna sotto l'ingranditore. Bagno e tempo di sviluppo restano quelli che ha avuto: qui si cambia solo la stampa.")

        bar("Esposizione in stampa", bench.stops == 0 ? "com'era" : bench.stops > 0 ? "più chiara" : "più scura")
        segments(Self.densities.map { d in (d.0 == bench.stops, d.1, { bench.stops = d.0 }) })
            .padding(18)

        if bench.monochrome {
            bar("Carta", tr("grado %@", "\(bench.grade)"))
            segments((0...5).map { g in (g == bench.grade, "\(g)", { bench.grade = g }) })
                .padding(.horizontal, 18).padding(.top, 18)
            Text("0 e 1 morbide, 2 normale, da 3 a 5 sempre più contrastate.")
                .font(.reading(12)).foregroundStyle(Ink.printSoft)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 18).padding(.top, 8).padding(.bottom, 16)

            bar("Viraggio", Lingua.translate(bench.toning.title).lowercased())
            ForEach(Toning.allCases) { t in
                pick(t.title, t.detail, on: bench.toning == t) { bench.toning = t }
            }
        }

        if !bench.instant {
            bar("Margine", "")
            ForEach(BorderStyle.allCases) { b in
                pick(b.title, b == .film && bench.isCropped ? "Di una stampa ritagliata il bordo della pellicola non si vede più: esce senza." : "",
                     on: bench.border == b) { bench.border = b }
            }
        }
    }

    // MARK: Ritaglio

    @ViewBuilder private var crop: some View {
        text("Alza la testa dell'ingranditore e stringi le lame del marginatore: sul foglio finisce solo una parte del negativo. Più ingrandisci, più si vede la grana.")

        bar("Foglio", bench.size.note + (bench.turned ? " · " + "di traverso" : ""))
        segments(PrintBench.PaperSize.allCases.map { s in (s == bench.size, s.label, { bench.choose(s) }) }, size: 17)
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 14)

        bar("Ingrandimento", bench.isCropped ? "la grana cresce con lui" : "tutto il negativo")
        HStack(spacing: 10) {
            stepper("−", label: "Abbassa la testa dell'ingranditore") { bench.step(-1) }
                .disabled(bench.enlargement <= 1.001)
            Din("×" + String(format: "%.1f", bench.enlargement).replacingOccurrences(of: ".", with: ","), size: 30, color: Ink.print, tracking: 0.5)
                .frame(width: 64)
                .accessibilityLabel("Ingrandimento")
            stepper("+", label: "Alza la testa dell'ingranditore") { bench.step(1) }
                .disabled(bench.enlargement >= PrintBench.maxStep)
            Spacer(minLength: 6)
            Button { bench.turnSheet() } label: { chip("GIRA IL FOGLIO") }
                .buttonStyle(.plain)
                .disabled(!bench.canTurn)
                .opacity(bench.canTurn ? 1 : 0.35)
        }
        .padding(.horizontal, 18).padding(.top, 16)
        Text("Trascina il provino per spostare il ritaglio; allarga due dita per ingrandire.")
            .font(.reading(12)).foregroundStyle(Ink.printSoft)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18).padding(.top, 12)
    }

    // MARK: Mascherature

    @ViewBuilder private var masks: some View {
        text("Sotto l'ingranditore si tiene in ombra una zona per schiarirla, o le si dà altra luce per scurirla. Passa il dito sul provino: ogni passata vale un terzo di stop.")

        bar("Attrezzo", toolNote)
        words([(bench.tool == .dodge, "SCHIARISCI", { bench.tool = .dodge }),
               (bench.tool == .burn, "SCURISCI", { bench.tool = .burn }),
               (bench.tool == .erase, "GOMMA", { bench.tool = .erase })])
            .padding(.horizontal, 18).padding(.top, 16).padding(.bottom, 14)

        bar("Misura", "")
        words(PrintBench.Brush.allCases.map { b in (b == bench.brush, b.title, { bench.brush = b }) })
            .padding(.horizontal, 18).padding(.top, 16)

        HStack(spacing: 10) {
            Button { bench.undoStroke() } label: { chip("ANNULLA L'ULTIMA") }
                .buttonStyle(.plain)
                .disabled(!bench.canUndo)
                .opacity(bench.canUndo ? 1 : 0.35)
            Button { bench.clearMasks() } label: { chip("TOGLI TUTTO") }
                .buttonStyle(.plain)
                .disabled(bench.mask.isNeutral)
                .opacity(bench.mask.isNeutral ? 0.35 : 1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 18).padding(.top, 14)
        Text(bench.mask.isNeutral
             ? tr("Il foglio prende ovunque la stessa luce.")
             : tr("Ritocchi fino a %@ stop.", String(format: "%.1f", bench.mask.strongest).replacingOccurrences(of: ".", with: ",")))
            .font(.reading(12)).foregroundStyle(Ink.printSoft)
            .padding(.horizontal, 18).padding(.top, 10)
    }

    private var toolNote: String {
        switch bench.tool {
        case .dodge: return "la mascheratura: tiene in ombra"
        case .burn: return "la bruciatura: dà altra luce"
        case .erase: return "riporta com'era"
        }
    }

    // MARK: Pezzi

    private func text(_ s: String) -> some View {
        Text(s)
            .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 18).padding(.vertical, 14)
    }

    private func bar(_ title: String, _ note: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(Lingua.translate(title).uppercased()).font(.futura(12, bold: true)).tracking(2)
                .fixedSize()
            Spacer(minLength: 8)
            Text(note).font(.typed(11)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .foregroundStyle(Ink.paper)
        .padding(.horizontal, 18).padding(.vertical, 6)
        .background(Ink.print)
    }

    private func segments(_ items: [(Bool, String, () -> Void)], size: CGFloat = 20) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Button(action: item.2) {
                    Din(item.1, size: size, color: item.0 ? Ink.paper : Ink.print, tracking: 0, shrink: true)
                        .padding(.horizontal, 2)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(item.0 ? Ink.print : .clear)
                        .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 0.7))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item.0 ? .isSelected : [])
            }
        }
    }

    /// Come `segments`, ma con parole intere.
    private func words(_ items: [(Bool, String, () -> Void)]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.offset) { _, item in
                Button(action: item.2) {
                    Text(item.1).font(.futura(11, bold: true)).tracking(1.3)
                        .lineLimit(1).minimumScaleFactor(0.7)
                        .foregroundStyle(item.0 ? Ink.paper : Ink.print)
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity)
                        .frame(height: 36)
                        .background(item.0 ? Ink.print : .clear)
                        .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 0.7))
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(item.0 ? .isSelected : [])
            }
        }
    }

    private func stepper(_ sign: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(verbatim: sign).font(.futura(20, bold: true)).foregroundStyle(Ink.print)
                .frame(width: 44, height: 40)
                .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.2))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }

    private func chip(_ title: String) -> some View {
        Text(title)
            .font(.futura(10.5, bold: true)).tracking(1.3)
            .lineLimit(1).minimumScaleFactor(0.75)
            .foregroundStyle(Ink.print)
            .padding(.horizontal, 10).frame(height: 40)
            .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.2))
            .contentShape(Rectangle())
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
                        Text(title).font(.title(14)).foregroundStyle(Ink.print)
                        if !detail.isEmpty {
                            Text(detail).font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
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

extension PrintBench {
    /// L'ultimo gradino della colonna.
    static let maxStep = PrintCrop.maxEnlargement - 0.001
}

// MARK: - Il piano dell'ingranditore

/// Il piano dell'ingranditore col marginatore: ci si vede il provino, e con le dita si ritaglia o si maschera.
private struct BenchTable: View {
    @ObservedObject var bench: PrintBench
    @State private var finger: CGPoint?
    @State private var lastDrag: CGSize = .zero
    @State private var pinchBase: Double?

    private static let board = Color(red: 0.070, green: 0.068, blue: 0.066)

    private struct Layout {
        /// Dove si disegna il fotogramma intero.
        var image: CGRect
        /// La parte che finisce sul foglio.
        var window: CGRect
        /// Il foglio, quando ha un margine bianco attorno all'immagine.
        var sheet: CGRect?
    }

    private static func fit(aspect: CGFloat, in room: CGRect) -> CGRect {
        var w = room.width, h = w / max(aspect, 0.01)
        if h > room.height { h = room.height; w = h * aspect }
        return CGRect(x: room.midX - w / 2, y: room.midY - h / 2, width: w, height: h)
    }

    private func layout(in size: CGSize) -> Layout {
        let pad: CGFloat = 24
        let room = CGRect(x: pad, y: pad, width: max(40, size.width - pad * 2), height: max(40, size.height - pad * 2))
        let crop = bench.crop
        if bench.tab == .crop {
            let full = Self.fit(aspect: CGFloat(bench.frameAspect), in: room)
            let window = CGRect(x: full.minX + CGFloat(crop.x) * full.width, y: full.minY + CGFloat(crop.y) * full.height,
                                width: CGFloat(crop.w) * full.width, height: CGFloat(crop.h) * full.height)
            return Layout(image: full, window: window, sheet: nil)
        }
        // il foglio come uscirà: l'immagine, col suo margine bianco se c'è
        let w = CGFloat(crop.aspect(frame: bench.frameAspect)), h: CGFloat = 1
        let m: CGFloat = bench.border == .white && !bench.instant ? 0.045 * max(w, h) : 0
        let outer = Self.fit(aspect: (w + 2 * m) / (h + 2 * m), in: room)
        let unit = outer.height / (h + 2 * m)
        let window = CGRect(x: outer.minX + m * unit, y: outer.minY + m * unit, width: w * unit, height: h * unit)
        let iw = window.width / CGFloat(crop.w), ih = window.height / CGFloat(crop.h)
        let image = CGRect(x: window.minX - CGFloat(crop.x) * iw, y: window.minY - CGFloat(crop.y) * ih, width: iw, height: ih)
        return Layout(image: image, window: window, sheet: m > 0 ? outer : nil)
    }

    var body: some View {
        GeometryReader { geo in
            let lay = layout(in: geo.size)
            let cropping = bench.tab == .crop
            ZStack(alignment: .topLeading) {
                Self.board
                if let proof = bench.proof {
                    Image(uiImage: proof)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: lay.image.width, height: lay.image.height)
                        .offset(x: lay.image.minX, y: lay.image.minY)
                        .accessibilityLabel("Provino di stampa")
                }
                // fuori dal foglio la luce dell'ingranditore non serve: ritagliando la si lascia intravedere
                Hole(window: lay.window)
                    .fill(Self.board.opacity(cropping ? 0.74 : 1), style: FillStyle(eoFill: true))
                if let sheet = lay.sheet {
                    Frame(outer: sheet, inner: lay.window)
                        .fill(Color(FrameDecor.paper), style: FillStyle(eoFill: true))
                }
                Blades(window: lay.window)
                    .opacity(cropping ? 1 : 0)
                Rulers()
                if let finger, bench.tab == .masks {
                    let r = CGFloat(bench.brush.fraction) * min(lay.window.width, lay.window.height)
                    Circle()
                        .strokeBorder(.white.opacity(0.9), lineWidth: 1.2)
                        .background(Circle().strokeBorder(.black.opacity(0.55), lineWidth: 3))
                        .frame(width: r * 2, height: r * 2)
                        .offset(x: finger.x - r, y: finger.y - r)
                        .allowsHitTesting(false)
                }
                if bench.proof == nil {
                    Text("Il negativo va sotto l'ingranditore…")
                        .font(.typed(12)).foregroundStyle(Ink.enamel.opacity(0.6))
                        .frame(width: geo.size.width, height: geo.size.height)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
            .clipped()
            .contentShape(Rectangle())
            .gesture(drag(lay), including: bench.tab == .paper ? .none : .all)
            .simultaneousGesture(pinch, including: cropping ? .all : .none)
        }
    }

    private func drag(_ lay: Layout) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { g in
                switch bench.tab {
                case .paper:
                    break
                case .crop:
                    let dx = g.translation.width - lastDrag.width, dy = g.translation.height - lastDrag.height
                    lastDrag = g.translation
                    bench.move(dx: Double(dx / max(lay.image.width, 1)), dy: Double(dy / max(lay.image.height, 1)))
                case .masks:
                    finger = g.location
                    bench.paint(at: CGPoint(x: (g.location.x - lay.window.minX) / max(lay.window.width, 1),
                                            y: (g.location.y - lay.window.minY) / max(lay.window.height, 1)))
                }
            }
            .onEnded { _ in
                lastDrag = .zero
                finger = nil
                bench.endStroke()
            }
    }

    private var pinch: some Gesture {
        MagnificationGesture()
            .onChanged { v in
                if pinchBase == nil { pinchBase = bench.enlargement }
                bench.setEnlargement((pinchBase ?? 1) * Double(v))
            }
            .onEnded { _ in pinchBase = nil }
    }

    /// Tutto il piano, meno il foglio.
    private struct Hole: Shape {
        var window: CGRect
        var animatableData: CGRect.AnimatableData {
            get { window.animatableData }
            set { window.animatableData = newValue }
        }
        func path(in rect: CGRect) -> Path {
            var p = Path(rect)
            p.addRect(window)
            return p
        }
    }

    /// Il margine bianco del foglio attorno all'immagine.
    private struct Frame: Shape {
        var outer: CGRect
        var inner: CGRect
        var animatableData: AnimatablePair<CGRect.AnimatableData, CGRect.AnimatableData> {
            get { AnimatablePair(outer.animatableData, inner.animatableData) }
            set { outer.animatableData = newValue.first; inner.animatableData = newValue.second }
        }
        func path(in rect: CGRect) -> Path {
            var p = Path(outer)
            p.addRect(inner)
            return p
        }
    }

    /// Le quattro lame del marginatore, strette attorno al ritaglio.
    private struct Blades: View {
        let window: CGRect
        var body: some View {
            Canvas { ctx, _ in
                let t: CGFloat = 7, over: CGFloat = 13
                let w = window
                let bars = [
                    CGRect(x: w.minX - over, y: w.minY - t, width: w.width + over * 2, height: t),
                    CGRect(x: w.minX - over, y: w.maxY, width: w.width + over * 2, height: t),
                    CGRect(x: w.minX - t, y: w.minY - over, width: t, height: w.height + over * 2),
                    CGRect(x: w.maxX, y: w.minY - over, width: t, height: w.height + over * 2),
                ]
                for bar in bars {
                    ctx.fill(Path(bar), with: .color(Color(white: 0.20)))
                    ctx.stroke(Path(bar.insetBy(dx: 0.4, dy: 0.4)), with: .color(.black.opacity(0.8)), lineWidth: 0.8)
                }
                // il filo di luce sul bordo interno delle lame
                ctx.stroke(Path(w.insetBy(dx: -0.5, dy: -0.5)), with: .color(Ink.enamel.opacity(0.85)), lineWidth: 1)
                // le tacche a metà dei lati: aiutano a tenere dritta la composizione
                var marks = Path()
                for (a, b) in [(CGPoint(x: w.midX, y: w.minY), CGPoint(x: w.midX, y: w.minY + 7)),
                               (CGPoint(x: w.midX, y: w.maxY), CGPoint(x: w.midX, y: w.maxY - 7)),
                               (CGPoint(x: w.minX, y: w.midY), CGPoint(x: w.minX + 7, y: w.midY)),
                               (CGPoint(x: w.maxX, y: w.midY), CGPoint(x: w.maxX - 7, y: w.midY))] {
                    marks.move(to: a); marks.addLine(to: b)
                }
                ctx.stroke(marks, with: .color(Ink.enamel.opacity(0.7)), lineWidth: 1)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// Le scale graduate sul bordo del piano.
    private struct Rulers: View {
        var body: some View {
            Canvas { ctx, size in
                let ink = Ink.enamel.opacity(0.34)
                var ticks = Path()
                var i = 0
                var x: CGFloat = 24
                while x <= size.width - 24 {
                    let long = i % 5 == 0
                    ticks.move(to: CGPoint(x: x, y: 5)); ticks.addLine(to: CGPoint(x: x, y: long ? 14 : 10))
                    x += 8; i += 1
                }
                i = 0
                var y: CGFloat = 24
                while y <= size.height - 24 {
                    let long = i % 5 == 0
                    ticks.move(to: CGPoint(x: 5, y: y)); ticks.addLine(to: CGPoint(x: long ? 14 : 10, y: y))
                    y += 8; i += 1
                }
                ctx.stroke(ticks, with: .color(ink), lineWidth: 0.8)
            }
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }
}
