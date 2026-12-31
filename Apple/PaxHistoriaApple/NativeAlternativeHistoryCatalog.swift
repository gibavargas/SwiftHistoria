//
//  NativeAlternativeHistoryCatalog.swift
//  PaxHistoriaApple
//
//  Decodes the 500 canonical alternative-history events across 7 scenario arcs
//  from the bundled `alternative_history_events.json` pack and bridges them to
//  both Classic and Living World modes.
//

import Foundation
import OSLog

enum NativeAlternativeHistoryCatalog {
    private static let logger = Logger(subsystem: "com.gibavargas.SwiftHistoria", category: "EventCatalog")

    private static let scenariosByID: [String: [NativeCampaignEvent]] = {
        guard let url = bundleResourceURL(named: "alternative_history_events", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: [NativeCampaignEvent]].self, from: data)
        else {
            logger.error("Failed to load alternative_history_events.json from app/test bundles.")
            return [:]
        }
        return decoded
    }()

    static func bundleResourceURL(named name: String, withExtension ext: String) -> URL? {
        if let url = Bundle.main.url(forResource: name, withExtension: ext) {
            return url
        }
        for bundle in Bundle.allBundles where bundle != Bundle.main {
            if let url = bundle.url(forResource: name, withExtension: ext) {
                return url
            }
        }
        return nil
    }

    // MARK: - Scenario Arc Catalogs

    static let sovietTriumphEvents: [NativeCampaignEvent] = scenariosByID["soviet-triumph"] ?? []
    static let dividedSovereigntyEvents: [NativeCampaignEvent] = scenariosByID["divided-sovereignty"] ?? []
    static let doomsday1983Events: [NativeCampaignEvent] = scenariosByID["1983-doomsday"] ?? []
    static let resourceCrucibleEvents: [NativeCampaignEvent] = scenariosByID["resource-crucible"] ?? []
    static let paxCyberneticaEvents: [NativeCampaignEvent] = scenariosByID["pax-cybernetica"] ?? []
    static let solarpunkDawnEvents: [NativeCampaignEvent] = scenariosByID["solarpunk-dawn"] ?? []
    static let victoria3SystemicEvents: [NativeCampaignEvent] = scenariosByID["victoria3-systemic"] ?? []

    // MARK: - Master 500-Event Catalog

    static let events: [NativeCampaignEvent] = sovietTriumphEvents +
        dividedSovereigntyEvents +
        doomsday1983Events +
        resourceCrucibleEvents +
        paxCyberneticaEvents +
        solarpunkDawnEvents +
        victoria3SystemicEvents

    private static let eventsByIDLookup: [String: NativeCampaignEvent] = {
        var map = [String: NativeCampaignEvent](minimumCapacity: events.count)
        for event in events {
            map[event.id] = event
        }
        return map
    }()

    // MARK: - Query & Lookup Helpers

    /// Fast O(1) lookup of any event by its unique canonical ID, checking scenario arcs and country trees.
    static func event(byId id: String) -> NativeCampaignEvent? {
        if let event = eventsByIDLookup[id] {
            return event
        }
        return NativeCountryEventsCatalog.event(byId: id)
    }

    /// Retrieve all events belonging to a specific alternative history scenario.
    static func events(forScenario scenario: String) -> [NativeCampaignEvent] {
        switch scenario {
        case "soviet-triumph":
            sovietTriumphEvents
        case "divided-sovereignty":
            dividedSovereigntyEvents
        case "1983-doomsday":
            doomsday1983Events
        case "resource-crucible":
            resourceCrucibleEvents
        case "pax-cybernetica":
            paxCyberneticaEvents
        case "solarpunk-dawn":
            solarpunkDawnEvents
        default:
            victoria3SystemicEvents
        }
    }

    /// Retrieve all events targeting a specific country code or GLOBAL events,
    /// combining scenario-wide arcs with country-specific event trees.
    static func events(forCountry country: String) -> [NativeCampaignEvent] {
        let scenarioEvents = events.filter { event in
            event.strategicEffects.contains { $0.target == country || $0.target == "GLOBAL" }
        }
        let countryEvents = NativeCountryEventsCatalog.events(forCountryCode: country)
        return scenarioEvents + countryEvents
    }

    /// Evaluates candidate decision events for the current campaign state.
    /// Combines scenario candidates with country-specific candidates,
    /// filters out events already completed, and prioritizes active chains without deadlocking.
    static func candidateDecisions(state: NativeCampaignState) -> [NativeCampaignEvent] {
        let scenarioEvents = events(forScenario: state.scenarioID)
        let playerCountry = state.country.code
        let playerCountryName = state.country.name

        let filteredScenario = scenarioEvents.filter { event in
            let isTarget = event.strategicEffects.contains {
                $0.target == playerCountry || $0.target == playerCountryName || $0.target == "GLOBAL"
            }
            guard isTarget else { return false }
            return state.eventFlags[event.id] == nil
        }

        let countryCandidates = NativeCountryEventsCatalog.candidateDecisions(forCountry: playerCountry, state: state)

        let scenarioLeadsDirectly = filteredScenario.first?.strategicEffects.contains {
            $0.target == playerCountry || $0.target == playerCountryName
        } ?? false

        var combined: [NativeCampaignEvent] = []
        let maxCount = max(countryCandidates.count, filteredScenario.count)
        for i in 0 ..< maxCount {
            if scenarioLeadsDirectly {
                if i < filteredScenario.count {
                    combined.append(filteredScenario[i])
                }
                if i < countryCandidates.count {
                    combined.append(countryCandidates[i])
                }
            } else {
                if i < countryCandidates.count {
                    combined.append(countryCandidates[i])
                }
                if i < filteredScenario.count {
                    combined.append(filteredScenario[i])
                }
            }
        }

        if let requiredChain = state.eventFlags["next_chain"],
           !requiredChain.isEmpty,
           let matchedIndex = combined.firstIndex(where: { $0.id == requiredChain })
        {
            let matched = combined.remove(at: matchedIndex)
            combined.insert(matched, at: 0)
        }

        return combined
    }

    /// Bridges a NativeCampaignEvent into a NativeLivingWorldEngine LWDecisionEvent
    /// allowing full living world simulation mode integration with autonomous executive choices.
    static func livingWorldDecision(
        from event: NativeCampaignEvent,
        day: Int,
        targetCountry: String? = nil,
        language: NativeGameLanguage = .english
    ) -> LWDecisionEvent {
        let country = targetCountry ?? event.strategicEffects.first?.target ?? "GBR"
        let options: [LWDecisionOption] = (event.decisionOptions ?? []).map { opt in
            var treasuryDelta = 0.0
            var radicalsDelta = 0.0
            var stabilityDelta = 0.0
            var worldTensionDelta = 0.0

            switch opt.effectTrack {
            case .economicResilience:
                treasuryDelta = Double(opt.effectMagnitude) * 15.0
                stabilityDelta = Double(opt.effectMagnitude) * 0.04
            case .internalStability:
                radicalsDelta = Double(-opt.effectMagnitude) * 0.06
                stabilityDelta = Double(opt.effectMagnitude) * 0.08
            case .militaryReadiness:
                treasuryDelta = Double(-abs(opt.effectMagnitude)) * 10.0
                worldTensionDelta = Double(opt.effectMagnitude) * 0.05
            case .diplomaticLeverage:
                worldTensionDelta = Double(-opt.effectMagnitude) * 0.04
                stabilityDelta = Double(opt.effectMagnitude) * 0.03
            case .marketConfidence:
                treasuryDelta = Double(opt.effectMagnitude) * 20.0
                stabilityDelta = Double(opt.effectMagnitude) * 0.02
            case .securityAnxiety:
                radicalsDelta = Double(opt.effectMagnitude) * 0.05
                worldTensionDelta = Double(opt.effectMagnitude) * 0.04
            case .worldTension:
                worldTensionDelta = Double(opt.effectMagnitude) * 0.08
            }

            return LWDecisionOption(
                id: opt.id,
                label: opt.label,
                detail: opt.detail,
                treasuryDelta: treasuryDelta,
                radicalsDelta: radicalsDelta,
                stabilityDelta: stabilityDelta,
                worldTensionDelta: worldTensionDelta,
                nextChainedEventID: opt.nextChainedEventID,
                flagSet: opt.setFlag ?? "flag-\(opt.id)",
                mechanicCode: opt.effectTrack.mechanicCode
            )
        }

        let rarity: LWEventRarity = switch event.importance {
        case .severe: .legendary
        case .major: .rare
        case .minor: .common
        }

        let rawDecision = LWDecisionEvent(
            id: event.id,
            day: day,
            title: event.title,
            summary: event.description,
            countryCode: country,
            rarity: rarity,
            severity: event.importance == .severe ? 0.9 : (event.importance == .major ? 0.6 : 0.3),
            imageAssetName: event.imageAssetName,
            chainID: event.chainedEventID,
            options: options
        )
        return LWProse.localizeDecision(rawDecision, language: language)
    }
}
