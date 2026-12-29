import SwiftUI

/// L'app è scritta in italiano. Per chi ha il telefono in un'altra lingua, ogni scritta passa di qui
/// e viene resa in inglese con la tavola `en.json` (chiave = la frase italiana).
enum Lingua {
    /// Si parla inglese con chiunque non abbia l'italiano come prima lingua.
    static let english: Bool = {
        #if DEBUG
        if let forced = ProcessInfo.processInfo.environment["RULLINO_LANG"] { return forced != "it" }
        #endif
        return !(Locale.preferredLanguages.first ?? "it").lowercased().hasPrefix("it")
    }()

    /// Date e ore si scrivono nella lingua dell'app, non in quella del telefono: un telefono in tedesco vede l'app
    /// in inglese, e deve leggere «29 Dec», non «29. Dez.». Gli usi del paese (24 ore, ordine del giorno) restano i suoi.
    static let locale: Locale = {
        let code = english ? "en" : "it"
        let own = Locale.current
        if own.language.languageCode?.identifier == code { return own }
        return Locale(identifier: code + "_" + (own.region?.identifier ?? (english ? "US" : "IT")))
    }()

    private static let table: [String: String] = {
        guard let url = Bundle.main.url(forResource: "en", withExtension: "json"), let data = try? Data(contentsOf: url),
              let t = try? JSONDecoder().decode([String: String].self, from: data) else { return [:] }
        return t
    }()

    /// Le frasi con un segnaposto (`%@`), pronte da riconoscere in una scritta già composta.
    private static let patterns: [(regex: NSRegularExpression, english: String)] = {
        var out: [(NSRegularExpression, String, Int)] = []
        for (key, value) in table where key.contains("%@") {
            let pieces = key.components(separatedBy: "%@")
            // una frase fatta quasi solo di segnaposto riconoscerebbe qualunque cosa
            let fixed = pieces.joined().filter(\.isLetter).count
            guard fixed >= 3 else { continue }
            let body = pieces.map { NSRegularExpression.escapedPattern(for: $0) }.joined(separator: "(.+?)")
            guard let regex = try? NSRegularExpression(pattern: "^" + body + "$", options: [.dotMatchesLineSeparators]) else { continue }
            out.append((regex, value, fixed))
        }
        // prima le frasi con più testo fisso: sono le più precise
        return out.sorted { $0.2 > $1.2 }.map { ($0.0, $0.1) }
    }()

    /// Le stesse chiavi in minuscolo: per le targhette scritte tutte in maiuscolo.
    private static let lower: [String: String] = {
        var out: [String: String] = [:]
        for (k, v) in table where !k.contains("%@") { out[k.lowercased()] = v }
        return out
    }()

    /// Pezzi italiani rimasti dentro i nomi del catalogo («Kodak 30mm f/10 (plastica)»).
    private static let fragments: [(String, String)] = [
        ("menisco di plastica", "plastic meniscus"), ("4 lenti in vetro", "4 glass elements"), ("plastica", "plastic"),
        ("policarbonato", "polycarbonate"), ("ottone", "brass"), ("Obiettivo da ritratto", "Portrait lens"),
        ("usa e getta", "disposable"), ("a telemetro", "rangefinder"), ("a vite", "screw"), ("vite", "screw"), ("biottica", "TLR"),
        ("Piastra grande formato", "Large-format board"),
    ]

    /// Un nome proprio del catalogo: resta com'è, salvo le parole italiane che ha dentro.
    static func name(_ s: String) -> String {
        guard english else { return s }
        var out = s
        for (it, en) in fragments where out.contains(it) { out = out.replacingOccurrences(of: it, with: en) }
        return decimal(out)
    }

    private static let degrees = try! NSRegularExpression(pattern: " a (?=\\d+(?:[.,]\\d+)? °C)")

    private static let lock = NSLock()
    private static var cache: [String: String] = [:]
    private static let comma = try! NSRegularExpression(pattern: "(?<=\\d),(?=\\d)")

    static func translate(_ s: String) -> String {
        guard english, !s.isEmpty else { return s }
        lock.lock()
        if let hit = cache[s] { lock.unlock(); return hit }
        lock.unlock()
        var out = decimal(resolve(s, depth: 0))
        // «7 min 30 s a 20 °C»
        if out.contains("°C") { out = degrees.stringByReplacingMatches(in: out, range: NSRange(out.startIndex..., in: out), withTemplate: " at ") }
        lock.lock()
        #if DEBUG
        if out == s, s.filter(\.isLetter).count >= 4 { missing.insert(s) }
        #endif
        if cache.count > 6000 { cache.removeAll() }
        cache[s] = out
        lock.unlock()
        return out
    }

    #if DEBUG
    /// Nelle prove: le scritte passate di qui e rimaste com'erano. Si rileggono per trovare quelle ancora in italiano.
    private(set) static var missing = Set<String>()
    #endif

    /// In inglese i decimali vogliono il punto: f/1.4, non f/1,4.
    private static func decimal(_ s: String) -> String {
        comma.stringByReplacingMatches(in: s, range: NSRange(s.startIndex..., in: s), withTemplate: ".")
    }

    private static func exact(_ s: String) -> String? {
        if let t = table[s] { return t }
        // spazi ai bordi: si traduce il nocciolo e si rimettono
        let core = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if core != s, !core.isEmpty, let t = exact(core) { return s.replacingOccurrences(of: core, with: t) }
        // una scritta tutta maiuscola di cui si conosce la forma normale
        if s == s.uppercased(), s != s.lowercased() {
            let low = s.lowercased()
            if let t = table[low] ?? table[low.prefix(1).uppercased() + low.dropFirst()] ?? lower[low] { return t.uppercased() }
        } else if let t = table[s.uppercased()], s.count > 2 {
            // …o il contrario: si conosce solo la targhetta maiuscola
            return s == s.lowercased() ? t.lowercased() : t.prefix(1) + t.dropFirst().lowercased()
        }
        return nil
    }

    private static func resolve(_ s: String, depth: Int) -> String {
        if let t = exact(s) { return t }
        guard depth < 3, s.contains(where: \.isLetter) else { return s }
        // più righe, o più voci separate dal punto mediano: una per volta
        for separator in ["\n", " · ", " — "] where s.contains(separator) {
            let parts = s.components(separatedBy: separator)
            let done = parts.map { resolve($0, depth: depth + 1) }
            if done != parts { return done.joined(separator: separator) }
        }
        let range = NSRange(s.startIndex..., in: s)
        for p in patterns {
            guard let m = p.regex.firstMatch(in: s, range: range) else { continue }
            var out = p.english
            for i in 1..<m.numberOfRanges {
                guard let r = Range(m.range(at: i), in: s), let slot = out.range(of: "%@") else { break }
                out.replaceSubrange(slot, with: resolve(String(s[r]), depth: depth + 1))
            }
            return out
        }
        return s
    }
}

/// Una frase dell'app nella lingua di chi la usa. Gli argomenti prendono il posto dei `%@`.
func tr(_ s: String, _ args: CVarArg...) -> String {
    let base = args.isEmpty ? s : String(format: s, arguments: args)
    guard Lingua.english else { return base }
    if !args.isEmpty, let t = Lingua.translateKey(s) {
        return Lingua.translate(String(format: t, arguments: args))
    }
    return Lingua.translate(base)
}

extension Lingua {
    /// La traduzione di una frase col segnaposto ancora dentro.
    static func translateKey(_ key: String) -> String? { english ? table[key] : nil }
}

// MARK: - Le scritte dell'interfaccia passano tutte dalla tavola

extension Text {
    /// Ogni `Text("…")` dell'app: la frase italiana fa da chiave.
    init(_ content: String) { self.init(verbatim: Lingua.translate(content)) }
}

extension Button where Label == Text {
    init(_ title: String, action: @escaping () -> Void) {
        self.init(action: action) { Text(verbatim: Lingua.translate(title)) }
    }

    init(_ title: String, role: ButtonRole?, action: @escaping () -> Void) {
        self.init(role: role, action: action) { Text(verbatim: Lingua.translate(title)) }
    }
}

extension View {
    func accessibilityLabel(_ label: String) -> some View { accessibilityLabel(Text(verbatim: Lingua.translate(label))) }
    func accessibilityValue(_ value: String) -> some View { accessibilityValue(Text(verbatim: Lingua.translate(value))) }
    func accessibilityHint(_ hint: String) -> some View { accessibilityHint(Text(verbatim: Lingua.translate(hint))) }

    func confirmationDialog<A: View, M: View>(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic,
                                              @ViewBuilder actions: () -> A, @ViewBuilder message: () -> M) -> some View {
        confirmationDialog(Text(verbatim: Lingua.translate(title)), isPresented: isPresented, titleVisibility: titleVisibility,
                           actions: actions, message: message)
    }

    func confirmationDialog<A: View>(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic,
                                     @ViewBuilder actions: () -> A) -> some View {
        confirmationDialog(Text(verbatim: Lingua.translate(title)), isPresented: isPresented, titleVisibility: titleVisibility,
                           actions: actions)
    }
}

extension View {
    func confirmationDialog<A: View, M: View, T>(_ title: String, isPresented: Binding<Bool>, titleVisibility: Visibility = .automatic,
                                                 presenting data: T?, @ViewBuilder actions: (T) -> A,
                                                 @ViewBuilder message: (T) -> M) -> some View {
        confirmationDialog(Text(verbatim: Lingua.translate(title)), isPresented: isPresented, titleVisibility: titleVisibility,
                           presenting: data, actions: actions, message: message)
    }
}
