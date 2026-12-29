import SwiftUI

// La macchina coricata. Il telefono si gira di un quarto di giro e la macchina si ridispone attorno al mirino largo:
// a sinistra la calotta con la spalla, al centro mirino, esposimetro e ottica, a destra il dorso.
// Lo schermo, per il sistema, resta in piedi: è il disegno che gira.

/// I conti del quarto di giro.
enum Quarter {
    /// Riporta un punto toccato nel mirino coricato al mirino in piedi, quello su cui ragiona il telefono.
    /// - Parameter quarter: +1 = disegno girato in senso orario (cima del telefono a sinistra di chi guarda), −1 = antiorario.
    /// - Returns: il punto e la misura del mirino, tutti e due in piedi.
    static func upright(_ p: CGPoint, in size: CGSize, quarter: Int) -> (point: CGPoint, size: CGSize) {
        guard quarter != 0 else { return (p, size) }
        let stood = CGSize(width: size.height, height: size.width)
        return quarter > 0
            ? (CGPoint(x: size.height - p.y, y: p.x), stood)
            : (CGPoint(x: p.y, y: size.width - p.x), stood)
    }
}

/// Disegna il contenuto in uno spazio largo quanto lo schermo è alto, e lo corica di un quarto di giro.
struct Turned<Content: View>: View {
    let quarter: Int
    /// I margini di sicurezza dello schermo in piedi.
    let insets: EdgeInsets
    /// Riceve i margini di sinistra e di destra nello spazio coricato: da una delle due parti c'è la cima del telefono.
    @ViewBuilder var content: (_ left: CGFloat, _ right: CGFloat) -> Content

    var body: some View {
        GeometryReader { full in
            content(quarter > 0 ? insets.top : insets.bottom, quarter > 0 ? insets.bottom : insets.top)
                .frame(width: full.size.height, height: full.size.width)
                .rotationEffect(.degrees(quarter > 0 ? 90 : -90))
                .frame(width: full.size.width, height: full.size.height)
        }
        .ignoresSafeArea()
    }
}

/// La macchina tenuta per il lungo.
struct WideCamera: View {
    @EnvironmentObject private var state: AppState
    let skin: Skin
    let quarter: Int
    let left: CGFloat
    let right: CGFloat

    /// Sotto questa larghezza l'esposimetro a diodi non ci sta: sui telefoni piccoli sono i fianchi a stringersi.
    static let centre: CGFloat = 352

    var body: some View {
        GeometryReader { geo in
            let small = geo.size.width < 720
            let leftInset = max(left, 10), rightInset = max(right, 10)
            let deck = (small ? DeckColumn.narrow : DeckColumn.width) + rightInset
            let plate = min(PlateColumn.width, max(PlateColumn.narrow, geo.size.width - deck - leftInset - Self.centre))
            HStack(spacing: 0) {
                PlateColumn(skin: skin, inset: leftInset, width: plate) { state.openBag = .camera }
                VStack(spacing: 0) {
                    FinderHousing(quarter: quarter)
                    LensBarrel(openLens: { state.openBag = .lens }, openFilters: { state.openBag = .filters })
                }
                .frame(maxWidth: .infinity)
                DeckColumn(skin: skin, inset: rightInset, small: small, openProvini: { state.showProvini = true },
                           openFilm: { state.openBag = .film }, openDarkroom: { state.openBag = .darkroom })
            }
        }
        .background(Ink.body)
        .overlay(alignment: .top) { NoticeStrip(top: 14, maxWidth: 430) }
        .overlay { LockedCard(top: 26) }
        .overlay(alignment: .top) { ExposureClock(top: 18) }
    }
}

/// Il fianco sinistro: la calotta con marca, modi e contapose; sotto, la spalla nera con gli accessori.
struct PlateColumn: View {
    @EnvironmentObject private var state: AppState
    let skin: Skin
    /// Il margine verso il bordo del telefono (da questa parte può esserci l'isola).
    let inset: CGFloat
    /// Quanto è larga, margine escluso: sui telefoni piccoli meno del solito.
    let width: CGFloat
    let openBag: () -> Void

    static let width: CGFloat = 140
    static let narrow: CGFloat = 108

    var body: some View {
        let accessories = AccessoryRow.count(state.camera)
        VStack(spacing: 0) {
            plate
            if accessories > 0 { shoulder }
        }
        .frame(width: inset + width)
        .frame(maxHeight: .infinity)
    }

    /// La calotta.
    private var plate: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                Button(action: openBag) { Nameplate(skin: skin, small: width < Self.width) }
                    .buttonStyle(.plain)
                    // dove l'altezza è poca le incisioni non si rimpiccioliscono: cede lo spazio vuoto
                    .fixedSize(horizontal: false, vertical: true)
                    .accessibilityLabel(tr("Fotocamera: %@. Cambia", Names.camera(state.camera)))
                    .guideSpot(.camera)
                Spacer(minLength: 10)
                // selettore e contapose stanno affiancati; dove non ci stanno, uno sopra l'altro
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 10) {
                        ModeControl(skin: skin)
                        CounterWindow(skin: skin)
                    }
                    VStack(alignment: .leading, spacing: 8) {
                        CounterWindow(skin: skin)
                        ModeControl(skin: skin)
                    }
                }
                .frame(maxWidth: .infinity)
                .guideSpot(.mode)
                engraving
            }
            .padding(.top, 15)
            .padding(.bottom, 11)
            .padding(.leading, inset + 2)
            .padding(.trailing, width < Self.width ? 9 : 14)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            if !skin.stripe.isEmpty {
                VStack(spacing: 0) {
                    ForEach(Array(skin.stripe.enumerated()), id: \.offset) { _, c in c.frame(height: 2) }
                }
            }
        }
        .background(PlateSurface(skin: skin))
        .overlay(alignment: .bottom) { PlateEdge(skin: skin) }
        // lo spigolo verso il mirino
        .overlay(alignment: .trailing) { Standing { PlateEdge(skin: skin) } }
    }

    /// Matricola e provenienza, incise in fondo alla calotta. Dove manca il posto, non ci sono.
    @ViewBuilder private var engraving: some View {
        let origin = TopPlate.origin(state.camera)
        ViewThatFits(in: .vertical) {
            VStack(alignment: .leading, spacing: 3) {
                Spacer(minLength: 12)
                Din("Nº \(TopPlate.serial(state.camera.id))", size: 10.5, color: skin.plateInk.opacity(0.72), tracking: 1.3)
                if !origin.isEmpty { Din(origin, size: 10.5, color: skin.plateInk.opacity(0.72), tracking: 1.3, shrink: true) }
            }
            .shadow(color: skin.plateEdge, radius: 0, x: 0, y: 0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityHidden(true)
            Color.clear.frame(height: 0)
        }
    }

    /// La spalla nera sotto la calotta: flash, autoscatto, doppia esposizione.
    private var shoulder: some View {
        AccessoryRow(stacked: true, gap: width < Self.width ? 5 : 9)
            .padding(.top, width < Self.width ? 12 : 15)
            .padding(.bottom, width < Self.width ? 9 : 13)
            .padding(.leading, inset)
            .frame(maxWidth: .infinity)
            .background(
                Ink.matte
                    .overlay(Image(uiImage: Texture.speckle).resizable(resizingMode: .tile).opacity(0.5))
                    .overlay(LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing))
                    // la calotta sporge: la sua ombra cade sul corpo
                    .overlay(alignment: .top) { LinearGradient(colors: [.black.opacity(0.85), .clear], startPoint: .top, endPoint: .bottom).frame(height: 9) }
            )
    }
}

/// Il fianco destro: il dorso, con ciò che sta sotto il pollice.
struct DeckColumn: View {
    @EnvironmentObject private var state: AppState
    let skin: Skin
    /// Il margine verso il bordo del telefono.
    let inset: CGFloat
    /// Telefono piccolo: tutto un po' più accostato.
    var small = false
    let openProvini: () -> Void
    let openFilm: () -> Void
    let openDarkroom: () -> Void

    static let width: CGFloat = 172
    static let narrow: CGFloat = 162

    var body: some View {
        VStack(spacing: 0) {
            WindControl(skin: skin)
            Spacer(minLength: 4)
            ShutterControl(skin: skin)
            Spacer(minLength: 4)
            HStack(alignment: .top, spacing: small ? 6 : 14) {
                FilmMemoButton(open: openFilm)
                PrintsButton(skin: skin, open: openProvini)
            }
            Spacer(minLength: 4).frame(maxHeight: 8)
            DevelopmentTapes(open: openDarkroom)
        }
        .padding(.top, 12)
        .padding(.bottom, 12)
        .padding(.leading, small ? 6 : 8)
        .padding(.trailing, inset)
        .frame(width: inset + (small ? Self.narrow : Self.width))
        .frame(maxHeight: .infinity)
        .background(
            DeckSurface(skin: skin)
                // mirino e ottica sporgono sopra il dorso e gli fanno ombra
                .overlay(alignment: .leading) { LinearGradient(colors: [.black.opacity(0.55), .clear], startPoint: .leading, endPoint: .trailing).frame(width: 14) }
        )
        .overlay(alignment: .leading) { Standing { DeckTrim(skin: skin) } }
    }
}
