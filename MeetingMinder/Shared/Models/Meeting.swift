import Foundation

// MARK: - Meeting Model

/// Represents a calendar meeting fetched from Google Calendar
struct Meeting: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let startTime: Date
    let endTime: Date
    let attendees: [Attendee]
    let location: String?
    let meetLink: String?
    let calendarID: String
    let isAllDay: Bool
    let status: MeetingStatus

    /// Whether this meeting involves other people (more than just the user)
    var isMultiPerson: Bool {
        attendees.count > 1
    }

    /// Duration of the meeting in minutes
    var durationMinutes: Int {
        Int(endTime.timeIntervalSince(startTime) / 60)
    }

    /// Whether the meeting is currently in progress
    var isInProgress: Bool {
        let now = Date()
        return now >= startTime && now < endTime
    }

    /// Whether the meeting is upcoming (hasn't started yet)
    var isUpcoming: Bool {
        Date() < startTime
    }

    /// Whether the meeting has ended
    var hasEnded: Bool {
        Date() >= endTime
    }

    /// Time remaining until the meeting starts (nil if already started)
    var timeUntilStart: TimeInterval? {
        guard isUpcoming else { return nil }
        return startTime.timeIntervalSinceNow
    }

    /// Time remaining until the meeting ends (nil if already ended)
    var timeUntilEnd: TimeInterval? {
        guard !hasEnded else { return nil }
        return endTime.timeIntervalSinceNow
    }
}

// MARK: - Attendee

struct Attendee: Codable, Hashable {
    let email: String
    let displayName: String?
    let responseStatus: ResponseStatus
    let isSelf: Bool

    enum ResponseStatus: String, Codable {
        case accepted
        case declined
        case tentative
        case needsAction
        case unknown

        init(from rawValue: String) {
            switch rawValue {
            case "accepted": self = .accepted
            case "declined": self = .declined
            case "tentative": self = .tentative
            case "needsAction": self = .needsAction
            default: self = .unknown
            }
        }
    }
}

// MARK: - Meeting Status

enum MeetingStatus: String, Codable {
    case confirmed
    case tentative
    case cancelled

    init(from rawValue: String) {
        switch rawValue {
        case "confirmed": self = .confirmed
        case "tentative": self = .tentative
        case "cancelled": self = .cancelled
        default: self = .confirmed
        }
    }
}
