import Foundation
import OSLog

/// Provider-agnostic OpenAI-compatible chat completions client configured via `AIProviderConfig`.
@MainActor
class AICompletionClient: NativeAIService {
    let config: AIProviderConfig
    let defaults: UserDefaults
    let logger: Logger

    // MARK: - Cost Telemetry

    var sessionPromptTokens = 0
    var sessionCompletionTokens = 0
    /// The model lane name that fulfilled the last successful `executeProviderRequest`.
    private(set) var lastUsedModelLane = ""

    var sessionTotalTokens: Int {
        sessionPromptTokens + sessionCompletionTokens
    }

    var modelLanes: [AIModelLane]
    private var nextModelLaneStartIndex = 0

    init(config: AIProviderConfig, defaults: UserDefaults = .standard) {
        self.config = config
        self.defaults = defaults
        logger = Logger(subsystem: "com.gibavargas.SwiftHistoria", category: config.providerDisplayName)
        modelLanes = config.makeModelLanes()
    }

    var providerDisplayName: String {
        config.providerDisplayName
    }

    var routeDisplayName: String {
        config.routeDisplayName
    }

    var apiEndpoint: URL {
        config.apiEndpoint
    }

    var includesMaxTokensField: Bool {
        config.includesMaxTokensField
    }

    var supportsStreaming: Bool {
        config.supportsStreaming
    }

    var supportsReasoningStreaming: Bool {
        config.supportsReasoningStreaming
    }

    var rateLimiter: NativeRateLimiter {
        config.rateLimiter
    }

    var apiKey: String {
        NativeSecretStore.string(forKey: config.apiKeySecretName, defaults: defaults) ?? ""
    }

    var primaryModelDisplayName: String {
        modelLanes.first?.displayName ?? "Unknown model"
    }

    var primaryModelIdentifier: String {
        modelLanes.first?.name ?? "unknown"
    }

    private var orderedModelLanes: [AIModelLane] {
        guard !modelLanes.isEmpty else { return [] }
        let startIndex = nextModelLaneStartIndex % modelLanes.count
        nextModelLaneStartIndex = (nextModelLaneStartIndex + 1) % modelLanes.count
        return Array(modelLanes[startIndex...]) + Array(modelLanes[..<startIndex])
    }

    func checkReadiness() async -> NativeAIReadiness {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        if key.isEmpty {
            return .unavailable("\(providerDisplayName) API Key not configured in System Settings.")
        }
        do {
            _ = try await executeProviderRequest(
                prompt: "Return exactly this JSON: {\"ok\":true}",
                maxTokens: 16,
                temperature: 0.0,
                responseFormat: "json_object",
                thinkingEnabled: false
            )
            return .available(tokenBudget: "\(providerDisplayName) model lanes verified")
        } catch {
            logger.error("\(self.providerDisplayName, privacy: .public) readiness probe failed")
            return .failure(error)
        }
    }

    func generateTurn(for state: NativeCampaignState, months: Int) async throws -> NativeGeneratedTurn {
        try await generateTurn(for: state, months: months) { _ in }
    }

    func generateTurn(
        for state: NativeCampaignState,
        months: Int,
        progress: @escaping @MainActor (NativeTurnProgress) -> Void
    ) async throws -> NativeGeneratedTurn {
        logger.info("\(self.providerDisplayName, privacy: .public) turn generation started round=\(state.round) months=\(months)")
        let rawTurn = try await generateBatchedTurn(for: state, months: months, progress: progress)
        do {
            let validated = try NativeGameEngine.validated(rawTurn, state: state, months: months)
            logger.info("\(self.providerDisplayName, privacy: .public) turn generation validated events=\(validated.events.count)")
            return validated
        } catch {
            logger.error("\(self.providerDisplayName, privacy: .public) turn validation failed; retrying with repair instruction")
            let retryTurn = try await generateBatchedTurn(
                for: state,
                months: months,
                repairInstruction: error.localizedDescription,
                progress: progress
            )
            do {
                let validated = try NativeGameEngine.validated(retryTurn, state: state, months: months)
                logger.info("\(self.providerDisplayName, privacy: .public) repaired turn validated events=\(validated.events.count)")
                return validated
            } catch {
                logger.error("\(self.providerDisplayName, privacy: .public) repaired turn remained invalid: \(error.localizedDescription)")
                throw AIServiceError.invalidGeneratedTurn(error.localizedDescription)
            }
        }
    }

    func generateSuggestedActions(for state: NativeCampaignState) async throws -> [NativeSuggestedAction] {
        logger.info("\(self.providerDisplayName, privacy: .public) suggestions started round=\(state.round)")
        let suggestions = try await generateStructuredSuggestions(for: state)
        let validSuggestions = suggestions.filter { isValidNativeSuggestion($0) }
        guard validSuggestions.count >= 3 else {
            logger.error("\(self.providerDisplayName, privacy: .public) suggestions invalid count=\(validSuggestions.count)")
            throw AIServiceError.invalidSuggestedActions("Expected at least three concrete suggestions from \(providerDisplayName).")
        }
        logger.info("\(self.providerDisplayName, privacy: .public) suggestions validated count=\(validSuggestions.count)")
        return Array(validSuggestions.prefix(4))
    }

    func generateAdvisorBrief(for state: NativeCampaignState, question: String) async throws -> String {
        let safeQuestion = sanitizeFoundationModelText(question)
        guard hasConcreteFoundationText(safeQuestion, minimumWords: 2) else {
            throw AIServiceError.generationFailed("Advisor question was empty or placeholder-like.")
        }

        logger.info("\(self.providerDisplayName, privacy: .public) advisor generation started round=\(state.round)")
        let answer = try await generateTextResponse(
            prompt: NativePromptHarness.makeAdvisorPrompt(for: state, question: safeQuestion),
            maxTokens: 520,
            repairNote: "Answer as a blunt strategic advisor in no more than three short paragraphs."
        )
        logger.info("\(self.providerDisplayName, privacy: .public) advisor generation completed")
        return answer
    }

    func generateDiplomaticReply(
        for state: NativeCampaignState,
        thread: NativeDiplomaticThread,
        message: String
    ) async throws -> String {
        let safeMessage = sanitizeFoundationModelText(message)
        guard hasConcreteFoundationText(safeMessage, minimumWords: 2) else {
            throw AIServiceError.generationFailed("Diplomatic response was empty or placeholder-like.")
        }

        logger.info("\(self.providerDisplayName, privacy: .public) diplomatic reply started round=\(state.round) counterpart=\(thread.participant.code)")
        let reply = try await generateTextResponse(
            prompt: NativePromptHarness.makeDiplomacyPrompt(for: state, thread: thread, message: safeMessage),
            maxTokens: 140,
            repairNote: "Draft a diplomatic response of one or two sentences in the active voice. Keep it under 140 characters."
        )
        logger.info("\(self.providerDisplayName, privacy: .public) diplomatic reply completed")
        return reply
    }

    // MARK: - Internal Batched Turn & Suggestions

    private func generateBatchedTurn(
        for state: NativeCampaignState,
        months: Int,
        repairInstruction: String? = nil,
        progress: @escaping @MainActor (NativeTurnProgress) -> Void
    ) async throws -> NativeGeneratedTurn {
        let plannedActions = Array(state.plannedActions
            .filter { $0.status == .planned }
            .prefix(3))
        let totalLanes = NativeStrategyContextDatabase.estimatedLaneCount(for: state)

        func updateProgress(_ completed: Int, _ phase: String, _ detail: String) {
            progress(NativeTurnProgress(
                completedLanes: completed,
                detail: detail,
                phase: phase,
                totalLanes: totalLanes,
                providerName: providerDisplayName,
                modelName: primaryModelDisplayName,
                modelIdentifier: primaryModelIdentifier
            ))
        }

        updateProgress(
            0,
            "Consulting \(providerDisplayName)",
            "Batching all turn lanes into one \(routeDisplayName) request."
        )
        let batchPrompt = NativePromptHarness.makeBatchTurnPrompt(
            for: state,
            months: months,
            plannedActions: plannedActions,
            repairInstruction: repairInstruction
        )
        let envelope: AITurnEnvelope = try await generateStructuredJSON(
            prompt: batchPrompt,
            schema: AITurnEnvelope.schemaInstructions,
            maximumResponseTokens: 1400,
            temperature: NativeTemperaturePolicy.eventLaneLadder[0]
        )
        updateProgress(
            max(0, totalLanes - 1),
            NativeFoundationTurnLane.summary.title,
            "Batched turn received; assembling validated turn."
        )

        var events: [NativeCampaignEvent] = []
        events.append(envelope.independent.toNativeEvent(
            state: state, months: months, index: events.count, linkedActionID: nil, playerRelated: false
        ))
        events.append(envelope.economic.toNativeEvent(
            state: state, months: months, index: events.count, linkedActionID: nil, playerRelated: true
        ))
        events.append(envelope.domestic.toNativeEvent(
            state: state, months: months, index: events.count, linkedActionID: nil, playerRelated: true
        ))
        events.append(envelope.globalAI.toNativeEvent(
            state: state, months: months, index: events.count, linkedActionID: nil, playerRelated: false
        ))
        let actionIDs = Set(plannedActions.map(\.id))
        for actionDraft in envelope.actions where actionIDs.contains(actionDraft.actionID) {
            guard let action = plannedActions.first(where: { $0.id == actionDraft.actionID }) else { continue }
            events.append(actionDraft.draft.toNativeEvent(
                state: state, months: months, index: events.count, linkedActionID: action.id, playerRelated: true
            ))
        }

        updateProgress(
            totalLanes,
            NativeFoundationTurnLane.summary.title,
            "\(providerDisplayName) batched turn synthesis completed."
        )
        logger.info("\(self.providerDisplayName, privacy: .public) batched turn assembled events=\(events.count)")
        return NativeGeneratedTurn(
            events: events,
            stabilityDelta: envelope.summary.stabilityDelta,
            summary: sanitizeFoundationModelText(envelope.summary.summary),
            worldTensionDelta: envelope.summary.globalFrictionDelta
        )
    }

    private func generateStructuredSuggestions(for state: NativeCampaignState) async throws -> [NativeSuggestedAction] {
        let focusAreas = [
            "fiscal ledger, budget balance, debt, and market confidence",
            "public security, insurgency pressure, and stabilization capacity",
            "map conflict, border pressure, regional logistics, and service corridors",
            "diplomacy, trade balance, global friction, and regional relations",
            "infrastructure, energy, climate resilience, and unemployment",
            "education, service access, administrative capacity, and action memory"
        ]

        var suggestions: [NativeSuggestedAction] = []
        await withTaskGroup(of: (Int, NativeSuggestedAction?).self) { group in
            for (index, focus) in focusAreas.enumerated() {
                group.addTask {
                    let suggestion = await self.generateSuggestion(
                        for: state,
                        focus: focus,
                        index: index
                    )
                    return (index, suggestion)
                }
            }

            var indexedSuggestions: [(Int, NativeSuggestedAction)] = []
            for await (index, suggestion) in group {
                if let suggestion, self.isValidNativeSuggestion(suggestion) {
                    indexedSuggestions.append((index, suggestion))
                    if indexedSuggestions.count >= 4 {
                        group.cancelAll()
                        break
                    }
                }
            }
            suggestions = indexedSuggestions
                .sorted { $0.0 < $1.0 }
                .map(\.1)
        }
        return suggestions
    }

    private func generateSuggestion(
        for state: NativeCampaignState,
        focus: String,
        index: Int
    ) async -> NativeSuggestedAction? {
        let basePrompt = NativePromptHarness.makeSuggestionPrompt(for: state, focus: focus, index: index + 1)
        var repairNotes: [String] = []

        for attempt in 1 ... 2 {
            do {
                logger.info("\(self.providerDisplayName, privacy: .public) suggestion attempt focus=\(index + 1) attempt=\(attempt)")
                let suggestion: AISuggestedAction = try await generateStructuredJSON(
                    prompt: suggestionPrompt(basePrompt, repairNotes: repairNotes),
                    schema: AISuggestedAction.schemaInstructions,
                    maximumResponseTokens: 1024,
                    temperature: attempt == 1 ? 0.7 : 0.4
                )

                if suggestion.hasConcreteContent {
                    return suggestion.toNativeSuggestion(state: state, index: index)
                }
                logger.error("\(self.providerDisplayName, privacy: .public) suggestion was not concrete focus=\(index + 1)")
                repairNotes.append("Previous proposal was too vague, used placeholder text, or contradicted current metrics. Produce a concrete neutral proposal.")
            } catch {
                if attempt == 2 {
                    logger.error("\(self.providerDisplayName, privacy: .public) suggestion failed focus=\(index + 1) error=\(error.localizedDescription, privacy: .public)")
                    return nil
                }
                logger.error("\(self.providerDisplayName, privacy: .public) suggestion attempt failed focus=\(index + 1) attempt=\(attempt) error=\(error.localizedDescription, privacy: .public)")
                repairNotes.append("Previous proposal generation failed. Try a shorter neutral civic-planning proposal.")
            }
        }

        return nil
    }

    // MARK: - Core API Transport

    private func generateTextResponse(
        prompt: String,
        maxTokens: Int,
        repairNote: String
    ) async throws -> String {
        var repairNotes: [String] = []
        for attempt in 1 ... 2 {
            do {
                logger.info("\(self.providerDisplayName, privacy: .public) text generation attempt=\(attempt)")
                let text = try await executeProviderRequest(
                    prompt: textPrompt(prompt, repairNotes: repairNotes),
                    maxTokens: maxTokens,
                    temperature: attempt == 1 ? 0.6 : 0.35,
                    thinkingEnabled: false
                )
                let sanitized = sanitizeFoundationModelText(text)
                if hasConcreteFoundationText(sanitized, minimumWords: 6) {
                    return sanitized
                }
                logger.error("\(self.providerDisplayName, privacy: .public) text generation returned non-concrete content attempt=\(attempt)")
                repairNotes.append(repairNote)
            } catch {
                if attempt == 2 {
                    logger.error("\(self.providerDisplayName, privacy: .public) text generation failed after repair")
                    throw AIServiceError.generationFailed(error.localizedDescription)
                }
                repairNotes.append(repairNote)
            }
        }
        throw AIServiceError.generationFailed("\(providerDisplayName) returned empty or placeholder text after repair.")
    }

    private func generateStructuredJSON<T: Decodable>(
        prompt: String,
        schema: String,
        maximumResponseTokens: Int,
        temperature: Double
    ) async throws -> T {
        let combinedPrompt = """
        \(prompt)
        Required JSON schema:
        \(schema)
        """

        let rawResponse = try await executeProviderRequest(
            prompt: combinedPrompt,
            maxTokens: maximumResponseTokens,
            temperature: temperature,
            responseFormat: "json_object",
            thinkingEnabled: false
        )

        let decoder = JSONDecoder()
        for candidate in NativeJSONExtraction.candidates(from: rawResponse) {
            guard let data = candidate.data(using: .utf8) else { continue }
            if let decoded = try? decoder.decode(T.self, from: data) {
                return decoded
            }
        }

        logger.error("\(self.providerDisplayName, privacy: .public) JSON decoding failed for response: \(rawResponse)")
        throw AIServiceError.generationFailed("\(providerDisplayName) returned invalid strict JSON.")
    }

    /// Provider-specific payload hook for OpenAI-compatible extensions.
    func configureProviderPayload(
        _: inout [String: Any],
        thinkingEnabled _: Bool
    ) {}

    func executeProviderRequest(
        prompt: String,
        maxTokens: Int,
        temperature: Double,
        responseFormat: String? = nil,
        thinkingEnabled: Bool = true,
        onStreamProgress: (@MainActor (String) -> Void)? = nil,
        onReasoningProgress: (@MainActor (NativeReasoningStreamUpdate) -> Void)? = nil,
        requestTimeout: TimeInterval = 90,
        retryLimit: Int = 2
    ) async throws -> String {
        let key = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !key.isEmpty else {
            throw AIServiceError.modelUnavailable("\(providerDisplayName) API Key is empty. Please set it in system settings.")
        }

        // Clamp external-provider prompts to avoid wasting requests on context overflow.
        let clampedPrompt = prompt.count > NativePromptHarness.cloudCharacterLimit
            ? NativePromptHarness.clamped(prompt, characterLimit: NativePromptHarness.cloudCharacterLimit)
            : prompt

        let systemMsg: [String: Any] = [
            "role": "system",
            "content": nativeSystemPrompt
        ]
        let userMsg: [String: Any] = [
            "role": "user",
            "content": clampedPrompt
        ]

        var lastError: Error?
        for lane in orderedModelLanes {
            try await lane.limiter.enter()
            var releaseLane = true

            let maxRetries = max(0, retryLimit)
            for attempt in 0 ... maxRetries {
                try await rateLimiter.acquire()

                var request = makeBaseRequest(key: key, timeout: requestTimeout)
                var payload = makePayload(
                    laneName: lane.name,
                    messages: [systemMsg, userMsg],
                    maxTokens: maxTokens,
                    temperature: temperature,
                    responseFormat: responseFormat,
                    thinkingEnabled: thinkingEnabled
                )
                configureProviderPayload(&payload, thinkingEnabled: thinkingEnabled)

                do {
                    if supportsStreaming, responseFormat == nil || onReasoningProgress != nil {
                        if let streamed = try await attemptStreamingRequest(
                            baseRequest: request,
                            basePayload: payload,
                            lane: lane,
                            onProgress: onStreamProgress,
                            onReasoningProgress: onReasoningProgress
                        ) {
                            lane.limiter.exit()
                            releaseLane = false
                            return streamed
                        }
                    }

                    request.httpBody = try JSONSerialization.data(withJSONObject: payload)
                    let (data, response) = try await URLSession.shared.data(for: request)

                    guard let httpResponse = response as? HTTPURLResponse else {
                        throw AIServiceError.generationFailed("Invalid response format from \(providerDisplayName) model=\(lane.name).")
                    }

                    if httpResponse.statusCode == 429 {
                        let retryAfterHeader = httpResponse.value(forHTTPHeaderField: "Retry-After") ?? ""
                        let retryAfter = Double(retryAfterHeader) ?? 0
                        let backoff = retryAfter > 0 ? min(retryAfter, 60.0) : max(10.0, 5.0 * pow(2.0, Double(attempt + 1)))
                        if attempt < maxRetries {
                            logger.warning("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] 429 rate limited; backing off \(backoff)s before retry \(attempt + 1)/\(maxRetries). Retry-After header: '\(retryAfterHeader, privacy: .public)'")
                            try await Task.sleep(nanoseconds: UInt64(backoff * 1_000_000_000))
                            continue
                        }
                        throw AIServiceError.generationFailed("\(providerDisplayName) rate limited after \(maxRetries + 1) attempts. Model=\(lane.name). Wait ~60s before advancing again.")
                    }

                    guard httpResponse.statusCode == 200 else {
                        let errorText = String(data: data, encoding: .utf8) ?? "HTTP \(httpResponse.statusCode)"
                        let bodyPrefix = String(errorText.prefix(600))
                        logger.error("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] HTTP \(httpResponse.statusCode) body: \(bodyPrefix, privacy: .public)")
                        if (500 ... 599).contains(httpResponse.statusCode), attempt < maxRetries {
                            logger.warning("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] HTTP \(httpResponse.statusCode); retrying \(attempt + 1)/\(maxRetries)")
                            try await Task.sleep(nanoseconds: UInt64(1.5 * pow(2.0, Double(attempt)) * 1_000_000_000))
                            continue
                        }
                        throw AIServiceError.generationFailed(NativeProviderErrorSanitizer.playerMessage(
                            provider: providerDisplayName,
                            lane: lane.displayName,
                            status: httpResponse.statusCode
                        ))
                    }

                    do {
                        let providerName = providerDisplayName
                        let allowPartial = config.allowsTruncatedRepairContent
                        let parsed = try await Task.detached(priority: .userInitiated) {
                            let content = try AIResponseParser.decodeCompletionContent(
                                from: data,
                                providerDisplayName: providerName,
                                allowPartialOnLength: allowPartial
                            )
                            return AIParsedProviderResponse(
                                content: content,
                                usage: AIResponseParser.parseTokenUsage(from: data)
                            )
                        }.value
                        recordUsage(parsed.usage, lane: lane, streamed: false)
                        lastUsedModelLane = lane.displayName
                        lane.limiter.exit()
                        releaseLane = false
                        return parsed.content
                    } catch {
                        if thinkingEnabled {
                            lane.limiter.exit()
                            releaseLane = false
                            logger.error("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] visible content failed with thinking; retrying without thinking error=\(error.localizedDescription, privacy: .public)")
                            return try await executeProviderRequest(
                                prompt: prompt,
                                maxTokens: maxTokens,
                                temperature: temperature,
                                responseFormat: responseFormat,
                                thinkingEnabled: false,
                                onStreamProgress: onStreamProgress,
                                onReasoningProgress: onReasoningProgress,
                                requestTimeout: requestTimeout,
                                retryLimit: retryLimit
                            )
                        }
                        throw error
                    }
                } catch is CancellationError {
                    lane.limiter.exit()
                    releaseLane = false
                    logger.info("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] request cancelled (Turn cancellation)")
                    throw CancellationError()
                } catch {
                    if nativeProviderRequestWasCancelled(error) {
                        lane.limiter.exit()
                        releaseLane = false
                        logger.info("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] request cancelled")
                        throw CancellationError()
                    }
                    if attempt < maxRetries {
                        let backoff = 1.5 * pow(2.0, Double(attempt))
                        logger.warning("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] attempt \(attempt + 1) failed: \(error.localizedDescription, privacy: .public); backing off \(backoff)s")
                        do {
                            try await Task.sleep(nanoseconds: UInt64(backoff * 1_000_000_000))
                        } catch is CancellationError {
                            lane.limiter.exit()
                            releaseLane = false
                            throw CancellationError()
                        }
                        continue
                    }
                    if releaseLane {
                        lane.limiter.exit()
                    }
                    lastError = error
                    logger.error("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] request failed limit=\(lane.maxConcurrent) error=\(error.localizedDescription, privacy: .public)")
                    break
                }
            }
        }

        throw lastError ?? AIServiceError.generationFailed("\(providerDisplayName) request failed for all configured models.")
    }

    private func makeBaseRequest(key: String, timeout: TimeInterval) -> URLRequest {
        var request = URLRequest(url: apiEndpoint)
        request.httpMethod = "POST"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.setValue("en-US,en", forHTTPHeaderField: "Accept-Language")
        request.setValue("https://github.com/gibavargas/swifthistoria", forHTTPHeaderField: "HTTP-Referer")
        request.setValue("SwiftHistoria", forHTTPHeaderField: "X-Title")
        request.timeoutInterval = timeout
        return request
    }

    private func makePayload(
        laneName: String,
        messages: [[String: Any]],
        maxTokens: Int,
        temperature: Double,
        responseFormat: String?,
        thinkingEnabled: Bool
    ) -> [String: Any] {
        var payload: [String: Any] = [
            "model": laneName,
            "messages": messages,
            "stream": false,
            "temperature": temperature
        ]
        if includesMaxTokensField {
            payload["max_tokens"] = maxTokens
        }
        if supportsReasoningStreaming, thinkingEnabled {
            payload["reasoning"] = [
                "effort": "low",
                "exclude": false
            ]
        }
        if let responseFormat {
            payload["response_format"] = ["type": responseFormat]
        }
        return payload
    }

    private func recordUsage(_ usage: NativeTokenUsage?, lane: AIModelLane, streamed: Bool) {
        guard let usage else { return }
        sessionPromptTokens += usage.prompt
        sessionCompletionTokens += usage.completion
        NativeTokenUsageTracker.shared.record(usage)
        if streamed {
            logger.info("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] streamed tokens: prompt=\(usage.prompt, privacy: .public) completion=\(usage.completion, privacy: .public)")
        } else {
            logger.info("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] tokens: prompt=\(usage.prompt, privacy: .public) completion=\(usage.completion, privacy: .public) session_total=\(self.sessionTotalTokens, privacy: .public)")
        }
    }

    private func attemptStreamingRequest(
        baseRequest: URLRequest,
        basePayload: [String: Any],
        lane: AIModelLane,
        onProgress: (@MainActor (String) -> Void)?,
        onReasoningProgress: (@MainActor (NativeReasoningStreamUpdate) -> Void)?
    ) async throws -> String? {
        var streamPayload = basePayload
        streamPayload["stream"] = true
        streamPayload["stream_options"] = ["include_usage": true]
        var streamRequest = baseRequest
        streamRequest.httpBody = try JSONSerialization.data(withJSONObject: streamPayload)
        do {
            let parsed = try await performStreamingRequest(
                request: streamRequest,
                lane: lane,
                onProgress: onProgress,
                onReasoningProgress: onReasoningProgress
            )
            recordUsage(parsed.usage, lane: lane, streamed: true)
            lastUsedModelLane = lane.displayName
            return parsed.content
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            if nativeProviderRequestWasCancelled(error) {
                throw CancellationError()
            }
            logger.warning("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] streaming failed; falling back to non-streaming: \(error.localizedDescription, privacy: .public)")
            return nil
        }
    }

    /// Streams an SSE chat-completion response, accumulating visible content and
    /// provider-exposed reasoning details. Reasoning UI updates are throttled to
    /// keep SwiftUI layout and rendering stable while tokens arrive quickly.
    private func performStreamingRequest(
        request: URLRequest,
        lane: AIModelLane,
        onProgress: (@MainActor (String) -> Void)?,
        onReasoningProgress: (@MainActor (NativeReasoningStreamUpdate) -> Void)?
    ) async throws -> AIParsedProviderResponse {
        let (bytes, response) = try await URLSession.shared.bytes(for: request)
        guard let httpResponse = response as? HTTPURLResponse else {
            throw AIServiceError.generationFailed("Invalid streaming response from \(providerDisplayName) model=\(lane.name).")
        }
        guard httpResponse.statusCode == 200 else {
            throw AIServiceError.generationFailed("\(providerDisplayName) streaming returned status \(httpResponse.statusCode) model=\(lane.name).")
        }

        var accumulated = ""
        var accumulatedReasoning = ""
        var reasoningIsEncrypted = false
        var selectedModel: String?
        var lastContentEmission = Date.distantPast
        var lastReasoningEmission = Date.distantPast
        var usage: NativeTokenUsage?
        var sawChunk = false

        for try await line in bytes.lines {
            if Task.isCancelled {
                throw CancellationError()
            }
            guard line.hasPrefix("data:") else { continue }
            let payloadText = line.dropFirst("data:".count).trimmingCharacters(in: .whitespaces)
            if payloadText == "[DONE]" {
                break
            }
            guard let chunkData = payloadText.data(using: .utf8),
                  let object = try? JSONSerialization.jsonObject(with: chunkData) as? [String: Any]
            else { continue }
            sawChunk = true
            if let model = object["model"] as? String, !model.isEmpty {
                selectedModel = model
            }
            if let choices = object["choices"] as? [[String: Any]],
               let firstChoice = choices.first,
               let delta = firstChoice["delta"] as? [String: Any]
            {
                if let deltaContent = delta["content"] as? String {
                    accumulated += deltaContent
                    let now = Date()
                    if now.timeIntervalSince(lastContentEmission) >= 0.15, let onProgress {
                        onProgress(accumulated)
                        lastContentEmission = now
                    }
                }

                let reasoningDelta = AIResponseParser.reasoningDelta(from: delta)
                reasoningIsEncrypted = reasoningIsEncrypted || reasoningDelta.encrypted
                if !reasoningDelta.text.isEmpty {
                    accumulatedReasoning += reasoningDelta.text
                    let now = Date()
                    if now.timeIntervalSince(lastReasoningEmission) >= 0.15, let onReasoningProgress {
                        onReasoningProgress(NativeReasoningStreamUpdate(
                            modelIdentifier: selectedModel,
                            status: .live,
                            text: AIResponseParser.reasoningPreview(from: accumulatedReasoning)
                        ))
                        lastReasoningEmission = now
                    }
                }
            }
            if let usageObject = object["usage"] as? [String: Any] {
                let prompt = (usageObject["prompt_tokens"] as? Int) ?? 0
                let completion = (usageObject["completion_tokens"] as? Int) ?? 0
                let total = (usageObject["total_tokens"] as? Int) ?? (prompt + completion)
                usage = NativeTokenUsage(prompt: prompt, completion: completion, total: total)
            }
        }

        if let onProgress, !accumulated.isEmpty {
            onProgress(accumulated)
        }

        if let onReasoningProgress {
            let finalReasoning = AIResponseParser.reasoningPreview(from: accumulatedReasoning)
            if !finalReasoning.isEmpty {
                onReasoningProgress(NativeReasoningStreamUpdate(
                    modelIdentifier: selectedModel,
                    status: .live,
                    text: finalReasoning
                ))
            } else if reasoningIsEncrypted {
                onReasoningProgress(NativeReasoningStreamUpdate(
                    modelIdentifier: selectedModel,
                    status: .encrypted,
                    text: "The selected model returned encrypted reasoning that cannot be displayed."
                ))
            } else {
                onReasoningProgress(NativeReasoningStreamUpdate(
                    modelIdentifier: selectedModel,
                    status: .unavailable,
                    text: "The selected free model did not expose live reasoning for this request."
                ))
            }
        }

        let cleaned = AIResponseParser.strippingThinkingTags(from: accumulated)
        if cleaned.isEmpty {
            if sawChunk {
                logger.warning("\(self.providerDisplayName, privacy: .public) [\(lane.displayName, privacy: .public)] streaming produced no visible delta content")
            }
            throw AIServiceError.generationFailed("\(providerDisplayName) streaming produced no visible content model=\(lane.name).")
        }
        return AIParsedProviderResponse(content: cleaned, usage: usage)
    }

    // MARK: - Prompt & Text Helpers

    var nativeSystemPrompt: String {
        NativePromptHarness.sharedSystemPrompt
    }

    func isValidNativeSuggestion(_ suggestion: NativeSuggestedAction) -> Bool {
        hasConcreteFoundationText(suggestion.title, minimumWords: 2) &&
            hasConcreteFoundationText(suggestion.detail, minimumWords: 8) &&
            hasConcreteFoundationText(suggestion.rationale, minimumWords: 8) &&
            normalizedFoundationUrgency(suggestion.urgency) == suggestion.urgency
    }

    private func textPrompt(_ basePrompt: String, repairNotes: [String]) -> String {
        guard !repairNotes.isEmpty else { return basePrompt }
        return """
        \(basePrompt)
        Recent correction requests:
        \(repairNotes.map { "- \($0)" }.joined(separator: "\n"))
        Do not return placeholder text, schema labels, unsafe operational instructions, or repeated sentences.
        """
    }

    private func suggestionPrompt(_ basePrompt: String, repairNotes: [String]) -> String {
        let repairBlock = repairNotes.isEmpty ? "" : "\n\nSuggestion repair notes:\n\(repairNotes.map { "- \($0)" }.joined(separator: "\n"))"
        return """
        \(basePrompt)\(repairBlock)
        Return one strict JSON object only. Do not include markdown fences, prose, schema labels, or comments.
        Banned title words: Apple, Native, Generated, Draft, Placeholder, Schema.
        """
    }
}
