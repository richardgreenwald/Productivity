import SwiftUI

/// Main content view with NavigationSplitView — sidebar + task list + detail.
struct ContentView: View {
    @StateObject private var store = TaskStore()
    @StateObject private var appleService = AppleRemindersService()
    @StateObject private var microsoftService = MicrosoftToDoService()
    @StateObject private var calendarServer = CalendarServer()
    @StateObject private var assignmentDesk = AssignmentDeskCoordinator()

    @State private var syncEngine: SyncEngine?

    @State private var selectedSidebarItem: SidebarItem? = .inbox
    @State private var selectedTask: UnifiedTask?
    @State private var showingSettings = false
    @State private var showingNewProject = false
    @State private var showingNewArea = false
    @State private var newProjectTitle = ""
    @State private var newAreaTitle = ""
    @State private var searchText = ""

    var body: some View {
        NavigationSplitView {
            sidebar
        } content: {
            contentView
        } detail: {
            detailView
        }
        .searchable(text: $searchText, placement: .sidebar, prompt: "Search tasks")
        .onAppear {
            let engine = SyncEngine(store: store, appleService: appleService, microsoftService: microsoftService)
            syncEngine = engine
            engine.startAutoSync()
            Task { await engine.syncAll() }
            assignmentDesk.startSchedulerIfReady()
            Task { await AssignmentDeskNotifier.requestPermissionIfNeeded() }
        }
        .sheet(isPresented: $showingSettings) {
            settingsSheet
        }
        .alert("New Project", isPresented: $showingNewProject) {
            TextField("Project name", text: $newProjectTitle)
            Button("Create") {
                let project = Project(title: newProjectTitle, sortOrder: store.projects.count)
                store.addProject(project)
                newProjectTitle = ""
            }
            Button("Cancel", role: .cancel) { newProjectTitle = "" }
        }
        .alert("New Area", isPresented: $showingNewArea) {
            TextField("Area name", text: $newAreaTitle)
            Button("Create") {
                let area = Area(title: newAreaTitle, sortOrder: store.areas.count)
                store.addArea(area)
                newAreaTitle = ""
            }
            Button("Cancel", role: .cancel) { newAreaTitle = "" }
        }
        #if os(macOS)
        .frame(minWidth: 900, minHeight: 600)
        #endif
    }

    // MARK: - Sidebar

    private var sidebar: some View {
        VStack(spacing: 0) {
            SidebarView(
                store: store,
                pitchStore: assignmentDesk.store,
                selectedItem: $selectedSidebarItem,
                onAddProject: { showingNewProject = true },
                onAddArea: { showingNewArea = true }
            )

            Divider()

            // Bottom toolbar
            HStack(spacing: 16) {
                Button {
                    showingSettings = true
                } label: {
                    Image(systemName: "gear")
                        .font(.system(size: 14))
                        .foregroundColor(.textSecondary)
                }
                .buttonStyle(.plain)

                Spacer()

                if let engine = syncEngine {
                    if engine.isSyncing {
                        ProgressView()
                            .controlSize(.mini)
                    } else {
                        Button {
                            Task { await engine.syncAll() }
                        } label: {
                            Image(systemName: "arrow.triangle.2.circlepath")
                                .font(.system(size: 13))
                                .foregroundColor(.textSecondary)
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
        }
        #if os(macOS)
        .frame(minWidth: 220)
        #endif
    }

    // MARK: - Content (Task List)

    @ViewBuilder
    private var contentView: some View {
        if let item = selectedSidebarItem {
            if !searchText.isEmpty {
                searchResultsView
            } else if case .project(let id) = item {
                ProjectScreen(store: store, projectID: id, selectedTask: $selectedTask)
            } else if case .assignmentDesk = item {
                AssignmentDeskScreen(coordinator: assignmentDesk)
            } else {
                TaskListScreen(store: store, item: item, selectedTask: $selectedTask)
            }
        } else {
            VStack(spacing: 12) {
                Image(systemName: "tray")
                    .font(.system(size: 48))
                    .foregroundColor(.textTertiary)
                Text("Select a list")
                    .font(.system(size: 18))
                    .foregroundColor(.textSecondary)
            }
        }
    }

    // MARK: - Detail

    @ViewBuilder
    private var detailView: some View {
        if case .assignmentDesk = selectedSidebarItem {
            Color.surfaceBackground
        } else if let selected = selectedTask,
           let index = store.tasks.firstIndex(where: { $0.id == selected.id }) {
            TaskDetailView(
                task: $store.tasks[index],
                onSave: { store.save() },
                onDelete: {
                    store.trashTask(selected.id)
                    selectedTask = nil
                }
            )
        } else {
            VStack(spacing: 12) {
                Image(systemName: "doc.text")
                    .font(.system(size: 48))
                    .foregroundColor(.textTertiary)
                Text("Select a task to view details")
                    .font(.system(size: 16))
                    .foregroundColor(.textSecondary)
            }
        }
    }

    // MARK: - Search Results

    private var searchResultsView: some View {
        let filtered = store.tasks.filter { task in
            !task.isTrashed &&
            (task.title.localizedCaseInsensitiveContains(searchText) ||
             task.notes.localizedCaseInsensitiveContains(searchText) ||
             task.tags.contains(where: { $0.localizedCaseInsensitiveContains(searchText) }))
        }

        return VStack(spacing: 0) {
            HStack {
                Image(systemName: "magnifyingglass")
                    .foregroundColor(.textSecondary)
                Text("Results for \"\(searchText)\"")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundColor(.textPrimary)
                Spacer()
                Text("\(filtered.count) tasks")
                    .font(.system(size: 13))
                    .foregroundColor(.textSecondary)
            }
            .padding(20)
            .background(Color.cardBackground)

            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(filtered) { task in
                        TaskRowView(
                            task: task,
                            onToggleComplete: {
                                if task.isCompleted {
                                    store.uncompleteTask(task.id)
                                } else {
                                    store.completeTask(task.id)
                                }
                            },
                            onTap: { selectedTask = task }
                        )
                    }
                }
                .padding(.vertical, 8)
            }
        }
        .background(Color.surfaceBackground)
    }

    // MARK: - Settings Sheet

    private var settingsSheet: some View {
        NavigationStack {
            SettingsScreen(
                store: store,
                appleService: appleService,
                microsoftService: microsoftService,
                syncEngine: syncEngine ?? SyncEngine(store: store, appleService: appleService, microsoftService: microsoftService),
                calendarServer: calendarServer
            )
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") {
                        showingSettings = false
                    }
                }
            }
        }
        #if os(macOS)
        .frame(width: 600, height: 700)
        #endif
    }
}
