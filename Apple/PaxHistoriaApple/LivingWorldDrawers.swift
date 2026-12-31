import SwiftUI

extension LivingWorldGameView {
    // MARK: Command Drawer

    func commandDrawer(isWide: Bool) -> some View {
        VStack(spacing: 0) {
            // Drawer tab strip
            HStack(spacing: 4) {
                ForEach(LWCommandTab.allCases) { tab in
                    let isSelected = activeTab == tab
                    Button {
                        withAnimation(.easeOut(duration: 0.16)) {
                            activeTab = tab
                        }
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: tab.systemImage)
                                .font(.caption2.weight(.bold))
                            Text(tab.title.uppercased())
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .lineLimit(1)
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 7)
                        .background(isSelected ? NativeWarRoomTheme.olivePanel : Color.clear)
                        .foregroundStyle(isSelected ? NativeWarRoomTheme.brass : NativeWarRoomTheme.mutedInk)
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(NativeWarRoomTheme.brass.opacity(0.42), lineWidth: 1)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                }

                if isWide {
                    Button {
                        withAnimation(.easeOut(duration: 0.2)) {
                            isDrawerCollapsed = true
                        }
                    } label: {
                        Image(systemName: "sidebar.right")
                            .font(.caption.weight(.bold))
                            .frame(width: 28, height: 28)
                            .foregroundStyle(NativeWarRoomTheme.mutedInk)
                    }
                    .buttonStyle(.plain)
                    .help("Collapse Command Drawer")
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 8)
            .background(NativeWarRoomTheme.archiveShadow)

            Rectangle()
                .fill(NativeWarRoomTheme.brass.opacity(0.2))
                .frame(height: 1)

            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    switch activeTab {
                    case .cabinet:
                        commentaryCard
                        actionsCard
                        if showHashBridge {
                            HashBridgeCard(session: session)
                        }
                        industryBuildingsCard
                    case .market:
                        worldMarketLedgerCard
                    case .powers:
                        activeWarsCard
                        powersLeaderboardCard
                    case .chronicle:
                        eventFeed
                        if showHashBridge {
                            HashBridgeCard(session: session)
                        }
                        Button {
                            showHashBridge.toggle()
                        } label: {
                            Label(
                                showHashBridge ? "Hide LLM Hash Bridge" : "Open LLM Hash Bridge",
                                systemImage: "cpu"
                            )
                            .font(NativeWarRoomTheme.labelFont(.caption, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 34)
                        }
                        .buttonStyle(.bordered)
                        .tint(NativeWarRoomTheme.brass)
                    }
                }
                .padding(14)
            }
            .background(NativeWarRoomTheme.blackboard.opacity(0.95))
        }
    }

    // MARK: Cabinet Cards

    private var commentaryCard: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionHeader("STATE OF THE NATION", icon: "building.columns")
                Spacer()
                if let player = session.playerCountry {
                    Text(String(format: "%.1fM POPS", player.pops.total))
                        .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                        .foregroundStyle(NativeWarRoomTheme.mutedInk)
                }
            }
            Text(session.menuCommentary())
                .font(NativeWarRoomTheme.bodyFont(.subheadline, weight: .medium))
                .foregroundStyle(NativeWarRoomTheme.ink)
                .fixedSize(horizontal: false, vertical: true)

            Rectangle()
                .fill(NativeWarRoomTheme.brass.opacity(0.16))
                .frame(height: 1)

            Text(session.worldSituationLine())
                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .semibold))
                .foregroundStyle(NativeWarRoomTheme.mutedInk)
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .warRoomDossier(borderColor: NativeWarRoomTheme.brass.opacity(0.28), cornerRadius: 10)
    }

    private var actionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            sectionHeader("CABINET DIRECTIVES", icon: "slider.horizontal.3")

            if let country = session.playerCountry {
                let dailyBalance = dailyFiscalBalance(for: country)
                let solTarget = estimatedSOLTarget(for: country)
                let solDelta = solTarget - country.standardOfLiving

                VStack(alignment: .leading, spacing: 8) {
                    LWSliderRow(label: "Taxes", value: country.taxLevel, range: 0.05 ... 0.6) {
                        session.setTaxLevel($0)
                    }
                    LWSliderRow(label: "Spending", value: country.spendingLevel, range: 0.1 ... 1) {
                        session.setSpendingLevel($0)
                    }

                    HStack(spacing: 8) {
                        telemetryChip(
                            title: "DAILY NET",
                            value: String(format: "%+.2fM £", dailyBalance),
                            color: dailyBalance >= 0 ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.threatRed
                        )
                        telemetryChip(
                            title: "SOL DRIFT",
                            value: String(format: "%+.1f → %.1f", solDelta, solTarget),
                            color: solDelta >= 0 ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.alertAmber
                        )
                        telemetryChip(
                            title: "UNREST",
                            value: String(format: "%.0f%%", country.radicals * 100),
                            color: country.radicals > 0.2 ? NativeWarRoomTheme.threatRed : NativeWarRoomTheme.mutedInk
                        )
                    }
                }

                Rectangle()
                    .fill(NativeWarRoomTheme.brass.opacity(0.16))
                    .frame(height: 1)

                HStack(spacing: 8) {
                    Button {
                        session.toggleMobilization()
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: country.mobilized ? "shield.slash.fill" : "shield.lefthalf.filled")
                            Text(country.mobilized ? "Demobilize" : "Mobilize")
                                .font(NativeWarRoomTheme.labelFont(.caption, weight: .bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(country.mobilized ? NativeWarRoomTheme.threatRed : NativeWarRoomTheme.olivePanel)
                    .foregroundStyle(country.mobilized ? .white : NativeWarRoomTheme.ink)
                    .accessibilityIdentifier("lw-mobilize")

                    Menu {
                        ForEach(
                            [LWBuildingType.commercialFarms, .mines, .lumberCamps, .textileMills, .steelMills, .toolingWorks, .consumerFactories, .armsIndustry, .constructionSector],
                            id: \.self
                        ) { type in
                            Button("\(buildingTitle(type)) (−8M £)") {
                                session.build(type)
                            }
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "hammer.fill")
                            Text("Build")
                                .font(NativeWarRoomTheme.labelFont(.caption, weight: .bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.bordered)
                    .tint(NativeWarRoomTheme.brass)
                    .accessibilityIdentifier("lw-build")

                    Menu {
                        Button("Propose alliance…") { showAlliancePicker = true }
                        Button("Declare war…") { showWarPicker = true }
                        Button("LLM world hash…") { showHashBridge.toggle() }
                    } label: {
                        HStack(spacing: 5) {
                            Image(systemName: "envelope.badge.shield.half.filled")
                            Text("Diplomacy")
                                .font(NativeWarRoomTheme.labelFont(.caption, weight: .bold))
                        }
                        .frame(maxWidth: .infinity, minHeight: 32)
                    }
                    .buttonStyle(.bordered)
                    .tint(NativeWarRoomTheme.signalCyan)
                    .accessibilityIdentifier("lw-diplomacy")
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .warRoomCard(borderColor: NativeWarRoomTheme.brass.opacity(0.24), cornerRadius: 10)
        .confirmationDialog("Declare war on whom?", isPresented: $showWarPicker, titleVisibility: .visible) {
            ForEach(warTargets, id: \.self) { target in
                let name = session.world.countries[target]?.name ?? target
                Button("\(name) (\(target))", role: .destructive) { session.declareWar(on: target) }
            }
        }
        .confirmationDialog("Propose alliance with whom?", isPresented: $showAlliancePicker, titleVisibility: .visible) {
            ForEach(allianceTargets, id: \.self) { target in
                let name = session.world.countries[target]?.name ?? target
                Button("\(name) (\(target))") { session.proposeAlliance(with: target) }
            }
        }
    }

    private var industryBuildingsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionHeader("INDUSTRIAL SECTORS", icon: "building.2.fill")
                Spacer()
                if let player = session.playerCountry {
                    Text(String(format: "INFRA %.0f%%", player.infrastructure))
                        .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                        .foregroundStyle(NativeWarRoomTheme.signalCyan)
                }
            }

            if let player = session.playerCountry {
                let sortedBuildings = player.buildings.sorted { $0.levels > $1.levels }
                ForEach(sortedBuildings, id: \.type) { building in
                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Image(systemName: buildingIcon(building.type))
                                .font(.caption.weight(.bold))
                                .foregroundStyle(NativeWarRoomTheme.brass)
                                .frame(width: 18)

                            VStack(alignment: .leading, spacing: 1) {
                                Text(buildingTitle(building.type))
                                    .font(NativeWarRoomTheme.bodyFont(.caption, weight: .bold))
                                    .foregroundStyle(NativeWarRoomTheme.ink)
                                Text(buildingChainSummary(building.type))
                                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                                    .foregroundStyle(NativeWarRoomTheme.mutedInk)
                            }

                            Spacer()

                            Text("LVL \(building.levels)")
                                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .black))
                                .foregroundStyle(NativeWarRoomTheme.brass)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(NativeWarRoomTheme.brass.opacity(0.14), in: RoundedRectangle(cornerRadius: 4))

                            Text(String(format: "%+.1f", building.lastProfit))
                                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                                .foregroundStyle(building.lastProfit >= 0 ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.threatRed)
                                .frame(width: 44, alignment: .trailing)

                            Button {
                                session.build(building.type)
                            } label: {
                                Image(systemName: "plus")
                                    .font(.system(size: 10, weight: .black))
                                    .frame(width: 22, height: 22)
                                    .background(NativeWarRoomTheme.olivePanel)
                                    .foregroundStyle(NativeWarRoomTheme.brass)
                                    .clipShape(RoundedRectangle(cornerRadius: 4))
                                    .overlay {
                                        RoundedRectangle(cornerRadius: 4)
                                            .stroke(NativeWarRoomTheme.brass.opacity(0.4), lineWidth: 1)
                                    }
                            }
                            .buttonStyle(.plain)
                            .help("Expand \(buildingTitle(building.type)) (−8M £)")
                        }

                        // Staffing progress bar
                        GeometryReader { barGeo in
                            ZStack(alignment: .leading) {
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(NativeWarRoomTheme.blackboard)
                                RoundedRectangle(cornerRadius: 2)
                                    .fill(building.staffing >= 0.7 ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.alertAmber)
                                    .frame(width: max(4, barGeo.size.width * min(1, max(0, building.staffing))))
                            }
                        }
                        .frame(height: 4)
                    }
                    .padding(9)
                    .background(NativeWarRoomTheme.archiveShadow.opacity(0.85))
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(NativeWarRoomTheme.brass.opacity(0.16), lineWidth: 1)
                    }
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .warRoomCard(borderColor: NativeWarRoomTheme.brass.opacity(0.22), cornerRadius: 10)
    }

    // MARK: World Market Ledger Card

    private var worldMarketLedgerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionHeader("WORLD GOODS MARKET", icon: "chart.bar.xaxis")
                Spacer()
                Text("±75% BANDS")
                    .font(NativeWarRoomTheme.labelFont(.caption2, weight: .semibold))
                    .foregroundStyle(NativeWarRoomTheme.mutedInk)
            }

            ForEach(session.world.goods, id: \.id) { good in
                let livePrice = session.world.market.price(for: good.id)
                let basePrice = good.basePrice
                let ratio = (livePrice - basePrice) / max(0.01, basePrice) // -0.75 ... +0.75
                let supply = session.world.market.supply[good.id] ?? 0
                let demand = session.world.market.demand[good.id] ?? 0
                let balance = supply - demand
                let isExpensive = ratio > 0.08
                let isCheap = ratio < -0.08
                let priceTint = isExpensive ? NativeWarRoomTheme.threatRed : (isCheap ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.brass)

                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        Image(systemName: goodIcon(good.category))
                            .font(.caption.weight(.bold))
                            .foregroundStyle(NativeWarRoomTheme.brass)
                            .frame(width: 18)

                        VStack(alignment: .leading, spacing: 1) {
                            Text(goodDisplayName(good.id))
                                .font(NativeWarRoomTheme.bodyFont(.caption, weight: .bold))
                                .foregroundStyle(NativeWarRoomTheme.ink)
                            Text("BASE £\(String(format: "%.0f", basePrice))  ·  SUP \(String(format: "%.0f", supply)) / DEM \(String(format: "%.0f", demand))")
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(NativeWarRoomTheme.mutedInk)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 1) {
                            Text("£\(String(format: "%.1f", livePrice))")
                                .font(NativeWarRoomTheme.labelFont(.caption, weight: .black))
                                .foregroundStyle(NativeWarRoomTheme.ink)
                            Text(String(format: "%+.0f%%", ratio * 100))
                                .font(.system(size: 9, weight: .black, design: .monospaced))
                                .foregroundStyle(priceTint)
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(priceTint.opacity(0.16), in: RoundedRectangle(cornerRadius: 3))
                        }
                    }

                    // Price discovery -75% .. Base .. +75% gauge
                    GeometryReader { gaugeGeo in
                        let normalized = min(1, max(0, (ratio + 0.75) / 1.5))
                        let markerX = gaugeGeo.size.width * normalized
                        let midX = gaugeGeo.size.width * 0.5
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 3)
                                .fill(NativeWarRoomTheme.blackboard)

                            // Fill from center base line to marker
                            let fillStart = min(midX, markerX)
                            let fillWidth = abs(markerX - midX)
                            Rectangle()
                                .fill(priceTint.opacity(0.65))
                                .frame(width: max(2, fillWidth), height: 6)
                                .offset(x: fillStart)

                            // Base price center tick
                            Rectangle()
                                .fill(NativeWarRoomTheme.parchment.opacity(0.55))
                                .frame(width: 1.5, height: 10)
                                .offset(x: midX - 0.75)

                            // Live price diamond/pip
                            Circle()
                                .fill(priceTint)
                                .frame(width: 8, height: 8)
                                .offset(x: max(0, min(gaugeGeo.size.width - 8, markerX - 4)))
                        }
                    }
                    .frame(height: 10)

                    HStack {
                        Text(balance >= 0 ? "Surplus" : "Shortage")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .foregroundStyle(balance >= 0 ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.alertAmber)
                        Spacer()
                        Text(String(format: "%+.0f units", balance))
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(NativeWarRoomTheme.mutedInk)
                    }
                }
                .padding(10)
                .background(NativeWarRoomTheme.archiveShadow.opacity(0.88))
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 8, style: .continuous)
                        .stroke(NativeWarRoomTheme.brass.opacity(0.16), lineWidth: 1)
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .warRoomCard(borderColor: NativeWarRoomTheme.brass.opacity(0.24), cornerRadius: 10)
    }

    // MARK: Powers & Active Wars Cards

    private var activeWarsCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                sectionHeader("ACTIVE THEATERS & FRONTS", icon: "flame.fill")
                Spacer()
                Text("\(session.world.wars.count) ACTIVE")
                    .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                    .foregroundStyle(session.world.wars.isEmpty ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.threatRed)
            }

            if session.world.wars.isEmpty {
                HStack(spacing: 8) {
                    Image(systemName: "dove")
                        .foregroundStyle(NativeWarRoomTheme.fieldGreen)
                    Text("The Concert of Powers holds — no active wars across the globe.")
                        .font(NativeWarRoomTheme.bodyFont(.caption, weight: .regular))
                        .foregroundStyle(NativeWarRoomTheme.mutedInk)
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(NativeWarRoomTheme.archiveShadow.opacity(0.7))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            } else {
                ForEach(session.world.wars, id: \.id) { war in
                    let attackerName = session.world.countries[war.attacker]?.name ?? war.attacker
                    let defenderName = session.world.countries[war.defender]?.name ?? war.defender
                    let frontProgress = war.fronts.first?.progress ?? 0

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Button {
                                selectedCountryCode = war.attacker
                            } label: {
                                HStack(spacing: 4) {
                                    NativeCountryStandard(countryCode: LWMapCodeBridge.flagAlpha3(for: war.attacker), size: 18)
                                    Text(attackerName)
                                        .font(NativeWarRoomTheme.bodyFont(.caption, weight: .bold))
                                        .foregroundStyle(NativeWarRoomTheme.ink)
                                        .lineLimit(1)
                                }
                            }
                            .buttonStyle(.plain)

                            Text("VS")
                                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .black))
                                .foregroundStyle(NativeWarRoomTheme.threatRed)

                            Button {
                                selectedCountryCode = war.defender
                            } label: {
                                HStack(spacing: 4) {
                                    Text(defenderName)
                                        .font(NativeWarRoomTheme.bodyFont(.caption, weight: .bold))
                                        .foregroundStyle(NativeWarRoomTheme.ink)
                                        .lineLimit(1)
                                    NativeCountryStandard(countryCode: LWMapCodeBridge.flagAlpha3(for: war.defender), size: 18)
                                }
                            }
                            .buttonStyle(.plain)

                            Spacer()
                        }

                        Text(war.warGoal)
                            .font(.system(size: 10, weight: .medium, design: .serif))
                            .foregroundStyle(NativeWarRoomTheme.mutedInk)

                        // Tug-of-war progress bar (-100..+100)
                        VStack(spacing: 3) {
                            GeometryReader { barGeo in
                                let pct = min(1, max(0, (frontProgress + 100) / 200))
                                ZStack(alignment: .leading) {
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(NativeWarRoomTheme.signalCyan.opacity(0.35))
                                    RoundedRectangle(cornerRadius: 3)
                                        .fill(NativeWarRoomTheme.threatRed.opacity(0.8))
                                        .frame(width: max(4, barGeo.size.width * pct))
                                    Rectangle()
                                        .fill(NativeWarRoomTheme.parchment)
                                        .frame(width: 2)
                                        .offset(x: barGeo.size.width * 0.5 - 1)
                                }
                            }
                            .frame(height: 8)

                            HStack {
                                Text("ATK EXH \(String(format: "%.0f%%", war.exhaustionAttacker))")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(NativeWarRoomTheme.threatRed)
                                Spacer()
                                Text(String(format: "FRONT %+.0f", frontProgress))
                                    .font(.system(size: 9, weight: .black, design: .monospaced))
                                    .foregroundStyle(NativeWarRoomTheme.brass)
                                Spacer()
                                Text("DEF EXH \(String(format: "%.0f%%", war.exhaustionDefender))")
                                    .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    .foregroundStyle(NativeWarRoomTheme.signalCyan)
                            }
                        }
                    }
                    .padding(10)
                    .background(NativeWarRoomTheme.archiveShadow.opacity(0.9))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(NativeWarRoomTheme.threatRed.opacity(0.35), lineWidth: 1)
                    }
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .warRoomCard(borderColor: NativeWarRoomTheme.brass.opacity(0.24), cornerRadius: 10)
    }

    private var powersLeaderboardCard: some View {
        let ranked = session.world.countries.values.sorted { lhs, rhs in
            if lhs.code == session.playerCountryCode {
                return true
            }
            if rhs.code == session.playerCountryCode {
                return false
            }
            if lhs.isGreatPower != rhs.isGreatPower {
                return lhs.isGreatPower
            }
            return lhs.gdpEstimate > rhs.gdpEstimate
        }

        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                sectionHeader("POWERS & POLITIES", icon: "globe")
                Spacer()
                Text("\(ranked.count) NATIONS")
                    .font(NativeWarRoomTheme.labelFont(.caption2, weight: .semibold))
                    .foregroundStyle(NativeWarRoomTheme.mutedInk)
            }

            ForEach(ranked, id: \.code) { country in
                let atWar = session.world.wars.contains { $0.attacker == country.code || $0.defender == country.code }
                let isPlayer = country.code == session.playerCountryCode
                let isSelected = selectedCountryCode == country.code
                let relation = isPlayer ? 100.0 : session.world.relation(from: session.playerCountryCode, to: country.code)

                Button {
                    selectedCountryCode = (selectedCountryCode == country.code) ? nil : country.code
                } label: {
                    HStack(spacing: 8) {
                        NativeCountryStandard(countryCode: LWMapCodeBridge.flagAlpha3(for: country.code), size: 22)

                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 5) {
                                Text(country.name)
                                    .font(NativeWarRoomTheme.bodyFont(.caption, weight: isPlayer ? .bold : .semibold))
                                    .foregroundStyle(isPlayer ? NativeWarRoomTheme.brass : NativeWarRoomTheme.ink)
                                    .lineLimit(1)
                                if country.isGreatPower {
                                    Text("GP")
                                        .font(.system(size: 8, weight: .black, design: .monospaced))
                                        .foregroundStyle(NativeWarRoomTheme.blackboard)
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(NativeWarRoomTheme.brass, in: RoundedRectangle(cornerRadius: 2))
                                }
                                if atWar {
                                    Image(systemName: "flame.fill")
                                        .font(.caption2)
                                        .foregroundStyle(NativeWarRoomTheme.threatRed)
                                }
                            }

                            Text(
                                isPlayer
                                    ? "Player Nation  ·  MIL \(String(format: "%.0f", country.armyPower))"
                                    : "REL \(String(format: "%+.0f", relation))  ·  MIL \(String(format: "%.0f", country.armyPower))"
                            )
                            .font(.system(size: 9, weight: .medium, design: .monospaced))
                            .foregroundStyle(NativeWarRoomTheme.mutedInk)
                        }

                        Spacer()

                        VStack(alignment: .trailing, spacing: 1) {
                            Text(String(format: "SOL %.1f", country.standardOfLiving))
                                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                                .foregroundStyle(solColor(country.standardOfLiving))
                            Text(String(format: "GDP %.0f", country.gdpEstimate))
                                .font(.system(size: 9, weight: .medium, design: .monospaced))
                                .foregroundStyle(NativeWarRoomTheme.mutedInk)
                        }
                    }
                    .padding(.horizontal, 9)
                    .padding(.vertical, 6)
                    .background(
                        isSelected
                            ? NativeWarRoomTheme.olivePanel
                            : NativeWarRoomTheme.archiveShadow.opacity(0.72)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 7, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 7, style: .continuous)
                            .stroke(
                                isSelected ? NativeWarRoomTheme.brass.opacity(0.65) : NativeWarRoomTheme.brass.opacity(0.14),
                                lineWidth: 1
                            )
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .warRoomCard(borderColor: NativeWarRoomTheme.brass.opacity(0.24), cornerRadius: 10)
    }

    // MARK: Chronicle Dispatches Card

    private var eventFeed: some View {
        VStack(alignment: .leading, spacing: 10) {
            sectionHeader("WAR ROOM DISPATCHES", icon: "newspaper")

            if session.recentEvents.isEmpty {
                Text("No dispatches recorded yet. Unpause the clock or step a day to begin the chronicle.")
                    .font(NativeWarRoomTheme.bodyFont(.caption, weight: .regular))
                    .foregroundStyle(NativeWarRoomTheme.mutedInk)
                    .padding(.vertical, 8)
            } else {
                ForEach(session.recentEvents, id: \.id) { event in
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            NativeCountryStandard(countryCode: LWMapCodeBridge.flagAlpha3(for: event.countryCode), size: 16)
                            Text(LWDate.from(dayIndex: event.day).stamp)
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(NativeWarRoomTheme.brass)
                            severityDot(event.severity)
                            Spacer()
                            if let decision = event.decisionChosen {
                                Text(decision)
                                    .font(.system(size: 8, weight: .bold, design: .monospaced))
                                    .foregroundStyle(NativeWarRoomTheme.fieldGreen)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(NativeWarRoomTheme.fieldGreen.opacity(0.16), in: RoundedRectangle(cornerRadius: 3))
                            }
                        }
                        Text(event.title)
                            .font(NativeWarRoomTheme.displayFont(.caption, weight: .bold))
                            .foregroundStyle(NativeWarRoomTheme.ink)
                        Text(event.summary)
                            .font(NativeWarRoomTheme.bodyFont(.caption, weight: .regular))
                            .foregroundStyle(NativeWarRoomTheme.mutedInk)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(10)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(NativeWarRoomTheme.archiveShadow.opacity(0.85))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 8, style: .continuous)
                            .stroke(
                                event.severity > 0.6 ? NativeWarRoomTheme.threatRed.opacity(0.35) : NativeWarRoomTheme.brass.opacity(0.16),
                                lineWidth: 1
                            )
                    }
                }
            }
        }
        .padding(13)
        .frame(maxWidth: .infinity, alignment: .leading)
        .warRoomCard(borderColor: NativeWarRoomTheme.brass.opacity(0.24), cornerRadius: 10)
    }

    // MARK: Telemetry Helpers

    var warTargets: [String] {
        session.world.sortedCountryCodes().filter { $0 != session.playerCountryCode }
    }

    var allianceTargets: [String] {
        session.world.sortedCountryCodes().filter { code in
            code != session.playerCountryCode &&
                !session.world.pacts.contains { $0.kind == .alliance && ($0.a == code || $0.b == code) && ($0.a == session.playerCountryCode || $0.b == session.playerCountryCode) }
        }
    }

    func dailyFiscalBalance(for country: LWCountry) -> Double {
        country.pops.total * (country.taxLevel * 0.02 - (0.008 + country.spendingLevel * 0.012))
    }

    func estimatedSOLTarget(for country: LWCountry) -> Double {
        8.0 + country.spendingLevel * 6 + min(10, country.gdpEstimate * 0.02) - country.radicals * 4
    }

    func solColor(_ sol: Double) -> Color {
        if sol >= 14 {
            return NativeWarRoomTheme.fieldGreen
        }
        if sol >= 9 {
            return NativeWarRoomTheme.alertAmber
        }
        return NativeWarRoomTheme.threatRed
    }

    func strategyTitle(_ strategy: LWCountryStrategy) -> String {
        switch strategy {
        case .balanced: "Balanced"
        case .expansionist: "Expansionist"
        case .economicTurtle: "Economic Turtle"
        case .opportunist: "Opportunist"
        }
    }

    func buildingTitle(_ type: LWBuildingType) -> String {
        switch type {
        case .subsistenceFarms: "Subsistence Farms"
        case .commercialFarms: "Commercial Farms"
        case .mines: "Mineral Mines"
        case .lumberCamps: "Lumber Camps"
        case .textileMills: "Textile Mills"
        case .steelMills: "Steel Mills"
        case .toolingWorks: "Tooling Works"
        case .consumerFactories: "Consumer Factories"
        case .armsIndustry: "Arms Industry"
        case .constructionSector: "Construction Sector"
        }
    }

    func buildingIcon(_ type: LWBuildingType) -> String {
        switch type {
        case .subsistenceFarms, .commercialFarms: "leaf.fill"
        case .mines: "hammer.fill"
        case .lumberCamps: "tree.fill"
        case .textileMills: "scissors"
        case .steelMills: "flame.fill"
        case .toolingWorks: "wrench.and.screwdriver.fill"
        case .consumerFactories: "shippingbox.fill"
        case .armsIndustry: "shield.fill"
        case .constructionSector: "building.fill"
        }
    }

    func buildingChainSummary(_ type: LWBuildingType) -> String {
        let out = goodDisplayName(type.outputGood).uppercased()
        if type.inputGoods.isEmpty {
            return "OUTPUT → \(out)"
        }
        let inputs = type.inputGoods.map { "\(goodDisplayName($0.id)) (\(String(format: "%.1f", $0.amount)))" }.joined(separator: " + ")
        return "\(inputs) → \(out)"
    }

    func goodDisplayName(_ id: String) -> String {
        switch id {
        case "grain": "Grain"
        case "luxury_food": "Luxury Food"
        case "minerals": "Minerals"
        case "lumber": "Lumber"
        case "textiles": "Textiles"
        case "steel": "Steel"
        case "machinery": "Machinery"
        case "consumer_goods": "Consumer Goods"
        case "materiel": "Materiel"
        case "construction": "Construction"
        default: id.capitalized
        }
    }

    func goodIcon(_ category: LWGoodCategory) -> String {
        switch category {
        case .stapleFood: "leaf.fill"
        case .luxuryFood: "cup.and.saucer.fill"
        case .textiles: "tshirt.fill"
        case .minerals: "mountain.2.fill"
        case .lumber: "tree.fill"
        case .steel: "square.stack.3d.up.fill"
        case .machinery: "gearshape.fill"
        case .consumerGoods: "bag.fill"
        case .militaryMateriel: "scope"
        }
    }

    func telemetryChip(title: String, value: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(title)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(NativeWarRoomTheme.mutedInk)
            Text(value)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(color)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 7)
        .padding(.vertical, 5)
        .background(NativeWarRoomTheme.blackboard.opacity(0.6))
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
    }

    func severityDot(_ severity: Double) -> some View {
        Circle()
            .fill(severity > 0.6 ? NativeWarRoomTheme.threatRed : (severity > 0.25 ? NativeWarRoomTheme.alertAmber : NativeWarRoomTheme.fieldGreen))
            .frame(width: 6, height: 6)
    }

    func sectionHeader(_ title: String, icon: String) -> some View {
        Label(title, systemImage: icon)
            .font(NativeWarRoomTheme.labelFont(.caption, weight: .bold))
            .tracking(0.8)
            .foregroundStyle(NativeWarRoomTheme.brass)
    }
}
