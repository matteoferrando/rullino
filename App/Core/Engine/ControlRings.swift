import Foundation

/// Una ghiera della macchina portata sul Controllo fotocamera dell'iPhone: gli stessi valori incisi,
/// nello stesso ordine, con la tacca su cui sta.
public struct ControlRing: Equatable, Sendable {
    public enum Kind: String, CaseIterable, Sendable {
        case aperture, shutter, compensation, focal, focus

        /// Come la si chiama nel diario.
        public var name: String {
            switch self {
            case .aperture: return "diaframma"
            case .shutter: return "tempi"
            case .compensation: return "correzione"
            case .focal: return "focale"
            case .focus: return "distanza"
            }
        }
    }

    public let kind: Kind
    /// Il nome che il telefono mostra accanto al tasto, già nella lingua di chi usa l'app.
    public let title: String
    /// Il simbolo di sistema che la rappresenta.
    public let symbol: String
    /// I valori, come sulla ghiera a schermo.
    public let values: [Double]
    /// Come si leggono.
    public let labels: [String]
    /// La tacca su cui sta.
    public var selected: Int

    public init(kind: Kind, title: String, symbol: String, values: [Double], labels: [String], selected: Int) {
        self.kind = kind
        self.title = title
        self.symbol = symbol
        self.values = values
        self.labels = labels
        self.selected = selected
    }

    /// È la stessa ghiera con le stesse incisioni: la tacca può essere un'altra.
    public func sameDial(as other: ControlRing) -> Bool {
        kind == other.kind && title == other.title && symbol == other.symbol && values == other.values && labels == other.labels
    }
}

public enum ControlRings {
    /// Le correzioni dell'esposizione, a mezzi stop.
    public static let compensations: [Double] = [-2, -1.5, -1, -0.5, 0, 0.5, 1, 1.5, 2]

    /// Una correzione come sta incisa: «+1½», «−½», «0».
    public static func label(compensation v: Double) -> String {
        if v == 0 { return "0" }
        let whole = Int(abs(v)), half = abs(v) - Double(whole) > 0.1
        return (v > 0 ? "+" : "−") + (whole > 0 ? "\(whole)" : "") + (half ? "½" : "")
    }

    /// La tacca di una ghiera più vicina a un valore: a stop per diaframmi e tempi, a diottrie per le distanze.
    public static func index(of value: Double, in values: [Double], kind: ControlRing.Kind) -> Int {
        if let exact = values.firstIndex(of: value) { return exact }
        func gap(_ a: Double) -> Double {
            switch kind {
            case .aperture, .shutter:
                return a > 0 && value > 0 ? abs(log2(a / value)) : abs(a - value)
            case .focus:
                return abs(ManualFocus.diopters(a) - ManualFocus.diopters(value))
            case .compensation, .focal:
                return abs(a - value)
            }
        }
        return values.indices.min { gap(values[$0]) < gap(values[$1]) } ?? 0
    }
}

/// Tiene il conto di chi ha mosso per ultimo ogni ghiera, il dito sul Controllo fotocamera o l'app:
/// così l'app non riporta indietro una ghiera che il dito sta ancora girando.
public struct ControlLedger: Sendable {
    /// Le tacche scelte col tasto di cui l'app non ha ancora dato conto, in ordine.
    private var pending: [ControlRing.Kind: [Int]] = [:]

    public init() {}

    /// Il dito ha portato una ghiera su una tacca: l'app deve ancora saperlo.
    public mutating func moved(_ kind: ControlRing.Kind, to index: Int) {
        pending[kind, default: []].append(index)
    }

    /// L'app ha ricevuto quella mossa e ha fatto quello che poteva. Le mosse precedenti, superate, si dimenticano.
    public mutating func answered(_ kind: ControlRing.Kind, index: Int) {
        guard var list = pending[kind], let i = list.firstIndex(of: index) else { return }
        list.removeFirst(i + 1)
        pending[kind] = list
    }

    /// Il dito ha mosse ancora in viaggio su questa ghiera.
    public func isBusy(_ kind: ControlRing.Kind) -> Bool { !(pending[kind] ?? []).isEmpty }

    /// La tacca da scrivere sul tasto perché mostri quella dell'app.
    /// Niente se è già lì, o se il dito ha mosse di cui l'app non ha ancora dato conto.
    public func correction(_ kind: ControlRing.Kind, wanted: Int, shown: Int) -> Int? {
        guard !isBusy(kind), wanted != shown else { return nil }
        return wanted
    }

    /// Le ghiere sono state rifatte: quello che era in viaggio non conta più.
    public mutating func forget() { pending = [:] }
}
