import Foundation

// MARK: - Task Priority

enum TaskPriority: Int, Codable, CaseIterable, Comparable {
    case none = 0
    case low = 1
    case medium = 2
    case high = 3

    var label: String {
        switch self {
        case .none: return "None"
        case .low: return "Low"
        case .medium: return "Medium"
        case .high: return "High"
        }
    }

    var symbolName: String {
        switch self {
        case .none: return "minus"
        case .low: return "exclamationmark"
        case .medium: return "exclamationmark.2"
        case .high: return "exclamationmark.3"
        }
    }

    static func < (lhs: TaskPriority, rhs: TaskPriority) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

// MARK: - Task Source

enum TaskSource: String, Codable {
    case appleReminders = "apple_reminders"
    case microsoftToDo = "microsoft_todo"
    case local = "local"

    var displayName: String {
        switch self {
        case .appleReminders: return "Apple Reminders"
        case .microsoftToDo: return "Microsoft To Do"
        case .local: return "Local"
        }
    }

    var iconName: String {
        switch self {
        case .appleReminders: return "list.bullet"
        case .microsoftToDo: return "checkmark.circle"
        case .local: return "tray"
        }
    }
}

// MARK: - Task Schedule

enum TaskSchedule: Codable, Equatable {
    case inbox
    case today
    case evening
    case upcoming(Date)
    case anytime
    case someday

    var sortOrder: Int {
        switch self {
        case .today, .evening: return 0
        case .upcoming: return 1
        case .anytime: return 2
        case .inbox: return 3
        case .someday: return 4
        }
    }
}

// MARK: - Recurrence Rule

struct RecurrenceRule: Codable, Equatable {
    enum Frequency: String, Codable {
        case daily, weekly, monthly, yearly
    }
    var frequency: Frequency
    var interval: Int
}

// MARK: - Checklist Item

struct ChecklistItem: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var isCompleted: Bool
    var sortOrder: Int

    init(id: UUID = UUID(), title: String, isCompleted: Bool = false, sortOrder: Int = 0) {
        self.id = id
        self.title = title
        self.isCompleted = isCompleted
        self.sortOrder = sortOrder
    }
}

// MARK: - Unified Task

struct UnifiedTask: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var notes: String
    var isCompleted: Bool
    var completedDate: Date?
    var createdDate: Date
    var modifiedDate: Date
    var dueDate: Date?
    var startDate: Date?
    var schedule: TaskSchedule
    var priority: TaskPriority
    var tags: [String]
    var checklist: [ChecklistItem]
    var recurrence: RecurrenceRule?
    var projectID: UUID?
    var areaID: UUID?
    var headingID: UUID?
    var sortOrder: Int
    var source: TaskSource
    var sourceID: String?
    var sourceListID: String?
    var isTrashed: Bool

    init(
        id: UUID = UUID(),
        title: String = "",
        notes: String = "",
        isCompleted: Bool = false,
        completedDate: Date? = nil,
        createdDate: Date = Date(),
        modifiedDate: Date = Date(),
        dueDate: Date? = nil,
        startDate: Date? = nil,
        schedule: TaskSchedule = .inbox,
        priority: TaskPriority = .none,
        tags: [String] = [],
        checklist: [ChecklistItem] = [],
        recurrence: RecurrenceRule? = nil,
        projectID: UUID? = nil,
        areaID: UUID? = nil,
        headingID: UUID? = nil,
        sortOrder: Int = 0,
        source: TaskSource = .local,
        sourceID: String? = nil,
        sourceListID: String? = nil,
        isTrashed: Bool = false
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.isCompleted = isCompleted
        self.completedDate = completedDate
        self.createdDate = createdDate
        self.modifiedDate = modifiedDate
        self.dueDate = dueDate
        self.startDate = startDate
        self.schedule = schedule
        self.priority = priority
        self.tags = tags
        self.checklist = checklist
        self.recurrence = recurrence
        self.projectID = projectID
        self.areaID = areaID
        self.headingID = headingID
        self.sortOrder = sortOrder
        self.source = source
        self.sourceID = sourceID
        self.sourceListID = sourceListID
        self.isTrashed = isTrashed
    }
}

// MARK: - Project

struct Project: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var notes: String
    var areaID: UUID?
    var headings: [Heading]
    var isCompleted: Bool
    var completedDate: Date?
    var createdDate: Date
    var sortOrder: Int
    var isTrashed: Bool

    init(
        id: UUID = UUID(),
        title: String = "",
        notes: String = "",
        areaID: UUID? = nil,
        headings: [Heading] = [],
        isCompleted: Bool = false,
        completedDate: Date? = nil,
        createdDate: Date = Date(),
        sortOrder: Int = 0,
        isTrashed: Bool = false
    ) {
        self.id = id
        self.title = title
        self.notes = notes
        self.areaID = areaID
        self.headings = headings
        self.isCompleted = isCompleted
        self.completedDate = completedDate
        self.createdDate = createdDate
        self.sortOrder = sortOrder
        self.isTrashed = isTrashed
    }
}

// MARK: - Heading

struct Heading: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var sortOrder: Int

    init(id: UUID = UUID(), title: String = "", sortOrder: Int = 0) {
        self.id = id
        self.title = title
        self.sortOrder = sortOrder
    }
}

// MARK: - Area

struct Area: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var sortOrder: Int
    var isCollapsed: Bool

    init(id: UUID = UUID(), title: String = "", sortOrder: Int = 0, isCollapsed: Bool = false) {
        self.id = id
        self.title = title
        self.sortOrder = sortOrder
        self.isCollapsed = isCollapsed
    }
}

// MARK: - Tag

struct Tag: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var name: String
    var sortOrder: Int

    init(id: UUID = UUID(), name: String, sortOrder: Int = 0) {
        self.id = id
        self.name = name
        self.sortOrder = sortOrder
    }
}

// MARK: - Sidebar Item

enum SidebarItem: Hashable {
    case inbox
    case today
    case upcoming
    case anytime
    case someday
    case logbook
    case trash
    case assignmentDesk
    case project(UUID)
    case area(UUID)
    case tag(String)

    var title: String {
        switch self {
        case .inbox: return "Inbox"
        case .today: return "Today"
        case .upcoming: return "Upcoming"
        case .anytime: return "Anytime"
        case .someday: return "Someday"
        case .logbook: return "Logbook"
        case .trash: return "Trash"
        case .assignmentDesk: return "Assignment Desk"
        case .project: return ""
        case .area: return ""
        case .tag(let name): return name
        }
    }

    var iconName: String {
        switch self {
        case .inbox: return "tray"
        case .today: return "star"
        case .upcoming: return "calendar"
        case .anytime: return "square.stack"
        case .someday: return "archivebox"
        case .logbook: return "book.closed"
        case .trash: return "trash"
        case .assignmentDesk: return "newspaper"
        case .project: return "folder"
        case .area: return "square.stack.3d.up"
        case .tag: return "tag"
        }
    }

    var accentColor: String {
        switch self {
        case .inbox: return "blue"
        case .today: return "yellow"
        case .upcoming: return "red"
        case .anytime: return "teal"
        case .someday: return "mint"
        case .logbook: return "green"
        case .trash: return "gray"
        case .assignmentDesk: return "indigo"
        case .project: return "blue"
        case .area: return "purple"
        case .tag: return "orange"
        }
    }
}
