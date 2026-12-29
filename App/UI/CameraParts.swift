import SwiftUI

// I pezzi della macchina che stanno allo stesso modo sulla macchina in piedi e su quella coricata.

/// Marca e modello, incisi e riempiti di smalto.
struct Nameplate: View {
    @EnvironmentObject private var state: AppState
    let skin: Skin
    /// Dove c'è poco posto (macchina coricata su un telefono piccolo) le incisioni sono più minute.
    var small = false

    @ViewBuilder var body: some View {
        let lines = VStack(alignment: .leading, spacing: 2) {
            Text(verbatim: Names.cameraBrand(state.camera).uppercased())
                .font(.futura(small ? 16 : 19, bold: true))
                .tracking(small ? 1.6 : 2.4)
                .lineLimit(1)
                .minimumScaleFactor(0.55)
                .engraved(skin.ink, edge: skin.inkEdge)
            HStack(spacing: 5) {
                Din(Names.cameraModel(state.camera).uppercased(), size: small ? 15 : 17, color: skin.accent, tracking: small ? 0.9 : 1.2, shrink: true)
                    .shadow(color: skin.inkEdge, radius: 0, x: 0, y: 0.8)
                Triangle().fill(skin.ink.opacity(0.65)).frame(width: 7, height: 5).rotationEffect(.degrees(180))
            }
        }
        if skin.plaque {
            // targhetta d'ottone fissata con due ribattini
            HStack(spacing: 7) {
                Circle().fill(Color(red: 0.42, green: 0.30, blue: 0.10)).frame(width: 3, height: 3)
                lines
                Circle().fill(Color(red: 0.42, green: 0.30, blue: 0.10)).frame(width: 3, height: 3)
            }
            .padding(.horizontal, 7)
            .padding(.vertical, 5)
            .background(
                RoundedRectangle(cornerRadius: 2.5)
                    .fill(LinearGradient(colors: [Color(red: 0.93, green: 0.80, blue: 0.47), Color(red: 0.78, green: 0.61, blue: 0.28), Color(red: 0.62, green: 0.46, blue: 0.18)],
                                         startPoint: .top, endPoint: .bottom))
                    .overlay(Image(uiImage: Texture.brushed).resizable(resizingMode: .tile).opacity(0.7))
                    .clipShape(RoundedRectangle(cornerRadius: 2.5))
                    .overlay(RoundedRectangle(cornerRadius: 2.5).strokeBorder(.black.opacity(0.45), lineWidth: 0.7))
                    .shadow(color: .black.opacity(0.5), radius: 1.5, y: 1.5)
            )
        } else {
            lines
        }
    }
}

/// Il selettore dei modi di esposizione; dove il modo è uno solo, una targhetta che lo dice.
struct ModeControl: View {
    @EnvironmentObject private var state: AppState
    let skin: Skin

    @ViewBuilder var body: some View {
        let modes = state.availableModes
        if modes.count > 1 {
            ModeDial(modes: modes, selection: state.mode, label: { state.label(for: $0) }, hardware: skin.hardware) { state.select(mode: $0) }
        } else {
            Button {
                withAnimation { state.notice = Self.note(for: modes[0], camera: state.camera) }
            } label: {
                Din(Self.badge(for: modes[0]), size: 12, color: skin.plateInk.opacity(0.85), tracking: 1.5)
                    .padding(.horizontal, 6)
                    .frame(height: 20)
                    .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(skin.plateInk.opacity(0.55), lineWidth: 0.9))
                    .shadow(color: skin.plateEdge, radius: 0, x: 0, y: 0.8)
                    .reach(top: 12, bottom: 12, sides: 4)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(modes[0].title)
        }
    }

    private static func badge(for mode: ExposureMode) -> String {
        switch mode {
        case .manual: return "MANUALE"
        case .fixed: return "FISSA"
        default: return "AUTOMATICA"
        }
    }

    private static func note(for mode: ExposureMode, camera: Camera) -> String {
        switch mode {
        case .manual: return tr("La %@ è soltanto manuale.\nGli automatismi su ogni macchina si accendono in Corredo › Note.", Names.cameraModel(camera))
        case .fixed: return "Un solo tempo e un solo diaframma:\nqui contano la luce e la pellicola."
        default: return tr("La %@ fa tutto da sola.\nGli altri modi si accendono in Corredo › Note.", Names.cameraModel(camera))
        }
    }
}

/// Il contapose: una finestrella, o la finestra rossa sul dorso delle macchine a rullo.
struct CounterWindow: View {
    @EnvironmentObject private var state: AppState
    let skin: Skin

    var body: some View {
        if skin.redWindow {
            RedWindow(exposed: state.roll.exposed, total: state.roll.frames)
        } else {
            FrameCounter(exposed: state.roll.exposed, total: state.roll.frames, hardware: skin.hardware, style: state.camera.counterStyle)
        }
    }
}

/// Lo spigolo inferiore della calotta.
struct PlateEdge: View {
    let skin: Skin

    @ViewBuilder var body: some View {
        switch skin.plate {
        case .chrome:
            VStack(spacing: 0) {
                Rectangle().fill(.white.opacity(0.55)).frame(height: 0.7)
                Rectangle().fill(Color(white: 0.28)).frame(height: 1)
                Rectangle().fill(.black).frame(height: 1.5)
            }
        case .paint:
            VStack(spacing: 0) {
                // la vernice consumata sullo spigolo lascia vedere l'ottone
                LinearGradient(stops: [.init(color: Ink.brass.opacity(0.85), location: 0), .init(color: Ink.brass.opacity(0.12), location: 0.18),
                                       .init(color: Ink.brass.opacity(0.45), location: 0.46), .init(color: Ink.brass.opacity(0.06), location: 0.7),
                                       .init(color: Ink.brass.opacity(0.75), location: 1)], startPoint: .leading, endPoint: .trailing)
                    .frame(height: 1)
                Rectangle().fill(.black).frame(height: 1.5)
            }
        case .wood:
            VStack(spacing: 0) {
                LinearGradient(colors: [Color(red: 0.98, green: 0.86, blue: 0.52), Color(red: 0.62, green: 0.46, blue: 0.18)], startPoint: .top, endPoint: .bottom).frame(height: 3)
                Rectangle().fill(.black).frame(height: 1.5)
            }
        default:
            Rectangle().fill(.black.opacity(0.85)).frame(height: 1.5)
        }
    }
}

/// Il profilo che separa l'ottica dal dorso.
struct DeckTrim: View {
    let skin: Skin

    @ViewBuilder var body: some View {
        switch skin.deck {
        case .leather:
            VStack(spacing: 0) {
                LinearGradient(colors: [Color(white: 0.92), Color(white: 0.55)], startPoint: .top, endPoint: .bottom).frame(height: 2)
                Rectangle().fill(.black.opacity(0.85)).frame(height: 1)
            }
        case .wood:
            VStack(spacing: 0) {
                LinearGradient(colors: [Color(red: 0.98, green: 0.86, blue: 0.52), Color(red: 0.62, green: 0.46, blue: 0.18)], startPoint: .top, endPoint: .bottom).frame(height: 3)
                Rectangle().fill(.black.opacity(0.85)).frame(height: 1)
            }
        default:
            VStack(spacing: 0) {
                Rectangle().fill(.black.opacity(0.9)).frame(height: 1.5)
                Rectangle().fill(.white.opacity(0.12)).frame(height: 0.7)
            }
        }
    }
}

/// Un profilo disegnato per stare coricato, messo in piedi lungo un fianco: il suo «sopra» guarda a sinistra.
struct Standing<Profile: View>: View {
    var thickness: CGFloat = 4
    @ViewBuilder var profile: Profile

    var body: some View {
        GeometryReader { geo in
            profile
                .frame(width: geo.size.height)
                .rotationEffect(.degrees(-90))
                .frame(width: thickness, height: geo.size.height)
        }
        .frame(width: thickness)
        .allowsHitTesting(false)
    }
}

/// Le piccole scritte incise sotto i comandi del dorso.
struct DeckCaption: View {
    let text: String
    let skin: Skin

    var body: some View {
        Din(text, size: 10, color: skin.deckInk.opacity(skin.deckIsLight ? 0.66 : 0.55), tracking: 1.5)
    }
}

/// L'ultima stampa che spunta dal dorso: si tocca per aprire i provini.
struct PrintsButton: View {
    @EnvironmentObject private var state: AppState
    let skin: Skin
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(spacing: 4) {
                PrintPeek(image: state.lastPrint, hidden: state.hiddenUntilDeveloped, count: state.library.shots.count)
                DeckCaption(text: "PROVINI", skin: skin)
            }
        }
        .buttonStyle(.plain)
        .guideSpot(.prints)
    }
}

/// Il talloncino della pellicola infilato nel portamemo: si tocca per cambiarla.
struct FilmMemoButton: View {
    @EnvironmentObject private var state: AppState
    let open: () -> Void

    var body: some View {
        Button(action: open) { MemoHolder(film: state.film, ei: state.roll.ei) }
            .buttonStyle(.plain)
            .accessibilityLabel(tr("Pellicola: %@, %@ ISO. Cambia", Names.film(state.film), "\(state.roll.ei)"))
            .guideSpot(.film)
    }
}

/// Lo sviluppo scelto, scritto su una o due fettucce: si toccano per cambiarlo.
struct DevelopmentTapes: View {
    @EnvironmentObject private var state: AppState
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            VStack(spacing: 3) {
                DymoTape(text: developmentNote)
                if let extra = developmentExtra { DymoTape(text: extra, color: Color(white: 0.09)) }
            }
            .frame(maxWidth: 118)
            // la fettuccia è alta diciassette punti: il dito la prende anche da sotto, dove non c'è altro
            .reach(top: 3, bottom: 24, sides: 4)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Sviluppo: \([developmentNote, developmentExtra].compactMap { $0 }.joined(separator: ", ")). Cambia")
        .guideSpot(.develop)
    }

    private var developmentNote: String {
        guard let dev = state.developer else { return "immediato" }
        // sulla fettuccia sta il nome corto: «Dektol (da carta)» diventa «Dektol»
        let shown = Names.developer(dev)
        let name = shown.components(separatedBy: " (").first ?? shown
        return "\(name) \(Developers.label(n: state.roll.development.n))"
    }

    /// I trattamenti fuori dall'ordinario, su una seconda fettuccia.
    private var developmentExtra: String? {
        guard state.developer != nil else { return nil }
        var parts: [String] = []
        // la sbianca si salta solo nel colore, i viraggi sono solo del bianco e nero: sulla fettuccia ne sta sempre uno solo
        if state.film.category == .blackWhite {
            if state.roll.development.toning != .none { parts.append(state.roll.development.toning.title.lowercased()) }
        } else if state.roll.development.bleachBypass {
            parts.append("no sbianca")
        }
        return parts.first
    }
}

/// Il pulsante di scatto.
struct ShutterControl: View {
    @EnvironmentObject private var state: AppState
    let skin: Skin

    var body: some View {
        ShutterButton(hardware: skin.hardware, locked: state.needsWind || state.roll.isFinished, held: state.shutterOpen,
                      down: { state.shutterDown() }, up: { state.shutterUp() })
            .guideSpot(.shutter)
    }
}

/// Ciò che fa avanzare la pellicola: leva, rotella, châssis; sulle macchine a motore, l'appoggio del pollice.
struct WindControl: View {
    @EnvironmentObject private var state: AppState
    let skin: Skin

    var body: some View {
        Group {
            if state.camera.type == "large-format" && state.settings.manualWind {
                SheetHolder(armed: state.needsWind, nudge: state.windNudge, ink: skin.deckInk) { state.wind() }
            } else if state.camera.manualAdvance && state.settings.manualWind && state.camera.hasThumbWheel {
                ThumbWheel(armed: state.needsWind, nudge: state.windNudge, ink: skin.deckInk) { state.wind() }
            } else if state.camera.manualAdvance && state.settings.manualWind {
                VStack(spacing: 2) {
                    WindLever(hardware: skin.hardware, armed: state.needsWind, nudge: state.windNudge) { state.wind() }
                    DeckCaption(text: "CARICA", skin: skin)
                }
            } else {
                ThumbRest(ink: skin.deckInk, light: skin.deckIsLight, label: state.camera.type == "instant" ? "ESPULSIONE" : "MOTORE")
            }
        }
        .guideSpot(.wind)
    }
}
