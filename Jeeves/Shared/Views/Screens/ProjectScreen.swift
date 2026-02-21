import SwiftUI

/// Project detail screen — shows tasks grouped by headings within a project.
struct ProjectScreen: View {
    @ObservedObject var store: TaskStore
    let projectID: UUID
    @Binding var selectedTask: UnifiedTask?

    var project: Project? {
        store.projects.first(where: { $0.id == projectID })
    }

    var body: some View {
        VStack(spacing: 0) {
            if let project = project {
                // Header
                projectHeader(project)

                ScrollView {
                    LazyVStack(spacing: 0) {
                        // Tasks without heading
                        let unheadedTasks = store.tasksForProject(projectID)
                            .filter { $0.headingID == nil }
                        ForEach(unheadedTasks) { task in
                            TaskRowView(
                                task: task,
                                onToggleComplete: { toggleComplete(task) },
                                onTap: { selectedTask = task }
                            )
                        }

                        // Headings with their tasks
                        ForEach(project.headings.sorted(by: { $0.sortOrder < $1.sortOrder })) { heading in
                            headingSection(heading)
                        }
                    }
                    .padding(.vertical, 8)
                }

                QuickAddView(store: store, currentList: .project(projectID))
            }
        }
        .background(Color.surfaceBackground)
    }

    // MARK: - Project Header

    private func projectHeader(_ project: Project) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 12) {
                // Progress ring
                progressRing

                Text(project.title)
                    .font(.system(size: 26, weight: .bold))
                    .foregroundColor(.textPrimary)

                Spacer()

                // Add heading button
                Button {
                    addHeading()
                } label: {
                    Label("Add Heading", systemImage: "text.justify.leading")
                        .font(.system(size: 13))
                        .foregroundColor(.jeevesBlue)
                }
                .buttonStyle(.plain)
            }

            if !project.notes.isEmpty {
                Text(project.notes)
                    .font(.system(size: 14))
                    .foregroundColor(.textSecondary)
                    .padding(.leading, 4)
            }

            // Progress bar
            let (completed, total) = projectProgress
            if total > 0 {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: Double(completed), total: Double(total))
                        .tint(.jeevesBlue)

                    Text("\(completed) of \(total) completed")
                        .font(.system(size: 11))
                        .foregroundColor(.textTertiary)
                }
            }
        }
        .padding(20)
        .background(Color.cardBackground)
    }

    private var progressRing: some View {
        let (completed, total) = projectProgress
        let fraction = total > 0 ? CGFloat(completed) / CGFloat(total) : 0

        return ZStack {
            Circle()
                .strokeBorder(Color.jeevesBlue.opacity(0.15), lineWidth: 3)
                .frame(width: 32, height: 32)

            Circle()
                .trim(from: 0, to: fraction)
                .stroke(Color.jeevesBlue, style: StrokeStyle(lineWidth: 3, lineCap: .round))
                .frame(width: 32, height: 32)
                .rotationEffect(.degrees(-90))

            if fraction >= 1 {
                Image(systemName: "checkmark")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundColor(.jeevesBlue)
            }
        }
    }

    private var projectProgress: (completed: Int, total: Int) {
        let all = store.tasks.filter { $0.projectID == projectID && !$0.isTrashed }
        let completed = all.filter(\.isCompleted).count
        return (completed, all.count)
    }

    // MARK: - Heading Section

    private func headingSection(_ heading: Heading) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            // Heading title
            HStack {
                Text(heading.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundColor(.textPrimary)

                Rectangle()
                    .fill(Color.separator)
                    .frame(height: 1)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            .padding(.bottom, 8)

            // Tasks under this heading
            let headingTasks = store.tasksForProject(projectID)
                .filter { $0.headingID == heading.id }

            ForEach(headingTasks) { task in
                TaskRowView(
                    task: task,
                    onToggleComplete: { toggleComplete(task) },
                    onTap: { selectedTask = task }
                )
            }
        }
    }

    // MARK: - Actions

    private func toggleComplete(_ task: UnifiedTask) {
        if task.isCompleted {
            store.uncompleteTask(task.id)
        } else {
            store.completeTask(task.id)
        }
    }

    private func addHeading() {
        guard var project = project else { return }
        let heading = Heading(
            title: "New Heading",
            sortOrder: project.headings.count
        )
        project.headings.append(heading)
        store.updateProject(project)
    }
}
