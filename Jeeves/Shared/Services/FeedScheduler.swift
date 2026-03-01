import Foundation
import Combine
#if canImport(UserNotifications)
import UserNotifications
#endif

// MARK: - Feed Scheduler

/// Schedules automatic daily feed generation at a configurable time (default 5:00 PM).
/// Also supports manual generation and checks on app launch whether a feed is overdue.
@MainActor
final class FeedScheduler: ObservableObject {

    @Published var scheduledHour: Int = 17  // 5:00 PM
    @Published var scheduledMinute: Int = 0
    @Published var isAutoScheduleEnabled: Bool = true
    @Published var nextScheduledDate: Date?

    private var timer: Timer?
    private weak var store: NewsFeedStore?

    // MARK: - Setup

    /// Attaches the scheduler to a NewsFeedStore and starts monitoring.
    func start(store: NewsFeedStore) {
        self.store = store
        loadPreferences()
        requestNotificationPermission()
        scheduleNextRun()
        checkIfFeedOverdue()
    }

    /// Stops the scheduler timer.
    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - Manual Generation

    /// Manually triggers feed generation now.
    func generateNow() async {
        guard let store = store else { return }
        await store.generateDailyFeed()
        scheduleNextRun()
        sendFeedReadyNotification()
    }

    // MARK: - Scheduling Logic

    /// Calculates and schedules the next run.
    private func scheduleNextRun() {
        timer?.invalidate()

        guard isAutoScheduleEnabled else {
            nextScheduledDate = nil
            return
        }

        let calendar = Calendar.current
        let now = Date()

        // Find the next occurrence of the scheduled time
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        components.hour = scheduledHour
        components.minute = scheduledMinute
        components.second = 0

        var targetDate = calendar.date(from: components) ?? now

        // If the time has passed today, schedule for tomorrow
        if targetDate <= now {
            targetDate = calendar.date(byAdding: .day, value: 1, to: targetDate) ?? now
        }

        nextScheduledDate = targetDate

        let interval = targetDate.timeIntervalSince(now)
        guard interval > 0 else { return }

        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in
                await self?.onScheduledTime()
            }
        }
    }

    /// Called when the scheduled time arrives.
    private func onScheduledTime() async {
        guard let store = store else { return }

        // Generate the feed
        await store.generateDailyFeed()

        // Notify the user
        sendFeedReadyNotification()

        // Schedule the next run
        scheduleNextRun()
    }

    /// Checks on startup whether we missed a scheduled feed today.
    private func checkIfFeedOverdue() {
        guard let store = store, isAutoScheduleEnabled else { return }

        let calendar = Calendar.current
        let now = Date()

        // Build today's scheduled time
        var components = calendar.dateComponents([.year, .month, .day], from: now)
        components.hour = scheduledHour
        components.minute = scheduledMinute
        let todayScheduled = calendar.date(from: components) ?? now

        // If we're past the scheduled time and haven't generated today's feed
        if now > todayScheduled && !store.hasTodaysFeed {
            Task {
                await store.generateDailyFeed()
                sendFeedReadyNotification()
            }
        }
    }

    // MARK: - Schedule Configuration

    /// Updates the scheduled time and reschedules.
    func updateSchedule(hour: Int, minute: Int) {
        scheduledHour = hour
        scheduledMinute = minute
        savePreferences()
        scheduleNextRun()
    }

    func toggleAutoSchedule() {
        isAutoScheduleEnabled.toggle()
        savePreferences()
        if isAutoScheduleEnabled {
            scheduleNextRun()
        } else {
            stop()
            nextScheduledDate = nil
        }
    }

    // MARK: - Notifications

    private func requestNotificationPermission() {
        #if canImport(UserNotifications)
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { _, _ in }
        #endif
    }

    private func sendFeedReadyNotification() {
        #if canImport(UserNotifications)
        let content = UNMutableNotificationContent()
        content.title = "Daily News Feed Ready"
        content.body = "Your curated topic feed has been generated. Tap to review today's stories."
        content.sound = .default

        let request = UNNotificationRequest(
            identifier: "daily-feed-\(Date().timeIntervalSince1970)",
            content: content,
            trigger: nil  // Deliver immediately
        )

        UNUserNotificationCenter.current().add(request)
        #endif
    }

    // MARK: - Preferences Persistence

    private let prefsKey = "com.jeeves.feedScheduler"

    private func savePreferences() {
        let prefs: [String: Any] = [
            "hour": scheduledHour,
            "minute": scheduledMinute,
            "autoEnabled": isAutoScheduleEnabled,
        ]
        UserDefaults.standard.set(prefs, forKey: prefsKey)
    }

    private func loadPreferences() {
        guard let prefs = UserDefaults.standard.dictionary(forKey: prefsKey) else { return }
        scheduledHour = prefs["hour"] as? Int ?? 17
        scheduledMinute = prefs["minute"] as? Int ?? 0
        isAutoScheduleEnabled = prefs["autoEnabled"] as? Bool ?? true
    }

    // MARK: - Display Helpers

    var scheduledTimeDescription: String {
        let formatter = DateFormatter()
        formatter.dateFormat = "h:mm a"
        var components = DateComponents()
        components.hour = scheduledHour
        components.minute = scheduledMinute
        let date = Calendar.current.date(from: components) ?? Date()
        return formatter.string(from: date)
    }

    var nextRunDescription: String {
        guard let next = nextScheduledDate else { return "Not scheduled" }
        return next.relativeDescription + " at " + next.timeDescription
    }
}
