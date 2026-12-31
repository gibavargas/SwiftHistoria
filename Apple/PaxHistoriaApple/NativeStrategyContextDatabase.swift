import Foundation

private extension NativeEventImportance {
    var semanticWeight: Int {
        switch self {
        case .minor: 1
        case .major: 3
        case .severe: 5
        }
    }
}

// Test-friendly accessors for the private embedding model

enum NativeStrategyContextDatabase {
    /// Three completed, fully-ready strategic agendas are required for an AI
    /// country to earn a rival victory (34 + 34 + 34, clamped to 100).
    static let rivalAgendaVictoryAward = 34.0

    static var defaultStrategicCountryCodes: [String] {
        let mappedCodes = GeopoliticalMapData.regions.map(\.countryCode).filter { $0 != "WATER" }
        return Array(Set(CountryCatalog.all.map(\.code) + mappedCodes + ["GLOBAL"])).sorted()
    }

    static func strategicCountryCodes(for state: NativeCampaignState) -> [String] {
        Array(Set(defaultStrategicCountryCodes + Array(state.dynamicCountries.keys) + Array(state.economicLedgers.keys) + [state.country.code])).sorted()
    }

    private static let computedAdjacencyTable: [String: [String]] = {
        let landRegions = GeopoliticalMapData.regions.filter { $0.countryCode != "WATER" && !$0.countryCode.isEmpty }
        struct RegionEnvelope {
            let countryCode: String
            let minX: CGFloat
            let maxX: CGFloat
            let minY: CGFloat
            let maxY: CGFloat
            let samplePoints: [CGPoint]
        }
        let envelopes = landRegions.compactMap { region -> RegionEnvelope? in
            let points = region.paths.flatMap(\.self)
            guard !points.isEmpty else { return nil }
            var minX = CGFloat.greatestFiniteMagnitude
            var maxX = -CGFloat.greatestFiniteMagnitude
            var minY = CGFloat.greatestFiniteMagnitude
            var maxY = -CGFloat.greatestFiniteMagnitude
            for pt in points {
                minX = min(minX, pt.x)
                maxX = max(maxX, pt.x)
                minY = min(minY, pt.y)
                maxY = max(maxY, pt.y)
            }
            let step = max(1, points.count / 24)
            let sampled = stride(from: 0, to: points.count, by: step).map { points[$0] }
            return RegionEnvelope(
                countryCode: GeopoliticalMapData.canonicalCountryCode(region.countryCode),
                minX: minX,
                maxX: maxX,
                minY: minY,
                maxY: maxY,
                samplePoints: sampled
            )
        }

        let borderThreshold: CGFloat = 18.0
        let borderThresholdSq = borderThreshold * borderThreshold
        var neighborsByCountry: [String: Set<String>] = [
            "USA": ["CHN", "RUS", "GBR", "FRA", "CAN", "MEX"],
            "CHN": ["RUS", "IND", "JPN", "KOR"],
            "BRA": ["USA", "ZAF", "ARG"],
            "DEU": ["FRA", "GBR", "RUS", "ITA", "POL"],
            "JPN": ["CHN", "RUS", "AUS", "KOR", "USA"],
            "GBR": ["FRA", "DEU", "USA", "CAN"],
            "FRA": ["DEU", "GBR", "ZAF", "ITA", "ESP"],
            "IND": ["CHN", "RUS", "ZAF", "GBR"],
            "RUS": ["CHN", "DEU", "JPN", "USA", "POL"],
            "ZAF": ["BRA", "IND", "FRA", "GBR"],
            "AUS": ["JPN", "IND", "USA", "GBR"],
            "ITA": ["FRA", "DEU", "GBR", "ESP"],
            "CAN": ["USA", "GBR", "FRA"],
            "MEX": ["USA", "BRA", "ESP"],
            "KOR": ["JPN", "USA", "CHN"],
            "ESP": ["FRA", "GBR", "ITA", "DEU"],
            "TUR": ["RUS", "DEU", "FRA", "SAU"],
            "SAU": ["USA", "TUR", "FRA", "GBR"],
            "ARG": ["BRA", "USA", "ESP"],
            "POL": ["DEU", "RUS", "FRA", "GBR"]
        ]

        for i in 0 ..< envelopes.count {
            let a = envelopes[i]
            for j in (i + 1) ..< envelopes.count {
                let b = envelopes[j]
                guard a.countryCode != b.countryCode,
                      a.maxX + borderThreshold >= b.minX,
                      b.maxX + borderThreshold >= a.minX,
                      a.maxY + borderThreshold >= b.minY,
                      b.maxY + borderThreshold >= a.minY
                else { continue }

                var touches = false
                outer: for pa in a.samplePoints {
                    for pb in b.samplePoints {
                        let dx = pa.x - pb.x
                        let dy = pa.y - pb.y
                        if dx * dx + dy * dy <= borderThresholdSq {
                            touches = true
                            break outer
                        }
                    }
                }
                if touches {
                    neighborsByCountry[a.countryCode, default: []].insert(b.countryCode)
                    neighborsByCountry[b.countryCode, default: []].insert(a.countryCode)
                }
            }
        }

        var result: [String: [String]] = [:]
        for (code, set) in neighborsByCountry {
            result[code] = set.sorted()
        }
        return result
    }()

    static func adjacentCountryCodes(for countryCode: String) -> [String] {
        let canonical = GeopoliticalMapData.canonicalCountryCode(countryCode)
        if let neighbors = computedAdjacencyTable[canonical], !neighbors.isEmpty {
            return neighbors
        }
        // Fallback for island nations without close polygon vertices: nearest 4 countries by centroid
        let allRegions = GeopoliticalMapData.regions.filter { $0.countryCode != "WATER" }
        guard let origin = allRegions.first(where: { GeopoliticalMapData.canonicalCountryCode($0.countryCode) == canonical })?.center else {
            return ["USA", "GBR", "DEU", "CHN"]
        }
        var bestByCountry: [String: CGFloat] = [:]
        for region in allRegions {
            let other = GeopoliticalMapData.canonicalCountryCode(region.countryCode)
            guard other != canonical, other != "WATER" else { continue }
            let dx = region.center.x - origin.x
            let dy = region.center.y - origin.y
            let distSq = dx * dx + dy * dy
            if let existing = bestByCountry[other] {
                bestByCountry[other] = min(existing, distSq)
            } else {
                bestByCountry[other] = distSq
            }
        }
        let nearest = bestByCountry.sorted { $0.value < $1.value }.prefix(4).map(\.key)
        return nearest.isEmpty ? ["USA", "GBR", "DEU", "CHN"] : nearest
    }

    static func startingGovernmentType(for code: String) -> String {
        switch code {
        case "CHN", "SAU": "autocracy"
        case "RUS": "hybrid"
        default: "democracy"
        }
    }

    enum DemocraticSubtype: String {
        case presidential
        case parliamentary
        case semiPresidential
    }

    static func democraticSubtype(for code: String) -> DemocraticSubtype {
        switch code {
        case "GBR", "DEU", "ZAF", "IND", "JPN", "AUS", "ITA", "CAN", "ESP", "TUR", "POL":
            .parliamentary
        case "FRA":
            .semiPresidential
        default:
            .presidential
        }
    }

    struct ElectionProfile {
        let startingRound: Int
        let cycleLength: Int
    }

    static func startingElectionProfile(
        for code: String,
        scenario: NativeScenario = NativeScenarioCatalog.defaultScenario
    ) -> ElectionProfile {
        let base = switch code {
        case "BRA":
            ElectionProfile(startingRound: 10, cycleLength: 48) // October 2010 (4 years)
        case "USA":
            ElectionProfile(startingRound: 35, cycleLength: 48) // November 2012 (4 years)
        case "GBR":
            ElectionProfile(startingRound: 5, cycleLength: 60) // May 2010 (5 years)
        case "DEU":
            ElectionProfile(startingRound: 45, cycleLength: 48) // September 2013 (4 years)
        case "FRA":
            ElectionProfile(startingRound: 29, cycleLength: 60) // May 2012 (5 years)
        case "ZAF":
            ElectionProfile(startingRound: 53, cycleLength: 60) // May 2014 (5 years)
        case "IND":
            ElectionProfile(startingRound: 53, cycleLength: 60) // May 2014 (5 years)
        case "JPN":
            ElectionProfile(startingRound: 36, cycleLength: 48) // December 2012 (4 years)
        case "AUS":
            ElectionProfile(startingRound: 8, cycleLength: 36) // August 2010 (3 years)
        case "RUS":
            ElectionProfile(startingRound: 27, cycleLength: 72) // March 2012 (6 years)
        case "ITA":
            ElectionProfile(startingRound: 37, cycleLength: 60) // February 2013 (5 years)
        case "CAN":
            ElectionProfile(startingRound: 16, cycleLength: 48) // May 2011 (4 years)
        case "MEX":
            ElectionProfile(startingRound: 30, cycleLength: 72) // July 2012 (6 years)
        case "ESP":
            ElectionProfile(startingRound: 23, cycleLength: 48) // November 2011 (4 years)
        case "KOR":
            ElectionProfile(startingRound: 36, cycleLength: 60) // December 2012 (5 years)
        default:
            ElectionProfile(startingRound: 48, cycleLength: 48)
        }
        guard !Native2010WorldModel.isReal2010Scenario(scenario) else {
            return base
        }
        let yearPrefix = Int(scenario.startDate.prefix(4)) ?? 2010
        let yearOffsetMonths = abs(yearPrefix - 2010) * 12
        let shiftedStart = ((base.startingRound + yearOffsetMonths - 1) % max(12, base.cycleLength)) + 1
        return ElectionProfile(startingRound: max(3, shiftedStart), cycleLength: base.cycleLength)
    }

    static func scenarioEconomicMultipliers(for scenario: NativeScenario) -> (gdpScale: Double, growthDelta: Double, inflationDelta: Double) {
        switch scenario.id {
        case "divided-sovereignty":
            (0.18, -1.2, -0.8)
        case "soviet-triumph":
            (0.55, -0.8, 1.4)
        case "fragmented-markets":
            (1.35, -0.9, 1.8)
        case "resource-crucible":
            (1.42, -0.6, 2.2)
        case "resilience-decade":
            (1.55, 0.4, 0.6)
        case "pax-cybernetica":
            (2.10, 1.1, -0.5)
        case "solarpunk-dawn":
            (2.35, 1.4, -0.9)
        default:
            (1.0, 0.0, 0.0)
        }
    }

    static func startingEconomicLedger(for country: PlayerCountry, scenario: NativeScenario) -> NativeEconomicLedger {
        let profile = Native2010WorldModel.profile(for: country)
        let supplement = economicSupplement(for: country.code, profile: profile)
        let eraMod = scenarioEconomicMultipliers(for: scenario)
        let openingSecurity = clampDouble(Double(profile.stability) + 18.0 - Double(profile.sanctionsExposurePercent) * 0.35, 35, 92)
        let openingRebelPressure = clampDouble(
            Double(100 - profile.stability) * 0.16 + Double(supplement.unemployment) * 0.22 - Double(supplement.fiscalSpace) * 0.04,
            0,
            28
        )
        let govType = startingGovernmentType(for: country.code)
        let electProfile = startingElectionProfile(for: country.code, scenario: scenario)
        let scaledGDP = max(0.01, Double(round(profile.nominalGDPTrillions * eraMod.gdpScale * 100) / 100))
        let scaledGrowth = clampDouble(profile.gdpGrowthPercent + eraMod.growthDelta, -12, 16)
        let scaledInflation = clampDouble(profile.inflationPercent + eraMod.inflationDelta, -4, 35)
        return NativeEconomicLedger(
            budgetBalancePercentGDP: supplement.budgetBalance,
            entries: [],
            fiscalSpaceIndex: supplement.fiscalSpace,
            inflationPercent: scaledInflation,
            nominalGDPTrillions: scaledGDP,
            publicDebtPercentGDP: supplement.publicDebt,
            realGrowthPercent: scaledGrowth,
            tradeBalancePercentGDP: profile.tradeBalancePercent,
            unemploymentPercent: supplement.unemployment,
            securityIndex: openingSecurity,
            rebelControlPercent: openingRebelPressure,
            governmentType: govType,
            publicApprovalPercent: 50.0,
            nextElectionRound: electProfile.startingRound
        )
    }

    static func startingEconomicLedger(forCode code: String, scenario: NativeScenario) -> NativeEconomicLedger {
        let dummyCountry = PlayerCountry(code: code, name: code)
        return startingEconomicLedger(for: dummyCountry, scenario: scenario)
    }

    static func effectAffectsCountry(effect: NativeStrategicEffect, countryCode: String) -> Bool {
        let targetLower = effect.target.lowercased()
        if isGlobal(targetLower) {
            return true
        }

        return countryAliases(for: countryCode).contains { alias in
            !alias.isEmpty && targetLower.contains(alias)
        }
    }

    private static func isGlobal(_ targetLower: String) -> Bool {
        targetLower.contains("global") || targetLower.contains("international") || targetLower.contains("system")
    }

    static func countryAliases(for code: String) -> [String] {
        let normalizedCode = code.lowercased()
        let catalogName = CountryCatalog.all.first { $0.code == code }?.name.lowercased()
        let fixedAliases: [String] = switch code {
        case "USA":
            ["us", "u.s.", "usa", "united states", "america"]
        case "CHN":
            ["chn", "china"]
        case "BRA":
            ["bra", "brazil", "brasil"]
        case "DEU":
            ["deu", "germany", "deutschland"]
        case "GBR":
            ["gbr", "united kingdom", "uk", "britain"]
        case "RUS":
            ["rus", "russia"]
        case "ZAF":
            ["zaf", "south africa"]
        default:
            [normalizedCode]
        }
        return Array(Set(([normalizedCode, catalogName].compactMap(\.self) + fixedAliases).map { $0.lowercased() }))
    }

    static func contextPacket(for state: NativeCampaignState, months _: Int, action: NativePlannedAction? = nil) -> NativeStrategyContextPacket {
        NativeStrategyContextPacket(
            consequenceRules: consequenceRules(for: action, state: state),
            dynamicCountries: state.dynamicCountries,
            economicLedger: state.economicLedger,
            facts: facts(for: state, action: action),
            recentActions: state.actionMemory.prefix(8).map(\.self),
            semanticMemories: semanticMemories(for: state, action: action),
            aiCountryStates: state.aiCountryStates,
            economicLedgers: state.economicLedgers
        )
    }

    static func estimatedLaneCount(for state: NativeCampaignState) -> Int {
        5 + min(3, state.plannedActions.filter { $0.status == .planned }.count)
    }

    static func remember(action: NativePlannedAction, in records: [NativeActionMemory], source: String, state: NativeCampaignState) -> [NativeActionMemory] {
        var next = records.filter { $0.actionID != action.id }
        let rules = consequenceRules(for: action, state: state)
        next.insert(NativeActionMemory(
            actionID: action.id,
            createdAt: action.createdAt,
            detail: action.detail,
            economicSummary: rules.first?.summary ?? "Awaiting economic assessment.",
            id: "memory-\(action.id)",
            resolvedAt: action.resolvedAt,
            ruleIDs: rules.map(\.id),
            source: source,
            status: action.status,
            title: action.title
        ), at: 0)
        return next
    }

    static func updatedActionMemory(
        state: NativeCampaignState,
        resolvedActions: [NativePlannedAction],
        events: [NativeCampaignEvent],
        targetDate: String
    ) -> [NativeActionMemory] {
        var records = state.actionMemory
        for action in resolvedActions where action.status == .resolved && action.resolvedAt == targetDate {
            let linkedEvents = events.filter { $0.linkedActionIDs.contains(action.id) }
            let ruleIDs = consequenceRules(for: action, state: state).map(\.id)
            let summary = linkedEvents.first?.strategicEffects.first?.summary ?? "Resolved with limited measurable effect."
            records.removeAll { $0.actionID == action.id }
            records.insert(NativeActionMemory(
                actionID: action.id,
                createdAt: action.createdAt,
                detail: action.detail,
                economicSummary: summary,
                id: "memory-\(action.id)",
                resolvedAt: action.resolvedAt ?? targetDate,
                ruleIDs: ruleIDs,
                source: "resolved-turn",
                status: .resolved,
                title: action.title
            ), at: 0)
        }
        return records
    }

    static func updatedSemanticMemory(state: NativeCampaignState, events: [NativeCampaignEvent]) -> [NativeSemanticMemory] {
        var records = state.semanticMemory
        var existing = Set(records.map(\.sourceID))
        for event in events where !existing.contains(event.id) {
            let track = event.strategicEffects.first?.track ?? (event.playerRelated ? .internalStability : .worldTension)
            let effects = event.strategicEffects
                .prefix(3)
                .map { "\(foundationPromptTrackLabel($0.track)) \($0.magnitude): \($0.summary)" }
                .joined(separator: "; ")
            let text = sanitizeFoundationModelText("\(event.title). \(event.description) \(effects)")
            guard !text.isEmpty else { continue }
            records.insert(NativeSemanticMemory(
                date: event.date,
                embedding: NativeTinyEmbeddingModel.embed("\(foundationPromptTrackLabel(track)) \(text)"),
                id: "semantic-\(event.id)",
                importance: event.importance.semanticWeight,
                sourceID: event.id,
                text: String(text.prefix(320)),
                track: track
            ), at: 0)
            existing.insert(event.id)
        }
        // The local query path ranks a bounded result set below, but storage keeps
        // the full archive so long campaigns do not silently forget old events.
        return records
    }

    private static func semanticMemories(for state: NativeCampaignState, action: NativePlannedAction?) -> [NativeSemanticMemory] {
        let query = [
            state.scenarioName,
            state.country.name,
            state.lastSummary,
            action?.title,
            action?.detail,
            state.plannedActions.prefix(3).map { "\($0.title) \($0.detail)" }.joined(separator: " ")
        ].compactMap(\.self).joined(separator: " ")
        let queryEmbedding = NativeTinyEmbeddingModel.embed(query)
        return state.semanticMemory
            .map { memory in
                let similarity = NativeTinyEmbeddingModel.cosine(queryEmbedding, memory.embedding)
                let importanceBoost = Double(memory.importance) * 0.02
                return (score: similarity + importanceBoost, memory: memory)
            }
            .filter { $0.score > 0.05 }
            .sorted { $0.score > $1.score }
            .prefix(5)
            .map(\.memory)
    }

    static func updatedMarketState(
        from market: LWMarket,
        state: NativeCampaignState,
        months: Int
    ) -> LWMarket {
        let goods = LivingWorldFactory.defaultGoods()
        var nextMarket = market
        nextMarket.resetOrders()

        let totalMarkets = Double(state.mapBuildings.filter { $0.type == .market }.reduce(0) { $0 + $1.level })
        let totalPorts = Double(state.mapBuildings.filter { $0.type == .port }.reduce(0) { $0 + $1.level })
        let totalBarracks = Double(state.mapBuildings.filter { $0.type == .barracks }.reduce(0) { $0 + $1.level })
        let totalFortresses = Double(state.mapBuildings.filter { $0.type == .fortress }.reduce(0) { $0 + $1.level })

        let globalGDP = max(1.0, state.economicLedgers.values.reduce(0.0) { $0 + $1.nominalGDPTrillions })
        let playerForces = Double(state.militaryUnits.values.reduce(0, +))
        let tensionFactor = 1.0 + Double(state.worldTension) / 100.0

        for good in goods {
            let baseSupply = globalGDP * 0.8 + totalMarkets * 2.5 + totalPorts * 2.0
            let baseDemand = globalGDP * 0.78
            switch good.category {
            case .stapleFood, .luxuryFood:
                nextMarket.addSupply(baseSupply * 1.05, goodID: good.id)
                nextMarket.addDemand(baseDemand * (1.0 + Double(100 - state.stability) * 0.003), goodID: good.id)
            case .minerals, .lumber, .steel:
                nextMarket.addSupply(baseSupply + totalPorts * 1.5, goodID: good.id)
                nextMarket.addDemand(baseDemand * (1.0 + state.budgetResearchSlider * 0.25), goodID: good.id)
            case .machinery, .consumerGoods, .textiles:
                nextMarket.addSupply(baseSupply + totalMarkets * 2.0, goodID: good.id)
                nextMarket.addDemand(baseDemand * (1.0 + state.budgetServicesSlider * 0.3), goodID: good.id)
            case .militaryMateriel:
                nextMarket.addSupply(baseSupply * 0.7 + totalBarracks * 2.5 + totalFortresses * 1.5, goodID: good.id)
                nextMarket.addDemand(
                    (baseDemand * 0.65 + playerForces * 0.08) * tensionFactor * (0.8 + state.budgetMilitarySlider),
                    goodID: good.id
                )
            }
        }

        let ticks = max(1, min(12, months * 3))
        for _ in 0 ..< ticks {
            nextMarket.resolveDay(goods: goods)
        }
        return nextMarket
    }

    /// **Ledger Update Mechanic**:
    /// Processes the economic impact of events across all country ledgers.
    /// Handles AI generated rules, Hex Lever map nudges, deterministic market drift,
    /// Living World commodity market price discovery, and stability-based feedback loops.
    static func updatedEconomicLedgers(
        from ledgers: [String: NativeEconomicLedger],
        state: NativeCampaignState,
        events: [NativeCampaignEvent],
        months: Int,
        targetDate: String,
        resolvedMarket: LWMarket? = nil
    ) -> [String: NativeEconomicLedger] {
        var nextLedgers = ledgers
        let resolvedMarket = resolvedMarket ?? updatedMarketState(from: state.marketState, state: state, months: months)
        let goods = LivingWorldFactory.defaultGoods()
        let avgPriceRatio: Double = {
            guard !goods.isEmpty else { return 1.0 }
            let sum = goods.reduce(0.0) { acc, good in
                acc + (resolvedMarket.price(for: good.id) / max(0.01, good.basePrice))
            }
            return sum / Double(goods.count)
        }()
        let marketInflationNudge = clampDouble((avgPriceRatio - 1.0) * 0.35 * Double(months), -0.25, 0.35)

        let countryCodes = strategicCountryCodes(for: state)
        let scenario = NativeScenarioCatalog.scenario(for: state.scenarioID)
        for code in countryCodes {
            if nextLedgers[code] == nil {
                nextLedgers[code] = startingEconomicLedger(forCode: code, scenario: scenario)
            }
        }

        let negativeMultiplier = switch state.gameMode {
        case .sandbox: 0.5
        case .normal: 1.0
        case .ironman: 2.0
        }

        // Build the map indexes once per turn. The previous path rescanned all
        // map regions and all buildings for every country ledger.
        var regionIDsByController: [String: Set<String>] = [:]
        for region in GeopoliticalMapData.regions {
            let controller = state.regionOccupations[region.id] ?? region.countryCode
            regionIDsByController[controller, default: []].insert(region.id)
        }
        let buildingsByRegion = Dictionary(grouping: state.mapBuildings, by: \.regionID)

        for (code, ledger) in nextLedgers {
            var nextLedger = ledger
            var entries = ledger.entries

            for event in events {
                guard let effect = event.strategicEffects.first(where: { effectAffectsCountry(effect: $0, countryCode: code) }) else {
                    continue
                }

                let entry: NativeEconomicLedgerEntry
                if let hex = event.hexLeverCode, let lever = decodeHexLever(hex) {
                    let rawBudget = lever.budgetDelta
                    let rawGrowth = lever.growthDelta
                    let rawInflation = lever.inflationDelta
                    let rawTrade = lever.tradeDelta
                    let rawDebt = lever.debtDelta
                    let rawSecurity = lever.securityDelta + securityNudge(for: lever.invasionNudge)
                    let rawRebel = lever.rebelDelta + rebelNudge(for: lever.invasionNudge)

                    let adjBudget = rawBudget < 0 ? rawBudget * negativeMultiplier : rawBudget
                    let adjGrowth = rawGrowth < 0 ? rawGrowth * negativeMultiplier : rawGrowth
                    let adjInflation = rawInflation > 0 ? rawInflation * negativeMultiplier : rawInflation
                    let adjTrade = rawTrade < 0 ? rawTrade * negativeMultiplier : rawTrade
                    let adjDebt = rawDebt > 0 ? rawDebt * negativeMultiplier : rawDebt
                    let adjSecurity = rawSecurity < 0 ? rawSecurity * negativeMultiplier : rawSecurity
                    let adjRebel = rawRebel > 0 ? rawRebel * negativeMultiplier : rawRebel

                    entry = NativeEconomicLedgerEntry(
                        budgetBalanceDelta: clampDouble(adjBudget, -0.8, 0.8),
                        debtDelta: clampDouble(adjDebt, -1.8, 1.8),
                        eventID: event.id,
                        fiscalSpaceDelta: max(-8, min(8, lever.fiscalSpaceDelta)),
                        growthDelta: clampDouble(adjGrowth, -0.9, 0.9),
                        id: "econ-\(event.id)-\(code.lowercased())",
                        inflationDelta: clampDouble(adjInflation, -0.7, 0.7),
                        ruleID: "hex-lever-\(hex.lowercased())",
                        summary: "\(event.title): Hex lever \(hex.lowercased()) applied (\(conflictNudgeLabel(for: lever.invasionNudge))).",
                        tradeBalanceDelta: clampDouble(adjTrade, -0.8, 0.8),
                        turnDate: targetDate,
                        securityDelta: clampDouble(adjSecurity, -25.0, 25.0),
                        rebelDelta: clampDouble(adjRebel, -25.0, 25.0)
                    )
                } else {
                    let linkedAction = state.plannedActions.first { action in
                        event.linkedActionIDs.contains(action.id)
                    }
                    let rule = consequenceRules(for: linkedAction, state: state).first ?? rule(for: event)
                    let magnitude = Double(effect.magnitude)

                    let defaultSecurityDelta = effect.track == .internalStability ? magnitude * 2.0 : (effect.track == .securityAnxiety ? -magnitude * 2.0 : 0.0)
                    let defaultRebelDelta = -defaultSecurityDelta * 0.5

                    let rawBudget = rule.budgetBalanceDelta + magnitude * 0.015
                    let rawDebt = rule.debtDelta - magnitude * 0.04
                    let rawGrowth = rule.growthDelta + magnitude * 0.025
                    let rawInflation = rule.inflationDelta + (effect.track == .marketConfidence ? -magnitude * 0.01 : 0)
                    let rawTrade = rule.tradeBalanceDelta + magnitude * 0.015

                    let adjBudget = rawBudget < 0 ? rawBudget * negativeMultiplier : rawBudget
                    let adjGrowth = rawGrowth < 0 ? rawGrowth * negativeMultiplier : rawGrowth
                    let adjInflation = rawInflation > 0 ? rawInflation * negativeMultiplier : rawInflation
                    let adjTrade = rawTrade < 0 ? rawTrade * negativeMultiplier : rawTrade
                    let adjDebt = rawDebt > 0 ? rawDebt * negativeMultiplier : rawDebt
                    let adjSecurity = defaultSecurityDelta < 0 ? defaultSecurityDelta * negativeMultiplier : defaultSecurityDelta
                    let adjRebel = defaultRebelDelta > 0 ? defaultRebelDelta * negativeMultiplier : defaultRebelDelta

                    entry = NativeEconomicLedgerEntry(
                        budgetBalanceDelta: clampDouble(adjBudget, -0.8, 0.8),
                        debtDelta: clampDouble(adjDebt, -1.8, 1.8),
                        eventID: event.id,
                        fiscalSpaceDelta: max(-8, min(8, rule.fiscalSpaceDelta + Int(magnitude.rounded()))),
                        growthDelta: clampDouble(adjGrowth, -0.9, 0.9),
                        id: "econ-\(event.id)-\(code.lowercased())",
                        inflationDelta: clampDouble(adjInflation, -0.7, 0.7),
                        ruleID: rule.id,
                        summary: "\(event.title): \(rule.description)",
                        tradeBalanceDelta: clampDouble(adjTrade, -0.8, 0.8),
                        turnDate: targetDate,
                        securityDelta: clampDouble(adjSecurity, -20.0, 20.0),
                        rebelDelta: clampDouble(adjRebel, -20.0, 20.0)
                    )
                }

                entries.insert(entry, at: 0)
                nextLedger.budgetBalancePercentGDP += entry.budgetBalanceDelta
                nextLedger.publicDebtPercentGDP += entry.debtDelta
                nextLedger.realGrowthPercent += entry.growthDelta
                nextLedger.inflationPercent += entry.inflationDelta
                nextLedger.tradeBalancePercentGDP += entry.tradeBalanceDelta
                nextLedger.securityIndex = clampDouble(nextLedger.securityIndex + (entry.securityDelta ?? 0.0), 0, 100)
                nextLedger.rebelControlPercent = clampDouble(nextLedger.rebelControlPercent + (entry.rebelDelta ?? 0.0), 0, 100)
                nextLedger.fiscalSpaceIndex = max(0, min(100, nextLedger.fiscalSpaceIndex + entry.fiscalSpaceDelta))
            }

            // Apply deterministic background drift. The seeded RNG makes the
            // same campaign state produce the same ledger adjustment, avoiding
            // replay surprises while still giving non-player economies motion.
            if let stochastic = rollStochasticEvent(for: nextLedger, code: code, targetDate: targetDate) {
                let sEntry = NativeEconomicLedgerEntry(
                    budgetBalanceDelta: clampDouble(stochastic.deltas.budgetDelta, -0.8, 0.8),
                    debtDelta: clampDouble(stochastic.deltas.debtDelta, -1.8, 1.8),
                    eventID: "stochastic-\(code.lowercased())-\(targetDate)",
                    fiscalSpaceDelta: max(-8, min(8, stochastic.deltas.fiscalSpaceDelta)),
                    growthDelta: clampDouble(stochastic.deltas.growthDelta, -0.9, 0.9),
                    id: "econ-stochastic-\(code.lowercased())-\(targetDate)",
                    inflationDelta: clampDouble(stochastic.deltas.inflationDelta, -0.7, 0.7),
                    ruleID: "stochastic",
                    summary: stochastic.summary,
                    tradeBalanceDelta: clampDouble(stochastic.deltas.tradeDelta, -0.8, 0.8),
                    turnDate: targetDate
                )

                if !stochastic.summary.contains("Market noise") {
                    entries.insert(sEntry, at: 0)
                }

                nextLedger.budgetBalancePercentGDP += sEntry.budgetBalanceDelta
                nextLedger.publicDebtPercentGDP += sEntry.debtDelta
                nextLedger.realGrowthPercent += sEntry.growthDelta
                nextLedger.inflationPercent += sEntry.inflationDelta
                nextLedger.tradeBalancePercentGDP += sEntry.tradeBalanceDelta
                nextLedger.fiscalSpaceIndex = max(0, min(100, nextLedger.fiscalSpaceIndex + sEntry.fiscalSpaceDelta))
            }

            // Apply stability-based security drift and rebel growth feedback
            if code != "GLOBAL" {
                let stabilityScore = Double(state.stability)
                let fiscalStress = max(0.0, Double(45 - nextLedger.fiscalSpaceIndex)) * 0.035
                let unemploymentStress = max(0.0, nextLedger.unemploymentPercent - 8.0) * 0.08
                let debtStress = max(0.0, nextLedger.publicDebtPercentGDP - 90.0) * 0.01
                let stabilitySecurityDrift = (stabilityScore - 60.0) * 0.05 - fiscalStress - unemploymentStress - debtStress
                nextLedger.securityIndex = clampDouble(nextLedger.securityIndex + stabilitySecurityDrift, 0, 100)

                let rebelGrowthRate = nextLedger.securityIndex < 55.0
                    ? (55.0 - nextLedger.securityIndex) * 0.16 + unemploymentStress
                    : -1.5
                nextLedger.rebelControlPercent = clampDouble(nextLedger.rebelControlPercent + rebelGrowthRate, 0, 100)

                if nextLedger.rebelControlPercent > 20.0 {
                    let dragMultiplier = negativeMultiplier
                    nextLedger.realGrowthPercent = clampDouble(nextLedger.realGrowthPercent - (nextLedger.rebelControlPercent * 0.005 * dragMultiplier), -12, 16)
                    nextLedger.publicDebtPercentGDP = clampDouble(nextLedger.publicDebtPercentGDP + (nextLedger.rebelControlPercent * 0.02 * dragMultiplier), 1, 260)
                }

                // **Neighbor Proximity Spillover**:
                let neighbors = adjacentCountryCodes(for: code)
                var neighborRebelSpillover = 0.0
                for nCode in neighbors {
                    if let nLedger = nextLedgers[nCode], nLedger.rebelControlPercent > 30.0 {
                        neighborRebelSpillover += (nLedger.rebelControlPercent - 30.0) * 0.01
                    }
                }
                nextLedger.rebelControlPercent = clampDouble(nextLedger.rebelControlPercent + neighborRebelSpillover * Double(months), 0, 100)

                // **Market & Port Buildings Integration + LWMarket Price Discovery**:
                let controlledRegionIDs = regionIDsByController[code, default: []]
                let countryBuildings = controlledRegionIDs.flatMap { buildingsByRegion[$0, default: []] }
                let marketLevels = countryBuildings.filter { $0.type == .market }.reduce(0) { $0 + $1.level }
                let portLevels = countryBuildings.filter { $0.type == .port }.reduce(0) { $0 + $1.level }

                nextLedger.realGrowthPercent = clampDouble(nextLedger.realGrowthPercent + Double(marketLevels) * 0.05 * Double(months), -12, 16)
                nextLedger.tradeBalancePercentGDP = clampDouble(nextLedger.tradeBalancePercentGDP + Double(portLevels) * 0.10 * Double(months), -20, 20)
                if marketLevels + portLevels > 0 {
                    nextLedger.inflationPercent = clampDouble(nextLedger.inflationPercent + marketInflationNudge, -4, 35)
                }

                // **Tech Diffusion & Catch-Up**:
                let era = state.techEraTyped
                let isAdvanced = era == .aiAge || era == .biotech || era == .cleanEnergy
                if isAdvanced, let playerRel = state.aiCountryStates[code]?.relationshipScores[state.country.code] {
                    if playerRel > 30 {
                        nextLedger.realGrowthPercent = clampDouble(nextLedger.realGrowthPercent + 0.15 * Double(months), -12, 16)
                    } else if playerRel < -20 {
                        nextLedger.realGrowthPercent = clampDouble(nextLedger.realGrowthPercent - 0.10 * Double(months), -12, 16)
                    }
                }

                // **Economic Interdependence**:
                let otherStrategicCountries = strategicCountryCodes(for: state).filter { $0 != code && $0 != "GLOBAL" }
                if !otherStrategicCountries.isEmpty {
                    let avgOtherGrowth = otherStrategicCountries.reduce(0.0) { sum, otherCode in
                        sum + (nextLedgers[otherCode]?.realGrowthPercent ?? 0.0)
                    } / Double(otherStrategicCountries.count)
                    let globalTradeDrift = avgOtherGrowth * 0.03 * Double(months)
                    nextLedger.tradeBalancePercentGDP = clampDouble(nextLedger.tradeBalancePercentGDP + globalTradeDrift, -20.0, 20.0)
                }
            }

            let yearFraction = max(1.0, Double(months)) / 12.0
            nextLedger.nominalGDPTrillions = max(0.01, nextLedger.nominalGDPTrillions * (1.0 + (nextLedger.realGrowthPercent / 100.0) * yearFraction))
            nextLedger.budgetBalancePercentGDP = clampDouble(nextLedger.budgetBalancePercentGDP, -12, 12)
            nextLedger.publicDebtPercentGDP = clampDouble(nextLedger.publicDebtPercentGDP, 1, 260)
            nextLedger.realGrowthPercent = clampDouble(nextLedger.realGrowthPercent, -12, 16)
            nextLedger.inflationPercent = clampDouble(nextLedger.inflationPercent, -4, 35)
            nextLedger.tradeBalancePercentGDP = clampDouble(nextLedger.tradeBalancePercentGDP, -20, 20)
            nextLedger.unemploymentPercent = clampDouble(nextLedger.unemploymentPercent - Double(nextLedger.fiscalSpaceIndex - ledger.fiscalSpaceIndex) * 0.01, 1, 35)
            nextLedger.securityIndex = clampDouble(nextLedger.securityIndex, 0, 100)
            nextLedger.rebelControlPercent = clampDouble(nextLedger.rebelControlPercent, 0, 100)
            nextLedger.entries = entries

            nextLedgers[code] = nextLedger
        }

        return nextLedgers
    }

    static func normalizedEconomicLedger(_ ledger: NativeEconomicLedger, for country: PlayerCountry, scenario: NativeScenario) -> NativeEconomicLedger {
        let baseline = startingEconomicLedger(for: country, scenario: scenario)
        var next = ledger
        if next.nominalGDPTrillions <= 0 || next.fiscalSpaceIndex < 0 || next.fiscalSpaceIndex > 100 {
            next = baseline
        }
        next.budgetBalancePercentGDP = clampDouble(next.budgetBalancePercentGDP, -12, 12)
        next.publicDebtPercentGDP = clampDouble(next.publicDebtPercentGDP, 1, 260)
        next.realGrowthPercent = clampDouble(next.realGrowthPercent, -12, 16)
        next.inflationPercent = clampDouble(next.inflationPercent, -4, 35)
        next.tradeBalancePercentGDP = clampDouble(next.tradeBalancePercentGDP, -20, 20)
        next.unemploymentPercent = clampDouble(next.unemploymentPercent, 1, 35)
        next.fiscalSpaceIndex = max(0, min(100, next.fiscalSpaceIndex))
        next.securityIndex = clampDouble(next.securityIndex, 0, 100)
        next.rebelControlPercent = clampDouble(next.rebelControlPercent, 0, 100)
        return next
    }

    static func promptPacket(for state: NativeCampaignState, months: Int, action: NativePlannedAction? = nil) -> String {
        contextPacket(for: state, months: months, action: action).promptBlock
    }

    private static func facts(for state: NativeCampaignState, action: NativePlannedAction?) -> [NativeFactRecord] {
        let actionText = "\(action?.title ?? "") \(action?.detail ?? "")".lowercased()
        let countryFacts = factRecords.filter { fact in
            fact.countryCodes.isEmpty || fact.countryCodes.contains(state.country.code) || fact.countryCodes.contains("GLOBAL")
        }
        let taggedFacts = countryFacts.filter { fact in
            actionText.isEmpty || fact.tags.contains { actionText.contains($0) }
        }
        return taggedFacts.isEmpty ? Array(countryFacts.prefix(6)) : Array(taggedFacts.prefix(6))
    }

    private static func consequenceRules(for action: NativePlannedAction?, state _: NativeCampaignState) -> [NativeConsequenceRule] {
        guard let action else {
            return [
                rulesByID["macro-demand"]!,
                rulesByID["market-confidence"]!,
                rulesByID["fiscal-drift"]!,
                rulesByID["public-security"]!,
                rulesByID["insurgency-containment"]!
            ]
        }
        let text = "\(action.title) \(action.detail)".lowercased()
        let matches = consequenceRules.filter { rule in
            rule.keywords.contains { text.contains($0) }
        }
        return matches.isEmpty ? [rulesByID["default-civic"]!] : Array(matches.prefix(4))
    }

    private static func rule(for event: NativeCampaignEvent) -> NativeConsequenceRule {
        let track = event.strategicEffects.first?.track ?? .marketConfidence
        switch track {
        case .economicResilience:
            return rulesByID["infrastructure-resilience"]!
        case .marketConfidence:
            return rulesByID["market-confidence"]!
        case .diplomaticLeverage:
            return rulesByID["trade-diplomacy"]!
        case .internalStability:
            return rulesByID["service-delivery"]!
        case .worldTension, .securityAnxiety:
            return rulesByID["external-shock"]!
        case .militaryReadiness:
            return rulesByID["default-civic"]!
        }
    }

    private static let economicSupplements: [String: (budgetBalance: Double, publicDebt: Double, unemployment: Double, fiscalSpace: Int)] = [
        "USA": (-8.6, 95.0, 9.6, 42),
        "CHN": (-1.7, 34.0, 4.1, 71),
        "BRA": (-2.7, 63.0, 6.7, 58),
        "DEU": (-4.2, 82.0, 7.0, 67),
        "JPN": (-8.3, 205.0, 5.1, 35),
        "GBR": (-10.0, 75.0, 7.8, 38),
        "FRA": (-6.9, 85.0, 9.3, 44),
        "IND": (-4.8, 66.0, 5.6, 54),
        "RUS": (-3.4, 12.0, 7.3, 62),
        "ZAF": (-4.8, 34.0, 24.7, 36),
        "AUS": (-4.2, 20.0, 5.2, 69),
        "ITA": (-5.3, 115.0, 8.4, 40),
        "CAN": (-4.8, 81.0, 8.0, 60),
        "MEX": (-2.8, 42.0, 5.3, 58),
        "KOR": (-1.1, 30.0, 3.7, 72),
        "ESP": (-9.4, 60.0, 19.9, 32),
        "TUR": (-3.0, 40.0, 10.7, 52),
        "SAU": (6.8, 8.0, 5.5, 85),
        "ARG": (-1.8, 43.0, 7.7, 45),
        "POL": (-7.3, 53.0, 9.7, 50),
        "GLOBAL": (-3.5, 58.0, 8.0, 48)
    ]

    static func economicSupplement(for code: String, profile: Native2010CountryProfile) -> (budgetBalance: Double, publicDebt: Double, unemployment: Double, fiscalSpace: Int) {
        if let exact = economicSupplements[code] {
            return exact
        }
        let debt = clampDouble(Double(100 - profile.stability) * 0.75 + Double(profile.sanctionsExposurePercent) * 2.0 + 38.0, 18, 120)
        let unemp = clampDouble(Double(100 - profile.stability) * 0.16 + 4.8, 3.5, 24.0)
        let balance = clampDouble(profile.tradeBalancePercent * 0.45 - 3.4, -9.0, 4.0)
        let fiscalSpace = max(18, min(82, Int(100 - debt * 0.55 + Double(profile.energySecurity) * 0.2)))
        return (balance, debt, unemp, fiscalSpace)
    }

    private static let factRecords: [NativeFactRecord] = [
        NativeFactRecord(countryCodes: ["GLOBAL"], detail: "The opening economy is still absorbing the 2008-2009 financial shock, with fiscal stimulus unwinding unevenly.", id: "GLOBAL_2010_POST_CRISIS_RECOVERY", startDate: "2010-01-01", tags: ["budget", "growth", "market", "fiscal"], title: "Post-crisis recovery"),
        NativeFactRecord(countryCodes: ["GLOBAL"], detail: "Energy import exposure matters for inflation, trade balance, and public confidence in infrastructure plans.", id: "GLOBAL_2010_ENERGY_EXPOSURE", startDate: "2010-01-01", tags: ["energy", "infrastructure", "inflation"], title: "Energy exposure"),
        NativeFactRecord(countryCodes: ["GLOBAL"], detail: "Public security capacity affects institutional trust, budget strain, service delivery, and the chance that local unrest becomes territorial control.", id: "GLOBAL_2010_PUBLIC_SECURITY_CAPACITY", startDate: "2010-01-01", tags: ["security", "public order", "insurgency", "rebel", "stability"], title: "Public security capacity"),
        NativeFactRecord(countryCodes: ["GLOBAL"], detail: "Border pressure and unresolved occupations can damage trade corridors even when no capital region changes hands.", id: "GLOBAL_2010_BORDER_PRESSURE", startDate: "2010-01-01", tags: ["border", "occupation", "conventional", "corridor", "trade"], title: "Border pressure"),
        NativeFactRecord(countryCodes: ["USA"], detail: "The United States starts with high deficits, high unemployment, and exceptional reserve-currency financing capacity.", id: "USA_2010_DEFICIT_RECOVERY", startDate: "2010-01-01", tags: ["budget", "debt", "employment"], title: "US deficit recovery"),
        NativeFactRecord(countryCodes: ["CHN"], detail: "China enters 2010 with strong growth, high investment, trade surplus, and rising inflation watchpoints.", id: "CHN_2010_STIMULUS_GROWTH", startDate: "2010-01-01", tags: ["growth", "trade", "inflation"], title: "China stimulus growth"),
        NativeFactRecord(countryCodes: ["BRA"], detail: "Brazil starts with strong growth, commodity leverage, manageable debt, and inflation pressure from demand.", id: "BRA_2010_COMMODITY_EXPANSION", startDate: "2010-01-01", tags: ["commodity", "energy", "budget", "growth"], title: "Brazil commodity expansion"),
        NativeFactRecord(countryCodes: ["DEU", "FRA", "GBR"], detail: "European economies face Eurozone debt stress, bank repair, and tighter fiscal politics.", id: "EUROPE_2010_DEBT_STRESS", startDate: "2010-01-01", tags: ["budget", "debt", "market"], title: "European debt stress"),
        NativeFactRecord(countryCodes: ["JPN"], detail: "Japan starts with deflation pressure, heavy public debt, advanced industry, and high energy import dependence.", id: "JPN_2010_DEFLATION_DEBT", startDate: "2010-01-01", tags: ["debt", "energy", "industry"], title: "Japan deflation and debt"),
        NativeFactRecord(countryCodes: ["IND"], detail: "India starts with fast growth, infrastructure bottlenecks, inflation pressure, and rising services capacity.", id: "IND_2010_GROWTH_INFLATION", startDate: "2010-01-01", tags: ["growth", "inflation", "infrastructure"], title: "India growth and inflation"),
        NativeFactRecord(countryCodes: ["RUS", "SOV"], detail: "The GKChP State Emergency Committee maintained union integrity, halting market shock therapy in favor of cybernetic Gosplan optimization.", id: "SOVIET_1991_GKCHP_COUP", startDate: "1991-08-19", tags: ["soviet", "planning", "security", "bipolar"], title: "GKChP Union Integrity"),
        NativeFactRecord(countryCodes: ["GBR", "FRA"], detail: "Imperial standoff at Fashoda established divided colonial sovereignty along the Upper Nile basin under strict naval parity.", id: "FASHODA_1898_NILE_CONFRONTATION", startDate: "1898-09-18", tags: ["fashoda", "colonial", "naval", "sovereignty"], title: "Fashoda Sovereign Standoff"),
        NativeFactRecord(countryCodes: ["GLOBAL"], detail: "Global aquifer depletion has forced militarized resource checkpoints along trans-border agricultural trade corridors.", id: "RESOURCE_2035_AQUIFER_DEPLETION", startDate: "2035-03-01", tags: ["resource", "water", "logistics", "checkpoint"], title: "Aquifer Depletion Crisis"),
        NativeFactRecord(countryCodes: ["GLOBAL"], detail: "Autonomous cybernetic networks and high-frequency trading protocol bridges enforce automated market clearing.", id: "PAX_2055_CYBERNETIC_PLANNING", startDate: "2055-01-01", tags: ["cyber", "automation", "grid", "dao"], title: "Algorithmic Infrastructure"),
        NativeFactRecord(countryCodes: ["GLOBAL"], detail: "Bioregional ecological assemblies have instituted strict biocapacity accounting and shared microgrid cooperatives.", id: "SOLARPUNK_2060_BIOCAPACITY_PACT", startDate: "2060-01-01", tags: ["ecology", "climate", "bioregion", "solarpunk"], title: "Bioregional Ecological Assembly")
    ]

    private static let consequenceRules: [NativeConsequenceRule] = [
        NativeConsequenceRule(budgetBalanceDelta: -0.18, debtDelta: 0.28, description: "Fiscal buffers reduce short-run risk but widen the deficit until revenue or cuts offset the commitment.", fiscalSpaceDelta: 3, growthDelta: 0.04, id: "fiscal-buffer", inflationDelta: 0.02, keywords: ["buffer", "reserve", "bond", "fiscal"], summary: "Budget buffer: safer services, weaker near-term surplus.", tradeBalanceDelta: 0.00, track: .economicResilience),
        NativeConsequenceRule(budgetBalanceDelta: -0.25, debtDelta: 0.32, description: "Infrastructure spending raises capacity and growth, with near-term deficit pressure and modest import leakage.", fiscalSpaceDelta: 4, growthDelta: 0.16, id: "infrastructure-resilience", inflationDelta: 0.04, keywords: ["grid", "energy", "infrastructure", "transport", "port", "rail"], summary: "Infrastructure: higher growth capacity with upfront fiscal cost.", tradeBalanceDelta: -0.04, track: .economicResilience),
        NativeConsequenceRule(budgetBalanceDelta: -0.08, debtDelta: 0.08, description: "Administrative delivery improves confidence without a large fiscal impulse.", fiscalSpaceDelta: 2, growthDelta: 0.05, id: "service-delivery", inflationDelta: -0.01, keywords: ["service", "education", "audit", "agency", "administrative"], summary: "Service delivery: stability and confidence gains at low cost.", tradeBalanceDelta: 0.00, track: .internalStability),
        NativeConsequenceRule(budgetBalanceDelta: 0.04, debtDelta: -0.05, description: "Trade facilitation can improve receipts and market confidence if logistics capacity keeps up.", fiscalSpaceDelta: 3, growthDelta: 0.10, id: "trade-diplomacy", inflationDelta: -0.02, keywords: ["trade", "customs", "export", "corridor", "diplomacy", "agreement"], summary: "Trade diplomacy: stronger external balance and confidence.", tradeBalanceDelta: 0.16, track: .diplomaticLeverage),
        NativeConsequenceRule(budgetBalanceDelta: 0.02, debtDelta: -0.02, description: "Credible market signaling improves financing conditions but has limited direct real-economy impact.", fiscalSpaceDelta: 2, growthDelta: 0.04, id: "market-confidence", inflationDelta: -0.01, keywords: ["market", "confidence", "transparency", "publish"], summary: "Market confidence: cheaper financing and marginal growth support.", tradeBalanceDelta: 0.03, track: .marketConfidence),
        NativeConsequenceRule(budgetBalanceDelta: -0.12, debtDelta: 0.16, description: "External shocks stress public finances and trade while forcing near-term mitigation.", fiscalSpaceDelta: -4, growthDelta: -0.12, id: "external-shock", inflationDelta: 0.10, keywords: ["shock", "volatility", "disruption", "price"], summary: "External shock: weaker growth and fiscal pressure.", tradeBalanceDelta: -0.10, track: .worldTension),
        NativeConsequenceRule(budgetBalanceDelta: -0.05, debtDelta: 0.06, description: "Default civic programs create modest fiscal cost and modest delivery upside.", fiscalSpaceDelta: 1, growthDelta: 0.03, id: "default-civic", inflationDelta: 0.00, keywords: [], summary: "Civic action: small cost, small institutional gain.", tradeBalanceDelta: 0.00, track: .internalStability),
        NativeConsequenceRule(budgetBalanceDelta: -0.14, debtDelta: 0.18, description: "Public security programs reduce insurgency pressure but require sustained local legitimacy and budget room.", fiscalSpaceDelta: -1, growthDelta: 0.02, id: "public-security", inflationDelta: 0.01, keywords: ["security", "public safety", "public order", "policing", "seguranca", "segurança", "stabilization"], summary: "Public security: lower rebel pressure with budget cost.", tradeBalanceDelta: 0.00, track: .internalStability),
        NativeConsequenceRule(budgetBalanceDelta: -0.18, debtDelta: 0.22, description: "Insurgency containment protects service corridors but drags growth when local control remains contested.", fiscalSpaceDelta: -2, growthDelta: -0.03, id: "insurgency-containment", inflationDelta: 0.03, keywords: ["insurgency", "guerrilla", "rebel", "occupation", "border"], summary: "Insurgency containment: stabilizes control while slowing delivery.", tradeBalanceDelta: -0.02, track: .internalStability),
        NativeConsequenceRule(budgetBalanceDelta: -0.04, debtDelta: 0.08, description: "Macro demand remains fragile and can drift against the player if no credible fiscal path exists.", fiscalSpaceDelta: -1, growthDelta: -0.02, id: "macro-demand", inflationDelta: 0.03, keywords: [], summary: "Macro demand: fragile recovery pressure.", tradeBalanceDelta: -0.02, track: .economicResilience),
        NativeConsequenceRule(budgetBalanceDelta: -0.10, debtDelta: 0.12, description: "Recurring commitments can slowly erode budget space even without a headline shock.", fiscalSpaceDelta: -2, growthDelta: 0.00, id: "fiscal-drift", inflationDelta: 0.01, keywords: [], summary: "Fiscal drift: budget space narrows.", tradeBalanceDelta: 0.00, track: .economicResilience)
    ]

    private static let rulesByID = Dictionary(uniqueKeysWithValues: consequenceRules.map { ($0.id, $0) })

    /// **Hex Lever Decoder Mechanic**:
    /// Parses the optional 8-character hex code generated by the AI model.
    /// Nibbles 1-6 apply direct economic deltas (growth, budget, debt, inflation, trade, fiscal space).
    /// Nibbles 7-8 apply public security penalties and tactical map nudges (invasions, occupations).
    /// This allows the model to nudge deterministic state boundaries without breaking strict typing.
    static func decodeHexLever(_ hex: String) -> NativeHexLever? {
        var clean = hex.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if clean.hasPrefix("0x") {
            clean = String(clean.dropFirst(2))
        }
        guard clean.count == 6 || clean.count == 8 else { return nil }
        let chars = Array(clean)

        func decodeNibble(_ char: Character) -> Int? {
            guard let val = char.hexDigitValue else { return nil }
            return val >= 8 ? val - 16 : val
        }

        guard let g = decodeNibble(chars[0]),
              let b = decodeNibble(chars[1]),
              let d = decodeNibble(chars[2]),
              let i = decodeNibble(chars[3]),
              let t = decodeNibble(chars[4]),
              let f = decodeNibble(chars[5])
        else {
            return nil
        }

        var securityDelta = 0.0
        var rebelDelta = 0.0
        var invasionNudge = 0

        if chars.count == 8 {
            if let s = decodeNibble(chars[6]) {
                securityDelta = Double(s) * 2.5
                rebelDelta = Double(-s) * 1.5
            }
            if let v = decodeNibble(chars[7]) {
                invasionNudge = v
            }
        }

        return NativeHexLever(
            growthDelta: Double(g) * 0.1,
            budgetDelta: Double(b) * 0.05,
            debtDelta: Double(d) * 0.2,
            inflationDelta: Double(i) * 0.05,
            tradeDelta: Double(t) * 0.05,
            fiscalSpaceDelta: f,
            securityDelta: securityDelta,
            rebelDelta: rebelDelta,
            invasionNudge: invasionNudge
        )
    }

    static func conflictNudgeLabel(for value: Int) -> String {
        switch value {
        case 1:
            "conventional border advance"
        case 2:
            "guerrilla control"
        case 3:
            "nuclear fallout"
        case 4:
            "domestic stabilization"
        case 5:
            "contested border"
        case 6:
            "public-security recovery"
        case 7:
            "conquest occupation"
        case -1:
            "de-escalation"
        default:
            "no map nudge"
        }
    }

    private static func securityNudge(for value: Int) -> Double {
        switch value {
        case 1:
            -6
        case 2:
            -14
        case 3:
            -35
        case 4:
            10
        case 5:
            -4
        case 6:
            16
        case 7:
            -10
        case -1:
            8
        default:
            0
        }
    }

    private static func rebelNudge(for value: Int) -> Double {
        switch value {
        case 2:
            22
        case 3:
            12
        case 4, 6, -1:
            -16
        case 5:
            4
        default:
            0
        }
    }

    static func clampDouble(_ value: Double, _ lower: Double, _ upper: Double) -> Double {
        min(upper, max(lower, value))
    }
}

struct SimpleRNG {
    private var state: UInt64

    init(seedString: String) {
        var hash: UInt64 = 14_695_981_039_346_656_037
        for char in seedString.utf8 {
            hash ^= UInt64(char)
            hash = hash.addingReportingOverflow(hash &* 1_099_511_628_211).0
        }
        state = hash
    }

    mutating func nextDouble() -> Double {
        state = state.addingReportingOverflow(0x9E37_79B9_7F4A_7C15).0
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return Double(z ^ (z >> 31)) / Double(UInt64.max)
    }
}
