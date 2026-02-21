import SwiftUI

/// Settings screen for managing source connections, sync, and calendar export.
struct SettingsScreen: View {
    @ObservedObject var store: TaskStore
    @ObservedObject var appleService: AppleRemindersService
    @ObservedObject var microsoftService: MicrosoftToDoService
    @ObservedObject var syncEngine: SyncEngine
    @ObservedObject var calendarServer: CalendarServer

    @State private var showingCalendarURL = false

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                // Header
                HStack {
                    Text("Settings")
                        .font(.system(size: 26, weight: .bold))
                        .foregroundColor(.textPrimary)
                    Spacer()
                }

                // Apple Reminders
                sourceCard(
                    title: "Apple Reminders",
                    icon: "list.bullet",
                    iconColor: .red,
                    isConnected: appleService.isAuthorized,
                    statusText: appleService.isAuthorized
                        ? "\(appleService.availableLists.count) lists available"
                        : "Not connected",
                    connectAction: connectAppleReminders,
                    disconnectAction: nil
                )

                // Microsoft To Do
                sourceCard(
                    title: "Microsoft To Do",
                    icon: "checkmark.circle",
                    iconColor: .blue,
                    isConnected: microsoftService.isAuthenticated,
                    statusText: microsoftService.isAuthenticated
                        ? "\(microsoftService.availableLists.count) lists available"
                        : "Not connected",
                    connectAction: connectMicrosoftToDo,
                    disconnectAction: microsoftService.isAuthenticated ? microsoftService.signOut : nil
                )

                Divider()

                // Sync Settings
                syncSection

                Divider()

                // Calendar Export
                calendarExportSection

                Divider()

                // About
                aboutSection

                Spacer()
            }
            .padding(24)
        }
        .background(Color.surfaceBackground)
    }

    // MARK: - Source Card

    private func sourceCard(
        title: String,
        icon: String,
        iconColor: Color,
        isConnected: Bool,
        statusText: String,
        connectAction: @escaping () -> Void,
        disconnectAction: (() -> Void)?
    ) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.system(size: 20, weight: .medium))
                    .foregroundColor(iconColor)
                    .frame(width: 36, height: 36)
                    .background(iconColor.opacity(0.12))
                    .cornerRadius(8)

                VStack(alignment: .leading, spacing: 2) {
                    Text(title)
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundColor(.textPrimary)

                    HStack(spacing: 6) {
                        Circle()
                            .fill(isConnected ? Color.green : Color.textTertiary)
                            .frame(width: 6, height: 6)
                        Text(statusText)
                            .font(.system(size: 13))
                            .foregroundColor(.textSecondary)
                    }
                }

                Spacer()

                if isConnected {
                    if let disconnect = disconnectAction {
                        Button("Disconnect") {
                            disconnect()
                        }
                        .buttonStyle(.plain)
                        .font(.system(size: 13))
                        .foregroundColor(.red)
                    }
                } else {
                    Button("Connect") {
                        connectAction()
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.jeevesBlue)
                    .controlSize(.small)
                }
            }
        }
        .padding(16)
        .background(Color.cardBackground)
        .cornerRadius(12)
        .shadow(color: .black.opacity(0.04), radius: 4, x: 0, y: 2)
    }

    // MARK: - Sync Section

    private var syncSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Sync")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.textPrimary)

            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Last synced")
                        .font(.system(size: 13))
                        .foregroundColor(.textSecondary)

                    if let lastSync = syncEngine.lastSyncDate {
                        Text(lastSync.relativeDescription + " at " + lastSync.timeDescription)
                            .font(.system(size: 14, weight: .medium))
                            .foregroundColor(.textPrimary)
                    } else {
                        Text("Never")
                            .font(.system(size: 14))
                            .foregroundColor(.textTertiary)
                    }
                }

                Spacer()

                Button {
                    Task { await syncEngine.syncAll() }
                } label: {
                    if syncEngine.isSyncing {
                        ProgressView()
                            .controlSize(.small)
                    } else {
                        Label("Sync Now", systemImage: "arrow.triangle.2.circlepath")
                            .font(.system(size: 13, weight: .medium))
                    }
                }
                .buttonStyle(.borderedProminent)
                .tint(.jeevesBlue)
                .controlSize(.small)
                .disabled(syncEngine.isSyncing)
            }

            if let error = syncEngine.syncError {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundColor(.priorityMedium)
                    Text(error)
                        .font(.system(size: 12))
                        .foregroundColor(.textSecondary)
                }
            }
        }
    }

    // MARK: - Calendar Export

    private var calendarExportSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Calendar Export")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.textPrimary)

            Text("Subscribe to your tasks as a calendar in Outlook, Google Calendar, or any app that supports ICS feeds.")
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)

            HStack(spacing: 12) {
                if calendarServer.isRunning {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Calendar URL")
                            .font(.system(size: 12))
                            .foregroundColor(.textTertiary)

                        Text(calendarServer.subscriptionURL)
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(.jeevesBlue)
                            .textSelection(.enabled)
                    }

                    Spacer()

                    Button {
                        #if os(macOS)
                        NSPasteboard.general.clearContents()
                        NSPasteboard.general.setString(calendarServer.subscriptionURL, forType: .string)
                        #else
                        UIPasteboard.general.string = calendarServer.subscriptionURL
                        #endif
                    } label: {
                        Label("Copy URL", systemImage: "doc.on.doc")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)

                    Button {
                        calendarServer.stop()
                    } label: {
                        Text("Stop Server")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.red)
                } else {
                    Button {
                        calendarServer.start(store: store)
                    } label: {
                        Label("Start Calendar Server", systemImage: "calendar.badge.plus")
                            .font(.system(size: 13, weight: .medium))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.jeevesBlue)
                    .controlSize(.small)

                    Spacer()

                    // Export to file
                    Button {
                        exportICSFile()
                    } label: {
                        Label("Export .ics File", systemImage: "square.and.arrow.up")
                            .font(.system(size: 13))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            }

            // Port configuration
            HStack(spacing: 8) {
                Text("Server Port:")
                    .font(.system(size: 12))
                    .foregroundColor(.textSecondary)

                TextField("Port", value: $calendarServer.port, format: .number)
                    .font(.system(size: 12, design: .monospaced))
                    .textFieldStyle(.roundedBorder)
                    .frame(width: 80)
            }
        }
    }

    // MARK: - About

    private var aboutSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("Jeeves")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.textPrimary)

            Text("A unified task manager that brings together Apple Reminders and Microsoft To Do in a beautiful, Things 3-inspired interface.")
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)

            HStack {
                Text("Version 1.0.0")
                    .font(.system(size: 12))
                    .foregroundColor(.textTertiary)

                Spacer()

                Text("Total tasks: \(store.tasks.count)")
                    .font(.system(size: 12))
                    .foregroundColor(.textTertiary)
            }
        }
    }

    // MARK: - Actions

    private func connectAppleReminders() {
        Task {
            let granted = await appleService.requestAccess()
            if granted {
                appleService.fetchLists()
                await syncEngine.syncAppleReminders()
            }
        }
    }

    private func connectMicrosoftToDo() {
        Task {
            do {
                try await microsoftService.authenticate()
                try await microsoftService.fetchLists()
                await syncEngine.syncMicrosoftToDo()
            } catch {
                print("[Settings] Microsoft auth failed: \(error)")
            }
        }
    }

    private func exportICSFile() {
        let tasks = store.tasks.filter { !$0.isTrashed }
        if let url = ICSExporter.writeICSFile(tasks: tasks) {
            #if os(macOS)
            NSWorkspace.shared.selectFile(url.path, inFileViewerRootedAtPath: url.deletingLastPathComponent().path)
            #endif
        }
    }
}
