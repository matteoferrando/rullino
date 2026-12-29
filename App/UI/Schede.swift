import SwiftUI

// Quello che di una fotografia si manda in giro: schede coi dati di scatto, la diapositiva nel suo telaietto.

/// La scheda da condividere: la fotografia incollata su un cartoncino, coi dati scritti sotto.
struct ShotCard: View {
    let photo: UIImage
    let frame: Int
    let lines: [String]
    /// La fotografia ha già il suo bordo di pellicola: niente cornice bianca da stampa.
    var bare = false

    var body: some View {
        let side: CGFloat = 400
        let tall = photo.size.height >= photo.size.width
        let w: CGFloat = tall ? side * 0.74 : side - 44
        VStack(alignment: .leading, spacing: 0) {
            Image(uiImage: photo)
                .resizable()
                .scaledToFit()
                .frame(width: w)
                .padding(bare ? 0 : 6)
                .background(Color(white: 0.97))
                .shadow(color: .black.opacity(bare ? 0.4 : 0.28), radius: 4, y: 2)
                .rotationEffect(.degrees(-0.6))
                .frame(maxWidth: .infinity)
                .padding(.top, 24)
                .padding(.bottom, 18)
            CardLines(lines: lines)
                .padding(.horizontal, 22)
            CardFoot(frame: frame)
                .padding(.horizontal, 22)
                .padding(.top, 14)
                .padding(.bottom, 18)
        }
        .frame(width: side)
        .background(Paper())
    }
}

/// La scheda in piedi, nove per sedici: per le storie.
struct StoryCard: View {
    let photo: UIImage
    let frame: Int
    let lines: [String]

    var body: some View {
        let w: CGFloat = 360, h: CGFloat = 640
        let tall = photo.size.height >= photo.size.width
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text(verbatim: "RULLINO FOTOGRAFICO").font(.futura(8.5, bold: true)).tracking(2).foregroundStyle(Ink.printSoft)
                Spacer()
                Din(tr("POSA %@", "\(frame)"), size: 15, color: Ink.spot, tracking: 1.4)
            }
            .padding(.horizontal, 26)
            .padding(.top, 34)
            Rectangle().fill(Ink.print.opacity(0.28)).frame(height: 1)
                .padding(.horizontal, 26).padding(.top, 9)
            Spacer(minLength: 14)
            Image(uiImage: photo)
                .resizable()
                .scaledToFit()
                .frame(maxWidth: tall ? 262 : 300, maxHeight: 396)
                .padding(7)
                .background(Color(white: 0.97))
                .shadow(color: .black.opacity(0.30), radius: 5, y: 3)
                .rotationEffect(.degrees(-0.8))
                .frame(maxWidth: .infinity)
            Spacer(minLength: 14)
            CardLines(lines: lines)
                .padding(.horizontal, 26)
                .padding(.bottom, 40)
        }
        .frame(width: w, height: h)
        .background(Paper())
    }
}

/// Le tre righe dei dati di scatto, battute a macchina.
private struct CardLines: View {
    let lines: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(verbatim: lines[0]).font(.typed(13, bold: true))
            Text(verbatim: Lingua.translate(lines[1])).font(.typed(12))
            Text(verbatim: lines[2]).font(.typed(11)).opacity(0.7)
        }
        .foregroundStyle(Ink.print)
        .fixedSize(horizontal: false, vertical: true)
    }
}

private struct CardFoot: View {
    let frame: Int
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(verbatim: "RULLINO FOTOGRAFICO").font(.futura(8.5, bold: true)).tracking(2).foregroundStyle(Ink.printSoft)
            Spacer()
            Din(tr("POSA %@", "\(frame)"), size: 13, color: Ink.spot, tracking: 1.4)
        }
    }
}

// MARK: - Diapositive

/// Una diapositiva nel suo telaietto di cartone, come tornava dal laboratorio: il numero della posa, il mese, il puntino
/// che dice da che parte infilarla nel proiettore.
struct SlideMount: View {
    let photo: UIImage
    let frame: Int
    let date: Date

    /// Dove sta la finestra dentro un telaietto di questo lato.
    static func window(aspect: CGFloat, side: CGFloat) -> CGRect {
        let long = side * 0.72
        let w = aspect >= 1 ? long : long * aspect, h = aspect >= 1 ? long / aspect : long
        return CGRect(x: (side - w) / 2, y: (side - h) / 2, width: w, height: h)
    }

    var body: some View {
        GeometryReader { geo in
            let side = min(geo.size.width, geo.size.height)
            let window = Self.window(aspect: photo.size.width / max(photo.size.height, 1), side: side)
            let corner = side * 0.014
            let ink = Color(red: 0.20, green: 0.21, blue: 0.26).opacity(0.78)
            ZStack(alignment: .topLeading) {
                RoundedRectangle(cornerRadius: side * 0.03)
                    .fill(Color(red: 0.955, green: 0.945, blue: 0.915))
                    .overlay(Image(uiImage: Texture.fibre).resizable(resizingMode: .tile).blendMode(.multiply)
                        .clipShape(RoundedRectangle(cornerRadius: side * 0.03)))
                    .overlay(RoundedRectangle(cornerRadius: side * 0.03).strokeBorder(.black.opacity(0.10), lineWidth: 0.6))
                // la finestra è incassata: il cartone le fa attorno un gradino
                RoundedRectangle(cornerRadius: corner * 1.6)
                    .strokeBorder(.black.opacity(0.07), lineWidth: side * 0.012)
                    .frame(width: window.width + side * 0.05, height: window.height + side * 0.05)
                    .offset(x: window.minX - side * 0.025, y: window.minY - side * 0.025)
                Image(uiImage: photo)
                    .resizable()
                    .frame(width: window.width, height: window.height)
                    .clipShape(RoundedRectangle(cornerRadius: corner))
                    .overlay(RoundedRectangle(cornerRadius: corner).strokeBorder(.black.opacity(0.45), lineWidth: max(0.6, side * 0.003)))
                    .offset(x: window.minX, y: window.minY)
                    .accessibilityHidden(true)
                Text(verbatim: "\(frame)")
                    .font(.typed(side * 0.058, bold: true)).foregroundStyle(ink)
                    .rotationEffect(.degrees(-2))
                    .offset(x: side * 0.055, y: side * 0.030)
                Text(verbatim: date.formatted(.dateTime.month(.abbreviated).year(.twoDigits).locale(Lingua.locale)).uppercased())
                    .font(.typed(side * 0.042)).foregroundStyle(ink)
                    .frame(width: side * 0.4, alignment: .trailing)
                    .offset(x: side * 0.545, y: side * 0.040)
                Text(verbatim: "RULLINO FOTOGRAFICO")
                    .font(.futura(side * 0.024, bold: true)).tracking(side * 0.006).foregroundStyle(ink.opacity(0.7))
                    .frame(width: side, alignment: .center)
                    .offset(y: side * 0.925)
                Circle().fill(Ink.spot.opacity(0.85))
                    .frame(width: side * 0.032, height: side * 0.032)
                    .offset(x: side * 0.06, y: side * 0.905)
            }
            .frame(width: side, height: side, alignment: .topLeading)
            .position(x: geo.size.width / 2, y: geo.size.height / 2)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

/// La diapositiva sul piano luminoso, da mandare in giro.
struct MountedSlideCard: View {
    let photo: UIImage
    let frame: Int
    let date: Date

    var body: some View {
        SlideMount(photo: photo, frame: frame, date: date)
            .frame(width: 380, height: 380)
            .shadow(color: .black.opacity(0.30), radius: 7, y: 5)
            .padding(34)
            .background(LightTable())
    }
}

// MARK: - Piani

/// Il piano su cui si appoggiano le stampe: scuro, con la luce che cade dall'alto.
struct PrintTable: View {
    var body: some View {
        Color(red: 0.060, green: 0.057, blue: 0.053)
            .overlay(Image(uiImage: Texture.speckle).resizable(resizingMode: .tile).opacity(0.55))
            .overlay(RadialGradient(colors: [.white.opacity(0.075), .clear], center: UnitPoint(x: 0.5, y: 0.30), startRadius: 0, endRadius: 430))
            .overlay(LinearGradient(colors: [.clear, .black.opacity(0.35)], startPoint: .center, endPoint: .bottom))
    }
}

/// Il piano luminoso su cui si guardano le diapositive.
struct LightTable: View {
    var body: some View {
        Color(red: 0.885, green: 0.905, blue: 0.915)
            .overlay(RadialGradient(colors: [.white.opacity(0.85), .white.opacity(0)], center: UnitPoint(x: 0.5, y: 0.40), startRadius: 0, endRadius: 420))
            .overlay(LinearGradient(colors: [.black.opacity(0.07), .clear, .clear, .black.opacity(0.10)], startPoint: .top, endPoint: .bottom))
    }
}
