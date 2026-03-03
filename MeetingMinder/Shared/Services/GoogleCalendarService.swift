import Foundation
import AuthenticationServices
import CryptoKit

// MARK: - Google Calendar Service

/// Handles OAuth 2.0 authentication and Google Calendar API interactions.
/// Fetches calendars and events, filtering for multi-person meetings only.
@MainActor
class GoogleCalendarService: ObservableObject {

    // MARK: - Published State

    @Published var isAuthenticated = false
    @Published var availableCalendars: [CalendarInfo] = []
    @Published var authError: String?

    // MARK: - OAuth Configuration

    /// Replace these with your actual Google Cloud Console credentials.
    /// 1. Go to https://console.cloud.google.com
    /// 2. Create a project and enable the Google Calendar API
    /// 3. Create OAuth 2.0 credentials (iOS application type)
    /// 4. Set the bundle ID to match your app
    /// 5. Add the redirect URI scheme to your Info.plist URL schemes
    private let clientID = "YOUR_GOOGLE_CLIENT_ID.apps.googleusercontent.com"
    private let redirectURI = "com.meetingminder.app:/oauth2callback"
    private let scopes = "https://www.googleapis.com/auth/calendar.readonly"
    private let authBaseURL = "https://accounts.google.com/o/oauth2/v2/auth"
    private let tokenURL = "https://oauth2.googleapis.com/token"
    private let calendarBaseURL = "https://www.googleapis.com/calendar/v3"

    // MARK: - Token Storage

    private var accessToken: String? {
        get { UserDefaults.standard.string(forKey: "google_access_token") }
        set { UserDefaults.standard.set(newValue, forKey: "google_access_token") }
    }

    private var refreshToken: String? {
        get { UserDefaults.standard.string(forKey: "google_refresh_token") }
        set { UserDefaults.standard.set(newValue, forKey: "google_refresh_token") }
    }

    private var tokenExpiry: Date? {
        get { UserDefaults.standard.object(forKey: "google_token_expiry") as? Date }
        set { UserDefaults.standard.set(newValue, forKey: "google_token_expiry") }
    }

    // MARK: - Initialization

    init() {
        isAuthenticated = accessToken != nil && refreshToken != nil
    }

    // MARK: - Authentication

    /// Initiates the OAuth 2.0 sign-in flow using ASWebAuthenticationSession
    func signIn() async throws {
        let codeVerifier = generateCodeVerifier()
        let codeChallenge = generateCodeChallenge(from: codeVerifier)

        var components = URLComponents(string: authBaseURL)!
        components.queryItems = [
            URLQueryItem(name: "client_id", value: clientID),
            URLQueryItem(name: "redirect_uri", value: redirectURI),
            URLQueryItem(name: "response_type", value: "code"),
            URLQueryItem(name: "scope", value: scopes),
            URLQueryItem(name: "access_type", value: "offline"),
            URLQueryItem(name: "prompt", value: "consent"),
            URLQueryItem(name: "code_challenge", value: codeChallenge),
            URLQueryItem(name: "code_challenge_method", value: "S256")
        ]

        let authURL = components.url!
        let callbackScheme = "com.meetingminder.app"

        let code = try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<String, Error>) in
            let session = ASWebAuthenticationSession(
                url: authURL,
                callbackURLScheme: callbackScheme
            ) { callbackURL, error in
                if let error = error {
                    continuation.resume(throwing: AuthError.authenticationFailed(error.localizedDescription))
                    return
                }

                guard let callbackURL = callbackURL,
                      let components = URLComponents(url: callbackURL, resolvingAgainstBaseURL: false),
                      let code = components.queryItems?.first(where: { $0.name == "code" })?.value else {
                    continuation.resume(throwing: AuthError.noAuthorizationCode)
                    return
                }

                continuation.resume(returning: code)
            }

            session.prefersEphemeralWebBrowserSession = false
            session.presentationContextProvider = PresentationContextProvider.shared

            if !session.start() {
                continuation.resume(throwing: AuthError.sessionStartFailed)
            }
        }

        try await exchangeCodeForTokens(code: code, codeVerifier: codeVerifier)
        isAuthenticated = true
        authError = nil
    }

    /// Signs the user out and clears stored tokens
    func signOut() {
        accessToken = nil
        refreshToken = nil
        tokenExpiry = nil
        isAuthenticated = false
        availableCalendars = []
    }

    // MARK: - Token Exchange

    /// Exchanges the authorization code for access and refresh tokens
    private func exchangeCodeForTokens(code: String, codeVerifier: String) async throws {
        var request = URLRequest(url: URL(string: tokenURL)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = [
            "client_id": clientID,
            "code": code,
            "code_verifier": codeVerifier,
            "grant_type": "authorization_code",
            "redirect_uri": redirectURI
        ]

        request.httpBody = body.map { "\($0.key)=\($0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw AuthError.tokenExchangeFailed
        }

        let tokenResponse = try JSONDecoder().decode(TokenResponse.self, from: data)
        accessToken = tokenResponse.access_token
        if let refresh = tokenResponse.refresh_token {
            refreshToken = refresh
        }
        tokenExpiry = Date().addingTimeInterval(TimeInterval(tokenResponse.expires_in))
    }

    /// Refreshes the access token using the stored refresh token
    private func refreshAccessToken() async throws {
        guard let refreshToken = refreshToken else {
            throw AuthError.noRefreshToken
        }

        var request = URLRequest(url: URL(string: tokenURL)!)
        request.httpMethod = "POST"
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")

        let body = [
            "client_id": clientID,
            "refresh_token": refreshToken,
            "grant_type": "refresh_token"
        ]

        request.httpBody = body.map { "\($0.key)=\($0.value)" }
            .joined(separator: "&")
            .data(using: .utf8)

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            // Refresh token may have been revoked
            signOut()
            throw AuthError.tokenRefreshFailed
        }

        let tokenResponse = try JSONDecoder().decode(TokenResponse.self, from: data)
        accessToken = tokenResponse.access_token
        tokenExpiry = Date().addingTimeInterval(TimeInterval(tokenResponse.expires_in))
    }

    /// Ensures we have a valid access token, refreshing if needed
    private func ensureValidToken() async throws {
        if let expiry = tokenExpiry, Date() >= expiry.addingTimeInterval(-60) {
            try await refreshAccessToken()
        }

        guard accessToken != nil else {
            throw AuthError.notAuthenticated
        }
    }

    // MARK: - Calendar API

    /// Fetches the list of calendars the user has access to
    func fetchCalendars() async throws -> [CalendarInfo] {
        try await ensureValidToken()

        let url = URL(string: "\(calendarBaseURL)/users/me/calendarList")!
        var request = URLRequest(url: url)
        request.setValue("Bearer \(accessToken!)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw CalendarError.fetchFailed
        }

        let listResponse = try JSONDecoder().decode(CalendarListResponse.self, from: data)
        let calendars = listResponse.items.map { item in
            CalendarInfo(
                id: item.id,
                summary: item.summary ?? "Untitled",
                description: item.description,
                isPrimary: item.primary ?? false,
                accessRole: .init(from: item.accessRole ?? "reader"),
                backgroundColor: item.backgroundColor,
                foregroundColor: item.foregroundColor
            )
        }

        availableCalendars = calendars
        return calendars
    }

    /// Fetches meetings from a specific calendar for a given date range.
    /// Only returns multi-person meetings (meetings with attendees beyond the user).
    func fetchMeetings(
        calendarID: String,
        from startDate: Date,
        to endDate: Date
    ) async throws -> [Meeting] {
        try await ensureValidToken()

        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]

        let encodedCalendarID = calendarID.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? calendarID
        var components = URLComponents(string: "\(calendarBaseURL)/calendars/\(encodedCalendarID)/events")!
        components.queryItems = [
            URLQueryItem(name: "timeMin", value: formatter.string(from: startDate)),
            URLQueryItem(name: "timeMax", value: formatter.string(from: endDate)),
            URLQueryItem(name: "singleEvents", value: "true"),
            URLQueryItem(name: "orderBy", value: "startTime"),
            URLQueryItem(name: "maxResults", value: "100")
        ]

        var request = URLRequest(url: components.url!)
        request.setValue("Bearer \(accessToken!)", forHTTPHeaderField: "Authorization")

        let (data, response) = try await URLSession.shared.data(for: request)

        guard let httpResponse = response as? HTTPURLResponse,
              httpResponse.statusCode == 200 else {
            throw CalendarError.fetchFailed
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let eventsResponse = try decoder.decode(EventsListResponse.self, from: data)

        let meetings = eventsResponse.items.compactMap { event -> Meeting? in
            // Skip all-day events (they don't have dateTime)
            guard let startDateTime = event.start?.dateTime,
                  let endDateTime = event.end?.dateTime else {
                return nil
            }

            // Skip cancelled events
            guard event.status != "cancelled" else { return nil }

            let attendees = event.attendees?.map { attendee in
                Attendee(
                    email: attendee.email,
                    displayName: attendee.displayName,
                    responseStatus: .init(from: attendee.responseStatus ?? "needsAction"),
                    isSelf: attendee.`self` ?? false
                )
            } ?? []

            // Only include meetings with other people
            guard attendees.count > 1 else { return nil }

            // Skip meetings where the user has declined
            let selfAttendee = attendees.first(where: { $0.isSelf })
            if selfAttendee?.responseStatus == .declined {
                return nil
            }

            return Meeting(
                id: event.id,
                title: event.summary ?? "Untitled Meeting",
                startTime: startDateTime,
                endTime: endDateTime,
                attendees: attendees,
                location: event.location,
                meetLink: event.hangoutLink,
                calendarID: calendarID,
                isAllDay: false,
                status: .init(from: event.status ?? "confirmed")
            )
        }

        return meetings
    }

    /// Fetches today's and tomorrow's meetings for the selected work calendar
    func fetchUpcomingMeetings(calendarID: String) async throws -> [Meeting] {
        let calendar = Calendar.current
        let startOfToday = calendar.startOfDay(for: Date())
        let endOfTomorrow = calendar.date(byAdding: .day, value: 2, to: startOfToday)!

        return try await fetchMeetings(calendarID: calendarID, from: startOfToday, to: endOfTomorrow)
    }

    // MARK: - PKCE Helpers

    private func generateCodeVerifier() -> String {
        var buffer = [UInt8](repeating: 0, count: 32)
        _ = SecRandomCopyBytes(kSecRandomDefault, buffer.count, &buffer)
        return Data(buffer)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }

    private func generateCodeChallenge(from verifier: String) -> String {
        guard let data = verifier.data(using: .utf8) else { return "" }
        let hash = SHA256.hash(data: data)
        return Data(hash)
            .base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
    }
}

// MARK: - Presentation Context Provider

class PresentationContextProvider: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = PresentationContextProvider()

    func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        ASPresentationAnchor()
    }
}

// MARK: - Auth Errors

enum AuthError: LocalizedError {
    case authenticationFailed(String)
    case noAuthorizationCode
    case sessionStartFailed
    case tokenExchangeFailed
    case tokenRefreshFailed
    case noRefreshToken
    case notAuthenticated

    var errorDescription: String? {
        switch self {
        case .authenticationFailed(let msg): return "Authentication failed: \(msg)"
        case .noAuthorizationCode: return "No authorization code received"
        case .sessionStartFailed: return "Could not start auth session"
        case .tokenExchangeFailed: return "Failed to exchange code for tokens"
        case .tokenRefreshFailed: return "Failed to refresh access token"
        case .noRefreshToken: return "No refresh token available"
        case .notAuthenticated: return "Not signed in to Google"
        }
    }
}

enum CalendarError: LocalizedError {
    case fetchFailed
    case noCalendarSelected

    var errorDescription: String? {
        switch self {
        case .fetchFailed: return "Failed to fetch calendar data"
        case .noCalendarSelected: return "No work calendar selected"
        }
    }
}

// MARK: - API Response Types

private struct TokenResponse: Codable {
    let access_token: String
    let refresh_token: String?
    let expires_in: Int
    let token_type: String
}

private struct CalendarListResponse: Codable {
    let items: [CalendarListEntry]
}

private struct CalendarListEntry: Codable {
    let id: String
    let summary: String?
    let description: String?
    let primary: Bool?
    let accessRole: String?
    let backgroundColor: String?
    let foregroundColor: String?
}

private struct EventsListResponse: Codable {
    let items: [EventEntry]
}

private struct EventEntry: Codable {
    let id: String
    let summary: String?
    let status: String?
    let start: EventDateTime?
    let end: EventDateTime?
    let attendees: [EventAttendee]?
    let location: String?
    let hangoutLink: String?
}

private struct EventDateTime: Codable {
    let dateTime: Date?
    let date: String?
    let timeZone: String?
}

private struct EventAttendee: Codable {
    let email: String
    let displayName: String?
    let responseStatus: String?
    let `self`: Bool?
}
