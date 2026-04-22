import Foundation

// MARK: - Pitch

/// A single story pitch produced by the assignment-editor agent.
struct Pitch: Identifiable, Codable, Equatable {
    var id: UUID
    var rank: Int
    var topic: String
    var subject: String
    var whyOnList: String
    var publications: [PitchPublication]
    var emailPitch: EmailPitch
    var sources: [PitchSource]
    var wordCountLow: Int
    var wordCountHigh: Int

    var primaryPublication: PitchPublication? {
        publications.max(by: { $0.probabilityPercent < $1.probabilityPercent })
    }

    init(
        id: UUID = UUID(),
        rank: Int,
        topic: String,
        subject: String,
        whyOnList: String,
        publications: [PitchPublication],
        emailPitch: EmailPitch,
        sources: [PitchSource],
        wordCountLow: Int = 2000,
        wordCountHigh: Int = 4000
    ) {
        self.id = id
        self.rank = rank
        self.topic = topic
        self.subject = subject
        self.whyOnList = whyOnList
        self.publications = publications
        self.emailPitch = emailPitch
        self.sources = sources
        self.wordCountLow = wordCountLow
        self.wordCountHigh = wordCountHigh
    }
}

// MARK: - Pitch Publication

struct PitchPublication: Codable, Equatable, Hashable, Identifiable {
    var id: UUID
    var name: String
    var probabilityPercent: Int
    var rationale: String

    init(id: UUID = UUID(), name: String, probabilityPercent: Int, rationale: String) {
        self.id = id
        self.name = name
        self.probabilityPercent = probabilityPercent
        self.rationale = rationale
    }
}

// MARK: - Email Pitch

struct EmailPitch: Codable, Equatable {
    var targetPublication: String
    var subjectLine: String
    var body: String
}

// MARK: - Pitch Source

struct PitchSource: Identifiable, Codable, Equatable, Hashable {
    var id: UUID
    var title: String
    var url: URL
    var publisher: String?
    var publishedDate: Date?

    init(
        id: UUID = UUID(),
        title: String,
        url: URL,
        publisher: String? = nil,
        publishedDate: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.url = url
        self.publisher = publisher
        self.publishedDate = publishedDate
    }
}
