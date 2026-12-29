import XCTest
import CoreGraphics
import Metal
@testable import RullinoCore

final class ResaTests: XCTestCase {
    func testLaCurvaPassaDalGrigioMedioERestaNeiLimiti() {
        var last = -1.0
        for x in stride(from: -10.0, through: 6, by: 0.25) {
            let y = FilmModel.toneCurve(x, mid: 0.46, slope: 0.145, black: 0.02, white: 0.98, toe: 2.2, shoulder: 2.6)
            XCTAssertGreaterThan(y, last, "la curva deve salire sempre (x = \(x))")
            XCTAssertGreaterThanOrEqual(y, 0.02); XCTAssertLessThanOrEqual(y, 0.98)
            last = y
        }
        XCTAssertEqual(FilmModel.toneCurve(0, mid: 0.46, slope: 0.145, black: 0.02, white: 0.98, toe: 2.2, shoulder: 2.6), 0.46, accuracy: 1e-12)
    }

    /// Per ogni pellicola: più luce non dà mai un grigio più scuro, e il bianco e nero resta senza colore.
    func testLaScalaDeiGrigiDiOgniPellicola() {
        let n = FilmModel.lutSize
        for film in Films.all {
            let lut = FilmModel.buildLUT(film.look)
            XCTAssertEqual(lut.count, n * n * n * 4, film.id)
            var last = -1.0
            for i in 0..<n {
                let o = ((i * n + i) * n + i) * 4
                let r = Double(lut[o]), g = Double(lut[o + 1]), b = Double(lut[o + 2])
                let y = 0.2126 * r + 0.7152 * g + 0.0722 * b
                XCTAssertGreaterThanOrEqual(y, last - 1.01, "\(film.id): la scala dei grigi torna indietro al gradino \(i)")
                last = max(last, y)
                if film.look.kind == .bw && film.look.tone == .zero && film.look.shadowTint == .zero && film.look.highlightTint == .zero {
                    XCTAssertLessThanOrEqual(max(abs(r - g), abs(g - b)), 1, "\(film.id): un bianco e nero non virato ha preso colore")
                }
            }
            XCTAssertGreaterThan(last, 150, "\(film.id): il bianco non arriva")
        }
    }

    func testLoSviluppoCambiaLaResaNelVersoGiusto() throws {
        let catalog = Catalog.shared
        let camera = try XCTUnwrap(catalog.camera("nikon-fm2"))
        let lens = try XCTUnwrap(catalog.defaultLens(for: camera))
        let trix = try XCTUnwrap(Films.get("trix400")), portra = try XCTUnwrap(Films.get("portra400"))
        var setup = ShotSetup(camera: camera, lens: lens, film: trix, format: Formats.get("135"), aperture: 5.6)
        let normal = RecipeBuilder.developedLook(setup)
        setup.development.n = 2
        let pushed = RecipeBuilder.developedLook(setup)
        XCTAssertGreaterThan(pushed.contrast, normal.contrast)
        XCTAssertGreaterThan(pushed.grain, normal.grain)
        // un negativo colore in un rivelatore bianco e nero dà un'immagine d'argento
        var cross = ShotSetup(camera: camera, lens: lens, film: portra, format: Formats.get("135"), aperture: 5.6)
        cross.development.developerID = "d76"
        XCTAssertEqual(RecipeBuilder.developedLook(cross).kind, .bw)
        // un bagno che la pellicola non regge non viene accettato: si torna a quello di norma
        cross.development.developerID = "xtol"
        XCTAssertEqual(Developers.resolve(cross.development, film: portra)?.id, "c41")
    }

    // MARK: - Il motore vero (serve una scheda grafica)

    private func gradient(_ w: Int, _ h: Int) throws -> CGImage {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let ctx = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for x in 0..<w {
            let t = CGFloat(x) / CGFloat(w - 1)
            ctx.setFillColor(CGColor(srgbRed: t, green: t * 0.8, blue: 1 - t, alpha: 1))
            ctx.fill(CGRect(x: x, y: 0, width: 1, height: h))
        }
        return try XCTUnwrap(ctx.makeImage())
    }

    private func bytes(_ image: CGImage) throws -> [UInt8] {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        var data = [UInt8](repeating: 0, count: image.width * image.height * 4)
        let ctx = try XCTUnwrap(CGContext(data: &data, width: image.width, height: image.height, bitsPerComponent: 8, bytesPerRow: image.width * 4,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return data
    }

    func testIlMotoreSviluppaUnFotogramma() throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("Nessuna scheda grafica Metal su questa macchina") }
        let engine = try FilmEngine()
        let catalog = Catalog.shared
        let camera = try XCTUnwrap(catalog.camera("nikon-fm2"))
        let lens = try XCTUnwrap(catalog.defaultLens(for: camera))
        let source = try gradient(240, 160)
        let info = SourceInfo(width: 240, height: 160, equivFocal: lens.focal)
        func develop(_ id: String) throws -> [UInt8] {
            let setup = ShotSetup(camera: camera, lens: lens, film: try XCTUnwrap(Films.get(id)), format: Formats.get("135"), aperture: 5.6)
            let out = try engine.develop(source, recipe: RecipeBuilder.build(setup, source: info, portrait: false), width: 120, height: 80)
            XCTAssertEqual(out.width, 120); XCTAssertEqual(out.height, 80)
            return try bytes(out)
        }
        let colour = try develop("portra400")
        XCTAssertEqual(colour, try develop("portra400"), "lo stesso scatto deve dare la stessa stampa")
        let mean = colour.enumerated().filter { $0.offset % 4 != 3 }.reduce(0.0) { $0 + Double($1.element) } / Double(colour.count * 3 / 4)
        XCTAssertGreaterThan(mean, 40, "stampa troppo scura"); XCTAssertLessThan(mean, 220, "stampa troppo chiara")
        var chroma = 0
        for i in stride(from: 0, to: colour.count, by: 4) { chroma = max(chroma, abs(Int(colour[i]) - Int(colour[i + 2]))) }
        XCTAssertGreaterThan(chroma, 30, "una pellicola a colori deve dare colori")
        let mono = try develop("trix400")
        var cast = 0
        for i in stride(from: 0, to: mono.count, by: 4) { cast = max(cast, abs(Int(mono[i]) - Int(mono[i + 1])), abs(Int(mono[i + 1]) - Int(mono[i + 2]))) }
        XCTAssertLessThanOrEqual(cast, 2, "il bianco e nero non deve avere dominanti")
        XCTAssertNotEqual(colour, mono)
    }

    func testIRumoriDellaMeccanica() {
        for sound in MechSound.allCases {
            let s = SoundSynth.render(sound)
            XCTAssertFalse(s.isEmpty, sound.rawValue)
            XCTAssertFalse(s.contains { !$0.isFinite }, sound.rawValue)
            XCTAssertLessThanOrEqual(s.reduce(Float(0)) { max($0, abs($1)) }, 1.0, sound.rawValue)
        }
        // l'otturatore a tempo unico dei giocattoli suona sempre uguale; gli altri si sentono restare aperti
        var longer = 0
        for voice in ShutterVoice.allCases {
            let fast = SoundSynth.shutter(voice, seconds: 1.0 / 500), slow = SoundSynth.shutter(voice, seconds: 0.5)
            XCTAssertGreaterThanOrEqual(slow.count, fast.count, voice.rawValue)
            if slow.count > fast.count { longer += 1 }
        }
        XCTAssertGreaterThanOrEqual(longer, ShutterVoice.allCases.count - 2, "mezzo secondo deve durare più di 1/500")
        XCTAssertEqual(String(decoding: SoundSynth.wav([0, 0.5, -0.5]).prefix(4), as: UTF8.self), "RIFF")
    }
}
