import SwiftUI

/// Settings sheet for the Assignment Desk — API key, beats, publications, schedule, model.
struct AssignmentDeskSettingsSheet: View {
    @ObservedObject var store: PitchStore
    let onClose: () -> Void

    @State private var apiKeyDraft: String = ""
    @State private var apiKeyIsSet: Bool = KeychainService.hasAPIKey
    @State private var apiKeyMessage: String?
    @State private var newBeatName = ""
    @State private var newPublicationName = ""
    @State private var newPublicationRelationship: TargetPublication.Relationship = .aspirational

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    apiKeySection
                    Divider()
                    scheduleSection
                    Divider()
                    modelSection
                    Divider()
                    beatsSection
                    Divider()
                    publicationsSection
                    Divider()
                    voiceSection
                }
                .padding(24)
            }
            .background(Color.surfaceBackground)
            .navigationTitle("Assignment Desk Settings")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done", action: onClose)
                }
            }
        }
    }

    // MARK: - API Key

    private var apiKeySection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Anthropic API key", subtitle: "Required. Stored in the macOS Keychain.")
            HStack {
                SecureField(apiKeyIsSet ? "sk-ant-… (stored)" : "sk-ant-…", text: $apiKeyDraft)
                    .textFieldStyle(.roundedBorder)
                Button(apiKeyIsSet ? "Replace" : "Save") {
                    saveAPIKey()
                }
                .disabled(apiKeyDraft.isEmpty)
                if apiKeyIsSet {
                    Button("Remove", role: .destructive) {
                        try? KeychainService.deleteAPIKey()
                        apiKeyIsSet = false
                        store.updateSettings { $0.hasAPIKey = false }
                        apiKeyMessage = "API key removed."
                    }
                }
            }
            if let message = apiKeyMessage {
                Text(message).font(.system(size: 11)).foregroundColor(.textSecondary)
            }
            Link("Get an API key at console.anthropic.com",
                 destination: URL(string: "https://console.anthropic.com/settings/keys")!)
                .font(.system(size: 11))
        }
    }

    private func saveAPIKey() {
        do {
            try KeychainService.storeAPIKey(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines))
            apiKeyIsSet = true
            apiKeyDraft = ""
            store.updateSettings { $0.hasAPIKey = true }
            apiKeyMessage = "API key saved to Keychain."
        } catch {
            apiKeyMessage = "Could not save key: \(error.localizedDescription)"
        }
    }

    // MARK: - Schedule

    private var scheduleSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Schedule", subtitle: store.settings.schedule.humanReadable)
            Toggle("Run automatically on schedule", isOn: Binding(
                get: { store.settings.autoRunEnabled },
                set: { newValue in store.updateSettings { $0.autoRunEnabled = newValue } }
            ))
            HStack(spacing: 12) {
                Picker("Day", selection: Binding(
                    get: { store.settings.schedule.weekday },
                    set: { newValue in store.updateSettings { $0.schedule.weekday = newValue } }
                )) {
                    ForEach(1..<8) { idx in
                        Text(Calendar.current.weekdaySymbols[idx - 1]).tag(idx)
                    }
                }
                .pickerStyle(.menu)

                Stepper(value: Binding(
                    get: { store.settings.schedule.hour },
                    set: { newValue in store.updateSettings { $0.schedule.hour = newValue } }
                ), in: 0...23) {
                    Text("Hour: \(store.settings.schedule.hour)")
                }

                Stepper(value: Binding(
                    get: { store.settings.schedule.minute },
                    set: { newValue in store.updateSettings { $0.schedule.minute = newValue } }
                ), in: 0...59, step: 5) {
                    Text("Minute: \(String(format: "%02d", store.settings.schedule.minute))")
                }
            }
            Toggle("Notify me when a new run is ready", isOn: Binding(
                get: { store.settings.notifyOnMacOS },
                set: { newValue in store.updateSettings { $0.notifyOnMacOS = newValue } }
            ))
        }
    }

    // MARK: - Model

    private var modelSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Model", subtitle: "Opus is best for quality; Sonnet for cost.")
            Picker("Model", selection: Binding(
                get: { store.settings.modelPreference },
                set: { newValue in store.updateSettings { $0.modelPreference = newValue } }
            )) {
                ForEach(ModelChoice.allCases) { choice in
                    Text(choice.label).tag(choice)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
    }

    // MARK: - Beats

    private var beatsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Beats", subtitle: "Topic areas the agent searches.")
            ForEach(store.settings.beats) { beat in
                HStack {
                    Toggle("", isOn: Binding(
                        get: { beat.isEnabled },
                        set: { newValue in
                            store.updateSettings { s in
                                if let idx = s.beats.firstIndex(where: { $0.id == beat.id }) {
                                    s.beats[idx].isEnabled = newValue
                                }
                            }
                        }
                    ))
                    .labelsHidden()
                    Text(beat.name)
                        .font(.system(size: 13))
                        .foregroundColor(beat.isEnabled ? .textPrimary : .textTertiary)
                    Spacer()
                    Button(role: .destructive) {
                        store.updateSettings { $0.beats.removeAll { $0.id == beat.id } }
                    } label: {
                        Image(systemName: "trash").font(.system(size: 11))
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.textTertiary)
                }
            }
            HStack {
                TextField("Add a beat…", text: $newBeatName)
                    .textFieldStyle(.roundedBorder)
                Button("Add") {
                    let trimmed = newBeatName.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { return }
                    store.updateSettings { s in
                        let sortOrder = (s.beats.map(\.sortOrder).max() ?? -1) + 1
                        s.beats.append(Beat(name: trimmed, sortOrder: sortOrder))
                    }
                    newBeatName = ""
                }
                .disabled(newBeatName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: - Publications

    private var publicationsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Publications", subtitle: "Outlets you write for or want to pitch.")
            ForEach(store.settings.publications) { pub in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pub.name).font(.system(size: 13, weight: .medium))
                        Text(pub.relationship.label).font(.system(size: 10)).foregroundColor(.textTertiary)
                    }
                    Spacer()
                    Button(role: .destructive) {
                        store.updateSettings { $0.publications.removeAll { $0.id == pub.id } }
                    } label: {
                        Image(systemName: "trash").font(.system(size: 11))
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(.textTertiary)
                }
            }
            HStack {
                TextField("New publication…", text: $newPublicationName)
                    .textFieldStyle(.roundedBorder)
                Picker("", selection: $newPublicationRelationship) {
                    ForEach(TargetPublication.Relationship.allCases, id: \.self) { r in
                        Text(r.label).tag(r)
                    }
                }
                .labelsHidden()
                Button("Add") {
                    let trimmed = newPublicationName.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { return }
                    store.updateSettings { s in
                        let sortOrder = (s.publications.map(\.sortOrder).max() ?? -1) + 1
                        s.publications.append(TargetPublication(
                            name: trimmed,
                            relationship: newPublicationRelationship,
                            sortOrder: sortOrder
                        ))
                    }
                    newPublicationName = ""
                }
                .disabled(newPublicationName.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
    }

    // MARK: - Voice

    private var voiceSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("Voice brief", subtitle: "The agent uses this to match tone. Edit freely.")
            TextEditor(text: Binding(
                get: { store.settings.voiceDescription },
                set: { newValue in store.updateSettings { $0.voiceDescription = newValue } }
            ))
            .font(.system(size: 12))
            .frame(minHeight: 140)
            .padding(8)
            .background(Color.cardBackground)
            .cornerRadius(6)
            .overlay(RoundedRectangle(cornerRadius: 6).stroke(Color.separator, lineWidth: 1))
        }
    }

    // MARK: - Helper

    private func sectionHeader(_ title: String, subtitle: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.system(size: 15, weight: .semibold)).foregroundColor(.textPrimary)
            Text(subtitle).font(.system(size: 11)).foregroundColor(.textTertiary)
        }
    }
}
