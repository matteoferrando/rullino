import SwiftUI

/// La ghiera delle distanze. Non va a scatti: scorre come un elicoide, in proporzione alle diottrie, con le distanze
/// incise dove cadono davvero (fitte verso l'infinito, larghe da vicino). Sul punto di fede porta la scala
/// della profondità di campo al diaframma di lavoro, come le ottiche vere.
struct FocusDial: View {
    let caption: String
    /// La distanza minima dell'ottica, in metri: il fondo corsa.
    let near: Double
    /// Le distanze incise, in metri, dalla minima all'infinito.
    let marks: [Double]
    /// Le distanze su cui si ferma chi la gira un passo alla volta (VoiceOver).
    let stops: [Double]
    /// Dove sta la ghiera, in diottrie (0 = infinito).
    @Binding var diopters: Double
    /// Metà della profondità di campo al diaframma di lavoro, in diottrie.
    var depth: Double = 0
    var finish: BarrelFinish = .black

    /// Quanti punti scorre la fascia dalla distanza minima all'infinito: poco più di due schermi, come i tre quarti
    /// di giro di un elicoide.
    static let travel: CGFloat = 900
    /// Lo spazio che serve a un numero inciso.
    static let room: CGFloat = 46

    private let index: CGFloat = 13
    private let ring: CGFloat = 46
    private let grip: CGFloat = 13
    /// Metà dell'arco di barilotto che si vede, in radianti.
    private let arc: CGFloat = 1.05
    /// Dove stava la ghiera quando il dito l'ha presa.
    @State private var grabbed: Double?

    private var top: Double { max(ManualFocus.diopters(near), 0.0001) }

    /// Dove sta la ghiera, detto a voce: «1,5 m», oppure «∞».
    private var spoken: String {
        let text = ManualFocus.reading(ManualFocus.meters(diopters))
        return text == "∞" ? text : text + " m"
    }

    var body: some View {
        let perDiopter = Self.travel / CGFloat(top)
        GeometryReader { geo in
            let width = geo.size.width
            // raggio del barilotto: il bordo dello schermo è a `arc` radianti dall'asse
            let radius = (width / 2) / sin(arc)
            VStack(spacing: 0) {
                indexRing(width: width, radius: radius, perDiopter: perDiopter)
                band(width: width, radius: radius, perDiopter: perDiopter)
            }
        }
        .frame(height: index + ring)
        .overlay(alignment: .bottom) { Rectangle().fill(.black).frame(height: 1) }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Distanza")
        .accessibilityValue(spoken)
        .accessibilityAdjustableAction { direction in
            // un passo alla volta, sulle distanze incise: «incrementa» va verso l'infinito
            guard let i = stops.firstIndex(of: ManualFocus.nearest(to: diopters, in: stops)) else { return }
            let j = direction == .increment ? i + 1 : i - 1
            if stops.indices.contains(j) { diopters = ManualFocus.diopters(stops[j]) }
        }
    }

    /// Dove finisce sullo schermo un punto della fascia che, srotolata, starebbe a `flat` punti dal punto di fede:
    /// la fascia è avvolta sul cilindro, al centro è piana, verso i bordi si stringe e gira dietro.
    private func wrap(_ flat: CGFloat, width: CGFloat, radius: CGFloat) -> (x: CGFloat, squeeze: CGFloat, light: Double)? {
        let a = flat / radius
        guard abs(a) < 1.5 else { return nil }
        return (width / 2 + radius * sin(a), max(0.02, cos(a)), 0.35 + 0.65 * Double(max(0, cos(a * 1.25))))
    }

    // MARK: La fascia che gira

    private func band(width: CGFloat, radius: CGFloat, perDiopter: CGFloat) -> some View {
        let here = CGFloat(diopters)
        // metà della profondità di campo, in punti lungo il barilotto
        let reach = min(width / 2 - 3, radius * sin(min(1.3, CGFloat(depth) * perDiopter / radius)))
        return ZStack(alignment: .topLeading) {
            finish.ground
            // presa zigrinata: scorre insieme ai numeri
            Canvas { ctx, size in
                let pitch: CGFloat = 2.5
                let light = finish == .black ? Color.white.opacity(0.26) : Color.white.opacity(0.7)
                let dark = finish == .black ? Color.black.opacity(0.9) : Color.black.opacity(0.34)
                ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(finish == .black ? Color(white: 0.03) : Color(white: 0.56)))
                let phase = (here * perDiopter).truncatingRemainder(dividingBy: pitch)
                let count = Int(radius * 1.5 / pitch) + 1
                for i in -count...count {
                    let flat = CGFloat(i) * pitch + phase
                    guard let w = wrap(flat, width: width, radius: radius) else { continue }
                    let a = pitch * 0.42 * w.squeeze, b = pitch * 0.58 * w.squeeze
                    ctx.fill(Path(CGRect(x: w.x, y: 0, width: a, height: size.height)), with: .color(light))
                    ctx.fill(Path(CGRect(x: w.x + a, y: 0, width: b, height: size.height)), with: .color(dark))
                }
            }
            .frame(width: width, height: grip)
            Rectangle().fill(.black.opacity(finish == .black ? 1 : 0.55)).frame(width: width, height: 1).offset(y: grip)
            Rectangle().fill(.white.opacity(finish == .black ? 0.07 : 0.5)).frame(width: width, height: 0.6).offset(y: grip + 1)
            ForEach(marks, id: \.self) { meters in
                let flat = (here - CGFloat(ManualFocus.diopters(meters))) * perDiopter
                if let w = wrap(flat, width: width, radius: radius) {
                    engraving(meters)
                        .scaleEffect(x: w.squeeze, y: 1)
                        .opacity(w.light)
                        .position(x: w.x, y: grip + 1.6 + (ring - grip - 1.6) / 2)
                        .onTapGesture { withAnimation(.snappy(duration: 0.25)) { turn(to: ManualFocus.diopters(meters)) } }
                }
            }
            BarrelShade(strength: finish == .black ? 1 : 0.62)
                .frame(width: width, height: ring)
                .allowsHitTesting(false)
            // scala della profondità di campo, ferma sotto il punto di fede: le distanze che le passano sotto vengono nitide
            if reach >= 7 {
                ZStack(alignment: .top) {
                    Rectangle().fill(finish.warning).frame(width: reach * 2, height: 1.4)
                    HStack(spacing: 0) {
                        Rectangle().fill(finish.warning).frame(width: 1.4, height: 5.5)
                        Spacer(minLength: 0)
                        Rectangle().fill(finish.warning).frame(width: 1.4, height: 5.5)
                    }
                }
                .frame(width: reach * 2, height: 5.5)
                .position(x: width / 2, y: 5 + 2.75)
                .allowsHitTesting(false)
            }
        }
        .frame(width: width, height: ring)
        .clipped()
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 1)
                .onChanged { g in
                    let from = grabbed ?? diopters
                    if grabbed == nil { grabbed = from }
                    // la fascia segue il dito: verso sinistra si va all'infinito
                    turn(to: from + Double(g.translation.width / perDiopter))
                }
                .onEnded { _ in grabbed = nil }
        )
    }

    /// Una distanza incisa, con il suo trattino.
    private func engraving(_ meters: Double) -> some View {
        let edge = meters == marks.first || meters == marks.last
        return ZStack(alignment: .top) {
            Din(ManualFocus.label(meters), size: 25, color: edge ? finish.warning : finish.numerals, tracking: 0.3)
                .fixedSize()
                .frame(height: ring - grip - 1.6)
            Rectangle().fill(edge ? finish.warning : finish.numerals.opacity(0.75)).frame(width: 1.3, height: 3.5)
        }
        .frame(width: Self.room)
        .contentShape(Rectangle())
    }

    private func turn(to wanted: Double) {
        let next = min(max(wanted, 0), top)
        guard next != diopters else { return }
        // a fondo corsa la ghiera batte
        if next == 0 || next == top { Feel.shared.detent() }
        diopters = next
    }

    // MARK: L'anello fisso

    /// L'anello fisso con il punto di fede: la ghiera gli scorre sotto.
    private func indexRing(width: CGFloat, radius: CGFloat, perDiopter: CGFloat) -> some View {
        ZStack {
            (finish == .black ? Color(white: 0.085) : Color(white: 0.80))
            BarrelShade(strength: finish == .black ? 0.8 : 0.5)
            // la scritta ha per sé la metà di sinistra: sulle ghiere strette si rimpicciolisce, sotto il punto di fede non va
            HStack(spacing: 0) {
                Text(caption)
                    .font(.futura(7, bold: true))
                    .tracking(1.6)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    .foregroundStyle(finish.caption.opacity(0.9))
                    .padding(.leading, 14)
                    .padding(.trailing, 9)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Color.clear.frame(maxWidth: .infinity)
            }
            // punto di fede
            VStack(spacing: 0) {
                Rectangle().fill(finish == .black ? Ink.enamel : Color(white: 0.1)).frame(width: 1.6, height: 5)
                Triangle().fill(finish.warning).frame(width: 9, height: 6).rotationEffect(.degrees(180))
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .offset(y: 3)
        }
        .frame(width: width, height: index)
        .overlay(alignment: .top) { Rectangle().fill(.white.opacity(finish == .black ? 0.10 : 0.5)).frame(height: 0.6) }
        .zIndex(1)
    }
}
