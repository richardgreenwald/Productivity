import Foundation

// MARK: - Date Extensions for Meeting Display

extension Date {
    /// Returns a human-readable relative time string
    var meetingTimeDescription: String {
        let calendar = Calendar.current
        let now = Date()
        let components = calendar.dateComponents([.hour, .minute], from: now, to: self)

        if let hours = components.hour, let minutes = components.minute {
            if hours == 0 && minutes <= 0 {
                return "now"
            } else if hours == 0 {
                return "in \(minutes) min"
            } else if minutes == 0 {
                return "in \(hours)h"
            } else {
                return "in \(hours)h \(minutes)m"
            }
        }
        return formatted(date: .omitted, time: .shortened)
    }

    /// Returns time formatted for meeting display (e.g., "2:30 PM")
    var meetingTimeFormatted: String {
        formatted(date: .omitted, time: .shortened)
    }

    /// Returns date formatted for meeting headers (e.g., "Today", "Tomorrow", "Wed, Mar 5")
    var meetingDateHeader: String {
        let calendar = Calendar.current
        if calendar.isDateInToday(self) {
            return "Today"
        } else if calendar.isDateInTomorrow(self) {
            return "Tomorrow"
        } else {
            let formatter = DateFormatter()
            formatter.dateFormat = "EEE, MMM d"
            return formatter.string(from: self)
        }
    }

    /// Whether this date is within the next N minutes
    func isWithinMinutes(_ minutes: Int) -> Bool {
        let now = Date()
        let target = now.addingTimeInterval(Double(minutes * 60))
        return self >= now && self <= target
    }

    /// Minutes from now (positive = future, negative = past)
    var minutesFromNow: Int {
        Int(timeIntervalSinceNow / 60)
    }
}
