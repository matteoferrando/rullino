import SwiftUI

// Le figure dei riti: fogli del libretto d'istruzioni che si animano sopra la macchina.

/// Sopra la macchina, quando c'è un rito da far vedere. Un tocco e si passa oltre.
struct RiteOverlay: View {
    @EnvironmentObject private var state: AppState
    /// Sopra la macchina la figura aspetta che corredo e provini siano chiusi; dentro di loro si vede subito.
    var onCamera = false
    /// A macchina coricata il foglio gira con lei.
    var quarter = 0

    private var shown: Rite? {
        guard let rite = state.rite else { return nil }
        if onCamera, state.openBag != nil || state.showProvini { return nil }
        return rite
    }

    var body: some View {
        let rite = shown
        ZStack {
            if let rite {
                Color.black.opacity(0.62)
                    .ignoresSafeArea()
                    .transition(.opacity)
                RiteCard(rite: rite, frozen: state.riteFrozen)
                    .padding(.horizontal, 18)
                    .rotationEffect(.degrees(quarter == 0 ? 0 : (quarter > 0 ? 90 : -90)))
                    .id(rite.id)
                    .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .animation(.easeOut(duration: 0.24), value: rite)
        .contentShape(Rectangle())
        .onTapGesture { state.endRite() }
        .allowsHitTesting(rite != nil)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: rite.map { $0.title.capitalized + ". " + $0.caption } ?? ""))
        .accessibilityHint(Text("Tocca per saltare"))
        .accessibilityAddTraits(.isButton)
        .accessibilityHidden(rite == nil)
    }
}

/// Il foglio: titolo, figura che si muove, una riga di spiegazione.
struct RiteCard: View {
    let rite: Rite
    /// Nelle prove la figura sta ferma a un punto dato (0…1).
    var frozen: Double? = nil
    @State private var start = Date()

    private var figure: Int {
        switch rite.kind {
        case .load: return 7
        case .dropIn: return 8
        case .rewind: return 21
        case .windOff: return 22
        case .tank: return 31
        case .lab: return 32
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: rite.title)
                    .font(.poster(25))
                    .foregroundStyle(Ink.print)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Spacer(minLength: 8)
                Text(verbatim: "fig. \(figure)")
                    .font(.typed(12))
                    .foregroundStyle(Ink.printSoft)
            }
            Rectangle().fill(Ink.print).frame(height: 1.5).padding(.top, 5)
            TimelineView(.animation(paused: frozen != nil)) { context in
                let p = frozen ?? min(1, max(0, context.date.timeIntervalSince(start) / rite.seconds))
                Canvas { ctx, size in
                    RitePen(ctx: ctx, k: size.width / 300).draw(rite, p)
                }
            }
            .aspectRatio(300.0 / 172, contentMode: .fit)
            .clipped()
            .padding(.top, 10)
            .padding(.bottom, 8)
            Text(verbatim: rite.caption)
                .font(.typed(13))
                .foregroundStyle(Ink.print)
                .lineSpacing(2)
                .fixedSize(horizontal: false, vertical: true)
            Text("TOCCA PER SALTARE")
                .font(.futura(9.5, bold: true))
                .tracking(2)
                .foregroundStyle(Ink.printSoft)
                .frame(maxWidth: .infinity)
                .padding(.top, 12)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 12)
        .frame(maxWidth: 344)
        .background(Paper())
        .compositingGroup()
        .rotationEffect(.degrees(-0.8))
        .shadow(color: .black.opacity(0.6), radius: 14, y: 8)
        .onAppear { start = Date() }
    }
}

// MARK: - La penna

/// Disegna le figure in un riquadro di 300 × 172 unità, a tratto d'inchiostro con poche campiture piatte.
private struct RitePen {
    var ctx: GraphicsContext
    let k: CGFloat

    let ink = Ink.print
    let red = Ink.spot
    let shade = Ink.paperShade
    /// Il supporto della pellicola, visto dal dorso.
    let base = Color(red: 0.34, green: 0.25, blue: 0.18)
    let dark = Color(red: 0.16, green: 0.15, blue: 0.14)

    // MARK: Attrezzi

    func pt(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x * k, y: y * k) }
    func rect(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: x * k, y: y * k, width: w * k, height: h * k) }
    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, r: CGFloat = 0) -> Path {
        Path(roundedRect: rect(x, y, max(w, 0), max(h, 0)), cornerRadius: min(r, max(w, 0) / 2, max(h, 0) / 2) * k)
    }
    func disc(_ x: CGFloat, _ y: CGFloat, _ r: CGFloat) -> Path { Path(ellipseIn: rect(x - r, y - r, r * 2, r * 2)) }
    func line(_ pts: [(CGFloat, CGFloat)], closed: Bool = false) -> Path {
        var p = Path()
        guard let first = pts.first else { return p }
        p.move(to: pt(first.0, first.1))
        for q in pts.dropFirst() { p.addLine(to: pt(q.0, q.1)) }
        if closed { p.closeSubpath() }
        return p
    }
    func fill(_ p: Path, _ c: Color) { ctx.fill(p, with: .color(c)) }
    func stroke(_ p: Path, _ c: Color? = nil, w: CGFloat = 1.3, dash: [CGFloat] = []) {
        ctx.stroke(p, with: .color(c ?? ink), style: StrokeStyle(lineWidth: w, lineCap: .round, lineJoin: .round, dash: dash))
    }
    /// Campitura e contorno.
    func shape(_ p: Path, _ c: Color, w: CGFloat = 1.3) { fill(p, c); stroke(p, w: w) }
    func text(_ s: String, _ x: CGFloat, _ y: CGFloat, size: CGFloat = 8, color: Color? = nil, typed: Bool = false, anchor: UnitPoint = .center) {
        let t = Text(verbatim: s).font(typed ? .typed(size * k, bold: true) : .futura(size * k, bold: true)).foregroundStyle(color ?? ink)
        ctx.draw(t, at: pt(x, y), anchor: anchor)
    }
    /// Una copia della penna spostata, girata, più trasparente.
    func moved(x: CGFloat = 0, y: CGFloat = 0, turn: Double = 0, about: (CGFloat, CGFloat)? = nil, opacity: Double = 1) -> RitePen {
        var c = self
        c.ctx.translateBy(x: x * k, y: y * k)
        if turn != 0 {
            let o = about.map { pt($0.0, $0.1) } ?? .zero
            c.ctx.translateBy(x: o.x, y: o.y)
            c.ctx.rotate(by: .radians(turn))
            c.ctx.translateBy(x: -o.x, y: -o.y)
        }
        c.ctx.opacity *= opacity
        return c
    }
    func clipped(_ p: Path) -> RitePen {
        var c = self
        c.ctx.clip(to: p)
        return c
    }
    /// Quanto è avanzato un tratto del gesto, fra `a` e `b` (0…1), con partenza e arrivo morbidi.
    func seg(_ p: Double, _ a: Double, _ b: Double) -> CGFloat {
        let t = min(1, max(0, (p - a) / (b - a)))
        return CGFloat(t * t * (3 - 2 * t))
    }
    /// Una freccia rossa, per dire da che parte va la pellicola.
    func arrow(from a: (CGFloat, CGFloat), to b: (CGFloat, CGFloat), opacity: Double = 1) {
        guard opacity > 0.01 else { return }
        let pen = moved(opacity: opacity)
        let dx = b.0 - a.0, dy = b.1 - a.1, len = max((dx * dx + dy * dy).squareRoot(), 0.01)
        let ux = dx / len, uy = dy / len
        pen.stroke(pen.line([a, b]), red, w: 1.8)
        pen.fill(pen.line([b, (b.0 - ux * 7 - uy * 3.6, b.1 - uy * 7 + ux * 3.6), (b.0 - ux * 7 + uy * 3.6, b.1 - uy * 7 - ux * 3.6)], closed: true), red)
    }

    // MARK: Le figure

    func draw(_ rite: Rite, _ p: Double) {
        switch rite.kind {
        case .rewind, .windOff, .load: back(rite, p)
        case .dropIn: dropIn(rite, p)
        case .tank: tank(rite, p)
        case .lab: lab(rite, p)
        }
        // il tempo che passa, in fondo alla figura
        fill(box(0, 169.5, 300, 1.6), ink.opacity(0.14))
        fill(box(0, 169.5, 300 * CGFloat(p), 1.6), red)
    }

    /// Il contapose: una finestrella tonda sulla calotta.
    private func counter(_ s: String, x: CGFloat = 250, y: CGFloat = 17, red isRed: Bool = false) {
        shape(disc(x, y, 12.5), Color(red: 0.97, green: 0.96, blue: 0.92))
        text(s, x, y + 0.6, size: s.count > 2 ? 9 : 11.5, color: isRed ? red : ink)
        // la tacca di fede
        fill(line([(x - 2.6, y - 16.5), (x + 2.6, y - 16.5), (x, y - 12.8)], closed: true), ink)
    }

    /// Il dorso aperto, visto da dietro: a sinistra il rullino, in mezzo la finestra, a destra il rocchetto ricevente.
    private func back(_ rite: Rite, _ p: Double) {
        let roll = rite.medium == .rollfilm
        let loading = rite.kind == .load

        // quanto è avanzato ogni tratto del gesto
        let drop = loading ? seg(p, 0.0, 0.2) : 1                      // il rullino scende nel suo vano
        let reach = loading ? seg(p, 0.2, 0.46) : 1                    // la coda arriva al rocchetto
        let door = loading ? seg(p, 0.46, 0.6) : 0                     // il dorso si chiude
        let run = loading ? 0 : CGFloat(min(1, max(0, (p - 0.05) / 0.66)))  // la pellicola scorre
        let leave = loading ? 0 : seg(p, 0.71, 0.86)                   // la coda lascia il rocchetto

        // la calotta, vista da dietro, e il corpo
        shape(box(14, 28, 272, 14, r: 5), shade)
        shape(box(14, 38, 272, 112, r: 9), Color(red: 0.90, green: 0.87, blue: 0.80))
        // i due vani e, in mezzo, la finestra con la tendina
        shape(box(24, 46, 60, 96, r: 4), ink.opacity(0.10), w: 1)
        shape(box(216, 46, 60, 96, r: 4), ink.opacity(0.10), w: 1)
        shape(box(108, 60, 84, 68, r: 2), dark, w: 1)
        stroke(line([(92, 54), (208, 54)]), w: 0.9)
        stroke(line([(92, 134), (208, 134)]), w: 0.9)

        // il rocchetto ricevente, con quanto ci si è avvolto sopra
        let wound: CGFloat = roll ? (loading ? 0 : 7 + 9 * run) : (loading ? 0 : 11 * (1 - run) * (1 - leave))
        shape(box(228, 49, 36, 5, r: 1.5), shade, w: 1)
        shape(box(228, 134, 36, 5, r: 1.5), shade, w: 1)
        shape(box(240, 54, 12, 80, r: 2), shade, w: 1)
        if wound > 0.4 { shape(box(246 - 6 - wound, 55, 12 + wound * 2, 78, r: 2), roll ? rite.ground : base, w: 1) }

        // la pellicola tesa fra i due
        let lip: CGFloat = roll ? 54 : 79
        var x0 = lip, x1 = lip + (240 - lip) * reach
        if !loading {
            if roll { x0 = lip + (240 - lip) * seg(p, 0.42, 0.72) } else { x1 = 240 - (240 - lip) * leave }
        }
        if x1 - x0 > 1 {
            let band = roll ? Color(red: 0.93, green: 0.89, blue: 0.76) : base
            var strip = Path()
            if loading, !roll {
                // la coda: più stretta, tagliata a lingua
                let tongue = min(34, x1 - x0)
                strip = line([(x0, 57), (x1 - tongue, 57), (x1 - tongue + 9, 90), (x1, 90), (x1, 131), (x0, 131)], closed: true)
            } else {
                strip = box(x0, 57, x1 - x0, 74)
            }
            fill(strip, band)
            let inside = clipped(strip)
            if roll {
                // la carta protettiva: una riga lungo il bordo e le frecce di partenza
                inside.stroke(line([(x0, 63), (x1, 63)]), ink.opacity(0.5), w: 0.8)
                inside.stroke(line([(x0, 125), (x1, 125)]), ink.opacity(0.5), w: 0.8)
                let mark = loading ? x1 - 58 : 150 + 120 * run
                inside.fill(line([(mark, 86), (mark + 14, 94), (mark, 102)], closed: true), ink)
                inside.fill(line([(mark - 20, 86), (mark - 6, 94), (mark - 20, 102)], closed: true), ink)
            } else {
                // le perforazioni, che scorrono con la pellicola
                let shift = (loading ? x1 : -run * 150).truncatingRemainder(dividingBy: 8)
                var x = x0 - 16 + shift
                while x < x1 + 8 {
                    inside.fill(box(x, 60, 4, 5, r: 1), Color(red: 0.90, green: 0.87, blue: 0.80))
                    inside.fill(box(x, 123, 4, 5, r: 1), Color(red: 0.90, green: 0.87, blue: 0.80))
                    x += 8
                }
            }
            stroke(strip, w: 1)
        }

        // il rullino nel suo vano
        let item = moved(y: -(1 - drop) * 52, opacity: Double(drop))
        if roll {
            let thick: CGFloat = loading ? 17 : max(0, 9 * (1 - seg(p, 0.05, 0.6)))
            item.shape(item.box(36, 49, 36, 5, r: 1.5), shade, w: 1)
            item.shape(item.box(36, 134, 36, 5, r: 1.5), shade, w: 1)
            item.shape(item.box(48, 54, 12, 80, r: 2), shade, w: 1)
            if thick > 0.4 {
                item.shape(item.box(54 - 6 - thick, 55, 12 + thick * 2, 78, r: 2), rite.ground, w: 1)
                item.fill(item.box(54 - 6 - thick, 86, 12 + thick * 2, 14), rite.accent)
                item.stroke(item.box(54 - 6 - thick, 55, 12 + thick * 2, 78, r: 2), w: 1)
            }
        } else {
            // il caricatore: due fondelli, l'etichetta, il feltro da cui esce la pellicola
            item.shape(item.box(36, 52, 38, 84, r: 4), rite.ground)
            item.fill(item.box(36, 84, 38, 20), rite.accent)
            item.shape(item.box(36, 52, 38, 9, r: 3), dark, w: 1)
            item.shape(item.box(36, 127, 38, 9, r: 3), dark, w: 1)
            item.stroke(item.box(36, 52, 38, 84, r: 4))
            item.shape(item.box(49, 45, 12, 7, r: 1.5), shade, w: 1)
            item.shape(item.box(73, 56, 6, 76, r: 1.5), dark, w: 1)
        }

        if loading {
            // il dorso che si chiude sopra tutto, da destra
            if door > 0.01 {
                let w = 272 * door
                let panel = box(286 - w, 38, w, 112, r: 9)
                shape(panel, Color(red: 0.24, green: 0.22, blue: 0.20))
                let hatch = clipped(panel)
                var x: CGFloat = 286 - w - 120
                while x < 290 {
                    hatch.stroke(hatch.line([(x, 150), (x + 112, 38)]), Color.white.opacity(0.07), w: 1)
                    x += 9
                }
                // il mirino, sul dorso
                if door > 0.55 { shape(box(286 - w + 122, 30, 26, 12, r: 2), dark, w: 1) }
                // nel portamemo la linguetta della scatola: così ci si ricorda che cosa c'è dentro
                let memo = seg(p, 0.6, 0.7)
                if memo > 0.01 {
                    let tab = moved(y: -10 * (1 - memo), opacity: Double(memo))
                    tab.shape(tab.box(122, 74, 56, 40, r: 1.5), rite.ground, w: 1)
                    tab.fill(tab.box(122, 100, 56, 9), rite.accent)
                    tab.stroke(tab.box(122, 74, 56, 40, r: 1.5), w: 1)
                    stroke(box(118, 70, 64, 48, r: 2), Color.white.opacity(0.35), w: 1.2)
                }
            }
            // la leva di carica, due volte; poi il contapose va sull'uno
            let first = seg(p, 0.62, 0.72) - seg(p, 0.72, 0.78), second = seg(p, 0.82, 0.92) - seg(p, 0.92, 0.98)
            let swing = Double(max(first, second)) * 0.95
            let lever = moved(turn: -swing, about: (272, 30))
            lever.shape(lever.box(268, 22, 30, 7, r: 3.5), shade)
            shape(disc(272, 26, 5), shade)
            counter(p < 0.72 ? "S" : (p < 0.92 ? "•" : "1"), x: 232, red: p >= 0.92)
        } else {
            // la manovella sopra il rullino (o la manopola di avanzamento sopra il ricevente)
            let turning = roll ? Double(seg(p, 0.05, 0.72)) : Double(run + leave) / 2
            let angle = turning * 2 * .pi * (roll ? 3 : 5)
            let cx: CGFloat = roll ? 246 : 55, cy: CGFloat = 21
            shape(disc(cx, cy, 10), shade)
            let arm = moved(turn: roll ? angle : -angle, about: (cx, cy))
            arm.stroke(arm.line([(cx, cy), (cx + 13, cy)]), w: 2.4)
            arm.shape(arm.disc(cx + 13, cy, 3.2), dark, w: 1)
            // da che parte va
            let going = Double(1 - seg(p, 0.74, 0.9))
            if roll { arrow(from: (112, 160), to: (190, 160), opacity: going) } else { arrow(from: (190, 160), to: (112, 160), opacity: going) }
            if roll {
                // la fascetta che sigilla il rullo esposto
                let seal = seg(p, 0.76, 0.92)
                if seal > 0.01 {
                    let band = moved(opacity: Double(seal))
                    band.shape(band.box(246 - 6 - wound - 1, 86, 12 + wound * 2 + 2, 15, r: 1), red, w: 1)
                    band.text("✓", 246, 93.5, size: 9, color: Ink.paper)
                }
                counter(p < 0.6 ? "\(max(rite.frames, 1))" : "•", x: 150)
            } else {
                let left = Int((Double(rite.frames) * Double(1 - run)).rounded())
                counter(leave >= 1 ? "S" : "\(left)", x: 232, red: leave >= 1)
            }
        }
    }

    /// Cartuccia, pacco di istantanee o châssis: entrano nella macchina tutti interi.
    private func dropIn(_ rite: Rite, _ p: Double) {
        moved(y: -9).dropInside(rite, p)
    }

    private func dropInside(_ rite: Rite, _ p: Double) {
        let slide = seg(p, 0.05, 0.38)
        // il corpo, con il vano aperto
        shape(box(52, 46, 196, 106, r: 10), Color(red: 0.90, green: 0.87, blue: 0.80))
        shape(box(52, 36, 196, 14, r: 5), shade)
        shape(box(78, 62, 144, 76, r: 5), dark, w: 1)

        switch rite.medium {
        case .cartridge:
            let item = moved(y: -(1 - slide) * 40, opacity: Double(min(1, slide * 2.4)))
            item.shape(item.box(92, 72, 116, 44, r: 3), rite.ground)
            item.shape(item.box(84, 66, 34, 60, r: 9), rite.ground)
            item.shape(item.box(182, 66, 34, 60, r: 9), rite.ground)
            item.fill(item.box(118, 73, 64, 42), rite.ground)
            item.shape(item.box(133, 80, 34, 22, r: 2), dark, w: 1)
            item.fill(item.box(84, 106, 132, 7), rite.accent)
            let door = seg(p, 0.5, 0.68)
            if door > 0.01 { shape(box(78, 62, 144 * door, 76, r: 5), Color(red: 0.24, green: 0.22, blue: 0.20)) }
            counter(p < 0.8 ? "•" : "1", x: 226, y: 26, red: p >= 0.8)
        case .holder:
            // lo châssis entra di fianco, fra il vetro smerigliato e il corpo
            let item = moved(x: (1 - slide) * 70, opacity: Double(min(1, slide * 2.4)))
            item.shape(item.box(84, 56, 132, 88, r: 2), Color(red: 0.50, green: 0.33, blue: 0.20))
            item.shape(item.box(94, 66, 112, 68, r: 1), dark, w: 1)
            item.shape(item.box(216, 78, 12, 44, r: 2), shade, w: 1)
            arrow(from: (284, 100), to: (256, 100), opacity: Double(1 - seg(p, 0.3, 0.45)))
            // il volet che si sfila: adesso la lastra vede l'ottica
            let pull = seg(p, 0.55, 0.9)
            if pull > 0.01 {
                shape(box(96, 66 - 46 * pull, 108, 68, r: 1), Color(red: 0.24, green: 0.22, blue: 0.20), w: 1)
                shape(box(128, 58 - 46 * pull, 44, 9, r: 2), shade, w: 1)
                arrow(from: (60, 96), to: (60, 60), opacity: Double(pull * (1 - seg(p, 0.85, 0.97))))
            }
        default:
            // il pacco di istantanee: entra da sotto, e la macchina sputa il cartoncino nero
            let item = moved(y: (1 - slide) * 30, opacity: Double(min(1, slide * 2.4)))
            item.shape(item.box(86, 68, 128, 64, r: 3), rite.ground)
            item.fill(item.box(86, 116, 128, 9), rite.accent)
            item.shape(item.box(98, 76, 104, 34, r: 1), dark, w: 1)
            item.stroke(item.box(86, 68, 128, 64, r: 3))
            let door = seg(p, 0.42, 0.56)
            if door > 0.01 { shape(box(78, 62, 144, 76 * door, r: 5), Color(red: 0.24, green: 0.22, blue: 0.20)) }
            let out = seg(p, 0.6, 0.92)
            if out > 0.01 {
                shape(box(90, 142, 120, 24 * out, r: 1), dark, w: 1)
                arrow(from: (232, 146), to: (232, 166), opacity: Double(out * (1 - seg(p, 0.9, 0.99))))
            }
            counter(p < 0.9 ? "•" : "\(max(rite.frames, 1))", x: 226, y: 26, red: p >= 0.9)
        }
    }

    /// La tank: si versa il bagno, si capovolge, si guarda l'orologio.
    private func tank(_ rite: Rite, _ p: Double) {
        // il misurino che versa
        let tilt = Double(seg(p, 0.03, 0.14) - seg(p, 0.3, 0.4)) * 1.15
        let level = seg(p, 0.1, 0.33)
        let jug = moved(turn: tilt, about: (96, 44))
        jug.fill(jug.line([(58, 42 + 26 * level), (96, 42 + 26 * level), (92, 92), (62, 92)], closed: true), rite.bath.opacity(0.85))
        jug.stroke(jug.line([(56, 40), (62, 92), (92, 92), (98, 40)]), w: 1.4)
        for i in 0..<4 { jug.stroke(jug.line([(63, 82 - CGFloat(i) * 10), (70, 82 - CGFloat(i) * 10)]), w: 0.8) }
        if tilt > 0.75, level < 0.98 {
            var stream = Path()
            stream.move(to: pt(104, 50))
            stream.addQuadCurve(to: pt(150, 40), control: pt(140, 30))
            stroke(stream, rite.bath, w: 3)
        }

        // la tank, che si capovolge due volte
        let u = min(1, max(0, (p - 0.44) / 0.46))
        let s = sin(.pi * u * 2)
        let t = moved(turn: .pi * s * s, about: (150, 96))
        t.shape(t.box(116, 58, 68, 78, r: 7), shade)
        // rivelatore, poi l'arresto giallino, il fissaggio quasi limpido, l'acqua del lavaggio
        let baths = [rite.bath, Color(red: 0.86, green: 0.76, blue: 0.34), Color(red: 0.80, green: 0.80, blue: 0.70), Color(red: 0.62, green: 0.76, blue: 0.84)]
        let body = t.clipped(t.box(116, 58, 68, 78, r: 7))
        body.fill(body.box(116, 136 - 76 * level, 68, 76 * level), baths[min(3, Int(p * 4))].opacity(0.75))
        // la spirale con la pellicola
        for r in [8, 14, 20, 26] as [CGFloat] { t.stroke(t.disc(150, 99, r), ink.opacity(0.55), w: 0.9) }
        t.shape(t.box(147, 66, 6, 64, r: 2), dark, w: 0.8)
        t.stroke(t.box(116, 58, 68, 78, r: 7))
        t.shape(t.box(134, 50, 32, 9, r: 2), dark, w: 1)
        t.shape(t.box(126, 42, 48, 10, r: 3), dark, w: 1)

        // l'orologio
        shape(disc(238, 80, 25), Color(red: 0.97, green: 0.96, blue: 0.92))
        for i in 0..<12 {
            let a = Double(i) / 12 * 2 * .pi
            let r0: CGFloat = i % 3 == 0 ? 19 : 21.5
            stroke(line([(238 + r0 * CGFloat(sin(a)), 80 - r0 * CGFloat(cos(a))), (238 + 23.5 * CGFloat(sin(a)), 80 - 23.5 * CGFloat(cos(a)))]), w: i % 3 == 0 ? 1.4 : 0.8)
        }
        let hand = p * 2 * .pi
        stroke(line([(238, 80), (238 + 18 * CGFloat(sin(hand)), 80 - 18 * CGFloat(cos(hand)))]), red, w: 1.8)
        fill(disc(238, 80, 2.4), ink)
        shape(box(233, 48, 10, 7, r: 2), shade, w: 1)

        // i quattro bagni, uno dopo l'altro
        let steps = [tr("RIVELATORE"), tr("ARRESTO"), tr("FISSAGGIO"), tr("LAVAGGIO")]
        let now = min(3, Int(p * 4))
        for (i, name) in steps.enumerated() {
            let x = 40 + CGFloat(i) * 73.3
            text(name, x, 151, size: 7.2, color: i == now ? ink : ink.opacity(i < now ? 0.5 : 0.3))
            if i == now { fill(box(x - 22, 157, 44, 1.8), ink) }
        }
    }

    /// La busta del laboratorio: dentro il rullino, e in mano la matrice col numero.
    private func lab(_ rite: Rite, _ p: Double) {
        let kraft = Color(red: 0.80, green: 0.68, blue: 0.48)
        // il rullino scende nella busta
        let drop = seg(p, 0.04, 0.36)
        let item = moved(y: -34 + 64 * drop, opacity: Double(1 - seg(p, 0.3, 0.4)))
        item.shape(item.box(104, 14, 30, 50, r: 4), rite.ground)
        item.fill(item.box(104, 32, 30, 13), rite.accent)
        item.shape(item.box(104, 14, 30, 7, r: 3), dark, w: 1)
        item.shape(item.box(104, 57, 30, 7, r: 3), dark, w: 1)
        item.stroke(item.box(104, 14, 30, 50, r: 4))

        // la busta
        shape(box(40, 40, 160, 110, r: 2), kraft)
        text(tr("LABORATORIO"), 52, 56, size: 9.5, anchor: .leading)
        fill(box(52, 64, 136, 1.4), ink)
        text("N. " + rite.ticket, 52, 78, size: 12, typed: true, anchor: .leading)
        for (i, name) in [tr("sviluppo"), tr("provini"), tr("stampe")].enumerated() {
            let y = 96 + CGFloat(i) * 15
            stroke(box(54, y - 4, 8, 8), w: 1)
            if i < 2 { stroke(line([(55.5, y), (57.5, y + 2.5), (61, y - 3)]), red, w: 1.6) }
            text(name, 68, y, size: 9, color: ink.opacity(0.8), typed: true, anchor: .leading)
        }

        // la matrice, che si strappa lungo la perforazione
        let tear = seg(p, 0.42, 0.68)
        let stub = moved(x: 20 * tear, y: 5 * tear, turn: Double(tear) * 0.13, about: (228, 95))
        stub.shape(stub.box(200, 40, 58, 110, r: 2), kraft)
        stub.text(tr("RITIRO"), 229, 58, size: 8.5)
        stub.fill(stub.box(210, 66, 38, 1.2), ink)
        stub.text("N.", 229, 84, size: 10, typed: true)
        stub.text(rite.ticket, 229, 100, size: 13, color: red, typed: true)
        stroke(line([(200, 42), (200, 148)]), ink.opacity(tear > 0.02 ? 0.25 : 0.7), w: 1, dash: [2.5, 3])

        // il timbro del banco
        let stamp = seg(p, 0.76, 0.86)
        if stamp > 0.01 {
            let s = moved(turn: -0.14, about: (152, 124), opacity: Double(stamp) * 0.9)
            s.stroke(s.box(112, 113, 80, 20, r: 2), red, w: 1.8)
            s.text(tr("ACCETTATO"), 152, 123.5, size: 9.5, color: red)
        }
    }
}
