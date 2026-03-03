import SwiftUI
import BackgroundTasks

// MARK: - MeetingMinder App

/// Main entry point for MeetingMinder.
/// Configures background refresh to keep meeting reminders up to date
/// even when the app is not in the foreground.
@main
struct MeetingMinderApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
    }
}

// MARK: - App Delegate

/// Handles background task registration and lifecycle events.
class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {

    static let backgroundTaskIdentifier = "com.meetingminder.app.refresh"

    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        // Set notification delegate for foreground notifications
        UNUserNotificationCenter.current().delegate = self

        // Register background refresh task
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: Self.backgroundTaskIdentifier,
            using: nil
        ) { task in
            self.handleBackgroundRefresh(task: task as! BGAppRefreshTask)
        }

        return true
    }

    func applicationDidEnterBackground(_ application: UIApplication) {
        scheduleBackgroundRefresh()
    }

    // MARK: - Background Refresh

    /// Schedules a background app refresh task
    func scheduleBackgroundRefresh() {
        let request = BGAppRefreshTaskRequest(identifier: Self.backgroundTaskIdentifier)
        // Request refresh no earlier than 5 minutes from now
        request.earliestBeginDate = Date(timeIntervalSinceNow: 5 * 60)

        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            print("Could not schedule background refresh: \(error.localizedDescription)")
        }
    }

    /// Handles the background refresh: syncs calendar and reschedules notifications
    @MainActor
    func handleBackgroundRefresh(task: BGAppRefreshTask) {
        // Schedule next refresh
        scheduleBackgroundRefresh()

        let calendarService = GoogleCalendarService()
        let notificationService = NotificationService()
        let monitorService = MeetingMonitorService(
            calendarService: calendarService,
            notificationService: notificationService
        )

        // Set expiration handler
        task.expirationHandler = {
            task.setTaskCompleted(success: false)
        }

        Task {
            await monitorService.syncMeetings()
            task.setTaskCompleted(success: true)
        }
    }

    // MARK: - UNUserNotificationCenterDelegate

    /// Show notifications even when app is in the foreground
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification,
        withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        completionHandler([.banner, .sound, .badge])
    }

    /// Handle notification action taps
    func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse,
        withCompletionHandler completionHandler: @escaping () -> Void
    ) {
        let userInfo = response.notification.request.content.userInfo

        if response.actionIdentifier == "JOIN_MEETING",
           let meetLink = userInfo["meetLink"] as? String,
           !meetLink.isEmpty,
           let url = URL(string: meetLink) {
            DispatchQueue.main.async {
                UIApplication.shared.open(url)
            }
        }

        completionHandler()
    }
}
