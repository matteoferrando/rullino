import CoreGraphics
import Foundation

/// Un campione del catalogo: la tavola di prova fotografata con un corredo e sviluppata dal motore vero.
struct SampleSpec: Sendable {
    var setup: ShotSetup
    /// Lato lungo della stampa, in pixel.
    var long: Int = SampleSpec.small
    /// Il particolare da stampare (centro e lati, in frazioni del fotogramma). Vuoto = tutta la tavola.
    var window: SIMD4<Float>? = nil

    /// La misura dei riquadri nelle righe del catalogo.
    static let small = 264

    /// Quanto è alta la stampa rispetto a quanto è larga.
    var ratio: Double {
        let a = setup.format.w / setup.format.h
        guard let w = window else { return 1 / a }
        return Double(w.w) / max(Double(w.z) * a, 1e-6)
    }

    /// Due campioni con la stessa chiave sono la stessa stampa.
    var key: String {
        let s = setup, d = s.development
        var parts = [s.lens.id, s.film.id, s.format.id, String(format: "%.2f", s.aperture), String(format: "%.1f", s.lens.focal),
                     String(format: "%.2f", s.eiStops), String(format: "%.2f", s.expired),
                     d.developerID ?? "-", "\(d.n)", d.agitation.rawValue, d.bleachBypass ? "s" : "-", "\(d.paperGrade)", d.toning.rawValue,
                     s.filters.map(\.id).joined(separator: "+"), "\(long)"]
        if let w = window { parts.append(String(format: "%.3f,%.3f,%.3f,%.3f", w.x, w.y, w.z, w.w)) }
        return parts.joined(separator: "|")
    }
}

/// Quello che si guarda sul foglio di prova, e con che cosa lo si confronta tenendo premuto.
struct SampleSubject: Identifiable {
    enum Kind { case film, lens, filter, development }
    enum Reference {
        /// La tavola com'è, senza macchina né pellicola.
        case card
        /// Lo stesso corredo con una cosa diversa: senza filtro, col trattamento di norma, con l'ottica chiusa.
        case setup(ShotSetup, String)
    }

    let id = UUID()
    var kind: Kind
    var title: String
    var setup: ShotSetup
    var reference: Reference
    /// Con che cosa è stato fatto il campione, da scrivere sotto la stampa.
    var caption: String

    /// I due particolari da ingrandire: di un'ottica interessano il centro e l'angolo, del resto la grana e le luci.
    var spots: [TestCard.Spot] {
        if kind == .lens { return [.house, .corner] }
        // raggi, aloni e nebbie si giudicano attorno al sole; il resto sui riflessi dell'acqua
        let glow = setup.filters.contains { $0.star > 0 || $0.mist > 0 || $0.veil > 0 }
        return [.house, glow ? .sun : .lights]
    }
}

/// I campioni già stampati: sfogliando il catalogo non si rifanno ogni volta.
@MainActor
final class SampleBank {
    static let shared = SampleBank()

    private final class Print {
        let image: CGImage
        init(_ image: CGImage) { self.image = image }
    }
    private let prints = NSCache<NSString, Print>()
    private var running: [String: Task<CGImage?, Never>] = [:]

    private init() { prints.countLimit = 140 }

    /// Il campione, se è già stato stampato.
    func ready(_ spec: SampleSpec) -> CGImage? { prints.object(forKey: spec.key as NSString)?.image }

    func image(_ spec: SampleSpec, darkroom: Darkroom) async -> CGImage? {
        let key = spec.key
        if let hit = prints.object(forKey: key as NSString) { return hit.image }
        if let task = running[key] { return await task.value }
        let task = Task<CGImage?, Never> { try? await darkroom.sample(spec) }
        running[key] = task
        let image = await task.value
        running[key] = nil
        // in memoria restano solo i riquadri piccoli: le stampe del foglio di prova si rifanno quando servono
        if let image, spec.long <= SampleSpec.small { prints.setObject(Print(image), forKey: key as NSString) }
        return image
    }

    func forget() { prints.removeAllObjects() }
}

extension AppState {
    /// Il diaframma «di lavoro» di un'ottica: f/8, o quello che le si avvicina di più.
    static func workingAperture(_ lens: Lens) -> Double { min(max(8, lens.maxAperture), max(lens.minAperture, lens.maxAperture)) }

    /// Il corredo in mano, pronto per un campione: esposizione giusta, pellicola fresca, niente filtri,
    /// trattamento di norma, ottica al diaframma di lavoro. Si cambia solo quello che il campione deve mostrare.
    func sampleSetup(film: FilmStock? = nil, lens: Lens? = nil, aperture: Double? = nil, filters: [LensFilter] = [],
                     development: Development = Development(), ei: Int? = nil, expired: Double = 0) -> ShotSetup {
        let film = film ?? self.film
        let lens = lens ?? self.lens
        var s = ShotSetup(camera: camera, lens: lens, film: film, format: format, aperture: aperture ?? Self.workingAperture(lens))
        s.filters = filters
        s.development = development
        s.expired = expired
        if let ei { s.eiStops = log2(Double(ei) / Double(max(film.iso, 1))) }
        s.seed = 7
        return s
    }

    private func through(_ lens: Lens, aperture: Double) -> String {
        tr("%@ · %@mm a f/%@", Names.camera(camera), Exposure.ring(aperture: lens.focal), Exposure.ring(aperture: aperture))
    }

    func sample(film f: FilmStock) -> SampleSubject {
        let setup = sampleSetup(film: f)
        return SampleSubject(kind: .film, title: Names.film(f), setup: setup, reference: .card,
                             caption: [through(setup.lens, aperture: setup.aperture), tr("trattamento di norma")].joined(separator: " · "))
    }

    func sample(lens l: Lens) -> SampleSubject {
        let open = sampleSetup(lens: l, aperture: l.maxAperture)
        let stop = Self.workingAperture(l)
        // chiudendo di almeno uno stop l'ottica cambia faccia: è il confronto che serve
        let reference: SampleSubject.Reference = stop >= l.maxAperture * 1.4
            ? .setup(sampleSetup(lens: l, aperture: stop), tr("chiusa a f/%@", Exposure.ring(aperture: stop)))
            : .card
        return SampleSubject(kind: .lens, title: Names.lens(l), setup: open, reference: reference,
                             caption: [tr("a tutta apertura, f/%@", Exposure.ring(aperture: l.maxAperture)), Names.film(film)].joined(separator: " · "))
    }

    func sample(filter f: LensFilter) -> SampleSubject {
        let setup = sampleSetup(filters: [f])
        return SampleSubject(kind: .filter, title: Lingua.translate(f.name), setup: setup, reference: .setup(sampleSetup(), tr("senza filtro")),
                             caption: [Names.film(film), through(setup.lens, aperture: setup.aperture)].joined(separator: " · "))
    }

    /// La scheda di sviluppo del rullino in macchina, così com'è compilata adesso.
    var sheetSetup: ShotSetup { sampleSetup(development: roll.development, ei: roll.ei, expired: roll.expired) }

    /// La scheda è ancora quella di norma: sensibilità nominale, bagno suo, pellicola fresca.
    var sheetIsStandard: Bool { roll.development.isStandard && roll.ei == film.iso && roll.expired < 0.05 }

    func sampleOfSheet() -> SampleSubject {
        let setup = sheetSetup
        var notes = [Names.film(film), "EI \(roll.ei)"]
        if let d = Developers.resolve(roll.development, film: film) {
            notes.append("\(Names.developer(d)) \(Lingua.translate(d.dilution)) \(Developers.label(n: roll.development.n))")
        }
        return SampleSubject(kind: .development, title: tr("Scheda di sviluppo"), setup: setup,
                             reference: sheetIsStandard ? .card : .setup(sampleSetup(), tr("trattamento di norma")),
                             caption: notes.joined(separator: " · "))
    }
}
