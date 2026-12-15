import SwiftUI

// MARK: - Click-on-Country Dossier Overlay

struct LWCountryDossierCard: View {
    let country: LWCountry
    let world: LivingWorldState
    let playerCountryCode: String
    let onClose: () -> Void
    let onDeclareWar: () -> Void
    let onProposeAlliance: () -> Void

    private var isPlayer: Bool {
        country.code == playerCountryCode
    }

    private var playerCountry: LWCountry? {
        world.countries[playerCountryCode]
    }

    private var activePactsWithPlayer: [LWPact] {
        world.pacts.filter {
            ($0.a == playerCountryCode && $0.b == country.code) ||
                ($0.b == playerCountryCode && $0.a == country.code)
        }
    }

    private var isAlliedWithPlayer: Bool {
        activePactsWithPlayer.contains { $0.kind == .alliance }
    }

    private var isAtWarWithPlayer: Bool {
        world.wars.contains {
            ($0.attacker == playerCountryCode && $0.defender == country.code) ||
                ($0.defender == playerCountryCode && $0.attacker == country.code)
        }
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 12) {
                // Header
                HStack(alignment: .top, spacing: 10) {
                    NativeCountryStandard(countryCode: LWMapCodeBridge.flagAlpha3(for: country.code), size: 36)

                    VStack(alignment: .leading, spacing: 3) {
                        HStack(spacing: 6) {
                            Text(country.name)
                                .font(NativeWarRoomTheme.displayFont(.headline, weight: .bold))
                                .foregroundStyle(NativeWarRoomTheme.ink)
                                .lineLimit(1)
                            Text(country.isGreatPower ? "GP" : "MINOR")
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundStyle(country.isGreatPower ? NativeWarRoomTheme.blackboard : NativeWarRoomTheme.ink)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 2)
                                .background(
                                    country.isGreatPower ? NativeWarRoomTheme.brass : NativeWarRoomTheme.olivePanel,
                                    in: RoundedRectangle(cornerRadius: 3)
                                )
                        }

                        HStack(spacing: 6) {
                            Text(strategyLabel(country.strategy))
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(NativeWarRoomTheme.signalCyan)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(NativeWarRoomTheme.signalCyan.opacity(0.14), in: Capsule())

                            if country.mobilized {
                                Text("MOBILIZED")
                                    .font(.system(size: 9, weight: .black, design: .monospaced))
                                    .foregroundStyle(NativeWarRoomTheme.threatRed)
                            }
                        }
                    }

                    Spacer()

                    Button(action: onClose) {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                            .frame(width: 24, height: 24)
                            .background(NativeWarRoomTheme.blackboard.opacity(0.6))
                            .foregroundStyle(NativeWarRoomTheme.mutedInk)
                            .clipShape(Circle())
                    }
                    .buttonStyle(.plain)
                }

                // Quick Telemetry Row
                HStack(spacing: 8) {
                    dossierStat("SOL", String(format: "%.1f", country.standardOfLiving), NativeWarRoomTheme.brass)
                    dossierStat("TREASURY", String(format: "£%.0fM", country.treasury), NativeWarRoomTheme.ink)
                    dossierStat("GDP EST", String(format: "%.1f", country.gdpEstimate), NativeWarRoomTheme.fieldGreen)
                    dossierStat("INFAMY", String(format: "%.0f", country.infamy), country.infamy > 40 ? NativeWarRoomTheme.threatRed : NativeWarRoomTheme.mutedInk)
                }

                Rectangle()
                    .fill(NativeWarRoomTheme.brass.opacity(0.2))
                    .frame(height: 1)

                // Pops Strata Bar
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("POPULATION STRATA")
                            .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                            .foregroundStyle(NativeWarRoomTheme.brass)
                        Spacer()
                        Text(String(format: "%.1fM TOTAL", country.pops.total))
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(NativeWarRoomTheme.mutedInk)
                    }

                    GeometryReader { geo in
                        let total = max(0.01, country.pops.total)
                        HStack(spacing: 1) {
                            Rectangle()
                                .fill(NativeWarRoomTheme.mutedInk.opacity(0.65))
                                .frame(width: geo.size.width * (country.pops.lower / total))
                            Rectangle()
                                .fill(NativeWarRoomTheme.signalCyan.opacity(0.85))
                                .frame(width: geo.size.width * (country.pops.middle / total))
                            Rectangle()
                                .fill(NativeWarRoomTheme.brass)
                                .frame(width: max(2, geo.size.width * (country.pops.upper / total)))
                        }
                        .clipShape(RoundedRectangle(cornerRadius: 3))
                    }
                    .frame(height: 8)

                    HStack(spacing: 8) {
                        Text("L \(String(format: "%.1fM", country.pops.lower))")
                            .foregroundStyle(NativeWarRoomTheme.mutedInk)
                        Text("M \(String(format: "%.1fM", country.pops.middle))")
                            .foregroundStyle(NativeWarRoomTheme.signalCyan)
                        Text("U \(String(format: "%.1fM", country.pops.upper))")
                            .foregroundStyle(NativeWarRoomTheme.brass)
                        Spacer()
                        Text("LIT \(String(format: "%.0f%%", country.literacy * 100))")
                            .foregroundStyle(NativeWarRoomTheme.ink)
                        Text("RAD \(String(format: "%.0f%%", country.radicals * 100))")
                            .foregroundStyle(country.radicals > 0.2 ? NativeWarRoomTheme.threatRed : NativeWarRoomTheme.mutedInk)
                    }
                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                }

                Rectangle()
                    .fill(NativeWarRoomTheme.brass.opacity(0.2))
                    .frame(height: 1)

                // Government & Interest Groups
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("GOVERNMENT & FACTIONS")
                            .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                            .foregroundStyle(NativeWarRoomTheme.brass)
                        Spacer()
                        Text("LEGITIMACY \(String(format: "%.0f", country.government.legitimacy))/100")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(NativeWarRoomTheme.statusColor(for: Int(country.government.legitimacy)))
                    }

                    ProgressView(value: min(100, max(0, country.government.legitimacy)), total: 100)
                        .tint(NativeWarRoomTheme.statusColor(for: Int(country.government.legitimacy)))

                    ForEach(country.interestGroups.sorted { $0.clout > $1.clout }, id: \.id) { ig in
                        HStack(spacing: 6) {
                            Text(ig.name)
                                .font(NativeWarRoomTheme.bodyFont(.caption2, weight: .semibold))
                                .foregroundStyle(NativeWarRoomTheme.ink)
                                .frame(width: 96, alignment: .leading)
                                .lineLimit(1)

                            GeometryReader { barGeo in
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(NativeWarRoomTheme.blackboard)
                                    RoundedRectangle(cornerRadius: 2)
                                        .fill(ig.inGovernment ? NativeWarRoomTheme.brass : NativeWarRoomTheme.mutedInk.opacity(0.55))
                                        .frame(width: max(3, barGeo.size.width * min(1, max(0, ig.clout))))
                                }
                            }
                            .frame(height: 5)

                            Text(String(format: "%.0f%%", ig.clout * 100))
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(NativeWarRoomTheme.mutedInk)
                                .frame(width: 28, alignment: .trailing)

                            Text(String(format: "%+.1f", ig.approval))
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(ig.approval >= 0.05 ? NativeWarRoomTheme.fieldGreen : (ig.approval <= -0.05 ? NativeWarRoomTheme.threatRed : NativeWarRoomTheme.mutedInk))
                                .frame(width: 30, alignment: .trailing)

                            if ig.inGovernment {
                                Text("IN GOV")
                                    .font(.system(size: 7, weight: .black, design: .monospaced))
                                    .foregroundStyle(NativeWarRoomTheme.blackboard)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(NativeWarRoomTheme.brass, in: RoundedRectangle(cornerRadius: 2))
                            }
                        }
                    }
                }

                // Diplomatic & Military Posture (foreign nations only)
                if !isPlayer {
                    let relation = world.relation(from: playerCountryCode, to: country.code)
                    let playerArmy = playerCountry?.armyPower ?? 1
                    let maxArmy = max(1.0, max(playerArmy, country.armyPower))

                    Rectangle()
                        .fill(NativeWarRoomTheme.brass.opacity(0.2))
                        .frame(height: 1)

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("DIPLOMATIC & MILITARY POSTURE")
                                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                                .foregroundStyle(NativeWarRoomTheme.brass)
                            Spacer()
                            Text(String(format: "REL %+.0f", relation))
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundStyle(relation >= 15 ? NativeWarRoomTheme.fieldGreen : (relation <= -15 ? NativeWarRoomTheme.threatRed : NativeWarRoomTheme.alertAmber))
                        }

                        // Relation -100..+100 bar
                        GeometryReader { geo in
                            let pct = min(1, max(0, (relation + 100) / 200))
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 3)
                                    .fill(NativeWarRoomTheme.blackboard)
                                Rectangle()
                                    .fill(relation >= 0 ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.threatRed)
                                    .frame(width: max(3, geo.size.width * pct))
                                    .clipShape(RoundedRectangle(cornerRadius: 3))
                                Rectangle()
                                    .fill(NativeWarRoomTheme.parchment.opacity(0.6))
                                    .frame(width: 1.5, height: 8)
                                    .offset(x: geo.size.width * 0.5 - 0.75)
                            }
                        }
                        .frame(height: 6)

                        if !activePactsWithPlayer.isEmpty {
                            HStack(spacing: 6) {
                                ForEach(Array(activePactsWithPlayer.enumerated()), id: \.offset) { _, pact in
                                    Text(pactTitle(pact.kind).uppercased())
                                        .font(.system(size: 8, weight: .black, design: .monospaced))
                                        .foregroundStyle(NativeWarRoomTheme.fieldGreen)
                                        .padding(.horizontal, 6)
                                        .padding(.vertical, 2)
                                        .background(NativeWarRoomTheme.fieldGreen.opacity(0.15), in: RoundedRectangle(cornerRadius: 3))
                                }
                            }
                        }

                        // Army comparison
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text("YOU \(String(format: "%.0f", playerArmy))")
                                    .foregroundStyle(NativeWarRoomTheme.brass)
                                Spacer()
                                Text("ARMY POWER")
                                    .foregroundStyle(NativeWarRoomTheme.mutedInk)
                                Spacer()
                                Text("\(country.code) \(String(format: "%.0f", country.armyPower))")
                                    .foregroundStyle(NativeWarRoomTheme.signalCyan)
                            }
                            .font(.system(size: 9, weight: .bold, design: .monospaced))

                            HStack(spacing: 6) {
                                ProgressView(value: playerArmy, total: maxArmy)
                                    .tint(NativeWarRoomTheme.brass)
                                ProgressView(value: country.armyPower, total: maxArmy)
                                    .tint(NativeWarRoomTheme.signalCyan)
                            }
                        }

                        HStack(spacing: 8) {
                            Button {
                                onProposeAlliance()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "handshake.fill")
                                    Text(isAlliedWithPlayer ? "Allied" : "Propose Alliance")
                                }
                                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                                .frame(maxWidth: .infinity, minHeight: 30)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(NativeWarRoomTheme.fieldGreen.opacity(0.85))
                            .disabled(isAlliedWithPlayer || isAtWarWithPlayer)

                            Button(role: .destructive) {
                                onDeclareWar()
                            } label: {
                                HStack(spacing: 4) {
                                    Image(systemName: "flame.fill")
                                    Text(isAtWarWithPlayer ? "At War" : "Declare War")
                                }
                                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                                .frame(maxWidth: .infinity, minHeight: 30)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(NativeWarRoomTheme.threatRed)
                            .disabled(isAtWarWithPlayer)
                        }
                    }
                }
            }
            .padding(14)
        }
        .warRoomDossier(borderColor: NativeWarRoomTheme.brass.opacity(0.58), cornerRadius: 12)
    }

    private func dossierStat(_ title: String, _ value: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(NativeWarRoomTheme.mutedInk)
            Text(value)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 6)
        .padding(.vertical, 5)
        .background(NativeWarRoomTheme.blackboard.opacity(0.55), in: RoundedRectangle(cornerRadius: 5))
    }

    private func strategyLabel(_ strategy: LWCountryStrategy) -> String {
        switch strategy {
        case .balanced: "BALANCED"
        case .expansionist: "EXPANSIONIST"
        case .economicTurtle: "ECONOMIC TURTLE"
        case .opportunist: "OPPORTUNIST"
        }
    }

    private func pactTitle(_ kind: LWPactKind) -> String {
        switch kind {
        case .alliance: "Alliance"
        case .defensivePact: "Defensive Pact"
        case .tradeAgreement: "Trade Pact"
        case .nonaggression: "Non-Aggression"
        }
    }
}

// MARK: - Controls & Hash Bridge

struct LWSliderRow: View {
    let label: String
    let value: Double
    let range: ClosedRange<Double>
    let onChange: (Double) -> Void

    var body: some View {
        HStack {
            Text(label.uppercased())
                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                .foregroundStyle(NativeWarRoomTheme.ink)
                .frame(width: 70, alignment: .leading)
            Slider(value: Binding(get: { value }, set: { onChange($0) }), in: range)
                .tint(NativeWarRoomTheme.brass)
            Text(String(format: "%.0f%%", value * 100))
                .font(NativeWarRoomTheme.labelFont(.caption, weight: .bold))
                .foregroundStyle(NativeWarRoomTheme.brass)
                .frame(width: 42, alignment: .trailing)
        }
    }
}

/// Classic-mode hand-off: export the world prompt, paste back WORLDHASH.
struct HashBridgeCard: View {
    @ObservedObject var session: LivingWorldSession
    @State private var pastedHash = ""
    @State private var result: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label("LLM WORLD BRIDGE", systemImage: "cpu")
                .font(NativeWarRoomTheme.labelFont(.caption, weight: .bold))
                .tracking(0.8)
                .foregroundStyle(NativeWarRoomTheme.brass)

            Text("Copy the world prompt into any LLM (e.g. ChatGPT with Python). It replies with a WORLDHASH that this game interprets deterministically.")
                .font(NativeWarRoomTheme.bodyFont(.caption, weight: .regular))
                .foregroundStyle(NativeWarRoomTheme.mutedInk)

            Button("Copy world prompt") {
                #if os(macOS)
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(LivingWorldHashBridge.makeWorldPrompt(for: session.world), forType: .string)
                    result = "Prompt copied to clipboard."
                #else
                    UIPasteboard.general.string = LivingWorldHashBridge.makeWorldPrompt(for: session.world)
                    result = "Prompt copied to clipboard."
                #endif
            }
            .buttonStyle(.bordered)
            .tint(NativeWarRoomTheme.brass)
            .accessibilityIdentifier("lw-copy-prompt")

            TextField("Paste WORLDHASH:0x… here", text: $pastedHash)
                .textFieldStyle(.roundedBorder)
                .disableAutocorrection(true)
                .accessibilityIdentifier("lw-hash-field")

            Button("Interpret hash") {
                if let interpretation = LivingWorldHashBridge.interpret(hash: pastedHash, world: session.world) {
                    session.applyHashInterpretation(interpretation)
                    result = interpretation.summary
                } else {
                    result = "Could not read that hash. Expected WORLDHASH:0x followed by 8 hex digits."
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(NativeWarRoomTheme.brass)
            .foregroundStyle(NativeWarRoomTheme.blackboard)
            .disabled(pastedHash.isEmpty)
            .accessibilityIdentifier("lw-interpret-hash")

            if let result {
                Text(result)
                    .font(NativeWarRoomTheme.bodyFont(.caption, weight: .semibold))
                    .foregroundStyle(NativeWarRoomTheme.alertAmber)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .warRoomDossier(borderColor: NativeWarRoomTheme.brass.opacity(0.32), cornerRadius: 10)
    }
}

// MARK: - Decision Interruption Modal

struct LivingWorldDecisionModalView: View {
    let decision: LWDecisionEvent
    var language: NativeGameLanguage = .english
    let onChoose: (LWDecisionOption) -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.84)
                .ignoresSafeArea()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Label(LWProse.string(.uiExecutiveDecisionHeader, language: language), systemImage: "exclamationmark.triangle.fill")
                            .font(NativeWarRoomTheme.labelFont(.caption, weight: .bold))
                            .tracking(0.8)
                            .foregroundStyle(NativeWarRoomTheme.threatRed)
                        Spacer()
                        Text(LWDate.from(dayIndex: decision.day).stamp)
                            .font(NativeWarRoomTheme.labelFont(.caption, weight: .semibold))
                            .foregroundStyle(NativeWarRoomTheme.brass)
                    }

                    if let asset = decision.imageAssetName {
                        EventImageView(imageName: asset, height: 180)
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        Text(decision.title)
                            .font(NativeWarRoomTheme.displayFont(.title2, weight: .bold))
                            .foregroundStyle(NativeWarRoomTheme.ink)

                        Text(decision.summary)
                            .font(NativeWarRoomTheme.bodyFont(.body, weight: .regular))
                            .foregroundStyle(NativeWarRoomTheme.parchment)
                            .fixedSize(horizontal: false, vertical: true)
                    }

                    Rectangle()
                        .fill(NativeWarRoomTheme.brass.opacity(0.24))
                        .frame(height: 1)

                    Text(LWProse.string(.uiPolicyDirectivesHeader, language: language))
                        .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                        .tracking(1.0)
                        .foregroundStyle(NativeWarRoomTheme.brass)

                    VStack(spacing: 10) {
                        ForEach(decision.options) { option in
                            Button {
                                onChoose(option)
                            } label: {
                                VStack(alignment: .leading, spacing: 6) {
                                    HStack {
                                        Text(option.label)
                                            .font(NativeWarRoomTheme.displayFont(.subheadline, weight: .bold))
                                            .foregroundStyle(NativeWarRoomTheme.ink)
                                        Spacer()
                                        if let code = option.mechanicCode {
                                            Text(code)
                                                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                                                .foregroundStyle(NativeWarRoomTheme.brass)
                                        }
                                        Image(systemName: "chevron.right.circle.fill")
                                            .foregroundStyle(NativeWarRoomTheme.brass)
                                    }
                                    Text(option.detail)
                                        .font(NativeWarRoomTheme.bodyFont(.caption, weight: .regular))
                                        .foregroundStyle(NativeWarRoomTheme.mutedInk)
                                        .multilineTextAlignment(.leading)

                                    HStack(spacing: 8) {
                                        if option.treasuryDelta != 0 {
                                            effectPill(
                                                "£ \(option.treasuryDelta >= 0 ? "+" : "")\(String(format: "%.0fM", option.treasuryDelta))",
                                                positive: option.treasuryDelta > 0
                                            )
                                        }
                                        if option.stabilityDelta != 0 {
                                            effectPill(
                                                "STB \(option.stabilityDelta >= 0 ? "+" : "")\(String(format: "%.0f%%", option.stabilityDelta * 100))",
                                                positive: option.stabilityDelta > 0
                                            )
                                        }
                                        if option.radicalsDelta != 0 {
                                            effectPill(
                                                "RAD \(option.radicalsDelta <= 0 ? "" : "+")\(String(format: "%.0f%%", option.radicalsDelta * 100))",
                                                positive: option.radicalsDelta < 0
                                            )
                                        }
                                        if option.worldTensionDelta != 0 {
                                            effectPill(
                                                "TNS \(option.worldTensionDelta >= 0 ? "+" : "")\(String(format: "%.0f", option.worldTensionDelta))",
                                                positive: option.worldTensionDelta < 0
                                            )
                                        }
                                        if option.nextChainedEventID != nil {
                                            Text(LWProse.string(.uiChainTag, language: language))
                                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                                .foregroundStyle(NativeWarRoomTheme.alertAmber)
                                        }
                                    }
                                }
                                .padding(12)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(NativeWarRoomTheme.archiveShadow)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay {
                                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                                        .stroke(NativeWarRoomTheme.brass.opacity(0.32), lineWidth: 1)
                                }
                            }
                            .buttonStyle(.plain)
                            .accessibilityIdentifier("lw-decision-\(option.id)")
                        }
                    }
                }
                .padding(20)
            }
            .frame(maxWidth: 540, maxHeight: 680)
            .warRoomDossier(borderColor: NativeWarRoomTheme.threatRed.opacity(0.62), cornerRadius: 12)
            .padding(24)
        }
    }

    private func effectPill(_ text: String, positive: Bool) -> some View {
        Text(text)
            .font(.system(size: 9, weight: .bold, design: .monospaced))
            .foregroundStyle(positive ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.threatRed)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background((positive ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.threatRed).opacity(0.16))
            .clipShape(RoundedRectangle(cornerRadius: 4))
    }
}
