import Foundation
#if canImport(AuthenticationServices)
import AuthenticationServices
#endif

/// Service for reading/writing tasks from Microsoft To Do via Microsoft Graph API.
/// Uses OAuth 2.0 with MSAL-like flow via ASWebAuthenticationSession.
final class MicrosoftToDoService: ObservableObject {
    // MARK: - Configuration

    struct Configuration {
        var clientID: String
        var redirectURI: String
        var scopes: [String]

        static let `default` = Configuration(
            clientID: "YOUR_CLIENT_ID",
            redirectURI: "msauth.com.jeeves.app://auth",
            scopes: ["Tasks.ReadWrite", "User.Read"]
        )
    }

    // MARK: - Token Storage

    struct TokenInfo: Codable {
        var accessToken: String
        var refreshToken: String?
        var expiresAt: Date
    }

    // MARK: - Graph API Models

    struct GraphTaskList: Codable {
        let id: String
        let displayName: String
        let isOwner: Bool?
        let isShared: Bool?
    }

    struct GraphTaskListsResponse: Codable {
        let value: [GraphTaskList]
    }

    struct GraphTask: Codable {
        let id: String?
        let title: String
        let status: String?
        let importance: String?
        let body: GraphBody?
        let dueDateTime: GraphDateTime?
        let startDateTime: GraphDateTime?
        let completedDateTime: GraphDateTime?
        let createdDateTime: String?
        let lastModifiedDateTime: String?
        let isReminderOn: Bool?
        let recurrence: GraphRecurrence?
    }

    struct GraphBody: Codable {
        let content: String?
        let contentType: String?
    }

    struct GraphDateTime: Codable {
        let dateTime: String
        let timeZone: String
    }

    struct GraphRecurrence: Codable {
        let pattern: GraphRecurrencePattern?
    }

    struct GraphRecurrencePattern: Codable {
        let type: String?
        let interval: Int?
    }

    struct GraphTasksResponse: Codable {
        let value: [GraphTask]
    }

    // MARK: - Properties

    private let config: Configuration
    @Published var isAuthenticated = false
    @Published var availableLists: [GraphTaskList] = []
    private var tokenInfo: TokenInfo?
    private let session = URLSession.shared
    private let graphBaseURL = "https://graph.microsoft.com/v1.0"

    private static let tokenKey = "com.jeeves.microsoft.token"

    init(config: Configuration = .default) {
        self.config = config
        loadToken()
    }

    // MARK: - Token Persistence

    private func loadToken() {
        if let data = UserDefaults.standard.data(forKey: Self.tokenKey),
           let token = try? JSONDecoder().decode(TokenInfo.self, from: data) {
            self.tokenInfo = token
            self.isAuthenticated = token.expiresAt > Date()
        }
    }

    private func saveToken(_ token: TokenInfo) {
        self.tokenInfo = token
        self.isAuthenticated = true
        if let data = try? JSONEncoder().encode(token) {
            UserDefaults.standard.set(data, forKey: Self.tokenKey)
        }
    }

    func signOut() {
        tokenInfo = nil
        isAuthenticated = false
        availableLists = []
        UserDefaults.standard.removeObject(forKey: Self.tokenKey)
    }

    // MARK: - Authentication

    func authenticate() async throws {
        let authURL = buildAuthURL()
        let callbackURL = try await performWebAuth(url: authURL)
        let code = try extractAuthCode(from: callbackURL)
        let token = try await exchangeCodeForToken(code)
        await MainActor.run { saveToken(token) }
    }

    private func buildAuthURL() -> URL {
        var components = URLComponents(string: "https://login.microsoftonline.com/common/oauth2/v2.0/authorize")!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: config.clientID),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "redirect_uri", value: config.redirectURI),
            URLQueryItem(name: "scope", value: config.scopes.joined(separator: " ")),
            URLQueryItem(name: "response_mode", value: "query"),
            URLQueryItem(name: "prompt", value: "select_account")
        ]
        return components.url!
    }

    private func performWebAuth(url: URL) async throws -> URL {
        #if canImport(AuthenticationServices)
        return try await withCheckedThrowingContinuation { continuation in
            let session = ASWebAuthenticationSession(
                url: url,
                callbackURLScheme: "msauth.com.jeeves.app"
            ) { callbackURL, error in
                if let error = error {
                    continuation.resume(throwing: error)
                } else if let callbackURL = callbackURL {
                    continuation.resume(returning: callbackURL)
                } else {
                    continuation.resume(throwing: AuthError.noCallback)
                }
            }
            session.prefersEphemeralWebBrowserSession = false

            DispatchQueue.main.async {
                #if os(macOS)
                session.presentationContextProvider = MacOSAuthPresenter.shared
                #endif
                session.start()
            }
        }
        #else
        throw AuthError.unsupportedPlatform
        #endif
    }

    private func extractAuthCode(from url: URL) throws -> String {
        guard let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
            throw AuthError.noAuthCode
        }
        return code
    }

    private func exchangeCodeForToken(_ code: String) async throws -> TokenInfo {
        let url = URL(string: "https://login.microsoftonline.com/common/oauth2/v2.0/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let bodyParams = [
            "client_id": config.clientID,
            "code": code,
            "redirect_uri": config.redirectURI,
            "grant_type": "authorization_code",
            "scope": config.scopes.joined(separator: " ")
        ]
        request.httpBody = bodyParams
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, _) = try await session.data(for: request)

        struct TokenResponse: Codable {
            let access_token: String
            let refresh_token: String?
            let expires_in: Int
        }

        let response = try JSONDecoder().decode(TokenResponse.self, from: data)
        return TokenInfo(
            accessToken: response.access_token,
            refreshToken: response.refresh_token,
            expiresAt: Date().addingTimeInterval(TimeInterval(response.expires_in))
        )
    }

    private func refreshAccessToken() async throws {
        guard let refreshToken = tokenInfo?.refreshToken else {
            throw AuthError.noRefreshToken
        }

        let url = URL(string: "https://login.microsoftonline.com/common/oauth2/v2.0/token")!
        var request = URLRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let bodyParams = [
            "client_id": config.clientID,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token",
            "scope": config.scopes.joined(separator: " ")
        ]
        request.httpBody = bodyParams
            .map { "\($0.key)=\($0.value.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? $0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, _) = try await session.data(for: request)

        struct TokenResponse: Codable {
            let access_token: String
            let refresh_token: String?
            let expires_in: Int
        }

        let response = try JSONDecoder().decode(TokenResponse.self, from: data)
        let newToken = TokenInfo(
            accessToken: response.access_token,
            refreshToken: response.refresh_token ?? refreshToken,
            expiresAt: Date().addingTimeInterval(TimeInterval(response.expires_in))
        )
        await MainActor.run { saveToken(newToken) }
    }

    // MARK: - API Helpers

    private func authorizedRequest(url: URL) async throws -> URLRequest {
        if let token = tokenInfo, token.expiresAt < Date() {
            try await refreshAccessToken()
        }
        guard let token = tokenInfo else { throw AuthError.notAuthenticated }

        var request = URLRequest(url: url)
        request.setValue("Bearer \(token.accessToken)", forHTTPHeaderField: "Authorization")
        return request
    }

    // MARK: - Fetch Lists

    func fetchLists() async throws {
        let url = URL(string: "\(graphBaseURL)/me/todo/lists")!
        let request = try await authorizedRequest(url: url)
        let (data, _) = try await session.data(for: request)
        let response = try JSONDecoder().decode(GraphTaskListsResponse.self, from: data)
        await MainActor.run { self.availableLists = response.value }
    }

    // MARK: - Fetch Tasks

    func fetchTasks(from listIDs: [String]? = nil) async throws -> [UnifiedTask] {
        if availableLists.isEmpty {
            try await fetchLists()
        }

        let lists: [GraphTaskList]
        if let listIDs = listIDs {
            lists = availableLists.filter { listIDs.contains($0.id) }
        } else {
            lists = availableLists
        }

        var allTasks: [UnifiedTask] = []

        for list in lists {
            let url = URL(string: "\(graphBaseURL)/me/todo/lists/\(list.id)/tasks")!
            let request = try await authorizedRequest(url: url)
            let (data, _) = try await session.data(for: request)
            let response = try JSONDecoder().decode(GraphTasksResponse.self, from: data)

            let tasks = response.value.map { graphTask in
                convertToUnifiedTask(graphTask, listID: list.id)
            }
            allTasks.append(contentsOf: tasks)
        }

        return allTasks
    }

    private func convertToUnifiedTask(_ graphTask: GraphTask, listID: String) -> UnifiedTask {
        let isCompleted = graphTask.status == "completed"
        let isoFormatter = ISO8601DateFormatter()
        isoFormatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]

        let createdDate: Date
        if let dateStr = graphTask.createdDateTime {
            createdDate = isoFormatter.date(from: dateStr) ?? Date()
        } else {
            createdDate = Date()
        }

        let modifiedDate: Date
        if let dateStr = graphTask.lastModifiedDateTime {
            modifiedDate = isoFormatter.date(from: dateStr) ?? Date()
        } else {
            modifiedDate = Date()
        }

        let dueDate = parseMSDate(graphTask.dueDateTime)
        let startDate = parseMSDate(graphTask.startDateTime)
        let completedDate = parseMSDate(graphTask.completedDateTime)

        let priority: TaskPriority
        switch graphTask.importance {
        case "high": priority = .high
        case "normal": priority = .medium
        case "low": priority = .low
        default: priority = .none
        }

        let schedule: TaskSchedule
        if let start = startDate {
            if Calendar.current.isDateInToday(start) {
                schedule = .today
            } else if start > Date() {
                schedule = .upcoming(start)
            } else {
                schedule = .anytime
            }
        } else {
            schedule = .inbox
        }

        var recurrence: RecurrenceRule?
        if let pattern = graphTask.recurrence?.pattern {
            let freq: RecurrenceRule.Frequency
            switch pattern.type {
            case "daily": freq = .daily
            case "weekly": freq = .weekly
            case "absoluteMonthly", "relativeMonthly": freq = .monthly
            case "absoluteYearly", "relativeYearly": freq = .yearly
            default: freq = .daily
            }
            recurrence = RecurrenceRule(frequency: freq, interval: pattern.interval ?? 1)
        }

        return UnifiedTask(
            title: graphTask.title,
            notes: graphTask.body?.content ?? "",
            isCompleted: isCompleted,
            completedDate: completedDate,
            createdDate: createdDate,
            modifiedDate: modifiedDate,
            dueDate: dueDate,
            startDate: startDate,
            schedule: schedule,
            priority: priority,
            recurrence: recurrence,
            source: .microsoftToDo,
            sourceID: graphTask.id,
            sourceListID: listID
        )
    }

    private func parseMSDate(_ dt: GraphDateTime?) -> Date? {
        guard let dt = dt else { return nil }
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSSSSS"
        formatter.timeZone = TimeZone(identifier: dt.timeZone) ?? .current
        return formatter.date(from: dt.dateTime)
    }

    // MARK: - Update Task

    func updateTask(_ task: UnifiedTask) async throws {
        guard let sourceID = task.sourceID, let listID = task.sourceListID else { return }

        let url = URL(string: "\(graphBaseURL)/me/todo/lists/\(listID)/tasks/\(sourceID)")!
        var request = try await authorizedRequest(url: url)
        request.httpMethod = "PATCH"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "title": task.title,
            "status": task.isCompleted ? "completed" : "notStarted"
        ]

        if !task.notes.isEmpty {
            body["body"] = ["content": task.notes, "contentType": "text"]
        }

        if let dueDate = task.dueDate {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.0000000"
            body["dueDateTime"] = [
                "dateTime": formatter.string(from: dueDate),
                "timeZone": TimeZone.current.identifier
            ]
        }

        let importance: String
        switch task.priority {
        case .high: importance = "high"
        case .medium: importance = "normal"
        case .low: importance = "low"
        case .none: importance = "normal"
        }
        body["importance"] = importance

        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (_, _) = try await session.data(for: request)
    }

    // MARK: - Create Task

    func createTask(_ task: UnifiedTask, inList listID: String) async throws -> String? {
        let url = URL(string: "\(graphBaseURL)/me/todo/lists/\(listID)/tasks")!
        var request = try await authorizedRequest(url: url)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")

        var body: [String: Any] = [
            "title": task.title,
            "status": task.isCompleted ? "completed" : "notStarted"
        ]

        if !task.notes.isEmpty {
            body["body"] = ["content": task.notes, "contentType": "text"]
        }

        if let dueDate = task.dueDate {
            let formatter = DateFormatter()
            formatter.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.0000000"
            body["dueDateTime"] = [
                "dateTime": formatter.string(from: dueDate),
                "timeZone": TimeZone.current.identifier
            ]
        }

        request.httpBody = try JSONSerialization.data(withJSONObject: body)
        let (data, _) = try await session.data(for: request)
        let response = try JSONDecoder().decode(GraphTask.self, from: data)
        return response.id
    }

    // MARK: - Errors

    enum AuthError: LocalizedError {
        case noCallback
        case noAuthCode
        case notAuthenticated
        case noRefreshToken
        case unsupportedPlatform

        var errorDescription: String? {
            switch self {
            case .noCallback: return "Authentication callback was not received."
            case .noAuthCode: return "No authorization code found in callback."
            case .notAuthenticated: return "Not authenticated. Please sign in."
            case .noRefreshToken: return "No refresh token available."
            case .unsupportedPlatform: return "Authentication not supported on this platform."
            }
        }
    }
}

// MARK: - macOS Auth Presenter

#if os(macOS) && canImport(AuthenticationServices)
import AppKit

class MacOSAuthPresenter: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = MacOSAuthPresenter()

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        NSApplication.shared.keyWindow ?? ASPresentationAnchor()
    }
}
#endif
