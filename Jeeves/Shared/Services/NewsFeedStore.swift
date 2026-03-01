import Foundation
import Combine

// MARK: - News Feed Store

/// Persistent store for news articles, daily feeds, and source configuration.
/// Follows the same JSON file persistence pattern as TaskStore.
@MainActor
final class NewsFeedStore: ObservableObject {

    // MARK: - Published Data

    @Published var sources: [NewsSource] = NewsSource.defaultSources
    @Published var articles: [NewsArticle] = []
    @Published var dailyFeeds: [DailyFeed] = []
    @Published var status: FeedGenerationStatus = .idle

    // MARK: - Services

    private let feedService = NewsFeedService()
    private let clusteringService = TopicClusteringService()

    // MARK: - Persistence Paths

    private let storeDirectory: URL
    private var sourcesURL: URL { storeDirectory.appendingPathComponent("news_sources.json") }
    private var articlesURL: URL { storeDirectory.appendingPathComponent("news_articles.json") }
    private var feedsURL: URL { storeDirectory.appendingPathComponent("daily_feeds.json") }

    // MARK: - Computed Properties

    /// The most recent daily feed.
    var latestFeed: DailyFeed? {
        dailyFeeds.sorted { $0.date > $1.date }.first
    }

    /// Whether today's feed has been generated.
    var hasTodaysFeed: Bool {
        guard let latest = latestFeed else { return false }
        return Calendar.current.isDateInToday(latest.generatedAt)
    }

    /// Number of unviewed feeds.
    var unviewedFeedCount: Int {
        dailyFeeds.filter { !$0.isViewed }.count
    }

    /// Articles for a specific daily feed.
    func articles(for feed: DailyFeed) -> [NewsArticle] {
        let allArticleIDs = Set(feed.clusters.flatMap { $0.articleIDs })
        return articles.filter { allArticleIDs.contains($0.id) }
    }

    /// Articles for a specific topic cluster.
    func articles(for cluster: TopicCluster) -> [NewsArticle] {
        let ids = Set(cluster.articleIDs)
        return articles.filter { ids.contains($0.id) }
    }

    // MARK: - Init

    init() {
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first!
        storeDirectory = appSupport.appendingPathComponent("Jeeves", isDirectory: true)

        try? FileManager.default.createDirectory(at: storeDirectory, withIntermediateDirectories: true)
        load()
    }

    // MARK: - Load / Save

    func load() {
        sources = loadJSON(from: sourcesURL) ?? NewsSource.defaultSources
        articles = loadJSON(from: articlesURL) ?? []
        dailyFeeds = loadJSON(from: feedsURL) ?? []
    }

    func save() {
        saveJSON(sources, to: sourcesURL)
        saveJSON(articles, to: articlesURL)
        saveJSON(dailyFeeds, to: feedsURL)
    }

    private func loadJSON<T: Decodable>(from url: URL) -> T? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(T.self, from: data)
    }

    private func saveJSON<T: Encodable>(_ value: T, to url: URL) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(value) else { return }
        try? data.write(to: url)
    }

    // MARK: - Feed Generation

    /// Generates a new daily feed by fetching, clustering, and analyzing articles.
    func generateDailyFeed() async {
        guard !status.isActive else { return }

        // Step 1: Fetch articles
        status = .fetching(progress: 0)
        let newArticles = await feedService.fetchAllSources(sources: sources)

        // Merge new articles (avoid duplicates by URL)
        let existingURLs = Set(articles.map { $0.url.lowercased() })
        let uniqueNew = newArticles.filter { !existingURLs.contains($0.url.lowercased()) }
        articles.append(contentsOf: uniqueNew)

        // Step 2: Cluster articles
        status = .clustering
        let recentArticles = articles.filter {
            let cutoff = Calendar.current.date(byAdding: .hour, value: -48, to: Date()) ?? Date()
            return $0.publishedDate >= cutoff
        }

        let clusters = clusteringService.clusterArticles(recentArticles)

        // Step 3: Analyze
        status = .analyzing

        // Build the daily feed
        let feed = DailyFeed(
            date: Date(),
            clusters: clusters,
            totalArticles: recentArticles.count,
            sourcesScanned: sources.filter({ $0.isEnabled }).count,
            generatedAt: Date()
        )

        dailyFeeds.append(feed)

        // Prune old data: keep last 30 days of feeds and articles
        pruneOldData()

        // Save everything
        save()

        status = .complete
    }

    // MARK: - Source Management

    func updateSource(_ source: NewsSource) {
        if let index = sources.firstIndex(where: { $0.id == source.id }) {
            sources[index] = source
            save()
        }
    }

    func toggleSource(_ sourceID: String) {
        if let index = sources.firstIndex(where: { $0.id == sourceID }) {
            sources[index].isEnabled.toggle()
            save()
        }
    }

    // MARK: - Feed Management

    func markFeedViewed(_ feedID: UUID) {
        if let index = dailyFeeds.firstIndex(where: { $0.id == feedID }) {
            dailyFeeds[index].isViewed = true
            save()
        }
    }

    func toggleClusterExpanded(_ clusterID: UUID, in feedID: UUID) {
        if let feedIndex = dailyFeeds.firstIndex(where: { $0.id == feedID }),
           let clusterIndex = dailyFeeds[feedIndex].clusters.firstIndex(where: { $0.id == clusterID }) {
            dailyFeeds[feedIndex].clusters[clusterIndex].isExpanded.toggle()
            save()
        }
    }

    // MARK: - Article Management

    func markArticleRead(_ articleID: UUID) {
        if let index = articles.firstIndex(where: { $0.id == articleID }) {
            articles[index].isRead = true
            save()
        }
    }

    func toggleBookmark(_ articleID: UUID) {
        if let index = articles.firstIndex(where: { $0.id == articleID }) {
            articles[index].isBookmarked.toggle()
            save()
        }
    }

    var bookmarkedArticles: [NewsArticle] {
        articles.filter { $0.isBookmarked }
            .sorted { $0.publishedDate > $1.publishedDate }
    }

    // MARK: - Data Pruning

    /// Removes feeds and articles older than 30 days to prevent unbounded growth.
    private func pruneOldData() {
        let cutoff = Calendar.current.date(byAdding: .day, value: -30, to: Date()) ?? Date()

        dailyFeeds.removeAll { $0.generatedAt < cutoff }

        // Keep articles that are referenced by remaining feeds or bookmarked
        let referencedIDs = Set(dailyFeeds.flatMap { $0.clusters.flatMap { $0.articleIDs } })
        articles.removeAll { article in
            !article.isBookmarked && !referencedIDs.contains(article.id) && article.fetchedDate < cutoff
        }
    }
}
