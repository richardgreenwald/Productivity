import Foundation
import UserNotifications

/// Thin wrapper around UNUserNotificationCenter for new-pitch alerts.
enum AssignmentDeskNotifier {

    static func requestPermissionIfNeeded() async {
        let center = UNUserNotificationCenter.current()
        let settings = await center.notificationSettings()
        switch settings.authorizationStatus {
        case .notDetermined:
            _ = try? await center.requestAuthorization(options: [.alert, .sound, .badge])
        default:
            break
        }
    }

    static func postNewPitchesAvailable(count: Int) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = "Assignment Desk"
        content.subtitle = "\(count) fresh pitches ready"
        content.body = "Open Jeeves → Assignment Desk to read this week's ideas."
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "assignment-desk-new-\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        center.add(request, withCompletionHandler: nil)
    }

    static func postRunFailed(message: String) {
        let center = UNUserNotificationCenter.current()
        let content = UNMutableNotificationContent()
        content.title = "Assignment Desk — run failed"
        content.body = message
        content.sound = .default

        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        let request = UNNotificationRequest(
            identifier: "assignment-desk-failure-\(UUID().uuidString)",
            content: content,
            trigger: trigger
        )
        center.add(request, withCompletionHandler: nil)
    }
}
