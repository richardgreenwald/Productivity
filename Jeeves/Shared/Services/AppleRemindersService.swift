import Foundation
#if canImport(EventKit)
import EventKit
#endif

/// Service for reading/writing tasks from Apple Reminders via EventKit.
final class AppleRemindersService: ObservableObject {
    #if canImport(EventKit)
    private let eventStore = EKEventStore()
    #endif
    @Published var isAuthorized = false
    @Published var availableLists: [ReminderList] = []

    struct ReminderList: Identifiable, Hashable {
        let id: String
        let title: String
        let color: String?
    }

    // MARK: - Authorization

    func requestAccess() async -> Bool {
        #if canImport(EventKit)
        do {
            let granted: Bool
            if #available(macOS 14.0, iOS 17.0, *) {
                granted = try await eventStore.requestFullAccessToReminders()
            } else {
                granted = try await eventStore.requestAccess(to: .reminder)
            }
            await MainActor.run { self.isAuthorized = granted }
            return granted
        } catch {
            print("[AppleReminders] Access request failed: \(error)")
            return false
        }
        #else
        return false
        #endif
    }

    // MARK: - Fetch Lists

    func fetchLists() {
        #if canImport(EventKit)
        guard isAuthorized else { return }
        let calendars = eventStore.calendars(for: .reminder)
        availableLists = calendars.map { cal in
            ReminderList(
                id: cal.calendarIdentifier,
                title: cal.title,
                color: nil
            )
        }
        #endif
    }

    // MARK: - Fetch Tasks

    func fetchTasks(from listIDs: [String]? = nil) async -> [UnifiedTask] {
        #if canImport(EventKit)
        guard isAuthorized else { return [] }

        let calendars: [EKCalendar]
        if let listIDs = listIDs {
            calendars = eventStore.calendars(for: .reminder).filter { listIDs.contains($0.calendarIdentifier) }
        } else {
            calendars = eventStore.calendars(for: .reminder)
        }

        let predicate = eventStore.predicateForReminders(in: calendars)

        return await withCheckedContinuation { continuation in
            eventStore.fetchReminders(matching: predicate) { reminders in
                let tasks = (reminders ?? []).map { reminder -> UnifiedTask in
                    self.convertToUnifiedTask(reminder)
                }
                continuation.resume(returning: tasks)
            }
        }
        #else
        return []
        #endif
    }

    #if canImport(EventKit)
    private func convertToUnifiedTask(_ reminder: EKReminder) -> UnifiedTask {
        let dueDate: Date? = reminder.dueDateComponents?.date
        let startDate: Date? = reminder.startDateComponents?.date

        let schedule: TaskSchedule
        if let start = startDate {
            if Calendar.current.isDateInToday(start) {
                schedule = .today
            } else if start > Date() {
                schedule = .upcoming(start)
            } else {
                schedule = .anytime
            }
        } else {
            schedule = .inbox
        }

        let priority: TaskPriority
        switch reminder.priority {
        case 1...3: priority = .high
        case 4...6: priority = .medium
        case 7...9: priority = .low
        default: priority = .none
        }

        return UnifiedTask(
            title: reminder.title ?? "",
            notes: reminder.notes ?? "",
            isCompleted: reminder.isCompleted,
            completedDate: reminder.completionDate,
            createdDate: reminder.creationDate ?? Date(),
            modifiedDate: reminder.lastModifiedDate ?? Date(),
            dueDate: dueDate,
            startDate: startDate,
            schedule: schedule,
            priority: priority,
            source: .appleReminders,
            sourceID: reminder.calendarItemIdentifier,
            sourceListID: reminder.calendar?.calendarIdentifier
        )
    }
    #endif

    // MARK: - Update Task

    func updateTask(_ task: UnifiedTask) async throws {
        #if canImport(EventKit)
        guard isAuthorized, let sourceID = task.sourceID else { return }
        guard let reminder = eventStore.calendarItem(withIdentifier: sourceID) as? EKReminder else { return }

        reminder.title = task.title
        reminder.notes = task.notes.isEmpty ? nil : task.notes
        reminder.isCompleted = task.isCompleted

        if let dueDate = task.dueDate {
            reminder.dueDateComponents = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: dueDate
            )
        } else {
            reminder.dueDateComponents = nil
        }

        switch task.priority {
        case .high: reminder.priority = 1
        case .medium: reminder.priority = 5
        case .low: reminder.priority = 9
        case .none: reminder.priority = 0
        }

        try eventStore.save(reminder, commit: true)
        #endif
    }

    // MARK: - Create Task

    func createTask(_ task: UnifiedTask, inList listID: String?) async throws -> String? {
        #if canImport(EventKit)
        guard isAuthorized else { return nil }

        let reminder = EKReminder(eventStore: eventStore)
        reminder.title = task.title
        reminder.notes = task.notes.isEmpty ? nil : task.notes

        if let listID = listID,
           let calendar = eventStore.calendars(for: .reminder).first(where: { $0.calendarIdentifier == listID }) {
            reminder.calendar = calendar
        } else {
            reminder.calendar = eventStore.defaultCalendarForNewReminders()
        }

        if let dueDate = task.dueDate {
            reminder.dueDateComponents = Calendar.current.dateComponents(
                [.year, .month, .day, .hour, .minute],
                from: dueDate
            )
        }

        switch task.priority {
        case .high: reminder.priority = 1
        case .medium: reminder.priority = 5
        case .low: reminder.priority = 9
        case .none: reminder.priority = 0
        }

        try eventStore.save(reminder, commit: true)
        return reminder.calendarItemIdentifier
        #else
        return nil
        #endif
    }
}
