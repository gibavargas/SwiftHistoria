import SwiftUI

// MARK: - Main Living World War Room Screen

/// The Living World game screen: Grand Strategy Masthead + Interactive Living Atlas Map
/// + Country Dossier Overlay + Collapsible Command Drawer.
struct LivingWorldGameView: View {
    @StateObject var session: LivingWorldSession
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase

    private let onExit: (() -> Void)?

    @State var showWarPicker = false
    @State var showAlliancePicker = false
    @State var showHashBridge = false
    @State var activeTab: LWCommandTab = .cabinet
    @State var activeLens: LWMapLens = .diplomacy
    @State var selectedCountryCode: String?
    @State var isDrawerCollapsed = false
    @State var alertPulse = false

    init(playerCountryCode: String, slot: Int = 1, onExit: (() -> Void)? = nil) {
        _session = StateObject(wrappedValue: LivingWorldSession(
            playerCountryCode: playerCountryCode,
            slot: slot,
            interactiveDecisions: true
        ))
        self.onExit = onExit
    }

    var body: some View {
        let content = ZStack {
            NativeWarRoomTheme.blackboard
                .ignoresSafeArea()

            VStack(spacing: 0) {
                hud

                Rectangle()
                    .fill(NativeWarRoomTheme.brass.opacity(0.32))
                    .frame(height: 1)

                GeometryReader { geo in
                    let isWide = geo.size.width >= 900
                    if isWide {
                        HStack(spacing: 0) {
                            mapWorkspace(isWide: true)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)

                            if !isDrawerCollapsed {
                                Rectangle()
                                    .fill(NativeWarRoomTheme.brass.opacity(0.26))
                                    .frame(width: 1)

                                commandDrawer(isWide: true)
                                    .frame(width: min(430, max(360, geo.size.width * 0.34)))
                                    .transition(.move(edge: .trailing).combined(with: .opacity))
                            }
                        }
                    } else {
                        VStack(spacing: 0) {
                            mapWorkspace(isWide: false)
                                .frame(height: max(250, geo.size.height * 0.46))

                            Rectangle()
                                .fill(NativeWarRoomTheme.brass.opacity(0.28))
                                .frame(height: 1)

                            commandDrawer(isWide: false)
                                .frame(maxWidth: .infinity, maxHeight: .infinity)
                        }
                    }
                }
            }
            .accessibilityIdentifier("living-world-game")

            if let pending = session.world.pendingDecision {
                LivingWorldDecisionModalView(decision: pending, language: session.world.language) { option in
                    session.chooseDecisionOption(option)
                }
                .transition(.opacity.combined(with: .scale(scale: 0.96)))
            }
        }
        .preferredColorScheme(.dark)
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.easeInOut(duration: 1.0).repeatForever(autoreverses: true)) {
                alertPulse = true
            }
        }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .inactive || newPhase == .background {
                session.persistNow()
            }
        }
        .onDisappear {
            session.persistNow()
        }

        return withTerminationFlush(content)
    }

    private func withTerminationFlush(_ content: some View) -> some View {
        #if os(macOS)
            content.onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                session.persistNow()
            }
        #else
            content
        #endif
    }

    // MARK: Map Workspace + Country Dossier Overlay

    private func mapWorkspace(isWide: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            VStack(spacing: 0) {
                LivingWorldAtlasMap(
                    world: session.world,
                    playerCountryCode: session.playerCountryCode,
                    activeLens: $activeLens,
                    selectedCountryCode: $selectedCountryCode,
                    isDrawerCollapsed: isWide ? $isDrawerCollapsed : nil
                )

                if !emergentPolities.isEmpty {
                    emergentPolitiesStrip
                }
            }

            if let code = selectedCountryCode,
               let inspected = session.world.countries[code]
            {
                if isWide {
                    LWCountryDossierCard(
                        country: inspected,
                        world: session.world,
                        playerCountryCode: session.playerCountryCode,
                        onClose: { selectedCountryCode = nil },
                        onDeclareWar: { session.declareWar(on: inspected.code) },
                        onProposeAlliance: { session.proposeAlliance(with: inspected.code) }
                    )
                    .frame(maxWidth: 380, maxHeight: 490)
                    .padding(14)
                    .transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .topLeading)))
                } else {
                    ZStack {
                        Color.black.opacity(0.55)
                            .ignoresSafeArea()
                            .onTapGesture {
                                selectedCountryCode = nil
                            }
                        LWCountryDossierCard(
                            country: inspected,
                            world: session.world,
                            playerCountryCode: session.playerCountryCode,
                            onClose: { selectedCountryCode = nil },
                            onDeclareWar: { session.declareWar(on: inspected.code) },
                            onProposeAlliance: { session.proposeAlliance(with: inspected.code) }
                        )
                        .padding(12)
                    }
                    .transition(.opacity)
                }
            }
        }
    }

    private var emergentPolities: [LWCountry] {
        session.world.countries.values
            .filter { !LWAtlasGeometryCache.hasMapGeometry(forLWCode: $0.code) }
            .sorted { lhs, rhs in
                if lhs.code == session.playerCountryCode {
                    return true
                }
                if rhs.code == session.playerCountryCode {
                    return false
                }
                if lhs.gdpEstimate != rhs.gdpEstimate {
                    return lhs.gdpEstimate > rhs.gdpEstimate
                }
                return lhs.code < rhs.code
            }
    }

    private var emergentPolitiesStrip: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "mappin.and.ellipse")
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(NativeWarRoomTheme.brass)
                Text("EMERGENT POLITIES")
                    .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                    .tracking(0.6)
                    .foregroundStyle(NativeWarRoomTheme.brass)
            }
            .padding(.leading, 10)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(emergentPolities, id: \.code) { polity in
                        let isSelected = selectedCountryCode == polity.code
                        let atWar = session.world.wars.contains { $0.attacker == polity.code || $0.defender == polity.code }
                        Button {
                            selectedCountryCode = (selectedCountryCode == polity.code) ? nil : polity.code
                        } label: {
                            HStack(spacing: 5) {
                                Text(polity.code)
                                    .font(NativeWarRoomTheme.labelFont(.caption2, weight: .black))
                                    .foregroundStyle(isSelected ? NativeWarRoomTheme.blackboard : NativeWarRoomTheme.brass)
                                Text(polity.name)
                                    .font(NativeWarRoomTheme.bodyFont(.caption2, weight: .semibold))
                                    .foregroundStyle(isSelected ? NativeWarRoomTheme.blackboard : NativeWarRoomTheme.ink)
                                    .lineLimit(1)
                                if atWar {
                                    Image(systemName: "flame.fill")
                                        .font(.system(size: 9))
                                        .foregroundStyle(isSelected ? NativeWarRoomTheme.blackboard : NativeWarRoomTheme.threatRed)
                                }
                                Text(String(format: "%.1f", polity.standardOfLiving))
                                    .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                                    .foregroundStyle(
                                        isSelected
                                            ? NativeWarRoomTheme.blackboard.opacity(0.85)
                                            : NativeWarRoomTheme.mutedInk
                                    )
                            }
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(
                                isSelected
                                    ? NativeWarRoomTheme.brass
                                    : NativeWarRoomTheme.graphite.opacity(0.9)
                            )
                            .clipShape(Capsule())
                            .overlay {
                                Capsule()
                                    .stroke(
                                        atWar
                                            ? NativeWarRoomTheme.threatRed.opacity(0.75)
                                            : NativeWarRoomTheme.brass.opacity(isSelected ? 0.9 : 0.25),
                                        lineWidth: 1
                                    )
                            }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.vertical, 6)
                .padding(.trailing, 10)
            }
        }
        .background(NativeWarRoomTheme.archiveShadow)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(NativeWarRoomTheme.brass.opacity(0.24))
                .frame(height: 1)
        }
    }

    // MARK: Grand-Strategy Top Masthead (HUD)

    private var hud: some View {
        VStack(spacing: 0) {
            HStack(spacing: 12) {
                if let player = session.playerCountry {
                    HStack(spacing: 9) {
                        NativeCountryStandard(
                            countryCode: LWMapCodeBridge.flagAlpha3(for: player.code),
                            size: 32
                        )
                        VStack(alignment: .leading, spacing: 1) {
                            HStack(spacing: 6) {
                                Text(player.name.uppercased())
                                    .font(NativeWarRoomTheme.displayFont(.subheadline, weight: .bold))
                                    .tracking(0.8)
                                    .foregroundStyle(NativeWarRoomTheme.ink)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.75)
                                if player.isGreatPower {
                                    Text("GP")
                                        .font(NativeWarRoomTheme.labelFont(.caption2, weight: .black))
                                        .foregroundStyle(NativeWarRoomTheme.blackboard)
                                        .padding(.horizontal, 5)
                                        .padding(.vertical, 1)
                                        .background(NativeWarRoomTheme.brass, in: RoundedRectangle(cornerRadius: 3))
                                }
                            }
                            Text("\(session.today.stamp)  ·  \(strategyTitle(player.strategy).uppercased())")
                                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .semibold))
                                .foregroundStyle(NativeWarRoomTheme.brass)
                                .lineLimit(1)
                        }
                    }
                }

                // Paradox-style time controls
                HStack(spacing: 6) {
                    Button {
                        session.togglePlay()
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: session.isRunning ? "pause.fill" : "play.fill")
                                .font(.caption.weight(.bold))
                            Text(session.isRunning ? "LIVE" : "PAUSED")
                                .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                        }
                        .padding(.horizontal, 10)
                        .frame(height: 28)
                        .background(
                            session.isRunning
                                ? NativeWarRoomTheme.fieldGreen.opacity(0.28)
                                : NativeWarRoomTheme.olivePanel
                        )
                        .foregroundStyle(
                            session.isRunning
                                ? NativeWarRoomTheme.fieldGreen
                                : NativeWarRoomTheme.brass
                        )
                        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 6, style: .continuous)
                                .stroke(
                                    (session.isRunning ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.brass).opacity(0.55),
                                    lineWidth: 1
                                )
                        }
                    }
                    .buttonStyle(.plain)
                    .keyboardShortcut(.space, modifiers: [])
                    .disabled(session.world.pendingDecision != nil)
                    .accessibilityIdentifier("lw-play-pause")

                    Button {
                        session.stepDay()
                    } label: {
                        Image(systemName: "forward.frame.fill")
                            .font(.caption.weight(.bold))
                            .frame(width: 28, height: 28)
                            .background(NativeWarRoomTheme.olivePanel)
                            .foregroundStyle(NativeWarRoomTheme.ink)
                            .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                            .overlay {
                                RoundedRectangle(cornerRadius: 6, style: .continuous)
                                    .stroke(NativeWarRoomTheme.brass.opacity(0.28), lineWidth: 1)
                            }
                    }
                    .buttonStyle(.plain)
                    .disabled(session.isRunning || session.world.pendingDecision != nil)
                    .help("Advance 1 Day")

                    // 5-speed pip selector
                    HStack(spacing: 2) {
                        ForEach(0 ..< LivingWorldSession.speedLevels.count, id: \.self) { index in
                            let isSelected = session.speed == index
                            let isLit = index <= session.speed
                            Button {
                                session.speed = index
                            } label: {
                                VStack(spacing: 1) {
                                    Text("\(index + 1)×")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(isSelected ? NativeWarRoomTheme.blackboard : (isLit ? NativeWarRoomTheme.brass : NativeWarRoomTheme.mutedInk))
                                }
                                .frame(width: 24, height: 26)
                                .background(
                                    isSelected
                                        ? NativeWarRoomTheme.brass
                                        : (isLit ? NativeWarRoomTheme.brass.opacity(0.18) : NativeWarRoomTheme.graphite)
                                )
                                .clipShape(RoundedRectangle(cornerRadius: 4, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(2)
                    .background(NativeWarRoomTheme.blackboard.opacity(0.85))
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(NativeWarRoomTheme.brass.opacity(0.24), lineWidth: 1)
                    }
                }

                if session.world.pendingDecision != nil {
                    HStack(spacing: 5) {
                        Circle()
                            .fill(NativeWarRoomTheme.threatRed)
                            .frame(width: 6, height: 6)
                            .opacity(alertPulse ? 0.35 : 1.0)
                        Text(LWProse.string(.uiDecisionRequiredBadge, language: session.world.language))
                            .font(NativeWarRoomTheme.labelFont(.caption2, weight: .bold))
                            .foregroundStyle(.white)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(NativeWarRoomTheme.threatRed.opacity(0.88))
                    .clipShape(RoundedRectangle(cornerRadius: 5))
                }

                Spacer(minLength: 8)

                // KPI Telemetry Strip (scrolls horizontally if window is narrow)
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        if let player = session.playerCountry {
                            let balance = dailyFiscalBalance(for: player)
                            hudStat(
                                "£",
                                String(format: "%.0fM", player.treasury),
                                subtitle: String(format: "%+.1f/d", balance),
                                tint: balance >= 0 ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.threatRed
                            )
                            hudStat(
                                "SOL",
                                String(format: "%.1f", player.standardOfLiving),
                                tint: solColor(player.standardOfLiving)
                            )
                            hudStat(
                                "LEG",
                                String(format: "%.0f%%", player.government.legitimacy),
                                tint: NativeWarRoomTheme.statusColor(for: Int(player.government.legitimacy))
                            )
                            hudStat(
                                "RAD",
                                String(format: "%.0f%%", player.radicals * 100),
                                tint: player.radicals > 0.2 ? NativeWarRoomTheme.threatRed : (player.radicals > 0.1 ? NativeWarRoomTheme.alertAmber : NativeWarRoomTheme.fieldGreen)
                            )
                            hudStat(
                                "MIL",
                                String(format: "%.0f", player.armyPower),
                                subtitle: player.mobilized ? "MOB" : nil,
                                tint: player.mobilized ? NativeWarRoomTheme.alertAmber : NativeWarRoomTheme.ink
                            )
                            hudStat(
                                "INF",
                                String(format: "%.0f", player.infamy),
                                tint: player.infamy > 40 ? NativeWarRoomTheme.threatRed : (player.infamy > 15 ? NativeWarRoomTheme.alertAmber : NativeWarRoomTheme.mutedInk)
                            )
                            hudStat(
                                "WAR",
                                session.world.wars.isEmpty ? "PEACE" : "\(session.world.wars.count)",
                                tint: session.world.wars.isEmpty ? NativeWarRoomTheme.fieldGreen : NativeWarRoomTheme.threatRed
                            )
                        }
                    }
                }
                .frame(maxWidth: 460)

                Button {
                    session.pause()
                    session.persistNow()
                    onExit?()
                    dismiss()
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: "xmark")
                            .font(.caption.weight(.bold))
                    }
                    .frame(width: 28, height: 28)
                    .background(NativeWarRoomTheme.olivePanel)
                    .foregroundStyle(NativeWarRoomTheme.ink)
                    .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .stroke(NativeWarRoomTheme.brass.opacity(0.32), lineWidth: 1)
                    }
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Exit Living World")
                .accessibilityIdentifier("lw-exit")
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
        }
        .background(
            LinearGradient(
                colors: [NativeWarRoomTheme.archiveShadow, NativeWarRoomTheme.graphite],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private func hudStat(_ label: String, _ value: String, subtitle: String? = nil, tint: Color = NativeWarRoomTheme.ink) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(NativeWarRoomTheme.mutedInk)
            HStack(alignment: .firstTextBaseline, spacing: 3) {
                Text(value)
                    .font(.system(.caption, design: .monospaced).weight(.bold))
                    .foregroundStyle(tint)
                if let subtitle {
                    Text(subtitle)
                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                        .foregroundStyle(tint.opacity(0.82))
                }
            }
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 4)
        .background(NativeWarRoomTheme.blackboard.opacity(0.45))
        .clipShape(RoundedRectangle(cornerRadius: 5, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 5, style: .continuous)
                .stroke(NativeWarRoomTheme.brass.opacity(0.16), lineWidth: 1)
        }
    }
}
