import Foundation

// MARK: - News Source Configuration

/// Represents a publication that we scan for articles.
struct NewsSource: Identifiable, Codable, Equatable {
    var id: String  // short slug, e.g. "unherd"
    var name: String
    var feedURL: String
    var websiteURL: String
    var isEnabled: Bool

    /// The default set of publications to monitor.
    static let defaultSources: [NewsSource] = [
        NewsSource(id: "unherd", name: "UnHerd", feedURL: "https://unherd.com/feed/", websiteURL: "https://unherd.com", isEnabled: true),
        NewsSource(id: "thefreepress", name: "The Free Press", feedURL: "https://www.thefp.com/feed", websiteURL: "https://www.thefp.com", isEnabled: true),
        NewsSource(id: "hedgehogreview", name: "Hedgehog Review", feedURL: "https://hedgehogreview.com/feed", websiteURL: "https://hedgehogreview.com", isEnabled: true),
        NewsSource(id: "thedispatch", name: "The Dispatch", feedURL: "https://thedispatch.com/feed/", websiteURL: "https://thedispatch.com", isEnabled: true),
        NewsSource(id: "reason", name: "Reason", feedURL: "https://reason.com/latest/feed/", websiteURL: "https://reason.com", isEnabled: true),
        NewsSource(id: "firstthings", name: "First Things", feedURL: "https://www.firstthings.com/rss", websiteURL: "https://www.firstthings.com", isEnabled: true),
        NewsSource(id: "compact", name: "Compact", feedURL: "https://compactmag.com/feed", websiteURL: "https://compactmag.com", isEnabled: true),
        NewsSource(id: "theguardian", name: "The Guardian", feedURL: "https://www.theguardian.com/us/rss", websiteURL: "https://www.theguardian.com", isEnabled: true),
        NewsSource(id: "puck", name: "Puck", feedURL: "https://puck.news/feed/", websiteURL: "https://puck.news", isEnabled: true),
        NewsSource(id: "semafor", name: "Semafor", feedURL: "https://www.semafor.com/feed", websiteURL: "https://www.semafor.com", isEnabled: true),
        NewsSource(id: "commonweal", name: "Commonweal", feedURL: "https://www.commonwealmagazine.org/feed", websiteURL: "https://www.commonwealmagazine.org", isEnabled: true),
        NewsSource(id: "america", name: "America", feedURL: "https://www.americamagazine.org/feeds/default", websiteURL: "https://www.americamagazine.org", isEnabled: true),
    ]
}

// MARK: - News Article

/// A single article fetched from an RSS feed.
struct NewsArticle: Identifiable, Codable, Equatable {
    var id: UUID
    var title: String
    var articleDescription: String  // summary or description from the feed
    var content: String             // full content if available, otherwise same as description
    var author: String
    var url: String
    var imageURL: String?
    var publishedDate: Date
    var fetchedDate: Date
    var sourceID: String            // matches NewsSource.id
    var sourceName: String
    var categories: [String]        // categories/tags from the feed
    var isRead: Bool
    var isBookmarked: Bool

    init(
        id: UUID = UUID(),
        title: String,
        articleDescription: String = "",
        content: String = "",
        author: String = "",
        url: String,
        imageURL: String? = nil,
        publishedDate: Date = Date(),
        fetchedDate: Date = Date(),
        sourceID: String,
        sourceName: String,
        categories: [String] = [],
        isRead: Bool = false,
        isBookmarked: Bool = false
    ) {
        self.id = id
        self.title = title
        self.articleDescription = articleDescription
        self.content = content
        self.author = author
        self.url = url
        self.imageURL = imageURL
        self.publishedDate = publishedDate
        self.fetchedDate = fetchedDate
        self.sourceID = sourceID
        self.sourceName = sourceName
        self.categories = categories
        self.isRead = isRead
        self.isBookmarked = isBookmarked
    }

    /// Combined text used for topic analysis.
    var analysisText: String {
        [title, articleDescription, content].joined(separator: " ")
    }
}

// MARK: - Topic Cluster

/// A group of articles on a related topic, with editorial analysis.
struct TopicCluster: Identifiable, Codable, Equatable {
    var id: UUID
    var topic: String               // inferred topic label
    var summary: String             // editorial summary of the topic
    var keyThemes: [String]         // key themes across articles
    var pointsOfAgreement: [String] // where writers agree
    var pointsOfDisagreement: [String] // where writers disagree
    var articleIDs: [UUID]          // references to NewsArticle IDs
    var sourceCount: Int            // number of distinct sources covering this topic
    var generatedDate: Date
    var isExpanded: Bool            // UI state: whether the cluster is expanded

    init(
        id: UUID = UUID(),
        topic: String,
        summary: String = "",
        keyThemes: [String] = [],
        pointsOfAgreement: [String] = [],
        pointsOfDisagreement: [String] = [],
        articleIDs: [UUID] = [],
        sourceCount: Int = 0,
        generatedDate: Date = Date(),
        isExpanded: Bool = false
    ) {
        self.id = id
        self.topic = topic
        self.summary = summary
        self.keyThemes = keyThemes
        self.pointsOfAgreement = pointsOfAgreement
        self.pointsOfDisagreement = pointsOfDisagreement
        self.articleIDs = articleIDs
        self.sourceCount = sourceCount
        self.generatedDate = generatedDate
        self.isExpanded = isExpanded
    }
}

// MARK: - Daily Feed

/// A complete daily feed containing topic clusters and their articles.
struct DailyFeed: Identifiable, Codable, Equatable {
    var id: UUID
    var date: Date
    var clusters: [TopicCluster]    // sorted by sourceCount descending (most popular first)
    var totalArticles: Int
    var sourcesScanned: Int
    var generatedAt: Date
    var isViewed: Bool

    init(
        id: UUID = UUID(),
        date: Date = Date(),
        clusters: [TopicCluster] = [],
        totalArticles: Int = 0,
        sourcesScanned: Int = 0,
        generatedAt: Date = Date(),
        isViewed: Bool = false
    ) {
        self.id = id
        self.date = date
        self.clusters = clusters
        self.totalArticles = totalArticles
        self.sourcesScanned = sourcesScanned
        self.generatedAt = generatedAt
        self.isViewed = isViewed
    }
}

// MARK: - Feed Generation Status

enum FeedGenerationStatus: Codable, Equatable {
    case idle
    case fetching(progress: Double)  // 0.0 - 1.0
    case clustering
    case analyzing
    case complete
    case failed(String)

    var displayText: String {
        switch self {
        case .idle: return "Waiting for next scheduled run"
        case .fetching(let progress): return "Fetching articles (\(Int(progress * 100))%)"
        case .clustering: return "Grouping articles by topic"
        case .analyzing: return "Analyzing perspectives"
        case .complete: return "Feed ready"
        case .failed(let error): return "Error: \(error)"
        }
    }

    var isActive: Bool {
        switch self {
        case .idle, .complete, .failed: return false
        default: return true
        }
    }
}
