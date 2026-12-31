import Foundation

enum NativeArmyKind: String, Codable, CaseIterable, Hashable, Identifiable, Sendable {
    case infantry
    case armor
    case air
    case naval

    var id: String {
        rawValue
    }

    var mapGlyph: String {
        switch self {
        case .infantry: "person.3.fill"
        case .armor: "shield.lefthalf.filled"
        case .air: "airplane"
        case .naval: "ferry.fill"
        }
    }
}

struct NativeArmySnapshot: Codable, Hashable, Identifiable, Sendable {
    var countryCode: String
    var currentRegionID: String
    var id: String
    var strength: Int
    var targetRegionID: String?
    var type: NativeArmyKind

    init(
        countryCode: String,
        currentRegionID: String,
        id: String = UUID().uuidString,
        strength: Int,
        targetRegionID: String? = nil,
        type: NativeArmyKind
    ) {
        self.countryCode = countryCode
        self.currentRegionID = currentRegionID
        self.id = id
        self.strength = max(1, strength)
        self.targetRegionID = targetRegionID
        self.type = type
    }

    static func militaryUnits(
        from armies: [NativeArmySnapshot],
        countryCode: String,
        fallback: [String: Int] = [:]
    ) -> [String: Int] {
        let countryArmies = armies.filter { $0.countryCode == countryCode }
        guard !countryArmies.isEmpty else { return fallback }
        var counts = fallback
        for kind in NativeArmyKind.allCases {
            let matching = countryArmies.filter { $0.type == kind }
            if !matching.isEmpty {
                counts[kind.rawValue] = matching.reduce(0) { $0 + max(0, $1.strength) }
            }
        }
        return counts
    }

    /// Synchronizes a country's map army snapshots with its per-branch military unit counts
    /// without collapsing branches or clamping large late-game forces.
    static func synchronizingArmies(
        _ armies: [NativeArmySnapshot],
        with units: [String: Int],
        countryCode: String,
        homeRegionID: String
    ) -> [NativeArmySnapshot] {
        let otherCountryArmies = armies.filter { $0.countryCode != countryCode }
        let existingByKind = Dictionary(
            armies
                .filter { $0.countryCode == countryCode }
                .map { ($0.type, $0) },
            uniquingKeysWith: { first, _ in first }
        )

        var syncedForCountry: [NativeArmySnapshot] = []
        for kind in NativeArmyKind.allCases {
            let count = max(0, units[kind.rawValue] ?? 0)
            guard count > 0 else { continue }
            if var existing = existingByKind[kind] {
                existing.strength = count
                syncedForCountry.append(existing)
            } else {
                syncedForCountry.append(
                    NativeArmySnapshot(
                        countryCode: countryCode,
                        currentRegionID: homeRegionID,
                        id: "army-\(countryCode)-\(kind.rawValue)-\(homeRegionID)",
                        strength: count,
                        type: kind
                    )
                )
            }
        }

        if syncedForCountry.isEmpty {
            let fallbackLocation = existingByKind[.infantry]?.currentRegionID ?? homeRegionID
            syncedForCountry.append(
                NativeArmySnapshot(
                    countryCode: countryCode,
                    currentRegionID: fallbackLocation,
                    id: "army-\(countryCode)-infantry-\(fallbackLocation)",
                    strength: 1,
                    type: .infantry
                )
            )
        }

        return otherCountryArmies + syncedForCountry
    }
}
