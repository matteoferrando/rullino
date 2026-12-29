import XCTest
import Metal
@testable import RullinoCore

/// La ristampa: il ritaglio sotto l'ingranditore e le mascherature.
final class StampaTests: XCTestCase {
    // MARK: - Ritaglio

    func testIlRitaglioRestaNelFotogramma() {
        XCTAssertTrue(PrintCrop.full.isFull)
        XCTAssertEqual(PrintCrop.full.enlargement, 1, accuracy: 1e-9)
        // un foglio fatto come il negativo, senza ingrandire, lo prende tutto
        XCTAssertTrue(PrintCrop.fitted(aspect: 1.5, frame: 1.5).isFull)
        // un foglio quadrato su un negativo largo: tutta l'altezza, due terzi della larghezza
        let square = PrintCrop.fitted(aspect: 1, frame: 1.5)
        XCTAssertEqual(square.h, 1, accuracy: 1e-9)
        XCTAssertEqual(square.w, 2.0 / 3, accuracy: 1e-9)
        XCTAssertEqual(square.aspect(frame: 1.5), 1, accuracy: 1e-9)
        XCTAssertEqual(square.x, 1.0 / 6, accuracy: 1e-9)
        // spinto in un angolo resta dentro, e non cambia misura
        for centre in [(0.0, 0.0), (1.0, 1.0), (-3.0, 0.4), (0.2, 7.0)] {
            let c = PrintCrop.fitted(aspect: 0.8, frame: 2.0 / 3, enlargement: 1.7, centre: centre)
            XCTAssertGreaterThanOrEqual(c.x, 0); XCTAssertGreaterThanOrEqual(c.y, 0)
            XCTAssertLessThanOrEqual(c.x + c.w, 1 + 1e-9); XCTAssertLessThanOrEqual(c.y + c.h, 1 + 1e-9)
            XCTAssertEqual(c.aspect(frame: 2.0 / 3), 0.8, accuracy: 1e-6)
        }
        // l'ingrandimento ha un fondo corsa
        let far = PrintCrop.fitted(aspect: 1.5, frame: 1.5, enlargement: 50)
        XCTAssertEqual(far.enlargement, PrintCrop.maxEnlargement, accuracy: 1e-6)
        XCTAssertEqual(PrintCrop(x: 0.4, y: 0.4, w: 0.01, h: 0.01).clamped().enlargement, PrintCrop.maxEnlargement, accuracy: 1e-6)
        XCTAssertEqual(PrintCrop.fitted(aspect: 1.5, frame: 1.5, enlargement: 2).enlargement, 2, accuracy: 1e-9)
    }

    func testIlRitaglioGiraColFotogramma() {
        let c = PrintCrop(x: 0.1, y: 0.2, w: 0.5, h: 0.3)
        // l'angolo in alto a sinistra, girato di un quarto in senso orario, finisce in alto a destra
        let quarter = c.rotated(clockwise: 90)
        XCTAssertEqual(quarter.x, 0.5, accuracy: 1e-9); XCTAssertEqual(quarter.y, 0.1, accuracy: 1e-9)
        XCTAssertEqual(quarter.w, 0.3, accuracy: 1e-9); XCTAssertEqual(quarter.h, 0.5, accuracy: 1e-9)
        for degrees in [90, 180, 270] {
            let back = c.rotated(clockwise: degrees).rotated(clockwise: 360 - degrees)
            XCTAssertEqual(back.x, c.x, accuracy: 1e-9); XCTAssertEqual(back.y, c.y, accuracy: 1e-9)
            XCTAssertEqual(back.w, c.w, accuracy: 1e-9); XCTAssertEqual(back.h, c.h, accuracy: 1e-9)
        }
        var four = c
        for _ in 0..<4 { four = four.rotated(clockwise: 90) }
        XCTAssertEqual(four.x, c.x, accuracy: 1e-9); XCTAssertEqual(four.y, c.y, accuracy: 1e-9)
        XCTAssertEqual(c.rotated(clockwise: -90), c.rotated(clockwise: 270))
        XCTAssertEqual(c.rotated(clockwise: 0), c)
    }

    func testIlRitaglioSiSalvaESiRilegge() throws {
        let c = PrintCrop.fitted(aspect: 1.25, frame: 1.5, enlargement: 1.4, centre: (0.4, 0.6))
        XCTAssertEqual(try JSONDecoder().decode(PrintCrop.self, from: JSONEncoder().encode(c)), c)
    }

    // MARK: - Mascherature

    func testLaMascheraVuota() {
        let wide = PrintMask(aspect: 1.5), tall = PrintMask(aspect: 2.0 / 3)
        XCTAssertEqual(wide.w, PrintMask.long); XCTAssertEqual(tall.h, PrintMask.long)
        XCTAssertEqual(wide.h, tall.w)
        XCTAssertTrue(wide.isValid && wide.isNeutral)
        XCTAssertEqual(wide.strongest, 0)
        XCTAssertEqual(wide.stops(u: 0.3, v: 0.7), 0)
        // una maschera rovinata non fa danni
        var broken = wide
        broken.cells = Data([1, 2, 3])
        XCTAssertFalse(broken.isValid)
        XCTAssertTrue(broken.isNeutral)
        XCTAssertEqual(broken.stops(u: 0.5, v: 0.5), 0)
        XCTAssertEqual(broken.rotated(clockwise: 90), broken)
    }

    func testUnaPassataValeUnTerzoDiStop() {
        let empty = PrintMask(aspect: 1.5)
        var stroke = MaskStroke(on: empty, tool: .dodge, radius: 0.2)
        // tornare dieci volte sullo stesso punto senza alzare il dito non dà più luce
        for _ in 0..<10 { stroke.touch(u: 0.5, v: 0.5) }
        let once = stroke.result
        XCTAssertEqual(once.strongest, PrintMask.pass, accuracy: 0.02)
        XCTAssertEqual(once.stops(u: 0.5, v: 0.5), PrintMask.pass, accuracy: 0.02)
        XCTAssertEqual(once.stops(u: 0.05, v: 0.05), 0, "lontano dal dito non cambia niente")
        // sfuma verso il bordo
        let edge = once.stops(u: 0.5 + 0.2 * 0.85 / 1.5, v: 0.5)
        XCTAssertGreaterThan(edge, 0); XCTAssertLessThan(edge, PrintMask.pass * 0.8)
        // l'attrezzo è tondo anche su un fotogramma lungo: tanto in larghezza quanto in altezza
        let across = (0..<once.w).filter { once.stops(column: $0, row: once.h / 2) > 0 }.count
        let down = (0..<once.h).filter { once.stops(column: once.w / 2, row: $0) > 0 }.count
        XCTAssertLessThanOrEqual(abs(across - down), 1, "attrezzo ovale: \(across) celle per \(down)")

        // una seconda passata ne aggiunge un altro terzo
        var second = MaskStroke(on: once, tool: .dodge, radius: 0.2)
        second.touch(u: 0.5, v: 0.5)
        XCTAssertEqual(second.result.stops(u: 0.5, v: 0.5), PrintMask.pass * 2, accuracy: 0.03)

        // bruciare scurisce
        var burn = MaskStroke(on: empty, tool: .burn, radius: 0.2)
        burn.touch(u: 0.5, v: 0.5)
        XCTAssertEqual(burn.result.stops(u: 0.5, v: 0.5), -PrintMask.pass, accuracy: 0.02)

        // togliere riporta com'era
        var erase = MaskStroke(on: second.result, tool: .erase, radius: 0.6)
        erase.touch(u: 0.5, v: 0.5)
        XCTAssertEqual(erase.result.stops(u: 0.5, v: 0.5), 0, accuracy: 0.02)

        // non si passa il fondo scala, per quante passate si diano
        var mask = empty
        for _ in 0..<12 {
            var s = MaskStroke(on: mask, tool: .burn, radius: 0.3)
            s.touch(u: 0.3, v: 0.4)
            mask = s.result
        }
        XCTAssertEqual(mask.strongest, PrintMask.reach, accuracy: 0.02)
        XCTAssertEqual(mask.stops(u: 0.3, v: 0.4), -PrintMask.reach, accuracy: 0.05)
    }

    func testLaMascheraGiraColFotogramma() {
        var stroke = MaskStroke(on: PrintMask(aspect: 1.5), tool: .burn, radius: 0.12)
        stroke.touch(u: 0.15, v: 0.2)      // in alto a sinistra
        let mask = stroke.result
        XCTAssertLessThan(mask.stops(u: 0.15, v: 0.2), -0.25)
        let quarter = mask.rotated(clockwise: 90)
        XCTAssertEqual(quarter.w, mask.h); XCTAssertEqual(quarter.h, mask.w)
        // girando in senso orario, quello che era in alto a sinistra va in alto a destra
        XCTAssertLessThan(quarter.stops(u: 0.8, v: 0.15), -0.25)
        XCTAssertEqual(quarter.stops(u: 0.15, v: 0.2), 0, accuracy: 0.02)
        let half = mask.rotated(clockwise: 180)
        XCTAssertLessThan(half.stops(u: 0.85, v: 0.8), -0.25)
        for degrees in [90, 180, 270] {
            XCTAssertEqual(mask.rotated(clockwise: degrees).rotated(clockwise: 360 - degrees), mask)
        }
        XCTAssertEqual(mask.rotated(clockwise: 0), mask)
    }

    func testLaMascheraSiSalvaESiRilegge() throws {
        var stroke = MaskStroke(on: PrintMask(aspect: 0.75), tool: .dodge, radius: 0.2)
        stroke.touch(u: 0.6, v: 0.3)
        let mask = stroke.result
        let data = try JSONEncoder().encode(mask)
        XCTAssertEqual(try JSONDecoder().decode(PrintMask.self, from: data), mask)
        XCTAssertLessThan(data.count, 4000, "una maschera deve stare in poco posto dentro l'archivio")
    }

    // MARK: - Il motore vero (serve una scheda grafica)

    /// Una scena a fasce verticali, tutte diverse: si riconosce da che parte del fotogramma viene un pezzo.
    private func bands(_ w: Int, _ h: Int) throws -> CGImage {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let ctx = try XCTUnwrap(CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        for x in 0..<w {
            let t = CGFloat(x) / CGFloat(w - 1)
            ctx.setFillColor(CGColor(srgbRed: 0.15 + 0.7 * t, green: 0.15 + 0.7 * t, blue: 0.15 + 0.7 * t, alpha: 1))
            ctx.fill(CGRect(x: x, y: 0, width: 1, height: h))
        }
        return try XCTUnwrap(ctx.makeImage())
    }

    /// Luminosità media (0…255) di una zona dell'immagine, in frazioni con l'origine in alto a sinistra.
    private func mean(_ image: CGImage, _ zone: CGRect) throws -> Double {
        let space = try XCTUnwrap(CGColorSpace(name: CGColorSpace.sRGB))
        let w = image.width, h = image.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let ctx = try XCTUnwrap(CGContext(data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
                                          space: space, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: w, height: h))
        let x0 = Int(zone.minX * CGFloat(w)), x1 = max(x0 + 1, Int(zone.maxX * CGFloat(w)))
        let y0 = Int(zone.minY * CGFloat(h)), y1 = max(y0 + 1, Int(zone.maxY * CGFloat(h)))
        var sum = 0.0, n = 0.0
        for y in y0..<min(y1, h) {
            for x in x0..<min(x1, w) {
                let i = (y * w + x) * 4
                sum += (Double(data[i]) + Double(data[i + 1]) + Double(data[i + 2])) / 3
                n += 1
            }
        }
        return n > 0 ? sum / n : 0
    }

    func testIlMotoreRitagliaEMaschera() throws {
        guard MTLCreateSystemDefaultDevice() != nil else { throw XCTSkip("Nessuna scheda grafica Metal su questa macchina") }
        let engine = try FilmEngine()
        let catalog = Catalog.shared
        let camera = try XCTUnwrap(catalog.camera("nikon-fm2"))
        let lens = try XCTUnwrap(catalog.defaultLens(for: camera))
        let source = try bands(480, 320)
        let info = SourceInfo(width: 480, height: 320, equivFocal: lens.focal)
        // una pellicola fine e un diaframma chiuso: la resa dipende quasi solo dalla scena
        let setup = ShotSetup(camera: camera, lens: lens, film: try XCTUnwrap(Films.get("tmax100") ?? Films.get("trix400")), format: Formats.get("135"), aperture: 8)
        let plain = RecipeBuilder.build(setup, source: info, portrait: false)
        let whole = try engine.develop(source, recipe: plain, width: 240, height: 160)

        // una maschera neutra è come nessuna maschera
        var neutral = plain
        neutral.mask = PrintMask(aspect: 1.5)
        let same = try engine.develop(source, recipe: neutral, width: 240, height: 160)
        XCTAssertEqual(try mean(same, CGRect(x: 0, y: 0, width: 1, height: 1)), try mean(whole, CGRect(x: 0, y: 0, width: 1, height: 1)), accuracy: 0.6)

        // la finestra sulla metà destra del fotogramma dà la metà destra della stampa intera
        var right = plain
        right.window = [0.75, 0.5, 0.5, 1]
        let half = try engine.develop(source, recipe: right, width: 240, height: 320)
        let wholeRight = try mean(whole, CGRect(x: 0.55, y: 0.3, width: 0.4, height: 0.4))
        let wholeLeft = try mean(whole, CGRect(x: 0.05, y: 0.3, width: 0.4, height: 0.4))
        let cropped = try mean(half, CGRect(x: 0.1, y: 0.3, width: 0.8, height: 0.4))
        XCTAssertGreaterThan(wholeRight, wholeLeft + 25, "la scena di prova deve schiarire verso destra")
        XCTAssertEqual(cropped, wholeRight, accuracy: 9, "il ritaglio non corrisponde alla stessa parte della stampa intera")
        // e dentro il ritaglio la scena continua a schiarire verso destra, col suo passo
        XCTAssertGreaterThan(try mean(half, CGRect(x: 0.7, y: 0.3, width: 0.25, height: 0.4)), try mean(half, CGRect(x: 0.05, y: 0.3, width: 0.25, height: 0.4)) + 12)

        // mascherare schiarisce, bruciare scurisce, e solo dove si è passati
        var dodge = MaskStroke(on: PrintMask(aspect: 1.5), tool: .dodge, radius: 0.28)
        var burn = MaskStroke(on: PrintMask(aspect: 1.5), tool: .burn, radius: 0.28)
        var lighter = PrintMask(aspect: 1.5), darker = PrintMask(aspect: 1.5)
        for _ in 0..<3 {
            dodge = MaskStroke(on: lighter, tool: .dodge, radius: 0.28); dodge.touch(u: 0.25, v: 0.5); lighter = dodge.result
            burn = MaskStroke(on: darker, tool: .burn, radius: 0.28); burn.touch(u: 0.25, v: 0.5); darker = burn.result
        }
        let spot = CGRect(x: 0.2, y: 0.4, width: 0.1, height: 0.2), away = CGRect(x: 0.8, y: 0.4, width: 0.1, height: 0.2)
        var recipe = plain
        recipe.mask = lighter
        let dodged = try engine.develop(source, recipe: recipe, width: 240, height: 160)
        recipe.mask = darker
        let burned = try engine.develop(source, recipe: recipe, width: 240, height: 160)
        let base = try mean(whole, spot)
        XCTAssertGreaterThan(try mean(dodged, spot), base + 8, "una zona mascherata per uno stop deve schiarire")
        XCTAssertLessThan(try mean(burned, spot), base - 8, "una zona bruciata per uno stop deve scurire")
        XCTAssertEqual(try mean(dodged, away), try mean(whole, away), accuracy: 1.5, "fuori dalla maschera la stampa non cambia")
        XCTAssertEqual(try mean(burned, away), try mean(whole, away), accuracy: 1.5, "fuori dalla bruciatura la stampa non cambia")

        // la maschera segue il negativo anche quando si ritaglia: nel ritaglio di destra la zona schiarita a sinistra non c'è
        var both = right
        both.mask = lighter
        let croppedMasked = try engine.develop(source, recipe: both, width: 240, height: 320)
        XCTAssertEqual(try mean(croppedMasked, CGRect(x: 0.3, y: 0.3, width: 0.6, height: 0.4)), try mean(half, CGRect(x: 0.3, y: 0.3, width: 0.6, height: 0.4)), accuracy: 1.5)
    }
}
