import Foundation

enum NativeFoundationTurnLane: String, Codable, CaseIterable, Hashable, Identifiable, Sendable {
    case external
    case economy
    case budget
    case domestic
    case actionConsequence
    case summary

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .external: "External facts"
        case .economy: "Economic model"
        case .budget: "Budget balance"
        case .domestic: "Domestic response"
        case .actionConsequence: "Action consequence"
        case .summary: "Turn synthesis"
        }
    }
}

struct NativeTurnProgress: Codable, Hashable, Sendable {
    var completedLanes: Int
    var detail: String
    var phase: String
    var totalLanes: Int
    var providerName: String? = nil
    var modelName: String? = nil
    var modelIdentifier: String? = nil
    var reasoningStatus: NativeReasoningStatus? = nil
    var reasoningText: String? = nil

    var providerSummary: String? {
        guard let providerName else { return nil }
        if let modelName, !modelName.isEmpty {
            return "Calling \(providerName) · \(modelName)"
        }
        return "Calling \(providerName)"
    }

    var fraction: Double {
        guard totalLanes > 0 else { return 0 }
        return min(1.0, max(0.0, Double(completedLanes) / Double(totalLanes)))
    }
}

enum NativeReasoningStatus: String, Codable, Hashable, Sendable {
    case encrypted
    case live
    case unavailable
    case waiting

    var label: String {
        switch self {
        case .encrypted: "ENCRYPTED"
        case .live: "LIVE"
        case .unavailable: "NOT EXPOSED"
        case .waiting: "WAITING"
        }
    }
}
