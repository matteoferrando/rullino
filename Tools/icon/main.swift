// Disegna l'icona dell'app (1024×1024, senza trasparenza), in tre vesti:
//   chiara  la macchina cromata (quella di sempre)
//   scura   la stessa in vernice nera, con le scritte riempite di smalto bianco e l'ottone che affiora sul bordo
//   tinta   la versione in grigi che iOS colora da sé
// Uso: swift Tools/icon/main.swift USCITA.png [chiara|scura|tinta]
//      swift Tools/icon/main.swift App/Assets.xcassets/AppIcon.appiconset/icon.png
//      swift Tools/icon/main.swift App/Assets.xcassets/AppIcon.appiconset/icon-scura.png scura
//      swift Tools/icon/main.swift App/Assets.xcassets/AppIcon.appiconset/icon-tinta.png tinta
import AppKit
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers

let side = 1024
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "icon.png"
let dress = CommandLine.arguments.count > 2 ? CommandLine.arguments[2] : "chiara"
/// Vernice nera al posto della cromatura.
let black = dress != "chiara"
/// Solo grigi: la tinta la mette il telefono.
let mono = dress == "tinta"
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let c = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                  bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
// origine in alto a sinistra
c.translateBy(x: 0, y: CGFloat(side))
c.scaleBy(x: 1, y: -1)

func gray(_ w: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: w, green: w, blue: w, alpha: a) }
func rgb(_ r: CGFloat, _ g: CGFloat, _ b: CGFloat, _ a: CGFloat = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }
func linear(_ colors: [CGColor], _ stops: [CGFloat], from a: CGPoint, to b: CGPoint) {
    let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops)!
    c.drawLinearGradient(g, start: a, end: b, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
}
func radial(_ colors: [CGColor], _ stops: [CGFloat], centre: CGPoint, focus: CGPoint, radius: CGFloat) {
    let g = CGGradient(colorsSpace: space, colors: colors as CFArray, locations: stops)!
    c.drawRadialGradient(g, startCenter: focus, startRadius: 0, endCenter: centre, endRadius: radius, options: [.drawsAfterEndLocation])
}
var seed: UInt64 = 0x51ED270B9A3F11C7
func rnd() -> CGFloat {
    seed ^= seed << 13; seed ^= seed >> 7; seed ^= seed << 17
    return CGFloat(seed >> 11) / CGFloat(1 << 53)
}

// similpelle
c.setFillColor(rgb(0.075, 0.072, 0.068))
c.fill(CGRect(x: 0, y: 0, width: side, height: side))
for _ in 0..<26000 {
    let x = rnd() * 1024, y = rnd() * 1024, r = 2.2 + rnd() * 4.5
    let light = rnd() > 0.5
    c.setFillColor(gray(light ? 1 : 0, light ? 0.035 + rnd() * 0.04 : 0.22 + rnd() * 0.25))
    c.fillEllipse(in: CGRect(x: x - r, y: y - r * 0.8, width: r * 2, height: r * 1.6))
}
linear([gray(1, 0.07), gray(0, 0), gray(0, 0.35)], [0, 0.4, 1], from: CGPoint(x: 0, y: 250), to: CGPoint(x: 0, y: 1024))

// calotta cromata
let plate: CGFloat = 250
c.saveGState()
c.clip(to: CGRect(x: 0, y: 0, width: 1024, height: plate))
if black {
    linear([gray(0.24), gray(0.15), gray(0.10), gray(0.06)], [0, 0.2, 0.7, 1], from: .zero, to: CGPoint(x: 0, y: plate))
} else {
    linear([gray(0.93), gray(0.82), gray(0.71), gray(0.56)], [0, 0.25, 0.75, 1], from: .zero, to: CGPoint(x: 0, y: plate))
}
var y: CGFloat = 0
while y < plate {
    c.setFillColor(gray(rnd() > 0.5 ? 1 : 0, (black ? 0.008 : 0.02) + rnd() * (black ? 0.022 : 0.06)))
    c.fill(CGRect(x: 0, y: y, width: 1024, height: 1.2))
    y += 1.2
}
if black {
    // un filo di luce sullo spigolo in alto, come sulla vernice lucida
    linear([gray(1, 0.16), gray(1, 0)], [0, 1], from: .zero, to: CGPoint(x: 0, y: 26))
}
c.restoreGState()
if black {
    // lo spigolo consumato: dove le mani passano, sotto la vernice affiora l'ottone
    var x: CGFloat = 0
    while x < 1024 {
        let w = 6 + rnd() * 34
        let worn = 0.45 + 0.55 * rnd()
        c.setFillColor(rgb(0.80, 0.64, 0.33, worn))
        c.fill(CGRect(x: x, y: plate - 1.5, width: w, height: 6.5))
        x += w
    }
    c.setFillColor(gray(0, 0.35)); c.fill(CGRect(x: 0, y: plate + 3, width: 1024, height: 2))
} else {
    c.setFillColor(gray(0.30)); c.fill(CGRect(x: 0, y: plate, width: 1024, height: 5))
}
c.setFillColor(gray(0)); c.fill(CGRect(x: 0, y: plate + 5, width: 1024, height: 7))

func text(_ s: String, font: String, size: CGFloat, color: CGColor, tracking: CGFloat = 0) -> CTLine {
    let f = CTFontCreateWithName(font as CFString, size, nil)
    let attrs: [NSAttributedString.Key: Any] = [
        NSAttributedString.Key(kCTFontAttributeName as String): f,
        NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        NSAttributedString.Key(kCTKernAttributeName as String): tracking,
    ]
    return CTLineCreateWithAttributedString(NSAttributedString(string: s, attributes: attrs))
}
func draw(_ line: CTLine, at p: CGPoint) {
    c.saveGState()
    c.translateBy(x: p.x, y: p.y)
    c.scaleBy(x: 1, y: -1)
    c.textPosition = .zero
    CTLineDraw(line, c)
    c.restoreGState()
}

// nome inciso sulla calotta: filo di luce sotto, smalto scuro sopra
if black {
    // inciso nella vernice e riempito di smalto bianco
    draw(text("RULLINO", font: "Futura-Bold", size: 104, color: gray(0, 0.9), tracking: 14), at: CGPoint(x: 92, y: 164))
    draw(text("RULLINO", font: "Futura-Bold", size: 104, color: rgb(0.95, 0.93, 0.87), tracking: 14), at: CGPoint(x: 92, y: 167))
} else {
    draw(text("RULLINO", font: "Futura-Bold", size: 104, color: gray(1, 0.8), tracking: 14), at: CGPoint(x: 92, y: 171))
    draw(text("RULLINO", font: "Futura-Bold", size: 104, color: gray(0.15), tracking: 14), at: CGPoint(x: 92, y: 167))
}

// finestrella del contapose
let win = CGPoint(x: 858, y: 126)
c.setFillColor(gray(0.05)); c.fillEllipse(in: CGRect(x: win.x - 74, y: win.y - 74, width: 148, height: 148))
c.saveGState()
c.addEllipse(in: CGRect(x: win.x - 60, y: win.y - 60, width: 120, height: 120)); c.clip()
radial([gray(0.97), gray(0.80)], [0, 1], centre: win, focus: win, radius: 62)
let num = text("36", font: "DINCondensed-Bold", size: 92, color: rgb(0.80, 0.16, 0.12))
let nb = CTLineGetBoundsWithOptions(num, .useGlyphPathBounds)
draw(num, at: CGPoint(x: win.x - nb.midX, y: win.y + nb.height / 2))
linear([gray(1, 0.6), gray(1, 0)], [0, 1], from: CGPoint(x: win.x - 60, y: win.y - 60), to: CGPoint(x: win.x, y: win.y))
c.restoreGState()
c.setStrokeColor(black ? rgb(0.80, 0.64, 0.33, 0.85) : gray(0.55)); c.setLineWidth(black ? 4 : 5)
c.strokeEllipse(in: CGRect(x: win.x - 72, y: win.y - 72, width: 144, height: 144))

// obiettivo
let o = CGPoint(x: 512, y: 648)
func disc(_ r: CGFloat) -> CGRect { CGRect(x: o.x - r, y: o.y - r, width: r * 2, height: r * 2) }
c.setShadow(offset: CGSize(width: 0, height: -22), blur: 46, color: gray(0, 0.85))
c.setFillColor(gray(0.1)); c.fillEllipse(in: disc(338))
c.setShadow(offset: .zero, blur: 0, color: nil)

// ghiera cromata zigrinata
c.saveGState()
c.addEllipse(in: disc(338)); c.clip()
linear([gray(0.95), gray(0.62), gray(0.36)], [0, 0.55, 1], from: CGPoint(x: 0, y: o.y - 338), to: CGPoint(x: 0, y: o.y + 338))
c.restoreGState()
for i in 0..<150 {
    let a = CGFloat(i) / 150 * 2 * .pi
    c.saveGState()
    c.translateBy(x: o.x, y: o.y); c.rotate(by: a)
    c.setFillColor(gray(0, 0.36)); c.fill(CGRect(x: -3.2, y: -338, width: 6.4, height: 40))
    c.restoreGState()
}
// barilotto nero con le scritte
c.setFillColor(gray(0.045)); c.fillEllipse(in: disc(298))
c.setStrokeColor(gray(1, 0.16)); c.setLineWidth(2.5); c.strokeEllipse(in: disc(297))

func ring(_ s: String, radius: CGFloat, size: CGFloat, start: CGFloat, color: CGColor, tracking: CGFloat) {
    let font = CTFontCreateWithName("DINCondensed-Bold" as CFString, size, nil)
    var angle = start
    for ch in s {
        let line = CTLineCreateWithAttributedString(NSAttributedString(string: String(ch), attributes: [
            NSAttributedString.Key(kCTFontAttributeName as String): font,
            NSAttributedString.Key(kCTForegroundColorAttributeName as String): color,
        ]))
        let w = CGFloat(CTLineGetTypographicBounds(line, nil, nil, nil))
        let step = (w + tracking) / radius
        c.saveGState()
        c.translateBy(x: o.x, y: o.y)
        c.rotate(by: angle + step / 2)
        c.translateBy(x: -w / 2, y: -radius)
        c.scaleBy(x: 1, y: -1)
        c.textPosition = .zero
        CTLineDraw(line, c)
        c.restoreGState()
        angle += step
    }
}
let enamel = rgb(0.93, 0.91, 0.85)
ring("RULLINO  1:1.4  f=50mm", radius: 243, size: 60, start: -1.02, color: enamel, tracking: 7)
ring("PELLICOLA 24×36", radius: 243, size: 44, start: .pi - 0.52, color: rgb(0.93, 0.91, 0.85, 0.62), tracking: 7)
// punto rosso di fede
c.setFillColor(rgb(0.86, 0.18, 0.13))
c.fillEllipse(in: CGRect(x: o.x - 263 - 11, y: o.y - 11, width: 22, height: 22))
c.fillEllipse(in: CGRect(x: o.x + 263 - 11, y: o.y - 11, width: 22, height: 22))

// vetro
c.setFillColor(gray(0.02)); c.fillEllipse(in: disc(212))
c.setStrokeColor(gray(1, 0.22)); c.setLineWidth(3); c.strokeEllipse(in: disc(212))
c.saveGState()
c.addEllipse(in: disc(196)); c.clip()
radial([rgb(0.10, 0.07, 0.20), rgb(0.05, 0.05, 0.12), rgb(0.01, 0.01, 0.02)], [0, 0.55, 1],
       centre: o, focus: CGPoint(x: o.x - 40, y: o.y - 50), radius: 200)
// riflessi del trattamento antiriflesso
radial([rgb(0.95, 0.55, 0.20, 0.55), rgb(0.95, 0.45, 0.15, 0)], [0, 1],
       centre: CGPoint(x: o.x - 78, y: o.y - 86), focus: CGPoint(x: o.x - 78, y: o.y - 86), radius: 92)
radial([rgb(0.45, 0.25, 0.85, 0.5), rgb(0.35, 0.2, 0.8, 0)], [0, 1],
       centre: CGPoint(x: o.x + 62, y: o.y + 80), focus: CGPoint(x: o.x + 62, y: o.y + 80), radius: 120)
radial([rgb(0.3, 0.85, 0.6, 0.28), rgb(0.3, 0.85, 0.6, 0)], [0, 1],
       centre: CGPoint(x: o.x + 20, y: o.y - 10), focus: CGPoint(x: o.x + 20, y: o.y - 10), radius: 70)
c.setFillColor(gray(1, 0.85))
c.fillEllipse(in: CGRect(x: o.x - 104, y: o.y - 118, width: 34, height: 24))
c.restoreGState()
for (r, a) in [(160.0, 0.10), (120.0, 0.08), (80.0, 0.07)] {
    c.setStrokeColor(gray(1, a)); c.setLineWidth(2)
    c.strokeEllipse(in: disc(r))
}

var image = c.makeImage()!
if mono {
    // la stessa, ridotta ai soli grigi
    let g = CGContext(data: nil, width: side, height: side, bitsPerComponent: 8, bytesPerRow: 0,
                      space: CGColorSpace(name: CGColorSpace.genericGrayGamma2_2)!, bitmapInfo: CGImageAlphaInfo.none.rawValue)!
    g.draw(image, in: CGRect(x: 0, y: 0, width: side, height: side))
    image = g.makeImage()!
}
let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: out) as CFURL, UTType.png.identifier as CFString, 1, nil)!
CGImageDestinationAddImage(dest, image, nil)
if !CGImageDestinationFinalize(dest) { fatalError("impossibile scrivere \(out)") }
print("icona scritta in \(out)")
