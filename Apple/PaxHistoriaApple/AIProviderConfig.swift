import Foundation

func nativeProviderRequestWasCancelled(_ error: Error) -> Bool {
    if error is CancellationError || Task.isCancelled {
        return true
    }
    if let urlError = error as? URLError, urlError.code == .cancelled {
        return true
    }
    let nsError = error as NSError
    return nsError.domain == NSURLErrorDomain && nsError.code == NSURLErrorCancelled
}

struct AIModelLaneSpec: Equatable, Sendable {
    let name: String
    let displayName: String
    let maxConcurrent: Int
}

struct AIProviderConfig: Sendable {
    let providerDisplayName: String
    let routeDisplayName: String
    let apiEndpoint: URL
    let apiKeySecretName: String
    let includesMaxTokensField: Bool
    let supportsStreaming: Bool
    let supportsReasoningStreaming: Bool
    let allowsTruncatedRepairContent: Bool
    let rateLimiter: NativeRateLimiter
    let laneSpecs: [AIModelLaneSpec]

    static let nvidia = AIProviderConfig(
        providerDisplayName: "NVIDIA NIM",
        routeDisplayName: "NVIDIA Inference API",
        apiEndpoint: URL(string: "https://integrate.api.nvidia.com/v1/chat/completions")!,
        apiKeySecretName: "NVIDIA_API_KEY",
        includesMaxTokensField: true,
        supportsStreaming: false,
        supportsReasoningStreaming: false,
        allowsTruncatedRepairContent: false,
        rateLimiter: .nvidia,
        laneSpecs: [
            AIModelLaneSpec(
                name: "minimaxai/minimax-m3.1-flash",
                displayName: "MiniMax-M3.1-Flash",
                maxConcurrent: 2
            ),
            AIModelLaneSpec(
                name: "moonshotai/kimi-k2.6",
                displayName: "Kimi-K2.6",
                maxConcurrent: 2
            ),
            AIModelLaneSpec(
                name: "deepseek-ai/deepseek-v4-flash-0731",
                displayName: "DeepSeek-V4-Flash-0731",
                maxConcurrent: 2
            )
        ]
    )

    static let openRouter = AIProviderConfig(
        providerDisplayName: "OpenRouter",
        routeDisplayName: "OpenRouter Free API",
        apiEndpoint: URL(string: "https://openrouter.ai/api/v1/chat/completions")!,
        apiKeySecretName: "OPENROUTER_API_KEY",
        includesMaxTokensField: false,
        supportsStreaming: true,
        supportsReasoningStreaming: true,
        allowsTruncatedRepairContent: true,
        rateLimiter: .shared,
        laneSpecs: [
            AIModelLaneSpec(
                name: "openrouter/free",
                displayName: "Free Models Router",
                maxConcurrent: 3
            )
        ]
    )

    @MainActor
    func makeModelLanes() -> [AIModelLane] {
        laneSpecs.map {
            AIModelLane(
                name: $0.name,
                displayName: $0.displayName,
                maxConcurrent: $0.maxConcurrent
            )
        }
    }
}

// MARK: - Concurrency Limiter

@MainActor
final class AIModelLane {
    let name: String
    let displayName: String
    let maxConcurrent: Int
    let limiter: ConcurrencyLimiter

    init(name: String, displayName: String, maxConcurrent: Int) {
        self.name = name
        self.displayName = displayName
        self.maxConcurrent = maxConcurrent
        limiter = ConcurrencyLimiter(maxConcurrent: maxConcurrent)
    }
}

@MainActor
class ConcurrencyLimiter {
    private struct Waiter {
        let id: UUID
        let continuation: CheckedContinuation<Bool, Never>
    }

    private let maxConcurrent: Int
    private var activeCount = 0
    private var suspendedTasks: [Waiter] = []

    init(maxConcurrent: Int) {
        self.maxConcurrent = max(1, maxConcurrent)
    }

    func enter() async throws {
        try Task.checkCancellation()
        let waiterID = UUID()
        if activeCount < maxConcurrent {
            activeCount += 1
            return
        }

        let entered = await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                suspendedTasks.append(Waiter(id: waiterID, continuation: continuation))
            }
        } onCancel: {
            Task { @MainActor in
                self.cancel(waiterID)
            }
        }

        guard entered else {
            throw CancellationError()
        }
        if Task.isCancelled {
            // A permit may have been handed to this waiter immediately before
            // cancellation. Return it so the lane cannot deadlock permanently.
            exit()
            throw CancellationError()
        }
    }

    func exit() {
        if !suspendedTasks.isEmpty {
            let next = suspendedTasks.removeFirst()
            next.continuation.resume(returning: true)
        } else {
            activeCount = max(0, activeCount - 1)
        }
    }

    private func cancel(_ waiterID: UUID) {
        guard let index = suspendedTasks.firstIndex(where: { $0.id == waiterID }) else {
            return
        }
        let waiter = suspendedTasks.remove(at: index)
        waiter.continuation.resume(returning: false)
    }
}
