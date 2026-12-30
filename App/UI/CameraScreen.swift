import SwiftUI

/// Le sezioni del corredo.
enum BagTab: String, Identifiable, CaseIterable {
    case camera, lens, film, filters, darkroom, settings
    var id: String { rawValue }
    var title: String {
        switch self {
        case .camera: return "Macchine"
        case .lens: return "Ottiche"
        case .film: return "Pellicole"
        case .filters: return "Filtri"
        case .darkroom: return "Sviluppo"
        case .settings: return "Note"
        }
    }
}

/// La schermata principale: la fotocamera in mano.
struct CameraScreen: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        let skin = Skin.of(state.camera)
        // il telefono è coricato: la macchina si ridispone attorno al mirino largo
        let quarter = state.quarter
        GeometryReader { geo in
            if quarter == 0 {
                VStack(spacing: 0) {
                    TopPlate(skin: skin, topInset: geo.safeAreaInsets.top) { state.openBag = .camera }
                    FinderHousing()
                    LensBarrel(openLens: { state.openBag = .lens }, openFilters: { state.openBag = .filters })
                    BodyDeck(skin: skin, openProvini: { state.showProvini = true }, openFilm: { state.openBag = .film },
                             openDarkroom: { state.openBag = .darkroom })
                }
                .transition(.opacity)
            } else {
                Turned(quarter: quarter, insets: geo.safeAreaInsets) { left, right in
                    WideCamera(skin: skin, quarter: quarter, left: left, right: right)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.22), value: quarter)
        .background(Ink.body.ignoresSafeArea())
        .background {
            // i tasti del volume e il Controllo Fotocamera scattano solo con la macchina in mano, non dentro il corredo
            if state.openBag == nil, !state.showProvini, !state.showGuide, !state.showKits, state.lockedPrompt == nil {
                HardwareShutter(down: { state.shutterDown() }, up: { state.shutterUp() }).frame(width: 1, height: 1).accessibilityHidden(true)
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .modifier(BagSheet())
        .fullScreenCover(isPresented: $state.showProvini) {
            ProviniView().environmentObject(state)
        }
        .confirmationDialog("Rullino finito", isPresented: $state.rollFinishedPrompt, titleVisibility: .visible) {
            if state.catalog.isSealed(state.camera) {
                // un'usa e getta non si ricarica: se ne prende un'altra
                Button("Prendine un'altra uguale") { state.load(film: state.film) }
            } else {
                Button(state.latentCount > 0 ? "Sviluppa e caricane un'altra uguale" : "Caricane un'altra uguale") { state.load(film: state.film) }
                Button("Scegli un'altra pellicola") {
                    // il foglio si apre quando il riquadro ha finito di chiudersi
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { state.openBag = .film }
                }
            }
            if state.latentCount > 0 {
                Button("Sviluppa soltanto") { state.developRoll(state.roll.id, shown: true) }
                Button("Scegli prima lo sviluppo") {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { state.openBag = .darkroom }
                }
            }
            Button("Non ora", role: .cancel) {}
        } message: {
            Text(finishedMessage)
        }
        .paperSheet(isPresented: $state.showKits) { KitsSheet(welcome: true).environmentObject(state) }
        // a macchina coricata avvisi e cartellini girano con lei: li porta `WideCamera`
        .overlay(alignment: .top) { if quarter == 0 { NoticeStrip() } }
        .overlay { if quarter == 0 { LockedCard() } }
        .overlay(alignment: .top) { if quarter == 0 { ExposureClock() } }
        .overlayPreferenceValue(GuideKey.self) { anchors in
            if state.showGuide {
                GeometryReader { geo in
                    GuideOverlay(frames: anchors.mapValues { geo[$0] }) { state.closeGuide() }
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.25), value: state.showGuide)
        // riavvolgere, caricare, sviluppare: la figura sta sopra a tutto, e gira con la macchina
        .overlay { RiteOverlay(onCamera: true, quarter: quarter) }
        .onChange(of: state.handsBusy) { _, busy in
            // chiuso il corredo, la macchina torna in mano: è il momento di far vedere che cosa le si è fatto
            guard !busy else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { state.nextRite() }
        }
    }
}

extension CameraScreen {
    /// Che cosa succede adesso al rullino finito.
    fileprivate var finishedMessage: String {
        let all = tr("Hai scattato tutte le %@ pose.", "\(state.roll.frames)")
        if state.catalog.isSealed(state.camera) {
            return all + " " + tr("Un'usa e getta finisce qui: va a sviluppare tutta intera.")
        }
        guard state.latentCount > 0 else { return all + " " + tr("Riavvolgi e carica una pellicola nuova.") }
        var text = all + " " + tr("Quando carichi una pellicola nuova, questo rullino va a sviluppare.")
        if state.settings.lab { text += " " + tr("Il laboratorio lo riconsegna: %@.", state.settings.labWait.promise()) }
        return text
    }
}

/// L'otturatore è aperto: quanti secondi sono passati.
struct ExposureClock: View {
    @EnvironmentObject private var state: AppState
    var top: CGFloat = 108

    var body: some View {
        Group {
            if state.shutterOpen, let since = state.openedAt {
                TimelineView(.periodic(from: since, by: 0.1)) { context in
                    let t = max(0, context.date.timeIntervalSince(since))
                    HStack(spacing: 8) {
                        Circle().fill(Ink.led).frame(width: 7, height: 7).shadow(color: Ink.led, radius: 4)
                        Text(tr("Otturatore aperto · %@ s", String(format: "%.1f", t).replacingOccurrences(of: ".", with: ",")))
                            .font(.typed(13, bold: true))
                            .foregroundStyle(Ink.print)
                            .monospacedDigit()
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Ink.paper)
                    .rotationEffect(.degrees(1))
                    .shadow(color: .black.opacity(0.5), radius: 5, y: 3)
                    .padding(.top, top)
                }
                .transition(.opacity)
            }
        }
        .animation(.easeOut(duration: 0.15), value: state.shutterOpen)
        .allowsHitTesting(false)
    }
}

/// I comandi sulla spalla della macchina: flash, autoscatto, doppia esposizione.
/// Ci sono solo quelli che la macchina in mano ha davvero.
struct AccessoryRow: View {
    @EnvironmentObject private var state: AppState
    /// A macchina coricata stanno uno sopra l'altro, sul fianco.
    var stacked = false
    var gap: CGFloat = 9

    /// Quanti ne ha la macchina in mano.
    static func count(_ cam: Camera) -> Int {
        (cam.canFlash ? 1 : 0) + (cam.hasSelfTimer ? 1 : 0) + (cam.allowsDouble ? 1 : 0)
    }

    var body: some View {
        let cam = state.camera
        let flash = cam.canFlash, timer = cam.hasSelfTimer, double = cam.allowsDouble
        if stacked {
            VStack(spacing: gap) {
                if flash { flashPiece }
                if timer { timerPiece }
                if double { doublePiece }
            }
        } else if flash || timer || double {
            HStack(spacing: 0) {
                if flash { flashPiece }
                if flash && (timer || double) { Spacer(minLength: 4) }
                if timer { timerPiece }
                if timer && double { Spacer(minLength: 4) }
                if double { doublePiece }
                if !(flash && (timer || double)) && !(timer && double) { Spacer(minLength: 0) }
            }
            .padding(.horizontal, 14)
            .frame(height: 46)
            .padding(.top, 6)
        }
    }

    private var hardware: Skin.Hardware { Skin.of(state.camera).hardware }

    private var flashPiece: some View {
        FlashPiece(label: "FLASH", on: state.flashOn,
                   lamp: !state.flashOn ? .off : state.flashReady ? .ready : .charging,
                   builtIn: state.camera.flash, hardware: hardware) { state.flashOn.toggle() }
    }

    private var timerPiece: some View {
        TimerLever(label: "AUTOSCATTO", armed: state.selfTimer, countdown: state.countdown, hardware: hardware) {
            if state.countdown != nil { state.cancelTimer() } else { state.selfTimer.toggle() }
        }
    }

    private var doublePiece: some View {
        DoubleLever(label: state.doublePending ? "DOPPIA · 2ª" : "DOPPIA", on: state.doubleExposure, hardware: hardware) {
            if !state.doubleExposure, !state.doublePending { state.notice = tr("Doppia esposizione: i prossimi due scatti finiscono sullo stesso fotogramma.\nChiudi di uno stop ciascuno, o verrà troppo chiara.") }
            state.doubleExposure.toggle()
        }
    }
}

extension View {
    /// Un foglio che sale dal basso. Nelle prove sul Mac va a tutto schermo, altrimenti non si lascia fotografare.
    @ViewBuilder func paperSheet<V: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> V) -> some View {
        #if DEBUG
        if Snapshots.active { fullScreenCover(isPresented: isPresented, content: content) } else { sheet(isPresented: isPresented, content: content) }
        #else
        sheet(isPresented: isPresented, content: content)
        #endif
    }

    @ViewBuilder func paperSheet<Item: Identifiable, V: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> V) -> some View {
        #if DEBUG
        if Snapshots.active { fullScreenCover(item: item, content: content) } else { sheet(item: item, content: content) }
        #else
        sheet(item: item, content: content)
        #endif
    }
}

/// Il corredo si apre come un foglio che sale dal basso.
private struct BagSheet: ViewModifier {
    @EnvironmentObject private var state: AppState

    func body(content: Content) -> some View {
        #if DEBUG
        if Snapshots.active {
            // nelle prove sul Mac i fogli finiscono in una finestra a parte: a tutto schermo si lasciano fotografare
            content.fullScreenCover(item: $state.openBag) { CorredoView(start: $0).environmentObject(state) }
        } else {
            content.sheet(item: $state.openBag) { CorredoView(start: $0).environmentObject(state) }
        }
        #else
        content.sheet(item: $state.openBag) { CorredoView(start: $0).environmentObject(state) }
        #endif
    }
}

/// Sulla schermata di blocco c'è la macchina e basta: per tutto il resto, un cartellino manda all'app.
struct LockedCard: View {
    @EnvironmentObject private var state: AppState
    var top: CGFloat = 96

    var body: some View {
        ZStack(alignment: .top) {
            if let text = state.lockedPrompt {
                Color.black.opacity(0.5).ignoresSafeArea()
                    .onTapGesture { withAnimation { state.lockedPrompt = nil } }
                    .transition(.opacity)
                VStack(alignment: .leading, spacing: 12) {
                    Text(verbatim: text)
                        .font(.typed(14)).foregroundStyle(Ink.print).lineSpacing(3)
                        .fixedSize(horizontal: false, vertical: true)
                    HStack(spacing: 16) {
                        Button { state.openInApp() } label: {
                            Text("APRI RULLINO").font(.futura(13, bold: true)).tracking(1)
                                .padding(.horizontal, 14).padding(.vertical, 9)
                                .background(Ink.orange).foregroundStyle(.black)
                        }
                        Button { withAnimation { state.lockedPrompt = nil } } label: {
                            Text("Resta qui").font(.typed(13)).underline().foregroundStyle(Ink.print)
                                .padding(.vertical, 9).contentShape(Rectangle())
                        }
                    }
                    .buttonStyle(.plain)
                }
                .padding(16)
                .frame(maxWidth: 310, alignment: .leading)
                .background(Ink.paper)
                .rotationEffect(.degrees(-1))
                .shadow(color: .black.opacity(0.55), radius: 8, y: 4)
                .padding(.top, top)
                .padding(.horizontal, 24)
                .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.spring(duration: 0.3), value: state.lockedPrompt)
    }
}

/// Avviso battuto a macchina su una striscia di carta.
struct NoticeStrip: View {
    @EnvironmentObject private var state: AppState
    var top: CGFloat = 70
    /// A macchina coricata lo spazio è largo: l'avviso non si allunga da un capo all'altro.
    var maxWidth: CGFloat? = nil

    /// Quanto resta in vista: il tempo di leggerlo, non meno di tre secondi e non più di nove.
    static func seconds(for text: String) -> Double {
        min(9, max(3.2, Double(Lingua.translate(text).count) * 0.058))
    }

    var body: some View {
        Group {
            if let text = state.notice {
                Text(text)
                    .font(.reading(13))
                    .foregroundStyle(Ink.print)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Ink.paper)
                    .rotationEffect(.degrees(-1.2))
                    .shadow(color: .black.opacity(0.5), radius: 5, y: 3)
                    .frame(maxWidth: maxWidth)
                    // un avviso lungo non deve toccare i bordi del telefono
                    .padding(.horizontal, 12)
                    .padding(.top, top)
                    .transition(.move(edge: .top).combined(with: .opacity))
                    .task(id: text) {
                        try? await Task.sleep(nanoseconds: UInt64(Self.seconds(for: text) * 1_000_000_000))
                        withAnimation { state.notice = nil }
                    }
                    .onTapGesture { withAnimation { state.notice = nil } }
            }
        }
        .animation(.spring(duration: 0.3), value: state.notice)
    }
}

// MARK: - Calotta

struct TopPlate: View {
    @EnvironmentObject private var state: AppState
    let skin: Skin
    /// Altezza della fascia sopra la calotta, accanto all'obiettivo frontale del telefono.
    let topInset: CGFloat
    let openBag: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .center, spacing: 8) {
                Button(action: openBag) { Nameplate(skin: skin) }
                    .buttonStyle(.plain)
                    .accessibilityLabel(tr("Fotocamera: %@. Cambia", Names.camera(state.camera)))
                    .guideSpot(.camera)
                Spacer(minLength: 4)
                ModeControl(skin: skin).guideSpot(.mode)
                CounterWindow(skin: skin)
            }
            .padding(.leading, 16)
            .padding(.trailing, 13)
            .frame(height: 58)
            if !skin.stripe.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(skin.stripe.enumerated()), id: \.offset) { _, c in c.frame(height: 2) }
                }
            }
        }
        .background(PlateSurface(skin: skin).ignoresSafeArea(edges: .top))
        .overlay(alignment: .top) { engraving }
        .overlay(alignment: .bottom) { PlateEdge(skin: skin) }
    }

    /// Matricola e provenienza, incise accanto all'obiettivo frontale del telefono.
    @ViewBuilder private var engraving: some View {
        if topInset >= 44 {
            HStack {
                Din("Nº \(Self.serial(state.camera.id))", size: 11.5, color: skin.plateInk.opacity(0.72), tracking: 1.4)
                Spacer()
                Din(Self.origin(state.camera), size: 11.5, color: skin.plateInk.opacity(0.72), tracking: 1.4)
            }
            .shadow(color: skin.plateEdge, radius: 0, x: 0, y: 0.7)
            .padding(.horizontal, 36)
            .frame(height: topInset)
            .offset(y: -topInset + 2)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    /// Una matricola sempre uguale per la stessa fotocamera.
    static func serial(_ id: String) -> String {
        var h: UInt64 = 1469598103934665603
        for b in id.utf8 { h = (h ^ UInt64(b)) &* 1099511628211 }
        return String(1_000_000 + h % 8_999_999)
    }

    static func origin(_ c: Camera) -> String {
        switch c.id {
        case "rollei-35-s": return "MADE IN SINGAPORE"
        case "leica-minilux", "zeiss-ikon-zm", "voigtlander-bessa-r2a", "voigtlander-bessa-r3a", "hasselblad-xpan-ii": return "MADE IN JAPAN"
        case "kodak-retina-iiic", "contax-iia": return "MADE IN GERMANY"
        case "pentax-17": return "MADE IN VIETNAM"
        case "kodak-ektar-h35": return "MADE IN CHINA"
        default: break
        }
        switch c.brand {
        case "Nikon", "Canon", "Pentax", "Olympus", "Minolta", "Mamiya", "Bronica", "Konica", "Yashica", "Ricoh", "Toyo", "Plaubel", "Panon", "Contax":
            return "MADE IN JAPAN"
        case "Fujifilm": return c.type == "instant" ? "" : "MADE IN JAPAN"
        case "Leica", "Rollei", "Zeiss Ikon", "Voigtländer", "Linhof", "Agfa", "Minox": return "MADE IN GERMANY"
        case "Praktica", "Pentacon": return "MADE IN G.D.R."
        case "KMZ", "FED", "Arsenal", "LOMO": return "MADE IN USSR"
        case "Hasselblad": return "MADE IN SWEDEN"
        case "Sinar": return "MADE IN SWITZERLAND"
        case "Graflex", "Deardorff": return "MADE IN U.S.A."
        case "Kodak": return "MADE IN U.S.A."
        case "Polaroid": return c.year < 2000 ? "MADE IN U.S.A." : ""
        case "Holga", "Seagull", "Lomography": return "MADE IN CHINA"
        case "Intrepid": return "MADE IN ENGLAND"
        default: return ""
        }
    }
}

// MARK: - Mirino

struct FinderHousing: View {
    @EnvironmentObject private var state: AppState
    /// Macchina coricata: +1 con la cima del telefono a sinistra, −1 a destra. Il fotogramma è per il lungo,
    /// e gli accessori stanno sul fianco invece che qui sopra.
    var quarter = 0
    @State private var blackout = false
    @State private var focusAt: CGPoint?

    var body: some View {
        VStack(spacing: 0) {
            if quarter == 0 { AccessoryRow() }
            GeometryReader { geo in
                let size = fitted(in: CGSize(width: geo.size.width - 14, height: geo.size.height - 16))
                let glass = RoundedRectangle(cornerRadius: 6, style: .continuous)
                ZStack {
                    finder
                        .frame(width: size.width, height: size.height)
                        .guideSpot(.finder)
                        // il vetro sta in fondo alla cornice: i bordi restano in ombra
                        .overlay(glass.stroke(.black.opacity(0.85), lineWidth: 7).blur(radius: 5).allowsHitTesting(false))
                        .clipShape(glass)
                        .overlay(glass.strokeBorder(.black, lineWidth: 1.5))
                        // smusso della cornice: scuro in alto, un filo di luce in basso
                        .overlay(
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .strokeBorder(LinearGradient(colors: [.black, Color(white: 0.02), Color(white: 0.30)], startPoint: .top, endPoint: .bottom), lineWidth: 3)
                                .padding(-3)
                                .allowsHitTesting(false)
                        )
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            MeterStrip()
        }
        .background(
            Ink.matte
                .overlay(Image(uiImage: Texture.speckle).resizable(resizingMode: .tile).opacity(0.5))
                .overlay(LinearGradient(colors: [.black.opacity(quarter == 0 ? 0.55 : 0), .clear, .clear, .black.opacity(0.35)], startPoint: .leading, endPoint: .trailing))
                // la calotta sporge: la sua ombra cade sul corpo
                .overlay(alignment: .top) {
                    if quarter == 0 { LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom).frame(height: 9) }
                }
        )
        .onChange(of: state.shutterTick) { _, _ in
            // lo specchio che si alza: nelle reflex il mirino si oscura un istante
            // e resta su per tutto il tempo di posa (al più un secondo), come si sente dal rumore
            let long = state.camera.viewfinder == "slr" || state.camera.viewfinder == "waist"
            let hold = min(max(state.reading.shutter, 0), 1)
            blackout = true
            DispatchQueue.main.asyncAfter(deadline: .now() + (long ? max(0.16, hold + 0.07) : 0.05)) {
                withAnimation(.easeOut(duration: 0.1)) { blackout = false }
            }
        }
    }

    private func fitted(in box: CGSize) -> CGSize {
        // in piedi il fotogramma è più alto che largo; a macchina coricata è per il lungo
        let a = quarter == 0 ? state.frameAspect : 1 / state.frameAspect
        guard box.width > 0, box.height > 0 else { return .zero }
        return box.width / box.height > a
            ? CGSize(width: box.height * a, height: box.height)
            : CGSize(width: box.width, height: box.width / a)
    }

    @ViewBuilder private var finder: some View {
        GeometryReader { geo in
            ZStack {
                // il vetro è una finestra: a macchina coricata non gira con i comandi, il mondo ci entra già dritto
                finderGlass
                    .frame(width: quarter == 0 ? geo.size.width : geo.size.height, height: quarter == 0 ? geo.size.height : geo.size.width)
                    .rotationEffect(.degrees(Double(-90 * quarter)))
                    .frame(width: geo.size.width, height: geo.size.height)
                FocusingScreen(kind: state.camera.viewfinder)
                if let p = focusAt {
                    FocusBrackets().position(p).transition(.opacity)
                }
                if state.fovLimited {
                    VStack {
                        HStack {
                            Din("CAMPO RIDOTTO · IL TELEFONO NON ARRIVA A \(Int(state.format.equivFocal(state.lens.focal).rounded()))mm",
                                size: 11, color: Ink.orange, tracking: 0.8)
                                .padding(.horizontal, 6).padding(.vertical, 4)
                                .background(.black.opacity(0.55))
                            Spacer()
                        }
                        Spacer()
                    }
                    .padding(8)
                }
                if state.phone.status == .denied { accessDenied }
                if state.roll.isFinished { rollFinished }
                Color.black.opacity(blackout ? 1 : 0).allowsHitTesting(false)
            }
            .contentShape(Rectangle())
            .onTapGesture { location in
                guard !state.roll.isFinished else {
                    state.rollFinishedPrompt = true
                    return
                }
                // il telefono ragiona sempre sul fotogramma in piedi: il tocco si riporta lì
                let spot = Quarter.upright(location, in: geo.size, quarter: quarter)
                focus(at: spot.point, in: spot.size, mark: location)
            }
        }
    }

    @ViewBuilder private var finderGlass: some View {
        #if DEBUG
        if let still = state.debugFinder {
            Image(uiImage: still).resizable()
        } else if let renderer = state.renderer {
            FinderSurface(renderer: renderer)
        } else {
            Color.black
        }
        #else
        if let renderer = state.renderer {
            FinderSurface(renderer: renderer)
        } else {
            Color.black
        }
        #endif
    }

    /// - Parameter mark: dove disegnare le staffe, nello spazio del mirino com'è disegnato.
    private func focus(at p: CGPoint, in size: CGSize, mark: CGPoint) {
        guard size.width > 0, size.height > 0 else { return }
        let c = RecipeBuilder.crop(focal: state.lens.focal, format: state.format, portrait: true,
                                   source: SourceInfo(width: 3, height: 4, tanHalfLong: state.phone.tanHalfLong)).crop
        let u = Double(p.x / size.width) * 2 - 1, v = Double(p.y / size.height) * 2 - 1
        state.phone.focus(at: CGPoint(x: Double(c.x) + u * Double(c.z), y: Double(c.y) + v * Double(c.w)))
        withAnimation(.easeOut(duration: 0.12)) { focusAt = mark }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.9) {
            withAnimation(.easeOut(duration: 0.3)) { if focusAt == mark { focusAt = nil } }
        }
    }

    private var accessDenied: some View {
        VStack(spacing: 10) {
            Text("Il mirino è buio" + "\u{00A0}")
                .font(.poster(24))
            Text("Rullino non ha il permesso di usare la fotocamera.\nAprilo da Impostazioni › Rullino › Fotocamera.")
                .font(.typed(13))
                .multilineTextAlignment(.center)
            Button(state.isLocked ? "Apri Rullino" : "Apri Impostazioni") {
                if state.isLocked {
                    state.openInApp()
                    return
                }
                #if !RULLINO_ESTENSIONE
                if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
                #endif
            }
            .font(.futura(13, bold: true))
            .padding(.horizontal, 14).padding(.vertical, 8)
            .background(Ink.orange)
            .foregroundStyle(.black)
        }
        .foregroundStyle(Ink.enamel)
        .padding(20)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black)
    }

    private var rollFinished: some View {
        VStack(spacing: 6) {
            Din("FINE DEL RULLINO", size: 30, color: Ink.orange, tracking: 2)
            Text("\(state.roll.frames) pose su \(state.roll.frames) · tocca per riavvolgere")
                .font(.typed(12))
                .foregroundStyle(Ink.enamel.opacity(0.8))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(.black.opacity(0.72))
        .allowsHitTesting(false)
    }
}

/// I segni sul vetro di messa a fuoco, diversi per ogni tipo di mirino.
private struct FocusingScreen: View {
    let kind: String

    var body: some View {
        GeometryReader { geo in
            let s = min(geo.size.width, geo.size.height)
            ZStack {
                switch kind {
                case "slr":
                    // stigmometro con corona di microprismi
                    Circle().strokeBorder(.black.opacity(0.45), lineWidth: 0.8).frame(width: s * 0.26, height: s * 0.26)
                    Circle().strokeBorder(.black.opacity(0.4), lineWidth: 0.8).frame(width: s * 0.13, height: s * 0.13)
                    Rectangle().fill(.black.opacity(0.4)).frame(width: s * 0.13, height: 0.8)
                case "rangefinder":
                    // cornicetta luminosa e rettangolo del telemetro
                    BrightFrame().stroke(Color(red: 1, green: 0.96, blue: 0.75).opacity(0.75), lineWidth: 1.4).padding(s * 0.035)
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(Color(red: 1, green: 0.93, blue: 0.55).opacity(0.16))
                        .frame(width: s * 0.17, height: s * 0.11)
                case "waist", "ground-glass":
                    // il vetro smerigliato è più luminoso al centro che agli angoli
                    RadialGradient(colors: [.clear, .clear, .black.opacity(0.30)], center: .center,
                                   startRadius: 0, endRadius: max(geo.size.width, geo.size.height) * 0.72)
                    // reticolo
                    Path { p in
                        for i in 1..<4 {
                            let x = geo.size.width * CGFloat(i) / 4, y = geo.size.height * CGFloat(i) / 4
                            p.move(to: CGPoint(x: x, y: 0)); p.addLine(to: CGPoint(x: x, y: geo.size.height))
                            p.move(to: CGPoint(x: 0, y: y)); p.addLine(to: CGPoint(x: geo.size.width, y: y))
                        }
                    }
                    .stroke(.black.opacity(0.32), lineWidth: 0.7)
                default:
                    BrightFrame().stroke(.white.opacity(0.5), lineWidth: 1.2).padding(s * 0.05)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .allowsHitTesting(false)
    }
}

/// Angoli della cornice luminosa.
private struct BrightFrame: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let l = min(r.width, r.height) * 0.16
        for (c, dx, dy) in [(CGPoint(x: r.minX, y: r.minY), 1.0, 1.0), (CGPoint(x: r.maxX, y: r.minY), -1.0, 1.0),
                            (CGPoint(x: r.minX, y: r.maxY), 1.0, -1.0), (CGPoint(x: r.maxX, y: r.maxY), -1.0, -1.0)] {
            p.move(to: CGPoint(x: c.x + l * dx, y: c.y))
            p.addLine(to: c)
            p.addLine(to: CGPoint(x: c.x, y: c.y + l * dy))
        }
        return p
    }
}

private struct FocusBrackets: View {
    var body: some View {
        BrightFrame()
            .stroke(Ink.orange, lineWidth: 1.5)
            .frame(width: 64, height: 64)
            .allowsHitTesting(false)
    }
}

// MARK: - Ottica

struct LensBarrel: View {
    @EnvironmentObject private var state: AppState
    let openLens: () -> Void
    let openFilters: () -> Void

    var body: some View {
        let finish = BarrelFinish.of(state.lens, camera: state.camera)
        VStack(spacing: 0) {
            identity(finish)
            if state.lens.isZoom, state.lens.powerZoom == true {
                // sulle compatte lo zoom è a motore, con il bilanciere
                zoomRocker(finish)
            } else if state.lens.isZoom || state.hasFocusRing {
                // dal davanti: la ghiera delle focali e quella delle distanze, affiancate come sugli zoom a due ghiere
                HStack(spacing: 0) {
                    if state.lens.isZoom { zoomRing(finish) }
                    if state.lens.isZoom, state.hasFocusRing { groove }
                    if state.hasFocusRing { focusRing(finish) }
                }
                .frame(height: 59)
            }
            // due ghiere affiancate: a sinistra ciò che scegli tu, a destra l'altra regolazione
            HStack(spacing: 0) {
                switch state.mode {
                case .manual:
                    apertureRing(finish)
                    groove
                    shutterRing(finish)
                case .aperturePriority:
                    apertureRing(finish)
                    groove
                    compensationRing(finish)
                case .shutterPriority:
                    shutterRing(finish)
                    groove
                    compensationRing(finish)
                case .program:
                    plate("PROGRAMMA", "fa tutto la macchina", finish)
                    groove
                    compensationRing(finish)
                case .fixed:
                    plate("ESPOSIZIONE FISSA", "\(Exposure.label(shutter: state.reading.shutter)) · \(Exposure.label(aperture: state.reading.aperture)) — contano la luce e la pellicola", finish)
                }
            }
            .frame(height: 59)
            .guideSpot(.rings)
        }
    }

    /// La gola che separa una ghiera dall'altra.
    private var groove: some View {
        HStack(spacing: 0) {
            Rectangle().fill(.white.opacity(0.10)).frame(width: 0.6)
            Rectangle().fill(.black).frame(width: 2.4)
            Rectangle().fill(.white.opacity(0.10)).frame(width: 0.6)
        }
    }

    /// L'anello frontale con il nome dell'ottica inciso.
    private func identity(_ finish: BarrelFinish) -> some View {
        let equiv = Int(state.format.equivFocal(state.lens.focal).rounded())
        return HStack(spacing: 8) {
            Button(action: openFilters) {
                FilterGlass(filters: state.filters)
            }
            .buttonStyle(.plain)
            .guideSpot(.filters)
            .accessibilityLabel(state.filters.isEmpty ? "Nessun filtro montato. Scegli" : "Filtri montati: \(state.filters.map(\.name).joined(separator: ", "))")

            Button(action: openLens) {
                HStack(spacing: 6) {
                    Din(Names.lens(state.lens).uppercased(), size: 17, color: finish.numerals, tracking: 1.1, shrink: true)
                    if state.camera.hasInterchangeableLenses {
                        Triangle().fill(finish.numerals.opacity(0.6)).frame(width: 7, height: 5).rotationEffect(.degrees(180))
                    }
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .guideSpot(.lens)
            .accessibilityLabel(state.camera.hasInterchangeableLenses ? tr("Ottica: %@. Cambia", Names.lens(state.lens)) : tr("Ottica fissa: %@", Names.lens(state.lens)))

            // sul 35mm la focale è già quella: l'equivalente si scrive solo sugli altri formati
            if abs(Double(equiv) - state.lens.focal) >= 1.5 {
                Din("≈\(equiv)MM", size: 13, color: finish.warning, tracking: 0.4)
                    .fixedSize()
                    .frame(minWidth: 38, alignment: .trailing)
                    .accessibilityLabel(tr("Equivalente a %@ millimetri sul 35mm", "\(equiv)"))
            } else {
                Color.clear.frame(width: 38, height: 1).accessibilityHidden(true)
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 38)
        .background(
            finish == .black
                ? LinearGradient(colors: [Color(white: 0.14), Color(white: 0.05)], startPoint: .top, endPoint: .bottom)
                : LinearGradient(colors: [Color(white: 0.90), Color(white: 0.66)], startPoint: .top, endPoint: .bottom)
        )
        .overlay(BarrelShade(strength: finish == .black ? 0.55 : 0.4))
        .overlay(alignment: .top) {
            // filettatura portafiltri
            VStack(spacing: 0) {
                ForEach(0..<3, id: \.self) { _ in
                    Rectangle().fill(.white.opacity(finish == .black ? 0.16 : 0.7)).frame(height: 0.6)
                    Rectangle().fill(.black.opacity(finish == .black ? 0.9 : 0.4)).frame(height: 0.9)
                }
            }
        }
        .overlay(alignment: .bottom) { Rectangle().fill(.black).frame(height: 1) }
    }

    /// La ghiera delle focali di uno zoom.
    private func zoomRing(_ finish: BarrelFinish) -> some View {
        RingDial(caption: "FOCALE", values: state.lens.zoomStops,
                 selection: Binding(get: { state.lens.focal }, set: { state.zoom(to: $0) }), finish: finish,
                 label: { Exposure.ring(aperture: $0) },
                 color: { $0 == state.lens.zoomStops.first || $0 == state.lens.zoomStops.last ? finish.warning : nil })
    }

    /// La ghiera delle distanze: c'è quando il fuoco si mette a mano. Scorre senza scatti, come un elicoide.
    private func focusRing(_ finish: BarrelFinish) -> some View {
        let near = state.focusNear
        let marks = ManualFocus.engravings(near: near, estimated: state.camera.focusing == .scale,
                                           room: Double(FocusDial.room / FocusDial.travel))
        return FocusDial(caption: "DISTANZA · M", near: near, marks: marks, stops: state.focusStops,
                         diopters: Binding(get: { state.focusDiopters }, set: { state.focusDistance = ManualFocus.meters($0) }),
                         depth: state.focusDepth, finish: finish)
    }

    /// Il bilanciere W/T delle compatte con lo zoom a motore.
    private func zoomRocker(_ finish: BarrelFinish) -> some View {
        let stops = state.lens.zoomStops
        let i = stops.firstIndex(of: state.lens.focal) ?? 0
        return HStack(spacing: 10) {
            zoomKey("W", "Zoom: allarga", -1, enabled: i > 0)
            VStack(spacing: 5) {
                Din("\(Exposure.ring(aperture: state.lens.focal))MM", size: 18, color: finish.numerals, tracking: 0.8)
                HStack(spacing: 0) {
                    ForEach(stops.indices, id: \.self) { j in
                        Rectangle()
                            .fill(j == i ? finish.warning : finish.numerals.opacity(0.45))
                            .frame(width: j == i ? 2.4 : 1, height: j == i ? 9 : 6)
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 9)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(tr("Focale: %@ millimetri", Exposure.ring(aperture: state.lens.focal)))
            zoomKey("T", "Zoom: stringi", 1, enabled: i < stops.count - 1)
        }
        .padding(.horizontal, 10)
        .frame(height: 50)
        .background(finish.ground)
        .overlay(BarrelShade(strength: finish == .black ? 0.6 : 0.4).allowsHitTesting(false))
        .overlay(alignment: .bottom) { Rectangle().fill(.black).frame(height: 1) }
    }

    private func zoomKey(_ letter: String, _ name: String, _ direction: Int, enabled: Bool) -> some View {
        Button {
            if state.zoomStep(direction) { Feel.shared.detent() }
        } label: {
            // a fine corsa il tasto resta un tasto: si spegne solo la lettera
            Din(letter, size: 18, color: .white.opacity(enabled ? 0.92 : 0.38), tracking: 0)
                .frame(width: 60, height: 34)
                .background(RoundedRectangle(cornerRadius: 7).fill(LinearGradient(colors: [Color(white: 0.25), Color(white: 0.09)], startPoint: .top, endPoint: .bottom)))
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(.black.opacity(0.85), lineWidth: 1))
                .overlay(alignment: .top) { RoundedRectangle(cornerRadius: 7).fill(.white.opacity(0.10)).frame(height: 1).padding(.horizontal, 6).padding(.top, 1) }
                .frame(width: 66, height: 48)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .buttonRepeatBehavior(.enabled)
        .allowsHitTesting(enabled)
        .accessibilityLabel(tr(name))
        .accessibilityHint(enabled ? "" : tr("Fine corsa"))
    }

    private func apertureRing(_ finish: BarrelFinish) -> some View {
        RingDial(caption: "DIAFRAMMA", values: state.apertures, selection: $state.aperture, finish: finish,
                 label: { Exposure.ring(aperture: $0) },
                 color: { $0 == state.apertures.last && state.apertures.count > 1 ? finish.warning : nil })
    }

    private func shutterRing(_ finish: BarrelFinish) -> some View {
        RingDial(caption: "TEMPI", values: state.shutters, selection: $state.shutter, finish: finish,
                 label: { Exposure.ring(shutter: $0) },
                 color: { $0 >= 0.75 ? finish.warning : nil })
    }

    private func compensationRing(_ finish: BarrelFinish) -> some View {
        RingDial(caption: "CORREZIONE", values: ControlRings.compensations, selection: $state.compensation, finish: finish,
                 label: { ControlRings.label(compensation: $0) },
                 color: { $0 == 0 ? nil : ($0 > 0 ? finish.warning : (finish == .black ? Color(red: 0.55, green: 0.75, blue: 0.95) : Color(red: 0.10, green: 0.28, blue: 0.62))) })
    }

    private func plate(_ title: String, _ note: String, _ finish: BarrelFinish) -> some View {
        VStack(spacing: 4) {
            Din(title, size: 16, color: finish.numerals.opacity(0.88), tracking: 1.8, shrink: true)
            Text(note)
                .font(.typed(11))
                .foregroundStyle(finish.numerals.opacity(0.6))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(finish.ground)
        .overlay(BarrelShade(strength: finish == .black ? 0.6 : 0.4))
        .overlay(alignment: .bottom) { Rectangle().fill(.black).frame(height: 1) }
    }
}

/// Il vetro del filtro avvitato sull'ottica: mostra il colore di ciò che è montato.
struct FilterGlass: View {
    let filters: [LensFilter]
    var size: CGFloat = 26

    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.02))
            Circle()
                .fill(glass)
                .padding(size * 0.14)
            // un diffusore è un vetro lattiginoso; la vaselina sta solo sul bordo
            if haze > 0 {
                Circle()
                    .fill(RadialGradient(colors: [.white.opacity(0.75 * haze), .white.opacity(0.25 * haze)],
                                         center: .center, startRadius: 0, endRadius: size * 0.36))
                    .padding(size * 0.14)
            }
            if filters.contains(where: { $0.corner > 0 }) {
                Circle()
                    .fill(RadialGradient(colors: [.clear, .clear, .white.opacity(0.8)],
                                         center: .center, startRadius: 0, endRadius: size * 0.36))
                    .padding(size * 0.14)
            }
            // le incisioni del cross screen: una per ogni coppia di raggi
            if let rays = filters.map(\.star).max(), rays >= 2 {
                Path { p in
                    let c = CGPoint(x: size * 0.5, y: size * 0.5), r = size * 0.21
                    for i in 0..<(rays / 2) {
                        let a = CGFloat(i) * .pi / CGFloat(rays / 2) + (rays == 6 ? .pi / 2 : 0)
                        p.move(to: CGPoint(x: c.x - cos(a) * r, y: c.y - sin(a) * r))
                        p.addLine(to: CGPoint(x: c.x + cos(a) * r, y: c.y + sin(a) * r))
                    }
                }
                .stroke(.white.opacity(0.85), lineWidth: 0.9)
            }
            Circle().fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .topLeading, endPoint: .center)).padding(size * 0.14)
            Circle().strokeBorder(LinearGradient(colors: [Color(white: 0.55), Color(white: 0.2)], startPoint: .top, endPoint: .bottom), lineWidth: size * 0.09)
            if filters.count > 1 {
                Din("\(filters.count)", size: size * 0.42, color: .white, tracking: 0)
            }
        }
        .frame(width: size, height: size)
    }

    /// Quanto il vetro è lattiginoso: diffusori e nebbie.
    private var haze: Double {
        let mist = filters.filter { $0.corner == 0 }.map { Double($0.mist) * 0.55 + Double($0.veil) * 0.5 }.max() ?? 0
        return min(1, mist)
    }

    private var glass: AnyShapeStyle {
        guard !filters.isEmpty else { return AnyShapeStyle(Color(white: 0.16)) }
        var rgb = SIMD3<Float>(1, 1, 1)
        var grad: SIMD3<Float>?
        var dark: Float = 0
        for f in filters {
            rgb *= f.rgb
            if let g = f.grad { grad = g }
            if f.rgb == SIMD3<Float>(1, 1, 1) { dark += Float(f.stops) * 0.1 + f.mist * 0.1 + f.polar * 0.25 }
        }
        // il colore è quello che il vetro lascia passare davvero: un seppia è bruno, un R72 quasi nero, un digradante grigio è scuro in alto
        func color(_ v: SIMD3<Float>, _ dim: Float) -> Color {
            let k = 0.92 - min(dim, 0.6)
            return Color(red: Double(v.x * k), green: Double(v.y * k), blue: Double(v.z * k)).opacity(0.9)
        }
        if let grad {
            return AnyShapeStyle(LinearGradient(colors: [color(grad * rgb, 0), color(rgb, dark).opacity(0.25)], startPoint: .top, endPoint: .bottom))
        }
        return AnyShapeStyle(color(rgb, dark))
    }
}

// MARK: - Dorso

struct BodyDeck: View {
    @EnvironmentObject private var state: AppState
    let skin: Skin
    let openProvini: () -> Void
    let openFilm: () -> Void
    let openDarkroom: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 0) {
            PrintsButton(skin: skin, open: openProvini)

            Spacer(minLength: 6)

            VStack(spacing: 6) {
                FilmMemoButton(open: openFilm)
                DevelopmentTapes(open: openDarkroom)
            }

            Spacer(minLength: 6)

            ShutterControl(skin: skin)

            Spacer(minLength: 4)

            WindControl(skin: skin)
        }
        .padding(.horizontal, 12)
        .padding(.top, 13)
        .padding(.bottom, 6)
        .frame(maxWidth: .infinity)
        .background(
            DeckSurface(skin: skin)
                // l'ottica sporge sopra il dorso e gli fa ombra
                .overlay(alignment: .top) { LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom).frame(height: 14) }
                .ignoresSafeArea(edges: .bottom)
        )
        .overlay(alignment: .top) { DeckTrim(skin: skin) }
    }
}

/// Dove appoggia il pollice sulle fotocamere a motore: non c'è nulla da caricare.
struct ThumbRest: View {
    let ink: Color
    let light: Bool
    let label: String

    var body: some View {
        VStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 7)
                .fill(light ? Color.black.opacity(0.10) : Color.black.opacity(0.55))
                .overlay(
                    Canvas { ctx, size in
                        var y: CGFloat = 6
                        while y < size.height - 4 {
                            ctx.fill(Path(roundedRect: CGRect(x: 7, y: y, width: size.width - 14, height: 1.6), cornerRadius: 0.8),
                                     with: .color(light ? .black.opacity(0.22) : .white.opacity(0.13)))
                            ctx.fill(Path(roundedRect: CGRect(x: 7, y: y + 1.6, width: size.width - 14, height: 1), cornerRadius: 0.5),
                                     with: .color(light ? .white.opacity(0.5) : .black.opacity(0.7)))
                            y += 5
                        }
                    }
                )
                .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(light ? .black.opacity(0.18) : .white.opacity(0.10), lineWidth: 0.7))
                .frame(width: 50, height: 36)
            Din(label, size: 10, color: ink.opacity(0.55), tracking: 1.4)
        }
        .frame(width: 70)
        .accessibilityHidden(true)
    }
}

/// Nastro Dymo: lettere bianche in rilievo sulla plastica colorata, come quelli che si attaccavano sul dorso.
struct DymoTape: View {
    let text: String
    var color = Color(red: 0.62, green: 0.07, blue: 0.06)

    var body: some View {
        Text(text.uppercased())
            .font(.custom("HelveticaNeue-Bold", fixedSize: 10))
            .tracking(1.4)
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            // la plastica stirata dal punzone diventa bianca, con i bordi un po' sfumati
            .foregroundStyle(Color(white: 0.96))
            .shadow(color: .white.opacity(0.55), radius: 0.6)
            .shadow(color: .black.opacity(0.5), radius: 0, x: 0.5, y: 0.7)
            .padding(.horizontal, 7)
            .frame(height: 17)
            .background(
                color
                    .overlay(LinearGradient(colors: [.white.opacity(0.28), .clear, .black.opacity(0.22)], startPoint: .top, endPoint: .bottom))
            )
            .clipShape(RoundedRectangle(cornerRadius: 1))
            .rotationEffect(.degrees(-1.2))
            .shadow(color: .black.opacity(0.5), radius: 1.2, y: 1)
    }
}

/// Lo châssis del grande formato: dopo ogni lastra si gira o si cambia.
struct SheetHolder: View {
    var armed: Bool
    var nudge: Int
    var ink: Color = Ink.enamel
    let change: () -> Void
    @State private var pull: CGFloat = 0
    @State private var shake = false
    /// C'è un dito sullo châssis. Torna falso da solo anche se il sistema interrompe il gesto.
    @GestureState private var held = false

    var body: some View {
        VStack(spacing: 5) {
            ZStack(alignment: .top) {
                // il telaio di legno
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(white: 0.16), Color(white: 0.06)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.14), lineWidth: 0.7))
                    .frame(width: 56, height: 40)
                    .offset(y: 14)
                // il volet, con la maniglia: bianca = da esporre, nera = esposta
                VStack(spacing: 0) {
                    RoundedRectangle(cornerRadius: 2)
                        .fill(armed ? Color(white: 0.08) : Color(white: 0.92))
                        .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(LinearGradient(colors: [Color(white: 0.9), Color(white: 0.45)], startPoint: .top, endPoint: .bottom), lineWidth: 1.4))
                        .frame(width: 44, height: 10)
                    Rectangle().fill(Color(white: 0.04)).frame(width: 40, height: 30)
                }
                .offset(x: shake ? 3 : 0, y: 6 - pull)
            }
            .frame(width: 60, height: 54)
            Din(armed ? "CAMBIA LASTRA" : "LASTRA PRONTA", size: 10, color: (armed ? Ink.orange : ink.opacity(0.55)), tracking: 1.2)
        }
        .frame(width: 86)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 2)
                .updating($held) { _, on, _ in on = true }
                // il volet segue il dito in qualunque verso
                .onChanged { g in if armed { pull = min(26, hypot(g.translation.width, g.translation.height)) } }
                .onEnded { _ in
                    if armed, pull > 12 { change() }
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { pull = 0 }
                }
        )
        .onTapGesture { if armed { change() } }
        .onChange(of: held) { _, on in
            if !on, pull != 0 { withAnimation(.spring(response: 0.3, dampingFraction: 0.6)) { pull = 0 } }
        }
        .onChange(of: nudge) { _, _ in
            withAnimation(.easeInOut(duration: 0.07).repeatCount(5, autoreverses: true)) { shake = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { shake = false }
        }
        .accessibilityLabel(armed ? "Cambia lastra" : "Lastra pronta")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if armed { change() } }
    }
}
