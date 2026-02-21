import Foundation
import Combine

/// Persistent local store for all tasks, projects, areas, and tags.
/// Uses JSON file persistence as the backing store.
@MainActor
final class TaskStore: ObservableObject {
    // MARK: - Published Data

    @Published var tasks: [UnifiedTask] = []
    @Published var projects: [Project] = []
    @Published var areas: [Area] = []
    @Published var tags: [Tag] = []

    // MARK: - Persistence Paths

    private let storeDirectory: URL
    private var tasksURL: URL { storeDirectory.appendingPathComponent("tasks.json") }
    private var projectsURL: URL { storeDirectory.appendingPathComponent("projects.json") }
    private var areasURL: URL { storeDirectory.appendingPathComponent("areas.json") }
    private var tagsURL: URL { storeDirectory.appendingPathComponent("tags.json") }

    // MARK: - Init

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        storeDirectory = appSupport.appendingPathComponent("Jeeves", isDirectory: true)

        try? FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
        load()
    }

    // MARK: - Load / Save

    func load() {
        tasks = loadJSON(from: tasksURL) ?? []
        projects = loadJSON(from: projectsURL) ?? []
        areas = loadJSON(from: areasURL) ?? []
        tags = loadJSON(from: tagsURL) ?? []
    }

    func save() {
        saveJSON(tasks, to: tasksURL)
        saveJSON(projects, to: projectsURL)
        saveJSON(areas, to: areasURL)
        saveJSON(tags, to: tagsURL)
    }

    private func loadJSON<T: Decodable>(from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(T.self, from: data)
    }

    private func saveJSON<T: Encodable>(_ value: T, to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: url)
    }

    // MARK: - Task CRUD

    func addTask(_ task: UnifiedTask) {
        tasks.append(task)
        save()
    }

    func updateTask(_ task: UnifiedTask) {
        if let index = tasks.firstIndex(where: { $0.id == task.id }) {
            tasks[index] = task
            tasks[index].modifiedDate = Date()
            save()
        }
    }

    func deleteTask(_ taskID: UUID) {
        tasks.removeAll { $0.id == taskID }
        save()
    }

    func completeTask(_ taskID: UUID) {
        if let index = tasks.firstIndex(where: { $0.id == taskID }) {
            tasks[index].isCompleted = true
            tasks[index].completedDate = Date()
            tasks[index].modifiedDate = Date()
            save()
        }
    }

    func uncompleteTask(_ taskID: UUID) {
        if let index = tasks.firstIndex(where: { $0.id == taskID }) {
            tasks[index].isCompleted = false
            tasks[index].completedDate = nil
            tasks[index].modifiedDate = Date()
            save()
        }
    }

    func trashTask(_ taskID: UUID) {
        if let index = tasks.firstIndex(where: { $0.id == taskID }) {
            tasks[index].isTrashed = true
            tasks[index].modifiedDate = Date()
            save()
        }
    }

    func restoreTask(_ taskID: UUID) {
        if let index = tasks.firstIndex(where: { $0.id == taskID }) {
            tasks[index].isTrashed = false
            tasks[index].modifiedDate = Date()
            save()
        }
    }

    // MARK: - Merge External Tasks

    /// Merges tasks from an external source. Matches on sourceID to avoid duplicates.
    func mergeTasks(_ incoming: [UnifiedTask]) {
        for incomingTask in incoming {
            if let sourceID = incomingTask.sourceID,
               let existingIndex = tasks.firstIndex(where: { $0.sourceID == sourceID && $0.source == incomingTask.source }) {
                // Update existing: take the newer version
                if incomingTask.modifiedDate > tasks[existingIndex].modifiedDate {
                    var updated = incomingTask
                    updated.id = tasks[existingIndex].id
                    // Preserve local-only fields
                    updated.schedule = tasks[existingIndex].schedule
                    updated.projectID = tasks[existingIndex].projectID
                    updated.areaID = tasks[existingIndex].areaID
                    updated.headingID = tasks[existingIndex].headingID
                    updated.tags = tasks[existingIndex].tags
                    updated.sortOrder = tasks[existingIndex].sortOrder
                    tasks[existingIndex] = updated
                }
            } else {
                // New task from external source
                tasks.append(incomingTask)
            }
        }
        save()
    }

    // MARK: - Project CRUD

    func addProject(_ project: Project) {
        projects.append(project)
        save()
    }

    func updateProject(_ project: Project) {
        if let index = projects.firstIndex(where: { $0.id == project.id }) {
            projects[index] = project
            save()
        }
    }

    func deleteProject(_ projectID: UUID) {
        // Move tasks to inbox
        for i in tasks.indices where tasks[i].projectID == projectID {
            tasks[i].projectID = nil
            tasks[i].headingID = nil
            tasks[i].schedule = .inbox
        }
        projects.removeAll { $0.id == projectID }
        save()
    }

    // MARK: - Area CRUD

    func addArea(_ area: Area) {
        areas.append(area)
        save()
    }

    func updateArea(_ area: Area) {
        if let index = areas.firstIndex(where: { $0.id == area.id }) {
            areas[index] = area
            save()
        }
    }

    func deleteArea(_ areaID: UUID) {
        // Unassign projects and tasks from this area
        for i in projects.indices where projects[i].areaID == areaID {
            projects[i].areaID = nil
        }
        for i in tasks.indices where tasks[i].areaID == areaID {
            tasks[i].areaID = nil
        }
        areas.removeAll { $0.id == areaID }
        save()
    }

    // MARK: - Tag CRUD

    func addTag(_ tag: Tag) {
        if !tags.contains(where: { $0.name == tag.name }) {
            tags.append(tag)
            save()
        }
    }

    func deleteTag(_ tagName: String) {
        tags.removeAll { $0.name == tagName }
        for i in tasks.indices {
            tasks[i].tags.removeAll { $0 == tagName }
        }
        save()
    }

    // MARK: - Filtered Views

    var inboxTasks: [UnifiedTask] {
        tasks.filter { !$0.isCompleted && !$0.isTrashed && $0.projectID == nil && isScheduleInbox($0.schedule) }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    var todayTasks: [UnifiedTask] {
        tasks.filter { !$0.isCompleted && !$0.isTrashed && isScheduleToday($0.schedule) }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    var eveningTasks: [UnifiedTask] {
        tasks.filter { !$0.isCompleted && !$0.isTrashed && isScheduleEvening($0.schedule) }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    var upcomingTasks: [UnifiedTask] {
        tasks.filter { !$0.isCompleted && !$0.isTrashed && isScheduleUpcoming($0.schedule) }
            .sorted { upcomingDate($0) ?? .distantFuture < upcomingDate($1) ?? .distantFuture }
    }

    var anytimeTasks: [UnifiedTask] {
        tasks.filter { !$0.isCompleted && !$0.isTrashed && isScheduleAnytime($0.schedule) }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    var somedayTasks: [UnifiedTask] {
        tasks.filter { !$0.isCompleted && !$0.isTrashed && isScheduleSomeday($0.schedule) }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    var logbookTasks: [UnifiedTask] {
        tasks.filter { $0.isCompleted && !$0.isTrashed }
            .sorted { ($0.completedDate ?? .distantPast) > ($1.completedDate ?? .distantPast) }
    }

    var trashedTasks: [UnifiedTask] {
        tasks.filter { $0.isTrashed }
            .sorted { $0.modifiedDate > $1.modifiedDate }
    }

    func tasksForProject(_ projectID: UUID) -> [UnifiedTask] {
        tasks.filter { $0.projectID == projectID && !$0.isCompleted && !$0.isTrashed }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    func projectsForArea(_ areaID: UUID) -> [Project] {
        projects.filter { $0.areaID == areaID && !$0.isCompleted && !$0.isTrashed }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    func tasksForArea(_ areaID: UUID) -> [UnifiedTask] {
        tasks.filter { $0.areaID == areaID && $0.projectID == nil && !$0.isCompleted && !$0.isTrashed }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    func tasksWithTag(_ tagName: String) -> [UnifiedTask] {
        tasks.filter { $0.tags.contains(tagName) && !$0.isCompleted && !$0.isTrashed }
            .sorted { $0.sortOrder < $1.sortOrder }
    }

    // MARK: - Schedule Helpers

    private func isScheduleInbox(_ schedule: TaskSchedule) -> Bool {
        if case .inbox = schedule { return true }
        return false
    }

    private func isScheduleToday(_ schedule: TaskSchedule) -> Bool {
        if case .today = schedule { return true }
        return false
    }

    private func isScheduleEvening(_ schedule: TaskSchedule) -> Bool {
        if case .evening = schedule { return true }
        return false
    }

    private func isScheduleUpcoming(_ schedule: TaskSchedule) -> Bool {
        if case .upcoming = schedule { return true }
        return false
    }

    private func isScheduleAnytime(_ schedule: TaskSchedule) -> Bool {
        if case .anytime = schedule { return true }
        return false
    }

    private func isScheduleSomeday(_ schedule: TaskSchedule) -> Bool {
        if case .someday = schedule { return true }
        return false
    }

    private func upcomingDate(_ task: UnifiedTask) -> Date? {
        if case .upcoming(let date) = task.schedule { return date }
        return task.startDate ?? task.dueDate
    }
}
