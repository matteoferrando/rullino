import UIKit
#if canImport(MetricKit) && !targetEnvironment(macCatalyst) && !RULLINO_ESTENSIONE
import MetricKit
#endif

/// Il rapporto di diagnostica: un testo che si legge per intero prima di decidere se mandarlo, e a chi.
///
/// Dentro ci sono il modello del telefono, la versione dell'app, il corredo montato, i numeri della fotocamera
/// e gli ultimi fatti tecnici. Mai fotografie, posizioni, nomi o altri dati della persona. Non parte da solo.
enum Diagnostica {
    /// Il modello del telefono («iPhone18,2»): dice quali obiettivi ha. Non è il nome che gli ha dato la persona.
    private static var machine: String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self) }
    }

    /// Come sta il telefono: caldo, batteria.
    static func effort(_ info: ProcessInfo = .processInfo) -> String {
        let heat: String
        switch info.thermalState {
        case .nominal: heat = "temperatura normale"
        case .fair: heat = "tiepido"
        case .serious: heat = "caldo"
        case .critical: heat = "molto caldo"
        @unknown default: heat = "temperatura ignota"
        }
        return heat + (info.isLowPowerModeEnabled ? " · risparmio energetico" : "")
    }

    private static func degrees(_ tan: Double) -> String { String(format: "%.2f°", atan(tan) * 360 / .pi) }

    @MainActor
    static func report(_ state: AppState) -> String {
        let bundle = Bundle.main.infoDictionary
        let version = "\(bundle?["CFBundleShortVersionString"] as? String ?? "?") (\(bundle?["CFBundleVersion"] as? String ?? "?"))"
        let stamp = ISO8601DateFormatter().string(from: Date())
        var out: [String] = []
        out.append("RULLINO FOTOGRAFICO · rapporto di diagnostica")
        out.append("Solo numeri dell'app e della fotocamera: nessuna fotografia, nessuna posizione, nessun dato personale.")
        out.append("")
        out.append("app \(version) · \(UIDevice.current.systemName) \(UIDevice.current.systemVersion) · \(machine) · lingua \(Lingua.english ? "en" : "it")")
        out.append("\(stamp) · \(effort())")

        out.append("")
        out.append("— corredo montato")
        let phone = state.phone
        let lens = state.lens, format = state.format
        out.append("fotocamera \(state.camera.id) · ottica \(lens.id) (\(Exposure.ring(aperture: lens.focal)) mm f/\(Exposure.ring(aperture: lens.maxAperture))) · formato \(format.id) (\(format.w)×\(format.h) mm)")
        out.append("pellicola \(state.roll.filmID) a \(state.roll.ei) · posa \(state.roll.exposed) di \(state.roll.frames)")
        let factor = PhoneZoom.factor(focal: lens.focal, format: format, mainTan: phone.mainTan)
        out.append("equivale a \(Int(format.equivFocal(lens.focal).rounded())) mm · sul telefono \(PhoneZoom.label(factor: factor))\(state.fovLimited ? " · PIÙ AMPIA DEL TELEFONO" : "")")

        out.append("")
        out.append("— fotocamera del telefono")
        out.append("stato \(phone.status) · obiettivi \(phone.moduleTans.map(degrees).joined(separator: ", ")) · principale \(degrees(phone.mainTan))")
        out.append("adesso: campo \(degrees(phone.tanHalfLong)) · zoom \(String(format: "%.3f", phone.zoom)) · LiDAR \(phone.canMeasureDepth ? "sì" : "no")")
        let diary = Diario.shared.snapshot()
        for fact in diary.facts { out.append("\(fact.key): \(fact.value)") }

        out.append("")
        out.append("— interruttori")
        let s = state.settings
        func flag(_ name: String, _ on: Bool) -> String { "\(name) \(on ? "sì" : "no")" }
        out.append([flag("anteprima pellicola", s.filmPreview), flag("sfocato", s.lensBlur), flag("distanze misurate", s.measuredBlur),
                    flag("leva di carica", s.manualWind), flag("sviluppo a rullino finito", s.developWhenFinished), flag("laboratorio", s.lab),
                    flag("negativi", s.keepNegatives), flag("iCloud", s.cloudBackup), flag("copia in Foto", s.saveToPhotos)].joined(separator: " · "))

        out.append("")
        out.append("— archivio")
        out.append("\(state.library.shots.count) fotografie · \(state.library.rolls.count) rullini · negativi già stampati "
                   + ByteCountFormatter.string(fromByteCount: Int64(state.library.developedNegativeBytes), countStyle: .file))

        out.append("")
        out.append("— ultimi fatti (\(diary.lines.count))")
        out.append(contentsOf: diary.lines.suffix(160))
        let before = Diario.shared.previous
        if !before.isEmpty {
            out.append("")
            out.append("— avvio precedente (ultimi \(min(before.count, 60)))")
            out.append(contentsOf: before.suffix(60))
        }
        return out.joined(separator: "\n") + "\n"
    }

    /// Il rapporto come file di testo, pronto per il foglio di condivisione.
    @MainActor
    static func file(_ state: AppState) -> URL? {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("rullino-diagnostica.txt")
        do {
            try Data(report(state).utf8).write(to: url, options: .atomic)
            return url
        } catch {
            return nil
        }
    }

    /// Chiede a iOS i suoi rapporti sulle chiusure improvvise: arrivano all'avvio dopo e finiscono nel diario.
    static func listen() {
        #if canImport(MetricKit) && !targetEnvironment(macCatalyst) && !RULLINO_ESTENSIONE
        MXMetricManager.shared.add(Listener.shared)
        #endif
    }
}

#if canImport(MetricKit) && !targetEnvironment(macCatalyst) && !RULLINO_ESTENSIONE
private final class Listener: NSObject, MXMetricManagerSubscriber {
    static let shared = Listener()

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            for crash in payload.crashDiagnostics ?? [] {
                var parts = ["chiusura improvvisa (app \(crash.applicationVersion))"]
                if let type = crash.exceptionType { parts.append("eccezione \(type)") }
                if let code = crash.exceptionCode { parts.append("codice \(code)") }
                if let signal = crash.signal { parts.append("segnale \(signal)") }
                if let reason = crash.terminationReason { parts.append(reason) }
                Diario.shared.note(parts.joined(separator: " · "))
                // i primi anelli della catena di chiamate: quanto basta per capire dove
                let tree = String(decoding: crash.callStackTree.jsonRepresentation(), as: UTF8.self)
                Diario.shared.note("catena: " + String(tree.prefix(1800)))
            }
            for hang in payload.hangDiagnostics ?? [] {
                Diario.shared.note("blocco dell'interfaccia di \(hang.hangDuration.description)")
            }
        }
    }
}
#endif
