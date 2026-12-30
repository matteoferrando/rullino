// Fotografa pagine HTML del disco con WebKit, il motore di Safari, senza aprire finestre.
// Serve a due cose: controllare il sito a varie larghezze e comporre le schermate per l'App Store.
//
// Una pagina:
//   swift Support/Scheda/strumenti/fotografa.swift PAGINA.html USCITA.png LARGHEZZA [ALTEZZA] [scuro] [pixel]
//
//   LARGHEZZA e ALTEZZA sono in punti CSS. Senza ALTEZZA (o con 0) si fotografa la pagina intera.
//   «scuro» chiede alla pagina il tema scuro. «pixel» scrive un'immagine di LARGHEZZA×ALTEZZA pixel esatti,
//   senza trasparenza (per lo Store); altrimenti la densità è quella dello schermo, di solito doppia.
//
// Tutto il sito:
//   swift Support/Scheda/strumenti/fotografa.swift giro CARTELLA_DEL_SITO CARTELLA_DI_USCITA [LARGHEZZE]
//
//   Fotografa ogni .html della cartella alle larghezze date (di fabbrica 375,430,1280), in chiaro e in scuro,
//   e scrive JPEG a pezzi, comodi da guardare. Per ogni pagina dice anche se qualcosa esce dai bordi
//   (scritte tagliate, scorrimento orizzontale) e se ci sono immagini che non si caricano.
//   Esce con 1 se trova qualcosa.
//
// Le tavole per l'App Store:
//   swift Support/Scheda/strumenti/fotografa.swift tavole PAGINA.html CARTELLA_DI_USCITA LARGHEZZA ALTEZZA
//
//   La pagina contiene una <section class="tavola"> per schermata. Ognuna esce come PNG di LARGHEZZA×ALTEZZA
//   pixel esatti, senza trasparenza: 01.png, 02.png… Le misure che Apple accetta stanno in schermate.md.
//   Qui la pagina può leggere tutta la cartella del progetto, perché le immagini stanno in .build/giri.
//
// La pagina può leggere la sua cartella e quella che la contiene (fogli di stile, immagini).

import AppKit
import WebKit

struct Lavoro {
    var page: URL
    var root: URL
    var width: Double
    var height: Double = 0
    var dark = false
    var exact = false
    var output: URL
    var pieces = false
    var slides = false
}

let misura = """
await document.fonts.ready;
await Promise.all(Array.from(document.images).map(i => { i.loading = 'eager'; return i.decode().catch(() => 0); }));
const w = document.documentElement.clientWidth;
const fuori = [];
for (const e of document.querySelectorAll('body *')) {
  if (e.closest('.striscia ol') || e.classList.contains('salta')) continue;
  const r = e.getBoundingClientRect();
  if (r.width === 0 || r.height === 0) continue;
  if (r.right > w + 0.5 || r.left < -0.5) fuori.push(e.tagName.toLowerCase() + (e.className ? '.' + e.className : '') + ' fino a ' + Math.round(r.right) + ' su ' + w);
}
const rotte = Array.from(document.images).filter(i => !i.naturalWidth).map(i => i.getAttribute('src'));
return { alto: document.documentElement.scrollHeight, largo: document.documentElement.scrollWidth, vista: w, fuori: fuori.slice(0, 6), rotte: rotte };
"""

final class Fotografo: NSObject, WKNavigationDelegate {
    var lavori: [Lavoro]
    var indice = 0
    var guasti = 0
    let web: WKWebView
    let window: NSWindow

    init(_ lavori: [Lavoro]) {
        self.lavori = lavori
        web = WKWebView(frame: NSRect(x: 0, y: 0, width: 400, height: 900), configuration: WKWebViewConfiguration())
        window = NSWindow(contentRect: NSRect(x: -20000, y: -20000, width: 400, height: 900),
                          styleMask: [.borderless], backing: .buffered, defer: false)
        super.init()
        window.contentView = web
        web.navigationDelegate = self
        avanti()
    }

    var lavoro: Lavoro { lavori[indice] }

    func avanti() {
        guard indice < lavori.count else { exit(guasti == 0 ? 0 : 1) }
        let l = lavoro
        window.appearance = NSAppearance(named: l.dark ? .darkAqua : .aqua)
        web.appearance = window.appearance
        let size = NSSize(width: l.width, height: l.height > 0 ? l.height : 900)
        window.setContentSize(size)
        web.frame = NSRect(origin: .zero, size: size)
        web.loadFileURL(l.page, allowingReadAccessTo: l.root)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if lavoro.slides { preparaTavole(); return }
        webView.callAsyncJavaScript(misura, arguments: [:], in: nil, in: .page) { result in
            let l = self.lavoro
            var height = l.height
            if case .success(let value) = result, let d = value as? [String: Any] {
                if height <= 0, let h = d["alto"] as? NSNumber { height = h.doubleValue }
                if l.pieces {
                    let largo = (d["largo"] as? NSNumber)?.intValue ?? 0
                    let vista = (d["vista"] as? NSNumber)?.intValue ?? 0
                    let fuori = d["fuori"] as? [String] ?? []
                    let rotte = d["rotte"] as? [String] ?? []
                    if largo > vista { print("  ! scorre in orizzontale: \(largo) su \(vista)"); self.guasti += 1 }
                    for f in fuori { print("  ! esce dai bordi: \(f)"); self.guasti += 1 }
                    for r in rotte { print("  ! immagine che non si carica: \(r)"); self.guasti += 1 }
                }
            }
            if height <= 0 { height = 900 }
            self.window.setContentSize(NSSize(width: l.width, height: height))
            webView.frame = NSRect(x: 0, y: 0, width: l.width, height: height)
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) { self.scatta(height) }
        }
    }

    func webView(_ webView: WKWebView, didFail navigation: WKNavigation!, withError error: Error) {
        print("non si carica \(lavoro.page.lastPathComponent): \(error.localizedDescription)")
        exit(1)
    }

    func webView(_ webView: WKWebView, didFailProvisionalNavigation navigation: WKNavigation!, withError error: Error) {
        print("non si carica \(lavoro.page.lastPathComponent): \(error.localizedDescription)")
        exit(1)
    }

    func scatta(_ height: Double) {
        let l = lavoro
        let config = WKSnapshotConfiguration()
        config.rect = CGRect(x: 0, y: 0, width: l.width, height: height)
        config.afterScreenUpdates = true
        web.takeSnapshot(with: config) { image, error in
            guard let image, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
                print("niente immagine: \(error?.localizedDescription ?? "?")")
                exit(1)
            }
            if l.pieces { self.scriviPezzi(cg, l) } else { self.scriviIntera(cg, l, height) }
            self.indice += 1
            self.avanti()
        }
    }

    // MARK: Tavole

    func preparaTavole() {
        let l = lavoro
        let script = """
        document.documentElement.style.setProperty('--alto', alto + 'px');
        await document.fonts.ready;
        await Promise.all(Array.from(document.images).map(i => i.decode().catch(() => 0)));
        return { tavole: document.querySelectorAll('.tavola').length,
                 rotte: Array.from(document.images).filter(i => !i.naturalWidth).map(i => i.getAttribute('src')) };
        """
        web.callAsyncJavaScript(script, arguments: ["alto": l.height], in: nil, in: .page) { result in
            guard case .success(let value) = result, let d = value as? [String: Any],
                  let n = (d["tavole"] as? NSNumber)?.intValue, n > 0 else {
                print("nella pagina non ci sono tavole")
                exit(1)
            }
            let rotte = d["rotte"] as? [String] ?? []
            for r in rotte { print("  ! manca l'immagine: \(r)") }
            if !rotte.isEmpty {
                print("niente tavole finché mancano le immagini: fai prima il giro, vedi schermate.md")
                exit(1)
            }
            self.tavola(0, di: n)
        }
    }

    func tavola(_ i: Int, di n: Int) {
        guard i < n else { exit(0) }
        let l = lavoro
        // Con molte tavole WebKit butta via le immagini già decodificate di quelle fuori vista: arrivati su una tavola
        // la sua immagine si decodifica di nuovo e si aspetta che sia disegnata, altrimenti il telefono esce nero.
        let script = """
        window.scrollTo(0, y);
        const img = document.querySelectorAll('.tavola')[i].querySelector('img');
        if (img) { img.decoding = 'sync'; await img.decode().catch(() => 0); }
        """
        web.callAsyncJavaScript(script, arguments: ["y": Double(i) * l.height, "i": i], in: nil, in: .page) { _ in
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) {
                let config = WKSnapshotConfiguration()
                config.rect = CGRect(x: 0, y: 0, width: l.width, height: l.height)
                config.afterScreenUpdates = true
                self.web.takeSnapshot(with: config) { image, error in
                    guard let image, let cg = image.cgImage(forProposedRect: nil, context: nil, hints: nil),
                          let rep = self.ridisegna(cg, Int(l.width), Int(l.height)),
                          let png = rep.representation(using: .png, properties: [:]) else {
                        print("niente immagine: \(error?.localizedDescription ?? "?")")
                        exit(1)
                    }
                    let name = String(format: "%02d.png", i + 1)
                    do {
                        try png.write(to: l.output.appendingPathComponent(name))
                        print("\(name) \(rep.pixelsWide)×\(rep.pixelsHigh)")
                    } catch {
                        print("non si scrive: \(error.localizedDescription)")
                        exit(1)
                    }
                    self.tavola(i + 1, di: n)
                }
            }
        }
    }

    /// Ridisegna su un fondo pieno, senza trasparenza, alla misura chiesta.
    func ridisegna(_ cg: CGImage, _ wide: Int, _ high: Int) -> NSBitmapImageRep? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: wide, pixelsHigh: high, bitsPerSample: 8,
                                         samplesPerPixel: 3, hasAlpha: false, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 32),
              let ctx = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        ctx.imageInterpolation = .high
        ctx.cgContext.draw(cg, in: CGRect(x: 0, y: 0, width: wide, height: high))
        ctx.flushGraphics()
        return rep
    }

    func scriviIntera(_ cg: CGImage, _ l: Lavoro, _ height: Double) {
        var rep = NSBitmapImageRep(cgImage: cg)
        if l.exact, let small = ridisegna(cg, Int(l.width), Int(height)) { rep = small }
        guard let png = rep.representation(using: .png, properties: [:]) else { print("niente PNG"); exit(1) }
        do {
            try png.write(to: l.output)
            print("\(l.output.lastPathComponent) \(rep.pixelsWide)×\(rep.pixelsHigh)")
        } catch {
            print("non si scrive: \(error.localizedDescription)")
            exit(1)
        }
    }

    func scriviPezzi(_ cg: CGImage, _ l: Lavoro) {
        // i telefoni restano a densità doppia, le pagine larghe si riducono alla larghezza in punti
        let scale = l.width > 600 ? Double(cg.width) / l.width : 1
        let tall = Int((l.width > 600 ? 1500 : 2800) * scale)
        var top = 0
        var n = 1
        let stem = l.output.deletingPathExtension().lastPathComponent
        while top < cg.height {
            let h = min(tall, cg.height - top)
            guard let piece = cg.cropping(to: CGRect(x: 0, y: top, width: cg.width, height: h)),
                  let rep = ridisegna(piece, Int(Double(cg.width) / scale), Int(Double(h) / scale)),
                  let jpeg = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.82]) else { break }
            let url = l.output.deletingLastPathComponent().appendingPathComponent("\(stem)-\(n).jpg")
            try? jpeg.write(to: url)
            top += h
            n += 1
        }
        print("\(stem): \(n - 1) pezzi, \(cg.width)×\(cg.height)")
    }
}

func uso() -> Never {
    print("uso: fotografa.swift PAGINA.html USCITA.png LARGHEZZA [ALTEZZA] [scuro] [pixel]")
    print("     fotografa.swift giro CARTELLA_DEL_SITO CARTELLA_DI_USCITA [LARGHEZZE, es. 375,430,1280]")
    print("     fotografa.swift tavole PAGINA.html CARTELLA_DI_USCITA LARGHEZZA ALTEZZA")
    exit(2)
}

let args = CommandLine.arguments
var lavori: [Lavoro] = []

if args.count >= 4, args[1] == "giro" {
    let site = URL(fileURLWithPath: args[2]).standardizedFileURL
    let out = URL(fileURLWithPath: args[3]).standardizedFileURL
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    let widths = (args.count > 4 ? args[4] : "375,430,1280").split(separator: ",").compactMap { Double($0) }
    var pages: [URL] = []
    if let walker = FileManager.default.enumerator(at: site, includingPropertiesForKeys: nil) {
        // 404.html usa percorsi che partono dalla radice del sito (la servono a qualunque profondità):
        // dal disco non trova il suo foglio di stile, quindi si controlla con il sito servito, non qui.
        for case let url as URL in walker where url.pathExtension == "html" && url.lastPathComponent != "404.html" {
            pages.append(url.standardizedFileURL)
        }
    }
    pages.sort { $0.path < $1.path }
    for page in pages {
        let name = page.path.dropFirst(site.path.count + 1).replacingOccurrences(of: "/", with: "_").replacingOccurrences(of: ".html", with: "")
        for width in widths {
            for dark in [false, true] {
                let file = "\(name)-\(Int(width))-\(dark ? "scuro" : "chiaro").jpg"
                lavori.append(Lavoro(page: page, root: site, width: width, dark: dark, output: out.appendingPathComponent(file), pieces: true))
            }
        }
    }
    if lavori.isEmpty { print("nessuna pagina in \(site.path)"); exit(1) }
} else if args.count >= 6, args[1] == "tavole", let width = Double(args[4]), let height = Double(args[5]), width > 0, height > 0 {
    let page = URL(fileURLWithPath: args[2]).standardizedFileURL
    let out = URL(fileURLWithPath: args[3]).standardizedFileURL
    try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
    // la radice è la cartella del progetto: si sale finché si trova Package.swift
    var root = page.deletingLastPathComponent()
    var up = root
    for _ in 0..<6 {
        if FileManager.default.fileExists(atPath: up.appendingPathComponent("Package.swift").path) { root = up; break }
        up = up.deletingLastPathComponent()
    }
    lavori = [Lavoro(page: page, root: root, width: width, height: height, output: out, slides: true)]
} else if args.count >= 4, let width = Double(args[3]), width > 0 {
    let page = URL(fileURLWithPath: args[1]).standardizedFileURL
    lavori = [Lavoro(page: page, root: page.deletingLastPathComponent().deletingLastPathComponent(), width: width,
                     height: args.count > 4 ? (Double(args[4]) ?? 0) : 0,
                     dark: args.contains("scuro"), exact: args.contains("pixel"),
                     output: URL(fileURLWithPath: args[2]))]
} else {
    uso()
}

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let fotografo = Fotografo(lavori)
DispatchQueue.main.asyncAfter(deadline: .now() + 60.0 + 30.0 * Double(lavori.count)) { print("tempo scaduto"); exit(1) }
app.run()
