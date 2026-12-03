import AppKit
import AirnodCore
import SwiftUI

enum OnboardingStep: Int, CaseIterable, Identifiable {
    case welcome = 0
    case gestures = 1
    case permissions = 2
    case testTracker = 3

    var id: Int { rawValue }
}

struct OnboardingView: View {
    @ObservedObject var state: AppState
    @State private var currentStep: OnboardingStep = .welcome

    // Slide 2 interactive demo state
    @State private var demoDirection: GestureDirection = .up
    @State private var demoTriggerPulse: Int = 0

    var body: some View {
        ZStack {
            AirnodTheme.bg
                .ignoresSafeArea()

            VStack(spacing: 0) {
                ZStack {
                    switch currentStep {
                    case .welcome:
                        welcomeSlide
                            .id(OnboardingStep.welcome)
                            .transition(.opacity)
                    case .gestures:
                        gesturesDemoSlide
                            .id(OnboardingStep.gestures)
                            .transition(.opacity)
                    case .permissions:
                        permissionsSlide
                            .id(OnboardingStep.permissions)
                            .transition(.opacity)
                    case .testTracker:
                        trackerTestSlide
                            .id(OnboardingStep.testTracker)
                            .transition(.opacity)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .clipped()
                .padding(.horizontal, 52)
                .padding(.top, 44)
                .padding(.bottom, 16)
                .animation(.easeInOut(duration: 0.24), value: currentStep)

                bottomBar
                    .padding(.horizontal, 40)
                    .padding(.bottom, 28)
                    .padding(.top, 12)
            }
        }
        .frame(minWidth: 880, minHeight: 700)
        .preferredColorScheme(.dark)
        .tint(AirnodTheme.accent)
        .onAppear {
            updateTrackerTestState()
        }
        .onChange(of: currentStep) { _, _ in
            updateTrackerTestState()
        }
        .onDisappear {
            state.isTestingOnboardingTracker = false
        }
    }

    private func updateTrackerTestState() {
        state.isTestingOnboardingTracker = (currentStep == .testTracker)
        if currentStep == .testTracker {
            state.refreshMotionStatus()
        }
    }

    private func goTo(_ step: OnboardingStep) {
        guard step != currentStep else { return }
        withAnimation(.easeInOut(duration: 0.24)) {
            currentStep = step
        }
    }

    private func completeOnboarding() {
        state.isTestingOnboardingTracker = false
        state.onCompleteOnboarding?()
    }

    // MARK: - Slide 1: AirNod Welcome (Title + Description Only)

    private var welcomeSlide: some View {
        HStack(spacing: 52) {
            AirPodsCaseOpenArtwork()
                .frame(width: 330, height: 330)

            VStack(alignment: .leading, spacing: 14) {
                Text("AirNod")
                    .font(.system(size: 38, weight: .semibold))
                    .foregroundStyle(AirnodTheme.textPrimary)

                Text("Control your Mac hands-free with subtle AirPods head movements. Map quick nods to shortcuts, media, or cursor control.")
                    .font(.body)
                    .lineSpacing(4)
                    .foregroundStyle(AirnodTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: 360, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: - Slide 2: Head Motions & Task Assignment

    private var gesturesDemoSlide: some View {
        HStack(spacing: 48) {
            AnimatedHeadGestureShowcase(
                activeDirection: $demoDirection,
                triggerPulse: $demoTriggerPulse,
                assignedActionText: (state.bindings[demoDirection] ?? DirectionBinding(from: .none)).shortLabel
            )
            .frame(width: 310)

            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Move your head.\nAssign any task.")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(AirnodTheme.textPrimary)

                    Text("Select a direction to preview its motion or assign an action.")
                        .font(.subheadline)
                        .foregroundStyle(AirnodTheme.textSecondary)
                }

                HStack(spacing: 8) {
                    presetPill(title: "Spaces", actions: [
                        .up: .system(.missionControl),
                        .right: .system(.nextSpace),
                        .down: .media(.playPause),
                        .left: .system(.prevSpace)
                    ])
                    presetPill(title: "Media", actions: [
                        .up: .media(.volumeUp),
                        .right: .media(.nextTrack),
                        .down: .media(.volumeDown),
                        .left: .media(.prevTrack)
                    ])
                    presetPill(title: "Browser", actions: [
                        .up: .system(.scrollUp),
                        .right: .system(.browserForward),
                        .down: .system(.scrollDown),
                        .left: .system(.browserBack)
                    ])
                }

                VStack(spacing: 9) {
                    ForEach([GestureDirection.up, .right, .down, .left], id: \.self) { dir in
                        demoBindingRow(direction: dir)
                    }
                }
            }
            .frame(maxWidth: 380, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func presetPill(title: String, actions: [GestureDirection: ActionSpec]) -> some View {
        Button(title) {
            for (dir, spec) in actions {
                state.bindings[dir] = DirectionBinding(from: spec)
            }
            state.applyChanges()
            demoTriggerPulse += 1
        }
        .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 14, verticalPadding: 6))
    }

    private func demoBindingRow(direction: GestureDirection) -> some View {
        let binding = state.bindings[direction] ?? DirectionBinding(from: .none)
        let isSelected = demoDirection == direction

        return HStack(spacing: 12) {
            Button {
                demoDirection = direction
                demoTriggerPulse += 1
            } label: {
                HStack(spacing: 10) {
                    Text(direction.symbol)
                        .font(.subheadline.bold())
                        .frame(width: 28, height: 28)
                        .background(Circle().fill(isSelected ? AirnodTheme.accent : AirnodTheme.ringOuter))
                        .foregroundStyle(.white)

                    Text(direction.displayName)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(AirnodTheme.textPrimary)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Spacer()

            Menu {
                Section("Desktop & Spaces") {
                    ForEach([SystemCommand.missionControl, .nextSpace, .prevSpace, .showDesktop, .appExpose, .switchApp], id: \.self) { cmd in
                        Button(cmd.displayName) {
                            assignDemoAction(direction: direction, spec: .system(cmd))
                        }
                    }
                }
                Section("Media & Audio") {
                    ForEach(MediaCommand.allCases, id: \.self) { cmd in
                        Button(cmd.rawValue.replacingOccurrences(of: "-", with: " ").capitalized) {
                            assignDemoAction(direction: direction, spec: .media(cmd))
                        }
                    }
                }
                Section("Browser & System") {
                    ForEach([SystemCommand.scrollUp, .scrollDown, .browserBack, .browserForward, .spotlight, .screenshot], id: \.self) { cmd in
                        Button(cmd.displayName) {
                            assignDemoAction(direction: direction, spec: .system(cmd))
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(binding.shortLabel)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AirnodTheme.lavenderLight)
                        .lineLimit(1)
                    Image(systemName: "chevron.down")
                        .font(.caption2)
                        .foregroundStyle(AirnodTheme.textSecondary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(Capsule().fill(AirnodTheme.bg))
                .overlay(Capsule().stroke(AirnodTheme.ringOuter, lineWidth: 1))
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(isSelected ? AirnodTheme.surfaceElevated : AirnodTheme.surface)
        )
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isSelected ? AirnodTheme.accent.opacity(0.85) : Color.clear, lineWidth: 1.2)
        )
    }

    private func assignDemoAction(direction: GestureDirection, spec: ActionSpec) {
        demoDirection = direction
        state.bindings[direction] = DirectionBinding(from: spec)
        state.applyChanges()
        demoTriggerPulse += 1
    }

    // MARK: - Slide 3: Permissions Setup (Uncrowded, White Checkmarks)

    private var permissionsSlide: some View {
        let motionReady = state.motionAuthorization == .authorized
        let readyCount = [state.accessibilityGranted, motionReady].filter { $0 }.count

        return HStack(spacing: 48) {
            VStack(spacing: 22) {
                ZStack {
                    ConcentricRadarRings(size: 250)

                    ZStack {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(Color.white)
                            .frame(width: 72, height: 82)
                            .shadow(color: .black.opacity(0.22), radius: 10, y: 5)

                        Image(systemName: readyCount == 2 ? "checkmark" : "gearshape.fill")
                            .font(.system(size: 32, weight: .semibold))
                            .foregroundStyle(AirnodTheme.accent)
                    }
                }

                VStack(spacing: 6) {
                    AirnodProgressTrack(progress: Double(readyCount) / 2.0)
                        .frame(width: 210)
                    Text("\(readyCount) of 2 ready")
                        .font(.caption)
                        .foregroundStyle(AirnodTheme.textSecondary)
                }
            }
            .frame(width: 280)

            VStack(alignment: .leading, spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("System Settings")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(AirnodTheme.textPrimary)
                    Text("Grant access in Settings so AirNod can track motion and trigger actions.")
                        .font(.subheadline)
                        .foregroundStyle(AirnodTheme.textSecondary)
                }

                permissionRow(
                    title: "Accessibility",
                    subtitle: "Privacy & Security → Accessibility",
                    isReady: state.accessibilityGranted,
                    actionTitle: "Allow",
                    onAction: {
                        let granted = ActionExecutor.isAccessibilityGranted(prompt: true)
                        state.accessibilityGranted = granted
                        if !granted, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                            NSWorkspace.shared.open(url)
                        }
                    }
                )

                permissionRow(
                    title: "Motion & Fitness",
                    subtitle: "Privacy & Security → Motion & Fitness",
                    isReady: motionReady,
                    actionTitle: "Allow",
                    onAction: {
                        state.onRequestMotionAccess?()
                    }
                )
            }
            .frame(maxWidth: 390, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func permissionRow(
        title: String,
        subtitle: String,
        isReady: Bool,
        actionTitle: String,
        onAction: @escaping () -> Void
    ) -> some View {
        HStack(spacing: 14) {
            Image(systemName: isReady ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 18, weight: .medium))
                .foregroundStyle(isReady ? Color.white : AirnodTheme.ringMid)

            VStack(alignment: .leading, spacing: 3) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(AirnodTheme.textPrimary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(AirnodTheme.textSecondary)
            }

            Spacer()

            if !isReady {
                Button(actionTitle, action: onAction)
                    .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 14, verticalPadding: 5))
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .airnodCard(cornerRadius: 16)
    }

    // MARK: - Slide 4: Live Head Tracker Test (Minimal & Uncrowded)

    private var trackerTestSlide: some View {
        let testDirections: [GestureDirection] = [.up, .down, .left, .right]
        let completedCount = testDirections.filter { state.onboardingDetectedDirections.contains($0) }.count

        return HStack(spacing: 48) {
            VStack(spacing: 18) {
                LiveHeadOrbSection(
                    telemetry: state.telemetry,
                    showDwellProgress: false,
                    lastTriggeredDirection: state.lastOnboardingGesture,
                    lastGestureText: state.lastOnboardingGesture?.displayName ?? "None"
                )

                LiveSpeedBarsSection(
                    telemetry: state.telemetry,
                    threshold: state.thresholdRadPerSec
                )
                .frame(width: 260)

                Button("Center Pose") {
                    if let recenter = state.onRecenterCoordinates {
                        recenter()
                    } else {
                        state.telemetry.recenterPose()
                    }
                }
                .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 16, verticalPadding: 6))
            }
            .frame(width: 290)

            VStack(alignment: .leading, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Test head tracker")
                        .font(.system(size: 28, weight: .semibold))
                        .foregroundStyle(AirnodTheme.textPrimary)

                    Text(state.isAirPodsConnected ? "AirPods connected — flick in any direction." : "Put on your AirPods to test live.")
                        .font(.subheadline)
                        .foregroundStyle(AirnodTheme.textSecondary)

                    if !state.isTracking {
                        HStack(spacing: 10) {
                            Text("Tracker paused or Motion permission needed.")
                                .font(.caption)
                                .foregroundStyle(.orange)
                            Button("Start Tracker") {
                                state.onRequestMotionAccess?()
                            }
                            .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 12, verticalPadding: 4))
                        }
                    }
                }

                LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                    ForEach(testDirections, id: \.self) { dir in
                        let hit = state.onboardingDetectedDirections.contains(dir)
                        let isLatest = state.lastOnboardingGesture == dir

                        HStack(spacing: 10) {
                            Text(dir.symbol)
                                .font(.headline)
                                .frame(width: 28, height: 28)
                                .background(Circle().fill(hit ? AirnodTheme.accent : AirnodTheme.ringOuter))
                                .foregroundStyle(.white)

                            Text(dir.displayName)
                                .font(.subheadline.weight(.medium))
                                .foregroundStyle(AirnodTheme.textPrimary)

                            Spacer()

                            Image(systemName: hit ? "checkmark.circle.fill" : "circle")
                                .foregroundStyle(hit ? Color.white : AirnodTheme.ringMid)
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 14)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(hit ? AirnodTheme.surfaceElevated : AirnodTheme.surface)
                        )
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .stroke(isLatest ? AirnodTheme.accent : Color.clear, lineWidth: 1.5)
                        )
                    }
                }

                HStack(spacing: 8) {
                    sensitivityChip(label: "Subtle", value: 1.8)
                    sensitivityChip(label: "Balanced", value: 2.6)
                    sensitivityChip(label: "Firm", value: 3.5)
                }

                VStack(alignment: .leading, spacing: 6) {
                    AirnodProgressTrack(progress: Double(completedCount) / 4.0)
                    HStack {
                        Text(state.lastOnboardingGesture.map { "Detected \($0.symbol) \($0.displayName)" } ?? "Waiting for flick")
                            .font(.caption)
                            .foregroundStyle(AirnodTheme.textSecondary)
                        Spacer()
                        Text("\(completedCount) / 4")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(AirnodTheme.lavenderLight)
                    }
                }
            }
            .frame(maxWidth: 380, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func sensitivityChip(label: String, value: Double) -> some View {
        let selected = abs(state.thresholdRadPerSec - value) < 0.08
        return Button(label) {
            state.thresholdRadPerSec = value
            state.applyChanges()
        }
        .buttonStyle(.plain)
        .font(.caption.weight(.medium))
        .foregroundStyle(selected ? .white : AirnodTheme.textSecondary)
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
        .background(Capsule().fill(selected ? AirnodTheme.accent : AirnodTheme.surface))
    }

    // MARK: - Bottom Bar (Back + Skip on Bottom Left, Dots Center, Next/Start Right)

    private var bottomBar: some View {
        HStack {
            HStack(spacing: 10) {
                if currentStep != .welcome {
                    Button("Back") {
                        if let prev = OnboardingStep(rawValue: currentStep.rawValue - 1) {
                            goTo(prev)
                        }
                    }
                    .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 18, verticalPadding: 7))
                }

                Button("Skip") {
                    completeOnboarding()
                }
                .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 18, verticalPadding: 7))
            }

            Spacer()

            HStack(spacing: 8) {
                ForEach(OnboardingStep.allCases) { step in
                    Circle()
                        .fill(step == currentStep ? AirnodTheme.accent : AirnodTheme.ringOuter)
                        .frame(width: step == currentStep ? 8 : 6, height: step == currentStep ? 8 : 6)
                }
            }

            Spacer()

            if let next = OnboardingStep(rawValue: currentStep.rawValue + 1) {
                Button("Next") {
                    goTo(next)
                }
                .buttonStyle(AirnodPrimaryPillButtonStyle(horizontalPadding: 22, verticalPadding: 7))
            } else {
                Button("Get Started") {
                    completeOnboarding()
                }
                .buttonStyle(AirnodPrimaryPillButtonStyle(horizontalPadding: 22, verticalPadding: 7))
            }
        }
    }
}

// MARK: - Slide 2 Smooth Head Motion Showcase (No Ear Pods, No Trigger Button)

private struct AnimatedHeadGestureShowcase: View {
    @Binding var activeDirection: GestureDirection
    @Binding var triggerPulse: Int
    var assignedActionText: String

    @State private var pitchDeg: Double = 0
    @State private var yawDeg: Double = 0
    @State private var showArc: Bool = false
    @State private var animGeneration: Int = 0

    private let sequence: [GestureDirection] = [.up, .right, .down, .left]

    var body: some View {
        VStack(spacing: 18) {
            ConcentricHeadOrb(
                pitchDeg: pitchDeg,
                yawDeg: yawDeg,
                rollDeg: 0,
                dwellProgress: 0,
                activeDirection: showArc ? activeDirection : nil,
                orbDiameter: 250,
                liveSmoothing: false
            )

            VStack(spacing: 4) {
                Text("\(activeDirection.symbol) \(activeDirection.displayName)")
                    .font(.headline)
                    .foregroundStyle(AirnodTheme.textPrimary)
                Text(assignedActionText)
                    .font(.subheadline)
                    .foregroundStyle(AirnodTheme.lavenderLight)
            }
        }
        .onAppear {
            triggerFlick(for: activeDirection)
        }
        .onChange(of: triggerPulse) { _, _ in
            triggerFlick(for: activeDirection)
        }
        .task {
            var idx = sequence.firstIndex(of: activeDirection) ?? 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(2.4))
                guard !Task.isCancelled else { break }
                idx = (idx + 1) % sequence.count
                let nextDir = sequence[idx]
                activeDirection = nextDir
                triggerFlick(for: nextDir)
            }
        }
    }

    private func triggerFlick(for direction: GestureDirection) {
        animGeneration += 1
        let gen = animGeneration

        let targetPitch: Double
        let targetYaw: Double
        switch direction {
        case .up: (targetPitch, targetYaw) = (28, 0)
        case .down: (targetPitch, targetYaw) = (-28, 0)
        case .left: (targetPitch, targetYaw) = (0, 36)
        case .right: (targetPitch, targetYaw) = (0, -36)
        case .upRight: (targetPitch, targetYaw) = (22, -26)
        case .upLeft: (targetPitch, targetYaw) = (22, 26)
        case .downRight: (targetPitch, targetYaw) = (-22, -26)
        case .downLeft: (targetPitch, targetYaw) = (-22, 26)
        }

        withAnimation(.timingCurve(0.25, 0.1, 0.25, 1.0, duration: 0.36)) {
            pitchDeg = targetPitch
            yawDeg = targetYaw
            showArc = true
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.62) {
            guard animGeneration == gen else { return }
            withAnimation(.timingCurve(0.25, 0.1, 0.25, 1.0, duration: 0.56)) {
                pitchDeg = 0
                yawDeg = 0
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 1.05) {
            guard animGeneration == gen else { return }
            withAnimation(.easeOut(duration: 0.28)) {
                showArc = false
            }
        }
    }
}
