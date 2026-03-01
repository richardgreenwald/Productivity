import Foundation

// MARK: - RSS Feed Parser

/// Parses RSS 2.0 and Atom feeds using Foundation's XMLParser.
/// Returns raw RSSItem structs that are later converted to NewsArticle.
final class RSSFeedParser: NSObject {

    // MARK: - Raw Parsed Item

    struct RSSItem {
        var title: String = ""
        var link: String = ""
        var description: String = ""
        var content: String = ""
        var author: String = ""
        var pubDate: String = ""
        var categories: [String] = []
        var imageURL: String? = nil
    }

    // MARK: - Parse Result

    struct ParseResult {
        var feedTitle: String = ""
        var items: [RSSItem] = []
    }

    // MARK: - Parser State

    private var result = ParseResult()
    private var currentItem: RSSItem?
    private var currentElement = ""
    private var currentText = ""
    private var isInsideItem = false
    private var isInsideChannel = false
    private var isAtomFeed = false

    private var continuation: CheckedContinuation<ParseResult, Error>?

    // MARK: - Public API

    /// Fetches and parses an RSS/Atom feed from the given URL.
    func parse(url: URL) async throws -> ParseResult {
        let (data, _) = try await URLSession.shared.data(from: url)
        return try await parse(data: data)
    }

    /// Parses RSS/Atom XML data.
    func parse(data: Data) async throws -> ParseResult {
        return try await withCheckedThrowingContinuation { continuation in
            self.continuation = continuation
            self.result = ParseResult()
            self.currentItem = nil
            self.currentElement = ""
            self.currentText = ""
            self.isInsideItem = false
            self.isInsideChannel = false
            self.isAtomFeed = false

            let parser = XMLParser(data: data)
            parser.delegate = self
            parser.shouldResolveExternalEntities = false

            if !parser.parse() {
                if let error = parser.parserError {
                    continuation.resume(throwing: error)
                } else {
                    continuation.resume(throwing: RSSParserError.unknownError)
                }
                self.continuation = nil
            }
        }
    }
}

// MARK: - Errors

enum RSSParserError: Error, LocalizedError {
    case unknownError
    case invalidFeed
    case networkError(String)

    var errorDescription: String? {
        switch self {
        case .unknownError: return "Unknown parser error"
        case .invalidFeed: return "Invalid RSS/Atom feed format"
        case .networkError(let msg): return "Network error: \(msg)"
        }
    }
}

// MARK: - XMLParserDelegate

extension RSSFeedParser: XMLParserDelegate {

    func parserDidStartDocument(_ parser: XMLParser) {}

    func parser(_ parser: XMLParser, didStartElement elementName: String,
                namespaceURI: String?, qualifiedName: String?,
                attributes attributeDict: [String: String] = [:]) {
        currentElement = elementName.lowercased()
        currentText = ""

        switch currentElement {
        case "feed":
            // Atom feed
            isAtomFeed = true

        case "channel":
            isInsideChannel = true

        case "item", "entry":
            isInsideItem = true
            currentItem = RSSItem()

        case "enclosure", "media:content", "media:thumbnail":
            // Extract image URL from media elements
            if isInsideItem {
                if let url = attributeDict["url"],
                   (attributeDict["type"]?.hasPrefix("image") == true ||
                    currentElement == "media:thumbnail" ||
                    currentElement == "media:content") {
                    currentItem?.imageURL = url
                }
            }

        case "link":
            // Atom feeds use <link href="..." /> attributes
            if isAtomFeed && isInsideItem {
                if let href = attributeDict["href"],
                   attributeDict["rel"] == nil || attributeDict["rel"] == "alternate" {
                    currentItem?.link = href
                }
            } else if isAtomFeed && !isInsideItem {
                if let href = attributeDict["href"], attributeDict["rel"] == "alternate" {
                    // Feed-level link — skip for now
                }
            }

        default:
            break
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        currentText += string
    }

    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let str = String(data: CDATABlock, encoding: .utf8) {
            currentText += str
        }
    }

    func parser(_ parser: XMLParser, didEndElement elementName: String,
                namespaceURI: String?, qualifiedName: String?) {
        let element = elementName.lowercased()
        let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)

        if isInsideItem {
            switch element {
            case "title":
                currentItem?.title = trimmed

            case "link":
                if !isAtomFeed {
                    currentItem?.link = trimmed
                }

            case "description", "summary":
                currentItem?.description = stripHTML(trimmed)

            case "content:encoded", "content":
                currentItem?.content = stripHTML(trimmed)

            case "dc:creator", "author", "name":
                if element == "name" && isAtomFeed {
                    currentItem?.author = trimmed
                } else if element != "name" {
                    currentItem?.author = trimmed
                }

            case "pubdate", "published", "updated", "dc:date":
                if currentItem?.pubDate.isEmpty == true || element == "pubdate" || element == "published" {
                    currentItem?.pubDate = trimmed
                }

            case "category":
                if !trimmed.isEmpty {
                    currentItem?.categories.append(trimmed)
                }

            case "item", "entry":
                if let item = currentItem {
                    result.items.append(item)
                }
                currentItem = nil
                isInsideItem = false

            default:
                break
            }
        } else if isInsideChannel || isAtomFeed {
            if element == "title" && result.feedTitle.isEmpty {
                result.feedTitle = trimmed
            }
        }

        currentText = ""
    }

    func parserDidEndDocument(_ parser: XMLParser) {
        continuation?.resume(returning: result)
        continuation = nil
    }

    func parser(_ parser: XMLParser, parseErrorOccurred parseError: Error) {
        // Only fail if we got zero items — some feeds have minor XML issues
        if result.items.isEmpty {
            continuation?.resume(throwing: parseError)
            continuation = nil
        }
    }

    // MARK: - HTML Stripping

    /// Strips HTML tags from a string, keeping only text content.
    private func stripHTML(_ html: String) -> String {
        guard html.contains("<") else { return html }

        var output = html
        // Replace common block elements with newlines
        let blockTags = ["<br>", "<br/>", "<br />", "</p>", "</div>", "</li>", "</h1>", "</h2>", "</h3>", "</h4>"]
        for tag in blockTags {
            output = output.replacingOccurrences(of: tag, with: "\n", options: .caseInsensitive)
        }

        // Remove all remaining tags
        while let startRange = output.range(of: "<"),
              let endRange = output[startRange.lowerBound...].range(of: ">") {
            output.removeSubrange(startRange.lowerBound...endRange.lowerBound)
        }

        // Decode common HTML entities
        output = output.replacingOccurrences(of: "&amp;", with: "&")
        output = output.replacingOccurrences(of: "&lt;", with: "<")
        output = output.replacingOccurrences(of: "&gt;", with: ">")
        output = output.replacingOccurrences(of: "&quot;", with: "\"")
        output = output.replacingOccurrences(of: "&#39;", with: "'")
        output = output.replacingOccurrences(of: "&apos;", with: "'")
        output = output.replacingOccurrences(of: "&nbsp;", with: " ")
        output = output.replacingOccurrences(of: "&#8217;", with: "\u{2019}")
        output = output.replacingOccurrences(of: "&#8216;", with: "\u{2018}")
        output = output.replacingOccurrences(of: "&#8220;", with: "\u{201C}")
        output = output.replacingOccurrences(of: "&#8221;", with: "\u{201D}")
        output = output.replacingOccurrences(of: "&#8211;", with: "\u{2013}")
        output = output.replacingOccurrences(of: "&#8212;", with: "\u{2014}")

        // Collapse whitespace
        let lines = output.components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Date Parsing Helpers

extension RSSFeedParser {
    /// Parses common RSS/Atom date formats.
    static func parseDate(_ dateString: String) -> Date? {
        let formatters: [DateFormatter] = {
            let formats = [
                "EEE, dd MMM yyyy HH:mm:ss Z",     // RFC 822 (RSS 2.0)
                "EEE, dd MMM yyyy HH:mm:ss zzz",   // RFC 822 variant
                "yyyy-MM-dd'T'HH:mm:ssZ",           // ISO 8601
                "yyyy-MM-dd'T'HH:mm:ss.SSSZ",      // ISO 8601 with millis
                "yyyy-MM-dd'T'HH:mm:ssXXXXX",       // ISO 8601 with timezone
                "yyyy-MM-dd HH:mm:ss",              // Simple datetime
                "yyyy-MM-dd",                        // Date only
            ]
            return formats.map { format in
                let formatter = DateFormatter()
                formatter.dateFormat = format
                formatter.locale = Locale(identifier: "en_US_POSIX")
                formatter.timeZone = TimeZone(secondsFromGMT: 0)
                return formatter
            }
        }()

        let iso = ISO8601DateFormatter()
        iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = iso.date(from: dateString) { return date }

        iso.formatOptions = [.withInternetDateTime]
        if let date = iso.date(from: dateString) { return date }

        for formatter in formatters {
            if let date = formatter.date(from: dateString) {
                return date
            }
        }

        return nil
    }
}
