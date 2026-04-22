import SwiftUI

/// Main pane for the Assignment Desk sidebar item.
/// Shows current run status, latest pitch set, and history drawer.
struct AssignmentDeskScreen: View {
    @ObservedObject var coordinator: AssignmentDeskCoordinator
    @State private var showingSettings = false
    @State private var showingOnboarding = false
    @State private var selectedSetID: UUID?
    @State private var expandedPitchID: UUID?

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()

            if !coordinator.store.settings.hasAPIKey {
                emptyStateNoKey
            } else if coordinator.store.pitchSets.isEmpty && !coordinator.store.isGenerating {
                emptyStateNoRuns
            } else {
                contentArea
            }
        }
        .background(Color.surfaceBackground)
        .sheet(isPresented: $showingSettings) {
            AssignmentDeskSettingsSheet(store: coordinator.store) {
                showingSettings = false
            }
            #if os(macOS)
            .frame(width: 620, height: 680)
            #endif
        }
        .sheet(isPresented: $showingOnboarding) {
            AssignmentDeskOnboardingView(store: coordinator.store) {
                showingOnboarding = false
                coordinator.startSchedulerIfReady()
            }
            #if os(macOS)
            .frame(width: 560, height: 520)
            #endif
        }
        .onAppear {
            if !coordinator.store.settings.hasAPIKey {
                showingOnboarding = true
            } else {
                coordinator.startSchedulerIfReady()
            }
            if selectedSetID == nil {
                selectedSetID = coordinator.store.latestSet?.id
            }
        }
    }

    // MARK: - Header

    private var header: some View {
        HStack(alignment: .center, spacing: 16) {
            VStack(alignment: .leading, spacing: 4) {
                Text("Assignment Desk")
                    .font(.system(size: 24, weight: .bold))
                    .foregroundColor(.textPrimary)
                statusLine
            }

            Spacer()

            Button {
                Task { await coordinator.run() }
            } label: {
                HStack(spacing: 6) {
                    if coordinator.store.isGenerating {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(systemName: "sparkles")
                    }
                    Text(coordinator.store.isGenerating ? "Researching…" : "Run now")
                        .font(.system(size: 13, weight: .medium))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.jeevesBlue)
                .foregroundColor(.white)
                .cornerRadius(8)
            }
            .buttonStyle(.plain)
            .disabled(coordinator.store.isGenerating || !coordinator.store.settings.hasAPIKey)

            Button {
                showingSettings = true
            } label: {
                Image(systemName: "gearshape")
                    .font(.system(size: 16))
                    .foregroundColor(.textSecondary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 18)
    }

    @ViewBuilder
    private var statusLine: some View {
        if let error = coordinator.store.lastError {
            HStack(spacing: 6) {
                Image(systemName: "exclamationmark.triangle.fill").foregroundColor(.orange)
                Text(error).foregroundColor(.textSecondary)
            }
            .font(.system(size: 12))
        } else if coordinator.store.isGenerating {
            HStack(spacing: 6) {
                Image(systemName: "dot.radiowaves.left.and.right").foregroundColor(.jeevesBlue)
                Text(coordinator.store.currentProgress ?? "Working…")
                    .foregroundColor(.textSecondary)
            }
            .font(.system(size: 12))
        } else if let nextAt = coordinator.store.settings.nextScheduledAt {
            Text("Next scheduled run: \(nextAt.formatted(date: .abbreviated, time: .shortened)) — \(coordinator.store.settings.schedule.humanReadable)")
                .font(.system(size: 12))
                .foregroundColor(.textSecondary)
        } else {
            Text(coordinator.store.settings.schedule.humanReadable)
                .font(.system(size: 12))
                .foregroundColor(.textSecondary)
        }
    }

    // MARK: - Content

    private var contentArea: some View {
        HStack(spacing: 0) {
            historyRail
            Divider()
            pitchDetailArea
        }
    }

    private var historyRail: some View {
        List(selection: $selectedSetID) {
            ForEach(coordinator.store.pitchSets) { set in
                historyRow(for: set)
                    .tag(set.id as UUID?)
            }
        }
        .listStyle(.sidebar)
        .frame(width: 260)
    }

    private func historyRow(for set: PitchSet) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 6) {
                if !set.isRead {
                    Circle().fill(Color.jeevesBlue).frame(width: 7, height: 7)
                }
                Text(set.generatedAt.formatted(date: .abbreviated, time: .omitted))
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(.textPrimary)
            }
            Text("\(set.pitches.count) pitches · \(set.modelUsed.components(separatedBy: "-").prefix(2).joined(separator: " "))")
                .font(.system(size: 11))
                .foregroundColor(.textTertiary)
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder
    private var pitchDetailArea: some View {
        if let id = selectedSetID, let set = coordinator.store.pitchSets.first(where: { $0.id == id }) {
            PitchSetDetailView(
                set: set,
                expandedPitchID: $expandedPitchID,
                onMarkRead: { coordinator.store.markRead(set.id) },
                onDelete: {
                    coordinator.store.delete(set.id)
                    selectedSetID = coordinator.store.latestSet?.id
                }
            )
        } else {
            VStack(spacing: 12) {
                Image(systemName: "tray")
                    .font(.system(size: 48))
                    .foregroundColor(.textTertiary)
                Text("Select a run")
                    .font(.system(size: 16))
                    .foregroundColor(.textSecondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: - Empty States

    private var emptyStateNoKey: some View {
        VStack(spacing: 16) {
            Image(systemName: "key.fill")
                .font(.system(size: 48))
                .foregroundColor(.textTertiary)
            Text("Connect your Anthropic API key")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.textPrimary)
            Text("The Assignment Desk calls Claude with web search enabled. Your key stays in the macOS Keychain and is never transmitted except to Anthropic.")
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button("Set up") { showingOnboarding = true }
                .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }

    private var emptyStateNoRuns: some View {
        VStack(spacing: 16) {
            Image(systemName: "sparkles")
                .font(.system(size: 48))
                .foregroundColor(.jeevesBlue.opacity(0.6))
            Text("No runs yet")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(.textPrimary)
            Text("First run will happen automatically \(coordinator.store.settings.schedule.humanReadable.lowercased()), or click Run now to fire one off.")
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 420)
            Button("Run now") {
                Task { await coordinator.run() }
            }
            .buttonStyle(.borderedProminent)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(40)
    }
}

// MARK: - Pitch Set Detail

struct PitchSetDetailView: View {
    let set: PitchSet
    @Binding var expandedPitchID: UUID?
    let onMarkRead: () -> Void
    let onDelete: () -> Void

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                header

                if let summary = set.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.system(size: 14))
                        .foregroundColor(.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                ForEach(set.pitches.sorted(by: { $0.rank < $1.rank })) { pitch in
                    PitchCardView(
                        pitch: pitch,
                        isExpanded: expandedPitchID == pitch.id,
                        onToggle: {
                            expandedPitchID = (expandedPitchID == pitch.id) ? nil : pitch.id
                        }
                    )
                }
            }
            .padding(24)
        }
        .onAppear {
            if !set.isRead { onMarkRead() }
        }
    }

    private var header: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 4) {
                Text(set.generatedAt.formatted(date: .complete, time: .shortened))
                    .font(.system(size: 20, weight: .bold))
                    .foregroundColor(.textPrimary)
                Text("Model: \(set.modelUsed) · \(set.pitches.count) pitches")
                    .font(.system(size: 12))
                    .foregroundColor(.textTertiary)
            }
            Spacer()
            Menu {
                Button("Delete run", role: .destructive, action: onDelete)
            } label: {
                Image(systemName: "ellipsis.circle")
                    .font(.system(size: 18))
                    .foregroundColor(.textSecondary)
            }
            #if os(macOS)
            .menuStyle(.borderlessButton)
            .fixedSize()
            #endif
        }
    }
}
