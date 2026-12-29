import SwiftUI
import UniformTypeIdentifiers

/// La scheda di un corredo: macchina, ottica e pellicola già scelte insieme.
struct KitCard: View {
    @EnvironmentObject private var state: AppState
    let kit: Kit
    var inHand = false

    var body: some View {
        let camera = state.catalog.camera(kit.cameraID)
        let lens = kit.lensID.flatMap { state.catalog.lens($0) } ?? camera.flatMap { state.catalog.defaultLens(for: $0) }
        let film = Films.get(kit.filmID)
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                if let camera { CameraGlyph(camera: camera) }
                Spacer(minLength: 4)
                if let film { FilmLabel(film: film, ei: kit.ei, width: 54) }
            }
            .frame(height: 44, alignment: .top)
            Text(kit.name + "\u{00A0}")
                .font(.poster(19)).foregroundStyle(Ink.print)
                .lineLimit(2).minimumScaleFactor(0.75)
                .fixedSize(horizontal: false, vertical: true)
            if !kit.note.isEmpty {
                Text(kit.note)
                    .font(.typed(11.5)).foregroundStyle(Ink.print).lineSpacing(1.5)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 2)
            Text(verbatim: gear(camera, lens, film))
                .font(.futura(9.5)).foregroundStyle(Ink.printSoft)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(11)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(Paper(color: Color(red: 0.955, green: 0.93, blue: 0.87)))
        .overlay(Rectangle().strokeBorder(inHand ? Ink.spot : Ink.print.opacity(0.45), lineWidth: inHand ? 1.6 : 0.8))
        .overlay(alignment: .topLeading) {
            // una linguetta che sporge dal bordo: non copre né la macchina né il titolo
            if inHand {
                Text("IN MANO")
                    .font(.futura(8.5, bold: true)).tracking(1.3).foregroundStyle(Ink.paper)
                    .padding(.horizontal, 6).padding(.vertical, 2.5)
                    .background(Ink.spot)
                    .fixedSize()
                    .offset(x: 10, y: -8)
            }
        }
        .shadow(color: .black.opacity(0.16), radius: 2, y: 1.5)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func gear(_ camera: Camera?, _ lens: Lens?, _ film: FilmStock?) -> String {
        var parts: [String] = []
        if let camera { parts.append(Names.camera(camera)) }
        if let lens, camera?.hasInterchangeableLenses == true { parts.append(Names.lens(lens)) }
        if let film { parts.append(Names.film(film)) }
        return parts.joined(separator: " · ")
    }
}

/// Il foglio dei corredi: quelli pronti, e quelli salvati da chi usa l'app.
struct KitsSheet: View {
    @EnvironmentObject private var state: AppState
    @Environment(\.dismiss) private var dismiss
    /// Primo avvio: si sceglie da dove cominciare.
    var welcome = false
    /// Chiamata dopo aver preso un corredo, al posto della semplice chiusura.
    var taken: (() -> Void)?
    @State private var pending: Kit?
    @State private var naming = false
    @State private var name = ""
    @State private var renaming: Kit?

    var body: some View {
        let hand = welcome ? nil : state.kitInHand?.id
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) {
                    Text((welcome ? tr("DA DOVE COMINCI?") : tr("CORREDI")) + "\u{00A0}").font(.poster(30)).foregroundStyle(Ink.print)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 8)
                    if !welcome {
                        Button { dismiss() } label: {
                            Text("CHIUDI").font(.futura(11, bold: true)).tracking(1.5).foregroundStyle(Ink.paper)
                                .padding(.horizontal, 10).padding(.vertical, 6).background(Ink.print)
                                .reach(top: 9, bottom: 9, sides: 6)
                        }
                        .buttonStyle(.plain)
                    }
                }
                Text(welcome
                     ? "Scegli un corredo già pronto: macchina, ottica e pellicola che stanno bene insieme. Ogni pezzo si cambia quando vuoi, toccandolo sulla macchina."
                     : "Macchina, ottica, pellicola, filtri e sviluppo scelti insieme. Tocca un corredo per prenderlo in mano.")
                    .font(.reading(13)).foregroundStyle(Ink.print).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 18).padding(.top, 20).padding(.bottom, 12)

            ScrollView {
                VStack(alignment: .leading, spacing: 0) {
                    grid(Kits.builtin, hand: hand)
                    if !welcome { mine(hand: hand) }
                }
                .padding(.bottom, 24)
            }
            .background(Paper())

            if welcome {
                Button { dismiss() } label: {
                    Text("COMINCIO CON QUELLA CHE HO IN MANO")
                        .font(.futura(11, bold: true)).tracking(1.4).foregroundStyle(Ink.paper)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .frame(maxWidth: .infinity).padding(.vertical, 13)
                        .background(Ink.print)
                }
                .buttonStyle(.plain)
                .padding(.horizontal, 18).padding(.vertical, 12)
            }
        }
        .background(Paper(color: Ink.paperShade).ignoresSafeArea())
        .environment(\.colorScheme, .light)
        .presentationCornerRadius(4)
        .confirmationDialog("Nella macchina c'è un rullino iniziato", isPresented: Binding(get: { pending != nil }, set: { if !$0 { pending = nil } }),
                            titleVisibility: .visible, presenting: pending) { kit in
            Button("Riavvolgi e carica la pellicola del corredo") { take(kit, keepRoll: false) }
            Button("Tieni il rullino che c'è") { take(kit, keepRoll: true) }
            Button("Annulla", role: .cancel) {}
        } message: { _ in
            Text("Prendere questo corredo vuol dire cambiare pellicola. Il rullino iniziato viene riavvolto: le pose rimaste vanno perse.")
        }
        .alert(Text(verbatim: tr("Che nome gli dai?")), isPresented: $naming) {
            TextField(tr("nome del corredo"), text: $name)
            Button(tr("Salva")) { state.saveKit(named: name) }
            Button(tr("Annulla"), role: .cancel) {}
        }
        .alert(Text(verbatim: tr("Cambia nome al corredo")), isPresented: Binding(get: { renaming != nil }, set: { if !$0 { renaming = nil } })) {
            TextField(tr("nome del corredo"), text: $name)
            Button(tr("Salva")) { if let k = renaming { state.rename(kit: k.id, to: name) } }
            Button(tr("Annulla"), role: .cancel) {}
        }
    }

    /// I corredi salvati da chi usa l'app.
    private func mine(hand: String?) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline) {
                Text("I TUOI CORREDI").font(.futura(12, bold: true)).tracking(2)
                Spacer()
                Text(verbatim: "\(state.kits.count)").font(.typed(11))
            }
            .foregroundStyle(Ink.paper)
            .padding(.horizontal, 18).padding(.vertical, 6)
            .background(Ink.print)
            .padding(.top, 8)

            VStack(alignment: .leading, spacing: 10) {
                Text(state.kits.isEmpty
                     ? "Quando trovi una combinazione che ti piace, salvala: la ritrovi qui con un tocco."
                     : "Tieni premuto su un tuo corredo per cambiargli nome o eliminarlo.")
                    .font(.reading(12.5)).foregroundStyle(Ink.print).lineSpacing(2)
                    .fixedSize(horizontal: false, vertical: true)
                Button {
                    name = ""
                    naming = true
                } label: {
                    Text("SALVA QUELLO CHE HAI IN MANO")
                        .font(.futura(11, bold: true)).tracking(1.3).foregroundStyle(Ink.print)
                        .lineLimit(1).minimumScaleFactor(0.8)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .overlay(Rectangle().strokeBorder(Ink.print, lineWidth: 1.4))
                }
                .buttonStyle(.plain)
                Text(verbatim: inHand)
                    .font(.futura(10)).foregroundStyle(Ink.printSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.horizontal, 18).padding(.top, 12)
            if !state.kits.isEmpty { grid(state.kits, hand: hand) }
        }
    }

    /// Che cosa finirebbe nel corredo salvato adesso.
    private var inHand: String {
        var parts = [Names.camera(state.camera)]
        if state.camera.hasInterchangeableLenses { parts.append(Names.lens(state.lens)) }
        parts.append(Names.film(state.film))
        parts += state.filters.map { Lingua.translate($0.name) }
        return parts.joined(separator: " · ")
    }

    /// Due schede per riga, alte uguali.
    private func grid(_ kits: [Kit], hand: String?) -> some View {
        let rows = stride(from: 0, to: kits.count, by: 2).map { Array(kits[$0..<min($0 + 2, kits.count)]) }
        return VStack(spacing: 10) {
            ForEach(rows, id: \.first?.id) { row in
                HStack(alignment: .top, spacing: 10) {
                    ForEach(row) { kit in card(kit, hand: hand) }
                    if row.count == 1 { Color.clear.frame(maxWidth: .infinity).frame(height: 1) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, 14)
        .padding(.top, 14)
    }

    private func card(_ kit: Kit, hand: String?) -> some View {
        Button {
            if state.kitRewinds(kit) { pending = kit } else { take(kit, keepRoll: false) }
        } label: {
            KitCard(kit: kit, inHand: kit.id == hand)
        }
        .buttonStyle(.plain)
        .contextMenu {
            if !kit.builtin {
                Button(tr("Cambia nome")) {
                    name = kit.name
                    renaming = kit
                }
                Button(tr("Elimina"), role: .destructive) { state.delete(kit: kit.id) }
            }
        }
    }

    private func take(_ kit: Kit, keepRoll: Bool) {
        state.take(kit, keepRoll: keepRoll)
        if let taken { taken() } else { dismiss() }
    }
}

/// Con i nomi descrittivi, tenendo premuto su una scheda le si dà il nome che si vuole.
struct Renamable: ViewModifier {
    @EnvironmentObject private var state: AppState
    let kind: String
    let id: String
    @State private var asking = false
    @State private var text = ""

    func body(content: Content) -> some View {
        if Names.plain {
            content
                .contextMenu {
                    Button(tr("Dagli un nome")) {
                        text = Names.customName(kind, id) ?? ""
                        asking = true
                    }
                    if Names.customName(kind, id) != nil {
                        Button(tr("Togli il nome"), role: .destructive) {
                            Names.set(nil, kind: kind, id: id)
                            state.namesChanged()
                        }
                    }
                }
                .alert(Text(verbatim: tr("Come lo chiami?")), isPresented: $asking) {
                    TextField(tr("nome"), text: $text)
                    Button(tr("Salva")) {
                        Names.set(text, kind: kind, id: id)
                        state.namesChanged()
                    }
                    Button(tr("Annulla"), role: .cancel) {}
                }
        } else {
            content
        }
    }
}

extension View {
    func renamable(_ kind: String, _ id: String) -> some View { modifier(Renamable(kind: kind, id: id)) }
}

/// Un file di nomi da esportare o importare.
struct NamesFile: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var data: Data
    init(data: Data) { self.data = data }
    init(configuration: ReadConfiguration) throws { data = configuration.file.regularFileContents ?? Data() }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: data) }
}
