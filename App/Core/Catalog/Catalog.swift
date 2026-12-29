import Foundation

/// Accesso al catalogo: fotocamere e ottiche (da JSON nelle risorse), pellicole (da `Films`).
public final class Catalog: @unchecked Sendable {
    public static let shared = Catalog()

    public let cameras: [Camera]
    public let lenses: [Lens]
    /// Id innesto → nome leggibile.
    public let mounts: [String: String]

    private let cameraByID: [String: Camera]
    private let lensByID: [String: Lens]
    private let lensesByMount: [String: [Lens]]

    static var bundle: Bundle {
        #if SWIFT_PACKAGE
        return Bundle.module
        #else
        return Bundle.main
        #endif
    }

    private init() {
        let urls = (Self.bundle.urls(forResourcesWithExtension: "json", subdirectory: nil) ?? [])
            .sorted { $0.lastPathComponent.localizedStandardCompare($1.lastPathComponent) == .orderedAscending }
        let decoder = JSONDecoder()
        var cams: [Camera] = [], lens: [Lens] = [], mnt: [String: String] = [:]
        for url in urls {
            let name = url.deletingPathExtension().lastPathComponent
            guard let data = try? Data(contentsOf: url) else { continue }
            do {
                if name.hasPrefix("cameras") { cams += try decoder.decode([Camera].self, from: data) }
                else if name.hasPrefix("lenses") { lens += try decoder.decode([Lens].self, from: data) }
                else if name.hasPrefix("mounts") { mnt = try decoder.decode([String: String].self, from: data) }
            } catch {
                print("Catalogo: \(url.lastPathComponent) non leggibile – \(error)")
            }
        }
        if cams.isEmpty || lens.isEmpty {
            // senza risorse (prime prove del motore) resta almeno un corredo minimo
            cams = [Self.fallbackCamera]
            lens = [Self.fallbackLens]
            mnt = ["nikon-f": "Nikon F"]
        }
        cameras = cams
        lenses = lens
        mounts = mnt
        cameraByID = Dictionary(cams.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        lensByID = Dictionary(lens.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        lensesByMount = Dictionary(grouping: lens, by: { $0.mount })
    }

    public func camera(_ id: String) -> Camera? { cameraByID[id] }
    public func lens(_ id: String) -> Lens? { lensByID[id] }
    public func mountName(_ id: String) -> String { mounts[id] ?? id }

    /// Ottiche montabili su una fotocamera, dalla più corta alla più lunga.
    public func lenses(for camera: Camera) -> [Lens] {
        if let fixed = camera.lens, let l = lensByID[fixed] { return [l] }
        guard let mount = camera.mount else { return [] }
        return (lensesByMount[mount] ?? []).sorted { ($0.focal, $0.maxAperture) < ($1.focal, $1.maxAperture) }
    }

    /// L'ottica "normale" di un corredo: quella con la focale più vicina alla diagonale del formato.
    public func defaultLens(for camera: Camera) -> Lens? {
        let all = lenses(for: camera)
        // di serie una macchina esce con un normale a focale fissa: lo zoom si monta per scelta
        let fixed = all.filter { !$0.isZoom }
        let list = fixed.isEmpty ? all : fixed
        let diag = Formats.get(camera.formats.first ?? "135").diagonal
        return list.min { abs(log($0.focal / diag)) < abs(log($1.focal / diag)) }
    }

    /// Le usa e getta escono dalla fabbrica già cariche: ognuna con la sua pellicola.
    static let preloaded: [String: String] = [
        "kodak-funsaver": "max800", "fujifilm-quicksnap": "superia400",
        "ilford-hp5-single-use": "hp5", "lomography-simple-use": "lomo400",
    ]
    /// Quelle sigillate non si ricaricano (la Simple Use di Lomography sì) e danno 27 pose.
    private static let sealed: Set<String> = ["kodak-funsaver", "fujifilm-quicksnap", "ilford-hp5-single-use"]

    /// La fotocamera è sigillata: la pellicola è quella con cui è nata.
    public func isSealed(_ camera: Camera) -> Bool { Self.sealed.contains(camera.id) }

    /// Pellicole caricabili in una fotocamera.
    public func films(for camera: Camera) -> [FilmStock] {
        if isSealed(camera), let id = Self.preloaded[camera.id], let film = Films.get(id) { return [film] }
        return Films.all.filter { $0.types.contains(camera.filmType) }
    }

    public func defaultFilm(for camera: Camera) -> FilmStock {
        let list = films(for: camera)
        if let id = Self.preloaded[camera.id], let film = list.first(where: { $0.id == id }) { return film }
        return list.first { $0.id == "portra400" } ?? list.first ?? Films.all[0]
    }

    /// Quante pose dà un caricatore in questa fotocamera.
    public func frames(for camera: Camera, format: FilmFormat) -> Int {
        isSealed(camera) ? 27 : format.frames
    }

    static let fallbackCamera = Camera(
        id: "nikon-fm2", brand: "Nikon", model: "FM2", year: 1982, type: "slr", filmType: "135", formats: ["135"],
        mount: "nikon-f", lens: nil,
        shutter: .init(fastest: 1.0 / 4000, slowest: 1, bulb: true, kind: "focal-metal"),
        modes: ["M"], fixedExposure: nil, meter: "center", viewfinder: "slr", dateBack: false, flash: false,
        lightLeak: 0, sound: "slr",
        blurb: "Meccanica, indistruttibile, otturatore a 1/4000: la reflex manuale per eccellenza.")

    static let fallbackLens = Lens(
        id: "nikkor-50-1.4-ais", mount: "nikon-f", brand: "Nikon", name: "Nikkor 50mm f/1.4 AI‑S",
        focal: 50, maxAperture: 1.4, minAperture: 16, blades: 7, year: 1981, coating: "multi",
        sharpness: 0.86, softOpen: 0.45, cornerSoft: 0.3, vignette: 1.4, distortion: 0.012, ca: 0.25,
        flare: 0.25, swirl: 0, contrast: 1.0, warmth: 0.02,
        blurb: "Il normale luminoso di casa Nikon: morbido a tutta apertura, tagliente da f/4.")
}
