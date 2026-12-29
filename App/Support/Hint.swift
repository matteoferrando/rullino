import Foundation

/// I suggerimenti che si danno le prime volte e poi non più: un gesto che sullo schermo non si vede.
enum Hint {
    /// Vero le prime `times` volte che lo si chiede per quel suggerimento. Nelle prove automatiche non si suggerisce niente.
    static func due(_ key: String, times: Int) -> Bool {
        guard !LabDesk.muted else { return false }
        let name = "suggerimento." + key
        let said = UserDefaults.standard.integer(forKey: name)
        guard said < times else { return false }
        UserDefaults.standard.set(said + 1, forKey: name)
        return true
    }
}
