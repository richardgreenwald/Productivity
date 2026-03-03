import Foundation
import Combine

// MARK: - Meeting Monitor Service

/// Orchestrates calendar syncing and notification scheduling.
/// Periodically fetches meetings from Google Calendar and schedules
/// reminders 5 minutes before start and end times.
@MainActor
class MeetingMonitorService: ObservableObject {

    // MARK: - Published State

    @Published var meetings: [Meeting] = []
    @Published var isSyncing = false
    @Published var syncError: String?
    @Published var lastSyncDate: Date?
    @Published var settings: AppSettings

    // MARK: - Dependencies

    private let calendarService: GoogleCalendarService
    private let notificationService: NotificationService
    private var syncTimer: Timer?
    private var cancellables = Set<AnyCancellable>()

    // MARK: - Constants

    /// How often to re-sync with Google Calendar (in seconds)
    private let syncInterval: TimeInterval = 300 // 5 minutes

    // MARK: - Initialization

    init(calendarService: GoogleCalendarService, notificationService: NotificationService) {
        self.calendarService = calendarService
        self.notificationService = notificationService
        self.settings = AppSettings.load()
    }

    // MARK: - Monitoring Lifecycle

    /// Starts the meeting monitor: syncs immediately, then periodically
    func startMonitoring() {
        guard settings.isMonitoringEnabled,
              calendarService.isAuthenticated,
              settings.selectedWorkCalendarID != nil else {
            return
        }

        // Initial sync
        Task {
            await syncMeetings()
        }

        // Periodic sync
        stopMonitoring()
        syncTimer = Timer.scheduledTimer(withTimeInterval: syncInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.syncMeetings()
            }
        }
    }

    /// Stops periodic syncing
    func stopMonitoring() {
        syncTimer?.invalidate()
        syncTimer = nil
    }

    // MARK: - Sync

    /// Fetches meetings from Google Calendar and schedules notifications
    func syncMeetings() async {
        guard let calendarID = settings.selectedWorkCalendarID else {
            syncError = "No work calendar selected. Please select your work calendar in Settings."
            return
        }

        guard calendarService.isAuthenticated else {
            syncError = "Not signed in to Google. Please sign in."
            return
        }

        isSyncing = true
        syncError = nil

        do {
            let fetchedMeetings = try await calendarService.fetchUpcomingMeetings(calendarID: calendarID)

            // Cancel old notifications
            notificationService.cancelAllReminders()

            // Update meetings list
            meetings = fetchedMeetings.sorted { $0.startTime < $1.startTime }

            // Schedule notifications for each meeting
            for meeting in meetings {
                guard meeting.status != .cancelled else { continue }

                notificationService.scheduleReminders(
                    for: meeting,
                    startMinutesBefore: settings.startReminderMinutes,
                    endMinutesBefore: settings.endReminderMinutes
                )
            }

            lastSyncDate = Date()
            settings.lastSyncDate = lastSyncDate
            settings.save()

        } catch {
            syncError = error.localizedDescription
        }

        isSyncing = false
    }

    // MARK: - Settings Management

    /// Updates the selected work calendar
    func selectWorkCalendar(_ calendar: CalendarInfo) {
        settings.selectedWorkCalendarID = calendar.id
        settings.selectedWorkCalendarName = calendar.displayName
        settings.save()

        // Re-sync with new calendar
        Task {
            await syncMeetings()
        }

        startMonitoring()
    }

    /// Clears the selected work calendar
    func clearWorkCalendar() {
        settings.selectedWorkCalendarID = nil
        settings.selectedWorkCalendarName = nil
        settings.save()
        meetings = []
        notificationService.cancelAllReminders()
        stopMonitoring()
    }

    /// Toggles monitoring on/off
    func toggleMonitoring(_ enabled: Bool) {
        settings.isMonitoringEnabled = enabled
        settings.save()

        if enabled {
            startMonitoring()
        } else {
            stopMonitoring()
            notificationService.cancelAllReminders()
        }
    }

    // MARK: - Meeting Accessors

    /// Meetings happening right now
    var currentMeetings: [Meeting] {
        meetings.filter { $0.isInProgress }
    }

    /// Meetings coming up next (haven't started yet)
    var upcomingMeetings: [Meeting] {
        meetings.filter { $0.isUpcoming }
    }

    /// The next meeting (soonest upcoming)
    var nextMeeting: Meeting? {
        upcomingMeetings.first
    }

    /// Today's meetings only
    var todaysMeetings: [Meeting] {
        let calendar = Calendar.current
        return meetings.filter { calendar.isDateInToday($0.startTime) }
    }

    /// Tomorrow's meetings only
    var tomorrowsMeetings: [Meeting] {
        let calendar = Calendar.current
        return meetings.filter { calendar.isDateInTomorrow($0.startTime) }
    }
}
