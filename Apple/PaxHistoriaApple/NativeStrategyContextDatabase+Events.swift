import Foundation

extension NativeStrategyContextDatabase {
    static func rollStochasticEvent(
        for ledger: NativeEconomicLedger,
        code: String,
        targetDate: String
    ) -> (deltas: NativeHexLever, summary: String)? {
        let seedString = "\(code)-\(targetDate)-\(ledger.publicDebtPercentGDP)-\(ledger.fiscalSpaceIndex)"
        var rng = SimpleRNG(seedString: seedString)

        // 1. Restructuring Check
        if ledger.publicDebtPercentGDP > 150.0 || ledger.fiscalSpaceIndex <= 0 {
            let pRestructure = 0.40
            if rng.nextDouble() < pRestructure {
                let deltas = NativeHexLever(
                    growthDelta: -4.5,
                    budgetDelta: -1.5,
                    debtDelta: -40.0,
                    inflationDelta: 6.0,
                    tradeDelta: -2.0,
                    fiscalSpaceDelta: 25
                )
                return (deltas: deltas, summary: "\(code) Debt Restructuring: Public debt exceeding critical levels triggers emergency restructuring, forcing a sharp contraction but restoring nominal fiscal room.")
            }
        }

        // 2. Sovereign Squeeze Check
        if ledger.publicDebtPercentGDP > 100.0 || ledger.fiscalSpaceIndex < 30 {
            var mult = 1.0
            if ledger.publicDebtPercentGDP > 120.0 {
                mult *= 10.0
            } else if ledger.publicDebtPercentGDP > 100.0 {
                mult *= 5.0
            }

            if ledger.fiscalSpaceIndex < 15 {
                mult *= 6.0
            } else if ledger.fiscalSpaceIndex < 30 {
                mult *= 3.0
            }

            let pSqueeze = min(0.75, 0.03 * mult)
            if rng.nextDouble() < pSqueeze {
                let deltas = NativeHexLever(
                    growthDelta: -0.5,
                    budgetDelta: -0.4,
                    debtDelta: 2.5,
                    inflationDelta: 0.6,
                    tradeDelta: -0.2,
                    fiscalSpaceDelta: -6
                )
                return (deltas: deltas, summary: "\(code) Sovereign Squeeze: Debt servicing costs escalate as yields spike, constraining domestic investment.")
            }
        }

        // 3. Sovereign Upgrade Check
        if ledger.publicDebtPercentGDP < 50.0, ledger.fiscalSpaceIndex > 70 {
            var mult = 1.0
            if ledger.publicDebtPercentGDP < 30.0 {
                mult *= 2.0
            }
            if ledger.fiscalSpaceIndex > 85 {
                mult *= 2.0
            }

            let pUpgrade = min(0.60, 0.05 * mult)
            if rng.nextDouble() < pUpgrade {
                let deltas = NativeHexLever(
                    growthDelta: 0.3,
                    budgetDelta: 0.2,
                    debtDelta: -1.5,
                    inflationDelta: -0.2,
                    tradeDelta: 0.2,
                    fiscalSpaceDelta: 5
                )
                return (deltas: deltas, summary: "\(code) Sovereign Upgrade: Strong fiscal buffers trigger a ratings upgrade, lowering bond yields and financing pressure.")
            }
        }

        // 4. Productivity Breakthrough Check
        var pBreakthrough = 0.04
        if ledger.fiscalSpaceIndex > 70 {
            pBreakthrough *= 1.5
        }
        if ledger.realGrowthPercent > 4.0 {
            pBreakthrough *= 1.5
        }
        if rng.nextDouble() < pBreakthrough {
            let deltas = NativeHexLever(
                growthDelta: 0.6,
                budgetDelta: 0.1,
                debtDelta: -0.5,
                inflationDelta: -0.3,
                tradeDelta: 0.4,
                fiscalSpaceDelta: 3
            )
            return (deltas: deltas, summary: "\(code) Productivity Breakthrough: Industrial automation or tech integration lifts logistics efficiency and potential output.")
        }

        // 5. Productivity Bottleneck Check
        var pBottleneck = 0.04
        if ledger.fiscalSpaceIndex < 30 {
            pBottleneck *= 2.0
        }
        if ledger.realGrowthPercent > 5.0 {
            pBottleneck *= 1.5
        }
        if rng.nextDouble() < pBottleneck {
            let deltas = NativeHexLever(
                growthDelta: -0.4,
                budgetDelta: -0.1,
                debtDelta: 0.5,
                inflationDelta: 0.4,
                tradeDelta: -0.4,
                fiscalSpaceDelta: -3
            )
            return (deltas: deltas, summary: "\(code) Infrastructure Bottleneck: Unresolved capacity constraints in regional corridors cap export volumes.")
        }

        // 6. Consumption Nudge Check
        var pNudge = 0.12
        if ledger.inflationPercent > 6.0 {
            pNudge *= 0.3
        }
        if ledger.unemploymentPercent < 5.0 {
            pNudge *= 1.5
        }
        if rng.nextDouble() < pNudge {
            let deltas = NativeHexLever(
                growthDelta: 0.2,
                budgetDelta: 0.05,
                debtDelta: -0.1,
                inflationDelta: 0.1,
                tradeDelta: 0.1,
                fiscalSpaceDelta: 1
            )
            return (deltas: deltas, summary: "\(code) Consumer Demand Nudge: Private sector demand stabilizes, providing minor growth support.")
        }

        // 7. Cost Drift Check
        var pDrift = 0.12
        if ledger.inflationPercent > 5.0 {
            pDrift *= 2.0
        }
        if ledger.fiscalSpaceIndex < 30 {
            pDrift *= 1.5
        }
        if rng.nextDouble() < pDrift {
            let deltas = NativeHexLever(
                growthDelta: -0.1,
                budgetDelta: -0.05,
                debtDelta: 0.1,
                inflationDelta: 0.2,
                tradeDelta: -0.1,
                fiscalSpaceDelta: -1
            )
            return (deltas: deltas, summary: "\(code) Cost Drift: Rising inputs or regulatory compliance costs create minor price pressures.")
        }

        // 8. Baseline Market Noise
        let noiseGrowth = (rng.nextDouble() * 0.1) - 0.05
        let noiseBudget = (rng.nextDouble() * 0.04) - 0.02
        let noiseDebt = (rng.nextDouble() * 0.2) - 0.1
        let noiseInflation = (rng.nextDouble() * 0.04) - 0.02
        let noiseTrade = (rng.nextDouble() * 0.04) - 0.02

        let fsRoll = rng.nextDouble()
        let noiseFiscalSpace: Int = if fsRoll > 0.85 {
            1
        } else if fsRoll < 0.15 {
            -1
        } else {
            0
        }

        let noiseDeltas = NativeHexLever(
            growthDelta: noiseGrowth,
            budgetDelta: noiseBudget,
            debtDelta: noiseDebt,
            inflationDelta: noiseInflation,
            tradeDelta: noiseTrade,
            fiscalSpaceDelta: noiseFiscalSpace
        )
        return (deltas: noiseDeltas, summary: "\(code) Market noise: Negligible macroeconomic fluctuations.")
    }

    /// Evaluates alternative history event chains based on scenario ID, current date/round, and nation status.
    /// Autonomous AI countries resolve their candidate events without player interruption.
    /// When the player country is the executive target, `pendingEventDecision` is set, blocking turn advancement.
    static func evaluateAlternativeHistoryEvents(state: inout NativeCampaignState) {
        guard state.pendingEventDecision == nil else { return }

        // 1. Scenario: Soviet Triumph (1991 August Coup & OGAS Cybernetic Network)
        if state.scenarioID == "soviet-triumph" {
            if state.eventFlags["soviet_gkchp"] == nil, state.round >= 1 {
                let isPlayerTarget = (state.country.code == "RUS" || state.country.code == "SOV")
                let event = NativeCampaignEvent(
                    date: state.gameDate,
                    description: "In August 1991, the State Emergency Committee moved armor into Moscow to arrest radical reformists and secure union integrity. With sovereign central authority re-established, the Central Committee demands an immediate directive on economic planning and regional defense.",
                    id: "event-soviet-coup-1991",
                    importance: .severe,
                    kind: .crisis,
                    linkedActionIDs: [],
                    notable: true,
                    playerRelated: isPlayerTarget,
                    strategicEffects: [
                        NativeStrategicEffect(
                            date: state.gameDate,
                            eventId: "event-soviet-coup-1991",
                            id: "eff-gkchp-stability",
                            magnitude: 8,
                            summary: "Sovereign central authority stabilized across federal republics.",
                            target: isPlayerTarget ? state.country.code : "RUS",
                            track: .internalStability
                        )
                    ],
                    title: "GKChP State Emergency Committee Resolution",
                    imageAssetName: "EventSovietCoup",
                    decisionOptions: [
                        NativeEventDecisionOption(
                            id: "gkchp-hardline",
                            label: "Affirm Hardline Gosplan Centralization",
                            detail: "Re-nationalize decentralized trade corridors and commit state treasury to union heavy industry.",
                            effectTrack: .internalStability,
                            effectMagnitude: 10,
                            secondaryEffects: [
                                NativeDecisionEffect(track: .economicResilience, magnitude: 5),
                                NativeDecisionEffect(track: .securityAnxiety, magnitude: 10),
                                NativeDecisionEffect(track: .marketConfidence, magnitude: -10)
                            ],
                            nextChainedEventID: "soviet-ogas-launch",
                            setFlag: "soviet_gkchp"
                        ),
                        NativeEventDecisionOption(
                            id: "gkchp-pragmatic",
                            label: "Cybernetic OGAS Network Modernization",
                            detail: "Deploy nationwide computerized resource balancing to automate planned quotas without market price shocks.",
                            effectTrack: .economicResilience,
                            effectMagnitude: 8,
                            secondaryEffects: [
                                NativeDecisionEffect(track: .internalStability, magnitude: 5)
                            ],
                            nextChainedEventID: "soviet-techno-bloc",
                            setFlag: "soviet_gkchp"
                        ),
                        NativeEventDecisionOption(
                            id: "gkchp-decentralized",
                            label: "Treaty of Sovereign Republics Compromise",
                            detail: "Grant fiscal autonomy to federal republics while maintaining common defense and energy grids.",
                            effectTrack: .diplomaticLeverage,
                            effectMagnitude: 12,
                            secondaryEffects: [
                                NativeDecisionEffect(track: .internalStability, magnitude: 4)
                            ],
                            nextChainedEventID: "soviet-miners-strike",
                            setFlag: "soviet_gkchp"
                        )
                    ]
                )

                if isPlayerTarget {
                    state.pendingEventDecision = event
                    state.eventFlags["soviet_gkchp"] = "pending"
                    return
                } else {
                    state.timeline.insert(event, at: 0)
                    state.eventFlags["soviet_gkchp"] = "gkchp-hardline"
                    state.eventFlags["next_chain"] = "soviet-ogas-launch"
                    return
                }
            } else if state.eventFlags["next_chain"] == "soviet-ogas-launch", state.eventFlags["soviet_ogas_resolved"] == nil {
                let isPlayerTarget = (state.country.code == "RUS" || state.country.code == "SOV")
                let event = NativeCampaignEvent(
                    date: state.gameDate,
                    description: "The All-Union Automated Information System (OGAS) links over 20,000 industrial manufacturing nodes into a real-time computerized resource-clearing grid, bypassing currency arbitrage.",
                    id: "event-soviet-ogas-1992",
                    importance: .major,
                    kind: .world,
                    linkedActionIDs: [],
                    notable: true,
                    playerRelated: isPlayerTarget,
                    strategicEffects: [
                        NativeStrategicEffect(
                            date: state.gameDate,
                            eventId: "event-soviet-ogas-1992",
                            id: "eff-ogas-econ",
                            magnitude: 6,
                            summary: "Automated logistics grid eliminates allocation bottlenecks.",
                            target: isPlayerTarget ? state.country.code : "RUS",
                            track: .economicResilience
                        )
                    ],
                    title: "OGAS Cybernetic Production Network Activated",
                    imageAssetName: "EventCyberBlackout",
                    decisionOptions: [
                        NativeEventDecisionOption(
                            id: "ogas-military",
                            label: "Direct Computing Quotas to Military Pacts",
                            detail: "Prioritize automated tank and avionics fabrication for Warsaw Pact modernization.",
                            effectTrack: .militaryReadiness,
                            effectMagnitude: 15,
                            secondaryEffects: [
                                NativeDecisionEffect(track: .worldTension, magnitude: 8)
                            ],
                            nextChainedEventID: nil,
                            setFlag: "soviet_ogas_resolved"
                        ),
                        NativeEventDecisionOption(
                            id: "ogas-consumer",
                            label: "Consumer Goods & Agricultural Optimization",
                            detail: "Automate collective harvest storage and consumer goods distribution to end retail shortages.",
                            effectTrack: .internalStability,
                            effectMagnitude: 8,
                            secondaryEffects: [
                                NativeDecisionEffect(track: .economicResilience, magnitude: 10)
                            ],
                            nextChainedEventID: nil,
                            setFlag: "soviet_ogas_resolved"
                        )
                    ]
                )

                if isPlayerTarget {
                    state.pendingEventDecision = event
                    state.eventFlags["soviet_ogas_resolved"] = "pending"
                    state.eventFlags.removeValue(forKey: "next_chain")
                    return
                } else {
                    state.timeline.insert(event, at: 0)
                    state.eventFlags["soviet_ogas_resolved"] = "ogas-military"
                    state.eventFlags.removeValue(forKey: "next_chain")
                    return
                }
            }
        }

        // 2. Scenario: Divided Sovereignty (1898 Fashoda Incident & Dreadnought Crisis)
        if state.scenarioID == "divided-sovereignty", state.eventFlags["fashoda_crisis"] == nil, state.round >= 1 {
            let isPlayerTarget = (state.country.code == "GBR" || state.country.code == "FRA")
            let event = NativeCampaignEvent(
                date: state.gameDate,
                description: "Major Marchand's French expeditionary force and General Kitchener's Anglo-Egyptian flotilla confront each other at the mud fort of Fashoda. Neither empire's officer corps is willing to withdraw without orders from the metropolis.",
                id: "event-fashoda-incident-1898",
                importance: .severe,
                kind: .crisis,
                linkedActionIDs: [],
                notable: true,
                playerRelated: isPlayerTarget,
                strategicEffects: [
                    NativeStrategicEffect(
                        date: state.gameDate,
                        eventId: "event-fashoda-incident-1898",
                        id: "eff-fashoda-tension",
                        magnitude: 14,
                        summary: "Imperial naval standoff elevates world tension.",
                        target: "GLOBAL",
                        track: .worldTension
                    )
                ],
                title: "Fashoda Confrontation on the Upper Nile",
                imageAssetName: "EventFashodaCrisis",
                decisionOptions: [
                    NativeEventDecisionOption(
                        id: "fashoda-ultimatum",
                        label: "Deliver Uncompromising Imperial Ultimatum",
                        detail: "Order total fleet mobilization in the English Channel and threaten immediate bombardment.",
                        effectTrack: .worldTension,
                        effectMagnitude: 20,
                        secondaryEffects: [
                            NativeDecisionEffect(track: .militaryReadiness, magnitude: 10)
                        ],
                        nextChainedEventID: "fashoda-channel-mobilization",
                        setFlag: "fashoda_crisis"
                    ),
                    NativeEventDecisionOption(
                        id: "fashoda-condominium",
                        label: "Negotiate Dual-Sovereignty Nile Condominium",
                        detail: "Divide trade navigation rights and establish joint garrisons along the Bahr-el-Ghazal watershed.",
                        effectTrack: .diplomaticLeverage,
                        effectMagnitude: 15,
                        secondaryEffects: [
                            NativeDecisionEffect(track: .worldTension, magnitude: -10)
                        ],
                        nextChainedEventID: "fashoda-continental-league",
                        setFlag: "fashoda_crisis"
                    ),
                    NativeEventDecisionOption(
                        id: "fashoda-tactical-pivot",
                        label: "Discreet Tactical Withdrawal for European Leverage",
                        detail: "Cede the fort in exchange for diplomatic guarantees and recognition in North Africa.",
                        effectTrack: .internalStability,
                        effectMagnitude: 6,
                        secondaryEffects: [
                            NativeDecisionEffect(track: .diplomaticLeverage, magnitude: 8)
                        ],
                        nextChainedEventID: "fashoda-dreadnought-panic",
                        setFlag: "fashoda_crisis"
                    )
                ]
            )

            if isPlayerTarget {
                state.pendingEventDecision = event
                state.eventFlags["fashoda_crisis"] = "pending"
                return
            } else {
                state.timeline.insert(event, at: 0)
                state.eventFlags["fashoda_crisis"] = "fashoda-condominium"
                state.eventFlags["next_chain"] = "fashoda-continental-league"
                return
            }
        }

        // 3. Scenario: Fragmented Markets (Resource Crucible 2035)
        if state.scenarioID == "fragmented-markets", state.eventFlags["resource_crisis"] == nil, state.round >= 1 {
            let event = NativeCampaignEvent(
                date: state.gameDate,
                description: "Trans-border water tables have fallen below critical reserve volume. Militarized security details have established regional checkpoints along key agricultural trade corridors.",
                id: "event-resource-crisis-2035",
                importance: .severe,
                kind: .crisis,
                linkedActionIDs: [],
                notable: true,
                playerRelated: true,
                strategicEffects: [
                    NativeStrategicEffect(
                        date: state.gameDate,
                        eventId: "event-resource-crisis-2035",
                        id: "eff-res-market",
                        magnitude: -8,
                        summary: "Agricultural supply chain disruptions trigger food price inflation.",
                        target: state.country.code,
                        track: .marketConfidence
                    )
                ],
                title: "Strategic Aquifer Depletion & Logistics Checkpoints",
                imageAssetName: "EventResourceCrisis",
                decisionOptions: [
                    NativeEventDecisionOption(
                        id: "res-rationing",
                        label: "Enforce Federal Strategic Water Rationing",
                        detail: "Nationalize agricultural irrigation conduits and prioritize civilian grain basins.",
                        effectTrack: .internalStability,
                        effectMagnitude: 8,
                        secondaryEffects: [
                            NativeDecisionEffect(track: .economicResilience, magnitude: -4)
                        ],
                        nextChainedEventID: "resource-fertilizer-crisis",
                        setFlag: "resource_crisis"
                    ),
                    NativeEventDecisionOption(
                        id: "res-desalination",
                        label: "Crash Desalination & Solar Pipeline Subsidies",
                        detail: "Authorize emergency capital bonds to construct coastal desalination infrastructure.",
                        effectTrack: .economicResilience,
                        effectMagnitude: 10,
                        secondaryEffects: [
                            NativeDecisionEffect(track: .marketConfidence, magnitude: 6)
                        ],
                        nextChainedEventID: nil,
                        setFlag: "resource_crisis"
                    )
                ]
            )

            state.pendingEventDecision = event
            state.eventFlags["resource_crisis"] = "pending"
            return
        }

        // 4. Scenario: Pax Cybernetica (2055 Digital Blackout)
        if state.scenarioID == "pax-cybernetica", state.eventFlags["cyber_blackout"] == nil, state.round >= 1 {
            let event = NativeCampaignEvent(
                date: state.gameDate,
                description: "A coordinated zero-day cyberstrike desynchronizes subsea data links and algorithmic trading nodes across key industrial sectors, causing nationwide market turbulence.",
                id: "event-cyber-blackout-2055",
                importance: .severe,
                kind: .crisis,
                linkedActionIDs: [],
                notable: true,
                playerRelated: true,
                strategicEffects: [
                    NativeStrategicEffect(
                        date: state.gameDate,
                        eventId: "event-cyber-blackout-2055",
                        id: "eff-cyber-resilience",
                        magnitude: -10,
                        summary: "Algorithmic infrastructure desynchronization stalls trade settlements.",
                        target: state.country.code,
                        track: .marketConfidence
                    )
                ],
                title: "Subsea Cable Severance & Digital Blackout",
                imageAssetName: "EventCyberBlackout",
                decisionOptions: [
                    NativeEventDecisionOption(
                        id: "cyber-airgap",
                        label: "Air-Gap Sovereign Industrial Grids",
                        detail: "Sever external network bridges and revert critical infrastructure to localized manual protocols.",
                        effectTrack: .securityAnxiety,
                        effectMagnitude: 15,
                        secondaryEffects: [
                            NativeDecisionEffect(track: .marketConfidence, magnitude: -12)
                        ],
                        nextChainedEventID: "cyber-microgrid-secession",
                        setFlag: "cyber_blackout"
                    ),
                    NativeEventDecisionOption(
                        id: "cyber-quantum",
                        label: "Deploy Quantum Encryption Safeguards",
                        detail: "Infuse emergency capital into defense quantum key distribution networks.",
                        effectTrack: .economicResilience,
                        effectMagnitude: 8,
                        secondaryEffects: [
                            NativeDecisionEffect(track: .internalStability, magnitude: 8)
                        ],
                        nextChainedEventID: nil,
                        setFlag: "cyber_blackout"
                    )
                ]
            )

            state.pendingEventDecision = event
            state.eventFlags["cyber_blackout"] = "pending"
            return
        }

        // 5. Scenario: Solarpunk Dawn (2060 Bioregional Assembly)
        if state.scenarioID == "solarpunk-dawn", state.eventFlags["solarpunk_dawn"] == nil, state.round >= 1 {
            let event = NativeCampaignEvent(
                date: state.gameDate,
                description: "Citizen communes and bioregional councils assemble to inaugurate decentralized microgrids and ecological watershed restoration pacts.",
                id: "event-solarpunk-assembly-2060",
                importance: .major,
                kind: .world,
                linkedActionIDs: [],
                notable: true,
                playerRelated: true,
                strategicEffects: [
                    NativeStrategicEffect(
                        date: state.gameDate,
                        eventId: "event-solarpunk-assembly-2060",
                        id: "eff-solarpunk-stb",
                        magnitude: 10,
                        summary: "Bioregional assembly consensus strengthens social trust.",
                        target: state.country.code,
                        track: .internalStability
                    )
                ],
                title: "Bioregional Assembly & Ecological Pact Ratification",
                imageAssetName: "EventSolarpunkDawn",
                decisionOptions: [
                    NativeEventDecisionOption(
                        id: "solar-commons",
                        label: "Codify Bioregional Energy Commons",
                        detail: "Guarantee universal free solar access and community-governed storage arrays.",
                        effectTrack: .internalStability,
                        effectMagnitude: 12,
                        secondaryEffects: [
                            NativeDecisionEffect(track: .economicResilience, magnitude: 6)
                        ],
                        nextChainedEventID: nil,
                        setFlag: "solarpunk_dawn"
                    ),
                    NativeEventDecisionOption(
                        id: "solar-diplomacy",
                        label: "Global Climatic Technology Transfer",
                        detail: "Export carbon-negative modular housing and drought-resistant polyculture crops.",
                        effectTrack: .diplomaticLeverage,
                        effectMagnitude: 16,
                        secondaryEffects: [
                            NativeDecisionEffect(track: .worldTension, magnitude: -12)
                        ],
                        nextChainedEventID: nil,
                        setFlag: "solarpunk_dawn"
                    )
                ]
            )

            state.pendingEventDecision = event
            state.eventFlags["solarpunk_dawn"] = "pending"
            return
        }

        // 6. Dynamic Crisis: Bread Riots & General Strike (when stability collapses < 35 in any scenario)
        if state.stability < 35, state.eventFlags["bread_riots"] == nil {
            let event = NativeCampaignEvent(
                date: state.gameDate,
                description: "Severe inflation and declining living conditions have sparked widespread strikes and violent bread riots across industrial centers. Garrisons stand by awaiting political command.",
                id: "event-bread-riots-dynamic",
                importance: .severe,
                kind: .crisis,
                linkedActionIDs: [],
                notable: true,
                playerRelated: true,
                strategicEffects: [
                    NativeStrategicEffect(
                        date: state.gameDate,
                        eventId: "event-bread-riots-dynamic",
                        id: "eff-bread-riots-stb",
                        magnitude: -12,
                        summary: "Urban unrest collapses domestic stability.",
                        target: state.country.code,
                        track: .internalStability
                    )
                ],
                title: "General Strike & Bread Riots in Capital Regions",
                imageAssetName: "EventBreadRiots",
                decisionOptions: [
                    NativeEventDecisionOption(
                        id: "bread-subsidies",
                        label: "Open Strategic Grain Reserves & Subsidize Loaves",
                        detail: "Drain state emergency reserves to provide price ceilings on staple food.",
                        effectTrack: .internalStability,
                        effectMagnitude: 14,
                        secondaryEffects: [
                            NativeDecisionEffect(track: .economicResilience, magnitude: -10)
                        ],
                        nextChainedEventID: nil,
                        setFlag: "bread_riots"
                    ),
                    NativeEventDecisionOption(
                        id: "bread-crackdown",
                        label: "Deploy Military Police to Clear Distribution Hubs",
                        detail: "Enforce curfew and arrest strike organizers to resume port logistics.",
                        effectTrack: .securityAnxiety,
                        effectMagnitude: 12,
                        secondaryEffects: [
                            NativeDecisionEffect(track: .internalStability, magnitude: -6)
                        ],
                        nextChainedEventID: nil,
                        setFlag: "bread_riots"
                    )
                ]
            )

            state.pendingEventDecision = event
            state.eventFlags["bread_riots"] = "pending"
            return
        }

        // 7. Dynamic Catalog Event Integration (500-Event Scenario Catalog & 196-Country Event Trees)
        if state.pendingEventDecision == nil {
            // If an active chain points to an AI-targeted catalog event, resolve it autonomously in the world timeline first
            if let nextChain = state.eventFlags["next_chain"],
               !nextChain.isEmpty,
               state.eventFlags[nextChain] == nil,
               var aiChained = NativeAlternativeHistoryCatalog.event(byId: nextChain)
            {
                let target = aiChained.strategicEffects.first?.target ?? "GLOBAL"
                let targetsPlayer = (target == state.country.code || target == state.country.name || target == "GLOBAL")
                if !targetsPlayer {
                    aiChained.date = state.gameDate
                    aiChained.playerRelated = false
                    state.timeline.insert(aiChained, at: 0)
                    state.eventFlags[aiChained.id] = "ai_resolved"
                    if let followUp = aiChained.decisionOptions?.first?.nextChainedEventID, !followUp.isEmpty {
                        state.eventFlags["next_chain"] = followUp
                    } else {
                        state.eventFlags.removeValue(forKey: "next_chain")
                    }
                }
            }

            let candidates = NativeAlternativeHistoryCatalog.candidateDecisions(state: state)
            if var selected = candidates.first {
                selected.date = state.gameDate
                selected.strategicEffects = selected.strategicEffects.map { eff in
                    var copy = eff
                    copy.date = state.gameDate
                    return copy
                }
                if state.eventFlags["next_chain"] == selected.id {
                    state.eventFlags.removeValue(forKey: "next_chain")
                }
                let target = selected.strategicEffects.first?.target ?? "GLOBAL"
                let isPlayerTarget = (target == state.country.code || target == state.country.name || target == "GLOBAL")
                if isPlayerTarget {
                    state.pendingEventDecision = selected
                    state.eventFlags[selected.id] = "pending"
                    return
                } else {
                    state.timeline.insert(selected, at: 0)
                    state.eventFlags[selected.id] = "ai_resolved"
                    if let next = selected.decisionOptions?.first?.nextChainedEventID, !next.isEmpty {
                        state.eventFlags["next_chain"] = next
                    } else {
                        state.eventFlags.removeValue(forKey: "next_chain")
                    }
                }
            }
        }
    }

    /// Earned rival-campaign progress, capped by current scenario readiness.
    /// This meter starts at zero for new and migrated campaigns and advances
    /// only when a fully-ready AI completes a real multi-turn agenda.
    static func aiVictoryProgress(forCode code: String, in state: NativeCampaignState) -> Double {
        guard let aiState = state.aiCountryStates[code] else { return 0 }
        return min(
            max(0, min(100, aiState.rivalCampaignProgress)),
            aiVictoryReadiness(forCode: code, in: state)
        )
    }

    /// Scenario-aligned 0-100 readiness snapshot. AI countries do not carry
    /// the player's single stability field, so public security is their
    /// stability proxy; every other component mirrors the active scenario's
    /// visible objective contract. Actors without canonical map regions cannot
    /// enter the rival race.
    static func aiVictoryReadiness(forCode code: String, in state: NativeCampaignState) -> Double {
        guard isCanonicalRivalRepresentative(forCode: code, in: state), let ledger = state.economicLedgers[code] else { return 0 }
        let canonicalCode = GeopoliticalMapData.canonicalCountryCode(code)
        let coreRegions = GeopoliticalMapData.regions(forCountryCode: canonicalCode)
        guard !coreRegions.isEmpty else { return 0 }
        let coreRegionCount = coreRegions.count
        let occupiedCoreCount = state.regionOccupations.filter { regionID, controllerCode in
            let originalCode = GeopoliticalMapData.regionByID[regionID]?.countryCode ?? ""
            return GeopoliticalMapData.canonicalCountryCode(originalCode) == canonicalCode &&
                GeopoliticalMapData.canonicalCountryCode(controllerCode) != canonicalCode
        }.count
        let occupiedRivals = state.regionOccupations.filter { key, val in
            guard GeopoliticalMapData.canonicalCountryCode(val) == canonicalCode else { return false }
            let reg = GeopoliticalMapData.regionByID[key]
            let originalCode = GeopoliticalMapData.canonicalCountryCode(reg?.countryCode ?? "")
            return !originalCode.isEmpty && originalCode != canonicalCode
        }.count

        let stability = risingVictoryProgress(ledger.securityIndex, target: 80)
        let components: [Double] = switch state.scenarioID {
        case "default":
            [
                stability,
                rangedVictoryProgress(ledger.tradeBalancePercentGDP, floor: -20, target: 0),
                risingVictoryProgress(Double(coreRegionCount - occupiedCoreCount), target: Double(coreRegionCount))
            ]
        case "fragmented-markets":
            [
                risingVictoryProgress(ledger.securityIndex, target: 75),
                risingVictoryProgress(ledger.nominalGDPTrillions, target: 15),
                risingVictoryProgress(Double(ledger.fiscalSpaceIndex), target: 60)
            ]
        case "resilience-decade":
            [
                stability,
                risingVictoryProgress(ledger.securityIndex, target: 85),
                fallingVictoryProgress(ledger.rebelControlPercent, target: 5)
            ]
        case "soviet-triumph":
            [
                stability,
                risingVictoryProgress(Double(state.worldTension), target: 80),
                risingVictoryProgress(Double(occupiedRivals), target: 2)
            ]
        case "pax-cybernetica":
            [
                risingVictoryProgress(ledger.securityIndex, target: 85),
                risingVictoryProgress(ledger.nominalGDPTrillions, target: 25),
                rangedVictoryProgress(ledger.tradeBalancePercentGDP, floor: -20, target: 2)
            ]
        case "solarpunk-dawn":
            [
                risingVictoryProgress(ledger.securityIndex, target: 85),
                fallingVictoryProgress(ledger.rebelControlPercent, target: 0.1),
                risingVictoryProgress(ledger.securityIndex, target: 80)
            ]
        default:
            [
                risingVictoryProgress(ledger.securityIndex, target: 85),
                risingVictoryProgress(ledger.securityIndex, target: 70),
                risingVictoryProgress(Double(100 - state.worldTension), target: 31)
            ]
        }

        return components.reduce(0, +) / Double(components.count) * 100
    }

    /// Country catalogs and map geometry use a few aliases (for example,
    /// XXK/KOS and PSE/PSX). Only one state may enter the victory race for each
    /// canonical actor, preferring the canonical geometry code when present.
    static func isCanonicalRivalRepresentative(forCode code: String, in state: NativeCampaignState) -> Bool {
        let canonicalCode = GeopoliticalMapData.canonicalCountryCode(code)
        let playerCode = GeopoliticalMapData.canonicalCountryCode(state.country.code)
        guard !canonicalCode.isEmpty, canonicalCode != "GLOBAL", canonicalCode != playerCode else { return false }

        let matchingCodes = state.aiCountryStates.keys.filter {
            GeopoliticalMapData.canonicalCountryCode($0) == canonicalCode
        }
        guard !matchingCodes.isEmpty else { return false }
        let representative = matchingCodes.min { lhs, rhs in
            if lhs == canonicalCode {
                return true
            }
            if rhs == canonicalCode {
                return false
            }
            return lhs < rhs
        }
        return representative == code
    }

    private static func risingVictoryProgress(_ value: Double, target: Double) -> Double {
        guard target > 0 else { return value >= target ? 1 : 0 }
        return max(0, min(1, value / target))
    }

    private static func rangedVictoryProgress(_ value: Double, floor: Double, target: Double) -> Double {
        guard target > floor else { return value >= target ? 1 : 0 }
        return max(0, min(1, (value - floor) / (target - floor)))
    }

    private static func fallingVictoryProgress(_ value: Double, target: Double) -> Double {
        let ceiling = 100.0
        guard target < ceiling else { return value <= target ? 1 : 0 }
        return max(0, min(1, (ceiling - value) / (ceiling - target)))
    }
}
