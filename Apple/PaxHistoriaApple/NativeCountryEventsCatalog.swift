//
//  NativeCountryEventsCatalog.swift
//  PaxHistoriaApple
//
//  Decodes the 1,200 canonical flagship country events (12 powers x 100 events)
//  from `country_events.json` and dynamically synthesizes 100-event policy trees
//  for every remaining sovereign nation in `CountryCatalog.all`.
//

import Foundation
import OSLog

enum NativeCountryEventsCatalog {
    private static let logger = Logger(subsystem: "com.gibavargas.SwiftHistoria", category: "CountryEventCatalog")

    private static let flagshipByCode: [String: [NativeCampaignEvent]] = {
        guard let url = NativeAlternativeHistoryCatalog.bundleResourceURL(named: "country_events", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([String: [NativeCampaignEvent]].self, from: data)
        else {
            logger.error("Failed to load country_events.json from app/test bundles.")
            return [:]
        }
        return decoded
    }()

    // MARK: - Flagship Country Event Arrays (100 events each)

    static let brazilEvents: [NativeCampaignEvent] = flagshipByCode["BRA"] ?? []
    static let unitedStatesEvents: [NativeCampaignEvent] = flagshipByCode["USA"] ?? []
    static let unitedKingdomEvents: [NativeCampaignEvent] = flagshipByCode["GBR"] ?? []
    static let franceEvents: [NativeCampaignEvent] = flagshipByCode["FRA"] ?? []
    static let germanyEvents: [NativeCampaignEvent] = flagshipByCode["DEU"] ?? []
    static let italyEvents: [NativeCampaignEvent] = flagshipByCode["ITA"] ?? []
    static let russiaEvents: [NativeCampaignEvent] = flagshipByCode["RUS"] ?? []
    static let chinaEvents: [NativeCampaignEvent] = flagshipByCode["CHN"] ?? []
    static let japanEvents: [NativeCampaignEvent] = flagshipByCode["JPN"] ?? []
    static let indiaEvents: [NativeCampaignEvent] = flagshipByCode["IND"] ?? []
    static let southAfricaEvents: [NativeCampaignEvent] = flagshipByCode["ZAF"] ?? []
    static let australiaEvents: [NativeCampaignEvent] = flagshipByCode["AUS"] ?? []

    // MARK: - Master 1,200 Country Events Collection

    static let allEvents: [NativeCampaignEvent] = brazilEvents +
        unitedStatesEvents +
        unitedKingdomEvents +
        franceEvents +
        germanyEvents +
        italyEvents +
        russiaEvents +
        chinaEvents +
        japanEvents +
        indiaEvents +
        southAfricaEvents +
        australiaEvents

    private static let eventsByIDLookup: [String: NativeCampaignEvent] = {
        var map = [String: NativeCampaignEvent](minimumCapacity: allEvents.count)
        for event in allEvents {
            map[event.id] = event
        }
        return map
    }()

    private static let countryEventsMap: [String: [NativeCampaignEvent]] = [
        "BRA": brazilEvents,
        "USA": unitedStatesEvents,
        "GBR": unitedKingdomEvents,
        "FRA": franceEvents,
        "DEU": germanyEvents,
        "ITA": italyEvents,
        "RUS": russiaEvents,
        "SOV": russiaEvents,
        "CHN": chinaEvents,
        "CHI": chinaEvents,
        "JPN": japanEvents,
        "JAP": japanEvents,
        "IND": indiaEvents,
        "ZAF": southAfricaEvents,
        "AUS": australiaEvents
    ]

    // MARK: - Query & Lookup Helpers

    private nonisolated(unsafe) static var dynamicEventsCache: [String: [NativeCampaignEvent]] = [:]
    private static let cacheLock = NSLock()

    /// Checks if a country code is one of the 12 handcrafted flagship powers.
    static func isFlagshipCountry(_ code: String) -> Bool {
        countryEventsMap[code.uppercased()] != nil
    }

    /// Fast O(1) lookup of any country event by its unique canonical ID.
    static func event(byId id: String) -> NativeCampaignEvent? {
        if let existing = eventsByIDLookup[id] {
            return existing
        }
        if id.hasPrefix("evt-") {
            let parts = id.components(separatedBy: "-")
            if parts.count >= 2 {
                let code = parts[1].uppercased()
                let countryEvents = events(forCountryCode: code)
                return countryEvents.first { $0.id == id }
            }
        }
        return nil
    }

    /// Retrieve all 100 unique events belonging to a specific country code.
    /// Returns the bespoke JSON pack for the 12 flagship powers, or dynamically
    /// synthesizes a deterministic 100-event tree for any remaining country.
    static func events(forCountryCode code: String) -> [NativeCampaignEvent] {
        let upper = code.uppercased()
        if let existing = countryEventsMap[upper] {
            return existing
        }

        cacheLock.lock()
        defer { cacheLock.unlock() }

        if let cached = dynamicEventsCache[upper] {
            return cached
        }

        let generated = generateCountryEvents(forCode: upper)
        dynamicEventsCache[upper] = generated
        return generated
    }

    /// Evaluates candidate decision events for a country's current campaign state.
    static func candidateDecisions(forCountry countryCode: String, state: NativeCampaignState) -> [NativeCampaignEvent] {
        let countryEvents = events(forCountryCode: countryCode)
        let uncompleted = countryEvents.filter { event in
            state.eventFlags[event.id] == nil
        }
        if let requiredChain = state.eventFlags["next_chain"],
           !requiredChain.isEmpty,
           let matched = uncompleted.first(where: { $0.id == requiredChain })
        {
            return [matched] + uncompleted.filter { $0.id != requiredChain }
        }
        return uncompleted
    }

    private struct EventThemeTemplate {
        let title: String
        let desc: String
        let track: NativeStrategicTrack
        let secondaryTrack: NativeStrategicTrack
        let image: String
        let importance: NativeEventImportance
    }

    private static let eventThemes: [EventThemeTemplate] = [
        EventThemeTemplate(title: "Sovereign Bond Consolidation", desc: "State-backed fiscal syndication stabilizes foreign reserve backing.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventBreadRiots", importance: .major),
        EventThemeTemplate(title: "Deepwater Port Logistics Expansion", desc: "Commercial shipping berths are upgraded with high-throughput cranes.", track: .marketConfidence, secondaryTrack: .economicResilience, image: "EventResourceCrisis", importance: .minor),
        EventThemeTemplate(title: "National Rail Electrification Corridor", desc: "Transit authorities modernize freight rail lines to reduce diesel reliance.", track: .economicResilience, secondaryTrack: .internalStability, image: "EventResourceCrisis", importance: .major),
        EventThemeTemplate(title: "Critical Energy Import Tariffs", desc: "Emergency protective levies insulate municipal grid operators from price shocks.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventResourceCrisis", importance: .major),
        EventThemeTemplate(title: "Constitutional Decentralization Accord", desc: "Regional assemblies demand devolved fiscal powers to fund infrastructure.", track: .internalStability, secondaryTrack: .diplomaticLeverage, image: "EventFashodaCrisis", importance: .severe),
        EventThemeTemplate(title: "Domestic Industrial Labor Compact", desc: "Tripartite negotiations between syndicates and employers establish wage corridors.", track: .marketConfidence, secondaryTrack: .internalStability, image: "EventBreadRiots", importance: .major),
        EventThemeTemplate(title: "Maritime Customs Enforcement Surge", desc: "Naval patrol cutters intercept contraband and protect exclusive economic zones.", track: .securityAnxiety, secondaryTrack: .militaryReadiness, image: "EventFashodaCrisis", importance: .minor),
        EventThemeTemplate(title: "Banking Capital Reserve Overhaul", desc: "Central bank authorities raise capital adequacy ratios to deter speculative runs.", track: .marketConfidence, secondaryTrack: .economicResilience, image: "EventBreadRiots", importance: .major),
        EventThemeTemplate(title: "Judicial Oversight Anti-Graft Commission", desc: "Independent prosecutors target procurement kickbacks across state contractors.", track: .internalStability, secondaryTrack: .securityAnxiety, image: "EventSovietCoup", importance: .major),
        EventThemeTemplate(title: "Public Telecommunications Modernization", desc: "Fiber backbone links connect regional secondary cities to state networks.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Strategic Grain Storage Facilities", desc: "State food logistics boards construct climate-controlled granaries.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventBreadRiots", importance: .major),
        EventThemeTemplate(title: "Municipal Water Desalination Initiative", desc: "Coastal provinces contract desalination facilities to insulate municipal water grids.", track: .economicResilience, secondaryTrack: .internalStability, image: "EventResourceCrisis", importance: .major),
        EventThemeTemplate(title: "Public Hospital Medicine Stockpiling", desc: "Healthcare ministries procure essential antibiotic and vaccine reserves.", track: .internalStability, secondaryTrack: .securityAnxiety, image: "EventBreadRiots", importance: .minor),
        EventThemeTemplate(title: "Civil Defense Preparedness Drills", desc: "State emergency agencies conduct nationwide logistical mobilization drills.", track: .securityAnxiety, secondaryTrack: .militaryReadiness, image: "EventSovietCoup", importance: .minor),
        EventThemeTemplate(title: "Export Trade Diversification Compact", desc: "Commercial envoys ink bilateral tariff reductions with emerging consumer markets.", track: .diplomaticLeverage, secondaryTrack: .marketConfidence, image: "EventFashodaCrisis", importance: .major),
        EventThemeTemplate(title: "Mineral Extraction Royalty Reforms", desc: "Finance ministries renegotiate sovereign mining contracts to increase public revenue.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventResourceCrisis", importance: .severe),
        EventThemeTemplate(title: "Technical University Apprenticeship Grants", desc: "Vocational polytechnics receive equipment subsidies to train advanced machinists.", track: .economicResilience, secondaryTrack: .internalStability, image: "EventBreadRiots", importance: .minor),
        EventThemeTemplate(title: "Coastal Barrier Flood Defenses", desc: "Engineers reinforce estuary dikes to withstand severe storm surges.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventResourceCrisis", importance: .major),
        EventThemeTemplate(title: "National Demographics and Land Registry", desc: "Cadastral authorities digitize land titles to clarify property ownership.", track: .marketConfidence, secondaryTrack: .internalStability, image: "EventSovietCoup", importance: .minor),
        EventThemeTemplate(title: "Cross-Border Security Liaison Summit", desc: "Neighboring states sign joint intelligence and customs liaison protocols.", track: .diplomaticLeverage, secondaryTrack: .securityAnxiety, image: "EventFashodaCrisis", importance: .major),
        EventThemeTemplate(title: "Critical Rare Earth Concessions", desc: "State mineral boards open extraction tenders for battery-grade minerals.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventResourceCrisis", importance: .major),
        EventThemeTemplate(title: "National Telecom 5G Spectrum Auction", desc: "Communications ministries allocate high-frequency bandwidth for industry.", track: .marketConfidence, secondaryTrack: .economicResilience, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Cybersecurity Defense Doctrine", desc: "Military commanders establish a specialized cyber warfare command center.", track: .securityAnxiety, secondaryTrack: .militaryReadiness, image: "EventCyberBlackout", importance: .severe),
        EventThemeTemplate(title: "Indigenous Defense Manufacturing Initiative", desc: "Ordnance factories tool up domestic small arms and armored vehicle production.", track: .militaryReadiness, secondaryTrack: .securityAnxiety, image: "EventSovietCoup", importance: .major),
        EventThemeTemplate(title: "Solar Mega-Basin Tenders", desc: "Arid interior lands are leased for utility-scale photovoltaic generation.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "Central Bank Digital Clearing Trial", desc: "The monetary authority launches pilot sovereign digital payment channels.", track: .marketConfidence, secondaryTrack: .economicResilience, image: "EventCyberBlackout", importance: .major),
        EventThemeTemplate(title: "Industrial Robotics Capital Subsidies", desc: "Factory automation tax credits accelerate robotic integration on assembly lines.", track: .economicResilience, secondaryTrack: .internalStability, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Regional Free Trade Tariff Reductions", desc: "Cross-border customs harmonizations lower agricultural and component duties.", track: .diplomaticLeverage, secondaryTrack: .marketConfidence, image: "EventFashodaCrisis", importance: .major),
        EventThemeTemplate(title: "Exclusive Maritime Zone Patrols", desc: "Offshore patrol vessels monitor foreign fishing fleets and seabed surveys.", track: .securityAnxiety, secondaryTrack: .militaryReadiness, image: "EventFashodaCrisis", importance: .minor),
        EventThemeTemplate(title: "National Emergency Fuel Reserve Expansion", desc: "Salt cavern storage facilities are filled with refined distillate reserves.", track: .economicResilience, secondaryTrack: .securityAnxiety, image: "EventResourceCrisis", importance: .severe),
        EventThemeTemplate(title: "Aerospace Precision Component Fabricators", desc: "Specialty alloy foundries produce precision forgings for civil aviation.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Pharmaceutical Active Ingredient Independence", desc: "Domestic chemical plants produce precursor compounds for critical antibiotics.", track: .internalStability, secondaryTrack: .securityAnxiety, image: "EventBreadRiots", importance: .major),
        EventThemeTemplate(title: "Regional Anti-Smuggling Maritime Taskforce", desc: "Coast guard cutters coordinate radar sweeps against maritime illicit transit.", track: .securityAnxiety, secondaryTrack: .diplomaticLeverage, image: "EventFashodaCrisis", importance: .minor),
        EventThemeTemplate(title: "Container Terminal Automation Systems", desc: "Gantry cranes and container yards install automated sorting systems.", track: .marketConfidence, secondaryTrack: .economicResilience, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Quantum Cryptography Laboratory Grants", desc: "University researchers demonstrate quantum key distribution for defense data.", track: .securityAnxiety, secondaryTrack: .militaryReadiness, image: "EventCyberBlackout", importance: .severe),
        EventThemeTemplate(title: "Subsea Fiber Landing Redundancy", desc: "Telecommunications consortiums anchor secondary undersea data cables.", track: .economicResilience, secondaryTrack: .securityAnxiety, image: "EventCyberBlackout", importance: .major),
        EventThemeTemplate(title: "Sovereign Wealth Fund Capitalization", desc: "Export surplus revenue is invested into sovereign diversified asset portfolios.", track: .marketConfidence, secondaryTrack: .economicResilience, image: "EventResourceCrisis", importance: .major),
        EventThemeTemplate(title: "Catastrophic Weather Insurance Pool", desc: "State re-insurance facilities underwrite agricultural drought protections.", track: .internalStability, secondaryTrack: .marketConfidence, image: "EventResourceCrisis", importance: .minor),
        EventThemeTemplate(title: "Armed Forces Reserve Mobilization Overhaul", desc: "Territorial defense reserves receive modernized logistics and communications gear.", track: .militaryReadiness, secondaryTrack: .securityAnxiety, image: "EventSovietCoup", importance: .major),
        EventThemeTemplate(title: "Bilateral Currency Swap Agreement", desc: "Central banks sign bilateral currency swap lines to bypass third-party clearing.", track: .diplomaticLeverage, secondaryTrack: .economicResilience, image: "EventFashodaCrisis", importance: .severe),
        EventThemeTemplate(title: "Green Hydrogen Export Pipeline", desc: "Industrial consortia break ground on pressurized hydrogen transit lines.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "Algorithmic Public Administration Tenders", desc: "Automated intake systems expedite citizen permits and tax filings.", track: .marketConfidence, secondaryTrack: .internalStability, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Sovereign Carbon Credit Exchange", desc: "A national registry benchmarks industrial emissions offsets.", track: .marketConfidence, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "Grid-Scale Battery Storage Rollout", desc: "Lithium-iron-phosphate battery arrays stabilize fluctuating wind and solar grids.", track: .economicResilience, secondaryTrack: .internalStability, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "High-Speed Intercity Maglev Corridor", desc: "Transportation planners approve preliminary tunneling for high-speed transit.", track: .economicResilience, secondaryTrack: .internalStability, image: "EventResourceCrisis", importance: .severe),
        EventThemeTemplate(title: "Controlled-Environment Vertical Agriculture", desc: "Urban hydroponic towers produce leafy crops near major metropolitan centers.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .minor),
        EventThemeTemplate(title: "Automated Heavy Freight Rail Bypass", desc: "Autonomous freight locomotives run on dedicated freight bypasses.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventResourceCrisis", importance: .minor),
        EventThemeTemplate(title: "Autonomous Drone Reconnaissance Doctrine", desc: "Defense forces deploy high-endurance surveillance drone squadrons.", track: .militaryReadiness, secondaryTrack: .securityAnxiety, image: "EventCyberBlackout", importance: .major),
        EventThemeTemplate(title: "Orbital Earth Observation Constellation", desc: "Low-earth-orbit micro-satellites monitor watershed and soil moisture levels.", track: .securityAnxiety, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .minor),
        EventThemeTemplate(title: "Aquifer Replenishment Watershed Compact", desc: "Water boards mandate agricultural runoff recharge into depleted aquifers.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventResourceCrisis", importance: .severe),
        EventThemeTemplate(title: "Rural Broadband Parity Infrastructure", desc: "Satellite uplinks and microwave relays connect isolated rural farming communes.", track: .economicResilience, secondaryTrack: .internalStability, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Biotechnology Agricultural Genome Tenders", desc: "State agronomy institutes release drought-resilient grain cultivars.", track: .economicResilience, secondaryTrack: .internalStability, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "Synthetic Building Material Standards", desc: "Building codes incentivize timber composites and low-carbon cement.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .minor),
        EventThemeTemplate(title: "Strategic Semiconductor Packaging Foundry", desc: "Domestic cleanrooms package critical microchips for automotive and industrial uses.", track: .economicResilience, secondaryTrack: .securityAnxiety, image: "EventCyberBlackout", importance: .severe),
        EventThemeTemplate(title: "Offshore Wind Mega-Cluster Array", desc: "Deep-water floating wind turbines feed gigawatts into coastal industrial zones.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "Automated Customs Clearance Portals", desc: "AI-assisted cargo x-ray scanners inspect container shipments in real time.", track: .marketConfidence, secondaryTrack: .securityAnxiety, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Decentralized Community Microgrids", desc: "Municipalities install islandable microgrids with dedicated battery backups.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .minor),
        EventThemeTemplate(title: "Sovereign Artificial Intelligence Taskforce", desc: "State compute clusters train open foundation models for government operations.", track: .securityAnxiety, secondaryTrack: .economicResilience, image: "EventCyberBlackout", importance: .severe),
        EventThemeTemplate(title: "Emergency Antibiotic Synthesis Depots", desc: "Modular biomanufacturing hubs produce pharmaceutical batches on short notice.", track: .internalStability, secondaryTrack: .securityAnxiety, image: "EventBreadRiots", importance: .minor),
        EventThemeTemplate(title: "Heavy Industrial Alloy Smelting Expansion", desc: "Electric arc furnaces produce specialized titanium and steel alloys.", track: .economicResilience, secondaryTrack: .militaryReadiness, image: "EventResourceCrisis", importance: .major),
        EventThemeTemplate(title: "Tidal Surge Geo-Barrier Defense", desc: "Massive hydraulic floodgates protect metropolitan river deltas from sea-level rises.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventResourceCrisis", importance: .severe),
        EventThemeTemplate(title: "Non-Aligned Security Consultation Pact", desc: "Sovereign nations formalize mutual logistics support without foreign military bases.", track: .diplomaticLeverage, secondaryTrack: .securityAnxiety, image: "EventFashodaCrisis", importance: .major),
        EventThemeTemplate(title: "Extreme Heat Agricultural Mitigation", desc: "Shade-canopy solar arrays protect livestock and orchards from heat dome events.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .minor),
        EventThemeTemplate(title: "Next-Generation Semiconductor Lithography Lab", desc: "Research consortia assemble advanced ultraviolet lithography prototypes.", track: .economicResilience, secondaryTrack: .securityAnxiety, image: "EventCyberBlackout", importance: .severe),
        EventThemeTemplate(title: "Post-Quantum Defense Cryptography Rollout", desc: "Military and intelligence communications transition to lattice-based ciphers.", track: .securityAnxiety, secondaryTrack: .militaryReadiness, image: "EventCyberBlackout", importance: .severe),
        EventThemeTemplate(title: "Industrial Seawater Desalination Complex", desc: "Thermal desalination plants supply industrial chemical parks with pure water.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventResourceCrisis", importance: .major),
        EventThemeTemplate(title: "Equatorial Spaceport Rocketry Expansion", desc: "Orbital launch facilities expand pad capacity for commercial satellite networks.", track: .economicResilience, secondaryTrack: .diplomaticLeverage, image: "EventSolarpunkDawn", importance: .minor),
        EventThemeTemplate(title: "Autonomous Port Logistics Shuttles", desc: "Driverless electric trucks shuttle containers between maritime berths and railheads.", track: .marketConfidence, secondaryTrack: .economicResilience, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Trans-Provincial Biodiversity Corridors", desc: "Protected wildlife reforestation strips bridge fragmented ecological preserves.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "Rare Earth Chemical Separation Facility", desc: "Refineries process raw monazite sands into magnet-grade neodymium oxide.", track: .economicResilience, secondaryTrack: .securityAnxiety, image: "EventResourceCrisis", importance: .severe),
        EventThemeTemplate(title: "Global Pathogen Early-Warning Network", desc: "Metropolitan sewage monitoring detects biological mutations before outbreaks spread.", track: .internalStability, secondaryTrack: .securityAnxiety, image: "EventBreadRiots", importance: .minor),
        EventThemeTemplate(title: "Deepwater Naval Drydock Modernization", desc: "State shipyards commission automated graving docks for naval frigate maintenance.", track: .militaryReadiness, secondaryTrack: .securityAnxiety, image: "EventSovietCoup", importance: .major),
        EventThemeTemplate(title: "Hydrogen-Direct-Reduced Green Steel Mill", desc: "Blast furnaces transition to green hydrogen for zero-carbon structural steel.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "Autonomous Disaster Evacuation Drones", desc: "Heavy-lift electric quadcopters deliver medicine to flood-isolated districts.", track: .internalStability, secondaryTrack: .securityAnxiety, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Sovereign Debt Repatriation Initiative", desc: "The treasury retires foreign-denominated sovereign bonds using currency reserves.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventBreadRiots", importance: .severe),
        EventThemeTemplate(title: "Regional Electricity Interconnection Cable", desc: "Subsea high-voltage direct current lines balance peak power across borders.", track: .diplomaticLeverage, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "Sovereign Cloud Data Sovereign Mandate", desc: "Government departments migrate public records to air-gapped sovereign server vaults.", track: .securityAnxiety, secondaryTrack: .economicResilience, image: "EventCyberBlackout", importance: .severe),
        EventThemeTemplate(title: "Space Situational Awareness Radar", desc: "Phased-array radar installations track orbital debris and low-orbit satellites.", track: .securityAnxiety, secondaryTrack: .militaryReadiness, image: "EventSovietCoup", importance: .minor),
        EventThemeTemplate(title: "Advanced Precision Mechatronics Guilds", desc: "Industry guilds establish apprentice standards for advanced robotics mechanics.", track: .economicResilience, secondaryTrack: .internalStability, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Arctic-Maritime Transit Protocol Accord", desc: "Polar states negotiate safe passage lanes and environmental cleanup bonds.", track: .diplomaticLeverage, secondaryTrack: .worldTension, image: "EventFashodaCrisis", importance: .severe),
        EventThemeTemplate(title: "Magnetic Confinement Fusion Pilot Reactor", desc: "Consortium scientists initiate plasma ignition tests on an experimental tokamak.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventSolarpunkDawn", importance: .severe),
        EventThemeTemplate(title: "Carbon-Negative Construction Standards", desc: "Municipalities mandate carbon-sequestering biocomposite structural beams.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .minor),
        EventThemeTemplate(title: "Predictive Autonomous Public Health", desc: "Municipal algorithms forecast hospital bed demand and allocate emergency supplies.", track: .internalStability, secondaryTrack: .marketConfidence, image: "EventCyberBlackout", importance: .minor),
        EventThemeTemplate(title: "Bioregional River Basin Restoration", desc: "Dams are decommissioned and floodplains returned to natural seasonal wetlands.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "Sovereign Non-Dollar Barter Clearinghouse", desc: "Export cartels settle commodity shipments using gold-backed electronic credits.", track: .diplomaticLeverage, secondaryTrack: .economicResilience, image: "EventResourceCrisis", importance: .severe),
        EventThemeTemplate(title: "Quantum Gravimetric Mineral Prospecting", desc: "Airborne quantum gravity sensors map deep-seated mineral deposits without drilling.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventResourceCrisis", importance: .minor),
        EventThemeTemplate(title: "Orbital Zero-Gravity Biomanufacturing Lab", desc: "Automated orbital capsules crystallize high-purity pharmaceutical proteins.", track: .economicResilience, secondaryTrack: .diplomaticLeverage, image: "EventSolarpunkDawn", importance: .minor),
        EventThemeTemplate(title: "Direct-Democratic Civic Assembly Framework", desc: "Sortition-selected citizen councils deliberate and ratify major urban rezonings.", track: .internalStability, secondaryTrack: .marketConfidence, image: "EventBreadRiots", importance: .major),
        EventThemeTemplate(title: "Circular Industrial Materials Reclamation", desc: "Automated shredding and separation plants recycle 98% of retired electronics.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventResourceCrisis", importance: .minor),
        EventThemeTemplate(title: "Global Ecological Restoration Compact", desc: "International envoys sign binding reforestation targets and watershed treaties.", track: .diplomaticLeverage, secondaryTrack: .worldTension, image: "EventSolarpunkDawn", importance: .severe),
        EventThemeTemplate(title: "Supercritical Geothermal Energy Project", desc: "Deep drilling rigs tap supercritical magma heat to power clean baseload electricity.", track: .economicResilience, secondaryTrack: .marketConfidence, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "Robotic Deep-Seam Mineral Extraction", desc: "Remote-controlled robotic boreholes extract copper deposits beneath mountain ranges.", track: .economicResilience, secondaryTrack: .securityAnxiety, image: "EventResourceCrisis", importance: .major),
        EventThemeTemplate(title: "National Civic Service Reconstitution", desc: "Youth cohorts complete civil defense, ecological restoration, and paramedic training.", track: .internalStability, secondaryTrack: .securityAnxiety, image: "EventSovietCoup", importance: .minor),
        EventThemeTemplate(title: "Autonomous Interlocking Air Defense Shield", desc: "Directed-energy laser batteries and kinetic interceptors guard critical airspace.", track: .militaryReadiness, secondaryTrack: .securityAnxiety, image: "EventSovietCoup", importance: .severe),
        EventThemeTemplate(title: "National Sovereign Data Repository", desc: "Decentralized cryptographic archives store historical and scientific data permanently.", track: .securityAnxiety, secondaryTrack: .internalStability, image: "EventCyberBlackout", importance: .major),
        EventThemeTemplate(title: "Automated Cellular Agriculture Facilities", desc: "Fermentation bioreactors synthesize nutrient-dense proteins for emergency food reserves.", track: .internalStability, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .minor),
        EventThemeTemplate(title: "Technological Sovereignty National Charter", desc: "Parliament passes binding mandates requiring domestic production of critical tech.", track: .securityAnxiety, secondaryTrack: .economicResilience, image: "EventCyberBlackout", importance: .severe),
        EventThemeTemplate(title: "Trans-Continental Green Energy Superhighway", desc: "Ultra-high-voltage direct current lines transport solar power between continents.", track: .diplomaticLeverage, secondaryTrack: .economicResilience, image: "EventSolarpunkDawn", importance: .major),
        EventThemeTemplate(title: "Atmospheric Methane Sequestration Array", desc: "Industrial catalytic oxidizers decompose ambient methane near landfill and oil facilities.", track: .internalStability, secondaryTrack: .worldTension, image: "EventSolarpunkDawn", importance: .minor),
        EventThemeTemplate(title: "Centennial Sovereign Renaissance Accords", desc: "The nation celebrates a century of resilience, sovereign self-determination, and stability.", track: .internalStability, secondaryTrack: .diplomaticLeverage, image: "EventSolarpunkDawn", importance: .severe)
    ]

    private static func generateCountryEvents(forCode upper: String) -> [NativeCampaignEvent] {
        let lower = upper.lowercased()
        let countryName = CountryCatalog.all.first { $0.code == upper }?.name ?? upper
        let stateVerbs = [
            "Direct Sovereign Credit to",
            "Enact National Charter for",
            "Mobilize State Capacity for",
            "Authorize Executive Mandate on",
            "Capitalize Public Authority for"
        ]
        let partnerVerbs = [
            "Charter Commercial Syndicate for",
            "Open Multilateral Clearing on",
            "License Regional Consortium for",
            "Co-Finance Private Tenders on",
            "Broker Stakeholder Compact on"
        ]

        var list: [NativeCampaignEvent] = []
        list.reserveCapacity(100)

        for (index, theme) in eventThemes.enumerated() {
            let num = index + 1
            let id = "evt-\(lower)-\(String(format: "%03d", num))"
            let year = 2010 + (index * 35) / 100
            let month = 1 + (index * 7) % 12
            let day = 1 + (index * 13) % 28
            let date = String(format: "%04d-%02d-%02d", year, month, day)

            let chainNext: String? = (num % 5 != 0) ? "evt-\(lower)-\(String(format: "%03d", num + 1))" : nil
            let verbA = stateVerbs[index % stateVerbs.count]
            let verbB = partnerVerbs[index % partnerVerbs.count]
            let loweredDesc = theme.desc.prefix(1).lowercased() + theme.desc.dropFirst()

            let event = NativeCampaignEvent(
                date: date,
                description: "\(countryName): \(theme.desc) Executive council directs emergency policy formulation to secure long-term sovereign autonomy.",
                id: id,
                importance: theme.importance,
                kind: .action,
                linkedActionIDs: [],
                notable: true,
                playerRelated: true,
                strategicEffects: [
                    NativeStrategicEffect(
                        date: date,
                        eventId: id,
                        id: "\(id)-effect",
                        magnitude: 8,
                        summary: "\(countryName) adapts to \(theme.title.lowercased()) with structural policy reforms.",
                        target: upper,
                        track: theme.track
                    )
                ],
                title: "\(countryName): \(theme.title)",
                hexLeverCode: nil,
                imageAssetName: theme.image,
                decisionOptions: [
                    NativeEventDecisionOption(
                        id: "\(id)-opt-a",
                        label: "\(verbA) \(theme.title)",
                        detail: "Commit \(countryName)'s central treasury and ministries to execute \(theme.title.lowercased()) while \(loweredDesc)",
                        effectTrack: theme.track,
                        effectMagnitude: 10,
                        secondaryEffects: [
                            NativeDecisionEffect(track: theme.secondaryTrack, magnitude: 4)
                        ],
                        nextChainedEventID: chainNext,
                        setFlag: "flag-\(id)-a"
                    ),
                    NativeEventDecisionOption(
                        id: "\(id)-opt-b",
                        label: "\(verbB) \(theme.title)",
                        detail: "Coordinate \(countryName)'s commercial syndicates and regional partners around \(theme.title.lowercased()) while \(loweredDesc)",
                        effectTrack: .marketConfidence,
                        effectMagnitude: 8,
                        secondaryEffects: [
                            NativeDecisionEffect(
                                track: theme.track == .marketConfidence ? theme.secondaryTrack : theme.track,
                                magnitude: 3
                            )
                        ],
                        nextChainedEventID: chainNext,
                        setFlag: "flag-\(id)-b"
                    )
                ],
                chainedEventID: chainNext
            )
            list.append(event)
        }

        return list
    }
}
