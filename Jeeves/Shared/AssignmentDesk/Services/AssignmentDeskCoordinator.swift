import Foundation

/// Glues the store, Claude client, scheduler, and notifier together so the UI only
/// has to call `run()` or `fireScheduledRun()`.
@MainActor
final class AssignmentDeskCoordinator: ObservableObject {
    let store: PitchStore
    private(set) var scheduler: AssignmentDeskScheduler!

    init(store: PitchStore = PitchStore()) {
        self.store = store
        self.scheduler = AssignmentDeskScheduler(store: store) { [weak self] in
            await self?.run()
        }
    }

    func startSchedulerIfReady() {
        guard store.settings.autoRunEnabled, store.settings.hasAPIKey else { return }
        scheduler.start()
    }

    /// Performs one full run-and-notify cycle.
    func run() async {
        guard !store.isGenerating else { return }

        guard
            let apiKey = (try? KeychainService.loadAPIKey()) ?? nil,
            !apiKey.isEmpty
        else {
            store.endGeneration(error: "No API key configured. Open settings to add one.")
            return
        }

        store.beginGeneration()

        let client = ClaudeClient(apiKey: apiKey, model: store.settings.modelPreference)
        let recentTopics = store.recentTopicTitles()

        do {
            let pitchSet = try await client.generatePitches(
                settings: store.settings,
                recentTopics: recentTopics,
                progress: { [weak store] message in
                    store?.updateProgress(message)
                }
            )
            store.recordPitchSet(pitchSet)
            store.endGeneration()

            if store.settings.notifyOnMacOS {
                AssignmentDeskNotifier.postNewPitchesAvailable(count: pitchSet.pitches.count)
            }
            scheduler.rescheduleAfterRun()
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? "\(error)"
            store.endGeneration(error: message)
            if store.settings.notifyOnMacOS {
                AssignmentDeskNotifier.postRunFailed(message: message)
            }
        }
    }
}
