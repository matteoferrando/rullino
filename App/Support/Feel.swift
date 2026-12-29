import AVFoundation
import UIKit

/// I rumori della meccanica: un piccolo motore audio con i suoni già pronti in memoria.
/// Lavora su una coda sua, così un rumore non fa mai aspettare l'interfaccia.
final class SoundBox: @unchecked Sendable {
    private let engine = AVAudioEngine()
    private var players: [AVAudioPlayerNode] = []
    private var buffers: [MechSound: AVAudioPCMBuffer] = [:]
    /// Gli scatti già fabbricati, uno per otturatore e per tempo di posa.
    private var shutters: [String: AVAudioPCMBuffer] = [:]
    private var turn = 0
    private var built = false
    private let queue = DispatchQueue(label: "app.rullino.suoni", qos: .userInteractive)
    private let format = AVAudioFormat(standardFormatWithSampleRate: SoundSynth.sampleRate, channels: 1)
    /// Cambia ogni volta che si fa tacere tutto: i rumori messi in agenda prima non partono più.
    private let gate = NSLock()
    private var round = 0
    private var current: Int { gate.lock(); defer { gate.unlock() }; return round }

    /// Prepara i rumori prima che servano.
    func warmUp() { queue.async { self.build() } }

    func play(_ sound: MechSound, after delay: Double = 0) {
        let mine = current
        queue.asyncAfter(deadline: .now() + delay) {
            guard delay <= 0 || mine == self.current else { return }
            self.build()
            if let buffer = self.buffers[sound] { self.send(buffer) }
        }
    }

    func shutter(_ voice: ShutterVoice, seconds: Double) {
        queue.async {
            self.build()
            let key = "\(voice.rawValue)-\(Int((min(max(seconds, 0), 1) * 4000).rounded()))"
            if self.shutters[key] == nil {
                if self.shutters.count > 24 { self.shutters.removeAll() }
                self.shutters[key] = self.buffer(SoundSynth.shutter(voice, seconds: seconds))
            }
            if let buffer = self.shutters[key] { self.send(buffer) }
        }
    }

    /// I rumori registrati da chi usa l'app, per la macchina in mano.
    private var own: [SoundSlot: AVAudioPCMBuffer] = [:]

    func setOwn(_ slot: SoundSlot, _ samples: [Float]?) {
        queue.async { self.own[slot] = samples.flatMap { self.buffer($0) } }
    }

    func playOwn(_ slot: SoundSlot, after delay: Double = 0) {
        let mine = current
        queue.asyncAfter(deadline: .now() + delay) {
            guard delay <= 0 || mine == self.current else { return }
            self.build()
            if let buffer = self.own[slot] { self.send(buffer) }
        }
    }

    /// Fa tacere tutto quello che sta suonando, e quello che doveva ancora suonare.
    func stop() {
        gate.lock(); round += 1; gate.unlock()
        queue.async { for player in self.players where player.isPlaying { player.stop() } }
    }

    private func build() {
        guard !built, let format else { return }
        built = true
        // «ambiente»: i rumori si mescolano alla musica e tacciono con l'interruttore del silenzioso
        try? AVAudioSession.sharedInstance().setCategory(.ambient, mode: .default)
        for sound in MechSound.allCases { buffers[sound] = buffer(SoundSynth.render(sound)) }
        for _ in 0..<6 {
            let player = AVAudioPlayerNode()
            engine.attach(player)
            engine.connect(player, to: engine.mainMixerNode, format: format)
            players.append(player)
        }
        engine.prepare()
    }

    private func buffer(_ samples: [Float]) -> AVAudioPCMBuffer? {
        guard let format, !samples.isEmpty,
              let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: AVAudioFrameCount(samples.count)),
              let channel = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = AVAudioFrameCount(samples.count)
        samples.withUnsafeBufferPointer { source in
            if let base = source.baseAddress { channel.update(from: base, count: samples.count) }
        }
        return buffer
    }

    private func send(_ buffer: AVAudioPCMBuffer) {
        guard !players.isEmpty else { return }
        // dopo una telefonata o un cambio di cuffie il motore audio si ferma: lo si fa ripartire qui
        if !engine.isRunning {
            try? AVAudioSession.sharedInstance().setActive(true)
            do { try engine.start() } catch { return }
        }
        let player = players[turn % players.count]
        turn += 1
        player.scheduleBuffer(buffer, at: nil, options: .interrupts, completionHandler: nil)
        if !player.isPlaying { player.play() }
    }
}

/// Quello che la macchina restituisce alle dita e alle orecchie: vibrazioni e rumori,
/// ciascuno acceso o spento dalle Note del corredo.
@MainActor
final class Feel {
    static let shared = Feel()

    var sounds = true
    var haptics = true
    /// Nelle prove automatiche la macchina sta zitta e ferma.
    var muted = false

    private let box = SoundBox()
    private let light = UIImpactFeedbackGenerator(style: .light)
    private let medium = UIImpactFeedbackGenerator(style: .medium)
    private let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private let pick = UISelectionFeedbackGenerator()
    private let alert = UINotificationFeedbackGenerator()

    /// Di quali rumori la macchina in mano ha una registrazione sua.
    private var own: Set<SoundSlot> = []

    private var canHear: Bool { sounds && !muted }
    private var canTouch: Bool { haptics && !muted }

    func warmUp() {
        if canHear { box.warmUp() }
        if canTouch { pick.prepare(); heavy.prepare() }
    }

    /// Un rumore qualunque della macchina, senza vibrazione.
    func play(_ sound: MechSound, after delay: Double = 0) {
        if canHear { box.play(sound, after: delay) }
    }

    /// Zitti tutti (l'autoscatto fermato a metà).
    func hush() { box.stop() }

    /// La macchina in mano ha, o non ha più, un rumore registrato da chi la usa.
    func setOwn(_ slot: SoundSlot, _ samples: [Float]?) {
        if samples == nil { own.remove(slot) } else { own.insert(slot) }
        box.setOwn(slot, samples)
    }

    /// La pellicola che avanza da sé: il motore, l'istantanea che esce. Se c'è una registrazione della carica, suona quella.
    func advance(_ sound: MechSound, after delay: Double = 0) {
        guard canHear else { return }
        if own.contains(.wind) { box.playOwn(.wind, after: delay) } else { box.play(sound, after: delay) }
    }

    /// Un interruttore a slitta: flash, autoscatto, doppia esposizione.
    func slide() {
        if canTouch { rigid.impactOccurred(intensity: 0.45) }
        if canHear { box.play(.detent) }
    }

    /// Una tacca di una ghiera dell'ottica.
    /// - Parameter touch: falso quando la tacca arriva dal Controllo fotocamera, che sotto il dito vibra già di suo.
    func detent(touch: Bool = true) {
        if touch, canTouch { pick.selectionChanged(); pick.prepare() }
        if canHear { box.play(.detent) }
    }

    /// Lo scatto della ghiera dei modi.
    func modeClick() {
        if canTouch { medium.impactOccurred() }
        if canHear { box.play(.dial) }
    }

    /// Un dente del cricchetto, mentre la leva di carica gira.
    func ratchet() {
        if canTouch { light.impactOccurred(intensity: 0.55) }
        // la registrazione della carica porta già con sé il suo cricchetto
        if canHear, !own.contains(.wind) { box.play(.ratchet) }
    }

    /// Un dente della rotella di avanzamento.
    func wheelTick() {
        if canTouch { rigid.impactOccurred(intensity: 0.5) }
        if canHear, !own.contains(.wind) { box.play(.wheel) }
    }

    /// La pellicola è avanzata: fine corsa della leva, o lo châssis rimesso al suo posto.
    func wound(sheet: Bool) {
        if canTouch { rigid.impactOccurred(intensity: 0.7); heavy.prepare() }
        guard canHear else { return }
        if own.contains(.wind) { box.playOwn(.wind) } else { box.play(sheet ? .sheet : .cock) }
    }

    /// Il pulsante di scatto è bloccato.
    func refuse() {
        if canTouch { alert.notificationOccurred(.warning) }
        if canHear { box.play(.refuse) }
    }

    /// Lo scatto: l'otturatore con la sua voce e il suo tempo, poi quello che viene dopo (motore, espulsione, carica).
    func shot(voice: ShutterVoice, seconds: Double, then tail: MechSound?) {
        let hold = min(max(seconds, 0), 1)
        if canTouch {
            heavy.impactOccurred()
            // nelle reflex si sente anche lo specchio che torna giù
            if voice == .slr || voice == .big {
                Task { @MainActor in
                    try? await Task.sleep(nanoseconds: UInt64((hold + 0.06) * 1_000_000_000))
                    self.rigid.impactOccurred(intensity: 0.6)
                }
            }
        }
        guard canHear else { return }
        if own.contains(.shot) {
            // la registrazione porta già con sé quello che segue lo scatto
            box.playOwn(.shot)
            return
        }
        box.shutter(voice, seconds: hold)
        if let tail { advance(tail, after: hold + 0.24) }
    }
}
