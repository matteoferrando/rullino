import SwiftUI

/// Il riquadro di un campione in una riga del catalogo: carta bianca finché la stampa non è pronta.
struct SampleSwatch: View {
    @EnvironmentObject private var state: AppState
    let spec: SampleSpec
    var width: CGFloat = 76
    @State private var image: CGImage?

    var body: some View {
        // cambiata la scelta, la stampa di prima resta finché non è pronta quella nuova
        let shown = SampleBank.shared.ready(spec) ?? image
        ZStack {
            Ink.paperShade
            if let shown {
                Image(decorative: shown, scale: 1).resizable().interpolation(.high)
            }
        }
        .frame(width: width, height: (width * spec.ratio).rounded())
        .overlay(Rectangle().strokeBorder(Ink.print.opacity(0.6), lineWidth: 0.8))
        .task(id: spec.key) {
            if SampleBank.shared.ready(spec) != nil { return }
            // sfogliando in fretta non si stampa quello che è già passato
            try? await Task.sleep(nanoseconds: 70_000_000)
            if Task.isCancelled { return }
            let made = await SampleBank.shared.image(spec, darkroom: state.darkroom)
            if !Task.isCancelled, let made { image = made }
        }
    }
}

/// Il riquadro che si tocca per aprire il foglio di prova.
struct SampleButton: View {
    @EnvironmentObject private var state: AppState
    let spec: SampleSpec
    var width: CGFloat = 76
    let subject: () -> SampleSubject

    var body: some View {
        Button { state.openSample = subject() } label: {
            SampleSwatch(spec: spec, width: width)
                .overlay(alignment: .bottomTrailing) {
                    // l'angolo che dice «si ingrandisce»
                    Text(verbatim: "+")
                        .font(.futura(11, bold: true)).foregroundStyle(Ink.paper)
                        .frame(width: 13, height: 13)
                        .background(Ink.print)
                }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // chi usa VoiceOver lo trova tra le azioni della riga
        .accessibilityHidden(true)
    }
}

/// Il foglio di prova: il campione in grande, due particolari ingranditi e il confronto tenendo premuto.
struct SampleSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    let subject: SampleSubject
    /// La tavola intera e i due particolari, col corredo del campione…
    @State private var prints: [CGImage?] = [nil, nil, nil]
    /// …e gli stessi tre col termine di confronto.
    @State private var others: [CGImage?] = [nil, nil, nil]
    @State private var comparing = false

    private var aspect: Double { subject.setup.format.w / subject.setup.format.h }

    private var referenceNote: String {
        switch subject.reference {
        case .card: return tr("la tavola com'è")
        case .setup(_, let note): return note
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("CAMPIONE" + "\u{00A0}")
                    .font(.poster(30)).foregroundStyle(Ink.print)
                Text("foglio di prova")
                    .font(.typed(12)).foregroundStyle(Ink.printSoft)
                    .lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 8)
                Button { dismiss() } label: {
                    Text("CHIUDI")
                        .font(.futura(11, bold: true)).tracking(1.5).foregroundStyle(Ink.paper)
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(Ink.print)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 18).padding(.top, 18).padding(.bottom, 10)
            Rectangle().fill(Ink.print).frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(verbatim: subject.title.unbroken)
                            .font(.futura(17, bold: true)).foregroundStyle(Ink.print)
                            .fixedSize(horizontal: false, vertical: true)
                        Text(verbatim: subject.caption)
                            .font(.typed(12)).foregroundStyle(Ink.printSoft).lineSpacing(1.5)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 12)

                    picture(0, aspect: aspect, border: 7)
                        .overlay(alignment: .topLeading) {
                            if comparing {
                                Text(verbatim: referenceNote.uppercased())
                                    .font(.futura(9, bold: true)).tracking(1.3).foregroundStyle(Ink.paper)
                                    .padding(.horizontal, 6).padding(.vertical, 3)
                                    .background(Ink.spot)
                                    .padding(12)
                            }
                        }
                        .padding(.horizontal, 18)
                        .hold($comparing)

                    HStack(alignment: .top, spacing: 12) {
                        ForEach(0..<2, id: \.self) { i in
                            VStack(spacing: 6) {
                                picture(i + 1, aspect: 1, border: 5)
                                Text(label(subject.spots[i]))
                                    .font(.futura(9, bold: true)).tracking(1.4).foregroundStyle(Ink.printSoft)
                                    .lineLimit(1).minimumScaleFactor(0.8)
                            }
                        }
                    }
                    .padding(.horizontal, 18).padding(.top, 16)

                    VStack(spacing: 3) {
                        Text("TIENI PREMUTO PER CONFRONTARE")
                            .font(.futura(11, bold: true)).tracking(1.5)
                            .lineLimit(1).minimumScaleFactor(0.75)
                        Text(verbatim: referenceNote)
                            .font(.typed(12))
                    }
                    .foregroundStyle(comparing ? Ink.paper : Ink.print)
                    .frame(maxWidth: .infinity).padding(.vertical, 11).padding(.horizontal, 8)
                    .background(comparing ? Ink.print : Color.clear)
                    .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.4))
                    .hold($comparing)
                    .padding(.horizontal, 18).padding(.top, 18)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isButton)
                    .accessibilityAction { comparing.toggle() }

                    Text("La tavola è disegnata, ed è sempre la stessa: così una resa si confronta con l'altra. Il campione passa dallo stesso sviluppo delle tue fotografie; i particolari sono ingranditi come su una stampa grande, per vedere la grana.")
                        .font(.typed(12)).foregroundStyle(Ink.printSoft).lineSpacing(2)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 18).padding(.top, 14).padding(.bottom, 30)
                }
            }
            .background(Paper())
        }
        .background(Paper(color: Ink.paperShade).ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(4)
        .task { await load() }
        .onAppear { if state.debugCompare { comparing = true } }
        .onDisappear {
            let room = state.darkroom
            Task { await room.clearSamples() }
        }
    }

    private func label(_ spot: TestCard.Spot) -> String {
        switch spot {
        case .house: return subject.kind == .lens ? "AL CENTRO" : "COLORI E GRANA"
        case .corner: return "ALL'ANGOLO"
        case .lights, .sun: return "LE ALTE LUCI"
        }
    }

    /// Una stampa appoggiata sul foglio, col suo margine bianco.
    private func picture(_ i: Int, aspect: Double, border: CGFloat) -> some View {
        let shown = comparing ? (others[i] ?? prints[i]) : prints[i]
        return ZStack {
            Ink.paperShade
            if let shown {
                Image(decorative: shown, scale: 1).resizable().interpolation(.high)
            }
        }
        .aspectRatio(aspect, contentMode: .fit)
        .padding(border)
        .background(Color(red: 0.985, green: 0.98, blue: 0.965))
        .shadow(color: .black.opacity(0.22), radius: 3, y: 2)
        .accessibilityHidden(true)
    }

    private func load() async {
        let room = state.darkroom
        let a = aspect
        let windows = subject.spots.map { TestCard.window($0, aspect: a) }
        func develop(_ setup: ShotSetup, keep: (Int, CGImage?) -> Void) async {
            let whole = try? await room.sample(SampleSpec(setup: setup, long: 1200))
            if Task.isCancelled { return }
            keep(0, whole)
            for (i, window) in windows.enumerated() {
                let detail = try? await room.sample(SampleSpec(setup: setup, long: 620, window: window))
                if Task.isCancelled { return }
                keep(i + 1, detail)
            }
        }
        await develop(subject.setup) { prints[$0] = $1 }
        switch subject.reference {
        case .setup(let other, _):
            await develop(other) { others[$0] = $1 }
        case .card:
            let made = await Task.detached(priority: .userInitiated) { () -> [CGImage?] in
                let whole = TestCard.image(aspect: a, height: max(8, Int((1200 / a).rounded())))
                guard let fine = TestCard.image(aspect: a, height: min(2000, Int(3600 / a))) else { return [whole, nil, nil] }
                return [whole] + windows.map { TestCard.crop(fine, to: $0) }
            }.value
            if !Task.isCancelled { others = made }
        }
    }
}

private extension View {
    /// Finché il dito resta giù, si guarda il termine di confronto.
    func hold(_ pressing: Binding<Bool>) -> some View {
        contentShape(Rectangle())
            .onLongPressGesture(minimumDuration: 600, maximumDistance: 80, perform: {}, onPressingChanged: { pressing.wrappedValue = $0 })
    }
}
