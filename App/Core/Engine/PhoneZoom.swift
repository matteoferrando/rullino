import Foundation

/// Far combaciare l'ottica scelta con lo zoom del telefono.
///
/// L'obiettivo fisico del telefono vede più dell'ottica simulata: invece di ritagliare dopo, si chiede alla
/// fotocamera di stringere il campo (lo stesso zoom dell'app Fotocamera) fino all'inquadratura del fotogramma,
/// con un filo di margine. Così il mirino è nitido, la luce e il fuoco si misurano su ciò che si inquadra e la
/// fotografia nasce dal sensore alla risoluzione migliore che quel campo permette.
///
/// Qui c'è solo l'aritmetica, senza fotocamera: si prova anche sul Mac.
public enum PhoneZoom {
    /// Margine attorno al fotogramma: sfocato e aberrazioni pescano appena fuori dall'inquadratura.
    public static let margin = 1.10
    /// Lato lungo di una stampa: oltre, i pixel in più non si vedono.
    public static let printLong = 3840.0
    /// Sotto questi pixel veri sul lato lungo del fotogramma, misurare le distanze costa troppa nitidezza.
    public static let depthFloor = 1900.0

    /// Che cosa sa fare con lo zoom una fotocamera del telefono.
    public struct Limits: Equatable, Sendable {
        public var min: Double
        public var max: Double
        /// Zoom a cui il sensore lavora a piena risoluzione senza ingrandire (2× sui sensori da 48 megapixel).
        public var natives: [Double]
        /// Lato lungo, in pixel, della fotografia più grande che sa dare.
        public var photoLong: Double
        public init(min: Double = 1, max: Double, natives: [Double] = [], photoLong: Double = 4032) {
            self.min = min; self.max = max; self.natives = natives; self.photoLong = photoLong
        }
    }

    /// I limiti dello zoom quando il telefono misura anche le distanze.
    public struct Depth: Equatable, Sendable {
        /// Intervalli di zoom in cui le distanze arrivano ancora. Vuoto = nessun limite dichiarato.
        public var ranges: [ClosedRange<Double>]
        /// Fuori dagli intervalli lo zoom è permesso (le distanze si sospendono) oppure è vietato.
        public var outside: Bool
        public init(ranges: [ClosedRange<Double>], outside: Bool) { self.ranges = ranges; self.outside = outside }
    }

    public enum DepthOutcome: Equatable, Sendable {
        /// Non si stavano misurando le distanze.
        case none
        /// Le distanze restano.
        case kept
        /// Lo zoom esce dagli intervalli: le distanze si sospendono finché non si torna dentro.
        case suspended
        /// Con le distanze verrebbe troppo poco dettaglio: meglio la fotocamera semplice.
        case leave
    }

    public struct Plan: Equatable, Sendable {
        public var zoom: Double
        public var depth: DepthOutcome
        /// Quanto resta da ritagliare dopo lo zoom (1 = il fotogramma riempie tutto il lato che comanda).
        public var residual: Double
    }

    /// Lo zoom a cui il fotogramma riempie esattamente il campo di un obiettivo del telefono (mai meno di 1).
    public static func fit(focal: Double, format: FilmFormat, moduleTan: Double) -> Double {
        let c = RecipeBuilder.crop(focal: focal, format: format, portrait: true,
                                   source: SourceInfo(width: 3, height: 4, tanHalfLong: moduleTan)).crop
        return Swift.max(1, 0.5 / Double(Swift.max(c.z, c.w)))
    }

    /// A quale zoom dell'app Fotocamera corrisponde l'ottica: 1 = l'obiettivo principale così com'è.
    /// Sotto 1 l'ottica vede più dell'obiettivo principale.
    public static func factor(focal: Double, format: FilmFormat, mainTan: Double) -> Double {
        let tanX = format.h / 2 / focal, tanY = format.w / 2 / focal
        return Swift.min(mainTan * 0.75 / tanX, mainTan / tanY)
    }

    /// «2×», «0,6×», «5,6×»: come lo scrive il telefono.
    public static func label(factor f: Double) -> String {
        let r = (f * 10).rounded() / 10
        let text = r >= 10 || r == r.rounded() ? String(format: "%.0f", r) : String(format: "%.1f", r)
        return text.replacingOccurrences(of: ".", with: ",") + "×"
    }

    static func free(fit: Double, limits: Limits) -> Double {
        var z = Swift.max(1, fit / margin)
        // un fattore nativo appena sotto il pieno riempimento vale più del margine esatto
        if let n = limits.natives.filter({ $0 <= fit / 1.03 && $0 >= fit / 1.16 }).max() { z = n }
        let low = Swift.max(1, limits.min)
        return Swift.min(Swift.max(z, low), Swift.max(low, limits.max))
    }

    /// Decide lo zoom da dare alla fotocamera.
    /// - Parameters:
    ///   - fit: lo zoom a cui il fotogramma riempirebbe tutto (vedi `fit(focal:format:moduleTan:)`).
    ///   - depth: i limiti con le distanze accese; nil se non si misurano.
    ///   - plainPhotoLong: lato lungo della fotografia più grande della stessa fotocamera senza le distanze.
    public static func plan(fit rawFit: Double, limits: Limits, depth: Depth? = nil, plainPhotoLong: Double? = nil) -> Plan {
        let fit = Swift.max(1, rawFit)
        let z = free(fit: fit, limits: limits)
        guard let depth else { return Plan(zoom: z, depth: .none, residual: fit / z) }
        if depth.ranges.isEmpty { return Plan(zoom: z, depth: .kept, residual: fit / z) }

        // dentro gli intervalli, il più vicino possibile (da sotto) allo zoom voluto
        let inside = depth.ranges.compactMap { $0.lowerBound <= z + 0.001 ? Swift.min(z, $0.upperBound) : nil }.max()
        if let inside {
            // con le distanze accese solo i fattori nativi non vengono ingranditi: i pixel veri si contano da lì
            let anchors = [1.0] + limits.natives + depth.ranges.map(\.lowerBound)
            let native = anchors.filter { a in a <= inside + 0.001 && depth.ranges.contains { $0.lowerBound <= a + 0.001 && a <= $0.upperBound + 0.001 } }.max()
                ?? inside
            let withDepth = Swift.min(limits.photoLong, limits.photoLong * native / fit)
            let plain = Swift.min(printLong, (plainPhotoLong ?? limits.photoLong) / fit)
            if withDepth >= Swift.min(depthFloor, plain * 0.8) {
                return Plan(zoom: inside, depth: .kept, residual: fit / inside)
            }
            if depth.outside { return Plan(zoom: z, depth: .suspended, residual: fit / z) }
            return Plan(zoom: inside, depth: .leave, residual: fit / inside)
        }
        if depth.outside { return Plan(zoom: z, depth: .suspended, residual: fit / z) }
        return Plan(zoom: Swift.max(1, limits.min), depth: .leave, residual: fit / Swift.max(1, limits.min))
    }

    /// Quale grandezza di fotografia chiedere: la più piccola che dà al fotogramma i pixel veri che servono.
    /// - Parameters:
    ///   - options: i lati lunghi disponibili, in pixel (per esempio 4032, 5712, 8064).
    ///   - zoom: lo zoom in atto sulla fotocamera.
    ///   - residual: quanto verrà ancora ritagliato il lato che comanda.
    public static func photoLong(options: [Double], zoom: Double, residual: Double, natives: [Double]) -> Double? {
        let sizes = options.sorted()
        guard let largest = sizes.last else { return nil }
        // la grandezza «normale»: quella da 12 megapixel, dove il sensore somma i pixel a gruppi
        let base = sizes.first { $0 >= 3800 } ?? largest
        let z = Swift.max(1, zoom)
        let onNative = natives.contains { $0 > 1.01 && z >= $0 - 0.02 }
        func real(_ size: Double) -> Double {
            if size <= base {
                // sotto il fattore nativo lo zoom ingrandisce i pixel sommati; da lì in su il sensore passa alla piena risoluzione
                return onNative ? Swift.min(size, largest / z) : size / z
            }
            return Swift.min(size, largest / z)
        }
        let best = sizes.map(real).max() ?? base
        let need = printLong * 1.15 * Swift.max(1, residual)
        let target = Swift.min(need * 0.85, best * 0.97)
        return sizes.first { $0 >= base && real($0) >= target } ?? largest
    }
}
