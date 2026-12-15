import Foundation

extension NativeStrategyContextDatabase {
    // MARK: - Autonomous AI Country State Logic

    static func initialAICountryStates(for scenarioID: String) -> [String: NativeAICountryState] {
        var states: [String: NativeAICountryState] = [:]

        let strategicCodes = defaultStrategicCountryCodes.filter { $0 != "GLOBAL" }

        for code in strategicCodes {
            var doctrine = NativeAIDoctrine.isolationist
            var budgetPriority = NativeAIBudgetPriority.stability
            var multiTurnAgenda = "Focus on domestic administrative and service consolidation."
            var relationships: [String: Int] = [:]

            // Default baseline relationships (most are neutral)
            for otherCode in strategicCodes where otherCode != code {
                relationships[otherCode] = 0
            }

            if scenarioID == "default" || scenarioID == "" {
                // Historically-informed starting states for the 2010 Modern Day scenario
                switch code {
                case "USA":
                    doctrine = .collaborative
                    budgetPriority = .diplomacy
                    multiTurnAgenda = "Strengthen regional alliances and coordinate global trade corridors."
                    relationships["GBR"] = 70
                    relationships["DEU"] = 60
                    relationships["FRA"] = 60
                    relationships["JPN"] = 65
                    relationships["AUS"] = 60
                    relationships["BRA"] = 20
                    relationships["CHN"] = -25
                    relationships["RUS"] = -30
                case "CHN":
                    doctrine = .mercantile
                    budgetPriority = .growth
                    multiTurnAgenda = "Expand export corridors and secure industrial resources."
                    relationships["RUS"] = 40
                    relationships["USA"] = -25
                    relationships["JPN"] = -30
                case "RUS":
                    doctrine = .defensive
                    budgetPriority = .military
                    multiTurnAgenda = "Reinforce security boundaries and modernize logistics capabilities."
                    relationships["CHN"] = 40
                    relationships["USA"] = -30
                    relationships["GBR"] = -25
                    relationships["DEU"] = -15
                    relationships["FRA"] = -15
                case "DEU":
                    doctrine = .mercantile
                    budgetPriority = .growth
                    multiTurnAgenda = "Optimize industrial export grids and maintain fiscal stability."
                    relationships["USA"] = 60
                    relationships["FRA"] = 70
                    relationships["GBR"] = 50
                    relationships["RUS"] = -15
                case "FRA":
                    doctrine = .collaborative
                    budgetPriority = .diplomacy
                    multiTurnAgenda = "Lead European integration and support multilateral agreements."
                    relationships["USA"] = 60
                    relationships["DEU"] = 70
                    relationships["GBR"] = 55
                    relationships["RUS"] = -15
                case "GBR":
                    doctrine = .defensive
                    budgetPriority = .stability
                    multiTurnAgenda = "Recover trade corridors and manage post-recession administrative costs."
                    relationships["USA"] = 70
                    relationships["DEU"] = 50
                    relationships["FRA"] = 55
                    relationships["RUS"] = -25
                case "JPN":
                    doctrine = .defensive
                    budgetPriority = .stability
                    multiTurnAgenda = "Mitigate industrial deflation and reinforce Pacific maritime corridors."
                    relationships["USA"] = 65
                    relationships["CHN"] = -30
                    relationships["KOR"] = -10
                case "BRA":
                    doctrine = .collaborative
                    budgetPriority = .growth
                    multiTurnAgenda = "Develop commodity trade routes and South American infrastructure corridors."
                    relationships["USA"] = 20
                case "AUS":
                    doctrine = .collaborative
                    budgetPriority = .diplomacy
                    multiTurnAgenda = "Secure Asia-Pacific trade agreements and resource partnerships."
                    relationships["USA"] = 60
                    relationships["CHN"] = -15
                default:
                    break
                }
            } else if scenarioID == "soviet-triumph" {
                // Alternate History: Bipolar Cold War containment
                switch code {
                case "USA":
                    doctrine = .defensive
                    budgetPriority = .military
                    multiTurnAgenda = "Contain collectivized command networks and secure trade routes."
                    relationships["RUS"] = -80
                    relationships["CHN"] = -40
                case "RUS": // Stand-in for USSR
                    doctrine = .expansionist
                    budgetPriority = .military
                    multiTurnAgenda = "Integrate command industrial grids and support socialist alignment."
                    relationships["USA"] = -80
                    relationships["CHN"] = 50
                case "CHN":
                    doctrine = .expansionist
                    budgetPriority = .growth
                    multiTurnAgenda = "Expand command economy and strengthen alliance networks."
                    relationships["RUS"] = 50
                    relationships["USA"] = -40
                default:
                    break
                }
            } else if scenarioID == "fragmented-markets" {
                // Blocs, trade friction
                switch code {
                case "USA":
                    doctrine = .defensive
                    budgetPriority = .diplomacy
                    multiTurnAgenda = "Defend core sovereign trade networks from regional fragmentation."
                    relationships["CHN"] = -50
                case "CHN":
                    doctrine = .mercantile
                    budgetPriority = .growth
                    multiTurnAgenda = "Leverage trade access and secure local resource corridors."
                    relationships["USA"] = -50
                default:
                    relationships["USA"] = -10
                    relationships["CHN"] = -10
                }
            }

            states[code] = NativeAICountryState(
                countryCode: code,
                doctrine: doctrine,
                budgetPriority: budgetPriority,
                relationshipScores: relationships,
                multiTurnAgenda: multiTurnAgenda,
                agendaProgress: 0
            )
        }

        return states
    }

    /// **AI Drift & Diplomacy Mechanic**:
    /// Simulates non-player actors based on their budget priority and relationships.
    /// Over time:
    /// 1. Player budget sliders dynamically alter macro economics and security.
    /// 2. Active treaties slowly build up relationship drift and grant passive economic buffs.
    /// 3. High global tension or low relationship scores push AI into arms races and conflict.
    /// 4. Autonomous completion of AI agendas causes stability/economic effects to the player.
    static func simulateAIDrift(state: inout NativeCampaignState, months: Int) {
        let strategicCodes = defaultStrategicCountryCodes.filter { $0 != "GLOBAL" }

        // 1. Apply player budget allocation slider effects
        if var pLedger = state.economicLedgers[state.country.code] {
            let mil = state.budgetMilitarySlider
            let ser = state.budgetServicesSlider
            let dip = state.budgetDiplomacySlider

            var milGrowthDelta = 0.0
            var milDebtDelta = 0.0
            var milSecurityDelta = 0.0
            var milRebelDelta = 0.0

            var serStabilityDelta = 0
            var serUnemploymentDelta = 0.0
            var serGrowthDelta = 0.0
            var serBudgetDelta = 0.0

            var dipTradeDelta = 0.0

            if mil > 0.40 {
                milSecurityDelta = 1.5 * Double(months)
                milRebelDelta = -1.0 * Double(months)
                milDebtDelta = 0.5 * Double(months)
                milGrowthDelta = -0.2 * Double(months)

                let recruitmentFactor = (mil - 0.40) * 10.0 * Double(months)
                state.militaryUnits["infantry", default: 0] += Int(recruitmentFactor * 1.5)
                state.militaryUnits["armor", default: 0] += Int(recruitmentFactor * 0.8)
                state.militaryUnits["air", default: 0] += Int(recruitmentFactor * 0.4)
                state.militaryUnits["naval", default: 0] += Int(recruitmentFactor * 0.2)
            } else if mil < 0.20 {
                milSecurityDelta = -2.0 * Double(months)
                milRebelDelta = 1.5 * Double(months)

                let attritionFactor = (0.20 - mil) * 5.0 * Double(months)
                state.militaryUnits["infantry", default: 0] = max(5, state.militaryUnits["infantry", default: 0] - Int(attritionFactor * 1.5))
                state.militaryUnits["armor", default: 0] = max(2, state.militaryUnits["armor", default: 0] - Int(attritionFactor * 0.8))
                state.militaryUnits["air", default: 0] = max(1, state.militaryUnits["air", default: 0] - Int(attritionFactor * 0.4))
                state.militaryUnits["naval", default: 0] = max(0, state.militaryUnits["naval", default: 0] - Int(attritionFactor * 0.2))
            }

            if ser > 0.40 {
                serStabilityDelta = 1 * months
                serUnemploymentDelta = -0.2 * Double(months)
                serGrowthDelta = 0.2 * Double(months)
                serBudgetDelta = -0.4 * Double(months)
            } else if ser < 0.20 {
                serStabilityDelta = -2 * months
                serUnemploymentDelta = 0.3 * Double(months)
            }

            if dip > 0.40 {
                dipTradeDelta = 0.3 * Double(months)
            }

            let resBudgetDelta = state.budgetResearchSlider > 0.25
                ? -(state.budgetResearchSlider - 0.25) * 0.4 * Double(months)
                : 0.0

            let playerHomeRegionID = GeopoliticalMapData.regions(forCountryCode: state.country.code).first { $0.countryCode != "WATER" }?.id ?? state.country.code
            state.mapArmies = NativeArmySnapshot.synchronizingArmies(
                state.mapArmies,
                with: state.militaryUnits,
                countryCode: state.country.code,
                homeRegionID: playerHomeRegionID
            )

            pLedger.securityIndex = clampDouble(pLedger.securityIndex + milSecurityDelta, 0, 100)
            pLedger.rebelControlPercent = clampDouble(pLedger.rebelControlPercent + milRebelDelta, 0, 100)
            pLedger.publicDebtPercentGDP = clampDouble(pLedger.publicDebtPercentGDP + milDebtDelta, 1, 260)

            // **Tech Tree (#7)**: the active research era grants a per-turn
            // real-growth bonus (digital +0.5%, aiAge +1%, biotech +1.5%,
            // cleanEnergy +2%, scaled by elapsed months).
            let era = state.techEraTyped
            let techGrowthDelta = era.growthBonus * Double(months)

            // **Military Units (#8)**: standing-army maintenance. Each unit
            // costs 0.01% growth per turn, annualized by elapsed months so it
            // composes consistently with the GDP compounding line in `apply`.
            let totalUnits = state.militaryUnits.values.reduce(0, +)
            let maintenanceGrowthDelta = -Double(totalUnits) * 0.01 * Double(months)

            pLedger.realGrowthPercent = clampDouble(pLedger.realGrowthPercent + milGrowthDelta + serGrowthDelta + techGrowthDelta + maintenanceGrowthDelta, -12, 16)

            pLedger.unemploymentPercent = clampDouble(pLedger.unemploymentPercent + serUnemploymentDelta, 1, 35)
            pLedger.budgetBalancePercentGDP = clampDouble(pLedger.budgetBalancePercentGDP + serBudgetDelta + resBudgetDelta, -12, 12)
            pLedger.tradeBalancePercentGDP = clampDouble(pLedger.tradeBalancePercentGDP + dipTradeDelta, -20, 20)

            if milGrowthDelta != 0 || serGrowthDelta != 0 || serBudgetDelta != 0 || resBudgetDelta != 0 || dipTradeDelta != 0 || techGrowthDelta != 0 || maintenanceGrowthDelta != 0 {
                let sliderEntry = NativeEconomicLedgerEntry(
                    budgetBalanceDelta: serBudgetDelta + resBudgetDelta,
                    debtDelta: milDebtDelta,
                    eventID: "budget-slider-\(state.round)",
                    fiscalSpaceDelta: 0,
                    growthDelta: milGrowthDelta + serGrowthDelta + techGrowthDelta + maintenanceGrowthDelta,
                    id: "ledger-entry-slider-\(state.country.code.lowercased())-\(state.gameDate)",
                    inflationDelta: 0.0,
                    ruleID: "budget-allocation",
                    summary: "Adjustments from budget sliders, \(era.displayName) research bonus, and military upkeep",
                    tradeBalanceDelta: dipTradeDelta,
                    turnDate: state.gameDate,
                    securityDelta: milSecurityDelta,
                    rebelDelta: milRebelDelta
                )
                pLedger.entries.insert(sliderEntry, at: 0)
            }

            state.economicLedgers[state.country.code] = pLedger

            // **Tech Tree (#7)**: accumulate research points from the research
            // budget slider and advance the era when the threshold is met.
            let researchYearFraction = Double(months) / 12.0
            let researchGain = Int((state.budgetResearchSlider * 100.0 * researchYearFraction).rounded())
            if researchGain > 0 {
                state.researchPoints += researchGain
            }
            if let nextEra = era.next, state.researchPoints >= era.researchThreshold {
                state.researchPoints = 0
                state.techEraTyped = nextEra
                let eraEvent = NativeCampaignEvent(
                    date: state.gameDate,
                    description: "Our research programs crossed the \(era.researchThreshold)-point threshold, ushering the nation into the \(nextEra.displayName) era. Real-growth outlook improves by \(String(format: "%+.1f", nextEra.growthBonus))%/turn.",
                    id: "tech-era-advance-\(nextEra.rawValue)-\(state.gameDate)",
                    importance: .major,
                    kind: .economy,
                    linkedActionIDs: [],
                    notable: true,
                    playerRelated: true,
                    strategicEffects: [
                        NativeStrategicEffect(
                            date: state.gameDate,
                            eventId: "tech-era-advance-\(nextEra.rawValue)-\(state.gameDate)",
                            id: "tech-era-effect-\(nextEra.rawValue)-\(state.gameDate)",
                            magnitude: 1,
                            summary: "\(nextEra.displayName) era unlocked: +\(String(format: "%.1f", nextEra.growthBonus))%/turn growth.",
                            target: state.country.code,
                            track: .economicResilience
                        )
                    ],
                    title: "TECH ADVANCE: \(nextEra.displayName) Era"
                )
                state.timeline.insert(eraEvent, at: 0)
            }

            if serStabilityDelta != 0 {
                state.stability = max(0, min(100, state.stability + serStabilityDelta))
            }
        }

        // 1.5. Process accepted treaties (relationship drift & ongoing effects)
        // Only player-facing treaties (targetCode == nil) get the ongoing
        // player+partner ledger buffs here. Autonomous AI-to-AI treaties get
        // their one-shot ledger effect in simulateRivalGeopolitics and must NOT
        // be double-counted as if they were player treaties.
        let acceptedOffers = state.activeOffers.filter { $0.status == .accepted && $0.isPlayerFacing }
        let acceptedTreatyPartnerCodes = Set(acceptedOffers.map(\.proposerCode))
        for offer in acceptedOffers {
            let partnerCode = offer.proposerCode

            // Partner relationship boost towards player
            if var partnerState = state.aiCountryStates[partnerCode] {
                let currentRel = partnerState.relationshipScores[state.country.code] ?? 0
                let boost = (offer.type == .militaryAlliance ? 2.0 : 1.0) * Double(months)
                partnerState.relationshipScores[state.country.code] = max(-100, min(100, currentRel + Int(boost.rounded())))
                state.aiCountryStates[partnerCode] = partnerState
            }

            // Ongoing ledger adjustments for player and partner
            let countriesToModify = [state.country.code, partnerCode]
            for cCode in countriesToModify {
                if var ledger = state.economicLedgers[cCode] {
                    var growthDelta = 0.0
                    var secDelta = 0.0
                    var tradeDelta = 0.0

                    if offer.type == .militaryAlliance {
                        growthDelta = -0.05 * Double(months)
                        secDelta = 0.5 * Double(months)
                    } else if offer.type == .tradeAgreement {
                        growthDelta = 0.1 * Double(months)
                        tradeDelta = 0.2 * Double(months)
                    } else if offer.type == .nonAggressionPact {
                        secDelta = 0.2 * Double(months)
                    }

                    ledger.realGrowthPercent = clampDouble(ledger.realGrowthPercent + growthDelta, -12.0, 16.0)
                    ledger.securityIndex = clampDouble(ledger.securityIndex + secDelta, 0.0, 100.0)
                    ledger.tradeBalancePercentGDP = clampDouble(ledger.tradeBalancePercentGDP + tradeDelta, -20.0, 20.0)
                    state.economicLedgers[cCode] = ledger
                }
            }

            // Alliance Bloc Politics: proposer's rivals decay relations with player, and player's rivals decay with proposer
            if offer.type == .militaryAlliance {
                if let partnerState = state.aiCountryStates[partnerCode] {
                    for (otherCode, score) in partnerState.relationshipScores {
                        if score < -30, var rivalState = state.aiCountryStates[otherCode] {
                            let curRel = rivalState.relationshipScores[state.country.code] ?? 0
                            rivalState.relationshipScores[state.country.code] = max(-100, curRel - Int(1.0 * Double(months)))
                            state.aiCountryStates[otherCode] = rivalState
                        }
                    }
                }

                for code in strategicCodes {
                    if code == state.country.code {
                        continue
                    }
                    if let aiState = state.aiCountryStates[code], let playerRel = aiState.relationshipScores[state.country.code], playerRel < -30, var aiStateMut = state.aiCountryStates[code] {
                        let curRel = aiStateMut.relationshipScores[partnerCode] ?? 0
                        aiStateMut.relationshipScores[partnerCode] = max(-100, curRel - Int(1.0 * Double(months)))
                        state.aiCountryStates[code] = aiStateMut
                    }
                }
            }
        }

        // 2. Simulate AI countries
        for code in strategicCodes {
            if code == state.country.code {
                continue
            }
            guard var aiState = state.aiCountryStates[code] else { continue }

            // React to high world tension (>60)
            if state.worldTension > 60 && aiState.budgetPriority != .military {
                var tensionRng = SimpleRNG(seedString: "tension-shift-\(state.scenarioID)-\(state.round)-\(code)")
                let shiftChance = state.budgetMilitarySlider > 0.40 ? 0.40 : 0.20
                if tensionRng.nextDouble() < shiftChance {
                    aiState.doctrine = tensionRng.nextDouble() < 0.5 ? .defensive : .expansionist
                    aiState.budgetPriority = .military
                    aiState.multiTurnAgenda = "High global friction triggers defense consolidation and emergency military preparedness."
                    aiState.agendaProgress = 0
                }
            }

            // React to player tech era advancement (anxiety/doctrine shift)
            let playerEra = state.techEraTyped
            let techRelations = aiState.relationshipScores[state.country.code] ?? 0
            if (playerEra == .aiAge || playerEra == .cleanEnergy) && techRelations < 0 && aiState.doctrine != .defensive && aiState.doctrine != .expansionist {
                var rng = SimpleRNG(seedString: "tech-shift-\(state.scenarioID)-\(state.round)-\(code)")
                if rng.nextDouble() < 0.35 {
                    aiState.doctrine = .defensive
                    aiState.multiTurnAgenda = "Anxious about competitor technological leaps, consolidating defensive security postures."
                    aiState.agendaProgress = 0
                }
            }

            // Advance agenda progress
            aiState.agendaProgress = min(100, aiState.agendaProgress + (months * 4))
            if aiState.agendaProgress >= 100 {
                aiState.agendaProgress = 0
                let oldAgenda = aiState.multiTurnAgenda
                switch aiState.doctrine {
                case .mercantile:
                    aiState.multiTurnAgenda = "Pursuing export route optimization and trade corridor integration."
                case .expansionist:
                    aiState.multiTurnAgenda = "Securing contested borders and projecting regional stabilization corridors."
                case .isolationist:
                    aiState.multiTurnAgenda = "Strengthening domestic service capacity and fiscal space."
                case .defensive:
                    aiState.multiTurnAgenda = "Consolidating security index levels and regional logistics preparedness."
                case .collaborative:
                    aiState.multiTurnAgenda = "Engaging neighbors in collaborative trade and security accords."
                }

                // AI agenda completion consequences on player
                let relations = aiState.relationshipScores[state.country.code] ?? 0
                var consequenceDetail = ""
                var stabilityDelta = 0
                var growthDelta = 0.0
                var tradeDelta = 0.0
                var rebelDelta = 0.0
                var securityDelta = 0.0

                if relations < -30 {
                    switch aiState.doctrine {
                    case .mercantile:
                        tradeDelta = -1.5
                        growthDelta = -0.5
                        consequenceDetail = "decreased our trade balance by 1.5% and slowed growth by 0.5%."
                    case .expansionist:
                        rebelDelta = 3.0
                        stabilityDelta = -5
                        consequenceDetail = "fueled regional instability, increasing rebel presence by 3.0% and reducing stability by 5."
                    case .isolationist:
                        growthDelta = -0.4
                        consequenceDetail = "withdrew from bilateral talks, shaving 0.4% off our growth."
                    case .defensive:
                        stabilityDelta = -3
                        securityDelta = -2.0
                        consequenceDetail = "completed regional militarization, lowering our stability by 3 and security index by 2.0."
                    case .collaborative:
                        stabilityDelta = -2
                        consequenceDetail = "excluded us from regional agreements, reducing stability by 2."
                    }
                } else if relations > 30 {
                    switch aiState.doctrine {
                    case .mercantile:
                        tradeDelta = 1.2
                        growthDelta = 0.3
                        consequenceDetail = "boosted our trade relations, increasing trade balance by 1.2% and growth by 0.3%."
                    case .expansionist:
                        rebelDelta = -2.0
                        securityDelta = 2.0
                        consequenceDetail = "helped suppress regional border insurgencies, reducing rebel control by 2.0% and improving security."
                    case .isolationist:
                        growthDelta = 0.2
                        consequenceDetail = "stabilized regional supply lines, boosting our growth by 0.2%."
                    case .defensive:
                        securityDelta = 4.0
                        consequenceDetail = "shared strategic defense intelligence, raising our security index by 4.0."
                    case .collaborative:
                        stabilityDelta = 4
                        growthDelta = 0.2
                        consequenceDetail = "signed a bilateral security and trade pact, increasing stability by 4 and growth by 0.2%."
                    }
                } else {
                    consequenceDetail = "with no direct impact on our nation due to neutral relations."
                }

                if relations < -30 || relations > 30 {
                    if var pLedger = state.economicLedgers[state.country.code] {
                        pLedger.realGrowthPercent = clampDouble(pLedger.realGrowthPercent + growthDelta, -12, 16)
                        pLedger.tradeBalancePercentGDP = clampDouble(pLedger.tradeBalancePercentGDP + tradeDelta, -20, 20)
                        pLedger.rebelControlPercent = clampDouble(pLedger.rebelControlPercent + rebelDelta, 0, 100)
                        pLedger.securityIndex = clampDouble(pLedger.securityIndex + securityDelta, 0, 100)

                        let agendaEntry = NativeEconomicLedgerEntry(
                            budgetBalanceDelta: 0.0,
                            debtDelta: 0.0,
                            eventID: "agenda-\(code.lowercased())-\(state.round)",
                            fiscalSpaceDelta: 0,
                            growthDelta: growthDelta,
                            id: "ledger-entry-agenda-\(code.lowercased())-\(state.gameDate)",
                            inflationDelta: 0.0,
                            ruleID: "agenda-completion",
                            summary: "\(code) completed agenda: \(oldAgenda)",
                            tradeBalanceDelta: tradeDelta,
                            turnDate: state.gameDate,
                            securityDelta: securityDelta,
                            rebelDelta: rebelDelta
                        )
                        pLedger.entries.insert(agendaEntry, at: 0)
                        state.economicLedgers[state.country.code] = pLedger
                    }
                    if stabilityDelta != 0 {
                        state.stability = max(0, min(100, state.stability + stabilityDelta))
                    }
                }

                let agendaEvent = NativeCampaignEvent(
                    date: state.gameDate,
                    description: "\(code) has completed their multi-turn agenda: \"\(oldAgenda)\". Geopolitical alignment analysis: \(consequenceDetail)",
                    id: "agenda-event-\(code.lowercased())-\(state.gameDate)",
                    importance: .major,
                    kind: .world,
                    linkedActionIDs: [],
                    notable: true,
                    playerRelated: relations > 30 || relations < -30,
                    strategicEffects: stabilityDelta != 0 ? [
                        NativeStrategicEffect(
                            date: state.gameDate,
                            eventId: "agenda-event-\(code.lowercased())",
                            id: "agenda-effect-\(code.lowercased())-\(state.gameDate)",
                            magnitude: stabilityDelta,
                            summary: "Stability altered by \(code)'s completed agenda",
                            target: state.country.code,
                            track: .internalStability
                        )
                    ] : [],
                    title: "\(code) completes agenda: \(oldAgenda.prefix(32))..."
                )
                state.timeline.insert(agendaEvent, at: 0)

                // Rival victory must be earned during this campaign. A country
                // receives one bounded step only when it completes a real
                // multi-turn agenda while all active-scenario objectives are
                // currently satisfied; strong opening ledgers earn nothing.
                if aiVictoryReadiness(forCode: code, in: state) >= 100 {
                    aiState.rivalCampaignProgress = min(
                        100,
                        aiState.rivalCampaignProgress + rivalAgendaVictoryAward
                    )
                }
            }

            // Relationship drift & dynamic slider effects
            let dipSlider = state.budgetDiplomacySlider
            let milSlider = state.budgetMilitarySlider

            // Base drift (if dipSlider is low, decay is faster)
            let baseDrift = dipSlider < 0.20 ? months * 2 : months
            var updatedRelations = aiState.relationshipScores

            for (otherCode, score) in updatedRelations {
                var nextScore = Double(score)

                let tensionPolarization = state.worldTension > 80 ? 1.0 * Double(months) : 0.0

                // 1. Apply natural drift towards neutral (0)
                if score > 0 {
                    let decay = (dipSlider > 0.40 ? 0.0 : Double(baseDrift)) + tensionPolarization
                    nextScore = max(0, nextScore - decay)
                } else if score < 0 {
                    let recovery = (dipSlider > 0.40 ? Double(months * 2) : Double(baseDrift)) + tensionPolarization
                    nextScore = min(0, nextScore + recovery)
                }

                // 2. Apply active diplomacy outreach to player relations.
                // Accepted treaty partners already receive explicit treaty upkeep
                // above, so do not double-count the same budget signal here.
                if otherCode == state.country.code, dipSlider > 0.40, !acceptedTreatyPartnerCodes.contains(code) {
                    nextScore = min(100.0, nextScore + (1.0 * Double(months)))
                }

                // 3. Apply military arms buildup anxiety to player relations
                if otherCode == state.country.code, milSlider > 0.40 {
                    let isRival = score < -30
                    let penalty = isRival ? (-1.0 * Double(months)) : (-0.5 * Double(months))
                    nextScore = max(-100.0, nextScore + penalty)
                }

                updatedRelations[otherCode] = Int(nextScore.rounded())
            }
            aiState.relationshipScores = updatedRelations

            // Diplomatic offer generation
            let hasPending = state.activeOffers.contains(where: { $0.proposerCode == code && $0.status == .pending })
            let relations = aiState.relationshipScores[state.country.code] ?? 0
            if !hasPending, relations >= -20 {
                var rng = SimpleRNG(seedString: "\(state.scenarioID)-\(state.round)-\(code)")
                if rng.nextDouble() < 0.15 {
                    let type: NativeOfferType
                    let desc: String
                    let stabilityCost = 0
                    var relEffect = 10
                    var growthDelta = 0.0

                    if relations > 40 {
                        if rng.nextDouble() < 0.5 {
                            type = .militaryAlliance
                            desc = "\(code) proposes a strategic Military Alliance. Applies +5 security index, but incurs -0.2% growth maintenance."
                            relEffect = 40
                            growthDelta = -0.2
                        } else {
                            type = .tradeAgreement
                            desc = "\(code) proposes a bilateral Trade Agreement. Increases trade balance by +1.2% and GDP growth by +0.4%."
                            relEffect = 20
                            growthDelta = 0.4
                        }
                    } else if rng.nextDouble() < 0.5 {
                        type = .nonAggressionPact
                        desc = "\(code) proposes a Non-Aggression Pact. Boosts public security by +1.0 and stabilizes relations."
                        relEffect = 15
                        growthDelta = 0.0
                    } else {
                        type = .tradeAgreement
                        desc = "\(code) proposes a standard Trade Agreement. Increases trade balance by +0.8%."
                        relEffect = 10
                        growthDelta = 0.2
                    }

                    let newOffer = NativeDiplomaticOffer(
                        id: "offer-\(code.lowercased())-\(state.gameDate)",
                        proposerCode: code,
                        type: type,
                        description: desc,
                        stabilityCost: stabilityCost,
                        relationshipEffect: relEffect,
                        growthDelta: growthDelta,
                        status: .pending,
                        turnProposed: state.round
                    )
                    state.activeOffers.append(newOffer)
                }
            }

            state.aiCountryStates[code] = aiState

            // Deterministic AI ledger metrics drift
            guard var ledger = state.economicLedgers[code] else { continue }
            switch aiState.budgetPriority {
            case .growth:
                ledger.realGrowthPercent = clampDouble(ledger.realGrowthPercent + 0.15 * Double(months), -12, 16)
                ledger.publicDebtPercentGDP = clampDouble(ledger.publicDebtPercentGDP + 0.8 * Double(months), 1, 260)
                ledger.fiscalSpaceIndex = max(0, ledger.fiscalSpaceIndex - months)
            case .stability:
                ledger.securityIndex = clampDouble(ledger.securityIndex + 1.2 * Double(months), 0, 100)
                ledger.rebelControlPercent = clampDouble(ledger.rebelControlPercent - 1.5 * Double(months), 0, 100)
                ledger.budgetBalancePercentGDP = clampDouble(ledger.budgetBalancePercentGDP - 0.2 * Double(months), -12, 12)
            case .military:
                ledger.securityIndex = clampDouble(ledger.securityIndex + 2.0 * Double(months), 0, 100)
                ledger.realGrowthPercent = clampDouble(ledger.realGrowthPercent - 0.1 * Double(months), -12, 16)
                ledger.publicDebtPercentGDP = clampDouble(ledger.publicDebtPercentGDP + 1.0 * Double(months), 1, 260)
            case .diplomacy:
                ledger.fiscalSpaceIndex = min(100, ledger.fiscalSpaceIndex + months)
                ledger.tradeBalancePercentGDP = clampDouble(ledger.tradeBalancePercentGDP + 0.1 * Double(months), -20, 20)
            }
            state.economicLedgers[code] = ledger
        }

        let yearFraction = max(1.0, Double(months)) / 12.0
        // Macroeconomic and security coupling for all countries
        for code in strategicCodes {
            guard var ledger = state.economicLedgers[code] else { continue }

            // 1. Deficit-to-Debt coupling
            let deficit = -ledger.budgetBalancePercentGDP
            ledger.publicDebtPercentGDP = clampDouble(ledger.publicDebtPercentGDP + deficit * yearFraction, 1.0, 260.0)

            // 2. Debt-and-Inflation-to-Fiscal-Space coupling
            let calculatedFiscalSpace = max(0, min(100, 100 - Int(ledger.publicDebtPercentGDP * 0.4) - Int(ledger.inflationPercent * 1.0)))
            ledger.fiscalSpaceIndex = calculatedFiscalSpace

            // 3. Rebel-to-Security coupling
            if ledger.rebelControlPercent > 10.0 {
                let secDecay = -(ledger.rebelControlPercent * 0.1) * Double(months)
                ledger.securityIndex = clampDouble(ledger.securityIndex + secDecay, 0.0, 100.0)
            }

            // 4. Stability-to-Growth feedback (player only)
            if code == state.country.code {
                let playerStability = Double(state.stability)
                if playerStability > 80.0 {
                    let boost = (playerStability - 80.0) * 0.02
                    ledger.realGrowthPercent = clampDouble(ledger.realGrowthPercent + boost, -12.0, 16.0)
                } else if playerStability < 50.0 {
                    let penalty = -(50.0 - playerStability) * 0.03
                    ledger.realGrowthPercent = clampDouble(ledger.realGrowthPercent + penalty, -12.0, 16.0)
                }
            }

            state.economicLedgers[code] = ledger
        }

        // MARK: - P1-1: Adversarial AI Behavior & Victory Pursuit (#9)

        // AI invasions: military/expansionist AI countries with hostile relationships may attack rivals.
        // **AI Pursues Victory (#9)**: expansionist AI near a conquest victory
        // (>= 2 occupied rival regions) are far more aggressive and actually
        // occupy conquered territory rather than merely contesting borders.
        for code in strategicCodes {
            guard let aiState = state.aiCountryStates[code], aiState.doctrine == .expansionist || aiState.doctrine == .defensive, aiState.budgetPriority == .military else { continue }

            // Count rival regions this AI currently controls (victory signal).
            let occupiedRivals = state.regionOccupations.filter { key, val in
                guard val == code else { return false }
                let reg = GeopoliticalMapData.regionByID[key]
                return reg?.countryCode != code && reg?.countryCode != nil
            }.count
            let nearConquestVictory = occupiedRivals >= 2
            // Boost invasion aggressiveness when close to a territorial victory.
            let invasionChance = nearConquestVictory ? 35 : 15

            // Find a rival with relationship < -50
            for (targetCode, score) in aiState.relationshipScores {
                guard score < -50, strategicCodes.contains(targetCode) || targetCode == state.country.code else { continue }

                // Deterministic chance per turn to launch an invasion
                let invasionSeed = "\(state.scenarioID)-\(state.gameDate)-\(code)-invade-\(targetCode)"
                let invasionRoll = NativeGameEngine.stablePercentagePublic(seed: invasionSeed)
                guard invasionRoll < Double(invasionChance) else { continue }

                // Find a border region of the target to contest
                let targetRegions = GeopoliticalMapData.regions(forCountryCode: targetCode)
                guard let targetRegion = targetRegions.first else { continue }

                // Near-victory AI occupies; otherwise it contests the border.
                if nearConquestVictory {
                    state.regionOccupations[targetRegion.id] = code
                }
                state.regionConflicts[targetRegion.id] = NativeRegionConflictState(
                    controllerCode: code,
                    intensity: nearConquestVictory ? 4 : 3,
                    mode: nearConquestVictory ? .conventionalOccupation : .contestedBorder,
                    originalCountryCode: targetCode,
                    regionID: targetRegion.id,
                    sourceEventID: "ai-invasion-\(code)-\(targetCode)-\(state.gameDate)",
                    summary: "\(code) launched a military incursion against \(targetCode)\(nearConquestVictory ? " in a push for regional dominance." : ".")",
                    updatedAt: state.gameDate
                )

                // Relationship penalty for the invasion
                state.aiCountryStates[code]?.relationshipScores[targetCode] = max(-100, score - 5)

                // Create an event
                let invasionEvent = NativeCampaignEvent(
                    date: state.gameDate,
                    description: "\(code) launched a military incursion against \(targetCode) in the \(targetRegion.name) region. Border conflict escalating.",
                    id: "ai-invasion-\(code)-\(targetCode)-\(state.gameDate)",
                    importance: .major,
                    kind: .crisis,
                    linkedActionIDs: [],
                    notable: true,
                    playerRelated: targetCode == state.country.code,
                    strategicEffects: [],
                    title: "\(code) Invades \(targetCode)"
                )
                state.timeline.insert(invasionEvent, at: 0)
                break // One invasion per AI per turn
            }
        }

        // **AI Pursues Victory (#9) — Mercantile doctrine**: prioritize trade
        // offers and relationship building with the strongest economic partners.
        for code in strategicCodes {
            guard var aiState = state.aiCountryStates[code], aiState.doctrine == .mercantile || aiState.budgetPriority == .growth else { continue }

            // Identify this AI's top economic partners (largest GDP ledgers).
            let partnerCodes = strategicCodes.filter { $0 != code }
                .sorted { lhs, rhs in
                    let l = state.economicLedgers[lhs]?.nominalGDPTrillions ?? 0
                    let r = state.economicLedgers[rhs]?.nominalGDPTrillions ?? 0
                    return l > r
                }
                .prefix(3)

            for partnerCode in partnerCodes {
                let current = aiState.relationshipScores[partnerCode] ?? 0
                // Mercantile AI gradually warms to economic partners.
                aiState.relationshipScores[partnerCode] = max(-100, min(100, current + Int(1.0 * Double(months))))
            }

            // Mercantile AI proposes trade agreements more readily with partners.
            let hasPending = state.activeOffers.contains { $0.proposerCode == code && $0.status == .pending }
            if !hasPending {
                for partnerCode in partnerCodes {
                    guard partnerCode != state.country.code else { continue }
                    let tradeSeed = "\(state.scenarioID)-\(state.gameDate)-\(code)-trade-\(partnerCode)"
                    let tradeRoll = NativeGameEngine.stablePercentagePublic(seed: tradeSeed)
                    guard tradeRoll < 25 else { continue }
                    let tradeOffer = NativeDiplomaticOffer(
                        id: "ai-trade-\(code.lowercased())-\(partnerCode.lowercased())-\(state.gameDate)",
                        proposerCode: code,
                        type: .tradeAgreement,
                        description: "\(code) extended a trade corridor proposal to \(partnerCode) to deepen commercial ties.",
                        stabilityCost: 0,
                        relationshipEffect: 10,
                        growthDelta: 0.2,
                        status: .accepted,
                        turnProposed: state.round
                    )
                    state.activeOffers.append(tradeOffer)
                    break
                }
            }
            state.aiCountryStates[code] = aiState
        }

        // Warn once after a rival earns two of the three agenda milestones.
        // A completed rival gets the terminal event instead of a contradictory
        // same-turn "near victory" alert.
        let rivalThreatPrefix = "rival-threat-"
        let hasRivalThreatWarning = state.timeline.contains { $0.id.hasPrefix(rivalThreatPrefix) }
        let warningCandidate: (code: String, progress: Double)? = if !hasRivalThreatWarning {
            strategicCodes.compactMap { code -> (code: String, progress: Double)? in
                guard GeopoliticalMapData.canonicalCountryCode(code) !=
                    GeopoliticalMapData.canonicalCountryCode(state.country.code)
                else { return nil }
                let progress = aiVictoryProgress(forCode: code, in: state)
                guard progress >= rivalAgendaVictoryAward * 2, progress < 100 else { return nil }
                return (code, progress)
            }
            .max { lhs, rhs in
                lhs.progress == rhs.progress ? lhs.code > rhs.code : lhs.progress < rhs.progress
            }
        } else {
            nil
        }

        if let warningCandidate {
            let code = warningCandidate.code
            let progress = warningCandidate.progress
            let threatID = "rival-threat-\(code.lowercased())-\(state.gameDate)"
            let rivalName = CountryNameResolver.name(forCode: code, in: state)
            let threatEvent = NativeCampaignEvent(
                date: state.gameDate,
                description: "Intelligence analysts report \(rivalName) has earned two of the three strategic-agenda milestones required for scenario victory (≈\(Int(progress))% of the rival campaign meter). Its current trajectory could trigger a rival win unless countered.",
                id: threatID,
                importance: .severe,
                kind: .crisis,
                linkedActionIDs: [],
                notable: true,
                playerRelated: true,
                strategicEffects: [
                    NativeStrategicEffect(
                        date: state.gameDate,
                        eventId: threatID,
                        id: "\(threatID)-effect",
                        magnitude: 1,
                        summary: "\(rivalName) has earned two rival-campaign milestones while holding every active objective.",
                        target: state.country.code,
                        track: .securityAnxiety
                    )
                ],
                title: "RIVAL THREAT: \(rivalName) Near Victory"
            )
            state.timeline.insert(threatEvent, at: 0)
        }

        // Coalition formation: when worldTension > 60, allies form mutual defense pacts
        if state.worldTension > 60 {
            for code in strategicCodes {
                guard let aiState = state.aiCountryStates[code] else { continue }
                let playerScore = aiState.relationshipScores[state.country.code] ?? 0
                guard playerScore < -30 else { continue }

                // Find another AI that is friendly to this one and hostile to the player
                for (otherCode, otherScore) in aiState.relationshipScores {
                    guard otherScore > 40, let otherAI = state.aiCountryStates[otherCode] else { continue }
                    let otherPlayerScore = otherAI.relationshipScores[state.country.code] ?? 0
                    guard otherPlayerScore < -30 else { continue }

                    // Check if pact already exists
                    let pactExists = state.activeOffers.contains { offer in
                        offer.proposerCode == code && offer.type == .militaryAlliance && offer.status == .accepted
                    }
                    guard !pactExists else { continue }

                    // Deterministic 20% chance
                    let coalitionSeed = "\(state.scenarioID)-\(state.gameDate)-coalition-\(code)-\(otherCode)"
                    let coalitionRoll = NativeGameEngine.stablePercentagePublic(seed: coalitionSeed)
                    guard coalitionRoll < 20 else { continue }

                    let pactOffer = NativeDiplomaticOffer(
                        id: "coalition-\(code)-\(otherCode)-\(state.gameDate)",
                        proposerCode: code,
                        type: .militaryAlliance,
                        description: "\(code) and \(otherCode) signed a mutual defense pact against growing threats.",
                        stabilityCost: 0,
                        relationshipEffect: 10,
                        growthDelta: 0,
                        status: .accepted,
                        turnProposed: state.round
                    )
                    state.activeOffers.append(pactOffer)

                    let coalitionEvent = NativeCampaignEvent(
                        date: state.gameDate,
                        description: "COALITION: \(code) and \(otherCode) formalized a mutual defense pact amid rising global tensions. Both nations committed to collective security against perceived threats.",
                        id: "coalition-event-\(code)-\(otherCode)-\(state.gameDate)",
                        importance: .major,
                        kind: .diplomacy,
                        linkedActionIDs: [],
                        notable: true,
                        playerRelated: true,
                        strategicEffects: [],
                        title: "Defense Pact: \(code) + \(otherCode)"
                    )
                    state.timeline.insert(coalitionEvent, at: 0)
                    break
                }
            }
        }

        // Player invasion response: allies of invaded countries penalize the player
        let playerOccupations = state.regionOccupations.filter { key, val in
            let reg = GeopoliticalMapData.regionByID[key]
            return reg?.countryCode != state.country.code && val == state.country.code
        }
        for (regionID, _) in playerOccupations {
            guard let region = GeopoliticalMapData.regionByID[regionID] else { continue }
            let defenderCode = region.countryCode
            // Find allies of the defender (relationship > 50 to defender)
            for allyCode in Array(state.aiCountryStates.keys) {
                guard allyCode != state.country.code,
                      var aiState = state.aiCountryStates[allyCode]
                else { continue }
                let allyToDefender = aiState.relationshipScores[defenderCode] ?? 0
                guard allyToDefender > 50 else { continue }
                // Penalize relationship with player
                let currentScore = aiState.relationshipScores[state.country.code] ?? 0
                aiState.relationshipScores[state.country.code] = max(-100, currentScore - max(1, months * 2))
                state.aiCountryStates[allyCode] = aiState
            }
        }

        // 2.5. Process ideological alignment relationship drift
        for codeA in strategicCodes {
            if codeA == state.country.code {
                continue
            }
            guard var aiStateA = state.aiCountryStates[codeA],
                  let ledgerA = state.economicLedgers[codeA] else { continue }

            var updatedRels = aiStateA.relationshipScores
            for (codeB, currentScore) in updatedRels {
                let ledgerB = (codeB == state.country.code) ? state.economicLedger : state.economicLedgers[codeB]
                guard let lB = ledgerB else { continue }

                var drift = 0.0
                if ledgerA.governmentType == lB.governmentType {
                    drift = 0.05 * Double(months) // Slow positive drift
                } else if (ledgerA.governmentType == "democracy" && lB.governmentType == "autocracy") ||
                    (ledgerA.governmentType == "autocracy" && lB.governmentType == "democracy")
                {
                    drift = -0.1 * Double(months) // Slow negative drift
                }

                if drift != 0 {
                    updatedRels[codeB] = max(-100, min(100, currentScore + Int(drift.rounded())))
                }
            }
            aiStateA.relationshipScores = updatedRels
            state.aiCountryStates[codeA] = aiStateA
        }

        // 2.7. Process Elections, Public Approval Drift, and Coups
        for code in strategicCodes {
            guard var ledger = state.economicLedgers[code] else { continue }

            // 2.7.1. Approval Rating Drift
            // Economy factors
            let growthFactor = ledger.realGrowthPercent * 1.5
            let inflationFactor = -(ledger.inflationPercent - 3.0) * 0.8
            let unemploymentFactor = -(ledger.unemploymentPercent - 6.0) * 1.2
            // Security factors
            let securityFactor = (ledger.securityIndex - 70.0) * 0.3
            let rebelFactor = -ledger.rebelControlPercent * 0.6

            let totalApprovalDrift = (growthFactor + inflationFactor + unemploymentFactor + securityFactor + rebelFactor) * Double(months)

            var approvalRng = SimpleRNG(seedString: "approval-\(code)-\(state.round)-\(state.scenarioID)")
            let noise = (approvalRng.nextDouble() * 8.0) - 4.0 // Seeded noise -4.0 to +4.0

            ledger.publicApprovalPercent = clampDouble(ledger.publicApprovalPercent + totalApprovalDrift + noise, 10.0, 90.0)

            // 2.7.2. Handle Democracy Elections & Snap Elections & Democratic Collapses
            if ledger.governmentType == "democracy" {
                var triggerElection = false
                var isSnapElection = false
                let subtype = democraticSubtype(for: code)
                let profile = startingElectionProfile(for: code)

                // Normal election cycle
                if state.round >= ledger.nextElectionRound {
                    triggerElection = true
                }
                // Snap election for parliamentary systems under instability (low stability < 40 or low approval < 35)
                else if subtype == .parliamentary {
                    let currentStability = if code == state.country.code {
                        Double(state.stability)
                    } else {
                        Double(state.economicLedgers[code]?.securityIndex ?? 50.0) // Security index as proxy for AI stability
                    }
                    if currentStability < 40.0 || ledger.publicApprovalPercent < 35.0 {
                        var snapRng = SimpleRNG(seedString: "snap-election-\(code)-\(state.round)-\(state.scenarioID)")
                        if snapRng.nextDouble() < 0.15 {
                            triggerElection = true
                            isSnapElection = true
                        }
                    }
                }

                if triggerElection {
                    var electionRng = SimpleRNG(seedString: "election-\(code)-\(state.round)-\(state.scenarioID)")
                    let winChance = ledger.publicApprovalPercent / 100.0
                    let incumbentWins = electionRng.nextDouble() < winChance
                    let nextElection = state.round + profile.cycleLength

                    let electionTitle: String
                    let electionDesc: String
                    var stabilityDelta = 0

                    let prefix = isSnapElection ? "Snap Elections: " : "Elections: "
                    let reason = isSnapElection ? "following a vote of no confidence and parliament dissolution due to political instability" : "after completing the standard legislative term"

                    if incumbentWins {
                        electionTitle = "\(prefix)Incumbent Wins in \(code)"
                        electionDesc = "Democracy in action: Voters in \(code) \(reason) re-elected the incumbent administration with \(String(format: "%.1f%%", ledger.publicApprovalPercent)) approval rating. The governing doctrine of \(code == state.country.code ? "the player" : state.aiCountryStates[code]?.doctrine.rawValue ?? "administration") remains in place."
                    } else {
                        electionTitle = "\(prefix)Opposition Wins in \(code)"
                        electionDesc = "Democracy in action: Voters in \(code) \(reason) voted for change, defeating the incumbent administration after approval fell to \(String(format: "%.1f%%", ledger.publicApprovalPercent))%. A new government has been sworn into office."

                        if code == state.country.code {
                            stabilityDelta = -5
                            ledger.publicApprovalPercent = 55.0 // Reset to honeymoon approval
                        } else {
                            if var aiState = state.aiCountryStates[code] {
                                let doctrines: [NativeAIDoctrine] = [.mercantile, .expansionist, .isolationist, .defensive, .collaborative]
                                let nextDoc = doctrines[Int(electionRng.nextDouble() * Double(doctrines.count)) % doctrines.count]
                                let budgets: [NativeAIBudgetPriority] = [.growth, .stability, .military, .diplomacy]
                                let nextBudget = budgets[Int(electionRng.nextDouble() * Double(budgets.count)) % budgets.count]

                                aiState.doctrine = nextDoc
                                aiState.budgetPriority = nextBudget
                                aiState.multiTurnAgenda = "A newly elected administration shifts the national agenda toward \(nextDoc.displayName.lowercased()) and \(nextBudget.rawValue) priorities."
                                aiState.agendaProgress = 0
                                state.aiCountryStates[code] = aiState
                            }
                            ledger.publicApprovalPercent = 55.0 // Reset to honeymoon approval
                        }
                    }

                    ledger.nextElectionRound = nextElection

                    if code == state.country.code {
                        let electionEvent = NativeCampaignEvent(
                            date: state.gameDate,
                            description: electionDesc,
                            id: "election-resolution-\(code.lowercased())-\(state.round)",
                            importance: .major,
                            kind: .world,
                            linkedActionIDs: [],
                            notable: true,
                            playerRelated: true,
                            strategicEffects: stabilityDelta != 0 ? [
                                NativeStrategicEffect(
                                    date: state.gameDate,
                                    eventId: "election-resolution-\(code.lowercased())-\(state.round)",
                                    id: "election-stability-effect-\(code.lowercased())-\(state.round)",
                                    magnitude: stabilityDelta,
                                    summary: "Political transition causes temporary stability hit.",
                                    target: state.country.code,
                                    track: .internalStability
                                )
                            ] : [],
                            title: electionTitle
                        )
                        state.timeline.insert(electionEvent, at: 0)
                        state.stability = max(0, min(100, state.stability + stabilityDelta))
                    }
                }

                // Democratic collapse check under severe instability
                let currentStability = if code == state.country.code {
                    Double(state.stability)
                } else {
                    Double(state.economicLedgers[code]?.securityIndex ?? 50.0)
                }
                if currentStability < 20.0 || ledger.publicApprovalPercent < 20.0 {
                    var collapseRng = SimpleRNG(seedString: "collapse-\(code)-\(state.round)-\(state.scenarioID)")
                    if collapseRng.nextDouble() < 0.10 { // 10% chance of collapse under crisis
                        let nextGovType = collapseRng.nextDouble() < 0.5 ? "autocracy" : "hybrid"
                        ledger.governmentType = nextGovType

                        if code == state.country.code {
                            let collapseTitle = "Democracy Collapses in \(code)"
                            let collapseDesc = "Severe institutional instability and collapsing public trust have fractured the democratic system in \(code). The constitution has been suspended, transitioning the state into a \(nextGovType) regime."

                            let collapseEvent = NativeCampaignEvent(
                                date: state.gameDate,
                                description: collapseDesc,
                                id: "democracy-collapse-\(code.lowercased())-\(state.round)",
                                importance: .severe,
                                kind: .crisis,
                                linkedActionIDs: [],
                                notable: true,
                                playerRelated: true,
                                strategicEffects: [
                                    NativeStrategicEffect(
                                        date: state.gameDate,
                                        eventId: "democracy-collapse-\(code.lowercased())-\(state.round)",
                                        id: "democracy-collapse-effect-\(code.lowercased())-\(state.round)",
                                        magnitude: -15,
                                        summary: "Democratic collapse causes severe stability shock.",
                                        target: state.country.code,
                                        track: .internalStability
                                    )
                                ],
                                title: collapseTitle
                            )
                            state.timeline.insert(collapseEvent, at: 0)
                            state.stability = max(0, state.stability - 15)
                        } else if var aiState = state.aiCountryStates[code] {
                            aiState.doctrine = collapseRng.nextDouble() < 0.5 ? .isolationist : .expansionist
                            aiState.budgetPriority = .stability
                            aiState.multiTurnAgenda = "Consolidate control after the fall of the democratic constitution."
                            aiState.agendaProgress = 0
                            state.aiCountryStates[code] = aiState
                        }
                    }
                }
            } else if ledger.governmentType == "autocracy" {
                // 2.7.3. Handle Autocracy Coups under low approval (<25%)
                if ledger.publicApprovalPercent < 25.0 {
                    var coupRng = SimpleRNG(seedString: "coup-\(code)-\(state.round)-\(state.scenarioID)")
                    // 30% chance of coup per turn if approval is critically low
                    if coupRng.nextDouble() < 0.3 {
                        let nextGovType = coupRng.nextDouble() < 0.5 ? "democracy" : "hybrid"
                        ledger.governmentType = nextGovType

                        let coupTitle = "Coup d'État in \(code): Regime Overthrown"
                        let coupDesc = "Faced with severe economic distress and collapsing regime support (\(String(format: "%.1f%%", ledger.publicApprovalPercent))%), military forces and civilian factions staged a coup in \(code), overthrowing the autocracy. The country has transitioned into a \(nextGovType) regime, with democratic elections scheduled in 12 months."
                        var stabilityDelta = 0

                        if code == state.country.code {
                            stabilityDelta = -15
                            ledger.publicApprovalPercent = 45.0 // Regime reset
                        } else {
                            // AI country shifts to defensive/isolationist and resets relationships with democracies
                            if var aiState = state.aiCountryStates[code] {
                                aiState.doctrine = coupRng.nextDouble() < 0.5 ? .defensive : .isolationist
                                aiState.budgetPriority = .stability
                                aiState.multiTurnAgenda = "A transition council secures key infrastructure during the political transition."
                                aiState.agendaProgress = 0

                                // Decay relations with remaining democracies
                                for otherCode in strategicCodes where otherCode != code {
                                    if state.economicLedgers[otherCode]?.governmentType == "democracy" {
                                        aiState.relationshipScores[otherCode] = max(-100, (aiState.relationshipScores[otherCode] ?? 0) - 40)
                                    }
                                }
                                state.aiCountryStates[code] = aiState
                            }
                            ledger.publicApprovalPercent = 45.0
                        }

                        ledger.nextElectionRound = state.round + 12 // Elections scheduled in 1 year

                        if code == state.country.code {
                            let coupEvent = NativeCampaignEvent(
                                date: state.gameDate,
                                description: coupDesc,
                                id: "coup-\(code.lowercased())-\(state.round)",
                                importance: .severe,
                                kind: .crisis,
                                linkedActionIDs: [],
                                notable: true,
                                playerRelated: true,
                                strategicEffects: stabilityDelta != 0 ? [
                                    NativeStrategicEffect(
                                        date: state.gameDate,
                                        eventId: "coup-\(code.lowercased())-\(state.round)",
                                        id: "coup-stability-effect-\(code.lowercased())-\(state.round)",
                                        magnitude: stabilityDelta,
                                        summary: "A military coup fractures national stability.",
                                        target: state.country.code,
                                        track: .internalStability
                                    )
                                ] : [],
                                title: coupTitle
                            )
                            state.timeline.insert(coupEvent, at: 0)
                            state.stability = max(0, min(100, state.stability + stabilityDelta))
                        }
                    }
                }
            } else if ledger.governmentType == "hybrid" {
                // 2.7.4. Handle Hybrid Regime Transitions (Democratic reforms or Autocratic consolidation)
                let currentStability = if code == state.country.code {
                    Double(state.stability)
                } else {
                    Double(state.economicLedgers[code]?.securityIndex ?? 50.0)
                }

                var transitionRng = SimpleRNG(seedString: "hybrid-transition-\(code)-\(state.round)-\(state.scenarioID)")

                // Liberalization to Democracy (High stability > 70 and high approval > 60)
                if currentStability > 70.0 && ledger.publicApprovalPercent > 60.0 {
                    if transitionRng.nextDouble() < 0.10 {
                        ledger.governmentType = "democracy"
                        ledger.nextElectionRound = state.round + 24 // Elections in 2 years

                        if code == state.country.code {
                            let reformTitle = "Political Reform: Democracy Restored in \(code)"
                            let reformDesc = "Following a period of stability and high public confidence, \(code) has enacted sweeping constitutional reforms, consolidating democratic institutions. Open elections are scheduled in 24 months."

                            let reformEvent = NativeCampaignEvent(
                                date: state.gameDate,
                                description: reformDesc,
                                id: "hybrid-reform-\(code.lowercased())-\(state.round)",
                                importance: .major,
                                kind: .world,
                                linkedActionIDs: [],
                                notable: true,
                                playerRelated: true,
                                strategicEffects: [
                                    NativeStrategicEffect(
                                        date: state.gameDate,
                                        eventId: "hybrid-reform-\(code.lowercased())-\(state.round)",
                                        id: "hybrid-reform-effect-\(code.lowercased())-\(state.round)",
                                        magnitude: 8,
                                        summary: "Democratic restoration bolsters national stability.",
                                        target: state.country.code,
                                        track: .internalStability
                                    )
                                ],
                                title: reformTitle
                            )
                            state.timeline.insert(reformEvent, at: 0)
                            state.stability = min(100, state.stability + 8)
                        }
                    }
                }
                // Consolidation to Autocracy (Low stability < 30 or low approval < 30)
                else if currentStability < 30.0 || ledger.publicApprovalPercent < 30.0, transitionRng.nextDouble() < 0.10 {
                    ledger.governmentType = "autocracy"

                    if code == state.country.code {
                        let consTitle = "Autocratic Consolidation in \(code)"
                        let consDesc = "In response to severe instability and public discontent, the administration in \(code) has dissolved checks and balances, consolidating full autocratic control over state institutions."

                        let consEvent = NativeCampaignEvent(
                            date: state.gameDate,
                            description: consDesc,
                            id: "hybrid-consolidation-\(code.lowercased())-\(state.round)",
                            importance: .severe,
                            kind: .crisis,
                            linkedActionIDs: [],
                            notable: true,
                            playerRelated: true,
                            strategicEffects: [
                                NativeStrategicEffect(
                                    date: state.gameDate,
                                    eventId: "hybrid-consolidation-\(code.lowercased())-\(state.round)",
                                    id: "hybrid-consolidation-effect-\(code.lowercased())-\(state.round)",
                                    magnitude: -10,
                                    summary: "Autocratic consolidation impacts stability.",
                                    target: state.country.code,
                                    track: .internalStability
                                )
                            ],
                            title: consTitle
                        )
                        state.timeline.insert(consEvent, at: 0)
                        state.stability = max(0, state.stability - 10)
                    }
                }
            }

            state.economicLedgers[code] = ledger
        }

        // MARK: - Dynamic AI-vs-AI Geopolitics (Rival World Life)

        //
        // The passive drift loop above advances each AI's agenda and relationship
        // toward the *player*. This block is what makes the rivals feel alive
        // among themselves: expansionist powers wage war on their neighbors
        // (changing the occupation map), ideologically aligned regimes form
        // lasting alliances, and mercantile powers sign trade corridors that
        // actually move both countries' ledgers. All paths are deterministic
        // (seeded by scenario/date/actors) and bounded so long campaigns don't
        // cascade into chaos.
        simulateRivalGeopolitics(state: &state, months: months)

        // Update deterministic AI map armies and regional buildings in the unified AI pipeline
        simulateAIMapPresence(state: &state)

        // Evaluate alternative history scenario event chains when active
        if !state.eventFlags.isEmpty {
            evaluateAlternativeHistoryEvents(state: &state)
        }

        // Sync player's main ledger
        if let playerLedger = state.economicLedgers[state.country.code] {
            state.economicLedger = playerLedger
        }
    }
}
