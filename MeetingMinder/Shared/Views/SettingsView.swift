import SwiftUI

// MARK: - Settings View

/// Settings screen for configuring Google Calendar connection,
/// work calendar selection, and notification preferences.
struct SettingsView: View {
    @ObservedObject var calendarService: GoogleCalendarService
    @ObservedObject var notificationService: NotificationService
    @ObservedObject var monitorService: MeetingMonitorService

    @Environment(\.dismiss) private var dismiss
    @State private var isLoadingCalendars = false
    @State private var calendarError: String?

    var body: some View {
        NavigationStack {
            List {
                // Google Account Section
                accountSection

                // Work Calendar Selection
                if calendarService.isAuthenticated {
                    calendarSection
                }

                // Notification Settings
                notificationSection

                // Monitoring
                monitoringSection

                // About
                aboutSection
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    // MARK: - Account Section

    private var accountSection: some View {
        Section {
            if calendarService.isAuthenticated {
                HStack {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.green)
                    VStack(alignment: .leading) {
                        Text("Google Calendar Connected")
                            .font(.body)
                        Text("Signed in successfully")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button("Sign Out") {
                        calendarService.signOut()
                        monitorService.clearWorkCalendar()
                    }
                    .foregroundStyle(.red)
                    .font(.caption)
                }
            } else {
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
                            .foregroundStyle(.blue)
                        Text("Sign in with Google")
                        Spacer()
                        Image(systemName: "chevron.right")
                            .foregroundStyle(.secondary)
                    }
                }

                if let error = calendarService.authError {
                    Text(error)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
        } header: {
            Text("Google Account")
        } footer: {
            Text("MeetingMinder needs read-only access to your Google Calendar to fetch meeting times and attendee information.")
        }
    }

    // MARK: - Calendar Section

    private var calendarSection: some View {
        Section {
            // Current selection
            if let calendarName = monitorService.settings.selectedWorkCalendarName {
                HStack {
                    Image(systemName: "briefcase.fill")
                        .foregroundStyle(.blue)
                    VStack(alignment: .leading) {
                        Text("Work Calendar")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(calendarName)
                            .font(.body)
                    }
                    Spacer()
                    Button("Change") {
                        loadCalendars()
                    }
                    .font(.caption)
                }
            } else {
                Button {
                    loadCalendars()
                } label: {
                    HStack {
                        Image(systemName: "calendar.badge.plus")
                            .foregroundStyle(.orange)
                        Text("Select Work Calendar")
                        Spacer()
                        if isLoadingCalendars {
                            ProgressView()
                        } else {
                            Image(systemName: "chevron.right")
                                .foregroundStyle(.secondary)
                        }
                    }
                }
                .disabled(isLoadingCalendars)
            }

            // Calendar list
            if !calendarService.availableCalendars.isEmpty {
                ForEach(calendarService.availableCalendars) { calendar in
                    Button {
                        monitorService.selectWorkCalendar(calendar)
                    } label: {
                        HStack {
                            if let bgColor = calendar.backgroundColor {
                                Circle()
                                    .fill(Color(hex: bgColor))
                                    .frame(width: 12, height: 12)
                            }
                            VStack(alignment: .leading) {
                                Text(calendar.displayName)
                                    .font(.body)
                                    .foregroundStyle(.primary)
                                if calendar.isPrimary {
                                    Text("Primary")
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                            Spacer()
                            if calendar.id == monitorService.settings.selectedWorkCalendarID {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(.blue)
                            }
                        }
                    }
                }
            }

            if let error = calendarError {
                Text(error)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        } header: {
            Text("Work Calendar")
        } footer: {
            Text("Select the calendar that contains your work meetings. Only meetings with other attendees will trigger reminders.")
        }
    }

    // MARK: - Notification Section

    private var notificationSection: some View {
        Section {
            HStack {
                Image(systemName: notificationService.isAuthorized ? "bell.badge.fill" : "bell.slash")
                    .foregroundStyle(notificationService.isAuthorized ? .green : .red)
                Text("Notifications")
                Spacer()
                Text(notificationService.isAuthorized ? "Enabled" : "Disabled")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if !notificationService.isAuthorized {
                Button("Enable Notifications") {
                    Task {
                        await notificationService.requestAuthorization()
                    }
                }
            }

            HStack {
                Image(systemName: "bell")
                    .foregroundStyle(.blue)
                Text("Start reminder")
                Spacer()
                Text("\(monitorService.settings.startReminderMinutes) min before")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            HStack {
                Image(systemName: "bell.badge.waveform")
                    .foregroundStyle(.orange)
                Text("End reminder")
                Spacer()
                Text("\(monitorService.settings.endReminderMinutes) min before end")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("Notifications")
        } footer: {
            Text("You'll receive a notification 5 minutes before each meeting starts and 5 minutes before it ends.")
        }
    }

    // MARK: - Monitoring Section

    private var monitoringSection: some View {
        Section {
            Toggle(isOn: Binding(
                get: { monitorService.settings.isMonitoringEnabled },
                set: { monitorService.toggleMonitoring($0) }
            )) {
                HStack {
                    Image(systemName: "eye")
                        .foregroundStyle(.purple)
                    Text("Active Monitoring")
                }
            }

            if let lastSync = monitorService.lastSyncDate {
                HStack {
                    Image(systemName: "arrow.clockwise")
                        .foregroundStyle(.secondary)
                    Text("Last synced")
                    Spacer()
                    Text(lastSync.formatted(.relative(presentation: .named)))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }

            Button {
                Task { await monitorService.syncMeetings() }
            } label: {
                HStack {
                    Image(systemName: "arrow.triangle.2.circlepath")
                        .foregroundStyle(.blue)
                    Text("Sync Now")
                    Spacer()
                    if monitorService.isSyncing {
                        ProgressView()
                    }
                }
            }
            .disabled(monitorService.isSyncing || !calendarService.isAuthenticated)
        } header: {
            Text("Monitoring")
        } footer: {
            Text("MeetingMinder checks your calendar every 5 minutes for new or updated meetings.")
        }
    }

    // MARK: - About Section

    private var aboutSection: some View {
        Section {
            HStack {
                Text("Version")
                Spacer()
                Text("1.0.0")
                    .foregroundStyle(.secondary)
            }

            HStack {
                Text("Meetings tracked")
                Spacer()
                Text("\(monitorService.meetings.count)")
                    .foregroundStyle(.secondary)
            }
        } header: {
            Text("About")
        }
    }

    // MARK: - Helpers

    private func loadCalendars() {
        isLoadingCalendars = true
        calendarError = nil

        Task {
            do {
                _ = try await calendarService.fetchCalendars()
            } catch {
                calendarError = error.localizedDescription
            }
            isLoadingCalendars = false
        }
    }
}

// MARK: - Color Hex Extension

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let r, g, b: Double
        switch hex.count {
        case 6:
            r = Double((int >> 16) & 0xFF) / 255
            g = Double((int >> 8) & 0xFF) / 255
            b = Double(int & 0xFF) / 255
        default:
            r = 0; g = 0; b = 0
        }
        self.init(red: r, green: g, blue: b)
    }
}
