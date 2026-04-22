import SwiftUI

/// First-launch wizard. Collects the API key and asks whether to fire an initial run.
struct AssignmentDeskOnboardingView: View {
    @ObservedObject var store: PitchStore
    let onFinish: () -> Void

    @State private var apiKeyDraft = ""
    @State private var errorMessage: String?
    @State private var step: Step = .welcome

    enum Step {
        case welcome, apiKey, done
    }

    var body: some View {
        VStack(spacing: 0) {
            headerBar
            Divider()
            Group {
                switch step {
                case .welcome: welcomeStep
                case .apiKey: apiKeyStep
                case .done: doneStep
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .padding(32)
        }
        .background(Color.surfaceBackground)
    }

    private var headerBar: some View {
        HStack {
            Text("Assignment Desk — Setup")
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(.textPrimary)
            Spacer()
            Button("Cancel", action: onFinish)
                .buttonStyle(.plain)
                .foregroundColor(.textSecondary)
                .font(.system(size: 13))
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private var welcomeStep: some View {
        VStack(spacing: 20) {
            Image(systemName: "newspaper.fill")
                .font(.system(size: 56))
                .foregroundColor(.jeevesBlue)
            Text("A standing assignment editor")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.textPrimary)
            Text("Every Friday at 9 am, the Assignment Desk will search current news across your beats and deliver five pitch-ready story ideas — each with a news peg, a historical zoom-out, publication probabilities, a drafted email pitch, and 15–20 sourced links.")
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 440)

            Button("Continue") { step = .apiKey }
                .buttonStyle(.borderedProminent)
                .padding(.top, 8)
        }
    }

    private var apiKeyStep: some View {
        VStack(spacing: 20) {
            Image(systemName: "key.fill")
                .font(.system(size: 48))
                .foregroundColor(.jeevesBlue)
            Text("Connect your Anthropic API key")
                .font(.system(size: 18, weight: .bold))
                .foregroundColor(.textPrimary)
            Text("Your key lives in the macOS Keychain. It is transmitted only to Anthropic to run the agent. Typical cost: $1–$3 per weekly run.")
                .font(.system(size: 12))
                .foregroundColor(.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 440)

            SecureField("sk-ant-…", text: $apiKeyDraft)
                .textFieldStyle(.roundedBorder)
                .frame(maxWidth: 360)

            Link("Don't have one? Create a key →",
                 destination: URL(string: "https://console.anthropic.com/settings/keys")!)
                .font(.system(size: 11))

            if let errorMessage = errorMessage {
                Text(errorMessage).font(.system(size: 11)).foregroundColor(.orange)
            }

            HStack(spacing: 12) {
                Button("Back") { step = .welcome }
                    .buttonStyle(.bordered)
                Button("Save and continue") { commitKey() }
                    .buttonStyle(.borderedProminent)
                    .disabled(apiKeyDraft.trimmingCharacters(in: .whitespaces).isEmpty)
            }
            .padding(.top, 6)
        }
    }

    private var doneStep: some View {
        VStack(spacing: 20) {
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 56))
                .foregroundColor(.green)
            Text("All set")
                .font(.system(size: 22, weight: .bold))
                .foregroundColor(.textPrimary)
            Text("Next scheduled run: \(store.settings.schedule.humanReadable). You can edit beats, publications, and the voice brief in Settings at any time.")
                .font(.system(size: 13))
                .foregroundColor(.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: 440)
            Button("Finish", action: onFinish)
                .buttonStyle(.borderedProminent)
        }
    }

    private func commitKey() {
        do {
            try KeychainService.storeAPIKey(apiKeyDraft.trimmingCharacters(in: .whitespacesAndNewlines))
            store.updateSettings { $0.hasAPIKey = true }
            errorMessage = nil
            Task { await AssignmentDeskNotifier.requestPermissionIfNeeded() }
            step = .done
        } catch {
            errorMessage = "Could not save to Keychain: \(error.localizedDescription)"
        }
    }
}
