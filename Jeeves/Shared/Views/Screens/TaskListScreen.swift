import SwiftUI

/// The main task list screen — displays tasks for the selected sidebar item.
struct TaskListScreen: View {
    @ObservedObject var store: TaskStore
    let item: SidebarItem
    @Binding var selectedTask: UnifiedTask?

    var body: some View {
        VStack(spacing: 0) {
            // Header
            header

            // Task list
            ScrollView {
                LazyVStack(spacing: 0) {
                    switch item {
                    case .today:
                        todayView
                    case .upcoming:
                        upcomingView
                    default:
                        standardTaskList(tasks: tasksForItem)
                    }
                }
                .padding(.vertical, 8)
            }

            // Quick add bar
            QuickAddView(store: store, currentList: item)
        }
        .background(Color.surfaceBackground)
    }

    // MARK: - Header

    private var header: some View {
        HStack(spacing: 12) {
            Image(systemName: item.iconName)
                .font(.system(size: 20, weight: .semibold))
                .foregroundColor(Color.sidebarColor(for: item))

            Text(headerTitle)
                .font(.system(size: 26, weight: .bold))
                .foregroundColor(.textPrimary)

            Spacer()

            // Task count
            Text("\(tasksForItem.count)")
                .font(.system(size: 14, weight: .medium, design: .rounded))
                .foregroundColor(.textSecondary)
                .padding(.horizontal, 8)
                .padding(.vertical, 2)
                .background(Color.separator)
                .cornerRadius(10)
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 16)
        .background(Color.cardBackground)
    }

    private var headerTitle: String {
        switch item {
        case .project(let id):
            return store.projects.first(where: { $0.id == id })?.title ?? "Project"
        case .area(let id):
            return store.areas.first(where: { $0.id == id })?.title ?? "Area"
        case .tag(let name):
            return name
        default:
            return item.title
        }
    }

    // MARK: - Standard Task List

    private func standardTaskList(tasks: [UnifiedTask]) -> some View {
        ForEach(tasks) { task in
            TaskRowView(
                task: task,
                onToggleComplete: { toggleComplete(task) },
                onTap: { selectedTask = task }
            )
        }
    }

    // MARK: - Today View (with Evening section)

    private var todayView: some View {
        VStack(spacing: 0) {
            // Daytime tasks
            if !store.todayTasks.isEmpty {
                standardTaskList(tasks: store.todayTasks)
            }

            // Evening divider
            if !store.eveningTasks.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "moon.fill")
                        .font(.system(size: 12))
                        .foregroundColor(.sidebarSomeday)
                    Text("This Evening")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(.textSecondary)
                    Rectangle()
                        .fill(Color.separator)
                        .frame(height: 1)
                }
                .padding(.horizontal, 20)
                .padding(.vertical, 12)

                standardTaskList(tasks: store.eveningTasks)
            }

            if store.todayTasks.isEmpty && store.eveningTasks.isEmpty {
                emptyState(message: "No tasks for today", icon: "star")
            }
        }
    }

    // MARK: - Upcoming View (grouped by date)

    private var upcomingView: some View {
        VStack(spacing: 0) {
            let grouped = groupedUpcomingTasks
            if grouped.isEmpty {
                emptyState(message: "Nothing upcoming", icon: "calendar")
            } else {
                ForEach(grouped, id: \.0) { dateString, tasks in
                    // Date header
                    HStack {
                        Text(dateString)
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundColor(.textSecondary)
                        Rectangle()
                            .fill(Color.separator)
                            .frame(height: 1)
                    }
                    .padding(.horizontal, 20)
                    .padding(.top, 16)
                    .padding(.bottom, 4)

                    standardTaskList(tasks: tasks)
                }
            }
        }
    }

    private var groupedUpcomingTasks: [(String, [UnifiedTask])] {
        let tasks = store.upcomingTasks
        var groups: [String: [UnifiedTask]] = [:]

        for task in tasks {
            let date: Date
            if case .upcoming(let d) = task.schedule {
                date = d
            } else {
                date = task.startDate ?? task.dueDate ?? Date()
            }
            let key = date.relativeDescription
            groups[key, default: []].append(task)
        }

        return groups.sorted { pair1, pair2 in
            let d1 = pair1.value.first.flatMap { t -> Date? in
                if case .upcoming(let d) = t.schedule { return d }
                return t.startDate ?? t.dueDate
            } ?? .distantFuture
            let d2 = pair2.value.first.flatMap { t -> Date? in
                if case .upcoming(let d) = t.schedule { return d }
                return t.startDate ?? t.dueDate
            } ?? .distantFuture
            return d1 < d2
        }
    }

    // MARK: - Empty State

    private func emptyState(message: String, icon: String) -> some View {
        VStack(spacing: 12) {
            Image(systemName: icon)
                .font(.system(size: 36))
                .foregroundColor(.textTertiary)

            Text(message)
                .font(.system(size: 16))
                .foregroundColor(.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 80)
    }

    // MARK: - Task Actions

    private func toggleComplete(_ task: UnifiedTask) {
        if task.isCompleted {
            store.uncompleteTask(task.id)
        } else {
            store.completeTask(task.id)
        }
    }

    // MARK: - Data

    private var tasksForItem: [UnifiedTask] {
        switch item {
        case .inbox: return store.inboxTasks
        case .today: return store.todayTasks + store.eveningTasks
        case .upcoming: return store.upcomingTasks
        case .anytime: return store.anytimeTasks
        case .someday: return store.somedayTasks
        case .logbook: return store.logbookTasks
        case .trash: return store.trashedTasks
        case .project(let id): return store.tasksForProject(id)
        case .area(let id): return store.tasksForArea(id)
        case .tag(let name): return store.tasksWithTag(name)
        }
    }
}
