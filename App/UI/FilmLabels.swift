import SwiftUI

// MARK: - Etichette delle pellicole

struct BoxColors {
    var ground: Color
    var text: Color
    var accent: Color
    /// Il colore della cifra sopra il riquadro della sensibilità.
    var onAccent: Color = .white
}

extension FilmStock {
    /// Colori dell'etichetta. È una tavolozza dell'app, scelta per tipo di pellicola: toni caldi per i negativi colore,
    /// blu per le diapositive, bianco e nero per il bianco e nero. Non riprende le scatole dei produttori.
    var box: BoxColors {
        func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }
        let ink = c(0.11, 0.10, 0.09), cream = c(0.97, 0.94, 0.86)
        // sempre la stessa variante per la stessa pellicola
        var h = 7
        for u in id.unicodeScalars { h = (h &* 31 &+ Int(u.value)) & 0xffff }
        func pick(_ list: [BoxColors]) -> BoxColors { list[h % list.count] }

        if process.hasPrefix("ECN") || id.hasPrefix("cs") {
            // pellicole da cinema: il buio della sala
            return pick([
                BoxColors(ground: c(0.09, 0.13, 0.17), text: cream, accent: c(0.93, 0.62, 0.18), onAccent: ink),
                BoxColors(ground: c(0.17, 0.11, 0.10), text: cream, accent: c(0.22, 0.52, 0.55)),
            ])
        }
        switch category {
        case .colorNegative:
            return pick([
                BoxColors(ground: c(0.90, 0.66, 0.22), text: ink, accent: c(0.66, 0.19, 0.11)),
                BoxColors(ground: c(0.76, 0.33, 0.20), text: cream, accent: c(0.24, 0.13, 0.09)),
                BoxColors(ground: c(0.87, 0.80, 0.66), text: ink, accent: c(0.34, 0.40, 0.17)),
                BoxColors(ground: c(0.40, 0.45, 0.22), text: cream, accent: c(0.93, 0.84, 0.60), onAccent: ink),
            ])
        case .slide:
            return pick([
                BoxColors(ground: c(0.12, 0.22, 0.46), text: cream, accent: c(0.93, 0.74, 0.25), onAccent: ink),
                BoxColors(ground: c(0.07, 0.38, 0.40), text: cream, accent: c(0.80, 0.33, 0.22)),
                BoxColors(ground: c(0.68, 0.80, 0.86), text: ink, accent: c(0.12, 0.22, 0.46)),
            ])
        case .blackWhite:
            return pick([
                BoxColors(ground: c(0.93, 0.91, 0.86), text: ink, accent: c(0.10, 0.10, 0.10)),
                BoxColors(ground: c(0.14, 0.14, 0.15), text: cream, accent: c(0.74, 0.18, 0.12)),
                BoxColors(ground: c(0.62, 0.61, 0.58), text: ink, accent: c(0.93, 0.91, 0.86), onAccent: ink),
                BoxColors(ground: c(0.05, 0.05, 0.05), text: cream, accent: c(0.88, 0.66, 0.24), onAccent: ink),
            ])
        case .instant:
            return pick([
                BoxColors(ground: c(0.95, 0.93, 0.88), text: ink, accent: c(0.84, 0.34, 0.25)),
                BoxColors(ground: c(0.72, 0.86, 0.78), text: ink, accent: c(0.12, 0.30, 0.28)),
            ])
        case .special:
            return pick([
                BoxColors(ground: c(0.36, 0.18, 0.42), text: cream, accent: c(0.93, 0.56, 0.72), onAccent: ink),
                BoxColors(ground: c(0.72, 0.14, 0.38), text: cream, accent: c(0.20, 0.08, 0.16)),
                BoxColors(ground: c(0.72, 0.80, 0.24), text: ink, accent: c(0.36, 0.18, 0.42)),
            ])
        }
    }
}

/// La linguetta strappata dalla scatola del rullino.
struct FilmLabel: View {
    let film: FilmStock
    var ei: Int? = nil
    var width: CGFloat = 92
    /// Cambiati i nomi, l'etichetta va riscritta anche se la pellicola è la stessa.
    var names = Names.stamp

    var body: some View {
        let box = film.box
        let h = width * 0.60
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Text(verbatim: Names.filmTag(film).uppercased())
                    .font(.futura(width * 0.085, bold: true))
                    .tracking(0.8)
                    .foregroundStyle(box.text.opacity(0.85))
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                    // si stringe solo se la marca è troppo larga, mai perché manca altezza
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Text(verbatim: Names.filmName(film) + "\u{00A0}")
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
            .foregroundStyle(box.onAccent)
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
    var names = Names.stamp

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
