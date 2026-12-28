import SwiftUI

// MARK: - Etichette delle pellicole

struct BoxColors {
    var ground: Color
    var text: Color
    var accent: Color
}

extension FilmStock {
    /// Colori della scatola, per riconoscere la pellicola a colpo d'occhio.
    var box: BoxColors {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        switch brand {
        case "Kodak":
            if id.hasPrefix("portra") { return BoxColors(ground: c(0.97, 0.76, 0.10), text: c(0.12, 0.10, 0.10), accent: c(0.42, 0.22, 0.55)) }
            if category == .blackWhite { return BoxColors(ground: c(0.97, 0.76, 0.10), text: c(0.10, 0.10, 0.10), accent: c(0.10, 0.10, 0.10)) }
            return BoxColors(ground: c(0.97, 0.76, 0.10), text: c(0.12, 0.10, 0.10), accent: c(0.82, 0.13, 0.10))
        case "Fujifilm":
            if category == .instant { return BoxColors(ground: c(0.95, 0.95, 0.93), text: c(0.10, 0.10, 0.10), accent: c(0.0, 0.55, 0.32)) }
            return BoxColors(ground: c(0.02, 0.50, 0.30), text: .white, accent: c(0.90, 0.12, 0.16))
        case "Ilford": return BoxColors(ground: c(0.95, 0.95, 0.93), text: c(0.08, 0.08, 0.08), accent: c(0.08, 0.08, 0.08))
        case "Agfa": return BoxColors(ground: c(0.93, 0.42, 0.08), text: .white, accent: c(0.07, 0.25, 0.55))
        case "CineStill": return BoxColors(ground: c(0.07, 0.07, 0.08), text: .white, accent: c(0.85, 0.12, 0.12))
        case "Lomography": return BoxColors(ground: c(0.86, 0.10, 0.42), text: .white, accent: c(0.98, 0.82, 0.12))
        case "Polaroid": return BoxColors(ground: c(0.96, 0.96, 0.94), text: c(0.08, 0.08, 0.08), accent: c(0.10, 0.45, 0.80))
        case "Rollei": return BoxColors(ground: c(0.10, 0.10, 0.12), text: .white, accent: c(0.80, 0.10, 0.10))
        case "Foma": return BoxColors(ground: c(0.95, 0.95, 0.93), text: c(0.03, 0.22, 0.52), accent: c(0.03, 0.22, 0.52))
        case "Adox": return BoxColors(ground: c(0.72, 0.08, 0.08), text: .white, accent: c(0.08, 0.08, 0.08))
        case "Kentmere": return BoxColors(ground: c(0.18, 0.18, 0.20), text: .white, accent: c(0.93, 0.50, 0.10))
        case "Harman": return BoxColors(ground: c(0.93, 0.44, 0.10), text: c(0.08, 0.08, 0.08), accent: c(0.08, 0.08, 0.08))
        case "Ferrania": return BoxColors(ground: c(0.05, 0.28, 0.58), text: .white, accent: c(0.95, 0.55, 0.10))
        case "ORWO": return BoxColors(ground: c(0.08, 0.08, 0.08), text: c(0.95, 0.82, 0.15), accent: c(0.95, 0.82, 0.15))
        default: return BoxColors(ground: c(0.84, 0.80, 0.72), text: c(0.10, 0.10, 0.10), accent: Ink.spot)
        }
    }
}

/// La linguetta strappata dalla scatola del rullino.
struct FilmLabel: View {
    let film: FilmStock
    var ei: Int? = nil
    var width: CGFloat = 92

    var body: some View {
        let box = film.box
        let h = width * 0.60
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(film.brand.uppercased())
                    .font(.futura(width * 0.085, bold: true))
                    .tracking(0.8)
                    .foregroundStyle(box.text.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    // si stringe solo se la marca è troppo larga, mai perché manca altezza
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(film.name + "\u{00A0}")
                    .font(.poster(width * 0.165))
                    .foregroundStyle(box.text)
                    .lineLimit(2)
                    .minimumScaleFactor(0.55)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.leading, width * 0.07)
            .padding(.vertical, width * 0.055)
            Spacer(minLength: 2)
            VStack(spacing: -1) {
                Text("\(ei ?? film.iso)")
                    .font(.poster(width * 0.17))
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(ei != nil && ei != film.iso ? "EI" : "ISO")
                    .font(.futura(width * 0.07, bold: true))
            }
            .foregroundStyle(.white)
            .frame(width: width * 0.30)
            .frame(maxHeight: .infinity)
            .background(box.accent)
        }
        .frame(width: width, height: h)
        .background(box.ground)
        .clipShape(RoundedRectangle(cornerRadius: 1.5))
        .overlay(RoundedRectangle(cornerRadius: 1.5).strokeBorder(.black.opacity(0.25), lineWidth: 0.5))
    }
}

/// Portaetichetta sul dorso: ci si infila la linguetta della scatola per ricordare che pellicola c'è dentro.
struct MemoHolder: View {
    let film: FilmStock
    let ei: Int

    var body: some View {
        FilmLabel(film: film, ei: ei, width: 86)
            .padding(.horizontal, 4)
            .padding(.top, 4)
            .padding(.bottom, 3)
            .background(Color(white: 0.03))
            .overlay(
                RoundedRectangle(cornerRadius: 3)
                    .strokeBorder(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.45)], startPoint: .top, endPoint: .bottom), lineWidth: 2.2)
            )
            .clipShape(RoundedRectangle(cornerRadius: 3))
            .shadow(color: .black.opacity(0.6), radius: 3, y: 2)
    }
}

/// L'ultima stampa, appoggiata di sbieco.
struct PrintPeek: View {
    let image: UIImage?
    let hidden: Bool
    let count: Int

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 1)
                .fill(Color(red: 0.90, green: 0.88, blue: 0.83))
                .frame(width: 50, height: 60)
                .rotationEffect(.degrees(5))
                .offset(x: 3, y: 1)
                .opacity(count > 1 ? 1 : 0)
            Group {
                if let image, !hidden {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    ZStack {
                        Color(white: 0.13)
                        Din(hidden ? "DA SVILUPPARE" : "PROVINI", size: 9, color: Ink.enamel.opacity(0.55), tracking: 0.8)
                            .rotationEffect(.degrees(-90))
                    }
                }
            }
            .frame(width: 44, height: 54)
            .clipped()
            .padding(3)
            .background(Color(red: 0.95, green: 0.94, blue: 0.90))
            .rotationEffect(.degrees(-4))
            .shadow(color: .black.opacity(0.55), radius: 3, y: 2)
        }
        .frame(width: 60, height: 68)
        .accessibilityLabel("Provini a contatto")
    }
}
