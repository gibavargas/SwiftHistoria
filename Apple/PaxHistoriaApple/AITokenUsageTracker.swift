import Combine
import Foundation

// MARK: - Cost Telemetry

struct NativeTokenUsage: Equatable, Sendable {
    let prompt: Int
    let completion: Int
    let total: Int
}

struct AIParsedProviderResponse: Sendable {
    let content: String
    let usage: NativeTokenUsage?
}

/// Shared session-wide token usage counter. External AI providers report their
/// `usage` payload here after each call; the campaign store republishes the
/// running totals into SwiftUI for telemetry only. It never gates generation.
@MainActor
final class NativeTokenUsageTracker: ObservableObject {
    static let shared = NativeTokenUsageTracker()

    @Published private(set) var promptTokens = 0
    @Published private(set) var completionTokens = 0
    @Published private(set) var totalTokens = 0

    private init() {}

    func record(_ usage: NativeTokenUsage) {
        guard usage.total > 0 else { return }
        promptTokens += usage.prompt
        completionTokens += usage.completion
        totalTokens += usage.total
    }

    func reset() {
        promptTokens = 0
        completionTokens = 0
        totalTokens = 0
    }
}
