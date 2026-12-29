import SwiftUI
import WidgetKit

// Le facce del widget del contapose e il tagliando del laboratorio. Stanno qui, e non nell'estensione, perché
// l'app le sa fotografare nelle prove. Per questo non usano niente della cartella dell'app: colori e caratteri
// sono ripetuti, con altri nomi.

enum Smalto {
    static let bianco = Color(red: 0.93, green: 0.91, blue: 0.85)
    static let rosso = Color(red: 0.84, green: 0.19, blue: 0.14)
    static let arancio = Color(red: 0.96, green: 0.56, blue: 0.13)
    static let ottone = Color(red: 0.80, green: 0.62, blue: 0.28)
    static let carta = Color(red: 0.925, green: 0.895, blue: 0.825)
    static let stampa = Color(red: 0.115, green: 0.105, blue: 0.095)
    static let timbro = Color(red: 0.76, green: 0.17, blue: 0.11)
}

extension Font {
    static func inciso(_ corpo: CGFloat) -> Font { .custom("DINCondensed-Bold", fixedSize: corpo) }
    static func targa(_ corpo: CGFloat) -> Font { .custom("Futura-Bold", fixedSize: corpo) }
    static func manifesto(_ corpo: CGFloat) -> Font { .custom("Futura-CondensedExtraBold", fixedSize: corpo) }
    static func battuto(_ corpo: CGFloat) -> Font { .custom("AmericanTypewriter", fixedSize: corpo) }
}

/// Numeri sempre uguali: le trame non cambiano da una volta all'altra.
private struct Dado {
    var stato: UInt64
    init(_ seme: UInt64) { stato = seme }
    mutating func tira() -> CGFloat {
        stato ^= stato << 13; stato ^= stato >> 7; stato ^= stato << 17
        return CGFloat(stato >> 11) / CGFloat(1 << 53)
    }
}

/// Una cifra in DIN stretto: il carattere ha la linea di base alta, qui viene ricentrato.
private struct Cifra: View {
    let testo: String
    let corpo: CGFloat
    /// Vuoto: prende il colore di chi la ospita (sulla schermata di blocco lo decide iOS).
    var colore: Color?

    var body: some View {
        Text(verbatim: testo)
            .font(.inciso(corpo))
            .foregroundStyle(colore.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.primary))
            .lineLimit(1)
            .fixedSize()
            .frame(height: corpo * 0.82, alignment: .center)
            .offset(y: corpo * 0.09)
    }
}

private struct Triangolo: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

// MARK: - I materiali

/// La calotta della macchina che si ha in mano: cromo satinato, vernice nera, plastica, legno o cartone.
private struct FondoCalotta: View {
    let v: Vetrina

    var body: some View {
        ZStack {
            switch v.calotta {
            case .cromo:
                LinearGradient(stops: [.init(color: Color(white: 0.95), location: 0), .init(color: Color(white: 0.84), location: 0.25),
                                       .init(color: Color(white: 0.73), location: 0.75), .init(color: Color(white: 0.60), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                // il titanio è cromo con una punta di champagne
                v.fondo.colore.blendMode(.multiply)
                Canvas { ctx, size in
                    var dado = Dado(0x51ED270B9A3F11C7)
                    var y: CGFloat = 0
                    while y < size.height {
                        let chiaro = dado.tira() > 0.5
                        ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 0.5)),
                                 with: .color((chiaro ? Color.white : Color.black).opacity(0.02 + Double(dado.tira()) * 0.05)))
                        y += 0.5
                    }
                }
            case .vernice:
                LinearGradient(stops: [.init(color: Color(white: 0.23), location: 0), .init(color: Color(white: 0.13), location: 0.22),
                                       .init(color: Color(white: 0.09), location: 0.7), .init(color: Color(white: 0.06), location: 1)],
                               startPoint: .top, endPoint: .bottom)
                LinearGradient(colors: [.white.opacity(0.16), .clear], startPoint: .top, endPoint: UnitPoint(x: 0.5, y: 0.14))
            case .plastica, .cartone:
                v.fondo.colore
                LinearGradient(colors: [.white.opacity(0.10), .clear, .black.opacity(0.14)], startPoint: .top, endPoint: .bottom)
            case .legno:
                LinearGradient(colors: [Color(red: 0.47, green: 0.27, blue: 0.13), Color(red: 0.33, green: 0.18, blue: 0.09)],
                               startPoint: .top, endPoint: .bottom)
                Venature()
            }
        }
    }
}

/// Le venature del mogano.
private struct Venature: View {
    var body: some View {
        Canvas { ctx, size in
            var dado = Dado(0x9E3779B97F4A7C15)
            var y: CGFloat = 2
            while y < size.height {
                var p = Path()
                p.move(to: CGPoint(x: 0, y: y))
                let onda = 1.5 + dado.tira() * 3
                p.addCurve(to: CGPoint(x: size.width, y: y + (dado.tira() - 0.5) * 4),
                           control1: CGPoint(x: size.width * 0.3, y: y - onda), control2: CGPoint(x: size.width * 0.7, y: y + onda))
                ctx.stroke(p, with: .color(.black.opacity(0.10 + Double(dado.tira()) * 0.16)), lineWidth: 0.4 + dado.tira() * 0.7)
                y += 2.5 + dado.tira() * 4.5
            }
        }
    }
}

/// Lo spigolo fra calotta e dorso.
private struct Spigolo: View {
    let v: Vetrina

    var body: some View {
        VStack(spacing: 0) {
            switch v.calotta {
            case .cromo:
                Rectangle().fill(.white.opacity(0.55)).frame(height: 0.7)
                Rectangle().fill(Color(white: 0.28)).frame(height: 1)
            case .vernice:
                // la vernice consumata sullo spigolo lascia vedere l'ottone
                LinearGradient(stops: [.init(color: Smalto.ottone.opacity(0.85), location: 0), .init(color: Smalto.ottone.opacity(0.12), location: 0.18),
                                       .init(color: Smalto.ottone.opacity(0.45), location: 0.46), .init(color: Smalto.ottone.opacity(0.06), location: 0.7),
                                       .init(color: Smalto.ottone.opacity(0.75), location: 1)], startPoint: .leading, endPoint: .trailing)
                    .frame(height: 1.2)
                    .background(Color(white: 0.06))
            default:
                Rectangle().fill(.white.opacity(0.10)).frame(height: 0.7)
            }
            Rectangle().fill(.black.opacity(v.dorso.chiara ? 0.45 : 1)).frame(height: 1.5)
        }
    }
}

/// Il dorso: similpelle, oppure la stessa plastica, lo stesso legno o lo stesso cartone della calotta.
private struct FondoDorso: View {
    let v: Vetrina

    var body: some View {
        ZStack {
            if v.calotta == .legno {
                LinearGradient(colors: [Color(red: 0.36, green: 0.20, blue: 0.10), Color(red: 0.27, green: 0.15, blue: 0.07)],
                               startPoint: .top, endPoint: .bottom)
                Venature()
            } else {
                v.dorso.colore
                if v.pelle {
                    Canvas { ctx, size in
                        var dado = Dado(0x51ED270B9A3F11C7)
                        let quante = Int(size.width * size.height / 11)
                        for _ in 0..<quante {
                            let x = dado.tira() * size.width, y = dado.tira() * size.height, r = 0.5 + dado.tira() * 1.1
                            let chiaro = dado.tira() > 0.5
                            ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 0.8, width: r * 2, height: r * 1.6)),
                                     with: .color(chiaro ? Color.white.opacity(0.03 + Double(dado.tira()) * 0.04)
                                                         : Color.black.opacity(0.20 + Double(dado.tira()) * 0.25)))
                        }
                    }
                }
                LinearGradient(colors: [.white.opacity(0.05), .clear, .black.opacity(0.22)], startPoint: .top, endPoint: .bottom)
            }
        }
    }
}

// MARK: - I pezzi

/// Il nome della macchina, inciso sulla calotta.
private struct NomeInciso: View {
    let v: Vetrina
    let corpo: CGFloat
    /// Quante lettere ci stanno comode prima di passare al solo modello.
    var comode = 16

    var body: some View {
        let nome = (v.macchina.count > comode && !v.modello.isEmpty ? v.modello : v.macchina).uppercased()
        ZStack(alignment: .leading) {
            if v.calotta == .cromo || v.calotta == .legno {
                // il filo di luce sotto l'incisione
                Text(verbatim: nome).foregroundStyle(.white.opacity(0.7)).offset(y: 0.7)
            }
            Text(verbatim: nome).foregroundStyle(v.scritta.colore)
        }
        .font(.targa(corpo))
        .tracking(corpo * 0.13)
        .lineLimit(1)
        .minimumScaleFactor(0.5)
    }
}

/// La finestrella del contapose: il disco numerato gira sotto l'indice rosso.
struct FinestraContapose: View {
    let v: Vetrina
    let larghezza: CGFloat
    let altezza: CGFloat

    var body: some View {
        let passo = v.conta == .rovescia ? -1 : 1
        let raggio = larghezza * 0.9
        let angolo = 21.0
        let tondo = altezza * 0.24
        ZStack {
            RoundedRectangle(cornerRadius: tondo).fill(Color(white: 0.04))
            ZStack {
                RadialGradient(colors: [Color(red: 0.97, green: 0.96, blue: 0.91), Color(red: 0.80, green: 0.78, blue: 0.72)],
                               center: UnitPoint(x: 0.5, y: 0.35), startRadius: 0, endRadius: larghezza * 0.62)
                ForEach([-1, 0, 1], id: \.self) { k in
                    cifra(v.numero + k * passo, centrale: k == 0)
                        .offset(y: -raggio)
                        .rotationEffect(.degrees(Double(k) * angolo))
                        .offset(y: raggio + altezza * 0.085)
                }
                // le tacche fra un numero e l'altro
                ForEach([-1.5, -0.5, 0.5, 1.5], id: \.self) { k in
                    Capsule().fill(Color(white: 0.16).opacity(0.5))
                        .frame(width: 1.2, height: altezza * 0.13)
                        .offset(y: -raggio - altezza * 0.30)
                        .rotationEffect(.degrees(k * angolo))
                        .offset(y: raggio + altezza * 0.03)
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: tondo - 2))
            .padding(3)
            Triangolo().fill(Smalto.rosso).frame(width: altezza * 0.17, height: altezza * 0.13).offset(y: -altezza / 2 + 3 + altezza * 0.065)
            // il vetro
            RoundedRectangle(cornerRadius: tondo - 2)
                .fill(LinearGradient(stops: [.init(color: .white.opacity(0.55), location: 0), .init(color: .white.opacity(0), location: 0.38),
                                             .init(color: .black.opacity(0), location: 0.7), .init(color: .black.opacity(0.20), location: 1)],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .padding(3)
            RoundedRectangle(cornerRadius: tondo - 1).strokeBorder(.black.opacity(0.8), lineWidth: 1).padding(2)
            RoundedRectangle(cornerRadius: tondo).strokeBorder(cornice, lineWidth: 2.4)
        }
        .frame(width: larghezza, height: altezza)
        .shadow(color: .black.opacity(0.35), radius: 1.5, y: 1.5)
    }

    private var cornice: LinearGradient {
        switch v.calotta {
        case .legno: return LinearGradient(colors: [Color(red: 0.55, green: 0.40, blue: 0.16), Color(red: 0.98, green: 0.86, blue: 0.52)], startPoint: .top, endPoint: .bottom)
        case .cromo: return LinearGradient(colors: [Color(white: 0.40), Color(white: 0.98)], startPoint: .top, endPoint: .bottom)
        default: return LinearGradient(colors: [Color(white: 0.10), Color(white: 0.42)], startPoint: .top, endPoint: .bottom)
        }
    }

    @ViewBuilder private func cifra(_ n: Int, centrale: Bool) -> some View {
        if n < 0 || n > v.pose {
            Color.clear.frame(width: 4, height: 4)
        } else {
            let avviso = v.conta == .rovescia ? n == 0 : (n == v.pose || (n == 0 && v.conta == .partenza))
            Cifra(testo: n == 0 && v.conta == .partenza ? "S" : "\(n)", corpo: altezza * (centrale ? 0.74 : 0.44),
                  colore: (avviso ? Smalto.rosso : Color(white: 0.16)).opacity(centrale ? 1 : 0.45))
        }
    }
}

/// La linguetta della scatola nel portaetichetta: che pellicola c'è dentro.
struct Portaetichetta: View {
    let v: Vetrina
    let larghezza: CGFloat
    let altezza: CGFloat

    var body: some View {
        let h = altezza - 7
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: v.marca.uppercased())
                    .font(.targa(h * 0.20)).tracking(0.7)
                    .foregroundStyle(v.testo.colore.opacity(0.85))
                    .lineLimit(1).minimumScaleFactor(0.6)
                Spacer(minLength: 0)
                Text(verbatim: v.pellicola)
                    .font(.manifesto(h * 0.46))
                    .foregroundStyle(v.testo.colore)
                    .lineLimit(1).minimumScaleFactor(0.45)
            }
            .padding(.leading, h * 0.17)
            .padding(.vertical, h * 0.11)
            Spacer(minLength: 2)
            VStack(spacing: -1) {
                Text(verbatim: "\(v.iso)").font(.manifesto(h * 0.42)).lineLimit(1).minimumScaleFactor(0.6)
                Text(verbatim: v.spinta ? "EI" : "ISO").font(.targa(h * 0.17))
            }
            .foregroundStyle(v.suAccento.colore)
            .frame(width: h * 0.92)
            .frame(maxHeight: .infinity)
            .background(v.accento.colore)
        }
        .frame(width: larghezza - 8, height: h)
        .background(v.etichetta.colore)
        .clipShape(RoundedRectangle(cornerRadius: 1.5))
        .padding(.horizontal, 4).padding(.top, 4).padding(.bottom, 3)
        .background(Color(white: 0.03))
        .overlay(RoundedRectangle(cornerRadius: 3)
            .strokeBorder(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.45)], startPoint: .top, endPoint: .bottom), lineWidth: 2))
        .clipShape(RoundedRectangle(cornerRadius: 3))
        .shadow(color: .black.opacity(0.55), radius: 2.5, y: 1.5)
    }
}

/// Un caricatore 135 piccolissimo, per l'isola dinamica.
struct Caricatore: View {
    var colore = Smalto.arancio

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: 1).fill(colore.opacity(0.75)).frame(width: w * 0.34, height: h * 0.16)
                RoundedRectangle(cornerRadius: w * 0.14).fill(colore).frame(width: w * 0.86, height: h * 0.84).offset(y: h * 0.12)
                Rectangle().fill(.black.opacity(0.55)).frame(width: w * 0.86, height: h * 0.20).offset(y: h * 0.44)
            }
            .frame(width: w, height: h)
        }
    }
}

// MARK: - Le frasi

extension Vetrina {
    /// «13 scattate · 23 da fare», come lo direbbe chi ha la macchina in mano.
    var conteggio: String {
        if finito { return Parole.dette(conta == .rovescia ? "PACCO FINITO" : "RULLINO FINITO") }
        if conta == .rovescia {
            return pose - scattate == 1 ? Parole.dette("1 RIMASTA SU %d", pose) : Parole.dette("%d RIMASTE SU %d", pose - scattate, pose)
        }
        return scattate == 1 ? Parole.dette("1 SCATTATA · %d DA FARE", pose - scattate)
                             : Parole.dette("%d SCATTATE · %d DA FARE", scattate, pose - scattate)
    }

    /// «13 di 36».
    var frazione: String { Parole.dette("%d di %d", scattate, pose) }

    /// C'è un rullino dal laboratorio, e non è ancora l'ora.
    func inAttesa(_ ora: Date) -> Bool { ritiro.map { $0 > ora } ?? false }

    /// La riga del laboratorio, o quella del rullino finito; vuota se non c'è niente da dire.
    @ViewBuilder func seconda(_ ora: Date) -> some View {
        if let ritiro {
            if ritiro > ora {
                let domani = !Calendar.current.isDate(ritiro, inSameDayAs: ora)
                Text(verbatim: Parole.dette(domani ? "Dal laboratorio domani alle " : "Dal laboratorio alle ")) + Text(ritiro, style: .time)
            } else {
                Text(verbatim: Parole.dette("Fotografie pronte: passa a ritirarle."))
            }
        } else if finito {
            Text(verbatim: Parole.dette(riavvolge ? "Riavvolgi e carica il prossimo." : "Carica il prossimo."))
        }
    }

    /// La stessa cosa in poche lettere, per la riga della schermata di blocco.
    @ViewBuilder func breve(_ ora: Date) -> some View {
        if let ritiro {
            if ritiro > ora {
                Text(verbatim: Parole.dette("Laboratorio: ")) + Text(ritiro, style: .time)
            } else {
                Text(verbatim: Parole.dette("Fotografie pronte"))
            }
        } else {
            Text(verbatim: macchina)
        }
    }
}

// MARK: - Le facce a colori

/// Il widget piccolo: la calotta con il contapose, e sotto il portaetichetta sul dorso.
struct FacciaPiccola: View {
    let v: Vetrina

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let lato = min(w, h)
            VStack(spacing: 0) {
                ZStack {
                    FondoCalotta(v: v)
                    VStack(spacing: lato * 0.05) {
                        NomeInciso(v: v, corpo: lato * 0.066)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        FinestraContapose(v: v, larghezza: w - lato * 0.22, altezza: lato * 0.31)
                    }
                    .padding(.horizontal, lato * 0.11)
                    .padding(.top, lato * 0.03)
                }
                .frame(height: h * 0.615)
                Spigolo(v: v)
                ZStack {
                    FondoDorso(v: v)
                    Portaetichetta(v: v, larghezza: w - lato * 0.22, altezza: lato * 0.235)
                        .offset(y: -lato * 0.012)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: v.macchina + ", " + v.pellicola + ": " + v.frazione))
    }
}

/// Il widget largo: a sinistra il nome e la pellicola, a destra il contapose e quello che c'è da sapere.
struct FacciaLarga: View {
    let v: Vetrina
    let ora: Date

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            let margine = h * 0.12
            let chiaro = v.calotta != .legno && v.dorso.chiara
            VStack(spacing: 0) {
                ZStack {
                    FondoCalotta(v: v)
                    HStack(spacing: 12) {
                        NomeInciso(v: v, corpo: h * 0.088, comode: 19)
                        Spacer(minLength: 4)
                        FinestraContapose(v: v, larghezza: w * 0.37, altezza: h * 0.31)
                    }
                    .padding(.horizontal, margine)
                    .padding(.top, h * 0.02)
                }
                .frame(height: h * 0.535)
                Spigolo(v: v)
                ZStack {
                    FondoDorso(v: v)
                    HStack(spacing: h * 0.10) {
                        Portaetichetta(v: v, larghezza: w * 0.40, altezza: h * 0.27)
                        VStack(alignment: .leading, spacing: h * 0.028) {
                            Text(verbatim: v.conteggio)
                                .font(.targa(h * 0.062)).tracking(1.1)
                                .foregroundStyle(v.finito ? (chiaro ? Smalto.timbro : Smalto.arancio) : (chiaro ? Smalto.stampa : Smalto.bianco).opacity(0.92))
                                .lineLimit(1).minimumScaleFactor(0.6)
                            v.seconda(ora)
                                .font(.battuto(h * 0.072))
                                .foregroundStyle(chiaro ? Smalto.stampa.opacity(0.8) : (v.inAttesa(ora) || !v.finito ? Smalto.arancio : Smalto.bianco.opacity(0.8)))
                                .lineLimit(2).minimumScaleFactor(0.7)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .padding(.horizontal, margine)
                    .offset(y: -h * 0.01)
                }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: v.macchina + ", " + v.pellicola + ": " + v.frazione))
    }
}

// MARK: - Le facce a un colore solo (schermata di blocco, schermata Home colorata)

/// Il numero dentro l'anello delle pose fatte.
struct FacciaTonda: View {
    let v: Vetrina

    var body: some View {
        GeometryReader { g in
            let lato = min(g.size.width, g.size.height)
            let spesso = lato * 0.075
            ZStack {
                Circle().stroke(.primary.opacity(0.22), lineWidth: spesso)
                Circle().trim(from: 0, to: max(0.001, CGFloat(v.scattate) / CGFloat(max(v.pose, 1))))
                    .stroke(.primary, style: StrokeStyle(lineWidth: spesso, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                    .widgetAccentable()
                VStack(spacing: -lato * 0.02) {
                    Cifra(testo: v.numero == 0 && v.conta == .partenza ? "S" : "\(v.numero)", corpo: lato * 0.44)
                    Text(verbatim: "\(v.pose)").font(.targa(lato * 0.13)).foregroundStyle(.primary.opacity(0.7))
                }
                .offset(y: lato * 0.02)
            }
            .padding(spesso / 2 + 1)
            .frame(width: g.size.width, height: g.size.height)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: v.frazione))
    }
}

/// La riga sulla schermata di blocco: l'anello, la pellicola, le pose, la macchina.
struct FacciaRiga: View {
    let v: Vetrina
    let ora: Date

    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            HStack(spacing: h * 0.12) {
                FacciaTonda(v: v).frame(width: h * 0.86, height: h * 0.86)
                VStack(alignment: .leading, spacing: h * 0.01) {
                    Text(verbatim: v.pellicola).font(.manifesto(h * 0.26)).lineLimit(1).minimumScaleFactor(0.45)
                        .widgetAccentable()
                    Text(verbatim: v.frazione).font(.targa(h * 0.17)).lineLimit(1).minimumScaleFactor(0.7)
                    v.breve(ora).font(.battuto(h * 0.17)).opacity(0.85).lineLimit(1).minimumScaleFactor(0.65)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(height: h)
        }
        .foregroundStyle(.primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: v.macchina + ", " + v.pellicola + ": " + v.frazione))
    }
}

/// Il widget piccolo o largo quando iOS lo vuole di un colore solo: niente materiali, restano i numeri.
struct FacciaSemplice: View {
    let v: Vetrina
    let ora: Date
    let larga: Bool

    var body: some View {
        GeometryReader { g in
            let h = g.size.height
            HStack(alignment: .top, spacing: h * 0.10) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(verbatim: v.macchina.uppercased()).font(.targa(h * 0.066)).tracking(1).opacity(0.75)
                        .lineLimit(1).minimumScaleFactor(0.5)
                    Spacer(minLength: 0)
                    HStack(alignment: .center, spacing: h * 0.03) {
                        Cifra(testo: v.numero == 0 && v.conta == .partenza ? "S" : "\(v.numero)", corpo: h * 0.46)
                            .widgetAccentable()
                        Text(verbatim: "/ \(v.pose)").font(.targa(h * 0.10)).opacity(0.65).offset(y: h * 0.10)
                    }
                    Spacer(minLength: 0)
                    Text(verbatim: v.pellicola + " · \(v.iso)").font(.targa(h * 0.072)).lineLimit(1).minimumScaleFactor(0.5)
                }
                .frame(maxWidth: larga ? nil : .infinity, alignment: .leading)
                if larga {
                    VStack(alignment: .leading, spacing: h * 0.04) {
                        Spacer(minLength: 0)
                        Text(verbatim: v.conteggio).font(.targa(h * 0.062)).tracking(1).lineLimit(2).minimumScaleFactor(0.7)
                        v.seconda(ora).font(.battuto(h * 0.075)).opacity(0.85).lineLimit(3).minimumScaleFactor(0.7)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(h * 0.11)
        }
        .foregroundStyle(.primary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: v.macchina + ", " + v.pellicola + ": " + v.frazione))
    }
}

/// Quando l'app non ha ancora lasciato niente.
struct FacciaVuota: View {
    var body: some View {
        Text(verbatim: Parole.dette("Apri Rullino e carica un rullino: qui vedrai il contapose."))
            .font(.battuto(12)).multilineTextAlignment(.center)
            .minimumScaleFactor(0.6)
            .padding(12)
    }
}

// MARK: - Il tagliando del laboratorio

/// La ricevuta del laboratorio, com'è sulla schermata di blocco mentre il rullino è via:
/// a sinistra la matrice con il numero della busta, a destra, oltre la perforazione, l'ora del ritiro.
struct Tagliando: View {
    let r: Ricevuta
    /// È l'ora: le fotografie sono pronte.
    let pronte: Bool

    var body: some View {
        VStack(spacing: 9) {
            HStack(spacing: 0) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(verbatim: Parole.dette("LABORATORIO FOTOGRAFICO")).font(.targa(9)).tracking(1.6)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Rectangle().fill(Smalto.stampa).frame(height: 1.2)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(verbatim: Parole.dette("BUSTA N.")).font(.targa(9)).tracking(1.2)
                        Text(verbatim: "\(r.busta)").font(.manifesto(25)).foregroundStyle(Smalto.timbro)
                    }
                    Text(verbatim: r.pellicola + " · " + Parole.dette("%d pose", r.pose))
                        .font(.battuto(12.5)).lineLimit(1).minimumScaleFactor(0.6)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                // la perforazione
                Perforazione().stroke(Smalto.stampa.opacity(0.55), style: StrokeStyle(lineWidth: 1, dash: [2.5, 3]))
                    .frame(width: 1)
                    .padding(.horizontal, 13)
                VStack(alignment: .trailing, spacing: 3) {
                    Text(verbatim: Parole.dette("RITIRO")).font(.targa(9)).tracking(1.6)
                    Text(r.ritiro, style: .time).font(.manifesto(25))
                        .lineLimit(1).minimumScaleFactor(0.6)
                    if pronte {
                        Text(verbatim: Parole.dette("PRONTE")).font(.targa(11)).tracking(1.5)
                            .foregroundStyle(Smalto.timbro)
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(Smalto.timbro, lineWidth: 1.5))
                            .rotationEffect(.degrees(-5))
                    } else {
                        Text(timerInterval: min(r.consegna, r.ritiro)...r.ritiro, countsDown: true)
                            .font(.targa(13)).foregroundStyle(Smalto.timbro)
                            .multilineTextAlignment(.trailing)
                    }
                }
                .frame(width: 92, alignment: .trailing)
            }
            // quanta attesa è passata
            if pronte {
                Rectangle().fill(Smalto.timbro).frame(height: 2)
            } else {
                ProgressView(timerInterval: min(r.consegna, r.ritiro)...r.ritiro, countsDown: false, label: { EmptyView() },
                             currentValueLabel: { EmptyView() })
                    .progressViewStyle(.linear)
                    .tint(Smalto.timbro)
                    .frame(height: 2)
            }
        }
        .foregroundStyle(Smalto.stampa)
        .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 13)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: Parole.dette("Laboratorio, busta numero %d", r.busta)))
    }
}

private struct Perforazione: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
        return p
    }
}
