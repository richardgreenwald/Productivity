import Foundation
#if canImport(NaturalLanguage)
import NaturalLanguage
#endif

// MARK: - Topic Clustering Service

/// Groups articles by topic using TF-IDF keyword extraction and cosine similarity.
/// Generates editorial summaries, identifies agreement/disagreement across sources.
final class TopicClusteringService {

    // MARK: - Configuration

    /// Minimum cosine similarity to consider two articles as related.
    private let similarityThreshold: Double = 0.15

    /// Minimum number of articles to form a meaningful cluster.
    private let minimumClusterSize = 2

    /// Maximum keywords to extract per article for TF-IDF.
    private let maxKeywordsPerArticle = 30

    // MARK: - Public API

    /// Clusters articles by topic, generates summaries, and returns sorted TopicClusters.
    func clusterArticles(_ articles: [NewsArticle]) -> [TopicCluster] {
        guard articles.count >= minimumClusterSize else { return [] }

        // Step 1: Extract keywords and build TF-IDF vectors
        let tokenizedArticles = articles.map { tokenize($0.analysisText) }
        let idfScores = computeIDF(documents: tokenizedArticles)
        let tfidfVectors = tokenizedArticles.map { computeTFIDF(tokens: $0, idf: idfScores) }

        // Step 2: Compute pairwise similarity matrix
        let similarityMatrix = computeSimilarityMatrix(vectors: tfidfVectors)

        // Step 3: Agglomerative clustering
        let clusterAssignments = agglomerativeClustering(
            similarityMatrix: similarityMatrix,
            threshold: similarityThreshold
        )

        // Step 4: Build clusters
        var clusterMap: [Int: [Int]] = [:]
        for (articleIndex, clusterID) in clusterAssignments.enumerated() {
            clusterMap[clusterID, default: []].append(articleIndex)
        }

        // Step 5: Generate TopicCluster objects
        var topicClusters: [TopicCluster] = []

        for (_, articleIndices) in clusterMap {
            guard articleIndices.count >= minimumClusterSize else { continue }

            let clusterArticles = articleIndices.map { articles[$0] }
            let clusterVectors = articleIndices.map { tfidfVectors[$0] }

            // Determine topic label from top shared keywords
            let topicLabel = inferTopicLabel(articles: clusterArticles, vectors: clusterVectors, idf: idfScores)

            // Extract key themes
            let keyThemes = extractKeyThemes(articles: clusterArticles, vectors: clusterVectors, idf: idfScores)

            // Generate summary
            let summary = generateSummary(articles: clusterArticles, topicLabel: topicLabel)

            // Analyze agreement/disagreement
            let (agreements, disagreements) = analyzePositions(articles: clusterArticles)

            // Count distinct sources
            let distinctSources = Set(clusterArticles.map { $0.sourceID }).count

            let cluster = TopicCluster(
                topic: topicLabel,
                summary: summary,
                keyThemes: keyThemes,
                pointsOfAgreement: agreements,
                pointsOfDisagreement: disagreements,
                articleIDs: clusterArticles.map { $0.id },
                sourceCount: distinctSources,
                generatedDate: Date()
            )
            topicClusters.append(cluster)
        }

        // Sort by source count (popularity) descending, then by article count
        topicClusters.sort { lhs, rhs in
            if lhs.sourceCount != rhs.sourceCount {
                return lhs.sourceCount > rhs.sourceCount
            }
            return lhs.articleIDs.count > rhs.articleIDs.count
        }

        return topicClusters
    }

    // MARK: - Tokenization

    /// Tokenizes text into lowercase words, removing stop words and short tokens.
    private func tokenize(_ text: String) -> [String] {
        var tokens: [String] = []

        #if canImport(NaturalLanguage)
        let tokenizer = NLTokenizer(unit: .word)
        tokenizer.string = text
        tokenizer.enumerateTokens(in: text.startIndex..<text.endIndex) { range, _ in
            let word = String(text[range]).lowercased()
            if word.count >= 3 && !Self.stopWords.contains(word) {
                tokens.append(word)
            }
            return true
        }
        #else
        // Fallback: split on non-alphanumeric characters
        let words = text.lowercased().components(separatedBy: CharacterSet.alphanumerics.inverted)
        tokens = words.filter { $0.count >= 3 && !Self.stopWords.contains($0) }
        #endif

        return tokens
    }

    // MARK: - TF-IDF Computation

    /// Computes inverse document frequency for a corpus.
    private func computeIDF(documents: [[String]]) -> [String: Double] {
        let n = Double(documents.count)
        var documentFrequency: [String: Int] = [:]

        for doc in documents {
            let uniqueTokens = Set(doc)
            for token in uniqueTokens {
                documentFrequency[token, default: 0] += 1
            }
        }

        var idf: [String: Double] = [:]
        for (term, df) in documentFrequency {
            idf[term] = log(n / (1.0 + Double(df)))
        }
        return idf
    }

    /// Computes TF-IDF vector for a single document.
    private func computeTFIDF(tokens: [String], idf: [String: Double]) -> [String: Double] {
        let count = Double(tokens.count)
        guard count > 0 else { return [:] }

        // Term frequency
        var tf: [String: Double] = [:]
        for token in tokens {
            tf[token, default: 0] += 1.0
        }

        // TF-IDF
        var vector: [String: Double] = [:]
        for (term, freq) in tf {
            let termFreq = freq / count
            let inverseDocFreq = idf[term] ?? 0
            let score = termFreq * inverseDocFreq
            if score > 0 {
                vector[term] = score
            }
        }

        // Keep only top N keywords
        if vector.count > maxKeywordsPerArticle {
            let sorted = vector.sorted { $0.value > $1.value }
            vector = Dictionary(uniqueKeysWithValues: Array(sorted.prefix(maxKeywordsPerArticle)))
        }

        return vector
    }

    // MARK: - Similarity Computation

    /// Computes cosine similarity between two sparse vectors.
    private func cosineSimilarity(_ a: [String: Double], _ b: [String: Double]) -> Double {
        var dotProduct = 0.0
        var normA = 0.0
        var normB = 0.0

        for (key, val) in a {
            normA += val * val
            if let bVal = b[key] {
                dotProduct += val * bVal
            }
        }
        for (_, val) in b {
            normB += val * val
        }

        let denom = sqrt(normA) * sqrt(normB)
        guard denom > 0 else { return 0 }
        return dotProduct / denom
    }

    /// Builds the full pairwise similarity matrix.
    private func computeSimilarityMatrix(vectors: [[String: Double]]) -> [[Double]] {
        let n = vectors.count
        var matrix = Array(repeating: Array(repeating: 0.0, count: n), count: n)

        for i in 0..<n {
            matrix[i][i] = 1.0
            for j in (i + 1)..<n {
                let sim = cosineSimilarity(vectors[i], vectors[j])
                matrix[i][j] = sim
                matrix[j][i] = sim
            }
        }

        return matrix
    }

    // MARK: - Agglomerative Clustering

    /// Single-linkage agglomerative clustering.
    /// Returns an array where index i = cluster ID for article i.
    private func agglomerativeClustering(similarityMatrix: [[Double]], threshold: Double) -> [Int] {
        let n = similarityMatrix.count
        guard n > 0 else { return [] }

        // Each article starts in its own cluster
        var clusterIDs = Array(0..<n)
        var nextClusterID = n

        // Find pairs above threshold and merge
        var merged = true
        while merged {
            merged = false
            var bestSim = threshold
            var bestI = -1
            var bestJ = -1

            for i in 0..<n {
                for j in (i + 1)..<n {
                    if clusterIDs[i] != clusterIDs[j] && similarityMatrix[i][j] > bestSim {
                        bestSim = similarityMatrix[i][j]
                        bestI = i
                        bestJ = j
                    }
                }
            }

            if bestI >= 0 && bestJ >= 0 {
                let oldCluster = clusterIDs[bestJ]
                let newCluster = clusterIDs[bestI]
                for k in 0..<n {
                    if clusterIDs[k] == oldCluster {
                        clusterIDs[k] = newCluster
                    }
                }
                merged = true
            }
        }

        // Normalize cluster IDs to be sequential
        var mapping: [Int: Int] = [:]
        var nextID = 0
        for i in 0..<n {
            if mapping[clusterIDs[i]] == nil {
                mapping[clusterIDs[i]] = nextID
                nextID += 1
            }
            clusterIDs[i] = mapping[clusterIDs[i]]!
        }

        return clusterIDs
    }

    // MARK: - Topic Label Inference

    /// Infers a human-readable topic label from the cluster's top keywords.
    private func inferTopicLabel(articles: [NewsArticle], vectors: [[String: Double]], idf: [String: Double]) -> String {
        // Aggregate keyword scores across all articles in the cluster
        var aggregateScores: [String: Double] = [:]
        for vector in vectors {
            for (term, score) in vector {
                aggregateScores[term, default: 0] += score
            }
        }

        // Get top keywords
        let topKeywords = aggregateScores.sorted { $0.value > $1.value }
            .prefix(5)
            .map { $0.key.capitalized }

        // Also check feed categories
        var categoryCounts: [String: Int] = [:]
        for article in articles {
            for category in article.categories {
                let normalized = category.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
                if !normalized.isEmpty && normalized.count > 2 {
                    categoryCounts[normalized, default: 0] += 1
                }
            }
        }

        // If a category appears in majority of articles, use it
        let majorityThreshold = max(2, articles.count / 2)
        if let topCategory = categoryCounts.max(by: { $0.value < $1.value }),
           topCategory.value >= majorityThreshold {
            return topCategory.key.capitalized
        }

        // Build topic from top keywords
        if topKeywords.count >= 2 {
            return topKeywords.prefix(3).joined(separator: ", ")
        }

        return topKeywords.first ?? "General"
    }

    // MARK: - Key Themes Extraction

    /// Extracts the main themes discussed across articles in a cluster.
    private func extractKeyThemes(articles: [NewsArticle], vectors: [[String: Double]], idf: [String: Double]) -> [String] {
        // Find terms that appear across multiple articles in the cluster
        var termArticleCount: [String: Int] = [:]
        for vector in vectors {
            for term in vector.keys {
                termArticleCount[term, default: 0] += 1
            }
        }

        // Filter to terms that appear in at least 2 articles
        let sharedTerms = termArticleCount.filter { $0.value >= min(2, articles.count) }
            .sorted { $0.value > $1.value }
            .prefix(8)
            .map { $0.key.capitalized }

        return Array(sharedTerms)
    }

    // MARK: - Summary Generation

    /// Generates an editorial summary of the topic cluster.
    private func generateSummary(articles: [NewsArticle], topicLabel: String) -> String {
        let sourceNames = Set(articles.map { $0.sourceName })
        let sourceList = sourceNames.sorted().joined(separator: ", ")

        var summary = "\(articles.count) article\(articles.count == 1 ? "" : "s") from \(sourceNames.count) source\(sourceNames.count == 1 ? "" : "s") (\(sourceList)) cover this topic."

        // Add the earliest and latest dates
        let dates = articles.map { $0.publishedDate }.sorted()
        if let earliest = dates.first, let latest = dates.last {
            let formatter = DateFormatter()
            formatter.dateStyle = .medium
            formatter.timeStyle = .short

            if Calendar.current.isDate(earliest, inSameDayAs: latest) {
                summary += " Published \(formatter.string(from: earliest))."
            } else {
                let dayFormatter = DateFormatter()
                dayFormatter.dateStyle = .medium
                summary += " Published between \(dayFormatter.string(from: earliest)) and \(dayFormatter.string(from: latest))."
            }
        }

        return summary
    }

    // MARK: - Agreement / Disagreement Analysis

    /// Analyzes articles in a cluster to find points where writers agree and disagree.
    /// Uses stance detection through framing analysis and keyword sentiment.
    private func analyzePositions(articles: [NewsArticle]) -> (agreements: [String], disagreements: [String]) {
        guard articles.count >= 2 else { return ([], []) }

        var agreements: [String] = []
        var disagreements: [String] = []

        // Extract key phrases from each article
        let articleFrames = articles.map { extractFraming($0) }

        // Find shared entities/topics that multiple articles discuss
        var entityMentions: [String: [(sourceID: String, sourceName: String, sentiment: Sentiment)]] = [:]

        for (index, frame) in articleFrames.enumerated() {
            let article = articles[index]
            for (entity, sentiment) in frame.entitySentiments {
                entityMentions[entity, default: []].append((article.sourceID, article.sourceName, sentiment))
            }
        }

        // Analyze agreement/disagreement on shared entities
        for (entity, mentions) in entityMentions {
            guard mentions.count >= 2 else { continue }

            let uniqueSources = Set(mentions.map { $0.sourceID })
            guard uniqueSources.count >= 2 else { continue }

            let sentiments = mentions.map { $0.sentiment }
            let sourceNames = Array(Set(mentions.map { $0.sourceName })).sorted()

            let positiveCount = sentiments.filter { $0 == .positive }.count
            let negativeCount = sentiments.filter { $0 == .negative }.count
            let neutralCount = sentiments.filter { $0 == .neutral }.count

            let total = sentiments.count

            if positiveCount == total || negativeCount == total {
                // Full agreement
                let stance = positiveCount == total ? "favorably" : "critically"
                agreements.append("\(sourceNames.joined(separator: " and ")) all frame \(entity) \(stance).")
            } else if positiveCount > 0 && negativeCount > 0 {
                // Disagreement
                let positiveNames = zip(mentions, sentiments)
                    .filter { $0.1 == .positive }
                    .map { $0.0.sourceName }
                let negativeNames = zip(mentions, sentiments)
                    .filter { $0.1 == .negative }
                    .map { $0.0.sourceName }

                let posStr = Array(Set(positiveNames)).sorted().joined(separator: ", ")
                let negStr = Array(Set(negativeNames)).sorted().joined(separator: ", ")
                disagreements.append("\(posStr) view\(positiveNames.count == 1 ? "s" : "") \(entity) favorably, while \(negStr) take\(negativeNames.count == 1 ? "s" : "") a more critical stance.")
            } else if neutralCount > 0 && (positiveCount > 0 || negativeCount > 0) {
                // Mixed: some take a stance, others are neutral
                let opinionated = positiveCount > negativeCount ? "positive" : "critical"
                agreements.append("Most sources discuss \(entity), with varying levels of editorial framing.")
            }
        }

        // Check for shared framing themes
        let allThemes = articleFrames.flatMap { $0.framingThemes }
        var themeCounts: [String: Int] = [:]
        for theme in allThemes {
            themeCounts[theme, default: 0] += 1
        }

        for (theme, count) in themeCounts where count >= max(2, articles.count / 2) {
            agreements.append("Multiple sources frame this through the lens of \(theme).")
        }

        // Find unique angles
        for (index, frame) in articleFrames.enumerated() {
            let article = articles[index]
            let uniqueThemes = frame.framingThemes.filter { (themeCounts[$0] ?? 0) <= 1 }
            if let uniqueAngle = uniqueThemes.first {
                disagreements.append("\(article.sourceName) uniquely emphasizes the \(uniqueAngle) angle.")
            }
        }

        // Limit results
        return (
            agreements: Array(agreements.prefix(5)),
            disagreements: Array(disagreements.prefix(5))
        )
    }

    // MARK: - Framing Analysis

    private enum Sentiment: Equatable {
        case positive, negative, neutral
    }

    private struct ArticleFraming {
        var entitySentiments: [(String, Sentiment)]
        var framingThemes: [String]
    }

    /// Extracts framing information from an article using keyword analysis.
    private func extractFraming(_ article: NewsArticle) -> ArticleFraming {
        let text = article.analysisText.lowercased()

        // Extract named entities (simplified: look for capitalized multi-word phrases in original text)
        let entities = extractEntities(from: article.title + " " + article.articleDescription)

        // Determine sentiment for each entity
        var entitySentiments: [(String, Sentiment)] = []
        for entity in entities {
            let sentiment = detectSentimentNearEntity(entity: entity.lowercased(), in: text)
            entitySentiments.append((entity, sentiment))
        }

        // Detect framing themes
        var themes: [String] = []
        for (theme, keywords) in Self.framingThemeKeywords {
            for keyword in keywords {
                if text.contains(keyword) {
                    themes.append(theme)
                    break
                }
            }
        }

        return ArticleFraming(entitySentiments: entitySentiments, framingThemes: themes)
    }

    /// Extracts likely named entities from text (capitalized phrases).
    private func extractEntities(from text: String) -> [String] {
        var entities: [String] = []

        #if canImport(NaturalLanguage)
        let tagger = NLTagger(tagSchemes: [.nameType])
        tagger.string = text

        tagger.enumerateTags(in: text.startIndex..<text.endIndex, unit: .word, scheme: .nameType) { tag, range in
            if let tag = tag, tag == .personalName || tag == .placeName || tag == .organizationName {
                let entity = String(text[range])
                if entity.count >= 2 {
                    entities.append(entity)
                }
            }
            return true
        }
        #endif

        // Fallback: extract capitalized words that aren't at sentence starts
        if entities.isEmpty {
            let words = text.components(separatedBy: .whitespacesAndNewlines)
            var previousWasPeriod = true
            for word in words {
                let cleaned = word.trimmingCharacters(in: .punctuationCharacters)
                if cleaned.isEmpty { continue }

                let firstChar = cleaned[cleaned.startIndex]
                if firstChar.isUppercase && !previousWasPeriod && cleaned.count >= 3 {
                    if !Self.stopWords.contains(cleaned.lowercased()) {
                        entities.append(cleaned)
                    }
                }

                previousWasPeriod = word.hasSuffix(".") || word.hasSuffix("!") || word.hasSuffix("?")
            }
        }

        // Deduplicate
        return Array(Set(entities)).sorted()
    }

    /// Detects sentiment near an entity mention using surrounding keyword analysis.
    private func detectSentimentNearEntity(entity: String, in text: String) -> Sentiment {
        guard let range = text.range(of: entity) else { return .neutral }

        // Look at words within a window of ~100 characters around the entity
        let windowStart = text.index(range.lowerBound, offsetBy: -100, limitedBy: text.startIndex) ?? text.startIndex
        let windowEnd = text.index(range.upperBound, offsetBy: 100, limitedBy: text.endIndex) ?? text.endIndex
        let window = String(text[windowStart..<windowEnd]).lowercased()

        var positiveScore = 0
        var negativeScore = 0

        for word in Self.positiveSignalWords {
            if window.contains(word) { positiveScore += 1 }
        }
        for word in Self.negativeSignalWords {
            if window.contains(word) { negativeScore += 1 }
        }

        if positiveScore > negativeScore + 1 { return .positive }
        if negativeScore > positiveScore + 1 { return .negative }
        return .neutral
    }

    // MARK: - Keyword Lists

    private static let positiveSignalWords = [
        "success", "breakthrough", "progress", "achievement", "victory", "benefit",
        "promising", "opportunity", "growth", "innovation", "reform", "improved",
        "praised", "celebrates", "supports", "welcome", "hopeful", "strong",
        "remarkable", "impressive", "commended", "effective", "popular",
    ]

    private static let negativeSignalWords = [
        "crisis", "failure", "threat", "danger", "scandal", "controversy",
        "decline", "collapse", "disaster", "condemned", "criticized", "warned",
        "concern", "risk", "problem", "backlash", "outrage", "devastating",
        "alarming", "troubling", "rejected", "opposed", "challenged", "flawed",
    ]

    private static let framingThemeKeywords: [String: [String]] = [
        "economic impact": ["economy", "economic", "inflation", "gdp", "recession", "jobs", "employment", "market", "trade"],
        "civil liberties": ["freedom", "liberty", "rights", "amendment", "censorship", "surveillance", "privacy"],
        "public health": ["health", "pandemic", "vaccine", "medical", "hospital", "disease", "healthcare"],
        "national security": ["security", "military", "defense", "intelligence", "terrorism", "border"],
        "cultural shift": ["culture", "tradition", "values", "identity", "generation", "social media"],
        "institutional reform": ["reform", "institution", "regulation", "policy", "governance", "bureaucracy"],
        "technology": ["technology", "artificial intelligence", "algorithm", "digital", "cyber", "data"],
        "environment": ["climate", "environment", "energy", "emissions", "sustainability", "pollution"],
        "education": ["education", "school", "university", "student", "academic", "curriculum"],
        "foreign affairs": ["geopolitical", "diplomatic", "international", "alliance", "sanctions", "conflict"],
        "religious/moral": ["religion", "faith", "moral", "ethical", "church", "spiritual", "conscience"],
        "democratic process": ["democracy", "election", "voting", "legislature", "congress", "parliament"],
    ]

    /// Common English stop words to exclude from keyword analysis.
    static let stopWords: Set<String> = [
        "the", "and", "for", "are", "but", "not", "you", "all", "any", "can", "had", "her",
        "was", "one", "our", "out", "has", "his", "how", "its", "let", "may", "new", "now",
        "old", "see", "way", "who", "did", "get", "got", "him", "hit", "say", "she", "too",
        "use", "been", "each", "from", "have", "here", "high", "into", "just", "like", "long",
        "make", "many", "more", "most", "much", "must", "name", "only", "over", "such", "take",
        "than", "that", "them", "then", "they", "this", "very", "when", "what", "will", "with",
        "your", "also", "back", "been", "come", "could", "about", "after", "being", "every",
        "first", "going", "great", "would", "which", "where", "their", "there", "these", "those",
        "other", "should", "through", "before", "between", "under", "still", "while", "might",
        "since", "could", "thing", "things", "really", "people", "think", "right", "still",
        "well", "some", "even", "same", "another", "because", "however", "though", "around",
        "during", "without", "again", "already", "often", "doing", "using", "based", "part",
        "including", "according", "said", "says", "told", "writes", "wrote", "year", "years",
        "week", "month", "time", "called", "made", "last", "world", "also", "just", "than",
    ]
}
