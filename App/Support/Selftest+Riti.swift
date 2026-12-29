#if DEBUG
import AVFoundation

// La prova dei riti: quali si fanno, con che parole, e in che ordine si vedono. Poi i rumori registrati.
extension Selftest {
    static func rites(_ state: AppState, check: (Bool, @autoclosure () -> String) -> Void) async {
        let cat = state.catalog
        func wait(_ seconds: Double) async { try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000)) }

        // le preferenze di una versione precedente non conoscono i riti: restano accesi
        let old = try? JSONDecoder().decode(Settings.self, from: Data("{\"sounds\":false}".utf8))
        check(old?.rites == true && old?.sounds == false, "riti: preferenze vecchie li spengono")
        var off = Settings()
        off.rites = false
        let back = (try? JSONEncoder().encode(off)).flatMap { try? JSONDecoder().decode(Settings.self, from: $0) }
        check(back?.rites == false, "riti: l'interruttore spento non si conserva")

        // che cosa si carica, formato per formato
        guard let plain = Films.all.first(where: { $0.category == .blackWhite }) else { return }
        let media: [String: Rite.Medium] = ["135": .cassette, "135-half": .cassette, "135-pano": .cassette, "645": .rollfilm, "66": .rollfilm,
                                            "67": .rollfilm, "69": .rollfilm, "612": .rollfilm, "617": .rollfilm, "110": .cartridge,
                                            "4x5": .holder, "8x10": .holder, "polaroid": .pack, "instax-mini": .pack, "instax-square": .pack,
                                            "instax-wide": .pack, "pack": .pack]
        for format in Formats.all {
            check(media[format.id] != nil, "riti: formato \(format.id) senza un gesto suo")
            if let m = media[format.id] { check(Rite.medium(of: format, film: plain) == m, "riti: \(format.id) si carica come \(Rite.medium(of: format, film: plain))") }
        }
        if let instant = Films.all.first(where: { $0.category == .instant }) {
            check(Rite.medium(of: Formats.get("135"), film: instant) == .pack, "riti: un'istantanea non è un pacco")
        }

        // ogni macchina, con ogni suo formato: carica, e toglie il rullino, con parole sue
        let start = state.camera
        var kinds = Set<String>()
        for cam in cat.cameras {
            state.select(camera: cam)
            let sealed = cat.isSealed(cam)
            for id in cam.formats {
                let format = Formats.get(id)
                guard let film = cat.films(for: cam).first else { continue }
                let frames = cat.frames(for: cam, format: format)
                let loading = state.riteOfLoading(film, format: format, frames: frames)
                var used = Roll(filmID: film.id, cameraID: cam.id, formatID: id, frames: frames, ei: film.iso)
                check(state.riteOfUnloading(used) == nil, "riti \(cam.id): riavvolge un rullino mai iniziato")
                used.exposed = 1
                let unloading = state.riteOfUnloading(used)
                if sealed {
                    check(loading == nil && unloading == nil, "riti \(cam.id): un'usa e getta non si apre")
                    continue
                }
                guard let loading else { check(false, "riti \(cam.id) \(id): non si vede caricare"); continue }
                let medium = Rite.medium(of: format, film: film)
                kinds.insert("\(loading.kind.rawValue)-\(medium.rawValue)")
                check(loading.medium == medium && loading.frames == frames, "riti \(cam.id) \(id): carica un'altra cosa")
                check((loading.kind == .load) == (medium == .cassette || medium == .rollfilm), "riti \(cam.id) \(id): gesto \(loading.kind) per \(medium)")
                check(!loading.title.isEmpty && loading.caption.contains(Names.filmName(film)) && !loading.caption.contains("%"),
                      "riti \(cam.id) \(id): didascalia «\(loading.caption)»")
                check(loading.motor == !cam.manualAdvance, "riti \(cam.id): motore sbagliato")
                check(!loading.anywhere, "riti \(cam.id): il caricamento si vede anche dentro il corredo")
                switch medium {
                case .cassette:
                    check(unloading?.kind == .rewind && unloading?.frames == 1, "riti \(cam.id) \(id): non riavvolge")
                    check(unloading?.caption.contains("%") == false, "riti \(cam.id) \(id): didascalia del riavvolgimento")
                case .rollfilm:
                    check(unloading?.kind == .windOff, "riti \(cam.id) \(id): il rullo non finisce di avvolgersi")
                case .cartridge, .pack, .holder:
                    check(unloading == nil, "riti \(cam.id) \(id): riavvolge quello che non si riavvolge")
                }
            }
        }
        state.select(camera: start)
        for expected in ["load-cassette", "load-rollfilm", "dropIn-cartridge", "dropIn-pack", "dropIn-holder"] {
            check(kinds.contains(expected), "riti: nel catalogo nessuna macchina fa «\(expected)»")
        }
        var many = Roll(filmID: plain.id, cameraID: state.camera.id, formatID: "135", frames: 36, ei: plain.iso)
        many.exposed = 24
        if let manual = cat.cameras.first(where: { $0.formats.contains("135") && $0.manualAdvance && !cat.isSealed($0) }) {
            many.cameraID = manual.id
            let r = state.riteOfUnloading(many)
            check(r?.caption.contains("24") == true && r?.motor == false, "riti: riavvolgendo 24 pose dice «\(r?.caption ?? "niente")»")
        }

        // lo sviluppo: la tank di casa, o la busta del laboratorio
        for film in Films.all {
            let roll = Roll(filmID: film.id, cameraID: state.camera.id, formatID: "135", frames: 36, ei: film.iso)
            let r = state.riteOfDeveloping(roll)
            if film.category == .instant {
                check(r == nil, "riti \(film.id): un'istantanea non va nella tank")
                continue
            }
            check(r?.kind == .tank && r?.anywhere == true, "riti \(film.id): non va nella tank")
            check(r.map { !$0.caption.isEmpty && !$0.caption.contains("%") } == true, "riti \(film.id): didascalia della tank «\(r?.caption ?? "")»")
            if let d = Developers.resolve(roll.development, film: film) {
                check(r?.caption.contains(d.name) == true, "riti \(film.id): nella tank non si dice il rivelatore")
            }
            var atLab = roll
            atLab.labReadyAt = Date().addingTimeInterval(600)
            let l = state.riteOfDeveloping(atLab)
            check(l?.kind == .lab && l?.ticket.count == 4 && l?.caption.contains(l?.ticket ?? "?") == true, "riti \(film.id): la busta del laboratorio")
            atLab.labDelivered = true
            check(state.riteOfDeveloping(atLab)?.kind == .tank, "riti \(film.id): busta per un rullino già ritirato")
        }

        // la fila: uno alla volta, a macchina in mano; del caricare si vede solo l'ultimo
        let settings = state.settings
        state.riteFrozen = 0.5
        state.ritesForced = true
        state.riteQueue = []
        state.rite = nil
        func rite(_ kind: Rite.Kind, _ title: String, anywhere: Bool = false) -> Rite { Rite(kind: kind, title: title, caption: "prova", anywhere: anywhere) }
        check(state.ritesOn, "riti: forzati, non partono")
        state.enqueue(rite(.rewind, "uno"))
        check(state.rite?.title == "uno", "riti: il primo non parte subito")
        state.enqueue(rite(.load, "due"))
        state.enqueue(rite(.dropIn, "tre"))
        check(state.riteQueue.map(\.title) == ["tre"], "riti: in fila restano \(state.riteQueue.map(\.title))")
        state.endRite(UUID())
        check(state.rite?.title == "uno", "riti: finisce al nome di un altro")
        state.endRite()
        check(state.rite == nil, "riti: il tocco non lo salta")
        await wait(0.4)
        check(state.rite?.title == "tre" && state.riteQueue.isEmpty, "riti: dopo il primo non viene l'ultimo caricato")
        state.enqueue(rite(.tank, "quattro", anywhere: true))
        state.skipRites()
        await wait(0.4)
        check(state.rite == nil && state.riteQueue.isEmpty, "riti: saltati tutti, ne resta uno")

        // con qualcosa aperto sopra la macchina: aspetta chi è della macchina, passa chi si è chiesto lì
        state.lockedPrompt = "prova"
        check(state.handsBusy, "riti: col cartellino aperto la macchina risulta in mano")
        state.enqueue(rite(.load, "cinque"))
        check(state.rite == nil && state.riteQueue.count == 1, "riti: parte sopra un foglio aperto")
        state.enqueue(rite(.tank, "sei", anywhere: true))
        check(state.rite == nil, "riti: la tank scavalca chi aspetta")
        state.lockedPrompt = nil
        state.nextRite()
        check(state.rite?.title == "cinque", "riti: tornata la macchina in mano non riparte")
        state.skipRites()
        await wait(0.4)
        state.lockedPrompt = "prova"
        state.enqueue(rite(.tank, "sette", anywhere: true))
        check(state.rite?.title == "sette", "riti: la tank chiesta nel corredo non si vede subito")
        state.lockedPrompt = nil
        state.skipRites()
        await wait(0.4)

        // col dorso aperto non si scatta: il pulsante fa quello che fa un tocco
        state.enqueue(rite(.rewind, "dorso"))
        let before = state.roll.exposed
        state.shutterDown()
        state.shutterUp()
        check(state.rite == nil && state.roll.exposed == before && state.developing == 0, "riti: a dorso aperto si scatta")
        await wait(0.4)

        // da sola la figura dura il suo tempo, poi se ne va
        state.riteFrozen = nil
        let short = rite(.dropIn, "otto")
        state.enqueue(short)
        await wait(short.seconds * 0.5)
        check(state.rite?.title == "otto", "riti: la figura sparisce prima del tempo")
        await wait(short.seconds * 0.5 + 0.5)
        check(state.rite == nil, "riti: la figura non finisce da sola")

        // spenti nelle Note: niente, e la fila si svuota
        state.settings.rites = false
        state.enqueue(rite(.rewind, "nove"))
        check(state.rite == nil && state.riteQueue.isEmpty, "riti: spenti, si vedono lo stesso")
        state.settings = settings
        state.ritesForced = false
        state.riteFrozen = nil
        check(!state.ritesOn, "riti: nelle prove restano accesi")

        // caricando davvero: a macchina zitta non resta niente in fila
        state.load(film: state.film)
        check(state.rite == nil && state.riteQueue.isEmpty, "riti: nelle prove caricare lascia una figura in fila")

        sounds(state, check: check)
    }

    /// I rumori registrati: una registrazione si ripulisce, si conserva per la sua macchina, e si toglie.
    private static func sounds(_ state: AppState, check: (Bool, @autoclosure () -> String) -> Void) {
        let rate = OwnSounds.rate
        let noise = SoundSynth.render(.cock)
        // mezzo secondo di silenzio, il rumore registrato piano, un secondo di silenzio
        let take = [Float](repeating: 0, count: Int(rate * 0.5)) + noise.map { $0 * 0.2 } + [Float](repeating: 0, count: Int(rate))
        if let tidy = try? OwnSounds.tidy(take) {
            let peak = tidy.reduce(Float(0)) { max($0, abs($1)) }
            check(peak > 0.6 && peak < 0.86, "rumori: il volume non è quello degli altri (picco \(peak))")
            check(tidy.count < noise.count + Int(rate * 0.2), "rumori: il silenzio attorno resta (\(tidy.count) campioni per \(noise.count))")
            check(abs(tidy.first ?? 1) < 0.02 && abs(tidy.last ?? 1) < 0.02, "rumori: attacca o finisce di colpo")
        } else {
            check(false, "rumori: una registrazione buona non si ripulisce")
        }
        check((try? OwnSounds.tidy([Float](repeating: 0, count: 8000))) == nil, "rumori: il silenzio passa per un rumore")
        let long = (0..<Int(rate * 9)).map { Float(sin(Double($0) * 0.05)) * 0.5 }
        check((try? OwnSounds.tidy(long))?.count == Int(rate * OwnSounds.longest), "rumori: una registrazione lunga non si accorcia")
        let slower = OwnSounds.resample([Float](repeating: 0.1, count: 48_000), from: 48_000)
        check(abs(slower.count - Int(rate)) < 4, "rumori: un secondo a 48 kHz diventa \(slower.count) campioni")
        check(OwnSounds.resample(noise, from: rate).count == noise.count, "rumori: alla cadenza giusta viene toccata")

        // un file vero: stereo a 48 kHz, come lo fa un registratore
        let folder = FileManager.default.temporaryDirectory
        let file = folder.appendingPathComponent("prova-rumore.wav")
        try? FileManager.default.removeItem(at: file)
        let wav: [String: Any] = [AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 48_000.0, AVNumberOfChannelsKey: 2,
                                  AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false, AVLinearPCMIsBigEndianKey: false]
        var written = false
        if let out = try? AVAudioFile(forWriting: file, settings: wav),
           let buffer = AVAudioPCMBuffer(pcmFormat: out.processingFormat, frameCapacity: AVAudioFrameCount(take.count)),
           let channels = buffer.floatChannelData {
            buffer.frameLength = AVAudioFrameCount(take.count)
            for c in 0..<Int(out.processingFormat.channelCount) {
                for i in take.indices { channels[c][i] = take[i] }
            }
            written = (try? out.write(from: buffer)) != nil
        }
        check(written, "rumori: il file di prova non si scrive")
        guard written else { return }

        let root = state.library.root
        let home = state.camera
        for slot in SoundSlot.allCases { state.removeSound(slot) }
        check(state.ownSounds.isEmpty, "rumori: la macchina parte già con rumori suoi")
        let why = state.importSound(file, as: .shot)
        check(why == nil, "rumori: il file non si importa (\(why ?? ""))")
        check(state.ownSounds == [.shot], "rumori: dopo l'importazione risulta \(state.ownSounds)")
        let kept = OwnSounds.load(home.id, .shot, in: root)
        check(kept.map { $0.count > Int(rate * 0.05) && $0.count < Int(rate * 1.2) } == true, "rumori: conservati \(kept?.count ?? 0) campioni")
        check(OwnSounds.load(home.id, .wind, in: root) == nil, "rumori: la carica risulta registrata")
        // la registrazione è di quella macchina: un'altra non la prende, e tornando la si ritrova
        if let other = state.catalog.cameras.first(where: { $0.id != home.id }) {
            state.select(camera: other)
            check(state.ownSounds.isEmpty, "rumori: la \(other.id) suona con la voce di un'altra")
            state.select(camera: home)
            check(state.ownSounds == [.shot], "rumori: tornando alla macchina la registrazione non c'è più")
        }
        // un file che non è un suono si rifiuta, e non tocca quello che c'era
        let junk = folder.appendingPathComponent("prova-rumore.txt")
        try? Data("non è un suono".utf8).write(to: junk)
        check(state.importSound(junk, as: .wind) != nil, "rumori: un file di testo passa per un suono")
        check(state.ownSounds == [.shot], "rumori: un file sbagliato cambia i rumori")
        state.removeSound(.shot)
        check(state.ownSounds.isEmpty && OwnSounds.load(home.id, .shot, in: root) == nil, "rumori: tolta, la registrazione resta")
        try? FileManager.default.removeItem(at: file)
        try? FileManager.default.removeItem(at: junk)
    }
}
#endif
