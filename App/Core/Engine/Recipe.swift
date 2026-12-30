import Foundation
import simd

/// Tutto ciò che definisce uno scatto: macchina, ottica, pellicola e regolazioni.
public struct ShotSetup: Sendable {
    public var camera: Camera
    public var lens: Lens
    public var film: FilmStock
    public var format: FilmFormat
    /// Diaframma impostato (numero f).
    public var aperture: Double
    /// Errore di esposizione in stop rispetto alla lettura dell'esposimetro per la sensibilità impostata (+ = sovraesposto).
    public var exposureDelta: Double = 0
    /// Sensibilità impostata sulla ghiera, in stop rispetto a quella nominale (+1 = una 400 esposta a 800).
    public var eiStops: Double = 0
    /// Scelte di camera oscura: rivelatore, tempo, agitazione, stampa.
    public var development = Development()
    /// Pellicola scaduta: 0 = fresca, 1 = molto vecchia.
    public var expired: Double = 0
    public var filters: [LensFilter] = []
    /// Intensità delle infiltrazioni di luce per questo scatto (0 = nessuna).
    public var leak: Double = 0
    /// false = mirino ottico: si vede la scena attraverso l'ottica, senza la resa della pellicola.
    public var filmPreview: Bool = true
    /// Applica la specchiatura del mirino a pozzetto o del vetro smerigliato (solo anteprima).
    public var mirrorFinder: Bool = false
    /// Rotazione oraria, in gradi, che raddrizzerà l'immagine finale: dice ai filtri digradanti dov'è il cielo.
    public var uprightRotation: Double = 0
    /// Correzione data in stampa, in stop: + = stampa più chiara. Non tocca il negativo.
    public var printStops: Double = 0
    /// Tempi veri: di quanti stop lo scatto del telefono è arrivato più scuro del dovuto. Si recuperano qui,
    /// prima che la luce arrivi sulla pellicola: l'esposizione della pellicola non cambia.
    public var sourceLift: Double = 0
    public var seed: UInt64 = 1
    /// Solo nel mirino, mettendo a fuoco a mano: l'aiuto che il mirino dà…
    public var focusAid: ManualFocus.Aid = .none
    /// …e di quanto la ghiera è fuori fuoco, in diottrie (positivo: regolata più vicino del soggetto).
    public var focusError: Double = 0
    /// Solo nel mirino: il telefono è girato di un quarto di giro e i comandi con lui.
    /// +1 = cima del telefono a sinistra (chi guarda ha il suo «alto» verso destra dello schermo), −1 = cima a destra.
    /// Specchiature e aiuti di messa a fuoco seguono la macchina, non lo schermo.
    public var finderQuarter: Int = 0

    public init(camera: Camera, lens: Lens, film: FilmStock, format: FilmFormat, aperture: Double) {
        self.camera = camera; self.lens = lens; self.film = film; self.format = format; self.aperture = aperture
    }
}

/// Geometria del fotogramma sorgente (anteprima video o foto).
public struct SourceInfo: Sendable {
    public var width: Int
    public var height: Int
    /// Tangente di metà angolo di campo lungo il lato lungo del sorgente.
    public var tanHalfLong: Double
    public init(width: Int, height: Int, tanHalfLong: Double) {
        self.width = width; self.height = height; self.tanHalfLong = tanHalfLong
    }
    /// Sorgente con la focale equivalente indicata (riferita a un sensore 4:3).
    public init(width: Int, height: Int, equivFocal: Double) {
        self.init(width: width, height: height, tanHalfLong: 17.31 / equivFocal)
    }
}

/// Parametri risolti che il motore applica: il risultato di macchina + ottica + pellicola + regolazioni.
public struct Recipe: Sendable {
    public var crop: SIMD4<Float> = [0.5, 0.5, 0.5, 0.5]
    public var aspect: SIMD2<Float> = [0.83, 0.55]
    public var flip: SIMD2<Float> = [1, 1]
    public var distort: Float = 0
    public var ca: Float = 0
    public var swirl: Float = 0
    public var vignette: Float = 0
    public var softBase: Float = 0
    public var softCorner: Float = 0
    /// Mirino, fuoco a mano: 0 nessun aiuto, 1 stigmometro con microprismi, 2 telemetro.
    public var aidKind: Float = 0
    /// Di quanto l'aiuto sposta le sue due immagini (angolo del fotogramma = 1; il segno dice da che parte).
    public var aidOffset: Float = 0
    /// Stigmometro: raggio del cerchio spezzato e della corona. Telemetro: semilati del riquadro.
    public var aidSize: SIMD2<Float> = .zero
    /// Com'è girato l'aiuto rispetto allo schermo: (1, 0) dritto, (0, 1) e (0, −1) di un quarto di giro.
    public var aidTurn: SIMD2<Float> = [1, 0]
    /// Quanto è sfocata l'immagine sul vetro smerigliato quando si è fuori fuoco (raggio, angolo = 1).
    public var viewBlur: Float = 0
    public var expand: Float = 1
    /// Tempi veri: la luce da rendere allo scatto prima di ogni altro conto (1 = niente).
    public var sourceGain: Float = 1
    public var gain: SIMD3<Float> = [1, 1, 1]
    public var mist: Float = 0
    public var veil: Float = 0
    public var softSigma: Float = 0.006
    public var haloColor: SIMD3<Float> = [1, 0.28, 0.06]
    public var haloStrength: Float = 0
    public var haloSigma: Float = 0.006
    public var haloThreshold: Float = 0.9
    public var preMix: [SIMD3<Float>] = [[1, 0, 0], [0, 1, 0], [0, 0, 1]]
    public var latUnder: SIMD3<Float> = [5, 5, 5]
    public var latOver: SIMD3<Float> = [8, 8, 8]
    public var norm: Float = 0
    public var grainAmount: Float = 0
    public var grainSizeFrac: Float = 0.0008
    public var grainChroma: Float = 0.5
    public var grainCoarse: Float = 0.6
    public var seed: SIMD4<Float> = .zero
    public var leakA: [SIMD4<Float>] = [.zero, .zero]
    public var leakB: [SIMD4<Float>] = [.zero, .zero]
    public var bypass: Bool = false
    public var gradRGB: SIMD3<Float> = [1, 1, 1]
    public var gradAmount: Float = 0
    public var gradUp: SIMD2<Float> = [0, 1]
    public var gradSoft: Float = 0.45
    public var starRays: Int = 0
    public var starStrength: Float = 1
    public var starLength: Float = 0.11
    public var starAngle: Float = 0
    public var starThreshold: Float = 2.85
    /// Resa finale (pellicola + sviluppo + ottica) da cui si genera la LUT.
    public var look = FilmLook()
    /// L'ottica scelta è più grandangolare di quanto il telefono riesca a inquadrare.
    public var fovLimited: Bool = false
    /// Ritaglio nel sorgente: (x, y, larghezza, altezza) in frazioni 0…1, origine in alto a sinistra.
    public var cropRect: SIMD4<Double> = [0, 0, 1, 1]
    /// Ristampa: la parte del fotogramma che finisce sul foglio (xy = centro, zw = lati, in frazioni del fotogramma
    /// così come lo rende il motore). Ottica, infiltrazioni e grana restano quelle di tutto il fotogramma:
    /// stampandone una parte, la grana si ingrandisce con lei.
    public var window: SIMD4<Float> = [0.5, 0.5, 1, 1]
    /// Ristampa: mascherature e bruciature, già girate come il motore rende il fotogramma. Vuoto = nessuna.
    public var mask: PrintMask? = nil

    public init() {}
}

/// Generatore deterministico (stesso seme → stesso scatto).
struct SeededRandom {
    var state: UInt64
    init(_ seed: UInt64) { state = seed &* 0x9E3779B97F4A7C15 | 1 }
    mutating func next() -> Double {
        state ^= state << 13; state ^= state >> 7; state ^= state << 17
        return Double(state >> 11) / Double(1 << 53)
    }
    mutating func range(_ a: Double, _ b: Double) -> Double { a + (b - a) * next() }
}

public enum RecipeBuilder {

    /// Applica sviluppo, stampa, invecchiamento e contrasto dell'ottica alla resa di base della pellicola.
    public static func developedLook(_ s: ShotSetup) -> FilmLook {
        var L = s.film.look
        let dev = s.development
        let developer = Developers.resolve(dev, film: s.film)
        let native = Developers.nativeFamily(of: s.film)

        // ── Tempo di sviluppo: più lungo = più contrasto e più grana ──
        let n = Double(dev.n)
        if n != 0 {
            L.contrast *= 1 + 0.09 * n
            L.grain *= Float(max(0.65, 1 + 0.32 * n))
            L.expSat *= 1 + 0.04 * n
            if n > 0 {
                L.latUnder -= Float(0.5 * n)
                L.black += 0.006 * n
            }
        }

        // ── Bagno ──
        if let d = developer, let native {
            if d.family == .bw {
                if L.kind == .color {
                    // pellicola colore in un rivelatore B/N: resta l'immagine d'argento, sottile e granulosa
                    L.kind = .bw
                    L.bwMix = [0.30, 0.55, 0.15]
                    L.contrast *= 0.82; L.grain *= 1.5
                    L.black += 0.04; L.white -= 0.03
                    L.tone = [0.006, 0.002, -0.006]
                    L.halationColor = [1, 1, 1]
                }
                L.grain *= d.grain
                L.grainSize *= d.grainSize
                L.acutance = min(1, max(0, L.acutance + d.acutance))
                L.contrast *= d.contrast
                L.black += d.fog
                L.tone += d.stain
                var comp = d.compensating
                switch dev.agitation {
                case .continuous: L.contrast *= 1.06; L.grain *= 1.06
                case .normal: break
                case .minimal: comp += 0.25; L.acutance = min(1, L.acutance + 0.04)
                case .stand:
                    comp += 0.6; L.acutance = min(1, L.acutance + 0.08)
                    L.contrast *= 0.94; L.grain *= 1.08
                }
                comp = min(comp, 1)
                if comp > 0 {
                    // effetto compensatore: il rivelatore si esaurisce nelle zone dense e le luci restano leggibili
                    L.shoulder *= 1 - 0.4 * comp
                    L.latOver += Float(1.5 * comp)
                    L.contrast *= 1 - 0.06 * comp
                }
            } else if native != d.family, L.kind == .color {
                switch (native, d.family) {
                case (.e6, .c41):
                    // diapositiva sviluppata in C‑41: contrasto violento, luci gialle, ombre blu
                    L.contrast *= 1.18; L.expSat *= 1.25; L.norm = 0.55
                    L.chOffset += [-0.12, 0.28, -0.22]
                    L.shadowTint += [-0.012, 0.0, 0.035]
                    L.highlightTint += [0.02, 0.03, -0.035]
                    L.grain *= 1.3
                case (.c41, .e6), (.ecn2, .e6):
                    // negativo sviluppato in E‑6: dominante magenta, colori strani, grana evidente
                    L.contrast *= 1.2; L.saturation *= 0.9; L.norm = 0.3
                    L.chOffset += [0.18, -0.22, 0.2]
                    L.shadowTint += [0.01, -0.008, 0.02]
                    L.grain *= 1.4
                case (.ecn2, .c41):
                    L.contrast *= 1.1; L.expSat *= 1.08
                    L.chOffset += [0.03, 0, -0.03]
                default: break
                }
            }
        }

        // ── Salto della sbianca: l'argento resta sopra i coloranti ──
        if dev.bleachBypass, L.kind == .color {
            L.saturation *= 0.58
            L.contrast *= 1.25
            L.grain *= 1.35
            L.black = max(0.004, L.black - 0.012)
            L.shoulder *= 1.25
        }

        // ── Stampa in bianco e nero: gradazione della carta e viraggio ──
        if L.kind == .bw {
            L.contrast *= 1 + 0.13 * Double(dev.paperGrade - 2)
            switch dev.toning {
            case .none: break
            case .selenium:
                L.black = max(0.006, L.black - 0.008); L.contrast *= 1.03
                L.tone += [0.008, -0.003, 0.004]
                L.shadowTint += [0.012, 0.0, 0.010]
            case .sepia:
                L.black += 0.012
                L.tone += [0.050, 0.014, -0.045]
                L.highlightTint += [0.010, 0.004, -0.012]
            case .gold:
                L.tone += [-0.022, 0.0, 0.034]
                L.shadowTint += [-0.006, 0.0, 0.012]
            case .lith:
                L.contrast *= 1.22; L.toe *= 1.6; L.shoulder *= 0.75
                L.grain *= 1.7; L.grainSize *= 1.15
                L.tone += [0.040, 0.008, -0.035]
                L.highlightTint += [0.030, 0.008, -0.022]
            }
        }

        // ── Pellicola scaduta ──
        if s.expired > 0 {
            let e = s.expired
            L.black += 0.07 * e
            L.contrast *= 1 - 0.22 * e
            L.expSat *= 1 - 0.2 * e
            L.saturation *= 1 - 0.15 * e
            L.grain *= Float(1 + e)
            if L.kind == .color {
                L.chOffset += SIMD3<Double>(0.14, -0.10, -0.18) * e
                L.shadowTint += SIMD3<Double>(0.02, 0.0, 0.016) * e
            }
        }

        // ── Polarizzatore: cielo più scuro, colori senza riflessi ──
        let polar = Double(s.filters.map(\.polar).max() ?? 0)
        if polar > 0 {
            if L.kind == .color {
                L.saturation *= 1 + 0.08 * polar
                var blue = L.hue[.blue] ?? HueAdjust(), cyan = L.hue[.cyan] ?? HueAdjust(), green = L.hue[.green] ?? HueAdjust()
                blue.sat *= 1 + 0.25 * polar; blue.lum -= 0.22 * polar
                cyan.sat *= 1 + 0.12 * polar; cyan.lum -= 0.10 * polar
                green.sat *= 1 + 0.10 * polar
                L.hue[.blue] = blue; L.hue[.cyan] = cyan; L.hue[.green] = green
            } else {
                L.bwMix += SIMD3<Float>(0.05, 0.03, -0.08) * Float(polar)
            }
            L.contrast *= 1 + 0.03 * polar
        }

        L.contrast *= 1 + (s.lens.contrast - 1) * 0.8
        // tiraggio, rivelatore e agitazione sommano i loro effetti sulla grana, ma non all'infinito
        let baseGrain = s.film.look.grain
        if baseGrain > 0, L.grain > baseGrain { L.grain = baseGrain * pow(L.grain / baseGrain, 0.7) }
        return L
    }

    /// Ritaglio del sorgente che corrisponde all'angolo di campo dell'ottica sul formato scelto.
    /// - Returns: centro e semi-estensione in uv del sorgente, e se il campo è limitato dal telefono.
    public static func crop(focal: Double, format: FilmFormat, portrait: Bool, source: SourceInfo)
        -> (crop: SIMD4<Float>, limited: Bool) {
        let fw = portrait ? format.h : format.w
        let fh = portrait ? format.w : format.h
        let tanX = fw / 2 / focal, tanY = fh / 2 / focal
        let sw = Double(source.width), sh = Double(source.height)
        let tanSrcX = sw >= sh ? source.tanHalfLong : source.tanHalfLong * sw / sh
        let tanSrcY = sh > sw ? source.tanHalfLong : source.tanHalfLong * sh / sw
        var hw = 0.5 * tanX / tanSrcX, hh = 0.5 * tanY / tanSrcY
        let k = min(1, 0.5 / hw, 0.5 / hh)
        hw *= k; hh *= k
        // fino al 5% in meno di campo non si cambia obiettivo: le focali incise sulle ottiche sono nominali quanto basta,
        // e un 24 mm sull'obiettivo principale rende molto meglio che ritagliato dall'ultragrandangolare
        return ([0.5, 0.5, Float(hw), Float(hh)], k < 0.95)
    }

    /// Quello che il mirino fa vedere a chi mette a fuoco a mano. Sulla pellicola non lascia traccia.
    static func focusAid(_ s: ShotSetup, into r: inout Recipe) {
        guard s.focusAid != .none else { return }
        let side = Double(min(r.aspect.x, r.aspect.y))
        let miss = abs(s.focusError), sign: Double = s.focusError < 0 ? -1 : 1
        // sul vetro smerigliato si guarda a tutta apertura: il cerchio di confusione è quello dell'ottica spalancata.
        // Lo scarto arriva continuo dalla ghiera, e tutto qui cresce da zero senza gradini: girando, l'immagine entra a fuoco.
        let circle = ManualFocus.circle(focal: s.lens.focal, aperture: s.lens.maxAperture, error: miss)
        let glass = min(0.035, circle / s.format.diagonal * 1.5)
        switch s.focusAid {
        case .none:
            break
        case .glass:
            // senza altri aiuti si guarda il vetro con la lente d'ingrandimento del pozzetto: la sfocatura si vede prima
            r.viewBlur = Float(min(0.04, circle / s.format.diagonal * 3.5))
        case .split:
            r.viewBlur = Float(glass)
            r.aidKind = 1
            r.aidSize = [Float(side * 0.13), Float(side * 0.26)]
            // il cuneo sposta l'immagine di quanto il fuoco cade lontano dal vetro (f² · scarto, in millimetri).
            // Sul mirino piccolo del telefono lo spostamento vero non si vedrebbe: qui cresce in fretta e poi si ferma.
            let shift = s.lens.focal * s.lens.focal * miss / 1000
            r.aidOffset = Float(sign * 0.06 * (1 - exp(-shift / 0.6)))
        case .patch:
            r.aidKind = 2
            r.aidSize = [Float(side * 0.17), Float(side * 0.11)]
            // il telemetro lavora con la sua base, non con la focale: è sensibile allo stesso modo con ogni ottica
            r.aidOffset = Float(sign * 0.085 * (1 - exp(-miss / 0.45)))
        }
    }

    /// Costruisce la ricetta completa.
    /// - Parameters:
    ///   - portrait: fotogramma verticale (lato lungo in verticale).
    ///   - cropOverride: se il sorgente è già stato ritagliato, il ritaglio da usare al posto di quello calcolato.
    public static func build(_ s: ShotSetup, source: SourceInfo, portrait: Bool,
                             cropOverride: SIMD4<Float>? = nil) -> Recipe {
        var r = Recipe()
        let lens = s.lens, fmt = s.format
        let L = developedLook(s)
        r.look = L

        // ── Geometria ──
        let fw = portrait ? fmt.h : fmt.w
        let fh = portrait ? fmt.w : fmt.h
        let diag = fmt.diagonal
        r.aspect = [Float(fw / diag), Float(fh / diag)]
        let c = crop(focal: lens.focal, format: fmt, portrait: portrait, source: source)
        r.crop = cropOverride ?? c.crop
        r.fovLimited = c.limited
        r.cropRect = [Double(c.crop.x - c.crop.z), Double(c.crop.y - c.crop.w), Double(c.crop.z * 2), Double(c.crop.w * 2)]
        if s.mirrorFinder {
            // il pozzetto scambia destra e sinistra di chi guarda: a telefono girato, sullo schermo è l'altro asse
            if s.camera.viewfinder == "waist" { r.flip = s.finderQuarter == 0 ? [-1, 1] : [1, -1] }
            if s.camera.viewfinder == "ground-glass" { r.flip = [-1, -1] }
        }
        if s.finderQuarter != 0 { r.aidTurn = [0, s.finderQuarter > 0 ? 1 : -1] }

        // ── Ottica ──
        let n = max(s.aperture, lens.maxAperture)
        let stopsDown = max(0, 2 * log2(n / lens.maxAperture))
        let open = exp(-0.9 * stopsDown)
        let hd = diag / 2 // semi-diagonale in mm: le sfocature sono misurate sulla pellicola
        let lensBlur = 0.008 + 0.18 * pow(1 - lens.sharpness, 2.2)
        let openBlur = lens.softOpen * open * 0.05
        let diffraction = 0.00067 * n
        let filmBlur = 0.006 + 0.02 * Double(1 - L.acutance)
        let total = (lensBlur * lensBlur + openBlur * openBlur + diffraction * diffraction + filmBlur * filmBlur).squareRoot()
        r.softBase = Float(total / hd)
        r.softCorner = Float(lens.cornerSoft * 0.14 * (0.35 + 0.65 * exp(-0.6 * stopsDown)) / hd)
        r.swirl = Float(lens.swirl * 0.035 * exp(-0.7 * stopsDown))
        focusAid(s, into: &r)
        r.distort = Float(lens.distortion)
        r.ca = Float(lens.ca * 0.0022)
        let tanCorner = hd / lens.focal
        let natural = 2 * log2(1 + tanCorner * tanCorner) // legge del cos⁴, in stop
        r.vignette = Float(lens.vignette * (0.15 + 0.85 * exp(-0.8 * stopsDown)) + natural * 0.35)

        // ── Filtri ──
        var filterRGB = SIMD3<Float>(1, 1, 1)
        var filterMist: Float = 0, filterVeil: Float = 0, filterCorner: Float = 0
        var irFilter = false
        for f in s.filters {
            if f.infrared {
                irFilter = true
                // su una pellicola infrarossa il filtro lascia passare proprio la luce che serve
                if L.infrared > 0.3 { continue }
            }
            filterRGB *= f.rgb
            filterMist = max(filterMist, f.mist)
            filterVeil = max(filterVeil, f.veil)
            filterCorner = max(filterCorner, f.corner)
            if let g = f.grad, r.gradAmount == 0 {
                r.gradRGB = g
                r.gradAmount = 1
            }
            if f.star > r.starRays {
                r.starRays = f.star
                r.starStrength = f.mist > 0 ? 0.35 : 1
                r.starAngle = f.star == 4 ? 0.42 : (f.star == 8 ? 0.2 : 0.52)
            }
        }
        if r.gradAmount > 0 {
            let a = s.uprightRotation * .pi / 180
            r.gradUp = [Float(-sin(a)), Float(cos(a))]
        }
        r.softCorner += filterCorner * 0.02
        // più filtri impilati su un grandangolo entrano nell'inquadratura
        if s.filters.count >= 2, fmt.equivFocal(lens.focal) < 35 {
            r.vignette += 0.25 * Float(s.filters.count - 1)
        }
        // quanto i filtri tagliano il blu e il verde (0 nessuno, 1 un rosso cupo): è quello che decide l'effetto dell'infrarosso
        let redCut = 1 - min(1, (filterRGB.y + filterRGB.z) / (2 * max(filterRGB.x, 1e-3)))
        // l'esposimetro legge attraverso il filtro: la luminosità resta, cambia solo il colore
        let meterW: SIMD3<Float> = L.kind == .bw ? L.bwMix : [0.2126, 0.7152, 0.0722]
        let through = simd_dot(filterRGB, meterW) / simd_dot(SIMD3<Float>(1, 1, 1), meterW)
        filterRGB /= max(through, 1e-3)
        let w = Float(lens.warmth)
        let warmth = SIMD3<Float>(1 + 0.07 * w, 1, 1 - 0.11 * w)

        // ── Esposizione ──
        let developer = Developers.resolve(s.development, film: s.film)
        let speed = developer?.family == .bw ? (developer?.speed ?? 0) : 0
        // luce ricevuta rispetto a quella che la pellicola vorrebbe alla sua sensibilità reale
        let real = s.exposureDelta - s.eiStops - s.expired * 0.8 + speed
        // un filtro infrarosso lascia passare solo luce che una pellicola normale quasi non vede: l'esposimetro, che
        // l'infrarosso lo sente, dice che va bene, e sul negativo arriva poco o niente. La stampa non lo recupera:
        // chi stampa regola sull'esposizione dichiarata, e il fotogramma resta quasi nero
        let irLoss: Double = irFilter && L.infrared <= 0.3 ? 3 : 0
        let developed = real + 0.8 * Double(s.development.n)
        r.gain = filterRGB * warmth * Float(pow(2, real - irLoss))
        // i raggi di un cross screen nascono dalle luci vere, comunque sia esposto il fotogramma e qualunque filtro ci sia insieme:
        // la soglia segue la luce che arriva alla pellicola
        r.starThreshold *= max(r.gain.x, max(r.gain.y, r.gain.z))
        r.sourceGain = Float(pow(2, min(max(s.sourceLift, 0), 3)))
        r.norm = Float(real - (1 - Double(L.norm)) * developed - s.printStops)

        // ── Diffusione, velatura, alone ──
        let glow = Float(lens.softOpen * open) * 0.22
        r.mist = min(0.6, glow + filterMist * 0.32)
        r.softSigma = filterMist > 0 ? 0.02 : 0.006
        r.veil = Float(lens.flare) * 0.03 + filterMist * 0.015 + filterVeil * 0.09
        r.haloColor = L.halationColor
        r.haloStrength = L.halation
        r.haloSigma = max(0.0015, L.halationRadius / Float(fmt.w))

        // ── Pellicola ──
        if L.kind == .bw {
            var mix = L.bwMix
            if L.infrared > 0 {
                // effetto Wood: fogliame chiarissimo, cielo e acqua neri. Senza filtro una pellicola infrarossa è quasi
                // una pancromatica qualsiasi; un giallo, un arancio, un rosso lo fanno uscire via via; l'R72 lo dà intero
                let k = irFilter ? L.infrared : L.infrared * (0.12 + 0.6 * redCut)
                mix += (SIMD3<Float>(0.75, 0.85, -0.60) - mix) * k
            }
            r.preMix = [mix, mix, mix]
        } else if let m = L.preMix, m.count == 9 {
            r.preMix = [[m[0], m[1], m[2]], [m[3], m[4], m[5]], [m[6], m[7], m[8]]]
        }
        r.latUnder = SIMD3<Float>(repeating: max(1.5, L.latUnder))
        r.latOver = SIMD3<Float>(repeating: L.latOver) + L.latOverRGB
        r.grainAmount = L.grain
        r.grainSizeFrac = L.grainSize / Float(fmt.w)
        r.grainChroma = L.kind == .bw ? 0 : L.grainChroma
        r.bypass = !s.filmPreview

        // ── Casualità dello scatto: grana e infiltrazioni ──
        var rng = SeededRandom(s.seed)
        r.seed = [Float(rng.next()), Float(rng.next()), Float(rng.next()), Float(rng.next())]
        if s.leak > 0 {
            let count = rng.next() < 0.35 ? 2 : 1
            for i in 0..<count {
                let side = Int(rng.next() * 4)
                let t = rng.range(0.1, 0.9)
                let tilt = rng.range(-0.5, 0.5)
                var origin = SIMD2<Double>(0, 0), dir = SIMD2<Double>(1, 0)
                switch side {
                case 0: origin = [0, t]; dir = [1, tilt]
                case 1: origin = [1, t]; dir = [-1, tilt]
                case 2: origin = [t, 0]; dir = [tilt, 1]
                default: origin = [t, 1]; dir = [tilt, -1]
                }
                dir = simd_normalize(dir)
                r.leakA[i] = [Float(origin.x), Float(origin.y), Float(dir.x), Float(dir.y)]
                r.leakB[i] = [Float(rng.range(0.06, 0.32)), Float(rng.range(0.05, 0.3)),
                              Float(s.leak * rng.range(0.5, 2.6)), Float(rng.range(0.3, 1.0))]
            }
        }
        return r
    }
}
