import SwiftUI

/// I punti della fotocamera che il libretto d'istruzioni indica, nell'ordine in cui li numera.
enum GuideSpot: Int, CaseIterable, Hashable {
    case camera = 1, mode, finder, filters, lens, rings, prints, film, develop, shutter, wind
}

struct GuideKey: PreferenceKey {
    static var defaultValue: [GuideSpot: Anchor<CGRect>] = [:]
    static func reduce(value: inout [GuideSpot: Anchor<CGRect>], nextValue: () -> [GuideSpot: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

extension View {
    /// Segna questo comando perché il libretto possa indicarlo.
    func guideSpot(_ spot: GuideSpot) -> some View {
        anchorPreference(key: GuideKey.self, value: .bounds) { [spot: $0] }
    }
}

/// Tutto in ombra tranne i comandi, lasciati in luce uno per uno.
private struct Spotlight: Shape {
    let holes: [CGRect]

    func path(in rect: CGRect) -> Path {
        var p = Path(rect.insetBy(dx: -300, dy: -300))
        for h in holes { p.addRoundedRect(in: h, cornerSize: CGSize(width: 7, height: 7)) }
        return p
    }
}

/// Il libretto d'istruzioni: compare al primo avvio, sopra la fotocamera, e numera i comandi.
struct GuideOverlay: View {
    @EnvironmentObject private var state: AppState
    let frames: [GuideSpot: CGRect]
    let close: () -> Void

    var body: some View {
        GeometryReader { geo in
            let lit = GuideSpot.allCases.filter { $0 != .finder }.compactMap { frames[$0]?.insetBy(dx: -5, dy: -4) }
            ZStack(alignment: .topLeading) {
                Spotlight(holes: lit).fill(Color.black.opacity(0.80), style: FillStyle(eoFill: true))
                ForEach(lit.indices, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 7).strokeBorder(Ink.orange.opacity(0.9), lineWidth: 1.2)
                        .frame(width: lit[i].width, height: lit[i].height)
                        .offset(x: lit[i].minX, y: lit[i].minY)
                }
                // il libretto sta nello spazio del mirino, tra la calotta e l'ottica: sui telefoni piccoli stringe le righe
                let top = (frames[.camera]?.maxY ?? geo.size.height * 0.12) + 10
                let bottom = (frames[.lens]?.minY ?? geo.size.height * 0.75) - 10
                let room = max(200, bottom - top)
                let row = min(23, max(15, (room - 140) / CGFloat(GuideSpot.allCases.count)))
                let height = 140 + row * CGFloat(GuideSpot.allCases.count)
                let fit = min(1, room / height)
                booklet(width: min(308, geo.size.width - 36), row: row)
                    .scaleEffect(fit)
                    .position(x: geo.size.width / 2, y: (top + bottom) / 2)
                // i numeri per ultimi, così il libretto non ne copre nessuno
                ForEach(GuideSpot.allCases, id: \.self) { spot in
                    // il numero del mirino si vede solo se il libretto non gli sta sopra
                    if let f = frames[spot], spot != .finder || f.minY + 30 < (top + bottom) / 2 - height * fit / 2 {
                        disc(spot.rawValue, size: 21).position(mark(spot, f, in: geo.size))
                    }
                }
            }
        }
        .contentShape(Rectangle())
        .onTapGesture(perform: close)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Libretto d'istruzioni")
        .accessibilityHint("Tocca per chiudere")
        .accessibilityAddTraits(.isButton)
    }

    /// Dove va il numero: fuori dallo spigolo del comando, così non copre nessuna scritta.
    private func mark(_ spot: GuideSpot, _ f: CGRect, in size: CGSize) -> CGPoint {
        switch spot {
        case .finder: return CGPoint(x: f.minX + 16, y: f.minY + 16)
        // la marca comincia proprio sullo spigolo: il numero va a destra, sulla calotta libera
        case .camera: return CGPoint(x: min(f.maxX + 8, size.width - 12), y: max(f.minY - 2, 12))
        case .rings: return CGPoint(x: f.midX, y: f.minY + 1)
        default: return CGPoint(x: min(max(f.minX - 7, 12), size.width - 12), y: max(f.minY - 7, 12))
        }
    }

    private func disc(_ n: Int, size: CGFloat) -> some View {
        Text("\(n)")
            .font(.futura(size * 0.52, bold: true))
            .foregroundStyle(.black)
            .frame(width: size, height: size)
            .background(Circle().fill(Ink.orange))
            .shadow(color: .black.opacity(0.6), radius: 2, y: 1)
    }

    private func booklet(width: CGFloat, row: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("LIBRETTO\u{00A0}")
                    .font(.poster(24))
                Text("d'istruzioni")
                    .font(.typed(13))
                    .foregroundStyle(Ink.printSoft)
                Spacer(minLength: 0)
            }
            .foregroundStyle(Ink.print)
            Rectangle().fill(Ink.print).frame(height: 1.5).padding(.top, 5).padding(.bottom, 8)
            ForEach(GuideSpot.allCases, id: \.self) { spot in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    disc(spot.rawValue, size: min(17, row - 3))
                    Text(title(spot))
                        .font(.futura(10.5, bold: true))
                        .tracking(1.3)
                        .foregroundStyle(Ink.print)
                        .fixedSize()
                    Text(note(spot))
                        .font(.typed(12))
                        .foregroundStyle(Ink.print.opacity(0.75))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    Spacer(minLength: 0)
                }
                .frame(height: row)
            }
            Text("Interruttori e preferenze: nel corredo, sotto «Note».")
                .font(.typed(11.5))
                .foregroundStyle(Ink.print.opacity(0.75))
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(maxWidth: .infinity, alignment: .leading)
                .frame(height: 18)
                .padding(.top, 5)
            Text("TOCCA PER COMINCIARE")
                .font(.futura(11, bold: true))
                .tracking(2)
                .foregroundStyle(Ink.paper)
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(Ink.print)
                .padding(.top, 9)
        }
        .padding(.horizontal, 16)
        .padding(.top, 14)
        .padding(.bottom, 14)
        .frame(width: width)
        .background(Paper())
        .rotationEffect(.degrees(-0.8))
        .shadow(color: .black.opacity(0.6), radius: 14, y: 8)
    }

    private func title(_ s: GuideSpot) -> String {
        switch s {
        case .camera: return "MACCHINA"
        case .mode: return "MODO"
        case .finder: return "MIRINO"
        case .filters: return "FILTRI"
        case .lens: return "OTTICA"
        case .rings: return "GHIERE"
        case .prints: return "PROVINI"
        case .film: return "PELLICOLA"
        case .develop: return "SVILUPPO"
        case .shutter: return "SCATTO"
        case .wind: return "CARICA"
        }
    }

    private func note(_ s: GuideSpot) -> String {
        switch s {
        case .camera: return "tocca la marca per cambiarla"
        case .mode:
            if state.camera.fixedExposure != nil { return "questa ha l'esposizione fissa" }
            return state.availableModes.count > 1 ? "gira: \(state.availableModes.map { state.label(for: $0) }.joined(separator: " · "))" : "questa ne ha uno solo"
        case .finder: return "tocca per mettere a fuoco"
        case .filters: return "si avvitano davanti all'ottica"
        case .lens: return state.camera.hasInterchangeableLenses ? "tocca il nome per cambiarla" : "su questa è fissa"
        case .rings: return "falle scorrere col dito"
        case .prints: return "le tue fotografie"
        case .film: return "il rullino che c'è dentro"
        case .develop: return "rivelatore, tempi, tiraggio"
        case .shutter: return "ferma la mano e premi"
        case .wind: return state.camera.manualAdvance && state.settings.manualWind ? "dopo ogni scatto" : "qui ci pensa il motore"
        }
    }
}
