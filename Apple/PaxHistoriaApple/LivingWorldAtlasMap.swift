import SwiftUI

// MARK: - Interactive Vector Strategic Map

struct LivingWorldAtlasMap: View {
    let world: LivingWorldState
    let playerCountryCode: String
    @Binding var activeLens: LWMapLens
    @Binding var selectedCountryCode: String?
    var isDrawerCollapsed: Binding<Bool>?

    @State private var zoomScale: CGFloat = 1.0
    @State private var lastZoomScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var lastOffset: CGSize = .zero
    @State private var hoveredCountryCode: String?
    @State private var hoverScreenLocation: CGPoint = .zero

    private var maxWorldGDP: Double {
        max(10.0, world.countries.values.map(\.gdpEstimate).max() ?? 50.0)
    }

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let scaleX = max(0.01, size.width / 1000.0)
            let scaleY = max(0.01, size.height / 600.0)

            ZStack {
                let dragGesture = DragGesture(minimumDistance: 0)
                    .onChanged { value in
                        let proposed = CGSize(
                            width: lastOffset.width + value.translation.width,
                            height: lastOffset.height + value.translation.height
                        )
                        offset = clampOffset(proposed, size: size, zoom: zoomScale)
                    }
                    .onEnded { value in
                        let distance = hypot(value.translation.width, value.translation.height)
                        if distance < 10 {
                            let mapPt = reverseTransform(value.location, size: size, scaleX: scaleX, scaleY: scaleY)
                            if let hit = GeopoliticalMapData.nonWaterRegions.first(where: {
                                $0.path.boundingRect.contains(mapPt) && $0.path.contains(mapPt)
                            }), let lwCode = LWMapCodeBridge.toLWCode(hit.countryCode, in: world) {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    selectedCountryCode = (selectedCountryCode == lwCode) ? nil : lwCode
                                }
                            } else {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    selectedCountryCode = nil
                                }
                            }
                        } else {
                            lastOffset = offset
                        }
                    }

                let magnificationGesture = MagnificationGesture()
                    .onChanged { value in
                        zoomScale = max(1.0, min(lastZoomScale * value, 10.0))
                    }
                    .onEnded { _ in
                        zoomScale = max(1.0, min(zoomScale, 10.0))
                        lastZoomScale = zoomScale
                        withAnimation(.easeOut(duration: 0.2)) {
                            offset = clampOffset(offset, size: size, zoom: zoomScale)
                            lastOffset = offset
                        }
                    }

                let doubleTapGesture = TapGesture(count: 2)
                    .onEnded {
                        withAnimation(.easeOut(duration: 0.25)) {
                            zoomScale = min(zoomScale + 1.8, 10.0)
                            lastZoomScale = zoomScale
                            offset = clampOffset(offset, size: size, zoom: zoomScale)
                            lastOffset = offset
                        }
                    }

                Canvas(opaque: true, colorMode: .nonLinear, rendersAsynchronously: true) { context, canvasSize in
                    context.fill(
                        Path(CGRect(origin: .zero, size: canvasSize)),
                        with: .color(Color(hex: "#b3b49a"))
                    )
                    drawGridLines(context: context, size: canvasSize)

                    context.drawLayer { ctx in
                        ctx.translateBy(x: canvasSize.width / 2 + offset.width, y: canvasSize.height / 2 + offset.height)
                        ctx.scaleBy(x: zoomScale, y: zoomScale)
                        ctx.translateBy(x: -canvasSize.width / 2, y: -canvasSize.height / 2)
                        drawOceanWaves(context: ctx, scaleX: scaleX, scaleY: scaleY)
                        drawCompassRose(context: ctx, scaleX: scaleX, scaleY: scaleY)
                        drawAtlasWorld(context: ctx, size: canvasSize, scaleX: scaleX, scaleY: scaleY)
                    }
                }
                .frame(width: size.width, height: size.height)
                .contentShape(Rectangle())
                .gesture(
                    SimultaneousGesture(
                        SimultaneousGesture(dragGesture, magnificationGesture),
                        doubleTapGesture
                    )
                )
                .onContinuousHover { phase in
                    switch phase {
                    case let .active(location):
                        hoverScreenLocation = location
                        let mapPt = reverseTransform(location, size: size, scaleX: scaleX, scaleY: scaleY)
                        if let hit = GeopoliticalMapData.nonWaterRegions.first(where: {
                            $0.path.boundingRect.contains(mapPt) && $0.path.contains(mapPt)
                        }) {
                            hoveredCountryCode = LWMapCodeBridge.toLWCode(hit.countryCode, in: world)
                        } else {
                            hoveredCountryCode = nil
                        }
                    case .ended:
                        hoveredCountryCode = nil
                    }
                }

                // Active War Front Progress Pills overlay (sharp SwiftUI vectors)
                if activeLens == .warsAndFronts || activeLens == .diplomacy {
                    ForEach(world.wars, id: \.id) { war in
                        if let ptA = LWAtlasGeometryCache.mapCenter(forLWCode: war.attacker),
                           let ptB = LWAtlasGeometryCache.mapCenter(forLWCode: war.defender)
                        {
                            let midMap = CGPoint(x: (ptA.x + ptB.x) * 0.5, y: (ptA.y + ptB.y) * 0.5 - 14)
                            let screenPt = screenPoint(forMapPoint: midMap, size: size, scaleX: scaleX, scaleY: scaleY)
                            if screenPt.x > 40, screenPt.x < size.width - 40, screenPt.y > 40, screenPt.y < size.height - 40 {
                                let progress = war.fronts.first?.progress ?? 0
                                HStack(spacing: 4) {
                                    Image(systemName: "flame.fill")
                                        .font(.system(size: 8))
                                        .foregroundStyle(NativeWarRoomTheme.threatRed)
                                    Text("\(war.attacker) vs \(war.defender)")
                                        .font(.system(size: 8, weight: .bold, design: .monospaced))
                                        .foregroundStyle(NativeWarRoomTheme.ink)
                                    Text(String(format: "%+.0f", progress))
                                        .font(.system(size: 8, weight: .black, design: .monospaced))
                                        .foregroundStyle(progress >= 0 ? NativeWarRoomTheme.threatRed : NativeWarRoomTheme.signalCyan)
                                }
                                .padding(.horizontal, 6)
                                .padding(.vertical, 3)
                                .background(NativeWarRoomTheme.archiveShadow.opacity(0.94), in: Capsule())
                                .overlay {
                                    Capsule().stroke(NativeWarRoomTheme.threatRed.opacity(0.65), lineWidth: 1)
                                }
                                .position(screenPt)
                                .allowsHitTesting(false)
                            }
                        }
                    }
                }

                // Top-right Lens Pill Bar + optional Drawer Expand button
                VStack(alignment: .trailing, spacing: 8) {
                    HStack(spacing: 6) {
                        HStack(spacing: 3) {
                            ForEach(LWMapLens.allCases) { lens in
                                let isSelected = activeLens == lens
                                Button {
                                    withAnimation(.easeOut(duration: 0.16)) {
                                        activeLens = lens
                                    }
                                } label: {
                                    HStack(spacing: 4) {
                                        Image(systemName: lens.systemImage)
                                            .font(.system(size: 10, weight: .bold))
                                        Text(lens.title.uppercased())
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    }
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 5)
                                    .background(isSelected ? NativeWarRoomTheme.brass : Color.clear)
                                    .foregroundStyle(isSelected ? NativeWarRoomTheme.blackboard : NativeWarRoomTheme.ink)
                                    .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(4)
                        .background(NativeWarRoomTheme.archiveShadow.opacity(0.92), in: Capsule())
                        .overlay {
                            Capsule().stroke(NativeWarRoomTheme.brass.opacity(0.4), lineWidth: 1)
                        }

                        if let collapsedBinding = isDrawerCollapsed, collapsedBinding.wrappedValue {
                            Button {
                                withAnimation(.easeOut(duration: 0.2)) {
                                    collapsedBinding.wrappedValue = false
                                }
                            } label: {
                                Image(systemName: "sidebar.left")
                                    .font(.caption.weight(.bold))
                                    .frame(width: 30, height: 30)
                                    .background(NativeWarRoomTheme.archiveShadow.opacity(0.92))
                                    .foregroundStyle(NativeWarRoomTheme.brass)
                                    .clipShape(Circle())
                                    .overlay {
                                        Circle().stroke(NativeWarRoomTheme.brass.opacity(0.4), lineWidth: 1)
                                    }
                            }
                            .buttonStyle(.plain)
                            .help("Expand Command Drawer")
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)

                // Bottom-left Minimap Viewport Indicator + Lens Legend
                HStack(alignment: .bottom, spacing: 10) {
                    minimapIndicator(size: size, scaleX: scaleX, scaleY: scaleY)
                    lensLegendOverlay
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)

                // Bottom-right Floating Brass Zoom Controls
                VStack(spacing: 6) {
                    zoomButton(icon: "plus") {
                        withAnimation(.easeOut(duration: 0.2)) {
                            zoomScale = min(zoomScale + 0.65, 10.0)
                            lastZoomScale = zoomScale
                        }
                    }
                    zoomButton(icon: "minus") {
                        withAnimation(.easeOut(duration: 0.2)) {
                            zoomScale = max(zoomScale - 0.65, 1.0)
                            lastZoomScale = zoomScale
                            if zoomScale == 1.0 {
                                offset = .zero
                                lastOffset = .zero
                            } else {
                                offset = clampOffset(offset, size: size, zoom: zoomScale)
                                lastOffset = offset
                            }
                        }
                    }
                    zoomButton(icon: "arrow.counterclockwise") {
                        withAnimation(.easeOut(duration: 0.25)) {
                            zoomScale = 1.0
                            lastZoomScale = 1.0
                            offset = .zero
                            lastOffset = .zero
                        }
                    }
                }
                .padding(6)
                .background(NativeWarRoomTheme.archiveShadow.opacity(0.88), in: RoundedRectangle(cornerRadius: 8))
                .overlay {
                    RoundedRectangle(cornerRadius: 8).stroke(NativeWarRoomTheme.brass.opacity(0.32), lineWidth: 1)
                }
                .padding(12)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)

                // Cartographic Hover Tooltip
                if let hoveredCode = hoveredCountryCode,
                   let hoveredCountry = world.countries[hoveredCode]
                {
                    hoverTooltip(for: hoveredCountry)
                        .position(
                            x: min(max(130, hoverScreenLocation.x + 135), max(130, size.width - 135)),
                            y: min(max(72, hoverScreenLocation.y - 54), max(72, size.height - 90))
                        )
                        .allowsHitTesting(false)
                }
            }
        }
    }

    private func zoomButton(icon: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
                .frame(width: 28, height: 28)
                .background(NativeWarRoomTheme.olivePanel.opacity(0.95))
                .foregroundStyle(NativeWarRoomTheme.brass)
                .clipShape(RoundedRectangle(cornerRadius: 5))
                .overlay {
                    RoundedRectangle(cornerRadius: 5).stroke(NativeWarRoomTheme.brass.opacity(0.28), lineWidth: 1)
                }
        }
        .buttonStyle(.plain)
    }

    private func hoverTooltip(for country: LWCountry) -> some View {
        let relation = country.code == playerCountryCode ? nil : world.relation(from: playerCountryCode, to: country.code)
        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 7) {
                NativeCountryStandard(countryCode: LWMapCodeBridge.flagAlpha3(for: country.code), size: 22)
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 5) {
                        Text(country.name)
                            .font(NativeWarRoomTheme.displayFont(.caption, weight: .bold))
                            .foregroundStyle(NativeWarRoomTheme.ink)
                            .lineLimit(1)
                        if country.isGreatPower {
                            Text("GP")
                                .font(.system(size: 8, weight: .black, design: .monospaced))
                                .foregroundStyle(NativeWarRoomTheme.blackboard)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(NativeWarRoomTheme.brass, in: RoundedRectangle(cornerRadius: 2))
                        }
                    }
                    Text(strategyLabel(country.strategy))
                        .font(.system(size: 9, weight: .semibold, design: .monospaced))
                        .foregroundStyle(NativeWarRoomTheme.brass)
                }
            }

            Rectangle()
                .fill(NativeWarRoomTheme.brass.opacity(0.2))
                .frame(height: 1)

            HStack(spacing: 10) {
                Text(String(format: "SOL %.1f", country.standardOfLiving))
                    .foregroundStyle(country.standardOfLiving > 14 ? NativeWarRoomTheme.fieldGreen : (country.standardOfLiving < 9 ? NativeWarRoomTheme.threatRed : NativeWarRoomTheme.alertAmber))
                Text(String(format: "£%.0fM", country.treasury))
                    .foregroundStyle(NativeWarRoomTheme.ink)
                if let relation {
                    Text(String(format: "REL %+.0f", relation))
                        .foregroundStyle(relation >= 15 ? NativeWarRoomTheme.fieldGreen : (relation <= -15 ? NativeWarRoomTheme.threatRed : NativeWarRoomTheme.mutedInk))
                } else {
                    Text("PLAYER")
                        .foregroundStyle(NativeWarRoomTheme.brass)
                }
            }
            .font(.system(size: 9, weight: .bold, design: .monospaced))
        }
        .padding(9)
        .frame(width: 220, alignment: .leading)
        .background(NativeWarRoomTheme.archiveShadow.opacity(0.96), in: RoundedRectangle(cornerRadius: 8))
        .overlay {
            RoundedRectangle(cornerRadius: 8).stroke(NativeWarRoomTheme.brass.opacity(0.55), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.45), radius: 8, x: 0, y: 4)
    }

    private func minimapIndicator(size: CGSize, scaleX: CGFloat, scaleY: CGFloat) -> some View {
        let miniSize = CGSize(width: 104, height: 62)
        let topLeft = reverseTransform(.zero, size: size, scaleX: scaleX, scaleY: scaleY)
        let bottomRight = reverseTransform(CGPoint(x: size.width, y: size.height), size: size, scaleX: scaleX, scaleY: scaleY)
        let normX = max(0, min(1, topLeft.x / 1000.0))
        let normY = max(0, min(1, topLeft.y / 600.0))
        let normW = max(0.06, min(1.0 - normX, (bottomRight.x - topLeft.x) / 1000.0))
        let normH = max(0.06, min(1.0 - normY, (bottomRight.y - topLeft.y) / 600.0))

        return ZStack(alignment: .topLeading) {
            Canvas(opaque: true) { ctx, mSize in
                ctx.fill(Path(CGRect(origin: .zero, size: mSize)), with: .color(Color(hex: "#23261d")))
                let t = CGAffineTransform(scaleX: mSize.width / 1000.0, y: mSize.height / 600.0)
                for lm in GeopoliticalMapData.landmasses {
                    ctx.fill(lm.path.applying(t), with: .color(NativeWarRoomTheme.mapPaper.opacity(0.45)))
                }
            }
            .frame(width: miniSize.width, height: miniSize.height)

            Rectangle()
                .stroke(NativeWarRoomTheme.brass, lineWidth: 1.5)
                .background(NativeWarRoomTheme.brass.opacity(0.14))
                .frame(width: miniSize.width * normW, height: miniSize.height * normH)
                .offset(x: miniSize.width * normX, y: miniSize.height * normY)
        }
        .frame(width: miniSize.width, height: miniSize.height)
        .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .stroke(NativeWarRoomTheme.brass.opacity(0.42), lineWidth: 1)
        }
        .shadow(color: .black.opacity(0.35), radius: 4, x: 0, y: 2)
        .allowsHitTesting(false)
    }

    private var lensLegendOverlay: some View {
        HStack(spacing: 8) {
            switch activeLens {
            case .diplomacy:
                legendDot("YOU", NativeWarRoomTheme.brass)
                legendDot("ALLY", NativeWarRoomTheme.fieldGreen)
                legendDot("WAR", NativeWarRoomTheme.threatRed)
                legendDot("POWER", NativeWarRoomTheme.alertAmber)
            case .livingStandard:
                legendDot("SOL <9", NativeWarRoomTheme.threatRed)
                legendDot("9–14", NativeWarRoomTheme.alertAmber)
                legendDot(">14", NativeWarRoomTheme.fieldGreen)
            case .warsAndFronts:
                legendDot("BELLIGERENT", NativeWarRoomTheme.threatRed)
                legendDot("ALLY", NativeWarRoomTheme.alertAmber)
                legendDot("PEACE", NativeWarRoomTheme.olivePanel)
            case .industryAndGDP:
                legendDot("AGRARIAN", NativeWarRoomTheme.mapPaper)
                legendDot("INDUSTRIAL", NativeWarRoomTheme.brass)
                legendDot("CORE GP", NativeWarRoomTheme.fieldGreen)
            }
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .background(NativeWarRoomTheme.archiveShadow.opacity(0.9), in: RoundedRectangle(cornerRadius: 6))
        .overlay {
            RoundedRectangle(cornerRadius: 6).stroke(NativeWarRoomTheme.brass.opacity(0.26), lineWidth: 1)
        }
        .allowsHitTesting(false)
    }

    private func legendDot(_ title: String, _ color: Color) -> some View {
        HStack(spacing: 4) {
            Circle()
                .fill(color)
                .frame(width: 7, height: 7)
            Text(title)
                .font(.system(size: 8, weight: .bold, design: .monospaced))
                .foregroundStyle(NativeWarRoomTheme.ink)
        }
    }

    // MARK: Coordinate Math

    private func clampOffset(_ proposed: CGSize, size: CGSize, zoom: CGFloat) -> CGSize {
        guard zoom > 1.0 else { return .zero }
        let maxX = (zoom - 1.0) * size.width / 2.0 + 100.0
        let maxY = (zoom - 1.0) * size.height / 2.0 + 100.0
        return CGSize(
            width: max(-maxX, min(maxX, proposed.width)),
            height: max(-maxY, min(maxY, proposed.height))
        )
    }

    private func reverseTransform(_ location: CGPoint, size: CGSize, scaleX: CGFloat, scaleY: CGFloat) -> CGPoint {
        let baseX = size.width / 2.0 + (location.x - offset.width - size.width / 2.0) / zoomScale
        let baseY = size.height / 2.0 + (location.y - offset.height - size.height / 2.0) / zoomScale
        return CGPoint(x: baseX / scaleX, y: baseY / scaleY)
    }

    private func screenPoint(forMapPoint pt: CGPoint, size: CGSize, scaleX: CGFloat, scaleY: CGFloat) -> CGPoint {
        let baseX = pt.x * scaleX
        let baseY = pt.y * scaleY
        return CGPoint(
            x: size.width / 2.0 + offset.width + (baseX - size.width / 2.0) * zoomScale,
            y: size.height / 2.0 + offset.height + (baseY - size.height / 2.0) * zoomScale
        )
    }

    // MARK: Canvas Drawing Passes

    private func drawGridLines(context: GraphicsContext, size: CGSize) {
        let stepX = size.width / 12.0
        let stepY = size.height / 8.0
        var gridPath = Path()
        for x in stride(from: stepX, to: size.width, by: stepX) {
            gridPath.move(to: CGPoint(x: x, y: 0))
            gridPath.addLine(to: CGPoint(x: x, y: size.height))
        }
        for y in stride(from: stepY, to: size.height, by: stepY) {
            gridPath.move(to: CGPoint(x: 0, y: y))
            gridPath.addLine(to: CGPoint(x: size.width, y: y))
        }
        context.stroke(
            gridPath,
            with: .color(NativeWarRoomTheme.graphite.opacity(0.11)),
            style: StrokeStyle(lineWidth: 0.9, dash: [4, 4])
        )
    }

    private func drawOceanWaves(context: GraphicsContext, scaleX: CGFloat, scaleY: CGFloat) {
        let centers: [CGPoint] = [
            CGPoint(x: 310, y: 295),
            CGPoint(x: 115, y: 255),
            CGPoint(x: 165, y: 405),
            CGPoint(x: 880, y: 225),
            CGPoint(x: 905, y: 415),
            CGPoint(x: 640, y: 445)
        ]
        for center in centers {
            let cx = center.x * scaleX
            let cy = center.y * scaleY
            var wave = Path()
            wave.move(to: CGPoint(x: cx - 14 / zoomScale, y: cy))
            wave.addQuadCurve(
                to: CGPoint(x: cx, y: cy),
                control: CGPoint(x: cx - 7 / zoomScale, y: cy - 3.5 / zoomScale)
            )
            wave.addQuadCurve(
                to: CGPoint(x: cx + 14 / zoomScale, y: cy),
                control: CGPoint(x: cx + 7 / zoomScale, y: cy - 3.5 / zoomScale)
            )
            context.stroke(wave, with: .color(NativeWarRoomTheme.graphite.opacity(0.18)), style: StrokeStyle(lineWidth: 1.1 / zoomScale, lineCap: .round))
        }
    }

    private func drawCompassRose(context: GraphicsContext, scaleX: CGFloat, scaleY: CGFloat) {
        let center = CGPoint(x: 92 * scaleX, y: 495 * scaleY)
        let r = 22.0 / zoomScale
        let innerR = 5.5 / zoomScale

        let outerRect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
        context.stroke(Path(ellipseIn: outerRect), with: .color(NativeWarRoomTheme.graphite.opacity(0.28)), lineWidth: 1.0 / zoomScale)

        let innerRect = CGRect(x: center.x - r * 0.72, y: center.y - r * 0.72, width: r * 1.44, height: r * 1.44)
        context.stroke(Path(ellipseIn: innerRect), with: .color(NativeWarRoomTheme.oxidizedBrass.opacity(0.32)), style: StrokeStyle(lineWidth: 0.7 / zoomScale, dash: [2, 2].map { $0 / zoomScale }))

        var star = Path()
        for i in 0 ..< 4 {
            let angle = Double(i) * .pi / 2.0
            let tip = CGPoint(x: center.x + CGFloat(cos(angle)) * r, y: center.y + CGFloat(sin(angle)) * r)
            let left = CGPoint(x: center.x + CGFloat(cos(angle - .pi / 4.0)) * innerR, y: center.y + CGFloat(sin(angle - .pi / 4.0)) * innerR)
            let right = CGPoint(x: center.x + CGFloat(cos(angle + .pi / 4.0)) * innerR, y: center.y + CGFloat(sin(angle + .pi / 4.0)) * innerR)
            star.move(to: center)
            star.addLine(to: left)
            star.addLine(to: tip)
            star.addLine(to: right)
            star.closeSubpath()
        }
        context.fill(star, with: .color(NativeWarRoomTheme.oxidizedBrass.opacity(0.24)))
        context.stroke(star, with: .color(NativeWarRoomTheme.graphite.opacity(0.38)), lineWidth: 0.8 / zoomScale)

        let nText = Text("N")
            .font(.system(size: 7 / zoomScale, weight: .black, design: .serif))
            .foregroundColor(NativeWarRoomTheme.graphite.opacity(0.55))
        context.draw(nText, at: CGPoint(x: center.x, y: center.y - r - 5 / zoomScale), anchor: .center)
    }

    private func drawAtlasWorld(context: GraphicsContext, size: CGSize, scaleX: CGFloat, scaleY: CGFloat) {
        let minLocalX = (-size.width / 2.0 - offset.width) / zoomScale + size.width / 2.0
        let maxLocalX = (size.width / 2.0 - offset.width) / zoomScale + size.width / 2.0
        let minLocalY = (-size.height / 2.0 - offset.height) / zoomScale + size.height / 2.0
        let maxLocalY = (size.height / 2.0 - offset.height) / zoomScale + size.height / 2.0

        let visibleRect = CGRect(
            x: minLocalX / scaleX - 150.0,
            y: minLocalY / scaleY - 150.0,
            width: (maxLocalX - minLocalX) / scaleX + 300.0,
            height: (maxLocalY - minLocalY) / scaleY + 300.0
        )

        let transform = CGAffineTransform(scaleX: scaleX, y: scaleY)

        // 1. Landmasses base
        for lm in GeopoliticalMapData.landmasses {
            guard visibleRect.intersects(lm.path.boundingRect) else { continue }
            let path = lm.path.applying(transform)
            context.fill(path, with: .color(Color(hex: "#c9bc92")))
            context.stroke(path, with: .color(NativeWarRoomTheme.graphite.opacity(0.28)), lineWidth: 1.0 / zoomScale)
        }

        // Precompute player allies & war enemies for fast region styling
        let playerAllies = Set(LivingWorldTick.allies(of: playerCountryCode, world: world))
        var playerEnemies = Set<String>()
        var allBelligerents = Set<String>()
        var allWarAllies = Set<String>()
        for war in world.wars {
            allBelligerents.insert(war.attacker)
            allBelligerents.insert(war.defender)
            allWarAllies.formUnion(war.attackerAllies)
            allWarAllies.formUnion(war.defenderAllies)
            if war.attacker == playerCountryCode || war.attackerAllies.contains(playerCountryCode) {
                playerEnemies.insert(war.defender)
                playerEnemies.formUnion(war.defenderAllies)
            }
            if war.defender == playerCountryCode || war.defenderAllies.contains(playerCountryCode) {
                playerEnemies.insert(war.attacker)
                playerEnemies.formUnion(war.attackerAllies)
            }
        }

        // 2. Geopolitical Regions
        for reg in GeopoliticalMapData.nonWaterRegions {
            guard visibleRect.intersects(reg.path.boundingRect) else { continue }
            let path = reg.path.applying(transform)
            let lwCode = LWMapCodeBridge.toLWCode(reg.countryCode, in: world)
            let lwCountry = lwCode.flatMap { world.countries[$0] }
            let isSelected = lwCode != nil && lwCode == selectedCountryCode
            let isHovered = lwCode != nil && lwCode == hoveredCountryCode

            drawRegionFill(
                context: context,
                path: path,
                lwCode: lwCode,
                lwCountry: lwCountry,
                playerAllies: playerAllies,
                playerEnemies: playerEnemies,
                allBelligerents: allBelligerents,
                allWarAllies: allWarAllies
            )

            // Exhaustion crimson halo in Wars lens
            if activeLens == .warsAndFronts, let lwCountry, lwCountry.warExhaustion > 15 {
                let glowAlpha = min(0.75, lwCountry.warExhaustion / 100.0)
                context.stroke(path, with: .color(NativeWarRoomTheme.threatRed.opacity(glowAlpha)), lineWidth: 3.0 / zoomScale)
            }

            // Border styling
            if isSelected {
                context.stroke(path, with: .color(NativeWarRoomTheme.ink), lineWidth: 2.8 / zoomScale)
                context.stroke(path, with: .color(NativeWarRoomTheme.brass), lineWidth: 1.5 / zoomScale)
            } else if isHovered {
                context.stroke(path, with: .color(NativeWarRoomTheme.parchment.opacity(0.9)), lineWidth: 1.8 / zoomScale)
            } else if lwCode == playerCountryCode {
                context.stroke(path, with: .color(NativeWarRoomTheme.brass.opacity(0.9)), lineWidth: 1.6 / zoomScale)
            } else {
                context.stroke(path, with: .color(NativeWarRoomTheme.graphite.opacity(0.36)), lineWidth: 0.85 / zoomScale)
            }
        }

        // 3. State borders when zoomed in
        if zoomScale >= 1.8 {
            for stateReg in GeopoliticalMapData.states {
                guard visibleRect.intersects(stateReg.path.boundingRect) else { continue }
                let path = stateReg.path.applying(transform)
                context.stroke(path, with: .color(NativeWarRoomTheme.graphite.opacity(0.2)), lineWidth: 0.7 / zoomScale)
            }
        }

        // 4. Active War Front Vectors (dashed crimson arcs between capitals)
        if activeLens == .warsAndFronts || activeLens == .diplomacy {
            for war in world.wars {
                guard let ptA = LWAtlasGeometryCache.mapCenter(forLWCode: war.attacker),
                      let ptB = LWAtlasGeometryCache.mapCenter(forLWCode: war.defender)
                else { continue }

                let p1 = CGPoint(x: ptA.x * scaleX, y: ptA.y * scaleY)
                let p2 = CGPoint(x: ptB.x * scaleX, y: ptB.y * scaleY)
                let mid = CGPoint(
                    x: (p1.x + p2.x) * 0.5,
                    y: (p1.y + p2.y) * 0.5 - max(12, hypot(p2.x - p1.x, p2.y - p1.y) * 0.14)
                )

                var arc = Path()
                arc.move(to: p1)
                arc.addQuadCurve(to: p2, control: mid)

                context.stroke(
                    arc,
                    with: .color(NativeWarRoomTheme.threatRed.opacity(activeLens == .warsAndFronts ? 0.92 : 0.65)),
                    style: StrokeStyle(
                        lineWidth: (activeLens == .warsAndFronts ? 2.4 : 1.6) / zoomScale,
                        lineCap: .round,
                        dash: [6, 4].map { $0 / zoomScale }
                    )
                )
            }
        }

        // 5. Simulated Nation Capital & Great Power Badges
        for code in world.sortedCountryCodes() {
            guard let country = world.countries[code],
                  let mapCenter = LWAtlasGeometryCache.mapCenter(forLWCode: code),
                  visibleRect.contains(mapCenter)
            else { continue }

            let pt = CGPoint(x: mapCenter.x * scaleX, y: mapCenter.y * scaleY)
            let isPlayer = code == playerCountryCode
            let radius = (isPlayer || country.isGreatPower ? 4.2 : 2.8) / zoomScale
            let dotRect = CGRect(x: pt.x - radius, y: pt.y - radius, width: radius * 2, height: radius * 2)
            let dotColor = isPlayer ? NativeWarRoomTheme.brass : (country.isGreatPower ? NativeWarRoomTheme.threatRed : NativeWarRoomTheme.graphite)

            context.fill(Path(ellipseIn: dotRect), with: .color(dotColor))
            context.stroke(Path(ellipseIn: dotRect), with: .color(NativeWarRoomTheme.parchment), lineWidth: 0.9 / zoomScale)

            if country.isGreatPower || isPlayer || zoomScale >= 1.4 {
                let tag = (country.isGreatPower && activeLens == .industryAndGDP) ? "\(country.code) ★" : country.code
                let label = Text(tag)
                    .font(.system(size: (isPlayer || country.isGreatPower ? 7.5 : 6.2) / zoomScale, weight: .black, design: .monospaced))
                    .foregroundColor(NativeWarRoomTheme.archiveShadow)
                let halo = Text(tag)
                    .font(.system(size: (isPlayer || country.isGreatPower ? 7.5 : 6.2) / zoomScale, weight: .black, design: .monospaced))
                    .foregroundColor(NativeWarRoomTheme.parchment.opacity(0.85))
                let off = 0.6 / zoomScale
                let labelPt = CGPoint(x: pt.x, y: pt.y - radius - 2.5 / zoomScale)
                context.draw(halo, at: CGPoint(x: labelPt.x + off, y: labelPt.y + off), anchor: .bottom)
                context.draw(label, at: labelPt, anchor: .bottom)
            }
        }
    }

    private func drawRegionFill(
        context: GraphicsContext,
        path: Path,
        lwCode: String?,
        lwCountry: LWCountry?,
        playerAllies: Set<String>,
        playerEnemies: Set<String>,
        allBelligerents: Set<String>,
        allWarAllies: Set<String>
    ) {
        switch activeLens {
        case .diplomacy:
            guard let lwCode, lwCountry != nil else {
                context.fill(path, with: .color(NativeWarRoomTheme.mapPaper.opacity(0.32)))
                return
            }
            if lwCode == playerCountryCode {
                context.fill(path, with: .color(NativeWarRoomTheme.brass.opacity(0.62)))
            } else if playerEnemies.contains(lwCode) {
                drawDiagonalStripes(context: context, path: path, baseColor: NativeWarRoomTheme.threatRed.opacity(0.45), stripeColor: NativeWarRoomTheme.threatRed.opacity(0.75))
            } else if playerAllies.contains(lwCode) {
                context.fill(path, with: .color(NativeWarRoomTheme.fieldGreen.opacity(0.48)))
            } else {
                context.fill(path, with: .color(NativeWarRoomTheme.alertAmber.opacity(0.32)))
            }

        case .livingStandard:
            guard let lwCountry else {
                context.fill(path, with: .color(NativeWarRoomTheme.mapPaper.opacity(0.26)))
                return
            }
            let sol = lwCountry.standardOfLiving
            let fill: Color = if sol < 9.0 {
                NativeWarRoomTheme.threatRed
            } else if sol <= 14.0 {
                Color.lerp(from: NativeWarRoomTheme.alertAmber, to: NativeWarRoomTheme.fieldGreen, fraction: (sol - 9.0) / 5.0)
            } else {
                NativeWarRoomTheme.fieldGreen
            }
            context.fill(path, with: .color(fill.opacity(0.58)))

        case .warsAndFronts:
            guard let lwCode, lwCountry != nil else {
                context.fill(path, with: .color(NativeWarRoomTheme.mapPaper.opacity(0.24)))
                return
            }
            if allBelligerents.contains(lwCode) {
                drawDiagonalStripes(context: context, path: path, baseColor: NativeWarRoomTheme.threatRed.opacity(0.5), stripeColor: NativeWarRoomTheme.threatRed.opacity(0.8))
            } else if allWarAllies.contains(lwCode) {
                context.fill(path, with: .color(NativeWarRoomTheme.alertAmber.opacity(0.46)))
            } else {
                context.fill(path, with: .color(NativeWarRoomTheme.olivePanel.opacity(0.22)))
            }

        case .industryAndGDP:
            guard let lwCountry else {
                context.fill(path, with: .color(NativeWarRoomTheme.mapPaper.opacity(0.25)))
                return
            }
            let norm = min(1.0, max(0.0, lwCountry.gdpEstimate / maxWorldGDP))
            let fill = norm < 0.5
                ? Color.lerp(from: NativeWarRoomTheme.mapPaper, to: NativeWarRoomTheme.brass, fraction: norm * 2.0)
                : Color.lerp(from: NativeWarRoomTheme.brass, to: NativeWarRoomTheme.fieldGreen, fraction: (norm - 0.5) * 2.0)
            context.fill(path, with: .color(fill.opacity(0.62)))
        }
    }

    private func drawDiagonalStripes(context: GraphicsContext, path: Path, baseColor: Color, stripeColor: Color) {
        var ctx = context
        ctx.fill(path, with: .color(baseColor))
        ctx.clip(to: path)
        let bounds = path.boundingRect
        let spacing = 9.0 / zoomScale
        var stripePath = Path()
        for x in stride(from: bounds.minX - bounds.height, to: bounds.maxX, by: spacing) {
            stripePath.move(to: CGPoint(x: x, y: bounds.minY))
            stripePath.addLine(to: CGPoint(x: x + bounds.height, y: bounds.maxY))
        }
        ctx.stroke(stripePath, with: .color(stripeColor), lineWidth: 2.0 / zoomScale)
    }

    private func strategyLabel(_ strategy: LWCountryStrategy) -> String {
        switch strategy {
        case .balanced: "BALANCED"
        case .expansionist: "EXPANSIONIST"
        case .economicTurtle: "ECONOMIC TURTLE"
        case .opportunist: "OPPORTUNIST"
        }
    }
}
