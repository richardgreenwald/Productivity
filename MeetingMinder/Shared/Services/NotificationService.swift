import Foundation
import UserNotifications

// MARK: - Notification Service

/// Manages local notifications for meeting start and end reminders.
/// Schedules time-based notifications 5 minutes before meetings start and end.
@MainActor
class NotificationService: ObservableObject {

    // MARK: - Published State

    @Published var isAuthorized = false

    // MARK: - Constants

    private let startReminderCategory = "MEETING_START_REMINDER"
    private let endReminderCategory = "MEETING_END_REMINDER"

    // MARK: - Initialization

    init() {
        Task {
            await checkAuthorization()
        }
    }

    // MARK: - Authorization

    /// Requests notification permission from the user
    func requestAuthorization() async -> Bool {
        do {
            let granted = try await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])
            isAuthorized = granted
            if granted {
                registerCategories()
            }
            return granted
        } catch {
            isAuthorized = false
            return false
        }
    }

    /// Checks current notification authorization status
    func checkAuthorization() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        isAuthorized = settings.authorizationStatus == .authorized
    }

    /// Registers notification categories with action buttons
    private func registerCategories() {
        let joinAction = UNNotificationAction(
            identifier: "JOIN_MEETING",
            title: "Join Meeting",
            options: .foreground
        )

        let dismissAction = UNNotificationAction(
            identifier: "DISMISS",
            title: "Dismiss",
            options: .destructive
        )

        let startCategory = UNNotificationCategory(
            identifier: startReminderCategory,
            actions: [joinAction, dismissAction],
            intentIdentifiers: [],
            options: []
        )

        let wrapUpAction = UNNotificationAction(
            identifier: "WRAP_UP",
            title: "Got it",
            options: .destructive
        )

        let endCategory = UNNotificationCategory(
            identifier: endReminderCategory,
            actions: [wrapUpAction],
            intentIdentifiers: [],
            options: []
        )

        UNUserNotificationCenter.current()
            .setNotificationCategories([startCategory, endCategory])
    }

    // MARK: - Schedule Notifications

    /// Schedules both start and end reminders for a meeting
    func scheduleReminders(for meeting: Meeting, startMinutesBefore: Int = 5, endMinutesBefore: Int = 5) {
        scheduleStartReminder(for: meeting, minutesBefore: startMinutesBefore)
        scheduleEndReminder(for: meeting, minutesBefore: endMinutesBefore)
    }

    /// Schedules a notification before the meeting starts
    private func scheduleStartReminder(for meeting: Meeting, minutesBefore: Int) {
        let reminderDate = meeting.startTime.addingTimeInterval(-Double(minutesBefore * 60))

        // Don't schedule if the reminder time has already passed
        guard reminderDate > Date() else { return }

        let content = UNMutableNotificationContent()
        content.title = "Meeting in \(minutesBefore) min"
        content.body = buildStartReminderBody(for: meeting)
        content.sound = .default
        content.categoryIdentifier = startReminderCategory
        content.threadIdentifier = meeting.id
        content.userInfo = [
            "meetingID": meeting.id,
            "meetLink": meeting.meetLink ?? "",
            "type": "start"
        ]

        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: reminderDate.timeIntervalSinceNow,
            repeats: false
        )

        let request = UNNotificationRequest(
            identifier: "start-\(meeting.id)",
            content: content,
            trigger: trigger
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Failed to schedule start reminder: \(error.localizedDescription)")
            }
        }
    }

    /// Schedules a notification before the meeting ends
    private func scheduleEndReminder(for meeting: Meeting, minutesBefore: Int) {
        let reminderDate = meeting.endTime.addingTimeInterval(-Double(minutesBefore * 60))

        // Don't schedule if the reminder time has already passed
        guard reminderDate > Date() else { return }

        // Don't schedule end reminder if meeting is too short
        guard meeting.durationMinutes > minutesBefore else { return }

        let content = UNMutableNotificationContent()
        content.title = "Meeting ends in \(minutesBefore) min"
        content.body = buildEndReminderBody(for: meeting)
        content.sound = UNNotificationSound(named: UNNotificationSoundName("gentle_chime"))
        content.categoryIdentifier = endReminderCategory
        content.threadIdentifier = meeting.id
        content.userInfo = [
            "meetingID": meeting.id,
            "type": "end"
        ]

        let trigger = UNTimeIntervalNotificationTrigger(
            timeInterval: reminderDate.timeIntervalSinceNow,
            repeats: false
        )

        let request = UNNotificationRequest(
            identifier: "end-\(meeting.id)",
            content: content,
            trigger: trigger
        )

        UNUserNotificationCenter.current().add(request) { error in
            if let error = error {
                print("Failed to schedule end reminder: \(error.localizedDescription)")
            }
        }
    }

    // MARK: - Notification Content Builders

    private func buildStartReminderBody(for meeting: Meeting) -> String {
        var body = meeting.title

        let otherAttendees = meeting.attendees.filter { !$0.isSelf }
        if !otherAttendees.isEmpty {
            let names = otherAttendees.prefix(3).map { attendee in
                attendee.displayName ?? attendee.email.components(separatedBy: "@").first ?? attendee.email
            }
            let attendeeText = names.joined(separator: ", ")
            if otherAttendees.count > 3 {
                body += "\nWith: \(attendeeText) +\(otherAttendees.count - 3) others"
            } else {
                body += "\nWith: \(attendeeText)"
            }
        }

        body += "\nDuration: \(meeting.durationMinutes) min"

        if let location = meeting.location, !location.isEmpty {
            body += "\nLocation: \(location)"
        } else if meeting.meetLink != nil {
            body += "\nVideo call available"
        }

        return body
    }

    private func buildEndReminderBody(for meeting: Meeting) -> String {
        var body = "\(meeting.title) is wrapping up."
        body += "\nTime to wrap up the discussion."

        let otherAttendees = meeting.attendees.filter { !$0.isSelf }
        if !otherAttendees.isEmpty {
            body += "\n\(otherAttendees.count) attendee\(otherAttendees.count == 1 ? "" : "s") in this meeting."
        }

        return body
    }

    // MARK: - Cancel Notifications

    /// Removes all scheduled notifications for a specific meeting
    func cancelReminders(for meetingID: String) {
        UNUserNotificationCenter.current().removePendingNotificationRequests(
            withIdentifiers: ["start-\(meetingID)", "end-\(meetingID)"]
        )
    }

    /// Removes all meeting reminder notifications
    func cancelAllReminders() {
        UNUserNotificationCenter.current().removeAllPendingNotificationRequests()
        UNUserNotificationCenter.current().removeAllDeliveredNotifications()
    }

    /// Returns the count of currently pending notifications
    func pendingNotificationCount() async -> Int {
        let requests = await UNUserNotificationCenter.current().pendingNotificationRequests()
        return requests.count
    }
}
