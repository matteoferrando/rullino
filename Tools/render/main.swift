// Strumento di prova: sviluppa una foto con una o più pellicole e compone un provino a contatto.
//
//   swift run rullino-render --in foto.jpg --out provino.png --films portra400,velvia50,trix400
//
// Opzioni: --camera ID  --lens ID  --aperture N  --delta STOP  --push N  --expired 0..1
//          --cross  --leak 0..1  --filters id,id  --cell PIXEL  --cols N  --portrait  --phone MM
//          --list (elenca gli id delle pellicole)
//          --check (controlla la coerenza del catalogo: esce con 1 se trova qualcosa)
//          --catalog-export CARTELLA (riscrive films.json, filters.json e developers.json in bella copia)
//          --sounds CARTELLA (scrive i rumori della meccanica come file WAV, con durata e livelli)

import Foundation
import CoreGraphics
import CoreText
import ImageIO
import UniformTypeIdentifiers
import RullinoCore

var opts: [String: String] = [:]
var flags = Set<String>()
var args = Array(CommandLine.arguments.dropFirst())
while !args.isEmpty {
    let a = args.removeFirst()
    guard a.hasPrefix("--") else { continue }
    let key = String(a.dropFirst(2))
    if let next = args.first, !next.hasPrefix("--") {
        opts[key] = args.removeFirst()
    } else {
        flags.insert(key)
    }
}

func fail(_ msg: String) -> Never {
    FileHandle.standardError.write((msg + "\n").data(using: .utf8)!)
    exit(1)
}

let catalog = Catalog.shared
if flags.contains("list") {
    for f in Films.all { print("\(f.id)\t\(f.fullName)\tISO \(f.iso)\t\(f.category.title)") }
    print("\(catalog.cameras.count) fotocamere, \(catalog.lenses.count) ottiche, \(Films.all.count) pellicole")
    exit(0)
}

if let dir = opts["catalog-export"] {
    do { try CatalogData.exportAll(to: URL(fileURLWithPath: dir)) } catch { fail(String(describing: error)) }
    print("Catalogo riscritto in \(dir)")
    exit(0)
}
if flags.contains("check") {
    let problems = catalog.problems()
    for p in problems { print("✗ " + p) }
    print("\(catalog.cameras.count) fotocamere, \(catalog.lenses.count) ottiche, \(Films.all.count) pellicole, \(Filters.all.count) filtri, "
          + "\(Developers.all.count) bagni: " + (problems.isEmpty ? "catalogo coerente" : "\(problems.count) cose da sistemare"))
    exit(problems.isEmpty ? 0 : 1)
}

if let dir = opts["sounds"] {
    let folder = URL(fileURLWithPath: dir)
    try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    var items: [(String, [Float])] = MechSound.allCases.map { ($0.rawValue, SoundSynth.render($0)) }
    for v in ShutterVoice.allCases {
        for (name, t) in [("500", 1.0 / 500), ("30", 1.0 / 30), ("2", 0.5)] {
            items.append(("scatto-\(v.rawValue)-\(name)", SoundSynth.shutter(v, seconds: t)))
        }
    }
    for (name, samples) in items {
        try? SoundSynth.wav(samples).write(to: folder.appendingPathComponent(name + ".wav"))
        let peak = samples.reduce(Float(0)) { max($0, abs($1)) }
        let rms = (samples.reduce(Float(0)) { $0 + $1 * $1 } / Float(max(1, samples.count))).squareRoot()
        let mean = samples.reduce(Float(0), +) / Float(max(1, samples.count))
        let ms = Int(Double(samples.count) / SoundSynth.sampleRate * 1000)
        print(String(format: "%@  %4d ms  picco %.2f  rms %.3f  media %+.4f", name.padding(toLength: 18, withPad: " ", startingAt: 0), ms, peak, rms, mean))
    }
    exit(0)
}

guard let inPath = opts["in"], let outPath = opts["out"] else { fail("Uso: rullino-render --in foto --out provino.png --films id,id") }
guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: inPath) as CFURL, nil),
      let image = CGImageSourceCreateImageAtIndex(src, 0, nil) else { fail("Impossibile leggere \(inPath)") }

let camera = opts["camera"].flatMap { catalog.camera($0) } ?? catalog.camera("nikon-fm2") ?? catalog.cameras[0]
let lens = opts["lens"].flatMap { catalog.lens($0) } ?? catalog.defaultLens(for: camera) ?? catalog.lenses[0]
let format = Formats.get(opts["format"] ?? camera.formats[0])
let filmIDs = (opts["films"] ?? "portra400").split(separator: ",").map(String.init)
let films: [FilmStock] = filmIDs == ["all"] ? Films.all : filmIDs.compactMap { Films.get($0) }
if films.isEmpty { fail("Nessuna pellicola valida. Usa --list.") }

let cell = Int(opts["cell"] ?? "420") ?? 420
let cols = Int(opts["cols"] ?? "4") ?? 4
let portrait = flags.contains("portrait")
let phoneFocal = Double(opts["phone"] ?? "") ?? lens.focal * 43.27 / format.diagonal // di base: nessun ritaglio
let aspect = portrait ? format.h / format.w : format.w / format.h
let cw = aspect >= 1 ? cell : Int(Double(cell) * aspect)
let ch = aspect >= 1 ? Int(Double(cell) / aspect) : cell
let label = 22

let engine: FilmEngine
do { engine = try FilmEngine() } catch { fail(String(describing: error)) }

// --vary "dev=rodinal25;agit=stand|filters=r25|…": una cella per variante, sulla prima pellicola
struct Cell { let film: FilmStock; let over: [String: String]; let on: Set<String>; let label: String }
var cells: [Cell] = []
if let vary = opts["vary"] {
    for spec in vary.split(separator: "|", omittingEmptySubsequences: false) {
        var over: [String: String] = [:], on = Set<String>()
        for kv in spec.split(separator: ";") {
            let parts = kv.split(separator: "=", maxSplits: 1).map(String.init)
            if parts.count == 2 { over[parts[0]] = parts[1] } else if let k = parts.first { on.insert(k) }
        }
        let film = over["film"].flatMap { Films.get($0) } ?? films[0]
        cells.append(Cell(film: film, over: over, on: on, label: spec.isEmpty ? "normale" : String(spec)))
    }
} else {
    cells = films.map { Cell(film: $0, over: [:], on: [], label: "\($0.fullName) · \($0.iso)") }
}

let rows = (cells.count + cols - 1) / cols
let sheetW = cols * cw + (cols + 1) * 8
let sheetH = rows * (ch + label) + (rows + 1) * 8
let space = CGColorSpace(name: CGColorSpace.sRGB)!
guard let sheet = CGContext(data: nil, width: sheetW, height: sheetH, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { fail("contesto") }
sheet.setFillColor(CGColor(gray: 0.08, alpha: 1))
sheet.fill(CGRect(x: 0, y: 0, width: sheetW, height: sheetH))

let source = SourceInfo(width: image.width, height: image.height, equivFocal: phoneFocal)
let started = Date()
for (i, cell) in cells.enumerated() {
    let film = cell.film
    func o(_ k: String) -> String? { cell.over[k] ?? opts[k] }
    func on(_ k: String) -> Bool { cell.on.contains(k) || flags.contains(k) }
    var setup = ShotSetup(camera: camera, lens: o("lens").flatMap { catalog.lens($0) } ?? lens, film: film, format: format,
                          aperture: Double(o("aperture") ?? "") ?? 5.6)
    setup.exposureDelta = Double(o("delta") ?? "0") ?? 0
    let push = Int(o("push") ?? "0") ?? 0
    setup.eiStops = Double(o("ei") ?? "") ?? Double(push)
    setup.development.n = push
    setup.development.developerID = o("dev")
    if let a = o("agit"), let ag = Agitation(rawValue: a) { setup.development.agitation = ag }
    if let g = o("grade"), let gi = Int(g) { setup.development.paperGrade = gi }
    if let t = o("tone"), let tn = Toning(rawValue: t) { setup.development.toning = tn }
    setup.development.bleachBypass = on("bypass")
    setup.uprightRotation = Double(o("rot") ?? "0") ?? 0
    setup.expired = Double(o("expired") ?? "0") ?? 0
    if on("cross"), let fam = Developers.nativeFamily(of: film) {
        setup.development.developerID = fam == .e6 ? "c41" : "e6"
    }
    setup.leak = Double(o("leak") ?? "0") ?? 0
    setup.filmPreview = !on("optical")
    setup.filters = (o("filters") ?? "").split(separator: ",").compactMap { Filters.get(String($0)) }
    setup.seed = UInt64(i + 7)
    let recipe = RecipeBuilder.build(setup, source: source, portrait: portrait)
    let out: CGImage
    do { out = try engine.develop(image, recipe: recipe, width: cw, height: ch) } catch { fail(String(describing: error)) }
    let col = i % cols, row = i / cols
    let x = 8 + col * (cw + 8)
    let yTop = 8 + row * (ch + label + 8)
    sheet.draw(out, in: CGRect(x: x, y: sheetH - yTop - ch, width: cw, height: ch))
    let text = cell.label as CFString
    let font = CTFontCreateWithName("Helvetica" as CFString, 12, nil)
    let attr = [kCTFontAttributeName: font, kCTForegroundColorAttributeName: CGColor(gray: 0.85, alpha: 1)] as CFDictionary
    let line = CTLineCreateWithAttributedString(CFAttributedStringCreate(nil, text, attr)!)
    sheet.textPosition = CGPoint(x: CGFloat(x + 2), y: CGFloat(sheetH - yTop - ch - 16))
    CTLineDraw(line, sheet)
}
let elapsed = Date().timeIntervalSince(started)

guard let result = sheet.makeImage(),
      let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: outPath) as CFURL,
                                                 (outPath.hasSuffix(".jpg") ? UTType.jpeg : UTType.png).identifier as CFString, 1, nil)
else { fail("Impossibile scrivere \(outPath)") }
CGImageDestinationAddImage(dest, result, [kCGImageDestinationLossyCompressionQuality: 0.9] as CFDictionary)
CGImageDestinationFinalize(dest)
print("\(cells.count) rese · \(camera.name) + \(lens.name) · \(cw)×\(ch) · \(String(format: "%.2f", elapsed)) s → \(outPath)")
