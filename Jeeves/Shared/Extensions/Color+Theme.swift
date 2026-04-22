import SwiftUI

// MARK: - Things 3 Inspired Color Palette

extension Color {
    // Core accent — the Things blue
    static let jeevesBlue = Color(red: 0.20, green: 0.48, blue: 0.96)
    static let jeevesLightBlue = Color(red: 0.85, green: 0.92, blue: 1.0)

    // Sidebar item colors
    static let sidebarInbox = Color(red: 0.20, green: 0.48, blue: 0.96)
    static let sidebarToday = Color(red: 0.95, green: 0.77, blue: 0.06)
    static let sidebarUpcoming = Color(red: 0.90, green: 0.30, blue: 0.30)
    static let sidebarAnytime = Color(red: 0.30, green: 0.75, blue: 0.70)
    static let sidebarSomeday = Color(red: 0.60, green: 0.85, blue: 0.75)
    static let sidebarLogbook = Color(red: 0.35, green: 0.72, blue: 0.35)
    static let sidebarTrash = Color(red: 0.60, green: 0.60, blue: 0.60)
    static let sidebarAssignmentDesk = Color(red: 0.35, green: 0.35, blue: 0.80)

    // Task priority colors
    static let priorityHigh = Color(red: 0.90, green: 0.30, blue: 0.30)
    static let priorityMedium = Color(red: 0.95, green: 0.65, blue: 0.20)
    static let priorityLow = Color(red: 0.20, green: 0.48, blue: 0.96)

    // Background and surface
    static let surfaceBackground = Color(red: 0.98, green: 0.98, blue: 0.99)
    static let cardBackground = Color.white
    static let sidebarBackground = Color(red: 0.95, green: 0.95, blue: 0.97)

    // Text
    static let textPrimary = Color(red: 0.13, green: 0.13, blue: 0.15)
    static let textSecondary = Color(red: 0.55, green: 0.55, blue: 0.58)
    static let textTertiary = Color(red: 0.75, green: 0.75, blue: 0.77)

    // Separator
    static let separator = Color(red: 0.90, green: 0.90, blue: 0.92)

    /// Returns the sidebar accent color for a given SidebarItem
    static func sidebarColor(for item: SidebarItem) -> Color {
        switch item {
        case .inbox: return .sidebarInbox
        case .today: return .sidebarToday
        case .upcoming: return .sidebarUpcoming
        case .anytime: return .sidebarAnytime
        case .someday: return .sidebarSomeday
        case .logbook: return .sidebarLogbook
        case .trash: return .sidebarTrash
        case .assignmentDesk: return .sidebarAssignmentDesk
        case .project: return .jeevesBlue
        case .area: return .purple
        case .tag: return .orange
        }
    }
}

// MARK: - Source Badge Color

extension TaskSource {
    var badgeColor: Color {
        switch self {
        case .appleReminders: return Color(red: 1.0, green: 0.35, blue: 0.35)
        case .microsoftToDo: return Color(red: 0.20, green: 0.48, blue: 0.96)
        case .local: return Color.textTertiary
        }
    }
}
