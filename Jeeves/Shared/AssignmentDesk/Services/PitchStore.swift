import Foundation
import Combine

/// Persistent local store for the assignment-editor module:
/// pitch history, settings, and in-flight run state.
@MainActor
final class PitchStore: ObservableObject {

    // MARK: - Published State

    @Published var pitchSets: [PitchSet] = []
    @Published var settings: AssignmentDeskSettings = AssignmentDeskSettings()
    @Published var isGenerating: Bool = false
    @Published var lastError: String?
    @Published var currentProgress: String?

    // MARK: - Paths

    private let storeDirectory: URL
    private var pitchSetsURL: URL { storeDirectory.appendingPathComponent("pitch-sets.json") }
    private var settingsURL: URL { storeDirectory.appendingPathComponent("settings.json") }

    // MARK: - Init

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        storeDirectory = appSupport
            .appendingPathComponent("Jeeves", isDirectory: true)
            .appendingPathComponent("AssignmentDesk", isDirectory: true)

        try? FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
        load()
    }

    // MARK: - Load / Save

    func load() {
        pitchSets = loadJSON(from: pitchSetsURL) ?? []
        settings = loadJSON(from: settingsURL) ?? AssignmentDeskSettings()
        settings.hasAPIKey = KeychainService.hasAPIKey
    }

    func save() {
        saveJSON(pitchSets, to: pitchSetsURL)
        saveJSON(settings, to: settingsURL)
    }

    private func loadJSON<T: Decodable>(from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(T.self, from: data)
    }

    private func saveJSON<T: Encodable>(_ value: T, to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: url, options: .atomic)
    }

    // MARK: - Pitch Sets

    func recordPitchSet(_ set: PitchSet) {
        pitchSets.insert(set, at: 0)
        // Keep the most recent 26 runs (~six months weekly).
        if pitchSets.count > 26 {
            pitchSets = Array(pitchSets.prefix(26))
        }
        settings.lastRunAt = set.generatedAt
        save()
    }

    func markRead(_ setID: UUID) {
        guard let index = pitchSets.firstIndex(where: { $0.id == setID }) else { return }
        pitchSets[index].isRead = true
        save()
    }

    func delete(_ setID: UUID) {
        pitchSets.removeAll { $0.id == setID }
        save()
    }

    var latestSet: PitchSet? { pitchSets.first }

    var unreadCount: Int { pitchSets.filter { !$0.isRead }.count }

    /// Topic titles from the last few runs — passed to the agent to hint de-duplication.
    func recentTopicTitles(maxRuns: Int = 4) -> [String] {
        pitchSets.prefix(maxRuns).flatMap(\.topicTitles)
    }

    // MARK: - Settings Mutations

    func updateSettings(_ mutate: (inout AssignmentDeskSettings) -> Void) {
        mutate(&settings)
        save()
    }

    // MARK: - Run State

    func beginGeneration() {
        isGenerating = true
        lastError = nil
        currentProgress = "Starting research…"
    }

    func updateProgress(_ message: String) {
        currentProgress = message
    }

    func endGeneration(error: String? = nil) {
        isGenerating = false
        currentProgress = nil
        lastError = error
    }
}
