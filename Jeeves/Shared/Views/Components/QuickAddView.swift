import SwiftUI

/// Floating quick-add bar — Things 3 style "Magic Plus" for creating new tasks.
struct QuickAddView: View {
    @ObservedObject var store: TaskStore
    let currentList: SidebarItem?

    @State private var taskTitle = ""
    @State private var isExpanded = false
    @FocusState private var isTitleFocused: Bool

    var body: some View {
        VStack(spacing: 0) {
            if isExpanded {
                expandedView
            } else {
                collapsedView
            }
        }
        .background(
            RoundedRectangle(cornerRadius: 12)
                .fill(Color.cardBackground)
                .shadow(color: .black.opacity(0.08), radius: 8, x: 0, y: -2)
        )
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    // MARK: - Collapsed

    private var collapsedView: some View {
        Button {
            withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                isExpanded = true
                isTitleFocused = true
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "plus.circle.fill")
                    .font(.system(size: 22))
                    .foregroundColor(.jeevesBlue)

                Text("New Task")
                    .font(.system(size: 15))
                    .foregroundColor(.textSecondary)

                Spacer()

                #if os(macOS)
                Text("⌘N")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundColor(.textTertiary)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(Color.separator)
                    .cornerRadius(4)
                #endif
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Expanded

    private var expandedView: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                Circle()
                    .strokeBorder(Color.textTertiary, lineWidth: 1.5)
                    .frame(width: 22, height: 22)

                TextField("New Task", text: $taskTitle)
                    .font(.system(size: 15))
                    .textFieldStyle(.plain)
                    .focused($isTitleFocused)
                    .onSubmit {
                        createTask()
                    }
            }

            HStack(spacing: 12) {
                // Quick schedule buttons
                quickScheduleButton("Today", icon: "star", schedule: .today)
                quickScheduleButton("Evening", icon: "moon", schedule: .evening)
                quickScheduleButton("Anytime", icon: "square.stack", schedule: .anytime)
                quickScheduleButton("Someday", icon: "archivebox", schedule: .someday)

                Spacer()

                Button("Cancel") {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
                        taskTitle = ""
                        isExpanded = false
                    }
                }
                .buttonStyle(.plain)
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)

                Button("Save") {
                    createTask()
                }
                .buttonStyle(.plain)
                .font(.system(size: 13, weight: .semibold))
                .foregroundColor(.jeevesBlue)
                .disabled(taskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .padding(16)
    }

    @State private var selectedSchedule: TaskSchedule?

    private func quickScheduleButton(_ label: String, icon: String, schedule: TaskSchedule) -> some View {
        Button {
            selectedSchedule = schedule
        } label: {
            HStack(spacing: 3) {
                Image(systemName: icon)
                    .font(.system(size: 11))
                Text(label)
                    .font(.system(size: 11, weight: .medium))
            }
            .foregroundColor(selectedSchedule == schedule ? .white : .textSecondary)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(selectedSchedule == schedule ? Color.jeevesBlue : Color.separator)
            .cornerRadius(6)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Create Task

    private func createTask() {
        let title = taskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !title.isEmpty else { return }

        let schedule = selectedSchedule ?? scheduleForCurrentList()
        var projectID: UUID?
        var areaID: UUID?

        if case .project(let id) = currentList { projectID = id }
        if case .area(let id) = currentList { areaID = id }

        let task = UnifiedTask(
            title: title,
            schedule: schedule,
            projectID: projectID,
            areaID: areaID,
            sortOrder: store.tasks.count,
            source: .local
        )

        store.addTask(task)

        // Reset
        taskTitle = ""
        selectedSchedule = nil

        withAnimation(.spring(response: 0.3, dampingFraction: 0.8)) {
            isExpanded = false
        }
    }

    private func scheduleForCurrentList() -> TaskSchedule {
        switch currentList {
        case .inbox, .none: return .inbox
        case .today: return .today
        case .upcoming: return .upcoming(Date().addingTimeInterval(86400))
        case .anytime: return .anytime
        case .someday: return .someday
        default: return .inbox
        }
    }
}

// Make TaskSchedule equatable conformance work for the quick schedule buttons
extension TaskSchedule {
    static func == (lhs: TaskSchedule, rhs: TaskSchedule?) -> Bool {
        guard let rhs = rhs else { return false }
        switch (lhs, rhs) {
        case (.inbox, .inbox), (.today, .today), (.evening, .evening),
             (.anytime, .anytime), (.someday, .someday):
            return true
        case (.upcoming(let d1), .upcoming(let d2)):
            return Calendar.current.isDate(d1, inSameDayAs: d2)
        default:
            return false
        }
    }
}
