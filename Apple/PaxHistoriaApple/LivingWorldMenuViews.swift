import SwiftUI

// MARK: - Living World UI: War Room Atlas, Command Drawers, Telemetry & Decisions

/// Vic3-style main-menu commentary: reads the saved world (read-only) and
/// renders one line per notable country plus a world situation line.
struct LivingWorldMenuCommentary: View {
    let slot: Int

    private var savedWorld: LivingWorldState? {
        LivingWorldSession.load(slot: slot, directory: Self.defaultDirectory)
    }

    static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("SwiftHistoria", isDirectory: true)
            .appendingPathComponent("living-world", isDirectory: true)
    }

    var body: some View {
        if let world = savedWorld {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Image(systemName: world.wars.isEmpty ? "globe.europe.africa" : "flame.fill")
                        .font(.caption.weight(.bold))
                        .foregroundStyle(world.wars.isEmpty ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.threatRed)
                    Text(worldSituation(world).uppercased())
                        .font(NativeWarRoomTheme.labelFont(.caption, weight: .bold))
                        .tracking(0.8)
                        .foregroundStyle(world.wars.isEmpty ? NativeWarRoomTheme.brass : NativeWarRoomTheme.threatRed)
                    Spacer()
                    Text("SLOT \(slot)")
                        .font(NativeWarRoomTheme.labelFont(.caption2, weight: .semibold))
                        .foregroundStyle(NativeWarRoomTheme.mutedInk)
                }

                Rectangle()
                    .fill(NativeWarRoomTheme.brass.opacity(0.2))
                    .frame(height: 1)

                VStack(alignment: .leading, spacing: 5) {
                    ForEach(notableLines(world), id: \.self) { line in
                        HStack(alignment: .top, spacing: 6) {
                            Circle()
                                .fill(NativeWarRoomTheme.brass.opacity(0.65))
                                .frame(width: 4, height: 4)
                                .padding(.top, 5)
                            Text(line)
                                .font(NativeWarRoomTheme.bodyFont(.caption, weight: .regular))
                                .foregroundStyle(NativeWarRoomTheme.mutedInk)
                                .lineLimit(2)
                        }
                    }
                }
            }
            .padding(12)
            .warRoomDossier(
                borderColor: world.wars.isEmpty ? NativeWarRoomTheme.brass.opacity(0.32) : NativeWarRoomTheme.threatRed.opacity(0.45),
                cornerRadius: 10
            )
        }
    }

    private func worldSituation(_ world: LivingWorldState) -> String {
        let wars = world.wars.count
        let key: LWProseKey = wars > 0 ? .uiSituationWar : .uiSituationPeace
        return LWProse.string(key, language: world.language, ["date": world.today.stamp, "wars": "\(wars)"])
    }

    private func notableLines(_ world: LivingWorldState) -> [String] {
        let countries = world.countries.values
            .sorted { $0.gdpEstimate > $1.gdpEstimate }
            .prefix(5)
        let rng = LWRNG(worldSeed: world.worldSeed, dayIndex: world.dayIndex)
        return countries.map { country in
            LWBrainFactory.brain(for: country).commentary(world: world, country: country, language: world.language, rng: rng)
        }
    }
}

// MARK: - ISO <-> Living World Code Bridge

enum LWMapCodeBridge {
    private static let lwToISO: [String: String] = [
        "JAP": "JPN",
        "CHI": "CHN"
    ]

    private static let isoToLW: [String: String] = [
        "JPN": "JAP",
        "CHN": "CHI",
        "PSX": "PSE",
        "KOS": "XXK"
    ]

    static func toISO(_ lwCode: String) -> String {
        let upper = lwCode.uppercased()
        if let mapped = lwToISO[upper] {
            return mapped
        }
        return GeopoliticalMapData.canonicalCountryCode(upper)
    }

    static func flagAlpha3(for lwCode: String) -> String {
        switch lwCode.uppercased() {
        case "JAP": "JPN"
        case "CHI": "CHN"
        case "PSX": "PSE"
        case "KOS": "XXK"
        default: lwCode.uppercased()
        }
    }

    static func toLWCode(_ isoCode: String, in world: LivingWorldState) -> String? {
        let upper = isoCode.uppercased()
        if world.countries[upper] != nil {
            return upper
        }
        if let mapped = isoToLW[upper], world.countries[mapped] != nil {
            return mapped
        }
        let canonical = GeopoliticalMapData.canonicalCountryCode(upper)
        if world.countries[canonical] != nil {
            return canonical
        }
        if let mappedCanonical = isoToLW[canonical], world.countries[mappedCanonical] != nil {
            return mappedCanonical
        }
        return nil
    }
}

// MARK: - Map Lenses & Command Drawer Tabs

enum LWMapLens: String, CaseIterable, Identifiable {
    case diplomacy
    case livingStandard
    case warsAndFronts
    case industryAndGDP

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .diplomacy: "Diplomacy"
        case .livingStandard: "SOL"
        case .warsAndFronts: "Wars"
        case .industryAndGDP: "Industry"
        }
    }

    var systemImage: String {
        switch self {
        case .diplomacy: "handshake.fill"
        case .livingStandard: "heart.text.square.fill"
        case .warsAndFronts: "flame.fill"
        case .industryAndGDP: "gearshape.2.fill"
        }
    }
}

enum LWCommandTab: String, CaseIterable, Identifiable {
    case cabinet
    case market
    case powers
    case chronicle

    var id: String {
        rawValue
    }

    var title: String {
        switch self {
        case .cabinet: "Cabinet"
        case .market: "Market"
        case .powers: "Powers"
        case .chronicle: "Chronicle"
        }
    }

    var systemImage: String {
        switch self {
        case .cabinet: "building.columns.fill"
        case .market: "chart.line.uptrend.xyaxis"
        case .powers: "globe.europe.africa.fill"
        case .chronicle: "newspaper.fill"
        }
    }
}

// MARK: - Atlas Geometry Cache

enum LWAtlasGeometryCache {
    static let capitalByISO: [String: PopulatedPlace] = {
        var result: [String: PopulatedPlace] = [:]
        for city in GeopoliticalMapData.cities {
            let iso = GeopoliticalMapData.canonicalCountryCode(city.countryCode)
            if let existing = result[iso] {
                if city.isCapital, !existing.isCapital {
                    result[iso] = city
                } else if city.isCapital == existing.isCapital, city.population > existing.population {
                    result[iso] = city
                }
            } else {
                result[iso] = city
            }
        }
        return result
    }()

    static let centerByISO: [String: CGPoint] = {
        var result: [String: CGPoint] = [:]
        for (iso, regions) in GeopoliticalMapData.regionsByCountry {
            let canonical = GeopoliticalMapData.canonicalCountryCode(iso)
            if let cap = capitalByISO[canonical] {
                result[canonical] = cap.coordinate
            } else if let largest = regions.max(by: {
                ($0.path.boundingRect.width * $0.path.boundingRect.height) < ($1.path.boundingRect.width * $1.path.boundingRect.height)
            }) {
                result[canonical] = largest.center
            }
        }
        for (iso, city) in capitalByISO where result[iso] == nil {
            result[iso] = city.coordinate
        }
        return result
    }()

    static func mapCenter(forLWCode lwCode: String) -> CGPoint? {
        let iso = LWMapCodeBridge.toISO(lwCode)
        return centerByISO[iso] ?? capitalByISO[iso]?.coordinate
    }

    static func hasMapGeometry(forLWCode lwCode: String) -> Bool {
        let iso = LWMapCodeBridge.toISO(lwCode)
        return !GeopoliticalMapData.regions(forCountryCode: iso).isEmpty
    }
}
