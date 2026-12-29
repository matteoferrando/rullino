import SwiftUI

/// Com'è fatta una fotocamera vista di fronte, per disegnarla nel catalogo.
/// Si ricava dai dati della scheda: tipo, anno, mirino, esposimetro, messa a fuoco, lampo, formato, ottica.
/// Dove i dati non bastano a dire una forma (un pentaprisma più basso, un'impugnatura, le manopole al posto della leva)
/// c'è una nota a mano. Solo parti generiche, quelle che hanno tutte le macchine di quel genere: niente marchi, niente fregi.
struct CameraForm {
    enum Body { case reflex, system, twin, box, folding, field, monorail, press, rangefinder, compact, bar, swing, wide,
                     instantBox, instantFolding, instantPack, instantTall }
    /// Che cosa c'è sopra il corpo.
    enum Top { case flat, peak, dome, head, hood, finder }
    /// Dove sta la cellula al selenio, quando c'è.
    enum Cell { case none, prism, top, front, ring, plate }
    /// Le finestre del mirino e del telemetro.
    enum Windows { case one, two, three, screw, wideBase }

    var body: Body
    var top: Top = .flat
    /// Di quanto il mirino sale sopra la calotta.
    var rise: CGFloat = 9.5
    /// Misure del corpo, nei punti del disegno: il foglio è 84 × 58.
    var w: CGFloat = 74
    var h: CGFloat = 34
    var round: CGFloat = 3
    /// Le macchine piccole si disegnano più piccole.
    var size: CGFloat = 1
    /// Raggio dell'ottica, e di quanto è spostata dal centro.
    var lens: CGFloat = 13
    var lensShift: CGFloat = 0
    var chromeLens = false
    /// 0 nessuna, 1 accennata, 2 piena.
    var grip = 0
    var lever = true
    /// Manopole di carica e di riavvolgimento, come sulle macchine fino agli anni '50.
    var knobs = false
    var crank = true
    var dial = true
    var shoe = false
    /// Levetta dell'autoscatto sul frontale.
    var timer = false
    var cell: Cell = .none
    var windows: Windows = .one
    var flash = false
    /// Finestrelle dell'autofocus.
    var af = false
    var zoom = false
    var bellows = false
    /// Calotta di metallo sopra il corpo.
    var band = true
    /// Tutto il guscio del colore della calotta (le compatte in titanio).
    var shell = false
    /// Coperchio scorrevole.
    var capsule = false
    /// Le due ghiere sul frontale, ai lati dell'ottica.
    var dials = false
    /// Mirino in una gobba sopra il corpo.
    var hump = false
    var toy = false
    /// Ribalta che si apre in avanti.
    var bed = false
    /// Carica a manovella (biottica).
    var crankWind = true

    /// Quanto è grande il vetro davanti, a pari macchina: un f/1,4 è più largo di un f/2,8.
    private static func glass(_ aperture: Double) -> CGFloat {
        CGFloat(1.065 - 0.13 * log2(max(aperture, 1)))
    }

    private static let slimReflex: Set<String> = [
        "olympus-om-1", "olympus-om-2n", "olympus-om-4ti", "pentax-mx", "pentax-me-super", "contax-s2", "yashica-fx-3-super-2000",
        "rolleiflex-sl35", "minolta-xd-7", "nikon-fm2", "nikon-fe2", "nikon-fm3a", "leica-r6",
    ]
    private static let domed: Set<String> = ["canon-t90", "nikon-f100", "nikon-f6", "canon-eos-1v"]
    private static let noShoe: Set<String> = ["nikon-f", "nikon-f2", "nikon-f3", "canon-f-1", "pentax-spotmatic", "olympus-om-1"]
    private static let noTimer: Set<String> = [
        "canon-ae-1", "canon-a-1", "canon-ae-1-program", "nikon-f3", "contax-rts-ii", "minolta-x-700", "pentax-k1000",
    ]
    private static let ridge: Set<String> = ["canon-a-1", "canon-ae-1-program", "minolta-x-700", "nikon-f3"]
    private static let knobWound: Set<String> = ["leica-iiif", "contax-iia", "kiev-4", "fed-2", "zorki-4"]
    private static let longBase: Set<String> = ["contax-iia", "kiev-4", "fed-2", "zorki-4"]
    private static let tiny: Set<String> = [
        "rollei-35-s", "minox-35-gt", "olympus-xa", "olympus-xa2", "minolta-tc-1", "contax-t3", "lomo-lc-a", "olympus-mju-ii",
    ]
    private static let sliding: Set<String> = ["olympus-xa", "olympus-xa2", "olympus-mju-ii", "olympus-mju-zoom", "lomo-lc-a"]

    static func of(_ camera: Camera, lens: Lens?) -> CameraForm {
        let aperture = lens?.maxAperture ?? 2.8
        let chrome = lens.map { BarrelFinish.of($0, camera: camera) == .chrome } ?? false
        let id = camera.id
        var f: CameraForm

        switch camera.type {
        case "slr":
            f = CameraForm(body: .reflex, top: .peak)
            f.lens = min(16, max(12, 15.2 * glass(aperture)))
            f.shoe = !noShoe.contains(id)
            f.timer = !noTimer.contains(id)
            if slimReflex.contains(id) { f.w = 70; f.rise = 8 }
            if camera.year < 1972 { f.rise = 10.5 }
            if ridge.contains(id) { f.grip = 1 }
            if camera.meter == "selenium" { f.cell = .prism }
            if id == "nikon-f2" { f.top = .head; f.rise = 11 }
            if id == "nikon-f3" || id == "leicaflex-sl" { f.rise = 7.5 }
            if domed.contains(id) || camera.focusing == .auto {
                f.top = .dome; f.rise = 8.5; f.w = 76; f.grip = 2
                f.lever = false; f.crank = false; f.dial = false; f.timer = false; f.shoe = true
            }
        case "mf-slr":
            if id == "pentax-67" {
                f = CameraForm(body: .reflex, top: .peak, rise: 10.5, w: 80, lens: 16.5)
                f.crank = false
            } else if id == "pentacon-six-tl" {
                f = CameraForm(body: .reflex, top: .hood, rise: 9, w: 78, lens: 15.5)
                f.crank = false; f.dial = false
            } else {
                let big = camera.formats.first == "67"
                f = CameraForm(body: .system, top: camera.viewfinder == "waist" ? .hood : .peak, rise: big ? 7.5 : 9, w: big ? 44 : 40,
                               lens: big ? 15 : 13.5)
                f.knobs = big
                if camera.viewfinder == "direct" { f.top = .finder; f.lens = 9.5; f.w = 38 }
                if camera.focusing == .auto { f.top = .dome; f.grip = 2 }
            }
        case "tlr":
            f = CameraForm(body: .twin, w: 32, lens: aperture <= 3 ? 8.8 : 8)
            f.crankWind = !["rolleicord-vb", "lubitel-166b"].contains(id)
            if camera.meter != "none" { f.cell = .plate }
            if id == "lubitel-166b" { f.w = 29; f.lens = 7 }
            if id == "mamiya-c330" { f.w = 35; f.bellows = true }
        case "folding":
            f = CameraForm(body: .folding, lens: 7.5)
            f.w = camera.formats.first == "69" ? 78 : (camera.formats.first == "135" ? 62 : 68)
            f.windows = camera.viewfinder == "rangefinder" ? .two : .one
            f.knobs = true
            if camera.meter == "selenium" { f.cell = .top }
            if camera.formats.first == "135" { f.size = 0.9 }
        case "large-format":
            switch id {
            case "sinar-f2": f = CameraForm(body: .monorail)
            case "graflex-speed-graphic": f = CameraForm(body: .press)
            case "linhof-master-technika": f = CameraForm(body: .field, hump: true, bed: true)
            case "toyo-45a": f = CameraForm(body: .field, bed: true)
            default: f = CameraForm(body: .field)
            }
            f.lens = 7
        case "instant":
            switch id {
            case "polaroid-sx-70": f = CameraForm(body: .instantFolding)
            case "polaroid-land-180": f = CameraForm(body: .instantPack, lens: 7.5)
            case "instax-wide-300": f = CameraForm(body: .instantTall, w: 70, h: 46, round: 7, lens: 11, grip: 1, band: false)
            case "instax-mini-90": f = CameraForm(body: .instantTall, w: 46, h: 50, round: 5, lens: 9, band: true)
            case "instax-mini-12": f = CameraForm(body: .instantTall, w: 46, h: 50, round: 14, lens: 9.5, band: false)
            case "instax-square-sq6": f = CameraForm(body: .instantTall, w: 54, h: 50, round: 6, lens: 9.5, band: false)
            case "lomo-instant-automat": f = CameraForm(body: .instantTall, w: 50, h: 46, round: 5, lens: 9, band: false)
            default:
                f = CameraForm(body: .instantBox, round: camera.year >= 2015 ? 9 : 5, lens: camera.year >= 2015 ? 10.5 : 9.5)
                f.af = id == "polaroid-i-2"
            }
        case "rangefinder", "mf-rangefinder" where camera.viewfinder == "rangefinder",
             "panoramic" where camera.viewfinder == "rangefinder":
            f = CameraForm(body: .rangefinder)
            f.lens = min(13.5, max(9.5, 13.2 * glass(aperture)))
            f.shoe = true
            f.windows = .three
            if camera.mount == nil {
                // le telemetro a ottica fissa: più piccole, con due finestre
                f.w = 68; f.windows = id == "yashica-electro-35-gsn" ? .three : .two
                f.lens = min(12.5, f.lens)
            }
            if knobWound.contains(id) { f.knobs = true; f.w = 70 }
            if id == "leica-iiif" { f.windows = .screw; f.w = 66 }
            if longBase.contains(id) { f.windows = .wideBase }
            if id == "kiev-4" { f.cell = .top }
            if id == "canon-7" { f.cell = .front; f.windows = .two }
            if id == "canon-p" { f.windows = .two }
            if id == "contax-g2" { f.windows = .one; f.af = true; f.lever = false; f.crank = false }
            if id == "konica-hexar-rf" { f.grip = 1; f.lever = false }
            if camera.type == "mf-rangefinder" {
                f.w = 80; f.h = 38; f.grip = 2; f.lens = 13.5; f.crank = false
                if id == "bronica-rf645" { f.w = 72; f.h = 40 }
                if id == "plaubel-makina-67" || id == "fuji-gf670" { f.bellows = true; f.lens = 8.5; f.grip = 0 }
                if id == "fuji-gw690-iii" { f.w = 82; f.grip = 0; f.windows = .two }
            }
            if id == "hasselblad-xpan-ii" { f.w = 80; f.grip = 2; f.lens = 10.5; f.lever = false; f.crank = false }
        default:
            switch id {
            case "kodak-pocket-instamatic-60": f = CameraForm(body: .bar, size: 0.92)
            case "widelux-f7", "horizon-202": f = CameraForm(body: .swing)
            case "fuji-gx617", "linhof-technorama-617-s-iii": f = CameraForm(body: .wide, hump: id == "fuji-gx617")
            case "kodak-brownie-hawkeye-flash": f = CameraForm(body: .box)
            case "olympus-pen-f":
                // una reflex senza gobba: il prisma è di Porro, coricato dentro il corpo
                f = CameraForm(body: .reflex, top: .flat, w: 68, size: 0.92, lens: 12.5, lensShift: -4)
                f.shoe = false; f.timer = true
            case "pentax-auto-110":
                f = CameraForm(body: .reflex, top: .peak, rise: 8, w: 62, size: 0.74, lens: 12.5)
                f.crank = false; f.dial = false
            case "fuji-ga645":
                f = CameraForm(body: .compact, w: 72, h: 44, round: 5, lens: 10, grip: 1, flash: true, af: true, band: false)
            default:
                f = CameraForm(body: .compact, w: 70, h: 38, round: 5)
                f.lens = min(10, max(6, 9.6 * glass(aperture)))
                f.flash = camera.flash
                f.af = camera.focusing == .auto
                f.zoom = lens?.isZoom ?? false
                let metal: Bool
                switch Skin.of(camera).plate {
                case .chrome: metal = true
                default: metal = false
                }
                f.band = metal && camera.year < 1986
                f.shell = metal && !f.band
                if camera.meter == "selenium" { f.cell = id == "canon-demi" ? .front : .ring }
                if f.zoom { f.w = 72; f.h = 40; f.round = 7 }
                if sliding.contains(id) { f.capsule = true; f.round = 11; f.band = false }
                if tiny.contains(id) { f.size = 0.86 }
                if id == "rollei-35-s" { f.dials = true; f.w = 62; f.h = 36; f.lens = 7.5 }
                if id == "minox-35-gt" { f.bed = true }
                switch camera.type {
                case "half-frame": f.size = min(f.size, 0.9); f.w = 64
                case "pocket": f.size = 0.74
                case "disposable": f.toy = true; f.band = false; f.shell = false; f.w = 66; f.h = 36; f.round = 3; f.lens = 6.5
                case "toy":
                    f.toy = true; f.band = false; f.shell = false; f.lens = 8.5
                    if id == "sprocket-rocket" { f.w = 78; f.h = 34 } else { f.hump = true; f.w = 62; f.h = 38; f.round = 4 }
                    if id == "holga-135bc" { f.size = 0.9 }
                case "panoramic": f.w = 78
                default: break
                }
            }
        }
        f.chromeLens = chrome
        return f
    }
}

/// La fotocamera disegnata come nei listini: poche forme piatte, contorno a inchiostro, i suoi veri colori.
/// Ogni macchina ha la sua sagoma: la decide `CameraForm`.
struct CameraGlyph: View {
    let camera: Camera
    var scale: CGFloat = 1

    var body: some View {
        let skin = Skin.of(camera)
        let form = CameraForm.of(camera, lens: Catalog.shared.defaultLens(for: camera))
        Canvas { ctx, _ in
            var ctx = ctx
            ctx.scaleBy(x: scale, y: scale)
            // le macchine piccole restano appoggiate sulla stessa riga delle altre
            ctx.translateBy(x: 42, y: 55)
            ctx.scaleBy(x: form.size, y: form.size)
            ctx.translateBy(x: -42, y: -55)
            var pen = Pen(ctx: ctx, skin: skin, form: form)
            pen.draw()
        }
        .frame(width: 84 * scale, height: 58 * scale)
        .accessibilityHidden(true)
    }
}

/// Gli attrezzi da disegno comuni a tutte le sagome.
private struct Pen {
    var ctx: GraphicsContext
    let skin: Skin
    let form: CameraForm
    let ink = Ink.print
    let line: CGFloat = 1.1
    let plate: Color
    let deck: Color
    /// Minuteria: manopole, slitte, piastre.
    let metal: Color
    let dark = Color(white: 0.11)
    let glass = Color(red: 0.13, green: 0.16, blue: 0.26)
    let selenium = Color(red: 0.84, green: 0.83, blue: 0.74)

    init(ctx: GraphicsContext, skin: Skin, form: CameraForm) {
        self.ctx = ctx
        self.skin = skin
        self.form = form
        plate = skin.plateFlat
        deck = skin.deckFlat
        switch skin.hardware {
        case .brass: metal = Color(red: 0.86, green: 0.70, blue: 0.36)
        case .black: metal = Color(white: 0.17)
        case .chrome, .red: metal = Color(white: 0.80)
        }
    }

    mutating func draw() {
        switch form.body {
        case .reflex: reflex()
        case .system: system()
        case .twin: twin()
        case .box: boxCamera()
        case .folding: folding()
        case .field: field()
        case .monorail: monorail()
        case .press: press()
        case .rangefinder: rangefinder()
        case .compact: compact()
        case .bar: bar()
        case .swing: swing()
        case .wide: wide()
        case .instantBox: instantBox()
        case .instantFolding: instantFolding()
        case .instantPack: instantPack()
        case .instantTall: instantTall()
        }
    }

    // MARK: Attrezzi

    func fill(_ path: Path, _ color: Color) {
        ctx.fill(path, with: .color(color))
        if color.luminance < 0.2 {
            // su una tinta scura, un filo chiaro appena dentro il contorno: senza, due pezzi neri accostati sono una macchia sola
            var inside = ctx
            inside.clip(to: path)
            inside.stroke(path, with: .color(Color(white: 0.44)), style: StrokeStyle(lineWidth: 2.5, lineJoin: .round))
        }
        ctx.stroke(path, with: .color(ink), style: StrokeStyle(lineWidth: line, lineJoin: .round))
    }

    /// Un pezzo sopra il corpo: su una tinta scura il contorno a inchiostro sparirebbe, e allora si schiarisce.
    func part(_ path: Path, _ color: Color) {
        ctx.fill(path, with: .color(color))
        ctx.stroke(path, with: .color(color.luminance < 0.24 ? Color(white: 0.52) : ink), style: StrokeStyle(lineWidth: 0.8, lineJoin: .round))
    }

    func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ color: Color, r: CGFloat = 1.5) {
        fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), color)
    }

    func disc(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, _ color: Color) {
        fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), color)
    }

    func poly(_ pts: [(CGFloat, CGFloat)], _ color: Color) {
        var p = Path()
        p.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
        for q in pts.dropFirst() { p.addLine(to: CGPoint(x: q.0, y: q.1)) }
        p.closeSubpath()
        fill(p, color)
    }

    /// Un obiettivo visto di fronte: barilotto, ghiera, vetro con il suo riflesso.
    func lens(_ cx: CGFloat, _ cy: CGFloat, _ r: CGFloat, chrome: Bool = false) {
        let barrel = chrome ? Color(white: 0.82) : Color(white: 0.12)
        fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), barrel)
        let r1 = r * 0.74
        ctx.stroke(Path(ellipseIn: CGRect(x: cx - r1, y: cy - r1, width: r1 * 2, height: r1 * 2)),
                   with: .color(chrome ? ink.opacity(0.7) : Color(white: 0.55)), lineWidth: 0.7)
        let r2 = r * 0.52
        ctx.fill(Path(ellipseIn: CGRect(x: cx - r2, y: cy - r2, width: r2 * 2, height: r2 * 2)),
                 with: .radialGradient(Gradient(colors: [Color(red: 0.20, green: 0.24, blue: 0.40), Color(red: 0.03, green: 0.03, blue: 0.07)]),
                                       center: CGPoint(x: cx - r2 * 0.3, y: cy - r2 * 0.3), startRadius: 0, endRadius: r2 * 1.2))
        ctx.stroke(Path(ellipseIn: CGRect(x: cx - r2, y: cy - r2, width: r2 * 2, height: r2 * 2)), with: .color(ink), lineWidth: 0.8)
        var glint = Path()
        glint.addArc(center: CGPoint(x: cx, y: cy), radius: r2 * 0.62, startAngle: .degrees(200), endAngle: .degrees(262), clockwise: false)
        ctx.stroke(glint, with: .color(.white.opacity(0.85)), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
    }

    func window(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, flash: Bool = false) {
        box(x, y, w, h, flash ? Color(red: 0.93, green: 0.93, blue: 0.88) : glass, r: 1)
        if flash {
            var y1 = y + 2
            while y1 < y + h - 1 {
                ctx.fill(Path(CGRect(x: x + 1.5, y: y1, width: w - 3, height: 0.5)), with: .color(ink.opacity(0.35)))
                y1 += 1.8
            }
        }
    }

    /// La cellula al selenio: un vetrino a nido d'ape.
    func cell(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) {
        box(x, y, w, h, selenium, r: 1)
        var row = 0
        var cy = y + 1.5
        while cy < y + h - 0.9 {
            var cx = x + 1.6 + (row % 2 == 0 ? 0 : 0.9)
            while cx < x + w - 1.2 {
                ctx.fill(Path(ellipseIn: CGRect(x: cx - 0.45, y: cy - 0.45, width: 0.9, height: 0.9)), with: .color(ink.opacity(0.42)))
                cx += 1.8
            }
            cy += 1.5
            row += 1
        }
    }

    /// Le pieghe di un soffietto visto di fronte.
    func pleats(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, step: CGFloat = 3.1) {
        box(x, y, w, h, Color(white: 0.10), r: 1)
        for i in 1...2 {
            let d = CGFloat(i) * step
            guard w - d * 2 > 4, h - d * 2 > 4 else { break }
            ctx.stroke(Path(CGRect(x: x + d, y: y + d, width: w - d * 2, height: h - d * 2)), with: .color(Color(white: 0.45)), lineWidth: 0.6)
        }
    }

    // MARK: Sagome

    /// La reflex: corpo, calotta, mirino sopra l'ottica.
    mutating func reflex() {
        let f = form
        let x0 = 42 - f.w / 2, x1 = 42 + f.w / 2
        let cx = 42 + f.lensShift
        if f.grip == 2 { box(x0 - 2.5, 16, 14, 38, deck, r: 5) }              // l'impugnatura sporge a sinistra di chi guarda
        box(x0, 21, f.w, 32, deck, r: 3)
        box(x0, 15, f.w, 10, plate, r: 2)
        let crest = 15 - f.rise
        switch f.top {
        case .peak:
            poly([(29, 15), (35.5, crest), (48.5, crest), (55, 15)], plate)   // pentaprisma
        case .dome:
            var p = Path()
            p.move(to: CGPoint(x: 22, y: 15.6))
            p.addCurve(to: CGPoint(x: 42, y: crest), control1: CGPoint(x: 29, y: 15.6), control2: CGPoint(x: 30, y: crest))
            p.addCurve(to: CGPoint(x: 62, y: 15.6), control1: CGPoint(x: 54, y: crest), control2: CGPoint(x: 55, y: 15.6))
            p.closeSubpath()
            fill(p, plate)
        case .head:
            box(28.5, crest, 27, f.rise + 1, plate, r: 1.6)                   // mirino con l'esposimetro
            window(38, crest + 2.4, 8, 3)
        case .hood:
            poly([(27, 15), (29, crest), (55, crest), (57, 15)], dark)        // pozzetto
        case .flat, .finder:
            break
        }
        if f.cell == .prism { cell(35.5, crest + 2.6, 13, 4.3) }
        if f.shoe, f.top == .peak || f.top == .dome { box(38.5, crest - 1.9, 7, 2, metal, r: 0.4) }
        // sulla calotta, a sinistra di chi guarda: tempi, scatto e carica. A destra il riavvolgimento.
        if f.dial { box(x0 + 9.5, 11, 8, 4.2, plate, r: 1) }
        if f.lever { box(x0 + 2, 12.4, 6, 2.8, plate, r: 1.2) }
        if !f.dial && !f.lever { box(x0 + 5.5, 12.6, 5.5, 2.6, metal, r: 1.2) }
        if f.crank { box(x1 - 17, 10.6, 10, 4.6, plate, r: 1) }
        lens(cx, 37, f.lens, chrome: f.chromeLens)
        if f.timer {
            part(Path(roundedRect: CGRect(x: cx - f.lens - 6.2, y: 30.5, width: 2.8, height: 9), cornerRadius: 1.3), plate)
        }
        if f.grip == 1 {
            part(Path(roundedRect: CGRect(x: x0 + 1.5, y: 24.5, width: 6.5, height: 26.5), cornerRadius: 2.6), deck)
        }
    }

    /// La reflex a sistema del medio formato: un cubo, con l'ottica davanti e il mirino sopra.
    mutating func system() {
        let f = form
        let s = f.w, x0 = 42 - s / 2, y0 = 54 - s
        let rise = min(f.rise, y0 - 1.5)
        if f.grip == 2 {
            box(x0 - 9.5, y0 + 3, 12, s - 3, deck, r: 5)
        } else {
            box(x0 - 5.5, y0 + s * 0.36, 6, 11.5, metal, r: 1.5)              // manovella di carica
        }
        if f.knobs {
            disc(x0 - 1.5, y0 + s - 10, 3.2, metal)                           // manopole del fuoco
            disc(x0 + s + 1.5, y0 + s - 10, 3.2, metal)
        }
        box(x0, y0, s, s, deck, r: 2)
        box(x0, y0, s, 4.5, plate, r: 1)
        box(x0, y0 + s - 4.5, s, 4.5, plate, r: 1)
        switch f.top {
        case .hood:
            poly([(x0 + 2, y0), (x0 + 4, y0 - rise), (x0 + s - 4, y0 - rise), (x0 + s - 2, y0)], dark)
        case .peak:
            poly([(x0 + 3, y0), (x0 + 10, y0 - rise), (x0 + s - 10, y0 - rise), (x0 + s - 3, y0)], Color(white: 0.15))
        case .dome:
            var p = Path()
            p.move(to: CGPoint(x: x0 + 2, y: y0 + 0.4))
            p.addCurve(to: CGPoint(x: 42, y: y0 - rise), control1: CGPoint(x: x0 + 6, y: y0 - rise * 0.2), control2: CGPoint(x: x0 + 8, y: y0 - rise))
            p.addCurve(to: CGPoint(x: x0 + s - 2, y: y0 + 0.4), control1: CGPoint(x: x0 + s - 8, y: y0 - rise), control2: CGPoint(x: x0 + s - 6, y: y0 - rise * 0.2))
            p.closeSubpath()
            fill(p, deck)
        case .finder:
            box(35, y0 - 9.5, 14, 9.5, dark, r: 2)                            // mirino ottico
            window(37.5, y0 - 7.5, 9, 5)
        case .flat, .head:
            break
        }
        lens(42, y0 + s / 2 + 0.5, f.lens, chrome: f.chromeLens)
    }

    /// La biottica: l'ottica di ripresa sotto, quella del mirino sopra, il pozzetto in cima.
    mutating func twin() {
        let f = form
        let w = f.w, x0 = 42 - w / 2
        // a sinistra di chi guarda la carica, a destra la manopola del fuoco
        if f.crankWind { box(x0 - 6, 31, 6, 12, metal, r: 1.5) } else { disc(x0 - 1.5, 36, 3.6, metal) }
        disc(x0 + w + 1.5, 31, 3.8, metal)
        box(x0, 13, w, 42, deck, r: 2.5)
        poly([(x0 + 2, 13), (x0 + 4, 4), (x0 + w - 4, 4), (x0 + w - 2, 13)], plate)
        if f.bellows { box(x0 + 1.5, 19.5, w - 3, 32.5, dark, r: 1) }
        box(x0 + 3, 16, w - 6, 36, plate, r: 2)                               // piastra portaottiche
        let metered = f.cell != .none
        if metered { cell(x0 + 6, 17.3, w - 12, 3.4) }
        lens(42, metered ? 27.2 : 25.5, f.lens * 0.8, chrome: f.chromeLens)
        lens(42, 42.6, f.lens, chrome: f.chromeLens)
    }

    /// La cassetta di bachelite: un'ottica, un mirino brillante, una maniglia.
    mutating func boxCamera() {
        var handle = Path()
        handle.addArc(center: CGPoint(x: 42, y: 12.5), radius: 12, startAngle: .degrees(190), endAngle: .degrees(350), clockwise: false)
        ctx.stroke(handle, with: .color(ink), style: StrokeStyle(lineWidth: 2.6, lineCap: .round))
        ctx.stroke(handle, with: .color(deck), style: StrokeStyle(lineWidth: 1.2, lineCap: .round))
        disc(62.5, 22, 3.2, metal)                                            // manopola di avanzamento
        box(23, 11, 38, 43, deck, r: 5)
        window(36.5, 14.2, 11, 6.5)
        part(Path(roundedRect: CGRect(x: 29.5, y: 24.5, width: 25, height: 25), cornerRadius: 3), Color(white: 0.20))
        lens(42, 37, 6.5)
    }

    /// La folding: la ribalta aperta, il soffietto, l'ottica in fondo.
    mutating func folding() {
        let f = form
        let w = f.w, x0 = 42 - w / 2, x1 = 42 + w / 2
        box(x0, 15, w, 30, deck, r: 3)
        box(x0, 10, w, 9, plate, r: 2)
        if f.knobs {
            box(x0 + 4, 6.4, 8, 4.2, plate, r: 1)
            box(x1 - 12, 6.4, 8, 4.2, plate, r: 1)
        }
        if f.cell == .top { cell(x0 + 6, 11.8, 14, 5) }
        window(x1 - 19, 12, 10, 5)
        if f.windows != .one { window(x1 - 32, 12.6, 5.5, 4) }
        let bw = min(30, w * 0.42)
        poly([(42 - bw * 0.68, 45), (42 + bw * 0.68, 45), (42 + bw * 0.9, 55), (42 - bw * 0.9, 55)], plate)   // ribalta
        pleats(42 - bw / 2, 20, bw, 26)
        lens(42, 33, f.lens, chrome: true)
    }

    /// La macchina da campo: standarta, soffietto, piastra con l'ottica.
    mutating func field() {
        let f = form
        if f.bed {
            poly([(20, 50.5), (64, 50.5), (70, 56), (14, 56)], plate)         // ribalta
        } else {
            box(12, 50, 60, 4.5, plate, r: 1)                                 // base
        }
        if f.hump {
            box(30, 0.8, 24, 6.2, plate, r: 1.5)                              // telemetro e mirino
            window(33, 2.2, 7, 3.4)
            window(44, 2.2, 7, 3.4)
        }
        box(20, 6, 44, 45, plate, r: 2)
        pleats(25, 11, 34, 35, step: 3)
        box(33, 19.5, 18, 18, metal, r: 1)
        lens(42, 28.5, f.lens)
        disc(18, 28, 3, metal)
        disc(66, 28, 3, metal)
    }

    /// Il banco ottico a rotaia.
    mutating func monorail() {
        box(6, 50.5, 72, 3.4, Color(white: 0.78), r: 1.6)                     // la rotaia
        box(37, 46.5, 10, 9.5, dark, r: 1.5)                                  // il morsetto
        box(19, 4.5, 46, 43, Color(white: 0.17), r: 2)                        // standarta
        pleats(24, 8.5, 36, 35, step: 3)
        box(33, 17, 18, 18, Color(white: 0.76), r: 1)
        lens(42, 26, form.lens)
        disc(16.5, 24, 3, Color(white: 0.78))
        disc(67.5, 24, 3, Color(white: 0.78))
    }

    /// La macchina da reporter: cassa, ribalta, telemetro di fianco e mirino a cannocchiale.
    mutating func press() {
        box(66, 13, 6.5, 25, metal, r: 1.5)
        box(34, 1.2, 16, 7.5, dark, r: 1.5)
        window(37, 2.9, 10, 4)
        box(16, 8, 50, 41, deck, r: 2.5)
        poly([(18, 49), (66, 49), (71, 56), (13, 56)], plate)
        pleats(24, 13, 34, 31, step: 3)
        box(33, 19.5, 18, 18, metal, r: 1)
        lens(42, 28.5, form.lens, chrome: true)
    }

    /// La telemetro: calotta con le finestre, ottica al centro.
    mutating func rangefinder() {
        let f = form
        let w = f.w, x0 = 42 - w / 2, x1 = 42 + w / 2
        let bottom: CGFloat = 53
        let deckTop = bottom - f.h, plateTop = bottom - f.h - 7
        if f.grip == 2 { box(x0 - 2.5, plateTop + 3, 13.5, bottom - plateTop - 2, deck, r: 5) }
        box(x0, deckTop, w, f.h, deck, r: 3)
        box(x0, plateTop, w, 12, plate, r: 2)
        // sopra la calotta
        if f.cell == .top {
            box(32, plateTop - 5.6, 20, 6.6, plate, r: 1.5)
            cell(34.5, plateTop - 3.9, 15, 3.4)
        }
        if f.knobs {
            box(x0 + 4, plateTop - 4.2, 8, 4.6, plate, r: 1)                  // carica
            box(x1 - 12, plateTop - 4.2, 8, 4.6, plate, r: 1)                 // riavvolgimento
            if f.cell != .top { box(x0 + 16, plateTop - 3, 6, 3.4, plate, r: 1) }
        } else {
            if f.dial { box(x0 + 11, plateTop - 4, 8, 4.4, plate, r: 1) }
            if f.lever { box(x0 + 2.5, plateTop - 2.6, 7, 2.8, plate, r: 1.2) }
            if f.crank { box(x1 - 13, plateTop - 3.4, 9, 3.6, plate, r: 1) }
        }
        if f.shoe, f.cell != .top { box(38.5, plateTop - 1.7, 7, 1.8, metal, r: 0.4) }
        // le finestre: il mirino sta a destra di chi guarda
        let wy = plateTop + 2.5
        switch f.windows {
        case .three:
            window(x1 - 21, wy, 12, 7)
            window(34, wy + 1, 12, 5, flash: true)                            // cornicette
            window(x0 + 9, wy + 1, 6, 5)                                      // telemetro
        case .two:
            window(x1 - 21, wy, 12, 7)
            window(x0 + w * 0.38, wy + 1, 6, 5)
        case .screw:
            window(41, wy + 0.4, 8.5, 6.2)
            disc(x0 + 17, wy + 3.5, 2.8, glass)
            disc(x1 - 13, wy + 3.5, 2.8, glass)
        case .wideBase:
            window(x1 - 17, wy, 11, 7)
            window(x0 + 6, wy + 1, 6, 5)
        case .one:
            window(x1 - 21, wy, 12, 7)
        }
        if f.cell == .front { cell(x0 + 6, wy + 0.3, 15, 6.2) }
        if f.af {
            window(33.5, wy + 1.2, 5, 4)
            window(41, wy + 1.2, 5, 4)
        }
        let cy = deckTop + f.h / 2 + 2
        if f.bellows { pleats(27, cy - 12.5, 30, 25, step: 3.4) }
        lens(42, cy, f.lens, chrome: f.chromeLens)
        if f.grip == 1 {
            part(Path(roundedRect: CGRect(x: x0 + 1.5, y: deckTop + 3.5, width: 6.5, height: f.h - 7), cornerRadius: 2.6), deck)
        }
    }

    /// La compatta: un guscio, un mirino, un'ottica; il resto dipende dagli anni.
    mutating func compact() {
        let f = form
        let w = f.w, h = f.h, x0 = 42 - w / 2, x1 = 42 + w / 2
        let y0 = 52 - h
        let shell = f.shell ? plate : deck
        box(x0 + 8, y0 - 3.2, 7.5, 4.2, f.toy ? dark : metal, r: 1.6)         // pulsante di scatto
        if f.hump {
            box(30, y0 - 6.8, 24, 8.5, deck, r: 2)
            window(37, y0 - 4.9, 10, 5)
        }
        if f.grip >= 1 { box(x0 - 2, y0 + 3, 10.5, h - 5, shell, r: 4.5) }
        box(x0, y0, w, h, shell, r: f.round)
        if f.band { box(x0, y0, w, 9, plate, r: min(f.round, 3)) }
        let wy = y0 + (f.band ? 1.6 : 4)
        if !f.hump { window(x1 - 22, wy, 10, 6) }
        if f.flash { window(x0 + 6, wy, 15, 6.5, flash: true) }
        if f.af {
            window(34.5, wy + 1.3, 4.2, 3.6)
            window(40.5, wy + 1.3, 4.2, 3.6)
        }
        if f.cell == .front { cell(x0 + 6, wy + 0.2, 15, 5.8) }
        let cy = y0 + h * 0.61
        if f.bed {
            poly([(42 - 13, cy + 5), (42 + 13, cy + 5), (42 + 16, y0 + h + 2.5), (42 - 16, y0 + h + 2.5)], shell)   // lo sportello aperto
        }
        if f.dials {
            for x in [x0 + 8.5, x1 - 8.5] {
                disc(x, cy, 5.6, plate)
                ctx.stroke(Path(ellipseIn: CGRect(x: x - 3, y: cy - 3, width: 6, height: 6)), with: .color(ink.opacity(0.6)), lineWidth: 0.6)
            }
        }
        if f.cell == .ring {
            // la corona di cellule attorno all'ottica
            let r = f.lens + 4.8
            disc(42, cy, r, selenium)
            for step in 0..<20 {
                let a = Double(step) / 20 * 2 * Double.pi
                var p = Path()
                p.move(to: CGPoint(x: 42 + cos(a) * (f.lens + 0.6), y: cy + sin(a) * (f.lens + 0.6)))
                p.addLine(to: CGPoint(x: 42 + cos(a) * (r - 0.7), y: cy + sin(a) * (r - 0.7)))
                ctx.stroke(p, with: .color(ink.opacity(0.45)), lineWidth: 0.6)
            }
        } else if f.zoom {
            disc(42, cy, f.lens + 4.4, Color(white: 0.15))
            ctx.stroke(Path(ellipseIn: CGRect(x: 42 - f.lens - 2, y: cy - f.lens - 2, width: (f.lens + 2) * 2, height: (f.lens + 2) * 2)),
                       with: .color(Color(white: 0.5)), lineWidth: 0.6)
        } else if f.toy {
            disc(42, cy, f.lens + 3.4, plate)
        } else if !f.capsule && !f.dials {
            part(Path(roundedRect: CGRect(x: 42 - f.lens - 3, y: cy - f.lens - 2, width: (f.lens + 3) * 2, height: (f.lens + 2) * 2), cornerRadius: 3),
                 Color(white: 0.13))
        }
        lens(42, cy, f.lens, chrome: f.chromeLens)
        if f.capsule {
            // il bordo del coperchio scorrevole
            var edge = Path()
            edge.move(to: CGPoint(x: x1 - w * 0.27, y: y0 + 0.8))
            edge.addQuadCurve(to: CGPoint(x: x1 - w * 0.27, y: y0 + h - 0.8), control: CGPoint(x: x1 - w * 0.27 - 5.5, y: y0 + h / 2))
            ctx.stroke(edge, with: .color(shell.luminance < 0.24 ? Color(white: 0.52) : ink), lineWidth: 0.9)
        }
    }

    /// La tascabile a cartuccia: una barretta.
    mutating func bar() {
        box(30, 17.6, 16, 4.4, Color(red: 0.80, green: 0.20, blue: 0.14), r: 1.6)   // il tasto di scatto
        box(5, 21, 74, 20, plate, r: 3.5)
        part(Path(roundedRect: CGRect(x: 8, y: 24.5, width: 68, height: 13), cornerRadius: 2), Color(white: 0.12))
        lens(24, 31, 5.2)
        window(50, 27.5, 9, 6.5)
        window(64.5, 28.5, 5.5, 4.5)
    }

    /// La panoramica a ottica rotante: l'ottica gira dentro una feritoia curva.
    mutating func swing() {
        box(33, 5.5, 18, 9.5, plate, r: 1.5)
        window(37, 7.4, 10, 5)
        box(10, 10.4, 8, 4.2, plate, r: 1)
        box(65, 10.4, 9, 4.2, plate, r: 1)
        box(6, 19, 72, 33, deck, r: 3)
        box(6, 14, 72, 10, plate, r: 2)
        part(Path(roundedRect: CGRect(x: 19, y: 28, width: 46, height: 19.5), cornerRadius: 9.7), Color(white: 0.10))
        lens(42, 37.7, 5.6)
    }

    /// La panoramica 6×17: un corpo lunghissimo, il cono dell'ottica, il mirino sopra.
    mutating func wide() {
        box(1.5, 25, 7.5, 22, deck, r: 2.8)
        box(75, 25, 7.5, 22, deck, r: 2.8)
        box(33, 4.5, 18, 16, dark, r: 2)
        window(36.5, 7.5, 11, 8)
        box(5, 20, 74, 30, deck, r: 3)
        box(5, 20, 74, 5, plate, r: 1.5)
        disc(42, 36.5, 15.2, Color(white: 0.20))
        lens(42, 36.5, 11.5)
        if form.hump {
            // le barre che proteggono l'ottica
            let guardRail = Path(roundedRect: CGRect(x: 22.5, y: 18.5, width: 39, height: 36.5), cornerRadius: 6)
            ctx.stroke(guardRail, with: .color(ink), lineWidth: 2.6)
            ctx.stroke(guardRail, with: .color(Color(white: 0.78)), lineWidth: 1.2)
        }
    }

    /// L'istantanea a cassetta: il lampo in alto, l'ottica, il pulsante rosso, la fessura.
    mutating func instantBox() {
        let f = form
        box(9, 8, 66, 46, deck, r: f.round)
        box(9, 8, 66, 9, plate, r: min(f.round, 3))
        window(54, 11.5, 11, 7)
        window(14, 11.5, 17, 7, flash: true)
        if f.af { window(36.5, 12.6, 8, 4.6) }
        if !skin.stripe.isEmpty {
            for (i, c) in skin.stripe.enumerated() {
                ctx.fill(Path(CGRect(x: 37 + CGFloat(i) * 2, y: 38.5, width: 2, height: 7)), with: .color(c))
            }
        }
        if f.round > 6 { disc(42, 29.5, f.lens + 3, plate) }
        lens(42, 29.5, f.lens)
        disc(21, 30, 4, Color(red: 0.84, green: 0.16, blue: 0.11))
        box(14, 45.5, 56, 3.5, Color(white: 0.08), r: 1)
    }

    /// L'istantanea pieghevole: aperta, è un frontale basso con la cuffia del mirino che sale dietro.
    mutating func instantFolding() {
        poly([(17, 35), (26, 11.5), (58, 11.5), (67, 35)], plate)
        poly([(21.5, 33), (28.5, 15), (55.5, 15), (62.5, 33)], deck)
        box(27, 7.5, 30, 5, plate, r: 1.2)
        box(11, 33, 62, 19, Color(white: 0.12), r: 2.5)
        box(11, 49.5, 62, 3.6, plate, r: 1)
        lens(30, 41.5, 6.4)
        disc(47, 41.5, 2.4, glass)                                            // occhio elettrico
        disc(60.5, 41.5, 4, Color(red: 0.84, green: 0.16, blue: 0.11))
    }

    /// L'istantanea a soffietto per i filmpack: corpo largo, telemetro in cima.
    mutating func instantPack() {
        box(24, 4.5, 38, 10, plate, r: 1.6)
        window(28, 6.8, 9, 5.4)
        window(46, 6.8, 11, 5.4)
        box(4, 14, 76, 38, deck, r: 3)
        box(4, 14, 76, 6, plate, r: 1.5)
        pleats(25, 22, 34, 28, step: 3.2)
        box(33.5, 27.5, 17, 17, metal, r: 1)
        lens(42, 36, form.lens, chrome: true)
    }

    /// L'istantanea in piedi: corpo alto, ottica al centro dentro la sua ghiera.
    mutating func instantTall() {
        let f = form
        let w = f.w, h = f.h, x0 = 42 - w / 2, y0 = 54 - h
        if f.grip >= 1 { box(x0 - 3, y0 + 5, 11, h - 10, deck, r: 5) }
        box(x0, y0, w, h, deck, r: f.round)
        if f.band { box(x0, y0, w, 8.5, plate, r: min(f.round, 3)) }
        let wy = y0 + (f.band ? 1.4 : 3.4)
        window(x0 + w - 15, wy, 9.5, 6)
        window(x0 + 5.5, wy, 12, 6, flash: true)
        let cy = y0 + h * 0.6
        disc(42, cy, f.lens + 3.6, f.band ? deck : plate)
        lens(42, cy, f.lens)
        disc(x0 + 7, cy + f.lens - 0.5, 2.8, metal)                           // pulsante di scatto sul frontale
    }
}
