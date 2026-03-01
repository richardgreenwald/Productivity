import Foundation

// MARK: - News Feed Service

/// Fetches articles from all configured news sources via RSS feeds.
/// Converts raw RSS items into NewsArticle models, deduplicates, and filters
/// to articles published within the last 24 hours.
@MainActor
final class NewsFeedService: ObservableObject {

    @Published var status: FeedGenerationStatus = .idle
    @Published var lastFetchDate: Date?
    @Published var fetchErrors: [String: String] = [:]  // sourceID -> error message

    private let session: URLSession

    init() {
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        config.timeoutIntervalForResource = 60
        config.httpAdditionalHeaders = [
            "User-Agent": "Jeeves/1.0 (News Aggregator)",
            "Accept": "application/rss+xml, application/xml, application/atom+xml, text/xml, */*"
        ]
        self.session = URLSession(configuration: config)
    }

    // MARK: - Fetch All Sources

    /// Fetches articles from all enabled sources concurrently.
    /// Returns articles published within the specified lookback window.
    func fetchAllSources(
        sources: [NewsSource],
        lookbackHours: Int = 48
    ) async -> [NewsArticle] {
        let enabledSources = sources.filter { $0.isEnabled }
        guard !enabledSources.isEmpty else { return [] }

        status = .fetching(progress: 0)
        fetchErrors = [:]

        let cutoffDate = Calendar.current.date(byAdding: .hour, value: -lookbackHours, to: Date()) ?? Date()
        var allArticles: [NewsArticle] = []
        var completedCount = 0

        // Fetch each source concurrently using a TaskGroup
        await withTaskGroup(of: (String, [NewsArticle], String?).self) { group in
            for source in enabledSources {
                group.addTask { [self] in
                    do {
                        let articles = try await self.fetchSource(source, cutoffDate: cutoffDate)
                        return (source.id, articles, nil)
                    } catch {
                        return (source.id, [], error.localizedDescription)
                    }
                }
            }

            for await (sourceID, articles, error) in group {
                completedCount += 1
                let progress = Double(completedCount) / Double(enabledSources.count)
                status = .fetching(progress: progress)

                if let error = error {
                    fetchErrors[sourceID] = error
                } else {
                    allArticles.append(contentsOf: articles)
                }
            }
        }

        // Deduplicate by URL
        var seenURLs = Set<String>()
        allArticles = allArticles.filter { article in
            let normalized = article.url.lowercased().trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            if seenURLs.contains(normalized) { return false }
            seenURLs.insert(normalized)
            return true
        }

        // Sort by publish date, newest first
        allArticles.sort { $0.publishedDate > $1.publishedDate }

        lastFetchDate = Date()
        return allArticles
    }

    // MARK: - Fetch Single Source

    /// Fetches and parses a single RSS feed, returning NewsArticle models.
    private func fetchSource(_ source: NewsSource, cutoffDate: Date) async throws -> [NewsArticle] {
        guard let url = URL(string: source.feedURL) else {
            throw RSSParserError.invalidFeed
        }

        let parser = RSSFeedParser()
        let result = try await parser.parse(url: url)

        return result.items.compactMap { item -> NewsArticle? in
            // Parse the publication date
            let pubDate = RSSFeedParser.parseDate(item.pubDate) ?? Date()

            // Skip articles older than the cutoff
            guard pubDate >= cutoffDate else { return nil }

            // Skip items without a title or link
            guard !item.title.isEmpty, !item.link.isEmpty else { return nil }

            return NewsArticle(
                title: item.title,
                articleDescription: item.description,
                content: item.content.isEmpty ? item.description : item.content,
                author: item.author,
                url: item.link,
                imageURL: item.imageURL,
                publishedDate: pubDate,
                fetchedDate: Date(),
                sourceID: source.id,
                sourceName: source.name,
                categories: item.categories
            )
        }
    }
}
