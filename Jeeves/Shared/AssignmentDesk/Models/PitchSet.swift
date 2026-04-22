import Foundation

/// A dated collection of five pitches produced in a single assignment-editor run.
struct PitchSet: Identifiable, Codable, Equatable {
    var id: UUID
    var generatedAt: Date
    var pitches: [Pitch]
    var beats: [String]
    var modelUsed: String
    var summary: String?
    var durationSeconds: Double?
    var isRead: Bool

    init(
        id: UUID = UUID(),
        generatedAt: Date = Date(),
        pitches: [Pitch] = [],
        beats: [String] = [],
        modelUsed: String = "",
        summary: String? = nil,
        durationSeconds: Double? = nil,
        isRead: Bool = false
    ) {
        self.id = id
        self.generatedAt = generatedAt
        self.pitches = pitches
        self.beats = beats
        self.modelUsed = modelUsed
        self.summary = summary
        self.durationSeconds = durationSeconds
        self.isRead = isRead
    }

    /// Short topic labels for dedup-hinting the next run.
    var topicTitles: [String] {
        pitches.map(\.topic)
    }
}
