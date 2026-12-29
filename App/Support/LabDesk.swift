import Foundation
import UserNotifications
#if canImport(ActivityKit) && !targetEnvironment(macCatalyst) && !RULLINO_ESTENSIONE
import ActivityKit
#endif

/// Il banco del laboratorio: l'avviso che arriva quando le fotografie sono pronte da ritirare.
enum LabDesk {
    /// Nelle prove automatiche non si chiedono permessi e non si mandano avvisi.
    static var muted = false

    /// Chiede di poter avvisare. Se la risposta è no, l'attesa funziona lo stesso: manca solo l'avviso.
    static func ask() {
        guard !muted else { return }
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    static func schedule(roll: Roll, at date: Date) {
        guard !muted else { return }
        let content = UNMutableNotificationContent()
        content.title = tr("Le fotografie sono pronte")
        let film = Films.get(roll.filmID).map { Names.film($0) } ?? tr("rullino")
        content.body = tr("Il laboratorio ha sviluppato il tuo %@: passa a ritirarle.", film)
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, date.timeIntervalSinceNow), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: "lab-\(roll.id.uuidString)", content: content, trigger: trigger))
    }

    static func cancelAll() {
        guard !muted else { return }
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
    }

    /// Il tagliando: resta sulla schermata di blocco finché il rullino è via, con l'ora del ritiro e il tempo che manca.
    /// Lo disegna l'estensione dei comandi, che chiede iOS 18.
    static func receipt(roll: Roll, film: String, ready: Date) {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst) && !RULLINO_ESTENSIONE
        guard !muted, #available(iOS 18.0, *), ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        // iOS tiene un'attività in corso otto ore al massimo: per «domattina» restano l'avviso e il widget
        guard ready.timeIntervalSinceNow < 8 * 3600 - 300 else { return }
        let id = roll.id.uuidString
        guard !Activity<AttesaLaboratorio>.activities.contains(where: { $0.attributes.rullino == id }) else { return }
        let attributes = AttesaLaboratorio(rullino: id, busta: roll.ticket, pellicola: film, pose: roll.exposed, consegna: Date())
        let content = ActivityContent(state: AttesaLaboratorio.ContentState(ritiro: ready), staleDate: ready)
        _ = try? Activity<AttesaLaboratorio>.request(attributes: attributes, content: content, pushType: nil)
        #endif
    }

    /// Ritirate le fotografie, il tagliando si butta. Restano quelli dei rullini che sono ancora via.
    static func clearReceipts(keeping waiting: Set<UUID>) {
        #if canImport(ActivityKit) && !targetEnvironment(macCatalyst) && !RULLINO_ESTENSIONE
        guard !muted, #available(iOS 18.0, *) else { return }
        let keep = Set(waiting.map(\.uuidString))
        Task {
            for activity in Activity<AttesaLaboratorio>.activities where !keep.contains(activity.attributes.rullino) {
                await activity.end(nil, dismissalPolicy: .immediate)
            }
        }
        #endif
    }
}
