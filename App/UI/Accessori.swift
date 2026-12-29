import SwiftUI

// I comandi sulla spalla della macchina: il flash, l'autoscatto, la doppia esposizione.
// Sono pezzi del corpo, non interruttori: una slitta su cui il lampeggiatore si monta, una levetta che si arma,
// un cursore che scopre la vernice. Ognuno risponde su tutta la sua casella, che è alta quanto la riga.

/// Il metallo della minuteria, dal chiaro allo scuro, secondo la macchina.
private func metal(_ hardware: Skin.Hardware) -> [Color] {
    switch hardware {
    case .black: return [Color(white: 0.40), Color(white: 0.20), Color(white: 0.08)]
    case .brass: return [Color(red: 0.97, green: 0.86, blue: 0.56), Color(red: 0.78, green: 0.60, blue: 0.27), Color(red: 0.45, green: 0.32, blue: 0.12)]
    case .chrome, .red: return [Color(white: 0.98), Color(white: 0.74), Color(white: 0.44)]
    }
}

/// La casella di un comando: il pezzo sopra, l'incisione sotto. Tutta la casella è il bersaglio del dito.
private struct Station<Piece: View>: View {
    let label: String
    let on: Bool
    var digits: String? = nil
    let action: () -> Void
    @ViewBuilder var piece: Piece

    var body: some View {
        Button {
            Feel.shared.slide()
            action()
        } label: {
            VStack(spacing: 3) {
                piece.frame(height: 30)
                HStack(spacing: 4) {
                    Din(label, size: 10.5, color: Ink.enamel.opacity(on ? 0.95 : 0.6), tracking: 1.3)
                    if let digits {
                        Din(digits, size: 12, color: Ink.led, tracking: 0.4)
                            .shadow(color: Ink.led.opacity(0.8), radius: 3)
                    }
                }
                .frame(height: 10)
            }
            .frame(minWidth: 64)
            .frame(height: 46)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(on ? "acceso" : "spento")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Flash

/// Il flash. Sulle macchine che non ne hanno uno loro c'è la slitta, e accendendolo il lampeggiatore ci si monta sopra;
/// su quelle che ce l'hanno incorporato, la parabola si alza dal corpo.
struct FlashPiece: View {
    enum Lamp { case off, charging, ready }

    let label: String
    let on: Bool
    let lamp: Lamp
    /// Il flash è della macchina: niente slitta, la parabola esce dal corpo.
    var builtIn = false
    var hardware: Skin.Hardware = .chrome
    let action: () -> Void

    var body: some View {
        Station(label: label, on: on, action: action) {
            ZStack {
                if builtIn { popUp } else { shoe; unit }
            }
            .frame(width: 50, height: 30)
            .animation(.spring(response: 0.26, dampingFraction: 0.72), value: on)
        }
    }

    /// La slitta vista da sopra: due guide, il fondo, il contatto al centro.
    private var shoe: some View {
        let m = metal(hardware)
        return ZStack {
            RoundedRectangle(cornerRadius: 2.5)
                .fill(LinearGradient(colors: m, startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(.black.opacity(0.7), lineWidth: 0.7))
            // il fondo, più in basso delle guide
            RoundedRectangle(cornerRadius: 1.2)
                .fill(LinearGradient(colors: [Color(white: 0.10), Color(white: 0.22)], startPoint: .top, endPoint: .bottom))
                .padding(.horizontal, 6)
                .padding(.top, 3)
                .padding(.bottom, -1)
            // il labbro delle guide che sporge sul fondo
            HStack {
                Rectangle().fill(LinearGradient(colors: [m[0], m[1]], startPoint: .leading, endPoint: .trailing)).frame(width: 3.5)
                Spacer()
                Rectangle().fill(LinearGradient(colors: [m[1], m[2]], startPoint: .leading, endPoint: .trailing)).frame(width: 3.5)
            }
            .padding(.horizontal, 5)
            .padding(.top, 3)
            .shadow(color: .black.opacity(0.7), radius: 0.8, x: 0, y: 0.8)
            // il contatto caldo
            Circle()
                .fill(RadialGradient(colors: [Color(red: 0.98, green: 0.88, blue: 0.60), Color(red: 0.62, green: 0.46, blue: 0.18)],
                                     center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: 4))
                .overlay(Circle().strokeBorder(.black.opacity(0.8), lineWidth: 0.7))
                .frame(width: 6, height: 6)
                .offset(y: 1.5)
        }
        .frame(width: 36, height: 21)
        .clipShape(RoundedRectangle(cornerRadius: 2.5))
        .shadow(color: .black.opacity(0.7), radius: 1.5, y: 1.5)
        .offset(y: 3)
        .opacity(on ? 0.0 : 1)
    }

    /// Il lampeggiatore montato, visto da dietro: la parabola in alto, la spia di pronto sul dorso.
    private var unit: some View {
        ZStack(alignment: .top) {
            // il piedino che entra nella slitta
            RoundedRectangle(cornerRadius: 1.5)
                .fill(LinearGradient(colors: [Color(white: 0.30), Color(white: 0.10)], startPoint: .top, endPoint: .bottom))
                .frame(width: 22, height: 8)
                .offset(y: 23)
            RoundedRectangle(cornerRadius: 4, style: .continuous)
                .fill(LinearGradient(colors: [Color(white: 0.22), Color(white: 0.10), Color(white: 0.05)], startPoint: .top, endPoint: .bottom))
                .overlay(RoundedRectangle(cornerRadius: 4, style: .continuous).strokeBorder(.white.opacity(0.16), lineWidth: 0.8))
                .frame(width: 46, height: 26)
                .shadow(color: .black.opacity(0.8), radius: 2.5, y: 2.5)
            window(lit: lamp == .ready)
                .frame(width: 38, height: 8)
                .offset(y: 3.5)
            HStack(spacing: 0) {
                bulb.padding(.leading, 6)
                Spacer()
                // la rotella della sensibilità, appena accennata
                Circle()
                    .fill(AngularGradient(colors: [Color(white: 0.32), Color(white: 0.10), Color(white: 0.26), Color(white: 0.08), Color(white: 0.32)], center: .center))
                    .overlay(Circle().strokeBorder(.black.opacity(0.8), lineWidth: 0.6))
                    .overlay(Capsule().fill(Ink.enamel.opacity(0.7)).frame(width: 0.9, height: 3).offset(y: -2))
                    .frame(width: 9, height: 9)
                    .padding(.trailing, 6)
            }
            .frame(width: 46)
            .offset(y: 14)
        }
        .frame(width: 50, height: 30, alignment: .top)
        .offset(y: on ? 0 : -16)
        .opacity(on ? 1 : 0)
    }

    /// Il flash incorporato: a riposo la parabola è a filo del corpo, acceso sporge.
    private var popUp: some View {
        ZStack {
            // la sede nel corpo
            RoundedRectangle(cornerRadius: 3.5)
                .fill(Color(white: 0.02))
                .overlay(RoundedRectangle(cornerRadius: 3.5).strokeBorder(LinearGradient(colors: [.black, Color(white: 0.30)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                .frame(width: 44, height: 20)
                .offset(y: 3)
            ZStack {
                RoundedRectangle(cornerRadius: 3)
                    .fill(LinearGradient(colors: [Color(white: 0.24), Color(white: 0.09)], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(.white.opacity(0.14), lineWidth: 0.7))
                window(lit: lamp == .ready).padding(.horizontal, 3.5).padding(.vertical, 3)
            }
            .frame(width: 40, height: 16)
            .shadow(color: .black.opacity(on ? 0.85 : 0), radius: 2.5, y: 4)
            .offset(y: on ? -3 : 3)
            .brightness(on ? 0 : -0.22)
            bulb
                .offset(x: 0, y: 13.5)
                .opacity(on ? 1 : 0)
        }
    }

    /// La finestra della parabola, con la lente rigata.
    private func window(lit: Bool) -> some View {
        RoundedRectangle(cornerRadius: 1.6)
            .fill(LinearGradient(colors: [Color(red: 0.97, green: 0.96, blue: 0.90), Color(red: 0.74, green: 0.73, blue: 0.67)], startPoint: .top, endPoint: .bottom))
            .overlay(Knurl(pitch: 2.2, light: .white.opacity(0.45), dark: .black.opacity(0.10)).clipShape(RoundedRectangle(cornerRadius: 1.6)))
            .overlay(RoundedRectangle(cornerRadius: 1.6).strokeBorder(.black.opacity(0.75), lineWidth: 0.7))
            .overlay(RoundedRectangle(cornerRadius: 1.6).fill(Ink.orange.opacity(lit ? 0.12 : 0)))
    }

    /// La spia al neon: spenta, in carica, pronta.
    private var bulb: some View {
        let lit = lamp == .ready
        return Circle()
            .fill(RadialGradient(colors: lit ? [Color(red: 1, green: 0.86, blue: 0.55), Ink.orange] : [Color(red: 0.42, green: 0.20, blue: 0.06), Color(red: 0.16, green: 0.07, blue: 0.02)],
                                 center: UnitPoint(x: 0.4, y: 0.35), startRadius: 0, endRadius: 4))
            .overlay(Circle().strokeBorder(.black.opacity(0.7), lineWidth: 0.7))
            .frame(width: 7, height: 7)
            .shadow(color: lit ? Ink.orange.opacity(0.95) : .clear, radius: 4)
            .opacity(lamp == .charging ? 0.75 : 1)
            .animation(.easeOut(duration: 0.25), value: lit)
    }
}

// MARK: - Autoscatto

/// La levetta dell'autoscatto: a riposo sta in alto, armata scende e scopre il settore verniciato;
/// durante il conto torna su da sola, un dente al secondo.
struct TimerLever: View {
    let label: String
    let armed: Bool
    /// I secondi che mancano, mentre conta.
    let countdown: Int?
    var total = 10
    var hardware: Skin.Hardware = .chrome
    let action: () -> Void

    private let travel: Double = 118

    private var angle: Double {
        if let countdown { return travel * Double(min(max(countdown, 0), total)) / Double(total) }
        return armed ? travel : 0
    }

    var body: some View {
        Station(label: label, on: armed || countdown != nil, digits: countdown.map { "\($0)" }, action: action) {
            let m = metal(hardware)
            ZStack {
                // il quadrante: un disco appena incassato nel corpo
                Circle()
                    .fill(RadialGradient(colors: [Color(white: 0.13), Color(white: 0.045)], center: UnitPoint(x: 0.4, y: 0.3), startRadius: 0, endRadius: 18))
                    .overlay(Circle().strokeBorder(LinearGradient(colors: [.black, Color(white: 0.36)], startPoint: .top, endPoint: .bottom), lineWidth: 1))
                    .frame(width: 30, height: 30)
                // la corsa: una gola, e la vernice che la leva scopre scendendo
                Circle()
                    .trim(from: 0, to: travel / 360)
                    .stroke(Color(white: 0.0), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 21, height: 21)
                Circle()
                    .trim(from: 0, to: max(0.001, angle / 360))
                    .stroke(Ink.orange, style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .frame(width: 21, height: 21)
                    .opacity(angle > 1 ? 1 : 0)
                // il braccio, con la punta zigrinata che si prende con l'unghia
                ZStack(alignment: .top) {
                    Capsule()
                        .fill(LinearGradient(colors: m, startPoint: .leading, endPoint: .trailing))
                        .overlay(Capsule().strokeBorder(.black.opacity(0.6), lineWidth: 0.6))
                        .frame(width: 6, height: 14)
                    RoundedRectangle(cornerRadius: 2.2)
                        .fill(LinearGradient(colors: m, startPoint: .leading, endPoint: .trailing))
                        .overlay(
                            VStack(spacing: 1.3) {
                                ForEach(0..<3, id: \.self) { _ in Rectangle().fill(.black.opacity(0.5)).frame(height: 0.9) }
                            }
                            .padding(.horizontal, 1.6)
                        )
                        .overlay(RoundedRectangle(cornerRadius: 2.2).strokeBorder(.black.opacity(0.65), lineWidth: 0.6))
                        .frame(width: 10.5, height: 8)
                }
                .frame(width: 11, height: 14, alignment: .top)
                .offset(y: -7)
                .shadow(color: .black.opacity(0.75), radius: 1.6, x: 1, y: 2)
                .rotationEffect(.degrees(angle))
                // il mozzo
                ZStack {
                    Circle().fill(AngularGradient(colors: [m[0], m[2], m[1], m[2], m[0], m[2], m[1], m[2], m[0]], center: .center, angle: .degrees(-40)))
                    Circle().strokeBorder(.black.opacity(0.65), lineWidth: 0.7)
                    Screw(size: 6, angle: 24 + angle * 0.8, brass: hardware == .brass)
                }
                .frame(width: 13, height: 13)
                .shadow(color: .black.opacity(0.6), radius: 1, y: 1)
            }
            .frame(width: 40, height: 30)
            .animation(countdown == nil ? .spring(response: 0.3, dampingFraction: 0.62) : .linear(duration: 0.9), value: angle)
        }
    }
}

// MARK: - Doppia esposizione

/// La levetta della doppia esposizione: spinta in là sgancia il trascinamento, e la gola mostra la vernice.
struct DoubleLever: View {
    let label: String
    let on: Bool
    var hardware: Skin.Hardware = .chrome
    let action: () -> Void

    var body: some View {
        Station(label: label, on: on, action: action) {
            let m = metal(hardware)
            HStack(spacing: 7) {
                // il segno della doppia esposizione: due fotogrammi uno sull'altro
                ZStack {
                    RoundedRectangle(cornerRadius: 1.2).strokeBorder(Ink.enamel.opacity(on ? 0.95 : 0.55), lineWidth: 1.1)
                        .frame(width: 10, height: 8).offset(x: -2.2, y: -1.6)
                    RoundedRectangle(cornerRadius: 1.2).strokeBorder(Ink.enamel.opacity(on ? 0.95 : 0.55), lineWidth: 1.1)
                        .frame(width: 10, height: 8).offset(x: 2.2, y: 1.6)
                }
                .frame(width: 15, height: 12)
                ZStack(alignment: on ? .trailing : .leading) {
                    Capsule().fill(Color(white: 0.02))
                    Capsule().fill(Ink.orange).padding(2.2).opacity(on ? 1 : 0)
                    Capsule().strokeBorder(LinearGradient(colors: [.black, Color(white: 0.34)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                    // il cursore: un dente di metallo con tre tagli
                    RoundedRectangle(cornerRadius: 2.6)
                        .fill(LinearGradient(colors: m, startPoint: .top, endPoint: .bottom))
                        .overlay(
                            HStack(spacing: 2) {
                                ForEach(0..<3, id: \.self) { _ in Rectangle().fill(.black.opacity(0.45)).frame(width: 1) }
                            }
                            .padding(.vertical, 3)
                        )
                        .overlay(RoundedRectangle(cornerRadius: 2.6).strokeBorder(.black.opacity(0.6), lineWidth: 0.6))
                        .frame(width: 17, height: 17)
                        .shadow(color: .black.opacity(0.7), radius: 1.4, y: 1.4)
                }
                .frame(width: 36, height: 14)
                .animation(.spring(duration: 0.18), value: on)
            }
            .frame(height: 30)
            .offset(y: 2)
        }
    }
}
