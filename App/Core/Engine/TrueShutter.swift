import Foundation

/// I tempi veri. Di suo il telefono sceglie da solo per quanto tempo esporre, e il tempo scelto sulla ghiera vale solo
/// per l'esposizione della pellicola. Con i tempi veri il telefono espone davvero per quel tempo: a 1/15 chi cammina
/// viene mosso, a 1/1000 resta fermo. La luce che manca o che avanza la pareggia la sensibilità del sensore,
/// così la fotografia arriva al laboratorio esposta come prima.
public enum TrueShutter {
    public struct Plan: Equatable {
        /// Per quanto tempo espone il telefono, in secondi.
        public var duration: Double
        /// La sensibilità che pareggia quel tempo.
        public var iso: Double
        /// Di quanti stop la fotografia arriva più scura del dovuto, perché la sensibilità non bastava (mai negativo).
        /// Li recupera il laboratorio.
        public var lift: Double
        /// Il tempo non è quello chiesto: il telefono non poteva.
        public var bent: Bool
    }

    /// Oltre questi stop di luce mancante non si recupera più niente di buono: si allunga il tempo.
    public static let reach = 2.0

    /// - Parameters:
    ///   - wanted: il tempo scelto sulla ghiera, in secondi.
    ///   - nowDuration, nowISO: come sta esponendo adesso l'automatismo del telefono.
    ///   - offset: di quanti stop l'automatismo è ancora lontano dal suo obiettivo (+ = sta esponendo troppo).
    ///   - minDuration…maxISO: i limiti di questo obiettivo.
    /// - Returns: nil se i numeri del telefono non hanno senso, e allora si scatta come sempre.
    public static func plan(wanted: Double, nowDuration: Double, nowISO: Double, offset: Double,
                            minDuration: Double, maxDuration: Double, minISO: Double, maxISO: Double) -> Plan? {
        let all = [wanted, nowDuration, nowISO, minDuration, maxDuration, minISO, maxISO]
        guard all.allSatisfy({ $0.isFinite && $0 > 0 }), minDuration <= maxDuration, minISO <= maxISO else { return nil }
        // la luce che il telefono vuole raccogliere: tempo per sensibilità, corretta di quanto gli manca per arrivarci
        let off = offset.isFinite ? min(max(offset, -3), 3) : 0
        let target = nowDuration * nowISO * pow(2, -off)
        func fit(_ t: Double) -> Double { min(max(t, minDuration), maxDuration) }

        var t = fit(wanted)
        var iso = target / t
        if iso < minISO {
            // troppa luce per un tempo così lungo: la fotografia brucerebbe, e il bruciato non torna. Si accorcia il tempo.
            iso = minISO
            t = fit(target / minISO)
        } else if iso > maxISO {
            // poca luce per un tempo così breve: fin dove si può la recupera il laboratorio, oltre si allunga il tempo
            iso = maxISO
            if log2(target / (t * maxISO)) > reach { t = fit(target / (maxISO * pow(2, reach))) }
        }
        let lift = max(0, log2(target / (t * iso)))
        return Plan(duration: t, iso: iso, lift: lift < 0.02 ? 0 : lift, bent: abs(log2(t / wanted)) > 0.05)
    }
}
