import Foundation

/// Il carattere di un otturatore: ogni famiglia di fotocamere fa il suo rumore.
public enum ShutterVoice: String, CaseIterable, Sendable {
    /// Reflex 35mm: lo specchio che sale, le tendine, lo specchio che torna giù.
    case slr
    /// Reflex medio formato: lo stesso, più grosso e più lento.
    case big
    /// Tendina di stoffa dei telemetri: uno schiocco smorzato.
    case cloth
    /// Otturatore centrale a lamelle: un ticchettio secco.
    case leaf
    /// Molla e lamella dentro un guscio di plastica.
    case toy
}

/// Gli altri rumori della meccanica.
public enum MechSound: String, CaseIterable, Sendable {
    /// Una tacca di una ghiera dell'ottica.
    case detent
    /// Lo scatto della ghiera dei modi.
    case dial
    /// Un dente del cricchetto, mentre la leva di carica gira.
    case ratchet
    /// Un dente della rotella di avanzamento.
    case wheel
    /// Fine corsa della leva: otturatore armato.
    case cock
    /// Una leva caricata tutta d'un fiato, quando la pellicola avanza da sé.
    case stroke
    /// Il pulsante di scatto bloccato.
    case refuse
    /// Lo châssis del grande formato che si sfila e si rimette.
    case sheet
    /// Il motorino che trascina la pellicola.
    case motor
    /// L'istantanea che esce tra i rulli.
    case eject
    /// Il lampo: il condensatore che si scarica nel tubo.
    case flashPop
    /// Il fischio del flash che si ricarica, sempre più acuto.
    case flashCharge
    /// Il ronzio dell'autoscatto meccanico, dieci secondi di scappamento.
    case timer
    /// L'otturatore che si apre e resta aperto (posa B, tempi lunghi).
    case open
    /// L'otturatore che si richiude.
    case close
    /// La manovella di riavvolgimento: la pellicola torna nel caricatore, e alla fine la coda si sfila dal rocchetto.
    case rewind
    /// Lo stesso, fatto dal motore.
    case rewindMotor
    /// Il dorso che si chiude.
    case back
    /// La tank capovolta: il bagno che passa da una parte all'altra.
    case slosh
    /// La matrice strappata dalla busta del laboratorio.
    case tear
}

/// I rumori della macchina, fabbricati con la matematica: schiocchi di rumore filtrato,
/// risonanze che si smorzano, file di denti che ingranano. Niente registrazioni.
public enum SoundSynth {
    public static let sampleRate: Double = 44_100

    public static func render(_ sound: MechSound) -> [Float] {
        switch sound {
        case .detent:
            var t = Tape(seconds: 0.035)
            t.click(at: 0.001, freq: 3800, q: 2.5, decay: 0.0018, gain: 1, seed: 11)
            t.thump(at: 0.001, freq: 900, decay: 0.004, gain: 0.10, bend: 0)
            return t.mastered(peak: 0.16)
        case .dial:
            var t = Tape(seconds: 0.09)
            t.click(at: 0.001, freq: 2600, q: 2, decay: 0.003, gain: 1, seed: 21)
            t.thump(at: 0.001, freq: 420, decay: 0.012, gain: 0.16, bend: 0.2)
            // la sfera della tacca che si assesta
            t.click(at: 0.014, freq: 3100, q: 2.5, decay: 0.002, gain: 0.35, seed: 22)
            return t.mastered(peak: 0.32)
        case .ratchet:
            var t = Tape(seconds: 0.035)
            t.click(at: 0.001, freq: 3000, q: 3, decay: 0.0025, gain: 1, seed: 31)
            t.thump(at: 0.001, freq: 1400, decay: 0.003, gain: 0.10, bend: 0)
            return t.mastered(peak: 0.22)
        case .wheel:
            var t = Tape(seconds: 0.03)
            t.click(at: 0.001, freq: 4500, q: 3, decay: 0.0015, gain: 1, seed: 41)
            t.thump(at: 0.001, freq: 2200, decay: 0.002, gain: 0.08, bend: 0)
            return t.mastered(peak: 0.18)
        case .cock:
            var t = Tape(seconds: 0.18)
            t.cock(at: 0.001)
            return t.mastered(peak: 0.5)
        case .stroke:
            var t = Tape(seconds: 0.5)
            // nove denti, sempre più fitti mentre il pollice accelera, poi il fine corsa
            for i in 0..<9 {
                let x = Double(i) / 8
                t.click(at: 0.02 + 0.25 * (1 - (1 - x) * (1 - x)) * 0.9 + 0.025 * x, freq: 2800 + 50 * Double(i), q: 3, decay: 0.0025,
                        gain: 0.7, seed: UInt64(300 + i))
            }
            t.cock(at: 0.31)
            return t.mastered(peak: 0.5)
        case .refuse:
            var t = Tape(seconds: 0.13)
            t.thump(at: 0.001, freq: 180, decay: 0.02, gain: 0.3, bend: 0.2)
            t.click(at: 0.001, freq: 900, q: 1.5, decay: 0.006, gain: 0.8, seed: 61)
            return t.mastered(peak: 0.3)
        case .sheet:
            var t = Tape(seconds: 0.42)
            t.slide(from: 0.0, to: 0.22, freq: 2400, q: 0.8, gain: 0.35, seed: 71)
            t.thump(at: 0.23, freq: 220, decay: 0.03, gain: 0.3, bend: 0.2)
            t.click(at: 0.23, freq: 2000, q: 2, decay: 0.004, gain: 1, seed: 72)
            return t.mastered(peak: 0.45)
        case .motor:
            var t = Tape(seconds: 0.52)
            t.gears(from: 0.0, to: 0.42, rate0: 150, rate1: 190, body: 1700, gain: 1, seed: 81)
            t.click(at: 0.43, freq: 2500, q: 2, decay: 0.003, gain: 0.8, seed: 82)
            return t.mastered(peak: 0.4)
        case .eject:
            var t = Tape(seconds: 1.5)
            t.thump(at: 0.001, freq: 150, decay: 0.03, gain: 0.15, bend: 0.2)
            t.gears(from: 0.0, to: 1.25, rate0: 85, rate1: 100, body: 950, gain: 1, seed: 91)
            // la stampa che striscia fuori tra i rulli
            t.slide(from: 0.15, to: 1.1, freq: 3000, q: 0.7, gain: 0.12, seed: 92)
            t.thump(at: 1.27, freq: 170, decay: 0.04, gain: 0.3, bend: 0.2)
            t.click(at: 1.27, freq: 1500, q: 2, decay: 0.006, gain: 0.9, seed: 93)
            return t.mastered(peak: 0.5)
        case .flashPop:
            var t = Tape(seconds: 0.12)
            t.click(at: 0.001, freq: 5200, q: 0.8, decay: 0.004, gain: 1, seed: 101)
            t.thump(at: 0.001, freq: 240, decay: 0.012, gain: 0.2, bend: 0.5)
            return t.mastered(peak: 0.34)
        case .flashCharge:
            var t = Tape(seconds: 2.6)
            t.whine(from: 0.02, to: 2.5, f0: 1900, f1: 9800, gain: 1)
            return t.mastered(peak: 0.085)
        case .timer:
            var t = Tape(seconds: 10.2)
            // lo scappamento: una fila fitta di denti, che verso la fine accelera
            t.gears(from: 0.0, to: 8.6, rate0: 34, rate1: 36, body: 2900, gain: 1, seed: 111)
            t.gears(from: 8.6, to: 10.0, rate0: 46, rate1: 58, body: 3100, gain: 1.1, seed: 112)
            return t.mastered(peak: 0.2)
        case .open:
            var t = Tape(seconds: 0.09)
            t.click(at: 0.001, freq: 2300, q: 1.6, decay: 0.004, gain: 1, seed: 121)
            t.thump(at: 0.001, freq: 210, decay: 0.02, gain: 0.3, bend: 0.3)
            return t.mastered(peak: 0.42)
        case .close:
            var t = Tape(seconds: 0.1)
            t.click(at: 0.001, freq: 2900, q: 1.8, decay: 0.003, gain: 1, seed: 131)
            t.thump(at: 0.004, freq: 170, decay: 0.025, gain: 0.26, bend: 0.2)
            t.click(at: 0.03, freq: 1700, q: 2, decay: 0.004, gain: 0.5, seed: 132)
            return t.mastered(peak: 0.42)
        case .rewind:
            var t = Tape(seconds: 2.3)
            // la manovella prende velocità; la pellicola striscia sul pressore
            t.gears(from: 0.0, to: 1.78, rate0: 15, rate1: 27, body: 2100, gain: 1, seed: 141)
            t.slide(from: 0.05, to: 1.7, freq: 3400, q: 0.6, gain: 0.05, seed: 142)
            // la coda lascia il rocchetto: uno schiocco, poi la manovella gira a vuoto
            t.click(at: 1.8, freq: 1500, q: 1.4, decay: 0.008, gain: 0.9, seed: 143)
            t.thump(at: 1.8, freq: 240, decay: 0.02, gain: 0.12, bend: 0.2)
            t.gears(from: 1.84, to: 2.2, rate0: 34, rate1: 22, body: 2600, gain: 0.45, seed: 144)
            return t.mastered(peak: 0.3)
        case .rewindMotor:
            var t = Tape(seconds: 2.3)
            t.gears(from: 0.0, to: 1.9, rate0: 165, rate1: 205, body: 1500, gain: 1, seed: 151)
            t.slide(from: 0.05, to: 1.8, freq: 3000, q: 0.6, gain: 0.06, seed: 152)
            // senza più pellicola da tirare il motore sale di giri, poi si ferma
            t.gears(from: 1.9, to: 2.16, rate0: 235, rate1: 250, body: 1800, gain: 0.8, seed: 153)
            t.click(at: 2.18, freq: 2400, q: 2, decay: 0.003, gain: 0.7, seed: 154)
            return t.mastered(peak: 0.34)
        case .back:
            var t = Tape(seconds: 0.22)
            // il dorso batte sulla battuta, poi scatta la serratura
            t.thump(at: 0.002, freq: 150, decay: 0.03, gain: 0.34, bend: 0.25)
            t.click(at: 0.002, freq: 1100, q: 1.2, decay: 0.009, gain: 0.9, seed: 161)
            t.click(at: 0.075, freq: 3000, q: 2.4, decay: 0.0025, gain: 0.7, seed: 162)
            t.thump(at: 0.075, freq: 520, decay: 0.008, gain: 0.08, bend: 0)
            return t.mastered(peak: 0.5)
        case .slosh:
            var t = Tape(seconds: 1.5)
            // due capovolgimenti: il liquido scende, batte sul fondo, risale
            t.slide(from: 0.0, to: 0.62, freq: 620, q: 0.7, gain: 0.5, seed: 171)
            t.slide(from: 0.08, to: 0.5, freq: 1900, q: 0.9, gain: 0.12, seed: 172)
            t.thump(at: 0.5, freq: 130, decay: 0.05, gain: 0.1, bend: 0.15)
            t.slide(from: 0.74, to: 1.4, freq: 540, q: 0.7, gain: 0.45, seed: 173)
            t.slide(from: 0.82, to: 1.26, freq: 1700, q: 0.9, gain: 0.1, seed: 174)
            t.thump(at: 1.26, freq: 120, decay: 0.05, gain: 0.09, bend: 0.15)
            return t.mastered(peak: 0.2)
        case .tear:
            var t = Tape(seconds: 0.4)
            // la carta cede lungo la perforazione, un dente alla volta
            t.slide(from: 0.0, to: 0.3, freq: 4600, q: 0.5, gain: 0.5, seed: 181)
            for i in 0..<14 {
                t.click(at: 0.02 + 0.019 * Double(i), freq: 3600 + 90 * Double(i), q: 1.6, decay: 0.002, gain: 0.5, seed: UInt64(182 + i))
            }
            return t.mastered(peak: 0.26)
        }
    }

    /// Lo scatto, con il tempo di posa che si sente: tra l'apertura e la chiusura passa `seconds` (al più un secondo).
    public static func shutter(_ voice: ShutterVoice, seconds: Double) -> [Float] {
        let hold = min(max(seconds, 0), 1)
        switch voice {
        case .slr:
            let gap = max(0.045, hold)
            var t = Tape(seconds: gap + 0.36)
            // lo specchio sale e batte contro il fermo
            t.thump(at: 0.004, freq: 190, decay: 0.016, gain: 0.30, bend: 0.3)
            t.click(at: 0.004, freq: 1300, q: 1.2, decay: 0.007, gain: 0.9, seed: 101)
            t.click(at: 0.005, freq: 2500, q: 1.5, decay: 0.004, gain: 0.5, seed: 105)
            // prima tendina
            t.click(at: 0.026, freq: 4200, q: 2, decay: 0.0022, gain: 0.7, seed: 102)
            // seconda tendina, poi lo specchio torna giù
            let close = 0.026 + gap
            t.click(at: close, freq: 3900, q: 2, decay: 0.0022, gain: 0.65, seed: 103)
            t.thump(at: close + 0.018, freq: 160, decay: 0.02, gain: 0.26, bend: 0.3)
            t.click(at: close + 0.018, freq: 1100, q: 1.2, decay: 0.009, gain: 0.75, seed: 104)
            t.click(at: close + 0.019, freq: 2200, q: 1.5, decay: 0.004, gain: 0.4, seed: 106)
            return t.mastered(peak: 0.85)
        case .big:
            let gap = max(0.07, hold)
            var t = Tape(seconds: gap + 0.5)
            t.thump(at: 0.004, freq: 110, decay: 0.03, gain: 0.40, bend: 0.35)
            t.click(at: 0.004, freq: 800, q: 1, decay: 0.012, gain: 1, seed: 111)
            t.click(at: 0.034, freq: 3000, q: 1.8, decay: 0.004, gain: 0.6, seed: 112)
            let close = 0.034 + gap
            t.click(at: close, freq: 2800, q: 1.8, decay: 0.004, gain: 0.55, seed: 113)
            t.thump(at: close + 0.03, freq: 95, decay: 0.035, gain: 0.34, bend: 0.3)
            t.click(at: close + 0.03, freq: 700, q: 1, decay: 0.014, gain: 0.85, seed: 114)
            return t.mastered(peak: 0.95)
        case .cloth:
            let gap = max(0.012, hold)
            var t = Tape(seconds: gap + 0.12)
            t.click(at: 0.003, freq: 2300, q: 1.5, decay: 0.004, gain: 1, seed: 121)
            t.thump(at: 0.003, freq: 320, decay: 0.012, gain: 0.10, bend: 0.2)
            t.click(at: 0.003 + gap, freq: 2000, q: 1.5, decay: 0.005, gain: 0.8, seed: 122)
            return t.mastered(peak: 0.4)
        case .leaf:
            let gap = max(0.006, hold)
            var t = Tape(seconds: gap + 0.08)
            t.click(at: 0.002, freq: 5200, q: 3, decay: 0.0012, gain: 1, seed: 131)
            t.thump(at: 0.002, freq: 2600, decay: 0.004, gain: 0.05, bend: 0)
            // ai tempi lenti si sente ronzare il ritardatore
            if gap >= 0.06 { t.gears(from: 0.006, to: 0.002 + gap, rate0: 310, rate1: 290, body: 3800, gain: 0.28, seed: 132) }
            t.click(at: 0.002 + gap, freq: 4600, q: 3, decay: 0.0015, gain: 0.85, seed: 133)
            return t.mastered(peak: 0.32)
        case .toy:
            let gap = 0.02
            var t = Tape(seconds: gap + 0.16)
            t.click(at: 0.003, freq: 1700, q: 1.5, decay: 0.006, gain: 1, seed: 141)
            // il guscio di plastica vuoto che risponde, e la molla che canta
            t.thump(at: 0.003, freq: 620, decay: 0.018, gain: 0.22, bend: 0.1)
            t.thump(at: 0.006, freq: 2900, decay: 0.02, gain: 0.03, bend: 0)
            t.click(at: 0.003 + gap, freq: 1500, q: 1.5, decay: 0.005, gain: 0.6, seed: 142)
            return t.mastered(peak: 0.55)
        }
    }

    /// Un file WAV mono a 16 bit, per ascoltare o misurare un rumore fuori dall'app.
    public static func wav(_ samples: [Float]) -> Data {
        var d = Data()
        func put32(_ v: UInt32) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        func put16(_ v: UInt16) { withUnsafeBytes(of: v.littleEndian) { d.append(contentsOf: $0) } }
        let bytes = UInt32(samples.count * 2)
        d.append(contentsOf: Array("RIFF".utf8)); put32(36 + bytes); d.append(contentsOf: Array("WAVE".utf8))
        d.append(contentsOf: Array("fmt ".utf8)); put32(16); put16(1); put16(1)
        put32(UInt32(sampleRate)); put32(UInt32(sampleRate) * 2); put16(2); put16(16)
        d.append(contentsOf: Array("data".utf8)); put32(bytes)
        for s in samples { put16(UInt16(bitPattern: Int16(max(-1, min(1, s)) * 32767))) }
        return d
    }
}

// MARK: - Gli attrezzi

/// Rumore bianco che si ripete uguale a ogni avvio.
private struct NoiseSource {
    private var s: UInt64
    init(seed: UInt64) { s = seed &* 0x9E37_79B9_7F4A_7C15 | 1 }
    mutating func next() -> Float {
        s ^= s << 13; s ^= s >> 7; s ^= s << 17
        return Float(Int64(bitPattern: s) >> 40) / Float(1 << 23)
    }
}

/// Filtro a due poli (le formule del «cookbook» di Robert Bristow-Johnson).
private struct TwoPole {
    private var b0: Float, b1: Float, b2: Float, a1: Float, a2: Float
    private var z1: Float = 0, z2: Float = 0

    static func bandpass(_ freq: Double, q: Double) -> TwoPole {
        let w = 2 * Double.pi * min(freq, SoundSynth.sampleRate * 0.45) / SoundSynth.sampleRate
        let alpha = sin(w) / (2 * q), a0 = 1 + alpha
        return TwoPole(b0: Float(alpha / a0), b1: 0, b2: Float(-alpha / a0), a1: Float(-2 * cos(w) / a0), a2: Float((1 - alpha) / a0))
    }

    mutating func run(_ x: Float) -> Float {
        let y = b0 * x + z1
        z1 = b1 * x - a1 * y + z2
        z2 = b2 * x - a2 * y
        return y
    }
}

/// Il nastro su cui si incidono i rumori, uno sopra l'altro.
private struct Tape {
    private var s: [Float]
    private let fs = SoundSynth.sampleRate

    init(seconds: Double) { s = [Float](repeating: 0, count: Int(seconds * SoundSynth.sampleRate)) }

    private func index(_ t: Double) -> Int { max(0, Int(t * fs)) }

    /// Schiocco: rumore filtrato che si spegne in fretta. Due pezzi di metallo che si toccano.
    mutating func click(at t: Double, freq: Double, q: Double, decay: Double, gain: Float, seed: UInt64) {
        var noise = NoiseSource(seed: seed)
        var filter = TwoPole.bandpass(freq, q: q)
        let n0 = index(t), count = Int((decay * 9 + 0.004) * fs), attack = 0.0004 * fs
        // il filtro lascia passare solo una fetta del rumore: si compensa perché `gain` valga lo stesso a ogni frequenza
        let makeup = Float((q * SoundSynth.sampleRate / (2 * freq)).squareRoot())
        for i in 0..<count where n0 + i < s.count {
            let x = Double(i)
            let env = min(1, x / attack) * exp(-x / (decay * fs))
            s[n0 + i] += filter.run(noise.next() * Float(env)) * gain * makeup
        }
    }

    /// Tonfo: una risonanza che si smorza. Il corpo della macchina che risponde al colpo.
    mutating func thump(at t: Double, freq: Double, decay: Double, gain: Float, bend: Double) {
        let n0 = index(t), count = Int(decay * 8 * fs)
        var phase = 0.0
        for i in 0..<count where n0 + i < s.count {
            let x = Double(i) / fs
            phase += 2 * .pi * freq * (1 + bend * exp(-x / 0.012)) / fs
            let env = min(1, x / 0.0008) * exp(-x / decay)
            // la stessa scala degli schiocchi: `gain` 1 è un colpo forte
            s[n0 + i] += Float(sin(phase) * env) * gain * 3
        }
    }

    /// Ingranaggi: una fila di denti che ingranano, mentre il motore prende giri e poi li perde.
    mutating func gears(from t0: Double, to t1: Double, rate0: Double, rate1: Double, body: Double, gain: Float, seed: UInt64) {
        var noise = NoiseSource(seed: seed)
        var low = TwoPole.bandpass(body, q: 3), high = TwoPole.bandpass(body * 2.3, q: 2.5)
        let span = t1 - t0
        guard span > 0 else { return }
        let n0 = index(t0), count = Int(span * fs)
        let makeup = Float((3 * SoundSynth.sampleRate / (2 * body)).squareRoot())
        var phase = 0.0, whine = 0.0
        for i in 0..<count where n0 + i < s.count {
            let x = Double(i) / fs, left = span - x
            let spin = min(1, 0.45 + 0.55 * x / 0.07) * min(1, 0.5 + 0.5 * left / 0.09)
            let rate = (rate0 + (rate1 - rate0) * x / span) * spin
            phase += rate / fs
            let tooth = phase - phase.rounded(.down)
            whine += 2 * .pi * rate * 4 / fs
            let env = min(1, x / 0.012) * min(1, left / 0.05)
            let hit = noise.next() * Float(exp(-tooth * 7))
            let y = (low.run(hit) + 0.6 * high.run(hit)) * makeup + Float(sin(whine)) * 0.08
            s[n0 + i] += y * Float(env) * gain
        }
    }

    /// Strisciata: qualcosa che scorre contro qualcos'altro.
    mutating func slide(from t0: Double, to t1: Double, freq: Double, q: Double, gain: Float, seed: UInt64) {
        var noise = NoiseSource(seed: seed)
        var filter = TwoPole.bandpass(freq, q: q)
        let span = t1 - t0
        guard span > 0 else { return }
        let n0 = index(t0), count = Int(span * fs)
        let makeup = Float((q * SoundSynth.sampleRate / (2 * freq)).squareRoot())
        for i in 0..<count where n0 + i < s.count {
            let x = Double(i) / fs
            let env = sin(.pi * x / span)
            s[n0 + i] += filter.run(noise.next()) * Float(env * env.squareRoot()) * gain * makeup
        }
    }

    /// Fischio: una nota che sale, come l'oscillatore di un flash che carica il condensatore.
    mutating func whine(from t0: Double, to t1: Double, f0: Double, f1: Double, gain: Float) {
        let span = t1 - t0
        guard span > 0 else { return }
        let n0 = index(t0), count = Int(span * fs)
        var phase = 0.0
        for i in 0..<count where n0 + i < s.count {
            let x = Double(i) / fs, k = x / span
            // sale in fretta all'inizio e poi sempre più piano
            let f = f0 + (f1 - f0) * (1 - exp(-3.2 * k)) / (1 - exp(-3.2))
            phase += 2 * .pi * f / fs
            let env = min(1, x / 0.05) * min(1, (span - x) / 0.25) * (0.55 + 0.45 * (1 - k))
            s[n0 + i] += Float((sin(phase) + 0.25 * sin(2 * phase)) * env) * gain
        }
    }

    /// Fine corsa della leva di carica: l'otturatore si arma, la leva torna contro il fermo.
    mutating func cock(at t: Double) {
        click(at: t, freq: 1800, q: 2, decay: 0.005, gain: 1, seed: 51)
        thump(at: t, freq: 260, decay: 0.03, gain: 0.26, bend: 0.25)
        click(at: t + 0.022, freq: 3500, q: 2.5, decay: 0.002, gain: 0.4, seed: 52)
    }

    /// Porta il picco al livello voluto e sfuma gli ultimi millisecondi, così non resta un «toc» in coda.
    func mastered(peak: Float) -> [Float] {
        var out = s
        let top = out.reduce(Float(0)) { max($0, abs($1)) }
        guard top > 0 else { return out }
        let k = peak / top
        for i in out.indices { out[i] *= k }
        let fade = min(out.count, Int(0.004 * fs))
        for i in 0..<fade { out[out.count - 1 - i] *= Float(i) / Float(fade) }
        return out
    }
}
