import AirnodCore
import SwiftUI

enum AirnodTheme {
    // Exact palette sampled from reference UI — pure dark charcoal + slate/lavender + #897BEE accent
    static let bg = Color(red: 49 / 255, green: 49 / 255, blue: 49 / 255)             // #313131
    static let sidebarBg = Color(red: 40 / 255, green: 40 / 255, blue: 42 / 255)      // #28282A
    static let surface = Color(red: 58 / 255, green: 59 / 255, blue: 62 / 255)        // #3A3B3E
    static let surfaceElevated = Color(red: 67 / 255, green: 68 / 255, blue: 71 / 255) // #434447

    static let ringOuter = Color(red: 75 / 255, green: 77 / 255, blue: 78 / 255)      // #4B4D4E
    static let ringMid = Color(red: 133 / 255, green: 137 / 255, blue: 152 / 255)     // #858998
    static let ringInner = Color(red: 174 / 255, green: 179 / 255, blue: 213 / 255)   // #AEB3D5
    static let lavenderLight = Color(red: 211 / 255, green: 216 / 255, blue: 250 / 255) // #D3D8FA
    static let accent = Color(red: 137 / 255, green: 123 / 255, blue: 238 / 255)      // #897BEE

    static let textPrimary = Color(red: 250 / 255, green: 250 / 255, blue: 250 / 255) // #FAFAFA
    static let textSecondary = Color(red: 158 / 255, green: 162 / 255, blue: 175 / 255)
}

// MARK: - Shared Modifiers & Buttons

extension View {
    func airnodCard(cornerRadius: CGFloat = 18, elevated: Bool = false) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        return self
            .background(shape.fill(elevated ? AirnodTheme.surfaceElevated : AirnodTheme.surface))
            .overlay(shape.stroke(Color.white.opacity(0.06), lineWidth: 1))
    }

    func airnodPillSurface(highlighted: Bool = false) -> some View {
        self
            .background(Capsule().fill(highlighted ? AirnodTheme.accent.opacity(0.22) : AirnodTheme.surfaceElevated))
            .overlay(
                Capsule()
                    .stroke(highlighted ? AirnodTheme.accent : AirnodTheme.ringOuter.opacity(0.9), lineWidth: highlighted ? 1.5 : 1)
            )
    }
}

struct AirnodOutlinePillButtonStyle: ButtonStyle {
    var horizontalPadding: CGFloat = 18
    var verticalPadding: CGFloat = 8

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .foregroundStyle(AirnodTheme.textPrimary)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(
                Capsule()
                    .fill(configuration.isPressed ? Color.white.opacity(0.08) : Color.clear)
            )
            .overlay(
                Capsule()
                    .stroke(AirnodTheme.ringMid.opacity(0.85), lineWidth: 1.2)
            )
            .contentShape(Capsule())
    }
}

struct AirnodPrimaryPillButtonStyle: ButtonStyle {
    var horizontalPadding: CGFloat = 20
    var verticalPadding: CGFloat = 8

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.semibold))
            .foregroundStyle(.white)
            .padding(.horizontal, horizontalPadding)
            .padding(.vertical, verticalPadding)
            .background(
                Capsule()
                    .fill(AirnodTheme.accent.opacity(configuration.isPressed ? 0.8 : 1.0))
            )
            .contentShape(Capsule())
    }
}

struct AirnodProgressTrack: View {
    var progress: Double

    var body: some View {
        let clamped = min(max(progress, 0), 1)
        GeometryReader { geo in
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(AirnodTheme.lavenderLight.opacity(0.32))
                Capsule()
                    .fill(AirnodTheme.accent)
                    .frame(width: clamped > 0 ? max(8, geo.size.width * clamped) : 0)
                    .animation(.easeOut(duration: 0.35), value: clamped)
            }
        }
        .frame(height: 5)
    }
}

// MARK: - Concentric Radar Backdrop

struct ConcentricRadarRings: View {
    var size: CGFloat

    var body: some View {
        ZStack {
            Circle()
                .fill(AirnodTheme.ringOuter)
                .frame(width: size, height: size)

            Circle()
                .fill(AirnodTheme.ringMid)
                .frame(width: size * 0.68, height: size * 0.68)

            Circle()
                .fill(AirnodTheme.ringInner)
                .frame(width: size * 0.42, height: size * 0.42)

            Circle()
                .fill(AirnodTheme.lavenderLight)
                .frame(width: size * 0.21, height: size * 0.21)
        }
    }
}

// MARK: - Vector AirPods Case Reveal Artwork (Clean, Zero-Bounce)

struct AirPodsCaseOpenArtwork: View {
    var lidOpenProgressOverride: Double? = nil
    var podsEmergenceOverride: Double? = nil

    @State private var caseRiseOffset: CGFloat = 68
    @State private var caseScale: CGFloat = 0.84
    @State private var caseOpacity: Double = 0
    @State private var lidOpenProgress: Double = 0
    @State private var podsEmergence: Double = 0
    @State private var ledGlowing: Bool = false

    private var activeLid: Double { lidOpenProgressOverride ?? lidOpenProgress }
    private var activePods: Double { podsEmergenceOverride ?? podsEmergence }
    private var isStaticPreview: Bool { lidOpenProgressOverride != nil || podsEmergenceOverride != nil }

    var body: some View {
        let lid = min(max(activeLid, 0), 1)
        let pods = min(max(activePods, 0), 1)

        // Geometry constants calibrated so lid stays strictly inside/above the case width
        let caseWidth: CGFloat = 138
        let bodyHeight: CGFloat = 68
        let seamY: CGFloat = 12

        return ZStack {
            ConcentricRadarRings(size: 310)

            ZStack {
                // 1. Rear Open Lid Dome (expands cleanly upward above seam)
                if lid > 0.01 {
                    let lidOpenHeight: CGFloat = 38 + CGFloat(lid) * 32
                    let lidWidth: CGFloat = caseWidth - CGFloat(lid) * 8
                    ZStack(alignment: .bottom) {
                        // Outer white/lavender open lid shell
                        UnevenRoundedRectangle(
                            topLeadingRadius: 34,
                            bottomLeadingRadius: 14,
                            bottomTrailingRadius: 14,
                            topTrailingRadius: 34,
                            style: .continuous
                        )
                        .fill(
                            LinearGradient(
                                colors: [Color.white, AirnodTheme.lavenderLight],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .frame(width: lidWidth, height: lidOpenHeight)
                        .overlay(
                            UnevenRoundedRectangle(
                                topLeadingRadius: 34,
                                bottomLeadingRadius: 14,
                                bottomTrailingRadius: 14,
                                topTrailingRadius: 34,
                                style: .continuous
                            )
                            .stroke(AirnodTheme.ringInner.opacity(0.75), lineWidth: 1)
                        )

                        // Inner contoured dark charging pocket inside the open lid
                        RoundedRectangle(cornerRadius: 24, style: .continuous)
                            .fill(
                                LinearGradient(
                                    colors: [AirnodTheme.bg, AirnodTheme.surface],
                                    startPoint: .top,
                                    endPoint: .bottom
                                )
                            )
                            .frame(width: lidWidth - 18, height: max(10, lidOpenHeight - 16))
                            .padding(.bottom, 4)
                            .opacity(min(lid * 1.4, 1))
                    }
                    .offset(y: seamY - lidOpenHeight * 0.5 + 4)
                }

                // 2. Closed Lid Overlay (smoothly retracts as lid swings open)
                if lid < 0.55 {
                    UnevenRoundedRectangle(
                        topLeadingRadius: 34,
                        bottomLeadingRadius: 4,
                        bottomTrailingRadius: 4,
                        topTrailingRadius: 34,
                        style: .continuous
                    )
                    .fill(
                        LinearGradient(
                            colors: [Color.white, AirnodTheme.lavenderLight],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: caseWidth, height: 38 * CGFloat(max(0.05, 1.0 - lid * 1.5)))
                    .overlay(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 34,
                            bottomLeadingRadius: 4,
                            bottomTrailingRadius: 4,
                            topTrailingRadius: 34,
                            style: .continuous
                        )
                        .stroke(AirnodTheme.ringInner.opacity(0.6), lineWidth: 1)
                    )
                    .offset(y: seamY - 19 * CGFloat(max(0.05, 1.0 - lid * 1.5)))
                    .opacity(max(0, 1.0 - lid * 2.0))
                }

                // 3. Emerging AirPods Pro (Native SF Symbol two-tone rendering)
                Image(systemName: "airpodspro")
                    .font(.system(size: 64, weight: .regular))
                    .symbolRenderingMode(.palette)
                    .foregroundStyle(Color.white, AirnodTheme.ringMid)
                    .shadow(color: Color.black.opacity(0.28), radius: 6, y: 3)
                    .scaleEffect(0.90 + CGFloat(pods) * 0.16)
                    .offset(y: seamY - 12 - CGFloat(pods) * 64)
                    .opacity(lid > 0.20 ? min((lid - 0.20) * 2.2, 1.0) : 0.0)

                // 4. Front Lower Case Body (sits in front of tucked stems)
                ZStack {
                    UnevenRoundedRectangle(
                        topLeadingRadius: 6,
                        bottomLeadingRadius: 36,
                        bottomTrailingRadius: 36,
                        topTrailingRadius: 6,
                        style: .continuous
                    )
                    .fill(
                        LinearGradient(
                            colors: [Color.white, AirnodTheme.lavenderLight],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: caseWidth, height: bodyHeight)
                    .overlay(
                        UnevenRoundedRectangle(
                            topLeadingRadius: 6,
                            bottomLeadingRadius: 36,
                            bottomTrailingRadius: 36,
                            topTrailingRadius: 6,
                            style: .continuous
                        )
                        .stroke(AirnodTheme.ringInner.opacity(0.75), lineWidth: 1)
                    )

                    // Top edge subtle lip notch
                    Capsule()
                        .fill(AirnodTheme.ringMid.opacity(0.45))
                        .frame(width: 34, height: 4.5)
                        .offset(y: -bodyHeight * 0.5 + 8)

                    // Minimalist status dot
                    Circle()
                        .fill((isStaticPreview ? lid > 0.3 : ledGlowing) ? AirnodTheme.accent : AirnodTheme.ringMid.opacity(0.45))
                        .frame(width: 6.5, height: 6.5)
                        .shadow(color: (isStaticPreview ? lid > 0.3 : ledGlowing) ? AirnodTheme.accent.opacity(0.85) : .clear, radius: 6)
                        .offset(y: -4)
                }
                .offset(y: seamY + bodyHeight * 0.5)
                .shadow(color: Color.black.opacity(0.28), radius: 14, y: 8)
            }
            .offset(y: isStaticPreview ? 12 : caseRiseOffset + 12)
            .scaleEffect(isStaticPreview ? 1.0 : caseScale)
            .opacity(isStaticPreview ? 1.0 : caseOpacity)
        }
        .frame(width: 330, height: 330)
        .onAppear {
            guard !isStaticPreview else { return }
            playRevealOnce()
        }
    }

    private func playRevealOnce() {
        caseRiseOffset = 68
        caseScale = 0.84
        caseOpacity = 0
        lidOpenProgress = 0
        podsEmergence = 0
        ledGlowing = false

        let smoothCurve = Animation.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.55)
        withAnimation(smoothCurve) {
            caseRiseOffset = 0
            caseScale = 1.0
            caseOpacity = 1.0
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) {
            withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.52)) {
                lidOpenProgress = 1.0
                ledGlowing = true
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.82) {
            withAnimation(.timingCurve(0.22, 1.0, 0.36, 1.0, duration: 0.58)) {
                podsEmergence = 1.0
            }
        }
    }
}

// MARK: - Concentric Spatial Head Orb (Shared Across Controls & Onboarding)

private struct BustShouldersShape: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let w = rect.width
        let h = rect.height
        let r = min(w * 0.16, h * 0.34)
        let k: CGFloat = 0.55228

        path.move(to: CGPoint(x: rect.minX + r, y: rect.maxY))
        path.addLine(to: CGPoint(x: rect.maxX - r, y: rect.maxY))
        path.addCurve(
            to: CGPoint(x: rect.maxX, y: rect.maxY - r),
            control1: CGPoint(x: rect.maxX - r * (1 - k), y: rect.maxY),
            control2: CGPoint(x: rect.maxX, y: rect.maxY - r * (1 - k))
        )
        let archH = rect.maxY - r - rect.minY
        path.addCurve(
            to: CGPoint(x: rect.midX, y: rect.minY),
            control1: CGPoint(x: rect.maxX, y: rect.minY + archH * (1 - k)),
            control2: CGPoint(x: rect.midX + (w * 0.5) * k, y: rect.minY)
        )
        path.addCurve(
            to: CGPoint(x: rect.minX, y: rect.maxY - r),
            control1: CGPoint(x: rect.midX - (w * 0.5) * k, y: rect.minY),
            control2: CGPoint(x: rect.minX, y: rect.minY + archH * (1 - k))
        )
        path.addCurve(
            to: CGPoint(x: rect.minX + r, y: rect.maxY),
            control1: CGPoint(x: rect.minX, y: rect.maxY - r * (1 - k)),
            control2: CGPoint(x: rect.minX + r * (1 - k), y: rect.maxY)
        )
        path.closeSubpath()
        return path
    }
}

struct ConcentricHeadOrb: View {
    var pitchDeg: Double
    var yawDeg: Double
    var rollDeg: Double
    var dwellProgress: Double = 0
    var activeDirection: GestureDirection?
    var orbDiameter: CGFloat = 176
    var liveSmoothing: Bool = false

    var body: some View {
        let pitchClamped = max(min(pitchDeg, 40), -40)
        let yawClamped = max(min(yawDeg, 50), -50)
        let rollClamped = max(min(rollDeg, 30), -30)
        let yawRad = yawClamped * .pi / 180.0
        let pitchRad = pitchClamped * .pi / 180.0

        ZStack {
            ConcentricRadarRings(size: orbDiameter)

            if dwellProgress > 0 {
                Circle()
                    .trim(from: 0, to: min(max(dwellProgress, 0), 1))
                    .stroke(Color.white, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: orbDiameter - 6, height: orbDiameter - 6)
                    .rotationEffect(.degrees(-90))
            }

            if let dir = activeDirection {
                Circle()
                    .trim(from: 0.0, to: 0.24)
                    .stroke(AirnodTheme.accent, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                    .frame(width: orbDiameter - 6, height: orbDiameter - 6)
                    .rotationEffect(.degrees(arcStartDegrees(for: dir)))
            }

            // Spatial tracking dot
            Circle()
                .fill(AirnodTheme.accent)
                .frame(width: 8, height: 8)
                .overlay(Circle().stroke(Color.white.opacity(0.85), lineWidth: 1.5))
                .offset(
                    x: -sin(yawRad) * (orbDiameter * 0.37),
                    y: -sin(pitchRad) * (orbDiameter * 0.37)
                )

            MinimalistHeadBustIcon(
                pitchDeg: pitchClamped,
                yawDeg: yawClamped,
                rollDeg: rollClamped
            )
            .scaleEffect(orbDiameter / 176.0)
        }
        .frame(width: orbDiameter, height: orbDiameter)
        .animation(liveSmoothing ? .interactiveSpring(response: 0.14, dampingFraction: 0.86) : nil, value: pitchClamped)
        .animation(liveSmoothing ? .interactiveSpring(response: 0.14, dampingFraction: 0.86) : nil, value: yawClamped)
        .animation(liveSmoothing ? .interactiveSpring(response: 0.14, dampingFraction: 0.86) : nil, value: rollClamped)
    }

    private func arcStartDegrees(for direction: GestureDirection) -> Double {
        switch direction {
        case .right: return -43
        case .downRight: return 2
        case .down: return 47
        case .downLeft: return 92
        case .left: return 137
        case .upLeft: return 182
        case .up: return 227
        case .upRight: return 272
        }
    }
}

struct MinimalistHeadBustIcon: View {
    var pitchDeg: Double
    var yawDeg: Double
    var rollDeg: Double

    var body: some View {
        let yawNorm = yawDeg / 50.0
        let pitchNorm = pitchDeg / 40.0
        let lightCenter = UnitPoint(
            x: 0.38 + yawNorm * 0.16,
            y: 0.28 + pitchNorm * 0.16
        )

        VStack(spacing: 5) {
            Circle()
                .fill(
                    RadialGradient(
                        colors: [Color.white, AirnodTheme.lavenderLight, AirnodTheme.ringInner],
                        center: lightCenter,
                        startRadius: 2,
                        endRadius: 34
                    )
                )
                .frame(width: 40, height: 40)
                .shadow(color: .black.opacity(0.24), radius: 5, y: 3)

            BustShouldersShape()
                .fill(
                    RadialGradient(
                        colors: [Color.white.opacity(0.95), AirnodTheme.lavenderLight, AirnodTheme.ringInner],
                        center: UnitPoint(x: 0.42 + yawNorm * 0.14, y: 0.20 + pitchNorm * 0.12),
                        startRadius: 3,
                        endRadius: 52
                    )
                )
                .frame(width: 72, height: 34)
                .shadow(color: .black.opacity(0.24), radius: 6, y: 3)
        }
        .rotation3DEffect(.degrees(pitchDeg), axis: (x: 1, y: 0, z: 0), perspective: 0.55)
        .rotation3DEffect(.degrees(-yawDeg), axis: (x: 0, y: 1, z: 0), perspective: 0.55)
        .rotationEffect(.degrees(-rollDeg))
    }
}

// MARK: - Reference-Style Live Speed Bars & Head HUD

struct LiveHeadOrbSection: View {
    @ObservedObject var telemetry: MotionTelemetry
    var showDwellProgress: Bool
    var lastTriggeredDirection: GestureDirection?
    var lastGestureText: String

    var body: some View {
        let pitchClamped = max(min(telemetry.centeredPitchDeg * 0.85, 40), -40)
        let yawClamped = max(min(telemetry.centeredYawDeg * 0.85, 50), -50)
        let rollClamped = max(min(telemetry.centeredRollDeg * 0.65, 30), -30)

        return VStack(spacing: 8) {
            ConcentricHeadOrb(
                pitchDeg: pitchClamped,
                yawDeg: yawClamped,
                rollDeg: rollClamped,
                dwellProgress: showDwellProgress ? telemetry.dwellProgress : 0,
                activeDirection: lastTriggeredDirection,
                orbDiameter: 162,
                liveSmoothing: true
            )

            Text(String(format: "P:%+.0f°  Y:%+.0f°", telemetry.centeredPitchDeg, telemetry.centeredYawDeg))
                .font(.system(size: 11, weight: .medium, design: .monospaced))
                .foregroundStyle(AirnodTheme.textSecondary)
        }
    }
}

struct LiveSpeedBarsSection: View {
    @ObservedObject var telemetry: MotionTelemetry
    var threshold: Double

    var body: some View {
        VStack(spacing: 12) {
            barRow(label: "Up / Down Speed", rate: abs(telemetry.pitchRate))
            barRow(label: "Left / Right Speed", rate: abs(telemetry.yawRate))
        }
    }

    private func barRow(label: String, rate: Double) -> some View {
        let maxScale = 6.0
        let normalizedRate = min(rate / maxScale, 1.0)
        let normalizedThreshold = min(threshold / maxScale, 1.0)
        let isTriggered = rate >= threshold

        return VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(label)
                    .foregroundStyle(AirnodTheme.textPrimary)
                Spacer()
                Text(String(format: "%.2f / %.1f rad/s", rate, threshold))
                    .monospacedDigit()
                    .foregroundStyle(isTriggered ? .white : AirnodTheme.textSecondary)
            }
            .font(.caption)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule()
                        .fill(AirnodTheme.lavenderLight.opacity(0.32))
                    Capsule()
                        .fill(isTriggered ? Color.white : AirnodTheme.accent)
                        .frame(width: max(6, geo.size.width * normalizedRate))
                    Capsule()
                        .fill(AirnodTheme.lavenderLight)
                        .frame(width: 2.5, height: 10)
                        .offset(x: geo.size.width * normalizedThreshold)
                }
            }
            .frame(height: 6)
        }
    }
}
