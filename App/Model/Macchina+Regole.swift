import SwiftUI

/// Come la fotocamera sta decidendo l'esposizione.
enum ExposureMode {
    case manual, aperturePriority, shutterPriority, program, fixed

    var letter: String {
        switch self {
        case .manual: return "M"
        case .aperturePriority: return "A"
        case .shutterPriority: return "S"
        case .program: return "P"
        case .fixed: return "•"
        }
    }

    var title: String {
        switch self {
        case .manual: return "Manuale"
        case .aperturePriority: return "Priorità di diaframma"
        case .shutterPriority: return "Priorità dei tempi"
        case .program: return "Programma"
        case .fixed: return "Esposizione fissa"
        }
    }

    /// Che cosa fa, in una riga.
    var hint: String {
        switch self {
        case .manual: return "tempo e diaframma li scegli tu"
        case .aperturePriority: return "tu il diaframma, la macchina il tempo"
        case .shutterPriority: return "tu il tempo, la macchina il diaframma"
        case .program: return "tempo e diaframma li sceglie la macchina"
        case .fixed: return "un solo tempo e un solo diaframma"
        }
    }
}

/// Tempo, diaframma ed errore di esposizione nel momento presente.
struct ExposureReading: Equatable {
    var aperture: Double
    var shutter: Double
    /// Stop di errore rispetto all'esposimetro (+ = sovraesposto).
    var delta: Double
}

extension Camera {
    var canAuto: Bool { fixedExposure == nil && (modes.contains("A") || modes.contains("S") || modes.contains("P")) }
    var canManual: Bool { fixedExposure == nil && modes.contains("M") }
    var hasMeter: Bool { meter != "none" }

    /// La pellicola va fatta avanzare a mano dopo ogni scatto?
    var manualAdvance: Bool {
        if Self.motorDriven.contains(id) { return false }
        switch type {
        case "instant": return false
        case "compact": return Self.handWound.contains(id)
        case "slr": return !(year >= 1987 && modes.contains("P"))
        default: return true
        }
    }

    /// Macchine col motore di trascinamento incorporato che la regola qui sopra non riconosce.
    private static let motorDriven: Set<String> = ["canon-t90", "contax-g2", "konica-hexar-rf", "hasselblad-xpan-ii",
                                                   "pentax-645n", "contax-645", "fuji-ga645"]
    /// Le compatte senza motore.
    private static let handWound: Set<String> = ["rollei-35-s", "olympus-xa", "olympus-xa2", "olympus-trip-35", "lomo-lc-a", "minox-35-gt"]
    private static let wheels: Set<String> = ["olympus-xa", "olympus-xa2", "olympus-trip-35", "lomo-lc-a", "olympus-pen-ee-3", "olympus-pen-d3",
                                              "kodak-ektar-h35"]

    /// Che rumore fa l'otturatore.
    var shutterVoice: ShutterVoice {
        switch type {
        case "slr": return .slr
        case "mf-slr": return .big
        // a ottiche intercambiabili c'è una tendina sul piano focale; con l'ottica fissa, lamelle dentro l'obiettivo
        case "rangefinder", "panoramic": return hasInterchangeableLenses ? .cloth : .leaf
        case "toy", "disposable", "pocket": return .toy
        default: return .leaf
        }
    }

    /// Come conta le pose: le istantanee alla rovescia, il 35mm da «S», le altre da zero.
    var counterStyle: CounterStyle {
        if type == "instant" { return .countdown }
        return filmType == "135" ? .start : .plain
    }

    /// Ha l'autoscatto.
    var hasSelfTimer: Bool { !["disposable", "toy", "pocket"].contains(type) }

    /// Si possono fare due esposizioni sullo stesso fotogramma.
    var allowsDouble: Bool {
        switch type {
        case "disposable": return false
        case "instant": return Self.instantDouble.contains(id)
        default: return true
        }
    }

    private static let instantDouble: Set<String> = ["polaroid-now", "polaroid-i-2", "polaroid-onestep-plus", "polaroid-land-180",
                                                     "instax-mini-90", "instax-square-sq6", "lomo-instant-automat"]

    /// Il tempo più rapido che il flash riesce a sincronizzare: le tendine sul piano focale non vanno oltre.
    /// Gli otturatori centrali (e quello rotante della Pen F) sincronizzano a tutti i tempi.
    var flashSync: Double? {
        if let known = Self.syncDenominator[id] { return known > 0 ? 1.0 / known : nil }
        switch shutter.kind {
        case "focal-metal": return 1.0 / 125
        case "focal-cloth": return 1.0 / 60
        default: return nil
        }
    }

    /// Il tempo di sincro delle macchine che non seguono la regola generale (0 = a tutti i tempi).
    private static let syncDenominator: [String: Double] = [
        "nikon-fm2": 250, "nikon-fe2": 250, "nikon-fm3a": 250, "nikon-f100": 250, "nikon-f6": 250, "canon-t90": 250,
        "canon-eos-1v": 250, "contax-s2": 250, "contax-g2": 200,
        "nikon-f2": 80, "nikon-f3": 80, "pentax-lx": 75, "minolta-xd-7": 100, "leica-r6": 100, "leicaflex-sl": 100,
        "nikon-f": 60, "canon-f-1": 60, "contax-rts-ii": 60, "canon-p": 60, "canon-7": 60, "pentax-645n": 60,
        "leica-iiif": 50, "leica-m3": 50, "leica-m2": 50, "leica-m4": 50, "leica-m6": 50, "leica-mp": 50, "leica-m7": 50,
        "contax-iia": 50,
        "zorki-4": 30, "fed-2": 30, "zenit-e": 30, "pentax-67": 30, "kiev-88": 30, "pentacon-six-tl": 30, "rolleiflex-sl66": 30,
        "kiev-4": 25,
        "olympus-pen-f": 0, "graflex-speed-graphic": 0,
    ]

    /// Non ha un flash suo, ma un lampeggiatore ci si monta: slitta a contatto caldo, presa sincro o attacco per i cubi.
    /// Restano fuori le macchine senza contatto (anteguerra, panoramiche a obiettivo rotante) e quelle sigillate.
    var takesFlash: Bool {
        !flash && type != "disposable" && !Self.noSync.contains(id)
    }

    private static let noSync: Set<String> = ["zeiss-super-ikonta-532-16", "diana-baby-110", "widelux-f7", "horizon-202"]

    /// Si può accendere un flash, suo o montato.
    var canFlash: Bool { flash || takesFlash }

    /// La pellicola avanza con una rotella da far girare col pollice, non con una leva.
    var hasThumbWheel: Bool { ["disposable", "toy", "pocket"].contains(type) || Self.wheels.contains(id) }

    var typeTitle: String {
        switch type {
        case "slr": return "Reflex 35mm"
        case "rangefinder": return "Telemetro"
        case "compact": return "Compatte"
        case "half-frame": return "Mezzo formato"
        case "panoramic": return "Panoramiche"
        case "tlr": return "Biottiche"
        case "mf-slr": return "Reflex medio formato"
        case "mf-rangefinder": return "Telemetro medio formato"
        case "folding": return "A soffietto"
        case "large-format": return "Grande formato"
        case "toy": return "Giocattolo"
        case "instant": return "Istantanee"
        case "disposable": return "Usa e getta"
        case "pocket": return "Pocket 110"
        default: return type.capitalized
        }
    }

    static let typeOrder = ["slr", "rangefinder", "compact", "half-frame", "panoramic", "tlr", "mf-slr", "mf-rangefinder",
                            "folding", "large-format", "instant", "toy", "disposable", "pocket"]
}
