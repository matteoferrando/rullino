import SwiftUI
import UIKit

/// Colori dell'interfaccia: quelli di una reflex degli anni '70 e della carta dei suoi cataloghi.
enum Ink {
    // corpo macchina
    static let body = Color(red: 0.072, green: 0.070, blue: 0.066)
    static let matte = Color(red: 0.035, green: 0.034, blue: 0.033)
    static let ring = Color(red: 0.060, green: 0.060, blue: 0.062)
    static let enamel = Color(red: 0.93, green: 0.91, blue: 0.85)       // smalto bianco delle incisioni
    static let orange = Color(red: 0.96, green: 0.56, blue: 0.13)
    static let red = Color(red: 0.84, green: 0.19, blue: 0.14)
    static let led = Color(red: 1.0, green: 0.20, blue: 0.08)
    static let ledGreen = Color(red: 0.42, green: 0.94, blue: 0.40)
    static let steel = Color(red: 0.16, green: 0.16, blue: 0.16)        // incisioni sul cromo
    static let brass = Color(red: 0.80, green: 0.62, blue: 0.28)

    // carta
    static let paper = Color(red: 0.925, green: 0.895, blue: 0.825)
    static let paperShade = Color(red: 0.875, green: 0.84, blue: 0.76)
    static let print = Color(red: 0.115, green: 0.105, blue: 0.095)
    static let printSoft = Color(red: 0.115, green: 0.105, blue: 0.095).opacity(0.66)
    static let spot = Color(red: 0.76, green: 0.17, blue: 0.11)

    // provini
    static let sheet = Color(red: 0.045, green: 0.043, blue: 0.040)
    static let edgeOrange = Color(red: 0.95, green: 0.62, blue: 0.20)
}

extension Font {
    /// Caratteri stretti e incisi, come sulle ghiere.
    static func din(_ size: CGFloat) -> Font { .custom("DINCondensed-Bold", fixedSize: size) }
    static func dinAlt(_ size: CGFloat) -> Font { .custom("DINAlternate-Bold", fixedSize: size) }
    static func futura(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "Futura-Bold" : "Futura-Medium", fixedSize: size)
    }
    static func poster(_ size: CGFloat) -> Font { .custom("Futura-CondensedExtraBold", fixedSize: size) }
    static func typed(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "AmericanTypewriter-Bold" : "AmericanTypewriter", fixedSize: size)
    }

    // I testi da leggere sulle pagine di carta seguono «Testo più grande» del telefono (vedi `Reading`).
    /// Il testo corrente: descrizioni, spiegazioni, avvisi.
    static func reading(_ size: CGFloat, bold: Bool = false) -> Font { typed(Reading.sized(size), bold: bold) }
    /// Il titolo di una voce.
    static func title(_ size: CGFloat) -> Font { futura(Reading.sized(size), bold: true) }
    /// La riga di dati sotto un titolo.
    static func caption(_ size: CGFloat) -> Font { futura(Reading.sized(size)) }
    /// Il nome di una macchina, di un'ottica o di una pellicola nel catalogo.
    static func name(_ size: CGFloat) -> Font { poster(Reading.sized(size)) }
}

/// Quanto crescono i testi da leggere quando sul telefono si è scelto un testo più grande: fino a un terzo in più.
/// Incisioni, ghiere e targhette restano della loro misura, come su una macchina vera; e chi ha scelto un testo
/// più piccolo vede le pagine com'erano disegnate.
enum Reading {
    static let most: CGFloat = 1.35

    static var scale: CGFloat {
        #if DEBUG
        // nelle prove la misura si impone da fuori
        if let forced = ProcessInfo.processInfo.environment["RULLINO_TEXT"].flatMap(Double.init) { return CGFloat(forced) }
        #endif
        return scale(for: UIFontMetrics(forTextStyle: .body).scaledValue(for: 100) / 100)
    }

    /// Dalla misura chiesta al sistema a quella che le pagine reggono.
    static func scale(for system: CGFloat) -> CGFloat { min(most, max(1, system)) }

    /// Una misura di carattere portata alla scala, al mezzo punto.
    static func sized(_ size: CGFloat) -> CGFloat { (size * scale * 2).rounded() / 2 }
}

/// Testo in DIN Condensed: il carattere ha la linea di base alta, qui viene ricentrato.
struct Din: View {
    let text: String
    var size: CGFloat = 18
    var color: Color = Ink.enamel
    var tracking: CGFloat = 0.6
    /// Può rimpicciolirsi per stare nello spazio che ha.
    var shrink = false

    init(_ text: String, size: CGFloat = 18, color: Color = Ink.enamel, tracking: CGFloat = 0.6, shrink: Bool = false) {
        self.text = text; self.size = size; self.color = color; self.tracking = tracking; self.shrink = shrink
    }

    var body: some View {
        Text(text)
            .font(.din(size))
            .tracking(tracking)
            .foregroundStyle(color)
            .lineLimit(1)
            .minimumScaleFactor(shrink ? 0.5 : 1)
            .fixedSize(horizontal: !shrink, vertical: true)
            .frame(height: size * 0.82, alignment: .center)
            .offset(y: size * 0.09)
    }
}

/// Generatore di numeri sempre uguale: le trame non cambiano da un avvio all'altro.
struct Dice {
    var state: UInt64
    init(_ seed: UInt64) { state = seed }
    mutating func next() -> CGFloat {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return CGFloat(state >> 11) / CGFloat(1 << 53)
    }
}

/// Trame generate una volta sola. Sono trasparenti: si stendono sopra un colore qualsiasi.
enum Texture {
    private static func tile(_ w: Int, _ h: Int, _ draw: (CGContext, inout Dice) -> Void) -> UIImage {
        let f = UIGraphicsImageRendererFormat()
        f.scale = 3; f.opaque = false
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: f).image { ctx in
            var dice = Dice(0x51ED270B9A3F11C7 &+ UInt64(w * 131 + h))
            draw(ctx.cgContext, &dice)
        }
    }

    /// Similpelle: grana a bucce irregolari in rilievo, luce dall'alto a sinistra.
    static let leather: UIImage = tile(120, 120) { c, d in
        let side: CGFloat = 120
        for _ in 0..<3400 {
            let x = d.next() * side, y = d.next() * side
            let rx = 0.55 + d.next() * 1.05, ry = rx * (0.7 + d.next() * 0.45)
            let dark = 0.20 + d.next() * 0.26, light = 0.035 + d.next() * 0.05
            // le bucce si ripetono oltre il bordo perché la trama non mostri giunture
            for dx in [-side, 0, side] {
                for dy in [-side, 0, side] {
                    let px = x + dx, py = y + dy
                    guard px > -4, px < side + 4, py > -4, py < side + 4 else { continue }
                    c.setFillColor(UIColor(white: 0, alpha: dark).cgColor)
                    c.fillEllipse(in: CGRect(x: px - rx + 0.45, y: py - ry + 0.55, width: rx * 2, height: ry * 2))
                    c.setFillColor(UIColor(white: 1, alpha: light).cgColor)
                    c.fillEllipse(in: CGRect(x: px - rx * 0.8 - 0.25, y: py - ry * 0.8 - 0.3, width: rx * 1.5, height: ry * 1.4))
                }
            }
        }
    }

    /// Righe finissime della spazzolatura del metallo.
    static let brushed: UIImage = tile(16, 160) { c, d in
        var y: CGFloat = 0
        while y < 160 {
            let light = d.next() > 0.5
            let h = 0.33 + d.next() * 0.5
            c.setFillColor(UIColor(white: light ? 1 : 0, alpha: 0.02 + d.next() * 0.075).cgColor)
            c.fill(CGRect(x: 0, y: y, width: 16, height: h))
            y += h
        }
    }

    /// Puntinatura finissima: plastica stampata, cartone, carta.
    static let speckle: UIImage = tile(96, 96) { c, d in
        for _ in 0..<2600 {
            let light = d.next() > 0.5
            c.setFillColor(UIColor(white: light ? 1 : 0, alpha: 0.03 + d.next() * 0.09).cgColor)
            let s = 0.33 + d.next() * 0.5
            c.fill(CGRect(x: d.next() * 96, y: d.next() * 96, width: s, height: s))
        }
    }

    /// Fibre della carta da catalogo.
    static let fibre: UIImage = tile(140, 140) { c, d in
        for _ in 0..<420 {
            let x = d.next() * 140, y = d.next() * 140
            let a = d.next() * .pi, l = 1.5 + d.next() * 5
            c.setStrokeColor(UIColor(red: 0.35, green: 0.25, blue: 0.12, alpha: 0.03 + d.next() * 0.05).cgColor)
            c.setLineWidth(0.3 + d.next() * 0.3)
            c.move(to: CGPoint(x: x, y: y))
            c.addLine(to: CGPoint(x: x + cos(a) * l, y: y + sin(a) * l))
            c.strokePath()
        }
        for _ in 0..<700 {
            c.setFillColor(UIColor(red: 0.3, green: 0.2, blue: 0.1, alpha: 0.03 + d.next() * 0.05).cgColor)
            c.fill(CGRect(x: d.next() * 140, y: d.next() * 140, width: 0.4, height: 0.4))
        }
    }
}

// MARK: - Superfici

/// Metallo satinato: cromo, oppure titanio se lo si tinge.
struct Chrome: View {
    var tint: Color = .white

    var body: some View {
        LinearGradient(stops: [
            .init(color: Color(white: 0.83), location: 0),
            .init(color: Color(white: 0.93), location: 0.16),
            .init(color: Color(white: 0.84), location: 0.38),
            .init(color: Color(white: 0.76), location: 0.66),
            .init(color: Color(white: 0.67), location: 0.90),
            .init(color: Color(white: 0.52), location: 1),
        ], startPoint: .top, endPoint: .bottom)
        .overlay(
            // riflessi larghi dell'ambiente
            LinearGradient(stops: [
                .init(color: .white.opacity(0.16), location: 0),
                .init(color: .clear, location: 0.22),
                .init(color: .black.opacity(0.07), location: 0.5),
                .init(color: .clear, location: 0.78),
                .init(color: .white.opacity(0.10), location: 1),
            ], startPoint: .leading, endPoint: .trailing)
        )
        .overlay(Image(uiImage: Texture.brushed).resizable(resizingMode: .tile))
        .colorMultiply(tint)
    }
}

/// Vernice nera lucida.
struct BlackPaint: View {
    var color = Color(white: 0.075)

    var body: some View {
        color
            .overlay(
                LinearGradient(stops: [
                    .init(color: .white.opacity(0.10), location: 0),
                    .init(color: .white.opacity(0.17), location: 0.14),
                    .init(color: .white.opacity(0.03), location: 0.34),
                    .init(color: .clear, location: 0.6),
                    .init(color: .black.opacity(0.35), location: 1),
                ], startPoint: .top, endPoint: .bottom)
            )
            .overlay(
                LinearGradient(colors: [.white.opacity(0.06), .clear, .clear, .white.opacity(0.04)], startPoint: .leading, endPoint: .trailing)
            )
    }
}

/// Plastica stampata, opaca.
struct Plastic: View {
    var color: Color
    var ribbed = false

    var body: some View {
        color
            .overlay(Image(uiImage: Texture.speckle).resizable(resizingMode: .tile).opacity(color.luminance > 0.5 ? 0.55 : 1))
            .overlay(LinearGradient(colors: [.white.opacity(0.07), .clear, .black.opacity(0.16)], startPoint: .top, endPoint: .bottom))
            .overlay {
                if ribbed {
                    Canvas { ctx, size in
                        var y: CGFloat = 3
                        while y < size.height {
                            ctx.fill(Path(CGRect(x: 0, y: y, width: size.width, height: 1.2)), with: .color(.black.opacity(0.35)))
                            ctx.fill(Path(CGRect(x: 0, y: y + 1.2, width: size.width, height: 0.6)), with: .color(.white.opacity(0.06)))
                            y += 5
                        }
                    }
                }
            }
    }
}

/// Mogano lucidato a gommalacca.
struct Wood: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)),
                     with: .linearGradient(Gradient(colors: [Color(red: 0.42, green: 0.19, blue: 0.09), Color(red: 0.29, green: 0.12, blue: 0.055)]),
                                           startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            var dice = Dice(0xA24BAED4963EE407)
            let rows = Int(size.height / 1.7)
            for i in 0..<rows {
                let y0 = CGFloat(i) * 1.7 + dice.next() * 1.6
                let amp = 0.6 + dice.next() * 2.6, period = 90 + dice.next() * 240, phase = dice.next() * 6.28
                var p = Path()
                p.move(to: CGPoint(x: 0, y: y0))
                var x: CGFloat = 0
                while x <= size.width {
                    p.addLine(to: CGPoint(x: x, y: y0 + sin(x / period * 6.28 + phase) * amp))
                    x += 6
                }
                let dark = dice.next() > 0.35
                ctx.stroke(p, with: .color(dark ? Color(red: 0.10, green: 0.03, blue: 0.01).opacity(0.10 + dice.next() * 0.30)
                                                : Color(red: 0.85, green: 0.50, blue: 0.25).opacity(0.04 + dice.next() * 0.10)),
                           lineWidth: 0.4 + dice.next() * 0.9)
            }
        }
        .overlay(LinearGradient(stops: [
            .init(color: .white.opacity(0.16), location: 0),
            .init(color: .white.opacity(0.04), location: 0.2),
            .init(color: .clear, location: 0.5),
            .init(color: .black.opacity(0.28), location: 1),
        ], startPoint: .top, endPoint: .bottom))
    }
}

/// Cartoncino stampato delle usa e getta.
struct Cardboard: View {
    var color: Color

    var body: some View {
        color
            .overlay(Image(uiImage: Texture.fibre).resizable(resizingMode: .tile).blendMode(.multiply))
            .overlay(LinearGradient(colors: [.white.opacity(0.08), .clear, .black.opacity(0.10)], startPoint: .top, endPoint: .bottom))
    }
}

/// Pannello di similpelle del colore voluto.
struct Leatherette: View {
    var color: Color = Ink.body

    var body: some View {
        color
            .overlay(Image(uiImage: Texture.leather).resizable(resizingMode: .tile))
            // luce morbida dall'alto a sinistra, come su un oggetto fotografato in studio
            .overlay(RadialGradient(colors: [.white.opacity(0.09), .clear], center: UnitPoint(x: 0.25, y: 0), startRadius: 0, endRadius: 260))
            .overlay(LinearGradient(colors: [.clear, .black.opacity(0.32)], startPoint: .center, endPoint: .bottom))
    }
}

/// La calotta della fotocamera, nel materiale giusto.
struct PlateSurface: View {
    let skin: Skin

    var body: some View {
        switch skin.plate {
        case .chrome(let tint): Chrome(tint: tint)
        case .paint(let color): BlackPaint(color: color)
        case .plastic(let color): Plastic(color: color)
        case .wood: Wood()
        case .paper(let color): Cardboard(color: color)
        }
    }
}

/// Il dorso della fotocamera, nel materiale giusto.
struct DeckSurface: View {
    let skin: Skin

    var body: some View {
        switch skin.deck {
        case .leather(let color): Leatherette(color: color)
        case .plastic(let color): Plastic(color: color, ribbed: color.luminance < 0.2)
        case .wood: Wood()
        case .paper(let color): Cardboard(color: color)
        }
    }
}

/// Carta del catalogo, con le sue fibre.
struct Paper: View {
    var color: Color = Ink.paper
    var body: some View {
        color.overlay(Image(uiImage: Texture.fibre).resizable(resizingMode: .tile).blendMode(.multiply))
    }
}

/// Zigrinatura: tante righe verticali vicine, come sul bordo di una ghiera.
struct Knurl: View {
    var pitch: CGFloat = 3
    var light = Color.white.opacity(0.22)
    var dark = Color.black.opacity(0.85)

    var body: some View {
        Canvas { ctx, size in
            var x: CGFloat = 0
            while x < size.width {
                ctx.fill(Path(CGRect(x: x, y: 0, width: pitch * 0.42, height: size.height)), with: .color(light))
                ctx.fill(Path(CGRect(x: x + pitch * 0.42, y: 0, width: pitch * 0.58, height: size.height)), with: .color(dark))
                x += pitch
            }
        }
    }
}

/// Ombreggiatura che fa sembrare cilindrica una fascia piatta vista di fronte.
struct BarrelShade: View {
    var strength: Double = 1

    var body: some View {
        ZStack {
            LinearGradient(stops: [
                .init(color: .black.opacity(0.95 * strength), location: 0),
                .init(color: .black.opacity(0.55 * strength), location: 0.10),
                .init(color: .black.opacity(0.14 * strength), location: 0.27),
                .init(color: .clear, location: 0.42),
                .init(color: .clear, location: 0.58),
                .init(color: .black.opacity(0.14 * strength), location: 0.73),
                .init(color: .black.opacity(0.55 * strength), location: 0.90),
                .init(color: .black.opacity(0.95 * strength), location: 1),
            ], startPoint: .leading, endPoint: .trailing)
            // riflesso speculare lungo l'asse del barilotto
            LinearGradient(stops: [
                .init(color: .clear, location: 0.30),
                .init(color: .white.opacity(0.07), location: 0.44),
                .init(color: .white.opacity(0.07), location: 0.50),
                .init(color: .clear, location: 0.66),
            ], startPoint: .leading, endPoint: .trailing)
            LinearGradient(stops: [
                .init(color: .white.opacity(0.10), location: 0),
                .init(color: .clear, location: 0.22),
                .init(color: .clear, location: 0.72),
                .init(color: .black.opacity(0.42), location: 1),
            ], startPoint: .top, endPoint: .bottom)
        }
        .allowsHitTesting(false)
    }
}

/// Scritta incisa: riempita di smalto, con il filo di luce sul bordo inferiore.
struct Engraved: ViewModifier {
    var ink: Color
    var edge: Color

    func body(content: Content) -> some View {
        content
            .foregroundStyle(ink)
            .shadow(color: edge, radius: 0, x: 0, y: 0.8)
    }
}

extension View {
    func engraved(_ ink: Color = Ink.steel, edge: Color = .white.opacity(0.75)) -> some View {
        modifier(Engraved(ink: ink, edge: edge))
    }
}

/// Vite a taglio.
struct Screw: View {
    var size: CGFloat = 9
    var angle: Double = 32
    var brass = false

    var body: some View {
        ZStack {
            Circle().fill(.black.opacity(0.6)).offset(y: 0.6)
            Circle().fill(RadialGradient(colors: brass ? [Color(red: 0.95, green: 0.82, blue: 0.50), Color(red: 0.55, green: 0.40, blue: 0.16)]
                                                      : [Color(white: 0.92), Color(white: 0.48)],
                                         center: UnitPoint(x: 0.35, y: 0.3), startRadius: 0, endRadius: size * 0.7))
            Capsule().fill(.black.opacity(0.75)).frame(width: size * 0.74, height: size * 0.15).rotationEffect(.degrees(angle))
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Timbro di gomma a inchiostro rosso.
struct Stamp: View {
    let text: String
    var color: Color = Ink.spot

    var body: some View {
        Text(text)
            .font(.futura(10, bold: true))
            .tracking(1.4)
            .foregroundStyle(color)
            .padding(.horizontal, 7)
            .padding(.vertical, 3)
            .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(color, lineWidth: 1.6))
            .rotationEffect(.degrees(-7))
            .opacity(0.88)
    }
}
