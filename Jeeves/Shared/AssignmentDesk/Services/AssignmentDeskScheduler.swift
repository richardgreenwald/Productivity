import Foundation
import Combine

/// Fires the assignment-editor run on a weekly cadence (default: Friday 9 am local).
/// On every app launch, checks whether the last scheduled slot has passed since the last run.
/// If so, fires immediately. Otherwise schedules a Timer for the next slot.
@MainActor
final class AssignmentDeskScheduler: ObservableObject {

    // MARK: - Deps

    private weak var store: PitchStore?
    private let runner: @MainActor () async -> Void
    private var timer: Timer?

    // MARK: - Init

    init(store: PitchStore, runner: @escaping @MainActor () async -> Void) {
        self.store = store
        self.runner = runner
    }

    deinit {
        timer?.invalidate()
    }

    // MARK: - Public

    /// Start the scheduler. Call once on app launch (or when the module is first shown).
    func start() {
        catchUpIfNeeded()
        scheduleNext()
    }

    /// Call after a run completes or settings change.
    func rescheduleAfterRun() {
        guard let store = store else { return }
        let nextFire = store.settings.schedule.nextFireDate(after: Date())
        store.updateSettings { $0.nextScheduledAt = nextFire }
        scheduleNext()
    }

    /// Fire the runner now, off-cycle.
    func fireNow() {
        runImmediately()
    }

    // MARK: - Internal

    private func catchUpIfNeeded() {
        guard
            let store = store,
            store.settings.autoRunEnabled
        else { return }

        let schedule = store.settings.schedule
        let now = Date()

        // The most recent past firing of `schedule` on or before `now`.
        let lookbackStart = now.addingTimeInterval(-8 * 24 * 3600)
        let previousFire = schedule.nextFireDate(after: lookbackStart)

        guard previousFire <= now else { return }

        if let last = store.settings.lastRunAt, last >= previousFire {
            return
        }

        runImmediately()
    }

    private func scheduleNext() {
        timer?.invalidate()

        guard let store = store, store.settings.autoRunEnabled else { return }

        let nextFire = store.settings.schedule.nextFireDate(after: Date())
        store.updateSettings { $0.nextScheduledAt = nextFire }

        let interval = max(nextFire.timeIntervalSinceNow, 1)

        // Cap long timers at 24h and re-evaluate daily (Timer with very long intervals
        // can be unreliable across sleep/wake cycles).
        let effectiveInterval = min(interval, 24 * 3600)
        let willFireNow = effectiveInterval >= interval

        timer = Timer.scheduledTimer(
            withTimeInterval: effectiveInterval,
            repeats: false
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self = self else { return }
                if willFireNow {
                    self.runImmediately()
                    self.scheduleNext()
                } else {
                    // Not our slot yet — just re-evaluate.
                    self.scheduleNext()
                }
            }
        }
    }

    private func runImmediately() {
        guard let store = store, !store.isGenerating else { return }
        Task { @MainActor in
            await runner()
            scheduleNext()
        }
    }
}
