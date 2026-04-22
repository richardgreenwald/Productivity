import Foundation

// MARK: - ClaudeClient

/// Anthropic Messages API client for the assignment-editor agent.
/// Uses server-side web_search + a custom submit_pitches tool for structured output.
/// System prompt is marked cache_control ephemeral to reuse across weekly runs.
struct ClaudeClient {

    // MARK: Config

    let apiKey: String
    let model: ModelChoice
    let apiBaseURL = URL(string: "https://api.anthropic.com/v1/messages")!
    let anthropicVersion = "2023-06-01"
    let webSearchToolVersion = "web_search_20250305"
    let maxToolIterations = 12
    let maxOutputTokens = 16000
    let requestTimeout: TimeInterval = 600

    // MARK: Errors

    enum ClientError: LocalizedError {
        case invalidResponse
        case httpError(Int, String)
        case missingSubmitPitchesCall
        case malformedPitchPayload(String)
        case iterationLimitExceeded
        case cancelled

        var errorDescription: String? {
            switch self {
            case .invalidResponse: return "Received an invalid response from the Anthropic API."
            case .httpError(let code, let body):
                return "Anthropic API returned HTTP \(code): \(body)"
            case .missingSubmitPitchesCall:
                return "The agent finished without calling submit_pitches."
            case .malformedPitchPayload(let detail):
                return "Could not parse pitch payload: \(detail)"
            case .iterationLimitExceeded:
                return "Agent exceeded the tool-iteration limit."
            case .cancelled:
                return "The run was cancelled."
            }
        }
    }

    // MARK: - Entry

    /// Runs a full assignment-editor cycle. Returns a PitchSet on success.
    /// `progress` is called on the MainActor with human-readable status strings.
    func generatePitches(
        settings: AssignmentDeskSettings,
        recentTopics: [String],
        progress: @MainActor @escaping (String) -> Void
    ) async throws -> PitchSet {
        let started = Date()
        let systemPrompt = AssignmentDeskPrompt.systemPrompt(settings: settings)
        let userMessage = AssignmentDeskPrompt.userMessage(today: started, recentTopics: recentTopics)

        var conversation: [[String: Any]] = [
            [
                "role": "user",
                "content": [
                    ["type": "text", "text": userMessage]
                ]
            ]
        ]

        await progress("Briefing the agent…")

        for iteration in 0..<maxToolIterations {
            try Task.checkCancellation()
            await progress(iteration == 0
                ? "Researching the week's news…"
                : "Analysing findings (round \(iteration + 1))…")

            let response = try await callMessages(
                system: systemPrompt,
                messages: conversation
            )

            conversation.append([
                "role": "assistant",
                "content": response.contentBlocksForAppend
            ])

            if let submission = response.submitPitchesInput {
                await progress("Structuring pitches…")
                let pitches = try parsePitches(from: submission)
                let duration = Date().timeIntervalSince(started)
                return PitchSet(
                    generatedAt: started,
                    pitches: pitches,
                    beats: settings.beats.filter(\.isEnabled).map(\.name),
                    modelUsed: model.apiIdentifier,
                    summary: response.summaryText,
                    durationSeconds: duration,
                    isRead: false
                )
            }

            // If the assistant stopped without a tool call, give up.
            if response.stopReason != "tool_use" {
                throw ClientError.missingSubmitPitchesCall
            }

            // Server tools (web_search) are handled by Anthropic; we only reply to client tools.
            // If submit_pitches wasn't called this turn, let the model continue by sending an
            // empty user turn with a nudge.
            conversation.append([
                "role": "user",
                "content": [[
                    "type": "text",
                    "text": "Continue research if needed, then call submit_pitches."
                ]]
            ])
        }

        throw ClientError.iterationLimitExceeded
    }

    // MARK: - HTTP

    private func callMessages(system: String, messages: [[String: Any]]) async throws -> ParsedResponse {
        var request = URLRequest(url: apiBaseURL)
        request.httpMethod = "POST"
        request.timeoutInterval = requestTimeout
        request.addValue(apiKey, forHTTPHeaderField: "x-api-key")
        request.addValue(anthropicVersion, forHTTPHeaderField: "anthropic-version")
        request.addValue("application/json", forHTTPHeaderField: "content-type")

        let body: [String: Any] = [
            "model": model.apiIdentifier,
            "max_tokens": maxOutputTokens,
            "system": [[
                "type": "text",
                "text": system,
                "cache_control": ["type": "ephemeral"]
            ]],
            "messages": messages,
            "tools": [
                [
                    "type": webSearchToolVersion,
                    "name": "web_search",
                    "max_uses": 20
                ],
                ClaudeClient.submitPitchesToolSchema
            ]
        ]

        request.httpBody = try JSONSerialization.data(withJSONObject: body, options: [])

        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse else { throw ClientError.invalidResponse }
        guard (200..<300).contains(http.statusCode) else {
            let errorText = String(data: data, encoding: .utf8) ?? "<no body>"
            throw ClientError.httpError(http.statusCode, errorText)
        }

        return try ParsedResponse(data: data)
    }

    // MARK: - Tool Schema

    /// JSON schema for the submit_pitches client tool. Claude calls this with the finished set.
    static let submitPitchesToolSchema: [String: Any] = [
        "name": "submit_pitches",
        "description": "Submit the final list of 3–5 pitches for this cycle. Call exactly once.",
        "input_schema": [
            "type": "object",
            "required": ["pitches"],
            "properties": [
                "summary": [
                    "type": "string",
                    "description": "Optional one-paragraph overview of the cycle's themes."
                ],
                "pitches": [
                    "type": "array",
                    "minItems": 3,
                    "maxItems": 5,
                    "items": [
                        "type": "object",
                        "required": ["rank", "topic", "subject", "why_on_list", "publications", "email_pitch", "sources"],
                        "properties": [
                            "rank": ["type": "integer", "minimum": 1, "maximum": 5],
                            "topic": [
                                "type": "string",
                                "description": "Short working title for the essay."
                            ],
                            "subject": [
                                "type": "string",
                                "description": "One-sentence subject statement."
                            ],
                            "why_on_list": [
                                "type": "string",
                                "description": "News peg and historical/cultural arc."
                            ],
                            "word_count_low": ["type": "integer"],
                            "word_count_high": ["type": "integer"],
                            "publications": [
                                "type": "array",
                                "minItems": 1,
                                "maxItems": 4,
                                "items": [
                                    "type": "object",
                                    "required": ["name", "probability_percent", "rationale"],
                                    "properties": [
                                        "name": ["type": "string"],
                                        "probability_percent": [
                                            "type": "integer",
                                            "minimum": 1,
                                            "maximum": 100
                                        ],
                                        "rationale": ["type": "string"]
                                    ]
                                ]
                            ],
                            "email_pitch": [
                                "type": "object",
                                "required": ["target_publication", "subject_line", "body"],
                                "properties": [
                                    "target_publication": ["type": "string"],
                                    "subject_line": ["type": "string"],
                                    "body": [
                                        "type": "string",
                                        "description": "Full email body, addressed to [Editor], 3–4 paragraphs."
                                    ]
                                ]
                            ],
                            "sources": [
                                "type": "array",
                                "minItems": 12,
                                "maxItems": 22,
                                "items": [
                                    "type": "object",
                                    "required": ["title", "url"],
                                    "properties": [
                                        "title": ["type": "string"],
                                        "url": ["type": "string"],
                                        "publisher": ["type": "string"],
                                        "published_date": [
                                            "type": "string",
                                            "description": "ISO-8601 date if known, else omitted."
                                        ]
                                    ]
                                ]
                            ]
                        ]
                    ]
                ]
            ]
        ]
    ]

    // MARK: - Parsing

    private func parsePitches(from input: [String: Any]) throws -> [Pitch] {
        guard let rawPitches = input["pitches"] as? [[String: Any]] else {
            throw ClientError.malformedPitchPayload("missing pitches array")
        }

        return try rawPitches.enumerated().map { index, raw in
            guard
                let topic = raw["topic"] as? String,
                let subject = raw["subject"] as? String,
                let whyOnList = raw["why_on_list"] as? String,
                let rawPubs = raw["publications"] as? [[String: Any]],
                let rawEmail = raw["email_pitch"] as? [String: Any],
                let rawSources = raw["sources"] as? [[String: Any]]
            else {
                throw ClientError.malformedPitchPayload("pitch \(index) missing required keys")
            }

            let rank = (raw["rank"] as? Int) ?? (index + 1)
            let wcLow = (raw["word_count_low"] as? Int) ?? 2000
            let wcHigh = (raw["word_count_high"] as? Int) ?? 4000

            let publications: [PitchPublication] = try rawPubs.map { pub in
                guard
                    let name = pub["name"] as? String,
                    let prob = pub["probability_percent"] as? Int,
                    let rationale = pub["rationale"] as? String
                else { throw ClientError.malformedPitchPayload("publication in pitch \(index)") }
                return PitchPublication(name: name, probabilityPercent: prob, rationale: rationale)
            }

            guard
                let target = rawEmail["target_publication"] as? String,
                let subjectLine = rawEmail["subject_line"] as? String,
                let body = rawEmail["body"] as? String
            else { throw ClientError.malformedPitchPayload("email in pitch \(index)") }

            let email = EmailPitch(
                targetPublication: target,
                subjectLine: subjectLine,
                body: body
            )

            let isoFormatter = ISO8601DateFormatter()
            let sources: [PitchSource] = rawSources.compactMap { src in
                guard
                    let title = src["title"] as? String,
                    let urlString = src["url"] as? String,
                    let url = URL(string: urlString)
                else { return nil }
                let publisher = src["publisher"] as? String
                let dateString = src["published_date"] as? String
                let date = dateString.flatMap { isoFormatter.date(from: $0) }
                return PitchSource(title: title, url: url, publisher: publisher, publishedDate: date)
            }

            return Pitch(
                rank: rank,
                topic: topic,
                subject: subject,
                whyOnList: whyOnList,
                publications: publications,
                emailPitch: email,
                sources: sources,
                wordCountLow: wcLow,
                wordCountHigh: wcHigh
            )
        }
    }
}

// MARK: - Parsed Response

private struct ParsedResponse {
    let stopReason: String?
    let summaryText: String?
    let submitPitchesInput: [String: Any]?
    let contentBlocksForAppend: [[String: Any]]

    init(data: Data) throws {
        guard
            let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw ClaudeClient.ClientError.invalidResponse }

        self.stopReason = json["stop_reason"] as? String

        let content = (json["content"] as? [[String: Any]]) ?? []
        self.contentBlocksForAppend = content

        // Summary text = the last assistant text block, if any.
        self.summaryText = content
            .compactMap { $0["type"] as? String == "text" ? ($0["text"] as? String) : nil }
            .last

        // Find a tool_use block named submit_pitches.
        var submit: [String: Any]?
        for block in content {
            if block["type"] as? String == "tool_use",
               block["name"] as? String == "submit_pitches",
               let input = block["input"] as? [String: Any] {
                submit = input
                break
            }
        }
        self.submitPitchesInput = submit
    }
}
