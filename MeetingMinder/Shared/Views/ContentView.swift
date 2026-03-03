import SwiftUI

// MARK: - Content View

/// Root view of the MeetingMinder app.
/// Shows upcoming meetings, current meeting status, and navigation to settings.
struct ContentView: View {
    @StateObject private var calendarService = GoogleCalendarService()
    @StateObject private var notificationService = NotificationService()
    @StateObject private var monitorService: MeetingMonitorService

    @State private var showingSettings = false

    init() {
        let calendar = GoogleCalendarService()
        let notifications = NotificationService()
        let monitor = MeetingMonitorService(
            calendarService: calendar,
            notificationService: notifications
        )
        _calendarService = StateObject(wrappedValue: calendar)
        _notificationService = StateObject(wrappedValue: notifications)
        _monitorService = StateObject(wrappedValue: monitor)
    }

    var body: some View {
        NavigationStack {
            ZStack {
                Color(.systemGroupedBackground)
                    .ignoresSafeArea()

                if !calendarService.isAuthenticated {
                    onboardingView
                } else if monitorService.settings.selectedWorkCalendarID == nil {
                    calendarSelectionPrompt
                } else {
                    meetingListContent
                }
            }
            .navigationTitle("MeetingMinder")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "gear")
                    }
                }

                if calendarService.isAuthenticated && monitorService.settings.selectedWorkCalendarID != nil {
                    ToolbarItem(placement: .topBarTrailing) {
                        Button {
                            Task { await monitorService.syncMeetings() }
                        } label: {
                            if monitorService.isSyncing {
                                ProgressView()
                            } else {
                                Image(systemName: "arrow.clockwise")
                            }
                        }
                        .disabled(monitorService.isSyncing)
                    }
                }
            }
            .sheet(isPresented: $showingSettings) {
                SettingsView(
                    calendarService: calendarService,
                    notificationService: notificationService,
                    monitorService: monitorService
                )
            }
            .onAppear {
                Task {
                    await notificationService.requestAuthorization()
                    monitorService.startMonitoring()
                }
            }
        }
    }

    // MARK: - Onboarding

    private var onboardingView: some View {
        VStack(spacing: 24) {
            Spacer()

            Image(systemName: "calendar.badge.clock")
                .font(.system(size: 80))
                .foregroundStyle(.blue)

            Text("MeetingMinder")
                .font(.largeTitle.bold())

            Text("Never be late to a meeting.\nNever run over time.")
                .font(.title3)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            VStack(alignment: .leading, spacing: 12) {
                featureRow(icon: "bell.badge", text: "5-minute start reminders")
                featureRow(icon: "clock.badge.exclamationmark", text: "5-minute end warnings")
                featureRow(icon: "person.2", text: "Only multi-person meetings")
                featureRow(icon: "briefcase", text: "Work calendar only")
            }
            .padding()
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16))

            Button {
                Task {
                    do {
                        try await calendarService.signIn()
                    } catch {
                        calendarService.authError = error.localizedDescription
                    }
                }
            } label: {
                HStack {
                    Image(systemName: "person.badge.key")
                    Text("Sign in with Google")
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding()
                .background(.blue)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
            .padding(.horizontal, 40)

            if let error = calendarService.authError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .padding(.horizontal)
            }

            Spacer()
        }
        .padding()
    }

    private func featureRow(icon: String, text: String) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(.blue)
                .frame(width: 30)
            Text(text)
                .font(.body)
        }
    }

    // MARK: - Calendar Selection Prompt

    private var calendarSelectionPrompt: some View {
        VStack(spacing: 20) {
            Spacer()

            Image(systemName: "briefcase")
                .font(.system(size: 60))
                .foregroundStyle(.orange)

            Text("Select Your Work Calendar")
                .font(.title2.bold())

            Text("Choose the Google Calendar that contains your work meetings.")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)

            Button {
                showingSettings = true
            } label: {
                HStack {
                    Image(systemName: "calendar.badge.plus")
                    Text("Choose Calendar")
                }
                .font(.headline)
                .padding()
                .background(.blue)
                .foregroundStyle(.white)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }

            Spacer()
        }
        .padding()
    }

    // MARK: - Meeting List Content

    private var meetingListContent: some View {
        ScrollView {
            VStack(spacing: 16) {
                // Status Card
                statusCard

                // Sync Error
                if let error = monitorService.syncError {
                    errorBanner(error)
                }

                // Current Meetings
                if !monitorService.currentMeetings.isEmpty {
                    meetingSection(
                        title: "Happening Now",
                        icon: "record.circle",
                        iconColor: .red,
                        meetings: monitorService.currentMeetings
                    )
                }

                // Today's Upcoming
                let todayUpcoming = monitorService.todaysMeetings.filter { $0.isUpcoming }
                if !todayUpcoming.isEmpty {
                    meetingSection(
                        title: "Coming Up Today",
                        icon: "clock",
                        iconColor: .blue,
                        meetings: todayUpcoming
                    )
                }

                // Tomorrow's Meetings
                if !monitorService.tomorrowsMeetings.isEmpty {
                    meetingSection(
                        title: "Tomorrow",
                        icon: "sunrise",
                        iconColor: .orange,
                        meetings: monitorService.tomorrowsMeetings
                    )
                }

                // Empty State
                if monitorService.meetings.isEmpty && !monitorService.isSyncing {
                    emptyState
                }
            }
            .padding()
        }
        .refreshable {
            await monitorService.syncMeetings()
        }
    }

    // MARK: - Status Card

    private var statusCard: some View {
        VStack(spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(monitorService.settings.isMonitoringEnabled ? .green : .gray)
                            .frame(width: 8, height: 8)
                        Text(monitorService.settings.isMonitoringEnabled ? "Monitoring Active" : "Monitoring Paused")
                            .font(.subheadline.bold())
                    }

                    if let calendarName = monitorService.settings.selectedWorkCalendarName {
                        Text(calendarName)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Spacer()

                if let nextMeeting = monitorService.nextMeeting,
                   let timeUntil = nextMeeting.timeUntilStart {
                    VStack(alignment: .trailing, spacing: 2) {
                        Text("Next meeting")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(formatTimeInterval(timeUntil))
                            .font(.subheadline.bold())
                            .foregroundStyle(.blue)
                    }
                }
            }

            if let lastSync = monitorService.lastSyncDate {
                HStack {
                    Spacer()
                    Text("Last synced \(lastSync.formatted(.relative(presentation: .named)))")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding()
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 12))
    }

    // MARK: - Meeting Section

    private func meetingSection(title: String, icon: String, iconColor: Color, meetings: [Meeting]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: icon)
                    .foregroundStyle(iconColor)
                Text(title)
                    .font(.headline)
            }
            .padding(.horizontal, 4)

            ForEach(meetings) { meeting in
                MeetingRowView(meeting: meeting)
            }
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        VStack(spacing: 12) {
            Image(systemName: "calendar.badge.checkmark")
                .font(.system(size: 48))
                .foregroundStyle(.green)

            Text("All Clear")
                .font(.title3.bold())

            Text("No upcoming meetings with others.\nEnjoy your focus time!")
                .font(.body)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .padding(.vertical, 40)
    }

    // MARK: - Error Banner

    private func errorBanner(_ message: String) -> some View {
        HStack {
            Image(systemName: "exclamationmark.triangle")
                .foregroundStyle(.orange)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer()
            Button("Retry") {
                Task { await monitorService.syncMeetings() }
            }
            .font(.caption.bold())
        }
        .padding()
        .background(.orange.opacity(0.1), in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: - Helpers

    private func formatTimeInterval(_ interval: TimeInterval) -> String {
        let totalMinutes = Int(interval / 60)
        if totalMinutes < 60 {
            return "in \(totalMinutes) min"
        }
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        if minutes == 0 {
            return "in \(hours)h"
        }
        return "in \(hours)h \(minutes)m"
    }
}
