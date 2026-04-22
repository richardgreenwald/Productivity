import Foundation

/// User-editable configuration for the Assignment Desk module.
struct AssignmentDeskSettings: Codable, Equatable {
    var beats: [Beat]
    var publications: [TargetPublication]
    var schedule: DeliverySchedule
    var voiceDescription: String
    var modelPreference: ModelChoice
    var notifyOnMacOS: Bool
    var autoRunEnabled: Bool
    var lastRunAt: Date?
    var nextScheduledAt: Date?
    var hasAPIKey: Bool

    init(
        beats: [Beat] = Beat.defaults,
        publications: [TargetPublication] = TargetPublication.defaults,
        schedule: DeliverySchedule = .fridayMorning,
        voiceDescription: String = AssignmentDeskSettings.defaultVoice,
        modelPreference: ModelChoice = .opus,
        notifyOnMacOS: Bool = true,
        autoRunEnabled: Bool = true,
        lastRunAt: Date? = nil,
        nextScheduledAt: Date? = nil,
        hasAPIKey: Bool = false
    ) {
        self.beats = beats
        self.publications = publications
        self.schedule = schedule
        self.voiceDescription = voiceDescription
        self.modelPreference = modelPreference
        self.notifyOnMacOS = notifyOnMacOS
        self.autoRunEnabled = autoRunEnabled
        self.lastRunAt = lastRunAt
        self.nextScheduledAt = nextScheduledAt
        self.hasAPIKey = hasAPIKey
    }

    static let defaultVoice = """
        Voice: sharp cultural criticism with a Catholic intellectual sensibility; \
        historical depth; skepticism of both progressive and right-populist certainties; \
        essayistic, argumentative, unsentimental; comfortable citing Douglas, Taylor, \
        Deneen, MacIntyre, and reading the current news peg against long arcs.
        """
}

// MARK: - Delivery Schedule

struct DeliverySchedule: Codable, Equatable {
    /// Calendar.Component weekday value — 1 = Sunday, 6 = Friday, 7 = Saturday.
    var weekday: Int
    var hour: Int
    var minute: Int

    init(weekday: Int = 6, hour: Int = 9, minute: Int = 0) {
        self.weekday = weekday
        self.hour = hour
        self.minute = minute
    }

    static let fridayMorning = DeliverySchedule(weekday: 6, hour: 9, minute: 0)

    /// Next absolute firing date after `reference`. Uses the user's current calendar/tz.
    func nextFireDate(after reference: Date, calendar: Calendar = .current) -> Date {
        var components = DateComponents()
        components.weekday = weekday
        components.hour = hour
        components.minute = minute
        components.second = 0
        return calendar.nextDate(
            after: reference,
            matching: components,
            matchingPolicy: .nextTime
        ) ?? reference.addingTimeInterval(7 * 24 * 3600)
    }

    /// Human-friendly description for settings UI.
    var humanReadable: String {
        let weekdayName = Calendar.current.weekdaySymbols[max(0, min(weekday - 1, 6))]
        let mm = String(format: "%02d", minute)
        let hourLabel: String
        if hour == 0 { hourLabel = "12\(mm == "00" ? "" : ":\(mm)") AM" }
        else if hour < 12 { hourLabel = "\(hour)\(mm == "00" ? "" : ":\(mm)") AM" }
        else if hour == 12 { hourLabel = "12\(mm == "00" ? "" : ":\(mm)") PM" }
        else { hourLabel = "\(hour - 12)\(mm == "00" ? "" : ":\(mm)") PM" }
        return "Every \(weekdayName) at \(hourLabel)"
    }
}

// MARK: - Model Choice

enum ModelChoice: String, Codable, CaseIterable, Identifiable {
    case opus
    case sonnet
    case haiku

    var id: String { rawValue }

    var apiIdentifier: String {
        switch self {
        case .opus: return "claude-opus-4-7"
        case .sonnet: return "claude-sonnet-4-6"
        case .haiku: return "claude-haiku-4-5-20251001"
        }
    }

    var label: String {
        switch self {
        case .opus: return "Opus 4.7 — highest quality, highest cost"
        case .sonnet: return "Sonnet 4.6 — balanced"
        case .haiku: return "Haiku 4.5 — fastest, lowest cost"
        }
    }
}
