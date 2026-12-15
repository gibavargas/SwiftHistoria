import Foundation

enum NativeJSONExtraction {
    static func candidates(from rawText: String) -> [String] {
        let trimmed = rawText
            .replacingOccurrences(of: "\u{FEFF}", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [] }

        var sources = [trimmed]
        if trimmed.hasPrefix("```") {
            let lines = trimmed.components(separatedBy: .newlines)
            let unfenced = lines
                .dropFirst()
                .dropLast(lines.last?.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix("```") == true ? 1 : 0)
                .joined(separator: "\n")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !unfenced.isEmpty {
                sources.append(unfenced)
            }
        }

        var candidates = sources
        for source in sources {
            candidates.append(contentsOf: balancedObjects(in: source))
        }

        var seen: Set<String> = []
        return candidates.filter { seen.insert($0).inserted }
    }

    private static func balancedObjects(in source: String) -> [String] {
        var objects: [String] = []
        var depth = 0
        var start: String.Index?
        var inString = false
        var escaping = false

        for index in source.indices {
            let char = source[index]
            if inString {
                if escaping {
                    escaping = false
                } else if char == "\\" {
                    escaping = true
                } else if char == "\"" {
                    inString = false
                }
                continue
            }

            if char == "\"" {
                inString = true
            } else if char == "{" {
                if depth == 0 {
                    start = index
                }
                depth += 1
            } else if char == "}", depth > 0 {
                depth -= 1
                if depth == 0, let objectStart = start {
                    objects.append(String(source[objectStart ... index]).trimmingCharacters(in: .whitespacesAndNewlines))
                    start = nil
                }
            }
        }
        return objects.filter { !$0.isEmpty }
    }
}

struct NativeReasoningStreamUpdate: Equatable, Sendable {
    var modelIdentifier: String?
    var status: NativeReasoningStatus
    var text: String
}

struct NativeReasoningDelta: Equatable, Sendable {
    var encrypted = false
    var text = ""
}

enum AIResponseParser {
    private static let truncatedFinishReasons: Set<String> = [
        "length",
        "sensitive",
        "model_context_window_exceeded",
        "network_error"
    ]

    static func reasoningDelta(from delta: [String: Any]) -> NativeReasoningDelta {
        var result = NativeReasoningDelta()

        if let details = delta["reasoning_details"] as? [[String: Any]], !details.isEmpty {
            for detail in details {
                let type = (detail["type"] as? String)?.lowercased() ?? ""
                if type.contains("encrypted") || detail["data"] != nil {
                    result.encrypted = true
                    continue
                }
                if let text = detail["text"] as? String {
                    result.text += text
                } else if let summary = detail["summary"] as? String {
                    result.text += summary
                }
            }
            return result
        }

        if let reasoning = delta["reasoning"] as? String {
            result.text = reasoning
        } else if let reasoning = delta["reasoning_content"] as? String {
            result.text = reasoning
        }
        return result
    }

    static func reasoningPreview(from text: String, characterLimit: Int = 900) -> String {
        let cleaned = text
            .replacingOccurrences(of: "\\s+", with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard cleaned.count > characterLimit else { return cleaned }

        let start = cleaned.index(cleaned.endIndex, offsetBy: -characterLimit)
        let suffix = String(cleaned[start...])
        if let firstSpace = suffix.firstIndex(of: " ") {
            return "…" + suffix[suffix.index(after: firstSpace)...]
        }
        return "…" + suffix
    }

    static func parseTokenUsage(from data: Data) -> NativeTokenUsage? {
        struct UsageResponse: Decodable {
            struct Usage: Decodable {
                var promptTokens: Int?
                var completionTokens: Int?
                var totalTokens: Int?

                enum CodingKeys: String, CodingKey {
                    case promptTokens = "prompt_tokens"
                    case completionTokens = "completion_tokens"
                    case totalTokens = "total_tokens"
                }
            }

            var usage: Usage?
        }
        guard let decoded = try? JSONDecoder().decode(UsageResponse.self, from: data), let usage = decoded.usage else {
            return nil
        }
        let prompt = usage.promptTokens ?? 0
        let completion = usage.completionTokens ?? 0
        let total = usage.totalTokens ?? (prompt + completion)
        return NativeTokenUsage(prompt: prompt, completion: completion, total: total)
    }

    static func decodeCompletionContent(
        from data: Data,
        providerDisplayName: String = "AI Provider",
        allowPartialOnLength: Bool = false
    ) throws -> String {
        struct CompletionResponse: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable {
                    let content: String?
                    let reasoningContent: String?

                    enum CodingKeys: String, CodingKey {
                        case content
                        case reasoningContent = "reasoning_content"
                    }
                }

                let message: Message
                let finishReason: String?

                enum CodingKeys: String, CodingKey {
                    case message
                    case finishReason = "finish_reason"
                }
            }

            let choices: [Choice]
        }

        let decoded: CompletionResponse
        do {
            decoded = try JSONDecoder().decode(CompletionResponse.self, from: data)
        } catch {
            let rawPrefix = String(data: data.prefix(600), encoding: .utf8) ?? "<non-utf8>"
            NativeProviderErrorSanitizer.logRawBody(provider: providerDisplayName, body: rawPrefix)
            throw AIServiceError.generationFailed("\(providerDisplayName) returned a malformed response (decode failed). Check logs for details.")
        }
        guard let firstChoice = decoded.choices.first else {
            throw AIServiceError.generationFailed("\(providerDisplayName) API returned empty choices.")
        }

        let content = firstChoice.message.content?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let reasoning = firstChoice.message.reasoningContent?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""

        if !allowPartialOnLength,
           let reason = firstChoice.finishReason,
           truncatedFinishReasons.contains(reason)
        {
            throw AIServiceError.generationFailed("\(providerDisplayName) returned no visible content (finish_reason=\(reason), choices=\(decoded.choices.count), content_chars=\(content.count), reasoning_chars=\(reasoning.count)).")
        }

        if !content.isEmpty {
            return strippingThinkingTags(from: content)
        }

        if let reason = firstChoice.finishReason,
           truncatedFinishReasons.contains(reason)
        {
            throw AIServiceError.generationFailed("\(providerDisplayName) returned no visible content (finish_reason=\(reason), choices=\(decoded.choices.count), content_chars=\(content.count), reasoning_chars=\(reasoning.count)).")
        }

        throw AIServiceError.generationFailed("\(providerDisplayName) returned no visible content (finish_reason=\(firstChoice.finishReason ?? "nil"), choices=\(decoded.choices.count), content_chars=\(content.count), reasoning_chars=\(reasoning.count)).")
    }

    static func strippingThinkingTags(from content: String) -> String {
        var output = content
        while let startRange = output.range(of: "<think>"),
              let endRange = output.range(of: "</think>", range: startRange.upperBound ..< output.endIndex)
        {
            output.removeSubrange(startRange.lowerBound ..< endRange.upperBound)
        }
        return output.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - Structured Turn & Suggestion Envelopes

/// One provider call returns the entire turn: four event sections, one
/// event per planned action, and the turn summary. Replaces the per-lane
/// fan-out (5-8 calls per turn) with a single batched request; a
/// validation failure retries the whole envelope once with a repair note.
struct AITurnEnvelope: Decodable {
    var independent: AIEventDraft
    var economic: AIEventDraft
    var domestic: AIEventDraft
    var globalAI: AIEventDraft
    var actions: [AIActionDraft]
    var summary: AITurnSummary

    struct AIActionDraft: Decodable {
        var actionID: String
        var draft: AIEventDraft

        enum CodingKeys: String, CodingKey {
            case actionID = "action_id"
            case draft
        }
    }

    static let schemaInstructions = """
    {
      "independent": { <event object> },
      "economic": { <event object> },
      "domestic": { <event object> },
      "globalAI": { <event object> },
      "actions": [ {"action_id": "<id from ACTIONS list>", "draft": <event object>} ],
      "summary": { "summary": "2-3 sentence turn overview", "stabilityDelta": -10 to 10, "globalFrictionDelta": -10 to 10 }
    }
    """
}

struct AIEventDraft: Decodable {
    var title: String
    var description: String
    var kind: String
    var importance: String
    var notable: Bool
    var effectTarget: String
    var effectTrack: String
    var effectMagnitude: Int
    var effectSummary: String
    var hexLeverCode: String?
    var sovereigntyChange: NativeSovereigntyChange?

    var hasConcreteContent: Bool {
        hasConcreteFoundationText(title, minimumWords: 2) &&
            hasConcreteFoundationText(description, minimumWords: 6) &&
            hasConcreteFoundationText(effectSummary, minimumWords: 6)
    }

    var validationDiagnostics: String {
        "titleWords=\(title.split(separator: " ").count) descWords=\(description.split(separator: " ").count)"
    }

    func toNativeEvent(
        state: NativeCampaignState,
        months: Int,
        index: Int,
        linkedActionID: String?,
        playerRelated: Bool
    ) -> NativeCampaignEvent {
        let eventDate = NativeGameEngine.advance(date: state.gameDate, months: months)
        let eventID = "ai-event-\(state.round)-\(index)"

        let target = effectTarget == "GLOBAL" ? "GLOBAL" : (effectTarget == "PLAYER" ? state.country.code : effectTarget)
        let normalizedTrack = effectTrack
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "_", with: "-")
        let safeTrack = NativeStrategicTrack.decodeMechanicToken(normalizedTrack) ?? .economicResilience
        let safeKind: NativeEventKind = kind == "economy" ? .economy : (kind == "domestic" ? .action : .world)

        let targetEffect = NativeStrategicEffect(
            date: eventDate,
            eventId: eventID,
            id: "\(eventID)-effect",
            magnitude: Swift.max(-5, Swift.min(5, effectMagnitude)),
            summary: sanitizeFoundationModelText(effectSummary),
            target: sanitizeFoundationModelText(target),
            track: safeTrack
        )

        return NativeCampaignEvent(
            date: eventDate,
            description: sanitizeFoundationModelText(description),
            id: eventID,
            importance: importance == "critical" ? .severe : (importance == "major" ? .major : .minor),
            kind: safeKind,
            linkedActionIDs: linkedActionID.map { [$0] } ?? [],
            notable: notable,
            playerRelated: playerRelated,
            strategicEffects: [targetEffect],
            title: sanitizeFoundationModelText(title),
            hexLeverCode: hexLeverCode,
            sovereigntyChange: sovereigntyChange
        )
    }

    static let schemaInstructions = """
    {
      "title": "Strict short news headline of the event.",
      "description": "Concrete explanation referencing specific regional corridors or planning institutions.",
      "kind": "economy, domestic, or world",
      "importance": "minor, major, or critical",
      "notable": true,
      "effectTarget": "Country code like USA, CHN, or GLOBAL",
      "effectTrack": "One exact code: ⟦ECO⟧, ⟦MKT⟧, ⟦STB⟧, ⟦SEC⟧, ⟦DIP⟧, ⟦MIL⟧, or ⟦TNS⟧",
      "effectMagnitude": -3 to 3,
      "effectSummary": "One concise sentence describing the game mechanics effect.",
      "hexLeverCode": "0xCode or null",
      "sovereigntyChange": null or {"kind":"secession|new-country|merge|dissolution","targetCode":"3-6 uppercase letters","name":"Country or breakaway polity name","sourceCodes":["Existing country codes"],"regionIDs":["Map region IDs affected"]}
    }
    """
}

struct AITurnSummary: Decodable {
    var summary: String
    var stabilityDelta: Int
    var globalFrictionDelta: Int

    static let schemaInstructions = """
    {
      "summary": "One concise sentence summarizing why the generated period matters.",
      "stabilityDelta": 0,
      "globalFrictionDelta": 0
    }
    """
}

struct AISuggestedAction: Decodable {
    var title: String
    var detail: String
    var rationale: String
    var urgency: String
    var primaryMechanic: String
    var secondaryMechanic: String

    private enum CodingKeys: String, CodingKey {
        case title
        case detail
        case rationale
        case urgency
        case primaryMechanic
        case secondaryMechanic
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        title = (try? container.decodeIfPresent(String.self, forKey: .title)) ?? ""
        detail = (try? container.decodeIfPresent(String.self, forKey: .detail)) ?? ""
        rationale = (try? container.decodeIfPresent(String.self, forKey: .rationale)) ?? ""
        urgency = (try? container.decodeIfPresent(String.self, forKey: .urgency)) ?? ""
        primaryMechanic = (try? container.decodeIfPresent(String.self, forKey: .primaryMechanic)) ?? ""
        secondaryMechanic = (try? container.decodeIfPresent(String.self, forKey: .secondaryMechanic)) ?? ""
    }

    var hasConcreteContent: Bool {
        hasConcreteFoundationText(title, minimumWords: 2) &&
            hasConcreteFoundationText(detail, minimumWords: 6) &&
            hasConcreteFoundationText(rationale, minimumWords: 6)
    }

    func toNativeSuggestion(state: NativeCampaignState, index: Int) -> NativeSuggestedAction {
        NativeSuggestedAction(
            detail: sanitizeFoundationModelText(detail),
            id: "SUGGESTION_\(state.round)_\(index + 1)",
            rationale: sanitizeFoundationModelText(rationale),
            title: sanitizeFoundationModelText(title),
            urgency: normalizedFoundationUrgency(urgency),
            primaryMechanic: sanitizeFoundationModelText(primaryMechanic),
            secondaryMechanic: sanitizeFoundationModelText(secondaryMechanic)
        )
    }

    static let schemaInstructions = """
    {
      "title": "Short imperative title for the civic proposal.",
      "detail": "Accept-ready board-game order with bounded instrument, generic agency or sector, timing, capacity fit, and intended game effect.",
      "primaryMechanic": "One exact code: ⟦ECO⟧, ⟦MKT⟧, ⟦STB⟧, ⟦SEC⟧, ⟦DIP⟧, ⟦MIL⟧, or ⟦TNS⟧.",
      "secondaryMechanic": "One exact code different from primaryMechanic.",
      "rationale": "Why this proposal fits the current campaign state and objectives.",
      "urgency": "immediate, soon, or opportunistic"
    }
    """
}
