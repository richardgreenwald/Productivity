import Foundation
import Combine

/// Orchestrates syncing tasks between Apple Reminders, Microsoft To Do, and the local store.
@MainActor
final class SyncEngine: ObservableObject {
    @Published var isSyncing = false
    @Published var lastSyncDate: Date?
    @Published var syncError: String?

    private let store: TaskStore
    private let appleService: AppleRemindersService
    private let microsoftService: MicrosoftToDoService

    private var autoSyncTimer: Timer?

    init(store: TaskStore, appleService: AppleRemindersService, microsoftService: MicrosoftToDoService) {
        self.store = store
        self.appleService = appleService
        self.microsoftService = microsoftService
    }

    // MARK: - Full Sync

    func syncAll() async {
        guard !isSyncing else { return }
        isSyncing = true
        syncError = nil

        // Sync Apple Reminders
        if appleService.isAuthorized {
            let appleTasks = await appleService.fetchTasks()
            store.mergeTasks(appleTasks)
        }

        // Sync Microsoft To Do
        if microsoftService.isAuthenticated {
            do {
                let msTasks = try await microsoftService.fetchTasks()
                store.mergeTasks(msTasks)
            } catch {
                syncError = "Microsoft To Do sync failed: \(error.localizedDescription)"
            }
        }

        // Push local changes back to sources
        await pushLocalChanges()

        lastSyncDate = Date()
        isSyncing = false
    }

    // MARK: - Push Changes Back

    private func pushLocalChanges() async {
        for task in store.tasks {
            // Only push tasks that originated from a source and were modified locally
            switch task.source {
            case .appleReminders:
                if task.sourceID != nil {
                    try? await appleService.updateTask(task)
                }
            case .microsoftToDo:
                if task.sourceID != nil {
                    try? await microsoftService.updateTask(task)
                }
            case .local:
                break
            }
        }
    }

    // MARK: - Auto Sync

    func startAutoSync(interval: TimeInterval = 300) { // 5 minutes
        stopAutoSync()
        autoSyncTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                await self?.syncAll()
            }
        }
    }

    func stopAutoSync() {
        autoSyncTimer?.invalidate()
        autoSyncTimer = nil
    }

    // MARK: - Source-Specific Sync

    func syncAppleReminders() async {
        guard appleService.isAuthorized else { return }
        let tasks = await appleService.fetchTasks()
        store.mergeTasks(tasks)
    }

    func syncMicrosoftToDo() async {
        guard microsoftService.isAuthenticated else { return }
        do {
            let tasks = try await microsoftService.fetchTasks()
            store.mergeTasks(tasks)
        } catch {
            syncError = "Microsoft To Do sync failed: \(error.localizedDescription)"
        }
    }
}
