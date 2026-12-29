import Foundation
import UserNotifications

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
}
