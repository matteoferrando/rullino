import SwiftUI

/// Una ghiera vista di fronte. Scorre in orizzontale, si ferma a scatti sui valori incisi,
/// e i numeri si stringono verso i bordi come su un vero cilindro che gira.
struct RingDial: View {
    let caption: String
    let values: [Double]
    @Binding var selection: Double
    var finish: BarrelFinish = .black
    let label: (Double) -> String
    var color: (Double) -> Color? = { _ in nil }

    private let cell: CGFloat = 47
    private let index: CGFloat = 13
    private let ring: CGFloat = 46
    /// Metà dell'arco di barilotto che si vede, in radianti.
    private let arc: CGFloat = 1.05
    @State private var position: Double?

    var body: some View {
        VStack(spacing: 0) {
            indexRing
            GeometryReader { geo in
                let width = geo.size.width
                // raggio del barilotto: il bordo dello schermo è a `arc` radianti dall'asse
                let radius = (width / 2) / sin(arc)
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: 0) {
                        ForEach(values, id: \.self) { v in
                            notch(v)
                                .frame(width: cell, height: ring)
                                // oltre il primo e l'ultimo valore la ghiera continua, senza incisioni
                                .overlay(alignment: .leading) { if v == values.first { blank.offset(x: -cell * 5) } }
                                .overlay(alignment: .trailing) { if v == values.last { blank.offset(x: cell * 5) } }
                                .visualEffect { content, proxy in
                                    // la fascia è avvolta sul cilindro: al centro è piana, verso i bordi si stringe e gira dietro
                                    let flat = proxy.frame(in: .named("ghiera")).midX - width / 2
                                    let a = max(-1.5, min(1.5, flat / radius))
                                    return content
                                        .scaleEffect(x: max(0.02, cos(a)), y: 1)
                                        .offset(x: radius * sin(a) - flat)
                                        .opacity(0.35 + 0.65 * max(0, cos(a * 1.25)))
                                }
                                .contentShape(Rectangle())
                                .onTapGesture { withAnimation(.snappy(duration: 0.25)) { position = v } }
                                .id(v)
                        }
                    }
                    .scrollTargetLayout()
                }
                .coordinateSpace(.named("ghiera"))
                .scrollTargetBehavior(.viewAligned)
                .scrollPosition(id: $position, anchor: .center)
                .contentMargins(.horizontal, max(0, (width - cell) / 2), for: .scrollContent)
                .background(finish.ground)
                .overlay(BarrelShade(strength: finish == .black ? 1 : 0.62))
            }
            .frame(height: ring)
        }
        .overlay(alignment: .bottom) { Rectangle().fill(.black).frame(height: 1) }
        .onAppear { position = selection }
        .onChange(of: position) { _, new in
            // la ghiera è passata su un'altra tacca sotto il dito: si sente e si ascolta
            if let new, new != selection {
                selection = new
                Feel.shared.detent()
            }
        }
        .onChange(of: selection) { _, new in
            if position != new { position = new }
        }
        .onChange(of: values) { _, _ in position = selection }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(caption.capitalized)
        .accessibilityValue(label(selection))
        .accessibilityAdjustableAction { direction in
            guard let i = values.firstIndex(of: selection) else { return }
            let j = direction == .increment ? i + 1 : i - 1
            if values.indices.contains(j) { selection = values[j] }
        }
    }

    /// L'anello fisso con il punto di fede: la ghiera gli scorre sotto.
    private var indexRing: some View {
        ZStack {
            (finish == .black ? Color(white: 0.085) : Color(white: 0.80))
            BarrelShade(strength: finish == .black ? 0.8 : 0.5)
            HStack {
                Text(caption)
                    .font(.futura(7, bold: true))
                    .tracking(1.6)
                    .foregroundStyle(finish.caption.opacity(0.9))
                Spacer()
            }
            .padding(.leading, 14)
            // punto di fede
            VStack(spacing: 0) {
                Rectangle().fill(finish == .black ? Ink.enamel : Color(white: 0.1)).frame(width: 1.6, height: 5)
                Triangle().fill(finish.warning).frame(width: 9, height: 6).rotationEffect(.degrees(180))
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .offset(y: 3)
        }
        .frame(height: index)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(finish == .black ? 0.10 : 0.5)).frame(height: 0.6) }
        .zIndex(1)
    }

    /// Cinque tacche senza numeri.
    private var blank: some View {
        HStack(spacing: 0) {
            ForEach(0..<5, id: \.self) { _ in notch(nil).frame(width: cell, height: ring) }
        }
        .frame(width: cell * 5, height: ring)
        .allowsHitTesting(false)
    }

    /// Un valore della ghiera, con il suo tratto di presa zigrinata.
    private func notch(_ v: Double?) -> some View {
        VStack(spacing: 0) {
            ZStack {
                finish == .black ? Color(white: 0.03) : Color(white: 0.56)
                // presa a tacche: zigrinatura interrotta da una gola liscia a ogni valore
                Knurl(pitch: 2.5,
                      light: finish == .black ? .white.opacity(0.26) : .white.opacity(0.7),
                      dark: finish == .black ? .black.opacity(0.9) : .black.opacity(0.34))
                    .padding(.horizontal, 4.5)
            }
            .frame(height: 13)
            Rectangle().fill(.black.opacity(finish == .black ? 1 : 0.55)).frame(height: 1)
            Rectangle().fill(.white.opacity(finish == .black ? 0.07 : 0.5)).frame(height: 0.6)
            ZStack {
                finish.ground
                if let v { Din(label(v), size: 26, color: color(v) ?? finish.numerals, tracking: 0.3) }
            }
        }
        // un filo più largo della cella: le giunture non si vedono quando la ghiera si incurva
        .frame(width: cell + 1.5)
    }
}

struct Triangle: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: r.midX, y: r.minY))
        p.addLine(to: CGPoint(x: r.maxX, y: r.maxY))
        p.addLine(to: CGPoint(x: r.minX, y: r.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - Pulsante di scatto

/// Pulsante di scatto tornito, con il collare zigrinato e la filettatura per lo scatto flessibile.
struct ShutterButton: View {
    var hardware: Skin.Hardware = .chrome
    var locked: Bool
    /// L'otturatore è aperto (posa B): il pulsante resta giù.
    var held = false
    /// Il pulsante scende.
    let down: () -> Void
    /// Il pulsante risale: in posa B è qui che l'otturatore si richiude.
    let up: () -> Void
    /// Il dito è sul pulsante. Torna falso da solo anche se il sistema interrompe il gesto.
    @GestureState private var pressed = false
    /// Da dove è partito il tocco che ha già scattato: ogni tocco scatta una volta sola.
    @State private var firedFrom: CGPoint?

    private var metal: [Color] {
        switch hardware {
        case .chrome, .red: return [Color(white: 0.97), Color(white: 0.74), Color(white: 0.42)]
        case .black: return [Color(white: 0.34), Color(white: 0.17), Color(white: 0.06)]
        case .brass: return [Color(red: 0.99, green: 0.88, blue: 0.56), Color(red: 0.80, green: 0.62, blue: 0.28), Color(red: 0.45, green: 0.31, blue: 0.10)]
        }
    }
    /// Il bottoncino a fungo avvitato sullo scatto: rosso sulle macchine di metallo, come usa chi scatta a pellicola.
    private var cap: [Color] {
        switch hardware {
        case .chrome, .red: return [Color(red: 1.0, green: 0.42, blue: 0.30), Color(red: 0.84, green: 0.14, blue: 0.09), Color(red: 0.45, green: 0.04, blue: 0.03)]
        default: return metal
        }
    }
    private var soft: Bool { hardware == .chrome || hardware == .red }

    var body: some View {
        ZStack {
            // ombra della sede
            Circle().fill(.black.opacity(0.8)).blur(radius: 7).offset(x: 2, y: 7).padding(-3)
            // collare
            Circle().fill(AngularGradient(colors: [metal[0], metal[2], metal[1], metal[2], metal[0], metal[2], metal[1], metal[2], metal[0]],
                                          center: .center, angle: .degrees(-50)))
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r1 = size.width / 2 - 0.8, r0 = r1 - 6.5
                for i in 0..<84 {
                    let a = Double(i) / 84 * 2 * .pi
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + r0 * cos(a), y: c.y + r0 * sin(a)))
                    p.addLine(to: CGPoint(x: c.x + r1 * cos(a), y: c.y + r1 * sin(a)))
                    ctx.stroke(p, with: .color(.black.opacity(0.42)), lineWidth: 1.25)
                }
            }
            Circle().strokeBorder(.black.opacity(0.7), lineWidth: 1)
            Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .clear], startPoint: .top, endPoint: .center), lineWidth: 1).padding(7.5)
            // gola
            Circle().fill(.black.opacity(0.9)).padding(10)
            // pulsante
            Group {
                Circle().fill(RadialGradient(colors: [cap[0], cap[1], cap[2]], center: UnitPoint(x: 0.36, y: 0.26), startRadius: 1, endRadius: 50))
                if soft {
                    // smalto lucido: un riflesso morbido in alto, il bordo in ombra
                    Ellipse().fill(LinearGradient(colors: [.white.opacity(0.55), .white.opacity(0)], startPoint: .top, endPoint: .bottom))
                        .frame(width: 34, height: 18).offset(y: -15).blur(radius: 2)
                    Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.45), .black.opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.4)
                } else {
                    Circle().fill(AngularGradient(colors: [.white.opacity(0.35), .clear, .black.opacity(0.22), .clear, .white.opacity(0.28), .clear,
                                                           .black.opacity(0.22), .clear, .white.opacity(0.35)], center: .center, angle: .degrees(-35)))
                    Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .black.opacity(0.45)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                    // filettatura
                    Circle().fill(RadialGradient(colors: [.black, Color(white: 0.16)], center: .center, startRadius: 0, endRadius: 8)).frame(width: 15, height: 15)
                    Circle().strokeBorder(Color(white: 0.55).opacity(0.8), lineWidth: 0.8).frame(width: 15, height: 15)
                    Circle().strokeBorder(Color(white: 0.4).opacity(0.7), lineWidth: 0.6).frame(width: 10, height: 10)
                }
            }
            .padding(13)
            .scaleEffect(pressed || held ? 0.94 : 1)
            .brightness(pressed || held ? -0.12 : 0)
        }
        .frame(width: 90, height: 90)
        .saturation(locked ? 0.6 : 1)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($pressed) { _, on, _ in on = true }
                .onChanged { g in
                    if firedFrom != g.startLocation {
                        firedFrom = g.startLocation
                        down()
                    }
                }
                .onEnded { _ in firedFrom = nil }
        )
        // il rilascio arriva di qui anche quando il sistema interrompe il gesto: l'otturatore non resta mai aperto per sbaglio
        .onChange(of: pressed) { _, on in
            if !on {
                firedFrom = nil
                up()
            }
        }
        .animation(.easeOut(duration: 0.08), value: pressed)
        .accessibilityLabel("Scatto")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction {
            down()
            up()
        }
    }
}

// MARK: - Leva di carica

/// Leva di carica: segue il dito in qualunque verso; un tocco o un colpetto bastano a farle finire la corsa.
/// Poi torna da sola.
struct WindLever: View {
    var hardware: Skin.Hardware = .chrome
    var armed: Bool          // true = la pellicola deve avanzare
    var nudge: Int
    let wind: () -> Void

    @State private var angle: Double = 0
    @State private var lastTick = 0
    @State private var shake = false
    /// La leva sta finendo la corsa da sola.
    @State private var stroking = false
    /// Da dove è partito il gesto che ha già fatto avanzare la pellicola: il resto di quel trascinamento non conta.
    @State private var spentFrom: CGPoint?
    /// C'è un dito sulla leva. Torna falso da solo anche se il sistema interrompe il gesto.
    @GestureState private var held = false
    private let travel: Double = 112

    /// La leva finisce la corsa da sola, dente dopo dente, e la pellicola avanza.
    private func stroke(from start: Double) {
        guard !stroking else { return }
        stroking = true
        let time = 0.06 + 0.24 * max(0, travel - start) / travel
        let first = Int(start / 16) + 1, last = Int(travel / 16)
        if first <= last {
            for n in first...last {
                let when = time * Double(n - first + 1) / Double(last - first + 2)
                DispatchQueue.main.asyncAfter(deadline: .now() + when) { Feel.shared.ratchet() }
            }
        }
        withAnimation(.easeOut(duration: time)) { angle = travel }
        DispatchQueue.main.asyncAfter(deadline: .now() + time + 0.04) {
            wind()
            lastTick = 0
            stroking = false
            withAnimation(.spring(response: 0.32, dampingFraction: 0.6)) { angle = 0 }
        }
    }

    private var metal: [Color] {
        hardware == .black ? [Color(white: 0.36), Color(white: 0.18), Color(white: 0.07)]
                           : [Color(white: 0.98), Color(white: 0.76), Color(white: 0.46)]
    }

    var body: some View {
        ZStack(alignment: .trailing) {
            // braccio con il pollice di plastica
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(LinearGradient(colors: metal, startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().strokeBorder(.black.opacity(0.5), lineWidth: 0.7))
                    .overlay(alignment: .top) { Capsule().fill(.white.opacity(0.55)).frame(height: 1.2).padding(.horizontal, 8).padding(.top, 1.6) }
                    .frame(width: 58, height: 10)
                    .padding(.leading, 10)
                Capsule()
                    .fill(LinearGradient(colors: [Color(white: 0.20), Color(white: 0.05)], startPoint: .top, endPoint: .bottom))
                    .overlay(Capsule().strokeBorder(.white.opacity(0.16), lineWidth: 0.8))
                    .overlay(Knurl(pitch: 3.2, light: .white.opacity(0.07), dark: .clear).padding(.horizontal, 6).padding(.vertical, 3.5).clipShape(Capsule()))
                    .frame(width: 27, height: 16)
            }
            .frame(width: 70, height: 16, alignment: .leading)
            .padding(.trailing, 13)
            .shadow(color: .black.opacity(0.65), radius: 3, x: 1, y: 4)
            .rotationEffect(.degrees(angle + (armed ? 12 : -8) + (shake ? 5 : 0)), anchor: UnitPoint(x: 0.85, y: 0.5))

            // mozzo
            ZStack {
                Circle().fill(.black.opacity(0.6)).offset(y: 2).blur(radius: 2)
                Circle().fill(AngularGradient(colors: [metal[0], metal[2], metal[1], metal[2], metal[0], metal[2], metal[1], metal[2], metal[0]],
                                              center: .center, angle: .degrees(-40)))
                Circle().strokeBorder(.black.opacity(0.6), lineWidth: 0.8)
                Circle().strokeBorder(.black.opacity(0.28), lineWidth: 0.8).padding(4.5)
                Screw(size: 9, angle: 20 + angle * 0.9, brass: hardware == .brass)
            }
            .frame(width: 29, height: 29)
        }
        .frame(width: 86, height: 66, alignment: .trailing)
        .overlay(alignment: .topTrailing) {
            // spia: rossa quando c'è da caricare
            Circle()
                .fill(armed ? Ink.red : Color(white: 0.12))
                .overlay(Circle().strokeBorder(.black.opacity(0.6), lineWidth: 0.6))
                .shadow(color: armed ? Ink.red.opacity(0.8) : .clear, radius: 3)
                .frame(width: 6, height: 6)
                .offset(x: -1, y: 4)
        }
        // il bersaglio è più largo del disegno, ma non verso il pulsante di scatto
        .padding(EdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 12))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($held) { _, on, _ in on = true }
                .onChanged { g in
                    guard !stroking, spentFrom != g.startLocation else { return }
                    // conta quanto si è mosso il dito, in qualunque verso: la leva lo segue
                    let reach = Double(hypot(g.translation.width, g.translation.height))
                    guard armed else {
                        // già carica: cede appena e si ferma, come una leva bloccata
                        angle = min(9, reach * 0.3)
                        return
                    }
                    let a = min(travel, reach * 1.7)
                    angle = a
                    let tick = Int(a / 16)
                    if tick > lastTick { Feel.shared.ratchet() }
                    lastTick = tick
                    if a >= travel {
                        spentFrom = g.startLocation
                        stroke(from: a)
                    }
                }
                .onEnded { g in
                    // basta toccarla o darle un colpetto: la leva finisce il giro da sola
                    if armed, !stroking, spentFrom != g.startLocation { stroke(from: angle) }
                    spentFrom = nil
                }
        )
        .padding(EdgeInsets(top: -10, leading: 0, bottom: -10, trailing: -12))
        .onChange(of: held) { _, on in
            // dito alzato o gesto interrotto: la leva non resta mai a metà corsa
            guard !on else { return }
            spentFrom = nil
            if !stroking {
                lastTick = 0
                withAnimation(.spring(response: 0.3, dampingFraction: 0.58)) { angle = 0 }
            }
        }
        .onChange(of: nudge) { _, _ in
            withAnimation(.easeInOut(duration: 0.07).repeatCount(5, autoreverses: true)) { shake = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { shake = false }
        }
        .animation(.spring(response: 0.3, dampingFraction: 0.6), value: armed)
        .accessibilityLabel(armed ? "Leva di carica: fai avanzare la pellicola" : "Leva di carica")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if armed { wind() } }
    }
}

// MARK: - Rotella

/// Rotella di avanzamento: sporge dal dorso e si fa girare col pollice finché non si blocca.
struct ThumbWheel: View {
    var armed: Bool
    var nudge: Int
    var ink: Color = Ink.enamel
    let wind: () -> Void

    @State private var turn: CGFloat = 0
    @State private var phase: CGFloat = 0
    @State private var lastTick = 0
    @State private var shake = false
    /// La rotella sta finendo il giro da sola.
    @State private var spinning = false
    /// Da dove è partito il gesto che ha già fatto avanzare la pellicola.
    @State private var spentFrom: CGPoint?
    /// C'è un dito sulla rotella. Torna falso da solo anche se il sistema interrompe il gesto.
    @GestureState private var held = false
    private let travel: CGFloat = 84

    /// La rotella finisce il giro da sola, un dente alla volta, e la pellicola avanza.
    private func spin(from start: CGFloat) {
        guard !spinning else { return }
        spinning = true
        let time = 0.08 + 0.26 * Double(max(0, travel - start) / travel)
        let first = Int(start / 9) + 1, last = Int(travel / 9)
        if first <= last {
            for n in first...last {
                let when = time * Double(n - first + 1) / Double(last - first + 2)
                DispatchQueue.main.asyncAfter(deadline: .now() + when) {
                    turn = min(travel, CGFloat(n) * 9)
                    Feel.shared.wheelTick()
                }
            }
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + time + 0.04) {
            phase += travel
            turn = 0
            lastTick = 0
            spinning = false
            wind()
        }
    }

    var body: some View {
        VStack(spacing: 5) {
            Canvas { ctx, size in
                // la rotella è un cilindro visto di taglio: i denti si stringono verso i bordi
                let r = size.width / 2 - 1, cx = size.width / 2
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(white: 0.11)))
                let pitch: CGFloat = 0.21
                let shift = ((turn + phase) / r).truncatingRemainder(dividingBy: pitch)
                var a = -CGFloat.pi / 2 - shift
                while a < .pi / 2 {
                    if a > -.pi / 2 {
                        let x = cx + r * sin(a), w = max(0.4, 2.6 * cos(a))
                        ctx.fill(Path(CGRect(x: x - w / 2, y: 0, width: w, height: size.height)), with: .color(.white.opacity(0.20)))
                        ctx.fill(Path(CGRect(x: x + w / 2, y: 0, width: w * 0.8, height: size.height)), with: .color(.black.opacity(0.75)))
                    }
                    a += pitch
                }
            }
            .frame(width: 72, height: 25)
            .overlay(BarrelShade(strength: 0.9))
            .clipShape(RoundedRectangle(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(.black.opacity(0.85), lineWidth: 1.2))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(.white.opacity(0.16), lineWidth: 0.7).padding(-1))
            .offset(x: shake ? 3 : 0)
            HStack(spacing: 4) {
                Circle()
                    .fill(armed ? Ink.red : Color(white: 0.2))
                    .shadow(color: armed ? Ink.red.opacity(0.8) : .clear, radius: 3)
                    .frame(width: 5, height: 5)
                Din("◂ AVANZA", size: 10, color: ink.opacity(armed ? 0.85 : 0.4), tracking: 1.3)
            }
        }
        .frame(width: 86, height: 66)
        .padding(EdgeInsets(top: 10, leading: 0, bottom: 10, trailing: 12))
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .updating($held) { _, on, _ in on = true }
                .onChanged { g in
                    guard armed, !spinning, spentFrom != g.startLocation else { return }
                    // la rotella gira per quanto si muove il pollice, da qualunque parte
                    turn = min(travel, hypot(g.translation.width, g.translation.height))
                    let tick = Int(turn / 9)
                    if tick > lastTick { Feel.shared.wheelTick() }
                    lastTick = tick
                    if turn >= travel {
                        spentFrom = g.startLocation
                        spin(from: turn)
                    }
                }
                .onEnded { g in
                    // basta toccarla o darle un colpetto: finisce il giro da sola
                    if armed, !spinning, spentFrom != g.startLocation { spin(from: turn) }
                    spentFrom = nil
                }
        )
        .padding(EdgeInsets(top: -10, leading: 0, bottom: -10, trailing: -12))
        .onChange(of: held) { _, on in
            // dito alzato o gesto interrotto: la rotella non resta mai a metà giro
            guard !on else { return }
            spentFrom = nil
            if !spinning {
                lastTick = 0
                withAnimation(.easeOut(duration: 0.2)) { turn = 0 }
            }
        }
        .onChange(of: nudge) { _, _ in
            withAnimation(.easeInOut(duration: 0.07).repeatCount(5, autoreverses: true)) { shake = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { shake = false }
        }
        .accessibilityLabel(armed ? "Rotella di avanzamento: fai avanzare la pellicola" : "Rotella di avanzamento")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if armed { wind() } }
    }
}

// MARK: - Contapose

/// Finestrella del contapose: una lente sopra il disco numerato.
/// Come conta una fotocamera: il 35mm parte da «S», le istantanee dicono quante pose restano.
enum CounterStyle { case start, plain, countdown }

struct FrameCounter: View {
    let exposed: Int
    let total: Int
    var hardware: Skin.Hardware = .chrome
    var style: CounterStyle = .start

    /// Il numero sotto l'indice.
    private var shown: Int { style == .countdown ? total - exposed : exposed }
    private var step: Int { style == .countdown ? -1 : 1 }

    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.04))
            // disco numerato
            ZStack {
                RadialGradient(colors: [Color(red: 0.97, green: 0.96, blue: 0.91), Color(red: 0.80, green: 0.78, blue: 0.72)], center: .center, startRadius: 0, endRadius: 24)
                HStack(spacing: 4) {
                    figure(shown - step, small: true)
                    figure(shown, small: false)
                    figure(shown + step, small: true)
                }
                .fixedSize()
                .id(exposed)
                .transition(.asymmetric(insertion: .move(edge: .trailing), removal: .move(edge: .leading)).combined(with: .opacity))
            }
            .clipShape(Circle())
            .padding(4.5)
            // indice
            Triangle().fill(Ink.red).frame(width: 6, height: 5).rotationEffect(.degrees(180)).offset(y: -15.5)
            // lente d'ingrandimento
            Circle()
                .fill(LinearGradient(stops: [.init(color: .white.opacity(0.7), location: 0), .init(color: .white.opacity(0.0), location: 0.45),
                                             .init(color: .black.opacity(0.0), location: 0.7), .init(color: .black.opacity(0.22), location: 1)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .padding(4.5)
            Circle().strokeBorder(.black.opacity(0.8), lineWidth: 1).padding(3.5)
            Circle().strokeBorder(rim, lineWidth: 2.6)
        }
        .frame(width: 46, height: 46)
        .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1.5)
        .animation(.spring(response: 0.35, dampingFraction: 0.75), value: exposed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(style == .countdown ? "Pose rimaste: \(shown) di \(total)" : "Pose scattate: \(exposed) di \(total)")
    }

    private var rim: LinearGradient {
        switch hardware {
        case .brass: return LinearGradient(colors: [Color(red: 0.55, green: 0.40, blue: 0.16), Color(red: 0.98, green: 0.86, blue: 0.52)], startPoint: .top, endPoint: .bottom)
        case .black: return LinearGradient(colors: [Color(white: 0.10), Color(white: 0.36)], startPoint: .top, endPoint: .bottom)
        default: return LinearGradient(colors: [Color(white: 0.40), Color(white: 0.98)], startPoint: .top, endPoint: .bottom)
        }
    }

    @ViewBuilder private func figure(_ n: Int, small: Bool) -> some View {
        if n < 0 || n > total {
            Color.clear.frame(width: 12, height: 10)
        } else {
            let warn = style == .countdown ? n == 0 : (n == total || (n == 0 && style == .start))
            Din(n == 0 && style == .start ? "S" : "\(n)", size: small ? 12 : 21,
                color: (warn ? Ink.red : Ink.steel).opacity(small ? 0.5 : 1), tracking: 0)
                .frame(minWidth: small ? 12 : 18)
        }
    }
}

/// Finestrella rossa: nelle macchine a rullo senza contapose il numero si legge sulla carta protettiva.
struct RedWindow: View {
    let exposed: Int
    let total: Int

    var body: some View {
        ZStack {
            Circle().fill(Color(white: 0.03))
            ZStack {
                Color(red: 0.07, green: 0.02, blue: 0.02)
                VStack(spacing: 1) {
                    Text("▸ ▸").font(.futura(6, bold: true)).tracking(2)
                    Din("\(min(exposed + 1, total))", size: 19, color: .white, tracking: 0)
                }
                .foregroundStyle(.white)
                .id(exposed)
                .transition(.asymmetric(insertion: .move(edge: .bottom), removal: .move(edge: .top)))
            }
            .clipShape(Circle())
            .padding(5)
            // vetro rosso
            Circle().fill(RadialGradient(colors: [Color(red: 0.95, green: 0.12, blue: 0.08).opacity(0.72), Color(red: 0.5, green: 0.02, blue: 0.02).opacity(0.9)],
                                         center: .center, startRadius: 2, endRadius: 22)).padding(5).blendMode(.multiply)
            Circle().fill(Color(red: 0.9, green: 0.08, blue: 0.05).opacity(0.32)).padding(5)
            Circle().fill(LinearGradient(colors: [.white.opacity(0.4), .clear], startPoint: .topLeading, endPoint: .center)).padding(5)
            Circle().strokeBorder(LinearGradient(colors: [Color(white: 0.12), Color(white: 0.42)], startPoint: .top, endPoint: .bottom), lineWidth: 3)
        }
        .frame(width: 46, height: 46)
        .animation(.easeInOut(duration: 0.45), value: exposed)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Finestrella rossa: posa \(min(exposed + 1, total)) di \(total)")
    }
}

// MARK: - Selettore dei modi

/// Ghiera dei modi di esposizione: porta incisi soltanto quelli che la fotocamera ha.
/// Un tocco la fa scattare sul modo successivo; trascinandola gira.
struct ModeDial: View {
    let modes: [ExposureMode]
    let selection: ExposureMode
    let label: (ExposureMode) -> String
    var hardware: Skin.Hardware = .chrome
    let select: (ExposureMode) -> Void

    /// Un quarto di giro per modo: le lettere stanno larghe, quella scelta è grande e dritta sotto l'indice.
    private let step: Double = 90
    /// Il modo da cui è partito il trascinamento in corso, con il punto in cui è cominciato.
    @State private var dragStart: (from: CGPoint, index: Int)?

    private var index: Int { modes.firstIndex(of: selection) ?? 0 }
    private var metal: [Color] {
        switch hardware {
        case .black: return [Color(white: 0.36), Color(white: 0.17), Color(white: 0.06)]
        case .brass: return [Color(red: 0.99, green: 0.88, blue: 0.56), Color(red: 0.80, green: 0.62, blue: 0.28), Color(red: 0.45, green: 0.31, blue: 0.10)]
        default: return [Color(white: 0.98), Color(white: 0.74), Color(white: 0.42)]
        }
    }

    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.55)).blur(radius: 2.5).offset(y: 2.5)
            // bordo zigrinato
            Circle().fill(AngularGradient(colors: [metal[0], metal[2], metal[1], metal[2], metal[0], metal[2], metal[1], metal[2], metal[0]],
                                          center: .center, angle: .degrees(-50)))
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let r1 = size.width / 2 - 0.6, r0 = r1 - 4.6
                for i in 0..<64 {
                    let a = Double(i) / 64 * 2 * .pi
                    var p = Path()
                    p.move(to: CGPoint(x: c.x + r0 * cos(a), y: c.y + r0 * sin(a)))
                    p.addLine(to: CGPoint(x: c.x + r1 * cos(a), y: c.y + r1 * sin(a)))
                    ctx.stroke(p, with: .color(.black.opacity(0.45)), lineWidth: 1.2)
                }
            }
            .rotationEffect(.degrees(-Double(index) * step))
            Circle().strokeBorder(.black.opacity(0.65), lineWidth: 0.8)
            // faccia nera con le lettere smaltate
            ZStack {
                Circle().fill(RadialGradient(colors: [Color(white: 0.15), Color(white: 0.045)], center: UnitPoint(x: 0.4, y: 0.3), startRadius: 0, endRadius: 30))
                Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.28), .black.opacity(0.6)], startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
                ForEach(Array(modes.enumerated()), id: \.offset) { i, m in
                    let text = label(m), on = m == selection
                    Din(text, size: text.count > 1 ? 15.5 : 18.5, color: on ? (m == .manual ? Ink.enamel : Ink.orange) : Ink.enamel.opacity(0.55), tracking: 0)
                        .scaleEffect(on ? 1 : 0.68)
                        .offset(y: -13.5)
                        .rotationEffect(.degrees(Double(i) * step))
                }
                .rotationEffect(.degrees(-Double(index) * step))
                Circle().fill(RadialGradient(colors: [Color(white: 0.5), Color(white: 0.12)], center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: 4)).frame(width: 6, height: 6)
            }
            .padding(4.8)
            // punto di fede sulla calotta
            Triangle().fill(Ink.red).frame(width: 7, height: 5.5).rotationEffect(.degrees(180)).offset(y: -30)
        }
        .frame(width: 56, height: 56)
        .padding(.top, 4)
        .contentShape(Rectangle())
        .onTapGesture {
            guard modes.count > 1 else { return }
            select(modes[(index + 1) % modes.count])
            Feel.shared.modeClick()
        }
        .gesture(
            DragGesture(minimumDistance: 6)
                .onChanged { g in
                    guard modes.count > 1 else { return }
                    // un gesto interrotto non lascia in giro il punto di partenza di quello prima
                    if dragStart?.from != g.startLocation { dragStart = (g.startLocation, index) }
                    let start = dragStart?.index ?? index
                    let target = max(0, min(modes.count - 1, start - Int((g.translation.width / 26).rounded())))
                    if target != index {
                        select(modes[target])
                        Feel.shared.modeClick()
                    }
                }
                .onEnded { _ in dragStart = nil }
        )
        .animation(.spring(response: 0.28, dampingFraction: 0.62), value: selection)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Modo di esposizione")
        .accessibilityValue(selection.title)
        .accessibilityAdjustableAction { direction in
            let j = direction == .increment ? index + 1 : index - 1
            if modes.indices.contains(j) { select(modes[j]) }
        }
    }
}

// MARK: - Interruttori a slitta

/// Un interruttore a slitta inciso sul corpo: flash, autoscatto, doppia esposizione.
struct SlideSwitch: View {
    let label: String
    let on: Bool
    /// Una spia accanto alla scritta (la lampadina di pronto del flash): nil = non c'è.
    var lamp: Lamp? = nil
    /// Una cifra a segmenti accanto alla scritta (i secondi dell'autoscatto).
    var digits: String? = nil
    let toggle: () -> Void

    enum Lamp { case off, charging, ready }

    var body: some View {
        Button {
            Feel.shared.slide()
            toggle()
        } label: {
            HStack(spacing: 6) {
                if let lamp { bulb(lamp) }
                Din(label, size: 11.5, color: Ink.enamel.opacity(on ? 0.95 : 0.62), tracking: 1.3)
                if let digits {
                    Din(digits, size: 13, color: Ink.led, tracking: 0.5)
                        .shadow(color: Ink.led.opacity(0.8), radius: 3)
                        .frame(minWidth: 12)
                }
                track
            }
            .padding(.horizontal, 4)
            .frame(height: 30)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(on ? "acceso" : "spento")
        .accessibilityAddTraits(.isButton)
    }

    private var track: some View {
        ZStack(alignment: on ? .trailing : .leading) {
            // la gola: dove la slitta si è spostata si vede la vernice arancio
            Capsule().fill(Color(white: 0.02))
            Capsule().fill(Ink.orange).padding(2).opacity(on ? 1 : 0)
            Capsule().strokeBorder(LinearGradient(colors: [.black, Color(white: 0.34)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
            RoundedRectangle(cornerRadius: 2.2)
                .fill(LinearGradient(colors: [Color(white: 0.92), Color(white: 0.62), Color(white: 0.36)], startPoint: .top, endPoint: .bottom))
                .overlay(
                    HStack(spacing: 1.6) {
                        ForEach(0..<3, id: \.self) { _ in Rectangle().fill(.black.opacity(0.45)).frame(width: 0.9) }
                    }
                    .padding(.vertical, 2)
                )
                .overlay(RoundedRectangle(cornerRadius: 2.2).strokeBorder(.black.opacity(0.6), lineWidth: 0.6))
                .frame(width: 14, height: 11)
                .padding(.horizontal, 1.5)
                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
        }
        .frame(width: 29, height: 14)
        .animation(.spring(duration: 0.16), value: on)
    }

    private func bulb(_ lamp: Lamp) -> some View {
        let lit = lamp == .ready
        return Circle()
            .fill(RadialGradient(colors: lit ? [Color(red: 1, green: 0.86, blue: 0.55), Ink.orange] : [Color(red: 0.42, green: 0.20, blue: 0.06), Color(red: 0.16, green: 0.07, blue: 0.02)],
                                 center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: 4))
            .overlay(Circle().strokeBorder(.black.opacity(0.7), lineWidth: 0.7))
            .frame(width: 7, height: 7)
            .shadow(color: lit ? Ink.orange.opacity(0.9) : .clear, radius: 4)
            .opacity(lamp == .charging ? 0.75 : 1)
            .animation(.easeOut(duration: 0.25), value: lit)
    }
}
