import AVFoundation

/// Che cosa si può registrare di una macchina vera.
enum SoundSlot: String, CaseIterable, Identifiable {
    /// Tutto quello che si sente premendo il pulsante: otturatore, specchio e, se c'è, il motore.
    case shot
    /// La leva di carica, o il motore che trascina la pellicola.
    case wind

    var id: String { rawValue }
    var title: String { self == .shot ? "Lo scatto" : "La carica" }
}

/// I rumori di una macchina vera, registrati da chi usa l'app. Restano sul telefono, nella cartella dell'app,
/// uno per macchina; quando ci sono, suonano al posto di quelli fabbricati.
enum OwnSounds {
    enum Failure: Error { case unreadable, silent }

    static let rate = SoundSynth.sampleRate
    /// Più lungo di così non è il rumore di una macchina.
    static let longest = 4.0

    static func folder(in root: URL) -> URL { root.appendingPathComponent("Rumori", isDirectory: true) }

    static func url(_ cameraID: String, _ slot: SoundSlot, in root: URL) -> URL {
        folder(in: root).appendingPathComponent("\(cameraID).\(slot.rawValue).f32")
    }

    static func load(_ cameraID: String, _ slot: SoundSlot, in root: URL) -> [Float]? {
        guard let data = try? Data(contentsOf: url(cameraID, slot, in: root)), data.count >= 4 * 256 else { return nil }
        return data.withUnsafeBytes { Array($0.bindMemory(to: Float.self)) }
    }

    static func save(_ samples: [Float], _ cameraID: String, _ slot: SoundSlot, in root: URL) throws {
        try FileManager.default.createDirectory(at: folder(in: root), withIntermediateDirectories: true)
        let data = samples.withUnsafeBufferPointer { Data(buffer: $0) }
        try data.write(to: url(cameraID, slot, in: root), options: .atomic)
    }

    static func remove(_ cameraID: String, _ slot: SoundSlot, in root: URL) {
        try? FileManager.default.removeItem(at: url(cameraID, slot, in: root))
    }

    /// Legge una registrazione qualunque e ne fa un rumore pronto: una voce sola, senza i silenzi in testa e in coda,
    /// lunga al più quattro secondi, al volume degli altri rumori.
    static func read(_ file: URL) throws -> [Float] {
        guard let input = try? AVAudioFile(forReading: file) else { throw Failure.unreadable }
        let source = input.processingFormat
        // per trovarci uno scatto non serve leggerne più di venti secondi
        let frames = AVAudioFrameCount(min(input.length, AVAudioFramePosition(source.sampleRate * 20)))
        guard frames > 0, let buffer = AVAudioPCMBuffer(pcmFormat: source, frameCapacity: frames) else { throw Failure.unreadable }
        do { try input.read(into: buffer, frameCount: frames) } catch { throw Failure.unreadable }
        guard let channels = buffer.floatChannelData else { throw Failure.unreadable }
        let n = Int(buffer.frameLength), count = Int(source.channelCount)
        guard n > 0, count > 0 else { throw Failure.unreadable }
        var mono = [Float](repeating: 0, count: n)
        for c in 0..<count {
            let channel = channels[c]
            for i in 0..<n { mono[i] += channel[i] / Float(count) }
        }
        return try tidy(resample(mono, from: source.sampleRate))
    }

    /// Porta una registrazione alla cadenza dei rumori dell'app.
    static func resample(_ x: [Float], from other: Double) -> [Float] {
        guard other > 0, abs(other - rate) > 1, x.count > 1 else { return x }
        let step = other / rate
        var out = [Float](repeating: 0, count: max(1, Int(Double(x.count - 1) / step)))
        for i in out.indices {
            let t = Double(i) * step
            let a = Int(t), f = Float(t - Double(a))
            out[i] = x[a] * (1 - f) + x[min(a + 1, x.count - 1)] * f
        }
        return out
    }

    /// Toglie il silenzio attorno, accorcia, sfuma i bordi e porta il picco al volume degli altri rumori.
    static func tidy(_ x: [Float]) throws -> [Float] {
        let peak = x.reduce(Float(0)) { max($0, abs($1)) }
        guard peak > 0.003 else { throw Failure.silent }
        let floor = peak * 0.04
        guard let first = x.firstIndex(where: { abs($0) > floor }), let last = x.lastIndex(where: { abs($0) > floor }) else { throw Failure.silent }
        let from = max(0, first - Int(rate * 0.012))
        let to = min(x.count, last + Int(rate * 0.12), from + Int(rate * longest))
        var out = Array(x[from..<to])
        guard out.count > Int(rate * 0.02) else { throw Failure.silent }
        let gain = 0.85 / peak
        for i in out.indices { out[i] *= gain }
        let rise = min(Int(rate * 0.004), out.count / 2), fall = min(Int(rate * 0.04), out.count / 2)
        for i in 0..<rise { out[i] *= Float(i) / Float(rise) }
        for i in 0..<fall { out[out.count - 1 - i] *= Float(i) / Float(fall) }
        return out
    }
}

extension AppState {
    /// Mette in mano alla macchina i rumori registrati per lei, se ci sono.
    func refreshOwnSounds() {
        var found: Set<SoundSlot> = []
        for slot in SoundSlot.allCases {
            let samples = OwnSounds.load(camera.id, slot, in: library.root)
            if samples != nil { found.insert(slot) }
            Feel.shared.setOwn(slot, samples)
        }
        if found != ownSounds { ownSounds = found }
    }

    /// Prende una registrazione per la macchina in mano.
    /// - Returns: perché non si è potuto, se non si è potuto.
    @discardableResult
    func importSound(_ file: URL, as slot: SoundSlot) -> String? {
        let scoped = file.startAccessingSecurityScopedResource()
        defer { if scoped { file.stopAccessingSecurityScopedResource() } }
        do {
            let samples = try OwnSounds.read(file)
            try OwnSounds.save(samples, camera.id, slot, in: library.root)
            refreshOwnSounds()
            return nil
        } catch OwnSounds.Failure.silent {
            return tr("In quella registrazione non si sente niente.")
        } catch {
            return tr("Quel file non si riesce a leggere come un suono.")
        }
    }

    func removeSound(_ slot: SoundSlot) {
        OwnSounds.remove(camera.id, slot, in: library.root)
        refreshOwnSounds()
    }

    /// Fa sentire il rumore com'è adesso: quello registrato, oppure quello di fabbrica.
    func hearSound(_ slot: SoundSlot) {
        switch slot {
        case .shot:
            Feel.shared.shot(voice: camera.shutterVoice, seconds: 1.0 / 125, then: nil)
        case .wind:
            if camera.type == "instant" {
                Feel.shared.advance(.eject)
            } else if !camera.manualAdvance {
                Feel.shared.advance(.motor)
            } else {
                Feel.shared.wound(sheet: camera.type == "large-format")
            }
        }
    }
}
