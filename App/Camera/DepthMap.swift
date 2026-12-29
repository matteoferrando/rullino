import AVFoundation
import CoreGraphics
import ImageIO

/// Le distanze misurate dal telefono al momento dello scatto, raddrizzate come la fotografia.
/// I valori sono disparità: l'inverso della distanza in metri (0 = infinito, 2 = mezzo metro).
struct DepthMap {
    var width: Int
    var height: Int
    /// Riga per riga dall'alto, come la fotografia verticale.
    var values: [Float]
    /// Il punto su cui chi fotografa ha messo a fuoco (0…1 nella mappa, origine in alto a sinistra), se ne ha toccato uno.
    var chosen: CGPoint?

    init(width: Int, height: Int, values: [Float], chosen: CGPoint? = nil) {
        self.width = width
        self.height = height
        self.values = values
        self.chosen = chosen
    }

    /// Dalla fotografia appena scattata.
    init?(photo: AVCapturePhoto, chosen: CGPoint?) {
        guard var data = photo.depthData else { return nil }
        // servono metri veri: la profondità «relativa» delle fotocamere doppie non lo è
        guard data.depthDataAccuracy == .absolute else { return nil }
        if data.depthDataType != kCVPixelFormatType_DisparityFloat32 {
            data = data.converting(toDepthDataType: kCVPixelFormatType_DisparityFloat32)
        }
        // la mappa nasce orizzontale come il sensore: si gira come la fotografia
        if let raw = photo.metadata[kCGImagePropertyOrientation as String] as? UInt32,
           let orientation = CGImagePropertyOrientation(rawValue: raw), orientation != .up {
            data = data.applyingExifOrientation(orientation)
        }
        let buffer = data.depthDataMap
        guard CVPixelBufferGetPixelFormatType(buffer) == kCVPixelFormatType_DisparityFloat32 else { return nil }
        CVPixelBufferLockBaseAddress(buffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(buffer, .readOnly) }
        let w = CVPixelBufferGetWidth(buffer), h = CVPixelBufferGetHeight(buffer)
        guard w >= 8, h >= 8, let base = CVPixelBufferGetBaseAddress(buffer) else { return nil }
        let stride = CVPixelBufferGetBytesPerRow(buffer)
        var out = [Float](repeating: 0, count: w * h)
        var good = 0
        for y in 0..<h {
            let row = base.advanced(by: y * stride).assumingMemoryBound(to: Float32.self)
            for x in 0..<w {
                let v = row[x]
                // dove il sensore non ha visto niente si considera lontano
                if v.isFinite, v > 0 {
                    out[y * w + x] = min(v, 20)
                    good += 1
                }
            }
        }
        // una mappa quasi vuota non serve a niente
        guard good * 4 > w * h else { return nil }
        self.init(width: w, height: h, values: out, chosen: chosen)
    }

    /// La parte della mappa che corrisponde a un ritaglio della fotografia (0…1, origine in alto a sinistra).
    func cropped(to r: CGRect) -> DepthMap? {
        let x0 = max(0, min(width - 1, Int((Double(r.minX) * Double(width)).rounded(.down))))
        let y0 = max(0, min(height - 1, Int((Double(r.minY) * Double(height)).rounded(.down))))
        let x1 = max(x0 + 1, min(width, Int((Double(r.maxX) * Double(width)).rounded(.up))))
        let y1 = max(y0 + 1, min(height, Int((Double(r.maxY) * Double(height)).rounded(.up))))
        let w = x1 - x0, h = y1 - y0
        guard w >= 8, h >= 8 else { return nil }
        var out = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w { out[y * w + x] = values[(y0 + y) * width + x0 + x] }
        }
        var point: CGPoint?
        if let c = chosen, r.width > 0, r.height > 0 {
            let p = CGPoint(x: (c.x - r.minX) / r.width, y: (c.y - r.minY) / r.height)
            // un punto di fuoco finito fuori dal fotogramma non dice più niente
            if p.x >= 0, p.x <= 1, p.y >= 0, p.y <= 1 { point = p }
        }
        return DepthMap(width: w, height: h, values: out, chosen: point)
    }

    subscript(x: Double, y: Double) -> Float {
        let px = max(0, min(width - 1, Int(x * Double(width))))
        let py = max(0, min(height - 1, Int(y * Double(height))))
        return values[py * width + px]
    }

    /// La disparità tipica attorno a un punto: la mediana di una finestra, che non si lascia ingannare da un bordo.
    func median(around p: CGPoint, half: Double) -> Float? {
        let x0 = max(0, Int(((Double(p.x) - half) * Double(width)).rounded(.down)))
        let x1 = min(width, Int(((Double(p.x) + half) * Double(width)).rounded(.up)))
        let y0 = max(0, Int(((Double(p.y) - half) * Double(height)).rounded(.down)))
        let y1 = min(height, Int(((Double(p.y) + half) * Double(height)).rounded(.up)))
        guard x1 > x0, y1 > y0 else { return nil }
        var window: [Float] = []
        window.reserveCapacity((x1 - x0) * (y1 - y0))
        for y in y0..<y1 {
            for x in x0..<x1 { window.append(values[y * width + x]) }
        }
        return Self.median(window)
    }

    static func median(_ v: [Float]) -> Float? {
        guard !v.isEmpty else { return nil }
        let s = v.sorted()
        return s[s.count / 2]
    }

    #if DEBUG
    /// Una scena finta per le prove sul Mac: un soggetto a un metro e mezzo al centro, il terreno che gli viene
    /// incontro in basso, il fondo a dodici metri.
    static func demo() -> DepthMap {
        let w = 96, h = 128
        var out = [Float](repeating: 0, count: w * h)
        for y in 0..<h {
            for x in 0..<w {
                let u = (Double(x) + 0.5) / Double(w), v = (Double(y) + 0.5) / Double(h)
                var metres = 12.0
                // il terreno: dai piedi del soggetto fin sotto l'obiettivo
                if v > 0.72 { metres = 1.5 - (v - 0.72) / 0.28 * 0.9 }
                let dx = (u - 0.5) / 0.26, dy = (v - 0.47) / 0.27
                if dx * dx + dy * dy < 1 { metres = 1.5 }
                out[y * w + x] = Float(1 / metres)
            }
        }
        return DepthMap(width: w, height: h, values: out)
    }
    #endif
}
