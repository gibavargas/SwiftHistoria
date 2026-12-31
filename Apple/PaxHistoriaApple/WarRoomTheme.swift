import SwiftUI

// MARK: - Hex Color Support

extension Color {
    init(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3: // RGB (12-bit)
            (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6: // RGB (24-bit)
            (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8: // ARGB (32-bit)
            (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default:
            (a, r, g, b) = (255, 0, 0, 0)
        }
        self.init(
            .sRGB,
            red: Double(r) / 255,
            green: Double(g) / 255,
            blue: Double(b) / 255,
            opacity: Double(a) / 255
        )
    }
}

// MARK: - Living Atlas War Room Palette & Typography

enum NativeWarRoomTheme {
    static let blackboard = Color(hex: "#090a08")
    static let archiveShadow = Color(hex: "#0f100d")
    static let graphite = Color(hex: "#181a15")
    static let olivePanel = Color(hex: "#24251d")
    static let mapPaper = Color(hex: "#d8c79b")
    static let parchment = Color(hex: "#e6d9b8")
    static let brass = Color(hex: "#c5a45f")
    static let oxidizedBrass = Color(hex: "#806b3f")
    static let ink = Color(hex: "#f2e8ce")
    static let mutedInk = Color(hex: "#b8ad91")
    static let signalCyan = Color(hex: "#9db4a2")
    static let fieldGreen = Color(hex: "#81966a")
    static let alertAmber = Color(hex: "#d3a55c")
    static let threatRed = Color(hex: "#b95645")

    static func statusColor(for score: Int, highIsGood: Bool = true) -> Color {
        if highIsGood {
            if score >= 70 {
                return fieldGreen
            }
            if score >= 40 {
                return alertAmber
            }
            return threatRed
        }
        if score >= 70 {
            return threatRed
        }
        if score >= 45 {
            return alertAmber
        }
        return fieldGreen
    }

    static func displayFont(_ style: Font.TextStyle, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .serif).weight(weight)
    }

    static func bodyFont(_ style: Font.TextStyle = .body, weight: Font.Weight = .regular) -> Font {
        .system(style, design: .serif).weight(weight)
    }

    static func labelFont(_ style: Font.TextStyle = .caption, weight: Font.Weight = .bold) -> Font {
        .system(style, design: .monospaced).weight(weight)
    }
}

/// Typography tiers: DATA for small badges/values (caps mono OK), TITLE for
/// section titles and buttons (title case, readable size), and EDITORIAL /
/// CARTOGRAPHIC helpers for Living Atlas war-room framing.
enum NativeTypography {
    /// Small data labels, badges, numeric readouts. Monospaced + caps.
    static func dataLabel(_ size: CGFloat = 11) -> Font {
        .system(size: max(size, 11), weight: .bold, design: .monospaced)
    }

    /// Section titles, buttons, primary labels. Editorial serif hierarchy.
    static func sectionTitle(_ style: Font.TextStyle = .headline) -> Font {
        .system(style, design: .serif).weight(.semibold)
    }

    /// Body copy.
    static func body(_ style: Font.TextStyle = .body) -> Font {
        .system(style, design: .serif)
    }

    /// Monumental brass masthead title for campaign headers and archive covers.
    static func mastheadTitle(_ style: Font.TextStyle = .title2) -> Font {
        .system(style, design: .serif).weight(.bold)
    }

    /// Dossier headline for nation briefings, scenario covers, and field manual cards.
    static func dossierHeadline(_ style: Font.TextStyle = .title3) -> Font {
        .system(style, design: .serif).weight(.semibold)
    }

    /// Crisp uppercase cartographic coordinate / telemetry caption.
    static func cartographicLabel(_ style: Font.TextStyle = .caption2, weight: Font.Weight = .semibold) -> Font {
        .system(style, design: .monospaced).weight(weight)
    }

    /// Tabular numeric readout for GDP, stability, and timeline counters.
    static func telemetryValue(_ style: Font.TextStyle = .caption, weight: Font.Weight = .bold) -> Font {
        .system(style, design: .monospaced).weight(weight).monospacedDigit()
    }
}

// MARK: - Surface & Interaction Modifiers

struct WarRoomCardModifier: ViewModifier {
    var borderColor: Color
    var cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                LinearGradient(
                    colors: [
                        NativeWarRoomTheme.graphite.opacity(0.97),
                        NativeWarRoomTheme.archiveShadow.opacity(0.95)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
            )
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(borderColor, lineWidth: 1)
            }
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(NativeWarRoomTheme.parchment.opacity(0.06))
                    .frame(height: 1)
                    .padding(.horizontal, cornerRadius)
            }
            .shadow(color: Color.black.opacity(0.34), radius: 8, x: 0, y: 4)
    }
}

struct WarRoomDossierModifier: ViewModifier {
    var borderColor: Color
    var cornerRadius: CGFloat

    func body(content: Content) -> some View {
        content
            .background(
                LinearGradient(
                    colors: [
                        NativeWarRoomTheme.olivePanel.opacity(0.92),
                        NativeWarRoomTheme.archiveShadow.opacity(0.96)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            .overlay(alignment: .top) {
                Rectangle()
                    .fill(NativeWarRoomTheme.mapPaper.opacity(0.08))
                    .frame(height: 1)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .stroke(borderColor, lineWidth: 1)
            }
            .shadow(color: Color.black.opacity(0.36), radius: 10, x: 0, y: 5)
    }
}

struct OrbitRingsView: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var rotationLarge: Double = 0
    @State private var rotationSmall: Double = 0
    @State private var pulse: CGFloat = 0.85

    var body: some View {
        ZStack {
            Circle()
                .stroke(
                    NativeWarRoomTheme.brass.opacity(0.16),
                    style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [40, 150])
                )
                .frame(width: 200, height: 200)
                .rotationEffect(.degrees(rotationLarge))

            Circle()
                .stroke(
                    NativeWarRoomTheme.oxidizedBrass.opacity(0.22),
                    style: StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [20, 80])
                )
                .frame(width: 120, height: 120)
                .rotationEffect(.degrees(rotationSmall))

            Circle()
                .stroke(
                    NativeWarRoomTheme.mapPaper.opacity(0.08),
                    style: StrokeStyle(lineWidth: 4, lineCap: .butt, dash: [2, 8])
                )
                .frame(width: 160, height: 160)

            Circle()
                .fill(
                    RadialGradient(
                        colors: [NativeWarRoomTheme.brass.opacity(0.35), Color.clear],
                        center: .center,
                        startRadius: 0,
                        endRadius: 30
                    )
                )
                .frame(width: 60, height: 60)
                .scaleEffect(pulse)
        }
        .onAppear {
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 25).repeatForever(autoreverses: false)) {
                rotationLarge = 360
            }
            withAnimation(.linear(duration: 15).repeatForever(autoreverses: false)) {
                rotationSmall = -360
            }
            withAnimation(.easeInOut(duration: 2.5).repeatForever(autoreverses: true)) {
                pulse = 1.15
            }
        }
    }
}

struct HoverScaleModifier: ViewModifier {
    @State private var isHovered = false
    let scale: CGFloat

    func body(content: Content) -> some View {
        content
            .scaleEffect(isHovered ? scale : 1.0)
            .animation(.spring(response: 0.25, dampingFraction: 0.65), value: isHovered)
            .onHover { hovering in
                isHovered = hovering
            }
    }
}

extension View {
    func hoverScale(_ scale: CGFloat = 1.02) -> some View {
        modifier(HoverScaleModifier(scale: scale))
    }

    func warRoomCard(borderColor: Color = NativeWarRoomTheme.brass.opacity(0.18), cornerRadius: CGFloat = 12) -> some View {
        modifier(WarRoomCardModifier(borderColor: borderColor, cornerRadius: cornerRadius))
    }

    func warRoomDossier(borderColor: Color = NativeWarRoomTheme.brass.opacity(0.22), cornerRadius: CGFloat = 10) -> some View {
        modifier(WarRoomDossierModifier(borderColor: borderColor, cornerRadius: cornerRadius))
    }
}
