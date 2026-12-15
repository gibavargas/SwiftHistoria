import Foundation

enum NativeGovernmentType: String, Codable, CaseIterable, Hashable, Sendable {
    case democracy
    case hybrid
    case autocracy

    init(normalizing rawValue: String) {
        let normalized = rawValue.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        self = NativeGovernmentType(rawValue: normalized) ?? .democracy
    }

    var displayName: String {
        switch self {
        case .democracy: "Democracy"
        case .hybrid: "Hybrid"
        case .autocracy: "Autocracy"
        }
    }
}

enum NativeStrategicResource: String, Codable, CaseIterable, Hashable, Sendable {
    case oil
    case minerals
    case agriculture
    case rareEarths = "rare_earths"

    var displayName: String {
        switch self {
        case .oil: "Oil"
        case .minerals: "Minerals"
        case .agriculture: "Agriculture"
        case .rareEarths: "Rare Earths"
        }
    }
}

struct NativeFactRecord: Codable, Hashable, Identifiable, Sendable {
    var countryCodes: [String]
    var detail: String
    var id: String
    var startDate: String
    var tags: [String]
    var title: String
}

struct NativeConsequenceRule: Codable, Hashable, Identifiable, Sendable {
    var budgetBalanceDelta: Double
    var debtDelta: Double
    var description: String
    var fiscalSpaceDelta: Int
    var growthDelta: Double
    var id: String
    var inflationDelta: Double
    var keywords: [String]
    var summary: String
    var tradeBalanceDelta: Double
    var track: NativeStrategicTrack
}

struct NativeEconomicLedgerEntry: Codable, Hashable, Identifiable, Sendable {
    var budgetBalanceDelta: Double
    var debtDelta: Double
    var eventID: String
    var fiscalSpaceDelta: Int
    var growthDelta: Double
    var id: String
    var inflationDelta: Double
    var ruleID: String
    var summary: String
    var tradeBalanceDelta: Double
    var turnDate: String
    var securityDelta: Double?
    var rebelDelta: Double?
}

struct NativeEconomicLedger: Codable, Hashable, Sendable {
    var budgetBalancePercentGDP: Double
    var entries: [NativeEconomicLedgerEntry]
    var fiscalSpaceIndex: Int
    var inflationPercent: Double
    var nominalGDPTrillions: Double
    var publicDebtPercentGDP: Double
    var realGrowthPercent: Double
    var tradeBalancePercentGDP: Double
    var unemploymentPercent: Double
    var securityIndex: Double
    var rebelControlPercent: Double
    /// Dynamic resource reserves (P1-3). Keys: "oil", "minerals", "agriculture", "rare_earths".
    /// Values represent relative abundance (0-100 scale). Depleted by industrial budget each turn.
    var resourceReserves: [String: Double]
    var governmentType: String
    var publicApprovalPercent: Double
    var nextElectionRound: Int

    enum CodingKeys: String, CodingKey {
        case budgetBalancePercentGDP
        case entries
        case fiscalSpaceIndex
        case inflationPercent
        case nominalGDPTrillions
        case publicDebtPercentGDP
        case realGrowthPercent
        case tradeBalancePercentGDP
        case unemploymentPercent
        case securityIndex
        case rebelControlPercent
        case resourceReserves
        case governmentType
        case publicApprovalPercent
        case nextElectionRound
    }

    init(
        budgetBalancePercentGDP: Double,
        entries: [NativeEconomicLedgerEntry],
        fiscalSpaceIndex: Int,
        inflationPercent: Double,
        nominalGDPTrillions: Double,
        publicDebtPercentGDP: Double,
        realGrowthPercent: Double,
        tradeBalancePercentGDP: Double,
        unemploymentPercent: Double,
        securityIndex: Double = 80.0,
        rebelControlPercent: Double = 0.0,
        resourceReserves: [String: Double] = [:],
        governmentType: String = "democracy",
        publicApprovalPercent: Double = 50.0,
        nextElectionRound: Int = 48
    ) {
        self.budgetBalancePercentGDP = budgetBalancePercentGDP
        self.entries = entries
        self.fiscalSpaceIndex = fiscalSpaceIndex
        self.inflationPercent = inflationPercent
        self.nominalGDPTrillions = nominalGDPTrillions
        self.publicDebtPercentGDP = publicDebtPercentGDP
        self.realGrowthPercent = realGrowthPercent
        self.tradeBalancePercentGDP = tradeBalancePercentGDP
        self.unemploymentPercent = unemploymentPercent
        self.securityIndex = securityIndex
        self.rebelControlPercent = rebelControlPercent
        self.resourceReserves = resourceReserves.isEmpty ? NativeEconomicLedger.defaultResourceReserves() : resourceReserves
        self.governmentType = governmentType
        self.publicApprovalPercent = publicApprovalPercent
        self.nextElectionRound = nextElectionRound
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        budgetBalancePercentGDP = try container.decode(Double.self, forKey: .budgetBalancePercentGDP)
        entries = try container.decode([NativeEconomicLedgerEntry].self, forKey: .entries)
        fiscalSpaceIndex = try container.decode(Int.self, forKey: .fiscalSpaceIndex)
        inflationPercent = try container.decode(Double.self, forKey: .inflationPercent)
        nominalGDPTrillions = try container.decode(Double.self, forKey: .nominalGDPTrillions)
        publicDebtPercentGDP = try container.decode(Double.self, forKey: .publicDebtPercentGDP)
        realGrowthPercent = try container.decode(Double.self, forKey: .realGrowthPercent)
        tradeBalancePercentGDP = try container.decode(Double.self, forKey: .tradeBalancePercentGDP)
        unemploymentPercent = try container.decode(Double.self, forKey: .unemploymentPercent)
        securityIndex = (try? container.decodeIfPresent(Double.self, forKey: .securityIndex)) ?? 80.0
        rebelControlPercent = (try? container.decodeIfPresent(Double.self, forKey: .rebelControlPercent)) ?? 0.0
        resourceReserves = (try? container.decodeIfPresent([String: Double].self, forKey: .resourceReserves)) ?? NativeEconomicLedger.defaultResourceReserves()
        governmentType = (try? container.decodeIfPresent(String.self, forKey: .governmentType)) ?? "democracy"
        publicApprovalPercent = (try? container.decodeIfPresent(Double.self, forKey: .publicApprovalPercent)) ?? 50.0
        nextElectionRound = (try? container.decodeIfPresent(Int.self, forKey: .nextElectionRound)) ?? 48
    }

    var regime: NativeGovernmentType {
        get { NativeGovernmentType(normalizing: governmentType) }
        set { governmentType = newValue.rawValue }
    }

    func reserve(for resource: NativeStrategicResource) -> Double {
        resourceReserves[resource.rawValue] ?? 0
    }

    mutating func setReserve(_ value: Double, for resource: NativeStrategicResource) {
        resourceReserves[resource.rawValue] = value
    }

    /// Default balanced resource reserves for a new country.
    static func defaultResourceReserves() -> [String: Double] {
        [
            NativeStrategicResource.oil.rawValue: 30.0,
            NativeStrategicResource.minerals.rawValue: 40.0,
            NativeStrategicResource.agriculture.rawValue: 50.0,
            NativeStrategicResource.rareEarths.rawValue: 15.0
        ]
    }

    /// Resource reserves biased by country code — major producers get higher reserves.
    static func resourceReserves(forCountryCode code: String) -> [String: Double] {
        var reserves = defaultResourceReserves()
        let oilProducers: Set = ["SAU", "RUS", "USA", "IRN", "IRQ", "ARE", "KWT", "VEN", "NGA", "CAN", "BRA", "NOR"]
        let mineralProducers: Set = ["AUS", "CHN", "CHL", "PER", "ZAF", "RUS", "COD", "IDN"]
        let agricultureProducers: Set = ["USA", "BRA", "CHN", "IND", "ARG", "FRA", "AUS", "CAN"]
        let rareEarthProducers: Set = ["CHN", "AUS", "USA", "RUS", "IND", "BRA"]

        if oilProducers.contains(code) {
            reserves["oil"] = 80.0
        }
        if mineralProducers.contains(code) {
            reserves["minerals"] = 75.0
        }
        if agricultureProducers.contains(code) {
            reserves["agriculture"] = 80.0
        }
        if rareEarthProducers.contains(code) {
            reserves["rare_earths"] = 60.0
        }
        return reserves
    }

    static func starting(for country: PlayerCountry, scenario: NativeScenario) -> NativeEconomicLedger {
        NativeStrategyContextDatabase.startingEconomicLedger(for: country, scenario: scenario)
    }
}

struct NativeHexLever: Codable, Hashable, Sendable {
    var growthDelta: Double
    var budgetDelta: Double
    var debtDelta: Double
    var inflationDelta: Double
    var tradeDelta: Double
    var fiscalSpaceDelta: Int
    var securityDelta: Double = 0.0
    var rebelDelta: Double = 0.0
    var invasionNudge: Int = 0

    /// The eighth hex nibble is the only model-authored path into map-control
    /// changes. It stays abstract on purpose: the engine turns these board-game
    /// nudges into region conflict records, while prompts avoid operational
    /// military or public-security instructions.
    var conflictMode: NativeRegionConflictMode? {
        switch invasionNudge {
        case 1, 7:
            .conventionalOccupation
        case 2:
            .guerrillaControl
        case 3:
            .nuclearFallout
        case 4, 6, -1:
            .stabilization
        case 5:
            .contestedBorder
        default:
            nil
        }
    }
}

struct NativeActionMemory: Codable, Hashable, Identifiable, Sendable {
    var actionID: String
    var createdAt: String
    var detail: String
    var economicSummary: String
    var id: String
    var resolvedAt: String?
    var ruleIDs: [String]
    var source: String
    var status: NativeActionStatus
    var title: String
}

struct NativeStrategyContextPacket: Hashable, Sendable {
    var consequenceRules: [NativeConsequenceRule]
    var dynamicCountries: [String: String] = [:]
    var economicLedger: NativeEconomicLedger
    var facts: [NativeFactRecord]
    var recentActions: [NativeActionMemory]
    var semanticMemories: [NativeSemanticMemory] = []
    var aiCountryStates: [String: NativeAICountryState] = [:]
    var economicLedgers: [String: NativeEconomicLedger] = [:]

    var promptBlock: String {
        let factLines = facts.prefix(6).map { "- \($0.id): \($0.title) -- \($0.detail)" }.joined(separator: "\n")
        let ruleLines = consequenceRules.prefix(5).map {
            "- \($0.id): \($0.summary); budget \($0.budgetBalanceDelta.signedPercent), growth \($0.growthDelta.signedPercent), inflation \($0.inflationDelta.signedPercent), trade \($0.tradeBalanceDelta.signedPercent)"
        }.joined(separator: "\n")
        let actionLines = recentActions.prefix(5).map {
            "- \($0.status.rawValue): \($0.title) (\($0.createdAt)) rules=\($0.ruleIDs.joined(separator: ",")); \($0.economicSummary)"
        }.joined(separator: "\n")
        let semanticLines = semanticMemories.prefix(5).map {
            "- \($0.date) \(foundationPromptTrackLabel($0.track)): \($0.text)"
        }.joined(separator: "\n")
        let dynamicCountryLines = dynamicCountries.sorted { $0.key < $1.key }.prefix(8).map {
            "- \($0.key): \($0.value)"
        }.joined(separator: "\n")
        // Keep AI country state context compact (max 4 entries) to stay within the
        // 8,500-character Foundation Models prompt budget. Full AI state detail is
        // reserved for the dedicated globalAI generation lane.
        let sortedAIStates = aiCountryStates.sorted(by: { lhs, rhs in
            let lScore = abs(lhs.value.relationshipScores.values.reduce(0, +))
            let rScore = abs(rhs.value.relationshipScores.values.reduce(0, +))
            return lScore > rScore
        }).prefix(4)
        let aiLines = sortedAIStates.map { code, aiState in
            let topRelations = aiState.relationshipScores
                .sorted { abs($0.value) > abs($1.value) }
                .prefix(3)
                .map { "\($0.key):\($0.value)" }
                .joined(separator: ",")
            let govInfo = economicLedgers[code].map { " (\($0.governmentType), approval=\(String(format: "%.1f%%", $0.publicApprovalPercent)))" } ?? ""
            return "- \(code)\(govInfo): \(aiState.doctrine.rawValue), priority=\(aiState.budgetPriority.rawValue), relations=[\(topRelations.isEmpty ? "neutral" : topRelations)]"
        }.joined(separator: "\n")
        return """
        Local facts database:
        \(factLines.isEmpty ? "- No matching fact records." : factLines)

        Local consequences database:
        \(ruleLines.isEmpty ? "- Use default civic consequence ranges only." : ruleLines)

        Immediate action memory:
        \(actionLines.isEmpty ? "- No recent action records." : actionLines)

        Retrieved long-term memory:
        \(semanticLines.isEmpty ? "- No semantically related memories." : semanticLines)

        Dynamic sovereignty actors:
        \(dynamicCountryLines.isEmpty ? "- No breakaway, merged, or newly recognized countries." : dynamicCountryLines)

        Current economic ledger:
        GDP \(String(format: "$%.2fT", economicLedger.nominalGDPTrillions)); growth \(economicLedger.realGrowthPercent.signedPercent); inflation \(economicLedger.inflationPercent.percent); budget balance \(economicLedger.budgetBalancePercentGDP.signedPercent) of GDP; public debt \(economicLedger.publicDebtPercentGDP.percent) of GDP; trade balance \(economicLedger.tradeBalancePercentGDP.signedPercent) of GDP; unemployment \(economicLedger.unemploymentPercent.percent); fiscal space \(economicLedger.fiscalSpaceIndex)/100; public security \(String(format: "%.1f", economicLedger.securityIndex))/100; insurgency pressure \(String(format: "%.1f%%", economicLedger.rebelControlPercent)).
        Government: \(economicLedger.governmentType) (Public Approval: \(String(format: "%.1f%%", economicLedger.publicApprovalPercent)), Next Election Round: \(economicLedger.nextElectionRound)).

        Key AI country postures (top 4 by relationship activity):
        \(aiLines.isEmpty ? "- No autonomous AI states configured." : aiLines)

        Use the IDs above as evidence. Do not invent starting facts or economic, public-security, insurgency, or map-control effects outside these ranges.
        """
    }
}

/// Local evidence and deterministic economics used by native generation.
///
/// Prompt packets from this database are the grounding layer for Apple
/// Foundation Models. Ledger updates here are deterministic and bounded so the
/// model can influence the campaign only through validated events and approved
/// consequence ranges.

private extension Double {
    var percent: String {
        String(format: "%.1f%%", self)
    }

    var signedPercent: String {
        String(format: "%+.2f%%", self)
    }
}
