import SwiftUI

/// Things 3-style sidebar with smart lists, areas, and projects.
struct SidebarView: View {
    @ObservedObject var store: TaskStore
    @ObservedObject var pitchStore: PitchStore
    @Binding var selectedItem: SidebarItem?
    let onAddProject: () -> Void
    let onAddArea: () -> Void

    var body: some View {
        List(selection: $selectedItem) {
            // MARK: - Smart Lists
            Section {
                sidebarRow(.inbox, count: store.inboxTasks.count)
                sidebarRow(.today, count: store.todayTasks.count + store.eveningTasks.count)
                sidebarRow(.upcoming, count: store.upcomingTasks.count)
                sidebarRow(.anytime, count: store.anytimeTasks.count)
                sidebarRow(.someday, count: store.somedayTasks.count)
            }

            // MARK: - Archive
            Section {
                sidebarRow(.logbook, count: store.logbookTasks.count)
                sidebarRow(.trash, count: store.trashedTasks.count)
            }

            // MARK: - Writing
            Section(header: Text("WRITING").font(.system(size: 10, weight: .semibold)).foregroundColor(.textTertiary)) {
                sidebarRow(.assignmentDesk, count: pitchStore.unreadCount)
            }

            // MARK: - Areas & Projects
            if !store.areas.isEmpty || !store.projects.isEmpty {
                Section(header: Text("AREAS & PROJECTS").font(.system(size: 10, weight: .semibold)).foregroundColor(.textTertiary)) {
                    ForEach(store.areas.sorted(by: { $0.sortOrder < $1.sortOrder })) { area in
                        areaSection(area)
                    }

                    // Standalone projects (no area)
                    ForEach(store.projects.filter({ $0.areaID == nil && !$0.isTrashed }).sorted(by: { $0.sortOrder < $1.sortOrder })) { project in
                        projectRow(project)
                    }
                }
            }

            // MARK: - Tags
            if !store.tags.isEmpty {
                Section(header: Text("TAGS").font(.system(size: 10, weight: .semibold)).foregroundColor(.textTertiary)) {
                    ForEach(store.tags.sorted(by: { $0.sortOrder < $1.sortOrder })) { tag in
                        sidebarRow(.tag(tag.name), count: store.tasksWithTag(tag.name).count)
                    }
                }
            }

            // MARK: - Add Buttons
            Section {
                Button(action: onAddProject) {
                    Label("New Project", systemImage: "plus.circle")
                        .font(.system(size: 13))
                        .foregroundColor(.jeevesBlue)
                }
                .buttonStyle(.plain)

                Button(action: onAddArea) {
                    Label("New Area", systemImage: "plus.circle")
                        .font(.system(size: 13))
                        .foregroundColor(.jeevesBlue)
                }
                .buttonStyle(.plain)
            }
        }
        .listStyle(.sidebar)
        #if os(macOS)
        .frame(minWidth: 220, idealWidth: 260)
        #endif
    }

    // MARK: - Sidebar Row

    private func sidebarRow(_ item: SidebarItem, count: Int) -> some View {
        NavigationLink(value: item) {
            HStack(spacing: 10) {
                Image(systemName: item.iconName)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(Color.sidebarColor(for: item))
                    .frame(width: 24, height: 24)

                Text(item.title)
                    .font(.system(size: 14))
                    .foregroundColor(.textPrimary)

                Spacer()

                if count > 0 {
                    Text("\(count)")
                        .font(.system(size: 12, weight: .medium))
                        .foregroundColor(.textSecondary)
                        .monospacedDigit()
                }
            }
            .padding(.vertical, 2)
        }
    }

    // MARK: - Area Section

    private func areaSection(_ area: Area) -> some View {
        DisclosureGroup(isExpanded: Binding(
            get: { !area.isCollapsed },
            set: { expanded in
                var updated = area
                updated.isCollapsed = !expanded
                store.updateArea(updated)
            }
        )) {
            // Area's tasks row
            NavigationLink(value: SidebarItem.area(area.id)) {
                HStack(spacing: 10) {
                    Image(systemName: "doc.text")
                        .font(.system(size: 12))
                        .foregroundColor(.textTertiary)
                        .frame(width: 20)
                    Text("Tasks")
                        .font(.system(size: 13))
                        .foregroundColor(.textSecondary)
                    Spacer()
                    let count = store.tasksForArea(area.id).count
                    if count > 0 {
                        Text("\(count)")
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(.textTertiary)
                    }
                }
            }

            // Projects under this area
            ForEach(store.projectsForArea(area.id)) { project in
                projectRow(project)
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: "square.stack.3d.up")
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.purple)
                    .frame(width: 24, height: 24)

                Text(area.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(.textPrimary)
            }
        }
    }

    // MARK: - Project Row

    private func projectRow(_ project: Project) -> some View {
        NavigationLink(value: SidebarItem.project(project.id)) {
            HStack(spacing: 10) {
                let taskCount = store.tasksForProject(project.id).count
                let completedCount = store.tasks.filter { $0.projectID == project.id && $0.isCompleted }.count
                let totalCount = taskCount + completedCount

                // Progress circle
                ZStack {
                    Circle()
                        .strokeBorder(Color.jeevesBlue.opacity(0.2), lineWidth: 2)
                        .frame(width: 20, height: 20)

                    if totalCount > 0 {
                        Circle()
                            .trim(from: 0, to: CGFloat(completedCount) / CGFloat(totalCount))
                            .stroke(Color.jeevesBlue, lineWidth: 2)
                            .frame(width: 20, height: 20)
                            .rotationEffect(.degrees(-90))
                    }
                }

                Text(project.title)
                    .font(.system(size: 13))
                    .foregroundColor(.textPrimary)

                Spacer()

                if taskCount > 0 {
                    Text("\(taskCount)")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundColor(.textTertiary)
                }
            }
            .padding(.vertical, 1)
        }
    }
}
