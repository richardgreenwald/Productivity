import Foundation

// MARK: - Calendar Info

/// Represents a Google Calendar that the user has access to
struct CalendarInfo: Identifiable, Codable, Hashable {
    let id: String
    let summary: String
    let description: String?
    let isPrimary: Bool
    let accessRole: AccessRole
    let backgroundColor: String?
    let foregroundColor: String?

    /// Display name for the calendar
    var displayName: String {
        summary
    }

    enum AccessRole: String, Codable {
        case owner
        case writer
        case reader
        case freeBusyReader

        init(from rawValue: String) {
            switch rawValue {
            case "owner": self = .owner
            case "writer": self = .writer
            case "reader": self = .reader
            case "freeBusyReader": self = .freeBusyReader
            default: self = .reader
            }
        }
    }
}

// MARK: - App Settings

/// Persistent settings for the MeetingMinder app
struct AppSettings: Codable {
    var selectedWorkCalendarID: String?
    var selectedWorkCalendarName: String?
    var startReminderMinutes: Int = 5
    var endReminderMinutes: Int = 5
    var isMonitoringEnabled: Bool = true
    var lastSyncDate: Date?

    static let storageKey = "MeetingMinderSettings"

    static func load() -> AppSettings {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let settings = try? JSONDecoder().decode(AppSettings.self, from: data) else {
            return AppSettings()
        }
        return settings
    }

    func save() {
        if let data = try? JSONEncoder().encode(self) {
            UserDefaults.standard.set(data, forKey: storageKey)
        }
    }
}
