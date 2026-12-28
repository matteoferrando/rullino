import SwiftUI

/// Come la fotocamera mostra l'esposizione: dipende dalla sua epoca.
enum MeterDisplay {
    /// Galvanometro ad ago: fino a metà anni '70.
    case needle
    /// Diodi rossi: dalla fine degli anni '70.
    case led
    /// Cristalli liquidi: dagli anni '90.
    case lcd
    /// Solo una spia: le automatiche che non dicono altro.
    case lamp
    /// Nessun esposimetro in macchina: si legge quello a mano.
    case handheld

    private static let needles: Set<String> = ["nikon-fm3a", "nikon-fe2", "olympus-om-2n", "praktica-mtl-5", "pentax-67"]
    private static let diodes: Set<String> = ["pentax-mx", "contax-s2", "plaubel-makina-67"]
    private static let crystals: Set<String> = ["nikon-f3", "olympus-om-4ti", "canon-t90"]

    static func of(_ c: Camera) -> MeterDisplay {
        if c.meter == "none" || c.fixedExposure != nil { return .handheld }
        if needles.contains(c.id) { return .needle }
        if diodes.contains(c.id) { return .led }
        if crystals.contains(c.id) { return .lcd }
        if c.modes == ["P"] && c.type != "slr" { return c.year >= 1990 && c.type == "compact" ? .lcd : .lamp }
        if c.meter == "selenium" || c.year < 1977 { return .needle }
        // i telemetri sono rimasti ai diodi anche quando le reflex avevano già i cristalli liquidi
        if c.type == "rangefinder" || c.type == "mf-rangefinder" { return .led }
        if c.meter == "matrix" || c.year >= 1989 { return .lcd }
        return .led
    }
}

/// La striscia sotto il vetro: tempo, esposimetro, diaframma.
struct MeterStrip: View {
    @EnvironmentObject private var state: AppState

    var body: some View {
        let r = state.reading
        let mode = state.mode
        let auto = mode != .manual && mode != .fixed
        // gli automatismi regolano in continuo: si legge il valore tondo più vicino
        let shutter = Exposure.label(shutter: auto ? Exposure.nearest(r.shutter, in: Exposure.shutterSteps) : r.shutter)
        let aperture = Exposure.label(aperture: mode == .program || mode == .shutterPriority ? Exposure.rounded(aperture: r.aperture) : r.aperture)
        // la lettera del modo compare solo dove c'è una scelta da ricordare
        let letter = state.availableModes.count > 1 ? state.label(for: mode) : ""

        Group {
            switch MeterDisplay.of(state.camera) {
            case .led: LEDReadout(letter: auto ? letter : "", shutter: shutter, aperture: aperture, delta: r.delta, busy: state.developing > 0)
            case .needle: NeedleReadout(letter: letter, shutter: shutter, aperture: aperture, delta: r.delta, busy: state.developing > 0, handheld: false)
            case .handheld: NeedleReadout(letter: letter, shutter: shutter, aperture: aperture, delta: r.delta, busy: state.developing > 0, handheld: true)
            case .lcd: LCDReadout(letter: letter, shutter: shutter, aperture: aperture, delta: r.delta, busy: state.developing > 0)
            case .lamp: LampReadout(shutter: shutter, aperture: aperture, miss: r.delta - state.compensation, busy: state.developing > 0)
            }
        }
        .frame(height: 34)
        .frame(maxWidth: .infinity)
        .background(Color.black)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(mode.title). Tempo \(shutter), diaframma \(aperture), esposizione \(String(format: "%+.1f", r.delta)) stop")
    }
}

/// Lucina accesa mentre uno scatto è in sviluppo.
private struct DevelopingLamp: View {
    var color = Ink.orange
    @State private var on = false

    var body: some View {
        Circle()
            .fill(color)
            .frame(width: 6, height: 6)
            .shadow(color: color, radius: 4)
            .opacity(on ? 1 : 0.25)
            .onAppear { withAnimation(.easeInOut(duration: 0.5).repeatForever()) { on = true } }
            .accessibilityLabel("Sviluppo in corso")
    }
}

// MARK: - Diodi

private struct LEDReadout: View {
    let letter: String
    let shutter: String
    let aperture: String
    let delta: Double
    let busy: Bool

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 5) {
                if !letter.isEmpty { led(letter, size: 12, color: Ink.ledGreen) }
                led(shutter, size: 17)
            }
            .frame(width: 96, alignment: .leading)
            Spacer(minLength: 0)
            scale
            Spacer(minLength: 0)
            HStack(spacing: 6) {
                if busy { DevelopingLamp() }
                led(aperture, size: 17)
            }
            .frame(width: 96, alignment: .trailing)
        }
        .padding(.horizontal, 16)
    }

    private func led(_ text: String, size: CGFloat, color: Color = Ink.led) -> some View {
        Text(text)
            .font(.dinAlt(size))
            .foregroundStyle(color)
            .shadow(color: color.opacity(0.9), radius: 3.5)
            .shadow(color: color.opacity(0.35), radius: 9)
            .lineLimit(1)
            .fixedSize()
    }

    /// Il cerchio verde al centro è l'esposizione giusta.
    private var scale: some View {
        HStack(spacing: 7) {
            sign("−", lit: delta < -2.25)
            ForEach(-4...4, id: \.self) { i in
                let v = Double(i) / 2
                let on = abs(delta - v) < 0.25 || (i == -4 && delta < -2) || (i == 4 && delta > 2)
                if i == 0 {
                    Circle()
                        .strokeBorder(on ? Ink.ledGreen : Ink.led.opacity(0.22), lineWidth: 1.8)
                        .frame(width: 11, height: 11)
                        .shadow(color: on ? Ink.ledGreen : .clear, radius: 4)
                } else {
                    RoundedRectangle(cornerRadius: 1)
                        .fill(on ? Ink.led : Ink.led.opacity(i % 2 == 0 ? 0.26 : 0.14))
                        .frame(width: 3, height: i % 2 == 0 ? 11 : 6)
                        .shadow(color: on ? Ink.led : .clear, radius: 4)
                }
            }
            sign("+", lit: delta > 2.25)
        }
    }

    private func sign(_ s: String, lit: Bool) -> some View {
        Text(s)
            .font(.dinAlt(15))
            .foregroundStyle(lit ? Ink.led : Ink.led.opacity(0.4))
            .shadow(color: lit ? Ink.led : .clear, radius: 4)
            .frame(width: 10)
    }
}

// MARK: - Ago

private struct NeedleReadout: View {
    let letter: String
    let shutter: String
    let aperture: String
    let delta: Double
    let busy: Bool
    /// Esposimetro a mano, con la sua cellula al selenio.
    let handheld: Bool

    var body: some View {
        HStack(spacing: 8) {
            if handheld { SeleniumCell().frame(width: 30, height: 20) }
            HStack(spacing: 4) {
                if !letter.isEmpty, !handheld { Din(letter, size: 12, color: Ink.orange, tracking: 0) }
                Din(shutter, size: 18, color: Ink.enamel, tracking: 0.3)
            }
            .frame(width: handheld ? 62 : 84, alignment: handheld ? .trailing : .leading)
            NeedleGauge(delta: delta, range: handheld ? 3 : 2)
                .frame(maxWidth: .infinity)
                .frame(height: 24)
            HStack(spacing: 6) {
                Din(aperture, size: 18, color: Ink.enamel, tracking: 0.3)
                if busy { DevelopingLamp() }
            }
            .frame(width: handheld ? 62 : 84, alignment: handheld ? .leading : .trailing)
        }
        .padding(.horizontal, 14)
    }
}

/// La finestrella illuminata con l'ago del galvanometro.
private struct NeedleGauge: View {
    let delta: Double
    var range: Double = 2

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let clamped = max(-range - 0.35, min(range + 0.35, delta))
            ZStack(alignment: .top) {
                // vetrino opalino
                LinearGradient(colors: [Color(red: 0.97, green: 0.94, blue: 0.82), Color(red: 0.84, green: 0.79, blue: 0.62)], startPoint: .top, endPoint: .bottom)
                Canvas { ctx, size in
                    let ink = Color(red: 0.10, green: 0.09, blue: 0.07)
                    let cx = size.width / 2, step = size.width * 0.40 / range
                    for i in Int(-range * 2)...Int(range * 2) where i != 0 {
                        let x = cx + CGFloat(i) / 2 * step
                        let tall = i % 2 == 0
                        ctx.fill(Path(CGRect(x: x - 0.5, y: size.height - (tall ? 8 : 4.5), width: 1, height: tall ? 8 : 4.5)), with: .color(ink.opacity(tall ? 0.85 : 0.5)))
                    }
                    // la tacca dell'esposizione giusta: una forcella in cui l'ago deve entrare
                    ctx.fill(Path(CGRect(x: cx - 6.5, y: size.height - 11, width: 2.4, height: 11)), with: .color(ink))
                    ctx.fill(Path(CGRect(x: cx + 4.1, y: size.height - 11, width: 2.4, height: 11)), with: .color(ink))
                    ctx.draw(Text("−").font(.dinAlt(12)).foregroundColor(ink), at: CGPoint(x: 8, y: 7))
                    ctx.draw(Text("+").font(.dinAlt(12)).foregroundColor(Color(red: 0.72, green: 0.10, blue: 0.06)), at: CGPoint(x: size.width - 8, y: 7))
                }
                // ago
                // l'ago ha il perno sotto la finestrella: se ne vede soltanto la punta
                Rectangle()
                    .fill(Color(red: 0.05, green: 0.04, blue: 0.03))
                    .frame(width: 1.5, height: h * 7)
                    .shadow(color: .black.opacity(0.35), radius: 0.5, x: 1.2, y: 0)
                    .rotationEffect(.radians(atan(clamped * (w * 0.40 / range) / (h * 1.75))), anchor: .bottom)
                    .offset(y: -h * 4.4)
                    .animation(.interpolatingSpring(stiffness: 55, damping: 5.5), value: delta)
                // riflesso del vetro
                LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center)
            }
            .frame(width: w, height: h, alignment: .top)
            .clipShape(RoundedRectangle(cornerRadius: 2.5))
            .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(.black.opacity(0.85), lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: 3.5).strokeBorder(.white.opacity(0.16), lineWidth: 0.8).padding(-1))
        }
    }
}

/// Cellula al selenio dietro la sua lente a nido d'ape.
private struct SeleniumCell: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.30, green: 0.33, blue: 0.38)))
            let r: CGFloat = 2.6
            var row = 0
            var y: CGFloat = 1
            while y < size.height + r {
                var x: CGFloat = row % 2 == 0 ? 1 : 1 + r
                while x < size.width + r {
                    let cell = CGRect(x: x - r + 0.4, y: y - r + 0.4, width: r * 2 - 0.8, height: r * 2 - 0.8)
                    ctx.fill(Path(ellipseIn: cell), with: .radialGradient(Gradient(colors: [.white.opacity(0.75), Color(red: 0.55, green: 0.60, blue: 0.68).opacity(0.5)]),
                                                                           center: CGPoint(x: cell.midX - 0.6, y: cell.midY - 0.7), startRadius: 0, endRadius: r))
                    x += r * 2
                }
                y += r * 1.75
                row += 1
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 2))
        .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(LinearGradient(colors: [Color(white: 0.75), Color(white: 0.3)], startPoint: .top, endPoint: .bottom), lineWidth: 1.2))
        .accessibilityHidden(true)
    }
}

// MARK: - Cristalli liquidi

private struct LCDReadout: View {
    let letter: String
    let shutter: String
    let aperture: String
    let delta: Double
    let busy: Bool

    private static let ink = Color(red: 0.07, green: 0.09, blue: 0.06)

    var body: some View {
        HStack(spacing: 0) {
            HStack(spacing: 5) {
                if !letter.isEmpty {
                    Text(letter)
                        .font(.dinAlt(11))
                        .foregroundStyle(Color(red: 0.62, green: 0.68, blue: 0.56))
                        .padding(.horizontal, 3.5)
                        .frame(height: 15)
                        .background(RoundedRectangle(cornerRadius: 2).fill(Self.ink))
                }
                segment(shutter, size: 18)
            }
            .frame(width: 100, alignment: .leading)
            Spacer(minLength: 0)
            bars
            Spacer(minLength: 0)
            HStack(spacing: 5) {
                if busy { segment("●", size: 9) }
                segment(aperture.replacingOccurrences(of: "f/", with: "F"), size: 18)
            }
            .frame(width: 100, alignment: .trailing)
        }
        .padding(.horizontal, 10)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(
            LinearGradient(colors: [Color(red: 0.66, green: 0.72, blue: 0.60), Color(red: 0.56, green: 0.62, blue: 0.50)], startPoint: .top, endPoint: .bottom)
        )
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.black.opacity(0.7), lineWidth: 1))
        .overlay(alignment: .top) {
            LinearGradient(colors: [.black.opacity(0.22), .clear], startPoint: .top, endPoint: .bottom).frame(height: 5).clipShape(RoundedRectangle(cornerRadius: 3))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
    }

    private func segment(_ text: String, size: CGFloat) -> some View {
        Text(text)
            .font(.dinAlt(size))
            .foregroundStyle(Self.ink)
            .shadow(color: .black.opacity(0.16), radius: 0, x: 1.2, y: 1.2)
            .lineLimit(1)
            .fixedSize()
    }

    /// Scala a barrette: quelle spente restano appena visibili, come nei veri cristalli liquidi.
    private var bars: some View {
        HStack(alignment: .bottom, spacing: 3.5) {
            segment("−", size: 13)
            ForEach(-6...6, id: \.self) { i in
                let v = Double(i) / 3
                let on = i == 0 || (delta > 0.17 && v > 0 && v <= delta + 0.17) || (delta < -0.17 && v < 0 && v >= delta - 0.17)
                RoundedRectangle(cornerRadius: 0.5)
                    .fill(Self.ink.opacity(on ? 1 : 0.10))
                    .frame(width: i == 0 ? 3.5 : 2.5, height: i == 0 ? 15 : (i % 3 == 0 ? 11 : 7))
            }
            segment("+", size: 13)
        }
    }
}

// MARK: - Spia

private struct LampReadout: View {
    let shutter: String
    let aperture: String
    /// Di quanto l'automatismo non arriva all'esposizione giusta, in stop.
    let miss: Double
    let busy: Bool

    var body: some View {
        let ok = abs(miss) < 0.75
        HStack(spacing: 8) {
            lamp(Ink.ledGreen, lit: ok)
            Din("PRONTA", size: 12, color: Ink.enamel.opacity(ok ? 0.85 : 0.3), tracking: 1.4)
            Spacer(minLength: 4)
            Din("\(shutter)  ·  \(aperture)", size: 13, color: Ink.enamel.opacity(0.42), tracking: 0.8)
            if busy { DevelopingLamp() }
            Spacer(minLength: 4)
            Din(miss > 0 ? "TROPPA LUCE" : "POCA LUCE", size: 12, color: Ink.enamel.opacity(ok ? 0.3 : 0.85), tracking: 1.4)
            lamp(Ink.led, lit: !ok)
        }
        .padding(.horizontal, 16)
    }

    private func lamp(_ color: Color, lit: Bool) -> some View {
        ZStack {
            Circle().fill(Color(white: 0.02))
            Circle().fill(RadialGradient(colors: lit ? [.white, color, color.opacity(0.6)] : [color.opacity(0.35), color.opacity(0.12)],
                                         center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: 6)).padding(1.5)
        }
        .frame(width: 12, height: 12)
        .shadow(color: lit ? color.opacity(0.9) : .clear, radius: 5)
        .animation(.easeOut(duration: 0.15), value: lit)
    }
}
