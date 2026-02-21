import Foundation

/// Generates an ICS (iCalendar) feed from tasks, suitable for subscribing in Outlook or other calendar apps.
struct ICSExporter {

    /// Generates a full ICS calendar string from the given tasks.
    /// Each task with a due date becomes a VTODO; tasks without due dates are VTODO with no DTSTART.
    /// Optionally includes VEVENT entries for tasks with due dates to display on calendar views.
    static func generateICS(
        tasks: [UnifiedTask],
        calendarName: String = "Jeeves Tasks",
        includeEvents: Bool = true
    ) -> String {
        var lines: [String] = []

        lines.append("BEGIN:VCALENDAR")
        lines.append("VERSION:2.0")
        lines.append("PRODID:-//Jeeves//Task Manager//EN")
        lines.append("X-WR-CALNAME:\(calendarName)")
        lines.append("METHOD:PUBLISH")
        lines.append("CALSCALE:GREGORIAN")

        let formatter = ICSDateFormatter()

        for task in tasks where !task.isTrashed {
            // VTODO component
            lines.append("BEGIN:VTODO")
            lines.append("UID:\(task.id.uuidString)@jeeves.app")
            lines.append("DTSTAMP:\(formatter.format(Date()))")
            lines.append("CREATED:\(formatter.format(task.createdDate))")
            lines.append("LAST-MODIFIED:\(formatter.format(task.modifiedDate))")
            lines.append("SUMMARY:\(escapeICS(task.title))")

            if !task.notes.isEmpty {
                lines.append("DESCRIPTION:\(escapeICS(task.notes))")
            }

            if let dueDate = task.dueDate {
                lines.append("DUE:\(formatter.format(dueDate))")
            }

            if let startDate = task.startDate {
                lines.append("DTSTART:\(formatter.format(startDate))")
            }

            let status: String
            if task.isCompleted {
                status = "COMPLETED"
                if let completedDate = task.completedDate {
                    lines.append("COMPLETED:\(formatter.format(completedDate))")
                }
            } else {
                status = "NEEDS-ACTION"
            }
            lines.append("STATUS:\(status)")

            switch task.priority {
            case .high: lines.append("PRIORITY:1")
            case .medium: lines.append("PRIORITY:5")
            case .low: lines.append("PRIORITY:9")
            case .none: break
            }

            if !task.tags.isEmpty {
                lines.append("CATEGORIES:\(task.tags.joined(separator: ","))")
            }

            if let recurrence = task.recurrence {
                lines.append("RRULE:\(buildRRule(recurrence))")
            }

            lines.append("END:VTODO")

            // VEVENT component for calendar display (tasks with due dates only)
            if includeEvents, let dueDate = task.dueDate, !task.isCompleted {
                lines.append("BEGIN:VEVENT")
                lines.append("UID:event-\(task.id.uuidString)@jeeves.app")
                lines.append("DTSTAMP:\(formatter.format(Date()))")
                lines.append("DTSTART;VALUE=DATE:\(formatter.formatDateOnly(dueDate))")
                lines.append("DTEND;VALUE=DATE:\(formatter.formatDateOnly(dueDate))")
                lines.append("SUMMARY:\(escapeICS(task.title))")

                if !task.notes.isEmpty {
                    lines.append("DESCRIPTION:\(escapeICS(task.notes))")
                }

                switch task.priority {
                case .high: lines.append("PRIORITY:1")
                case .medium: lines.append("PRIORITY:5")
                case .low: lines.append("PRIORITY:9")
                case .none: break
                }

                lines.append("TRANSP:TRANSPARENT")
                lines.append("END:VEVENT")
            }
        }

        lines.append("END:VCALENDAR")
        return lines.joined(separator: "\r\n")
    }

    /// Generates ICS data as UTF-8 encoded Data.
    static func generateICSData(tasks: [UnifiedTask], calendarName: String = "Jeeves Tasks") -> Data {
        generateICS(tasks: tasks, calendarName: calendarName).data(using: .utf8) ?? Data()
    }

    /// Writes ICS to a file and returns the file URL.
    static func writeICSFile(tasks: [UnifiedTask], calendarName: String = "Jeeves Tasks") -> URL? {
        let data = generateICSData(tasks: tasks, calendarName: calendarName)
        let filename = "jeeves-tasks.ics"

        let directory: URL
        if let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first {
            directory = docs
        } else {
            directory = FileManager.default.temporaryDirectory
        }

        let fileURL = directory.appendingPathComponent(filename)
        do {
            try data.write(to: fileURL)
            return fileURL
        } catch {
            print("[ICSExporter] Failed to write ICS file: \(error)")
            return nil
        }
    }

    // MARK: - Helpers

    private static func escapeICS(_ text: String) -> String {
        text
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: ";", with: "\\;")
            .replacingOccurrences(of: ",", with: "\\,")
            .replacingOccurrences(of: "\n", with: "\\n")
    }

    private static func buildRRule(_ recurrence: RecurrenceRule) -> String {
        let freq: String
        switch recurrence.frequency {
        case .daily: freq = "DAILY"
        case .weekly: freq = "WEEKLY"
        case .monthly: freq = "MONTHLY"
        case .yearly: freq = "YEARLY"
        }
        return "FREQ=\(freq);INTERVAL=\(recurrence.interval)"
    }
}

// MARK: - ICS Date Formatter

struct ICSDateFormatter {
    private let utcFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd'T'HHmmss'Z'"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    private let dateOnlyFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "yyyyMMdd"
        f.timeZone = TimeZone(identifier: "UTC")
        return f
    }()

    func format(_ date: Date) -> String {
        utcFormatter.string(from: date)
    }

    func formatDateOnly(_ date: Date) -> String {
        dateOnlyFormatter.string(from: date)
    }
}
