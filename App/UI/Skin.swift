import SwiftUI

/// Di che cosa è fatta la fotocamera che si ha in mano. Ogni famiglia ha i suoi materiali:
/// cromo e similpelle per le reflex classiche, vernice nera per le professionali, titanio per le compatte di lusso,
/// plastica per le tascabili, legno e ottone per i banchi ottici, cartone per le usa e getta.
struct Skin {
    enum Plate { case chrome(tint: Color), paint(Color), plastic(Color), wood, paper(Color) }
    enum Deck { case leather(Color), plastic(Color), wood, paper(Color) }
    enum Hardware { case chrome, black, brass, red }

    /// Calotta.
    var plate: Plate
    /// Dorso.
    var deck: Deck
    /// Pulsante di scatto e minuteria.
    var hardware: Hardware = .chrome
    /// Scritta della marca.
    var ink: Color
    /// Filo di luce sotto l'incisione; trasparente quando la scritta è solo stampata.
    var inkEdge: Color
    /// Nome del modello.
    var accent: Color
    /// Scritte sul dorso.
    var deckInk: Color
    /// Fascia decorativa sotto la calotta delle istantanee.
    var stripe: [Color] = []
    /// Marca punzonata su una targhetta di ottone.
    var plaque = false
    /// Niente contapose: il numero si legge dalla finestrella rossa sul dorso.
    var redWindow = false

    /// Colore delle scritte incise direttamente sulla calotta (non sulla targhetta).
    var plateInk: Color { plaque ? Color(red: 0.93, green: 0.80, blue: 0.47) : ink }
    var plateEdge: Color { plaque ? .black.opacity(0.5) : inkEdge }

    var deckIsLight: Bool {
        switch deck {
        case .plastic(let c), .paper(let c), .leather(let c): return c.luminance > 0.55
        case .wood: return false
        }
    }
}

extension Color {
    var luminance: Double {
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a)
        return Double(0.299 * r + 0.587 * g + 0.114 * b)
    }
}

extension Skin {
    private static func c(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }

    /// Due filetti caldi, da plastica anni '70: di proposito non l'arcobaleno, che è un segno distintivo di un produttore.
    static let band = [c(0.93, 0.45, 0.12), c(0.96, 0.78, 0.30)]

    /// Cromo satinato e similpelle nera: la reflex degli anni '70.
    static let chrome = Skin(plate: .chrome(tint: .white), deck: .leather(Ink.body), ink: Ink.steel,
                             inkEdge: .white.opacity(0.78), accent: c(0.72, 0.13, 0.10), deckInk: Ink.enamel)

    /// Vernice nera lucida, con l'ottone che affiora sugli spigoli.
    static let blackPaint = Skin(plate: .paint(Color(white: 0.075)), deck: .leather(Ink.body), ink: Ink.enamel,
                                 inkEdge: .clear, accent: c(0.93, 0.27, 0.20), deckInk: Ink.enamel)

    /// Titanio color champagne.
    static let titanium = Skin(plate: .chrome(tint: c(0.95, 0.90, 0.80)), deck: .leather(c(0.085, 0.080, 0.075)), ink: c(0.20, 0.18, 0.15),
                               inkEdge: .white.opacity(0.6), accent: c(0.20, 0.18, 0.15), deckInk: Ink.enamel)

    /// Plastica nera delle compatte.
    static let plastic = Skin(plate: .plastic(Color(white: 0.095)), deck: .plastic(Color(white: 0.075)), hardware: .chrome,
                              ink: Color(white: 0.80), inkEdge: .clear, accent: c(0.83, 0.71, 0.46), deckInk: Ink.enamel)

    /// Plastica dei giocattoli, con la finestrella rossa.
    static let toy = Skin(plate: .plastic(Color(white: 0.07)), deck: .plastic(Color(white: 0.06)), hardware: .black,
                          ink: Ink.enamel, inkEdge: .clear, accent: c(0.97, 0.80, 0.20), deckInk: Ink.enamel)

    /// Legno di mogano e ottone.
    static let wood = Skin(plate: .wood, deck: .wood, hardware: .brass, ink: c(0.16, 0.11, 0.05), inkEdge: c(1, 0.93, 0.7).opacity(0.55),
                           accent: c(0.16, 0.11, 0.05), deckInk: c(0.96, 0.90, 0.78), plaque: true)

    /// Plastica chiara con la fascia colorata.
    static let instantCream = Skin(plate: .plastic(c(0.93, 0.91, 0.86)), deck: .plastic(c(0.90, 0.88, 0.83)), hardware: .red,
                                   ink: c(0.13, 0.12, 0.11), inkEdge: .clear, accent: c(0.13, 0.12, 0.11), deckInk: c(0.13, 0.12, 0.11),
                                   stripe: band)

    static let instantBlack = Skin(plate: .plastic(Color(white: 0.085)), deck: .plastic(Color(white: 0.07)), hardware: .red,
                                   ink: Ink.enamel, inkEdge: .clear, accent: Ink.enamel, deckInk: Ink.enamel, stripe: band)

    static func cardboard(_ ground: Color, ink: Color, accent: Color) -> Skin {
        Skin(plate: .paper(ground), deck: .paper(ground), hardware: .black, ink: ink, inkEdge: .clear, accent: accent, deckInk: ink)
    }

    static func pastel(_ color: Color) -> Skin {
        Skin(plate: .plastic(color), deck: .plastic(color), hardware: .chrome, ink: c(0.20, 0.20, 0.22), inkEdge: .clear,
             accent: c(0.20, 0.20, 0.22), deckInk: c(0.20, 0.20, 0.22))
    }

    private static let painted: Set<String> = [
        "nikon-f3", "nikon-f100", "nikon-f6", "canon-f-1", "canon-a-1", "canon-t90", "canon-eos-1v", "pentax-lx", "pentax-645n",
        "pentax-67", "contax-rts-ii", "contax-645", "minolta-x-700", "mamiya-rb67-pro-s", "mamiya-rz67-pro-ii", "mamiya-645-1000s",
        "mamiya-645-pro", "bronica-sq-a", "bronica-etrsi", "mamiya-7-ii", "mamiya-6", "fuji-gw690-iii", "fuji-ga645",
        "plaubel-makina-67", "bronica-rf645", "konica-hexar-af", "yashica-fx-3-super-2000", "mamiya-c330", "sinar-f2", "toyo-45a",
        "fuji-gx617", "linhof-technorama-617-s-iii", "voigtlander-bessa-r2a", "voigtlander-bessa-r3a", "minolta-cle",
        "kodak-brownie-hawkeye-flash", "lubitel-166b", "leica-r6", "contax-s2", "olympus-pen-ee-3",
    ]
    private static let titan: Set<String> = [
        "contax-t2", "contax-t3", "contax-g2", "nikon-35ti", "nikon-28ti", "minolta-tc-1", "leica-minilux", "leica-cm",
        "konica-hexar-rf", "olympus-om-4ti", "hasselblad-xpan-ii", "fujifilm-klasse-w", "ricoh-gr1v", "fuji-gf670", "pentax-espio-928",
        "pentax-17", "contax-tvs",
    ]
    private static let metalCompacts: Set<String> = [
        "rollei-35-s", "olympus-trip-35", "canonet-ql17-giii", "yashica-electro-35-gsn", "olympus-35-sp", "olympus-35-rc",
        "minolta-hi-matic-7sii", "olympus-pen-d3", "canon-demi", "olympus-pen-f", "pentax-auto-110", "kodak-pocket-instamatic-60",
        "kodak-retina-iiic", "widelux-f7",
    ]

    /// I materiali di una fotocamera del catalogo.
    static func of(_ camera: Camera) -> Skin {
        switch camera.id {
        case "polaroid-sx-70":
            var s = Skin.chrome
            s.deck = .leather(c(0.47, 0.27, 0.13))
            s.hardware = .red
            return s
        case "polaroid-land-180": return .chrome
        case "polaroid-sun-660", "polaroid-i-2": return .instantBlack
        case "instax-mini-12": return .pastel(c(0.70, 0.86, 0.82))
        case "instax-square-sq6": return .pastel(c(0.88, 0.87, 0.85))
        case "instax-mini-90":
            var s = Skin.chrome
            s.deck = .leather(c(0.30, 0.17, 0.09))
            return s
        case "instax-wide-300", "lomo-instant-automat": return .plastic
        // il cartone delle usa e getta: colori dell'app, uno per macchina, non quelli delle confezioni vere
        case "kodak-funsaver": return .cardboard(c(0.90, 0.66, 0.22), ink: c(0.12, 0.10, 0.10), accent: c(0.66, 0.19, 0.11))
        case "fujifilm-quicksnap": return .cardboard(c(0.07, 0.38, 0.40), ink: .white, accent: c(0.95, 0.80, 0.42))
        case "ilford-hp5-single-use": return .cardboard(c(0.93, 0.92, 0.89), ink: c(0.08, 0.08, 0.08), accent: c(0.08, 0.08, 0.08))
        case "lomography-simple-use": return .cardboard(c(0.72, 0.14, 0.38), ink: .white, accent: c(0.95, 0.80, 0.42))
        case "diana-f-plus", "diana-baby-110":
            var s = Skin.toy
            s.plate = .plastic(c(0.18, 0.60, 0.64))
            s.ink = c(0.06, 0.10, 0.11)
            s.accent = c(0.06, 0.10, 0.11)
            s.redWindow = camera.filmType == "120"
            return s
        case "kodak-ektar-h35":
            return .pastel(c(0.80, 0.74, 0.62))
        case "deardorff-8x10", "intrepid-4x5-mk5": return .wood
        case "graflex-speed-graphic", "linhof-master-technika": return .chrome
        default: break
        }
        if titan.contains(camera.id) { return .titanium }
        if painted.contains(camera.id) {
            var s = Skin.blackPaint
            s.redWindow = camera.id == "kodak-brownie-hawkeye-flash" || camera.id == "lubitel-166b"
            return s
        }
        if metalCompacts.contains(camera.id) { return .chrome }
        switch camera.type {
        case "large-format": return .wood
        case "toy":
            var s = Skin.toy
            s.redWindow = camera.filmType == "120"
            return s
        case "disposable": return .cardboard(c(0.93, 0.92, 0.89), ink: c(0.08, 0.08, 0.08), accent: Ink.spot)
        case "instant": return .instantCream
        case "compact", "pocket", "panoramic": return camera.year >= 1978 ? .plastic : .chrome
        case "folding":
            var s = Skin.chrome
            s.redWindow = camera.filmType == "120"
            return s
        default: return .chrome
        }
    }
}

/// Finitura del barilotto dell'ottica.
enum BarrelFinish {
    case black, chrome

    /// Le ottiche fino ai primi anni '60 erano in ottone cromato; poi sono diventate nere.
    static func of(_ lens: Lens, camera: Camera) -> BarrelFinish {
        if camera.type == "toy" || camera.type == "disposable" || camera.type == "instant" { return .black }
        return lens.year < 1963 ? .chrome : .black
    }

    var ground: Color { self == .black ? Ink.ring : Color(white: 0.74) }
    var numerals: Color { self == .black ? Ink.enamel : Color(white: 0.10) }
    var warning: Color { self == .black ? Ink.orange : Color(red: 0.75, green: 0.12, blue: 0.08) }
    var caption: Color { self == .black ? Ink.enamel.opacity(0.78) : Color(white: 0.12) }
    var captionGround: Color { self == .black ? Color(white: 0.035) : Color(white: 0.80) }
}
