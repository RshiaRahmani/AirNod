import AppKit
import AirnodCore
import SwiftUI

enum SidebarSection: String, CaseIterable, Identifiable {
    case controls = "Controls"
    case preferences = "Preferences"
    case info = "Info"

    var id: String { rawValue }

    var iconName: String {
        switch self {
        case .controls: return "airpodspro"
        case .preferences: return "gearshape.fill"
        case .info: return "info.circle.fill"
        }
    }

    var subtitle: String {
        switch self {
        case .controls: return "Head Tracking & Actions"
        case .preferences: return "App & Startup"
        case .info: return "About & Updates"
        }
    }
}

enum ControlMode: String, CaseIterable, Identifiable {
    case gestures = "Gestures"
    case mouse = "Head Mouse"

    var id: String { rawValue }
}

enum ActionKind: String, CaseIterable, Identifiable {
    case system = "Desktop & System"
    case media = "Media & Audio"
    case key = "Keyboard Shortcut"
    case shortcut = "Apple Shortcut"
    case shell = "Shell Command"
    case none = "Disabled"

    var id: String { rawValue }
}

struct DirectionBinding: Equatable {
    var kind: ActionKind
    var systemCommand: SystemCommand
    var mediaCommand: MediaCommand
    var value: String

    init(from spec: ActionSpec) {
        switch spec {
        case .system(let cmd):
            self.kind = .system
            self.systemCommand = cmd
            self.mediaCommand = .playPause
            self.value = ""
        case .media(let cmd):
            self.kind = .media
            self.systemCommand = .nextSpace
            self.mediaCommand = cmd
            self.value = ""
        case .key(let combo):
            self.kind = .key
            self.systemCommand = .nextSpace
            self.mediaCommand = .playPause
            self.value = combo
        case .shortcut(let name):
            self.kind = .shortcut
            self.systemCommand = .nextSpace
            self.mediaCommand = .playPause
            self.value = name
        case .shell(let cmd):
            self.kind = .shell
            self.systemCommand = .nextSpace
            self.mediaCommand = .playPause
            self.value = cmd
        case .none:
            self.kind = .none
            self.systemCommand = .nextSpace
            self.mediaCommand = .playPause
            self.value = ""
        }
    }

    func toActionSpec() -> ActionSpec {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        switch kind {
        case .system:
            return .system(systemCommand)
        case .media:
            return .media(mediaCommand)
        case .key:
            return trimmed.isEmpty ? .none : .key(trimmed)
        case .shortcut:
            return trimmed.isEmpty ? .none : .shortcut(trimmed)
        case .shell:
            return trimmed.isEmpty ? .none : .shell(trimmed)
        case .none:
            return .none
        }
    }

    var shortLabel: String {
        switch kind {
        case .system: return systemCommand.displayName
        case .media: return mediaCommand.rawValue.replacingOccurrences(of: "-", with: " ").capitalized
        case .key: return value.isEmpty ? "Key..." : value.uppercased()
        case .shortcut: return value.isEmpty ? "Shortcut..." : value
        case .shell: return value.isEmpty ? "Shell..." : value
        case .none: return "Disabled"
        }
    }
}

@MainActor
final class MotionTelemetry: ObservableObject {
    @Published var pitchDeg: Double = 0
    @Published var rollDeg: Double = 0
    @Published var yawDeg: Double = 0
    @Published var pitchRate: Double = 0
    @Published var yawRate: Double = 0
    @Published var dwellProgress: Double = 0

    var pitchOffsetDeg: Double = 0
    var rollOffsetDeg: Double = 0
    var yawOffsetDeg: Double = 0
    var hasAutoCentered: Bool = false
    var invertPitch: Bool = false
    var invertYaw: Bool = false

    var centeredPitchDeg: Double {
        let delta = normalizeAngle(pitchDeg - pitchOffsetDeg)
        return invertPitch ? -delta : delta
    }
    var centeredRollDeg: Double {
        normalizeAngle(rollDeg - rollOffsetDeg)
    }
    var centeredYawDeg: Double {
        let delta = normalizeAngle(yawDeg - yawOffsetDeg)
        return invertYaw ? -delta : delta
    }

    func recenterPose() {
        pitchOffsetDeg = pitchDeg
        rollOffsetDeg = rollDeg
        yawOffsetDeg = yawDeg
        hasAutoCentered = true
    }

    private func normalizeAngle(_ deg: Double) -> Double {
        var angle = deg.truncatingRemainder(dividingBy: 360.0)
        if angle > 180 { angle -= 360 }
        if angle < -180 { angle += 360 }
        return angle
    }
}

@MainActor
final class AppState: ObservableObject {
    let telemetry = MotionTelemetry()

    @Published var isTracking: Bool = false
    @Published var isAirPodsConnected: Bool = false
    @Published var accessibilityGranted: Bool = ActionExecutor.isAccessibilityGranted(prompt: false)

    @Published var controlMode: ControlMode = .gestures
    @Published var lastGestureText: String = "None yet"
    @Published var lastTriggeredDirection: GestureDirection?
    @Published var statusBanner: String?

    // Gesture Settings
    @Published var thresholdRadPerSec: Double = 2.6
    @Published var cooldownSeconds: Double = 0.75
    @Published var invertPitch: Bool = false
    @Published var invertYaw: Bool = false
    @Published var advancedMode: Bool = false

    // Head Mouse Settings
    @Published var mouseSensitivity: Double = 18.0
    @Published var mouseDeadzone: Double = 0.14
    @Published var dwellClickEnabled: Bool = true
    @Published var dwellSeconds: Double = 0.85
    @Published var tiltClickEnabled: Bool = true

    // App & Startup Preferences
    @Published var showInDock: Bool = false
    @Published var showInMenuBar: Bool = true
    @Published var launchAtLogin: Bool = false
    @Published var openWindowOnLaunch: Bool = true
    @Published var keepRunningWhenClosed: Bool = true
    @Published var soundFeedback: Bool = false
    @Published var hasCompletedOnboarding: Bool = false

    // Onboarding & Live Permissions State
    @Published var showOnboarding: Bool = false
    @Published var isTestingOnboardingTracker: Bool = false {
        didSet { onTestingOnboardingChanged?(isTestingOnboardingTracker) }
    }
    @Published var onboardingDetectedDirections: Set<GestureDirection> = []
    @Published var lastOnboardingGesture: GestureDirection?
    @Published var motionAuthorization: MotionAuthorizationState = HeadMotionTracker.currentStatus().authorizationState
    @Published var motionAvailable: Bool = HeadMotionTracker.currentStatus().isAvailable

    @Published var bindings: [GestureDirection: DirectionBinding] = [
        .up: DirectionBinding(from: .system(.missionControl)),
        .upRight: DirectionBinding(from: .none),
        .right: DirectionBinding(from: .system(.nextSpace)),
        .downRight: DirectionBinding(from: .none),
        .down: DirectionBinding(from: .media(.playPause)),
        .downLeft: DirectionBinding(from: .none),
        .left: DirectionBinding(from: .system(.prevSpace)),
        .upLeft: DirectionBinding(from: .none)
    ]

    var activeDirections: [GestureDirection] {
        advancedMode ? GestureDirection.allCases : GestureDirection.cardinalDirections
    }

    var onApplyConfig: ((AppConfig) -> Void)?
    var onToggleTracking: (() -> Void)?
    var onTestDirection: ((GestureDirection) -> Void)?
    var onSetLaunchAtLogin: ((Bool) -> Void)?
    var onInstallCLI: (() -> Void)?
    var onOpenConfigFile: (() -> Void)?
    var onRecenterCoordinates: (() -> Void)?
    var onRequestMotionAccess: (() -> Void)?
    var onCompleteOnboarding: (() -> Void)?
    var onOpenOnboardingGuide: (() -> Void)?
    var onTestingOnboardingChanged: ((Bool) -> Void)?

    func refreshMotionStatus() {
        let motion = HeadMotionTracker.currentStatus()
        motionAuthorization = motion.authorizationState
        motionAvailable = motion.isAvailable
    }

    func openSpatialAudioSettings() {
        if let soundURL = URL(string: "x-apple.systempreferences:com.apple.Sound-Settings.extension") {
            NSWorkspace.shared.open(soundURL)
        } else if let btURL = URL(string: "x-apple.systempreferences:com.apple.BluetoothSettings") {
            NSWorkspace.shared.open(btURL)
        }
        statusBanner = "Opened macOS Sound Settings — enable Spatial Audio for your AirPods there (no public macOS API toggles it directly)."
    }

    func load(from config: AppConfig) {
        thresholdRadPerSec = config.detector.thresholdRadPerSec
        cooldownSeconds = config.detector.cooldownSeconds
        invertPitch = config.detector.invertPitch
        invertYaw = config.detector.invertYaw
        telemetry.invertPitch = invertPitch
        telemetry.invertYaw = invertYaw
        advancedMode = config.detector.advancedMode

        controlMode = config.mouse.enabled ? .mouse : .gestures
        mouseSensitivity = config.mouse.sensitivity
        mouseDeadzone = config.mouse.deadzoneRadPerSec
        dwellClickEnabled = config.mouse.dwellClickEnabled
        dwellSeconds = config.mouse.dwellSeconds
        tiltClickEnabled = config.mouse.tiltClickEnabled

        showInDock = config.preferences.showInDock
        showInMenuBar = config.preferences.showInMenuBar
        openWindowOnLaunch = config.preferences.openWindowOnLaunch
        keepRunningWhenClosed = config.preferences.keepRunningWhenClosed
        soundFeedback = config.preferences.soundFeedback
        hasCompletedOnboarding = config.preferences.hasCompletedOnboarding

        for dir in GestureDirection.allCases {
            bindings[dir] = DirectionBinding(from: config.action(for: dir))
        }
    }

    func buildConfig() -> AppConfig {
        var actions: [String: ActionSpec] = [:]
        for dir in GestureDirection.allCases {
            actions[dir.rawValue] = (bindings[dir] ?? DirectionBinding(from: .none)).toActionSpec()
        }
        let detector = GestureDetectorConfig(
            thresholdRadPerSec: thresholdRadPerSec,
            cooldownSeconds: cooldownSeconds,
            invertPitch: invertPitch,
            invertYaw: invertYaw,
            advancedMode: advancedMode
        )
        let mouse = HeadMouseConfig(
            enabled: controlMode == .mouse,
            sensitivity: mouseSensitivity,
            deadzoneRadPerSec: mouseDeadzone,
            dwellClickEnabled: dwellClickEnabled,
            dwellSeconds: dwellSeconds,
            tiltClickEnabled: tiltClickEnabled
        )
        let prefs = AppPreferences(
            showInDock: showInDock,
            showInMenuBar: showInMenuBar,
            openWindowOnLaunch: openWindowOnLaunch,
            keepRunningWhenClosed: keepRunningWhenClosed,
            soundFeedback: soundFeedback,
            hasCompletedOnboarding: hasCompletedOnboarding
        )
        return AppConfig(detector: detector, actions: actions, mouse: mouse, preferences: prefs)
    }

    func applyChanges() {
        telemetry.invertPitch = invertPitch
        telemetry.invertYaw = invertYaw
        let updated = buildConfig()
        onApplyConfig?(updated)
        accessibilityGranted = ActionExecutor.isAccessibilityGranted(prompt: false)
    }

    @Published var selectedSection: SidebarSection = .controls
    @Published var isCheckingUpdates: Bool = false
    @Published var updateStatusText: String?
    @Published var updateDownloadURL: URL?

    var appVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0.0"
    }

    var buildNumber: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "1"
    }

    let creatorName = "Arshia Rahmanin"
    let githubRepoURL = URL(string: "https://github.com/RshiaRahmani/AirNod")!

    func checkForUpdates() async {
        isCheckingUpdates = true
        updateDownloadURL = nil
        updateStatusText = "Checking GitHub releases..."
        defer { isCheckingUpdates = false }

        guard let apiURL = URL(string: "https://api.github.com/repos/RshiaRahmani/AirNod/releases/latest") else {
            updateStatusText = "Invalid update URL."
            return
        }

        var request = URLRequest(url: apiURL)
        request.timeoutInterval = 10
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse else {
                updateStatusText = "Unexpected server response."
                return
            }

            if http.statusCode == 404 {
                updateStatusText = "No releases published yet — running v\(appVersion) (Build \(buildNumber))."
                return
            }

            guard (200...299).contains(http.statusCode) else {
                updateStatusText = "Update check returned HTTP \(http.statusCode)."
                return
            }

            struct GitHubRelease: Decodable {
                let tag_name: String
                let html_url: String
            }

            let release = try JSONDecoder().decode(GitHubRelease.self, from: data)
            let latestClean = release.tag_name.trimmingCharacters(in: CharacterSet(charactersIn: "vV"))

            if Self.isVersion(latestClean, newerThan: appVersion) {
                updateStatusText = "Update available: v\(latestClean) (installed: v\(appVersion))."
                updateDownloadURL = URL(string: release.html_url)
            } else {
                updateStatusText = "You're up to date — v\(appVersion) (Build \(buildNumber))."
            }
        } catch {
            updateStatusText = "Update check failed: \(error.localizedDescription)"
        }
    }

    private static func isVersion(_ candidate: String, newerThan current: String) -> Bool {
        let lhs = candidate.split(separator: ".").compactMap { Int($0) }
        let rhs = current.split(separator: ".").compactMap { Int($0) }
        let count = max(lhs.count, rhs.count)
        for i in 0..<count {
            let a = i < lhs.count ? lhs[i] : 0
            let b = i < rhs.count ? rhs[i] : 0
            if a != b { return a > b }
        }
        return false
    }

    func resetDefaults() {
        load(from: AppConfig())
        applyChanges()
    }
}

struct SettingsView: View {
    @ObservedObject var state: AppState
    @State private var recordingDirection: GestureDirection?
    @State private var keyMonitor: Any?
    @State private var showWhatsNew = false

    var body: some View {
        Group {
            if state.showOnboarding {
                OnboardingView(state: state)
                    .transition(.opacity.combined(with: .scale(scale: 0.985)))
            } else {
                HStack(spacing: 0) {
                    sidebar
                    Divider()
                        .overlay(Color.white.opacity(0.08))
                    detailContent
                }
                .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.25), value: state.showOnboarding)
        .frame(minWidth: 880, minHeight: 700)
        .preferredColorScheme(.dark)
        .tint(AirnodTheme.accent)
        .onDisappear {
            stopRecordingShortcut()
        }
        .sheet(isPresented: $showWhatsNew) {
            WhatsNewSheet(
                appVersion: state.appVersion,
                buildNumber: state.buildNumber,
                repoURL: state.githubRepoURL
            )
        }
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(spacing: 6) {
                ForEach(SidebarSection.allCases) { section in
                    let isSelected = state.selectedSection == section
                    Button {
                        state.selectedSection = section
                    } label: {
                        HStack(spacing: 10) {
                            Image(systemName: section.iconName)
                                .font(.system(size: 14, weight: .semibold))
                                .frame(width: 20)
                                .foregroundStyle(isSelected ? .white : AirnodTheme.textSecondary)
                            VStack(alignment: .leading, spacing: 1) {
                                Text(section.rawValue)
                                    .font(.subheadline.weight(isSelected ? .semibold : .regular))
                                    .foregroundStyle(isSelected ? .white : AirnodTheme.textPrimary)
                                Text(section.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(isSelected ? Color.white.opacity(0.78) : AirnodTheme.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer()
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(isSelected ? AirnodTheme.accent : Color.clear)
                        )
                        .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .focusEffectDisabled()
                    .focusable(false)
                }
            }
            .padding(.top, 6)

            Spacer()

            Button {
                showWhatsNew = true
            } label: {
                HStack(spacing: 8) {
                    Image(systemName: "sparkles")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(AirnodTheme.lavenderLight)
                    Text("What's New")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(AirnodTheme.textPrimary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(AirnodTheme.textSecondary)
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 8)
                .frame(maxWidth: .infinity, alignment: .leading)
                .airnodCard(cornerRadius: 10)
                .contentShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
            .focusEffectDisabled()
            .focusable(false)

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(state.isAirPodsConnected ? Color.white : AirnodTheme.ringMid)
                        .frame(width: 8, height: 8)
                    Text(state.isAirPodsConnected ? "AirPods Connected" : "Waiting for AirPods")
                        .font(.caption)
                        .foregroundStyle(AirnodTheme.textPrimary)
                }
                Text(state.isTracking ? "Tracking Active" : "Tracking Paused")
                    .font(.caption2)
                    .foregroundStyle(AirnodTheme.textSecondary)
            }
            .padding(10)
            .frame(maxWidth: .infinity, alignment: .leading)
            .airnodCard(cornerRadius: 12)
        }
        .padding(12)
        .frame(width: 220)
        .frame(maxHeight: .infinity)
        .background(AirnodTheme.sidebarBg)
    }

    private var detailContent: some View {
        ZStack {
            AirnodTheme.bg
                .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
                    switch state.selectedSection {
                    case .controls:
                        topBar
                        spatialHeadHeader
                        if !state.accessibilityGranted {
                            accessibilityBanner
                        }
                        if state.controlMode == .gestures {
                            gestureSpeedCard
                            customActionsCard
                        } else {
                            headMouseCard
                        }
                        footerBar
                    case .preferences:
                        preferencesPageHeader
                        appPreferencesCard
                        toolsAndPermissionsCard
                    case .info:
                        infoPage
                    }
                }
                .padding(20)
            }
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Airnod")
                    .font(.title2.bold())
                    .foregroundStyle(AirnodTheme.textPrimary)
                HStack(spacing: 6) {
                    Circle()
                        .fill(state.isAirPodsConnected ? Color.white : AirnodTheme.ringMid)
                        .frame(width: 8, height: 8)
                    Text(state.isAirPodsConnected ? "AirPods Connected" : "Waiting for AirPods")
                        .font(.caption)
                        .foregroundStyle(AirnodTheme.textSecondary)
                    Text("•")
                        .foregroundStyle(AirnodTheme.textSecondary)
                    Text("Last: \(state.lastGestureText)")
                        .font(.caption)
                        .foregroundStyle(AirnodTheme.lavenderLight)
                        .lineLimit(1)
                }
            }

            Spacer()

            Picker("Mode", selection: $state.controlMode) {
                ForEach(ControlMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .frame(width: 220)
            .onChange(of: state.controlMode) { _, _ in
                state.applyChanges()
            }

            if state.isTracking {
                Button("Pause") {
                    state.onToggleTracking?()
                }
                .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 16, verticalPadding: 6))
            } else {
                Button("Start") {
                    state.onToggleTracking?()
                }
                .buttonStyle(AirnodPrimaryPillButtonStyle(horizontalPadding: 18, verticalPadding: 6))
            }
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
    }

    /// Spatialize-Stereo-style dynamic 3D head icon in the exact center with aligned 0°/45°/90°/180° dropdown pills.
    private var spatialHeadHeader: some View {
        let colWidth: CGFloat = 178
        let showCorners = state.advancedMode && state.controlMode == .gestures

        return VStack(spacing: 14) {
            HStack(spacing: 10) {
                Text(showCorners ? "8-Way Spatial HUD (45° Corners)" : (state.controlMode == .mouse ? "Head Mouse HUD" : "4-Way Spatial HUD"))
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)

                Spacer()

                Button {
                    if let action = state.onRecenterCoordinates {
                        action()
                    } else {
                        state.telemetry.recenterPose()
                    }
                } label: {
                    Label("Center", systemImage: "scope")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 11, verticalPadding: 4))

                Button {
                    state.openSpatialAudioSettings()
                } label: {
                    Label("Spatial Audio", systemImage: "person.spatialaudio.fill")
                        .font(.caption.weight(.medium))
                }
                .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 11, verticalPadding: 4))

                if state.controlMode == .gestures {
                    Toggle("Advanced Mode (45° Corners)", isOn: $state.advancedMode)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .font(.caption.weight(.medium))
                        .onChange(of: state.advancedMode) { _, _ in
                            state.applyChanges()
                        }
                }
            }

            Grid(alignment: .center, horizontalSpacing: 16, verticalSpacing: 14) {
                GridRow {
                    if showCorners {
                        directionDropdownPill(direction: .upLeft, width: colWidth)
                    } else {
                        Color.clear.frame(width: colWidth, height: 48)
                    }

                    directionDropdownPill(direction: .up, width: colWidth)

                    if showCorners {
                        directionDropdownPill(direction: .upRight, width: colWidth)
                    } else {
                        Color.clear.frame(width: colWidth, height: 48)
                    }
                }

                GridRow {
                    directionDropdownPill(direction: .left, width: colWidth)

                    dynamicHeadOrb
                        .frame(width: colWidth)

                    directionDropdownPill(direction: .right, width: colWidth)
                }

                GridRow {
                    if showCorners {
                        directionDropdownPill(direction: .downLeft, width: colWidth)
                    } else {
                        Color.clear.frame(width: colWidth, height: 48)
                    }

                    directionDropdownPill(direction: .down, width: colWidth)

                    if showCorners {
                        directionDropdownPill(direction: .downRight, width: colWidth)
                    } else {
                        Color.clear.frame(width: colWidth, height: 48)
                    }
                }
            }
            .frame(maxWidth: .infinity)
        }
        .padding(18)
        .airnodCard(cornerRadius: 22)
    }

    private var dynamicHeadOrb: some View {
        LiveHeadOrbSection(
            telemetry: state.telemetry,
            showDwellProgress: state.controlMode == .mouse && state.dwellClickEnabled,
            lastTriggeredDirection: state.lastTriggeredDirection,
            lastGestureText: state.lastGestureText
        )
    }

    private func directionDropdownPill(direction: GestureDirection, width: CGFloat) -> some View {
        let binding = state.bindings[direction] ?? DirectionBinding(from: .none)
        let isHighlighted = state.lastTriggeredDirection == direction

        return Menu {
            Section("Desktop & Spaces") {
                ForEach([SystemCommand.nextSpace, .prevSpace, .missionControl, .showDesktop, .appExpose, .switchApp, .nextWindow], id: \.self) { cmd in
                    Button(cmd.displayName) {
                        setBinding(direction, spec: .system(cmd))
                    }
                }
            }
            Section("Media & Audio") {
                ForEach(MediaCommand.allCases, id: \.self) { cmd in
                    Button(cmd.rawValue.replacingOccurrences(of: "-", with: " ").capitalized) {
                        setBinding(direction, spec: .media(cmd))
                    }
                }
            }
            Section("Browser & System") {
                ForEach([SystemCommand.scrollUp, .scrollDown, .browserBack, .browserForward, .newTab, .closeTab, .spotlight, .screenshot, .lockScreen], id: \.self) { cmd in
                    Button(cmd.displayName) {
                        setBinding(direction, spec: .system(cmd))
                    }
                }
            }
            Divider()
            Button("Disable Action") {
                setBinding(direction, spec: .none)
            }
        } label: {
            HStack(spacing: 8) {
                Text(direction.symbol)
                    .font(.headline)
                    .frame(width: 18)
                VStack(alignment: .leading, spacing: 1) {
                    Text(direction.displayName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(binding.shortLabel)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                        .truncationMode(.tail)
                }
                Spacer(minLength: 4)
                Image(systemName: "chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(width: width, height: 48, alignment: .leading)
            .airnodPillSurface(highlighted: isHighlighted)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .frame(width: width, height: 48)
    }

    private func setBinding(_ direction: GestureDirection, spec: ActionSpec) {
        state.bindings[direction] = DirectionBinding(from: spec)
        state.applyChanges()
    }

    private var accessibilityBanner: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(AirnodTheme.lavenderLight)
            Text("Accessibility permission is required for Desktop switching, Keyboard Shortcuts, and Head Mouse Control.")
                .font(.caption)
                .foregroundStyle(AirnodTheme.textPrimary)
            Spacer()
            Button("Grant Access") {
                let granted = ActionExecutor.isAccessibilityGranted(prompt: true)
                state.accessibilityGranted = granted
                if !granted, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(AirnodPrimaryPillButtonStyle(horizontalPadding: 14, verticalPadding: 5))
        }
        .padding(12)
        .airnodCard(cornerRadius: 14)
    }

    private var gestureSpeedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Flick Speed & Sensitivity")
                .font(.headline)

            LiveSpeedBarsSection(
                telemetry: state.telemetry,
                threshold: state.thresholdRadPerSec
            )

            liquidSliderRow(
                title: "Trigger Speed Threshold",
                valueText: String(format: "%.1f rad/s", state.thresholdRadPerSec),
                value: $state.thresholdRadPerSec,
                range: 1.0...6.0,
                step: 0.1
            )

            liquidSliderRow(
                title: "Cooldown Between Triggers",
                valueText: String(format: "%.2f s", state.cooldownSeconds),
                value: $state.cooldownSeconds,
                range: 0.2...2.0,
                step: 0.05
            )

            HStack(spacing: 20) {
                Toggle("Invert Up / Down", isOn: $state.invertPitch)
                    .onChange(of: state.invertPitch) { _, _ in state.applyChanges() }
                Toggle("Invert Left / Right", isOn: $state.invertYaw)
                    .onChange(of: state.invertYaw) { _, _ in state.applyChanges() }
                Toggle("Advanced Mode (45° Corners)", isOn: $state.advancedMode)
                    .onChange(of: state.advancedMode) { _, _ in state.applyChanges() }
            }
        }
        .padding(16)
        .airnodCard(cornerRadius: 18)
    }

    private var customActionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Custom Shortcuts, Commands & Testing")
                    .font(.headline)
                Spacer()
                Text(state.advancedMode ? "8 Directions Active" : "4 Directions Active")
                    .font(.caption)
                    .foregroundStyle(AirnodTheme.textSecondary)
            }

            ForEach(state.activeDirections, id: \.self) { direction in
                directionRow(direction)
            }
        }
        .padding(16)
        .airnodCard(cornerRadius: 18)
    }

    private var headMouseCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Head Mouse Control")
                        .font(.headline)
                    Text("Turn your head to move the cursor. Tilt head left/right or hold still (dwell) to click.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
            }

            liquidSliderRow(
                title: "Cursor Speed",
                valueText: String(format: "%.0f", state.mouseSensitivity),
                value: $state.mouseSensitivity,
                range: 5.0...45.0,
                step: 1.0
            )

            liquidSliderRow(
                title: "Stillness Deadzone",
                valueText: String(format: "%.2f rad/s", state.mouseDeadzone),
                value: $state.mouseDeadzone,
                range: 0.05...0.50,
                step: 0.01
            )

            Divider()

            Toggle("Head Tilt Click (Tilt Left = Left Click, Tilt Right = Right Click)", isOn: $state.tiltClickEnabled)
                .onChange(of: state.tiltClickEnabled) { _, _ in state.applyChanges() }

            Toggle("Dwell Click (Hold cursor still over target to Left Click)", isOn: $state.dwellClickEnabled)
                .onChange(of: state.dwellClickEnabled) { _, _ in state.applyChanges() }

            if state.dwellClickEnabled {
                liquidSliderRow(
                    title: "Dwell Click Delay",
                    valueText: String(format: "%.2f s", state.dwellSeconds),
                    value: $state.dwellSeconds,
                    range: 0.35...2.0,
                    step: 0.05
                )
            }
        }
        .padding(16)
        .airnodCard(cornerRadius: 18)
    }

    private func directionRow(_ direction: GestureDirection) -> some View {
        let binding = Binding<DirectionBinding>(
            get: { state.bindings[direction] ?? DirectionBinding(from: .none) },
            set: { newValue in
                state.bindings[direction] = newValue
                state.applyChanges()
            }
        )

        return HStack(spacing: 10) {
            Text("\(direction.symbol) \(direction.displayName)")
                .font(.subheadline.weight(.semibold))
                .frame(width: 96, alignment: .leading)

            Picker("", selection: binding.kind) {
                ForEach(ActionKind.allCases) { kind in
                    Text(kind.rawValue).tag(kind)
                }
            }
            .labelsHidden()
            .frame(width: 155)

            switch binding.wrappedValue.kind {
            case .system:
                Picker("", selection: binding.systemCommand) {
                    ForEach(SystemCommand.allCases, id: \.self) { cmd in
                        Text(cmd.displayName).tag(cmd)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity)
            case .media:
                Picker("", selection: binding.mediaCommand) {
                    ForEach(MediaCommand.allCases, id: \.self) { cmd in
                        Text(cmd.rawValue).tag(cmd)
                    }
                }
                .labelsHidden()
                .frame(maxWidth: .infinity)
            case .key:
                TextField("e.g. cmd+shift+space", text: binding.value)
                    .textFieldStyle(.roundedBorder)
                Button(recordingDirection == direction ? "Press Keys..." : "Record") {
                    if recordingDirection == direction {
                        stopRecordingShortcut()
                    } else {
                        startRecordingShortcut(for: direction)
                    }
                }
                .controlSize(.small)
            case .shortcut:
                TextField("Apple Shortcut name", text: binding.value)
                    .textFieldStyle(.roundedBorder)
            case .shell:
                TextField("zsh command (e.g. open -a Safari)", text: binding.value)
                    .textFieldStyle(.roundedBorder)
            case .none:
                Text("No action")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            Button("Test") {
                state.applyChanges()
                state.onTestDirection?(direction)
            }
            .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 12, verticalPadding: 4))
        }
    }

    private var preferencesPageHeader: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text("Preferences")
                    .font(.title2.bold())
                Text("Configure Dock visibility, startup behavior, and macOS integrations.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
    }

    private var appPreferencesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("App & Startup")
                .font(.headline)

            Toggle(
                "Show on Dock",
                isOn: Binding(
                    get: { state.showInDock },
                    set: { newValue in
                        state.showInDock = newValue
                        if !newValue && !state.showInMenuBar {
                            state.showInMenuBar = true
                        }
                        state.applyChanges()
                    }
                )
            )
            .toggleStyle(.checkbox)

            Toggle(
                "Show on Menu Bar",
                isOn: Binding(
                    get: { state.showInMenuBar },
                    set: { newValue in
                        state.showInMenuBar = newValue
                        if !newValue && !state.showInDock {
                            state.showInDock = true
                        }
                        state.applyChanges()
                    }
                )
            )
            .toggleStyle(.checkbox)

            Toggle(
                "Open at Login (Start automatically on Mac startup)",
                isOn: Binding(
                    get: { state.launchAtLogin },
                    set: { state.onSetLaunchAtLogin?($0) }
                )
            )
            .toggleStyle(.checkbox)

            Toggle("Open Settings Window on Launch", isOn: $state.openWindowOnLaunch)
                .toggleStyle(.checkbox)
                .onChange(of: state.openWindowOnLaunch) { _, _ in
                    state.applyChanges()
                }

            Toggle("Keep Running in Background When Window Closed", isOn: $state.keepRunningWhenClosed)
                .toggleStyle(.checkbox)
                .onChange(of: state.keepRunningWhenClosed) { _, _ in
                    state.applyChanges()
                }

            Toggle("Play Sound Feedback on Trigger", isOn: $state.soundFeedback)
                .toggleStyle(.checkbox)
                .onChange(of: state.soundFeedback) { _, _ in
                    state.applyChanges()
                }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .airnodCard(cornerRadius: 18)
    }

    private var toolsAndPermissionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("CLI, Config & Permissions")
                .font(.headline)

            HStack(spacing: 10) {
                Button("Install CLI (~/.local/bin)") {
                    state.onInstallCLI?()
                }
                .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 12, verticalPadding: 5))
                Button("Open Config JSON") {
                    state.onOpenConfigFile?()
                }
                .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 12, verticalPadding: 5))
                Button("Welcome Guide...") {
                    state.onOpenOnboardingGuide?()
                }
                .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 12, verticalPadding: 5))
                Spacer()
                Button("Accessibility Settings") {
                    if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                        NSWorkspace.shared.open(url)
                    }
                }
                .buttonStyle(AirnodPrimaryPillButtonStyle(horizontalPadding: 14, verticalPadding: 5))
            }

            if let banner = state.statusBanner {
                Text(banner)
                    .font(.caption)
                    .foregroundStyle(AirnodTheme.textSecondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .airnodCard(cornerRadius: 18)
    }

    @ViewBuilder
    private var appIconView: some View {
        if let icnsURL = Bundle.main.url(forResource: "AppIcon", withExtension: "icns"),
           let nsImage = NSImage(contentsOf: icnsURL) {
            Image(nsImage: nsImage)
                .resizable()
                .interpolation(.high)
                .aspectRatio(contentMode: .fit)
                .frame(width: 96, height: 96)
        } else {
            AirnodAppIconFallback(size: 96)
        }
    }

    private var infoPage: some View {
        VStack(spacing: 16) {
            VStack(spacing: 6) {
                appIconView

                Text("Airnod")
                    .font(.title.bold())
                    .foregroundStyle(AirnodTheme.textPrimary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 8)

            VStack(alignment: .leading, spacing: 12) {
                Text("Creator & Repository")
                    .font(.headline)

                infoRow(label: "Creator", value: state.creatorName)
                Divider()
                infoRow(label: "Version", value: state.appVersion)
                Divider()
                infoRow(label: "Build", value: state.buildNumber)
                Divider()
                HStack {
                    Text("GitHub Repository")
                        .foregroundStyle(AirnodTheme.textSecondary)
                    Spacer()
                    Link(destination: state.githubRepoURL) {
                        HStack(spacing: 5) {
                            Text("github.com/RshiaRahmani/AirNod")
                            Image(systemName: "arrow.up.right.square")
                        }
                        .foregroundStyle(AirnodTheme.lavenderLight)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .airnodCard(cornerRadius: 18)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Welcome Guide & Head Test")
                            .font(.headline)
                        Text("Revisit the interactive AirPods motion intro, macOS permissions checklist, and live head tracker calibration.")
                            .font(.caption)
                            .foregroundStyle(AirnodTheme.textSecondary)
                    }
                    Spacer()
                    Button("Show Guide Again") {
                        state.onOpenOnboardingGuide?()
                    }
                    .buttonStyle(AirnodPrimaryPillButtonStyle(horizontalPadding: 16, verticalPadding: 6))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .airnodCard(cornerRadius: 18)

            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Updates")
                            .font(.headline)
                        Text(state.updateStatusText ?? "Current version: v\(state.appVersion) (Build \(state.buildNumber))")
                            .font(.caption)
                            .foregroundStyle(AirnodTheme.textSecondary)
                    }
                    Spacer()
                    if state.isCheckingUpdates {
                        ProgressView()
                            .controlSize(.small)
                    }
                    if let downloadURL = state.updateDownloadURL {
                        Link("Open Release", destination: downloadURL)
                            .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 14, verticalPadding: 6))
                    }
                    Button("Check for Updates") {
                        Task {
                            await state.checkForUpdates()
                        }
                    }
                    .disabled(state.isCheckingUpdates)
                    .buttonStyle(AirnodPrimaryPillButtonStyle(horizontalPadding: 16, verticalPadding: 6))
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .airnodCard(cornerRadius: 18)
        }
    }

    private func infoRow(label: String, value: String) -> some View {
        HStack {
            Text(label)
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .fontWeight(.medium)
                .textSelection(.enabled)
        }
    }

    private var footerBar: some View {
        HStack {
            if let banner = state.statusBanner {
                Text(banner)
                    .font(.caption)
                    .foregroundStyle(AirnodTheme.textSecondary)
                    .lineLimit(2)
            }
            Spacer()
            Button("Reset Defaults") {
                state.resetDefaults()
            }
            .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 14, verticalPadding: 6))

            Button("Save & Apply") {
                state.applyChanges()
            }
            .buttonStyle(AirnodPrimaryPillButtonStyle(horizontalPadding: 16, verticalPadding: 6))
        }
        .padding(.horizontal, 4)
        .padding(.vertical, 4)
    }

    private func liquidSliderRow(
        title: String,
        valueText: String,
        value: Binding<Double>,
        range: ClosedRange<Double>,
        step: Double
    ) -> some View {
        let snapped = Binding<Double>(
            get: { value.wrappedValue },
            set: { raw in
                let rounded = (raw / step).rounded() * step
                value.wrappedValue = min(max(rounded, range.lowerBound), range.upperBound)
            }
        )

        return VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                Spacer()
                Text(valueText)
                    .monospacedDigit()
                    .foregroundStyle(.secondary)
            }
            Slider(value: snapped, in: range) {
                EmptyView()
            } onEditingChanged: { editing in
                if !editing { state.applyChanges() }
            }
            .labelsHidden()
            .controlSize(.large)
        }
    }

    private func startRecordingShortcut(for direction: GestureDirection) {
        stopRecordingShortcut()
        recordingDirection = direction
        keyMonitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            guard let combo = Self.formatKeyEvent(event) else {
                return nil
            }
            var current = state.bindings[direction] ?? DirectionBinding(from: .key(""))
            current.kind = .key
            current.value = combo
            state.bindings[direction] = current
            state.applyChanges()
            stopRecordingShortcut()
            return nil
        }
    }

    private func stopRecordingShortcut() {
        if let monitor = keyMonitor {
            NSEvent.removeMonitor(monitor)
            keyMonitor = nil
        }
        recordingDirection = nil
    }

    private static func formatKeyEvent(_ event: NSEvent) -> String? {
        guard let keyName = keyName(for: event.keyCode) else { return nil }
        var parts: [String] = []
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.control) { parts.append("ctrl") }
        if flags.contains(.option) { parts.append("opt") }
        if flags.contains(.shift) { parts.append("shift") }
        if flags.contains(.command) { parts.append("cmd") }
        parts.append(keyName)
        return parts.joined(separator: "+")
    }

    private static func keyName(for keyCode: UInt16) -> String? {
        let map: [UInt16: String] = [
            0x00: "a", 0x01: "s", 0x02: "d", 0x03: "f", 0x04: "h", 0x05: "g", 0x06: "z", 0x07: "x",
            0x08: "c", 0x09: "v", 0x0B: "b", 0x0C: "q", 0x0D: "w", 0x0E: "e", 0x0F: "r", 0x10: "y",
            0x11: "t", 0x12: "1", 0x13: "2", 0x14: "3", 0x15: "4", 0x16: "6", 0x17: "5", 0x18: "=",
            0x19: "9", 0x1A: "7", 0x1B: "-", 0x1C: "8", 0x1D: "0", 0x1E: "]", 0x1F: "o", 0x20: "u",
            0x21: "[", 0x22: "i", 0x23: "p", 0x25: "l", 0x26: "j", 0x27: "'", 0x28: "k", 0x29: ";",
            0x2A: "\\", 0x2B: ",", 0x2C: "/", 0x2D: "n", 0x2E: "m", 0x2F: ".", 0x32: "`",
            0x24: "return", 0x30: "tab", 0x31: "space", 0x33: "delete", 0x35: "escape",
            0x7A: "f1", 0x78: "f2", 0x63: "f3", 0x76: "f4", 0x60: "f5", 0x61: "f6",
            0x62: "f7", 0x64: "f8", 0x65: "f9", 0x6D: "f10", 0x67: "f11", 0x6F: "f12",
            0x7B: "left", 0x7C: "right", 0x7D: "down", 0x7E: "up",
            0x73: "home", 0x77: "end", 0x74: "pageup", 0x79: "pagedown"
        ]
        return map[keyCode]
    }
}

private struct AirnodAppIconFallback: View {
    var size: CGFloat = 96

    var body: some View {
        let squircleSize = size * 0.84
        let cornerRadius = squircleSize * 0.225
        let u = size * 0.285

        ZStack {
            RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                .fill(
                    LinearGradient(
                        colors: [Color(white: 0.22), Color(white: 0.10)],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                )
                .frame(width: squircleSize, height: squircleSize)
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(Color.white.opacity(0.14), lineWidth: max(1.0, size * 0.012))
                )

            ZStack {
                Circle().fill(AirnodTheme.ringOuter.opacity(0.28)).frame(width: size * 0.69, height: size * 0.69)
                Circle().fill(AirnodTheme.ringMid.opacity(0.24)).frame(width: size * 0.555, height: size * 0.555)
                Circle().fill(AirnodTheme.ringInner.opacity(0.20)).frame(width: size * 0.415, height: size * 0.415)
                Circle().fill(AirnodTheme.lavenderLight.opacity(0.16)).frame(width: size * 0.215, height: size * 0.215)

                Circle()
                    .fill(
                        LinearGradient(
                            colors: [
                                .white,
                                Color(red: 240 / 255, green: 242 / 255, blue: 254 / 255),
                                Color(red: 218 / 255, green: 224 / 255, blue: 251 / 255)
                            ],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: u, height: u)
                    .shadow(color: .black.opacity(0.24), radius: 0.08 * u, y: 0.04 * u)
                    .offset(y: -0.45 * u)

                Capsule()
                    .fill(
                        LinearGradient(
                            colors: [
                                Color(red: 213 / 255, green: 218 / 255, blue: 250 / 255),
                                Color(red: 193 / 255, green: 198 / 255, blue: 232 / 255),
                                AirnodTheme.ringInner
                            ],
                            startPoint: .top,
                            endPoint: .bottom
                        )
                    )
                    .frame(width: 1.69 * u, height: 0.72 * u)
                    .shadow(color: .black.opacity(0.28), radius: 0.095 * u, y: 0.05 * u)
                    .offset(y: 0.58 * u)
            }
            .clipShape(RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
        }
        .frame(width: size, height: size)
    }
}

private struct WhatsNewSheet: View {
    let appVersion: String
    let buildNumber: String
    let repoURL: URL
    @Environment(\.dismiss) private var dismiss

    private struct Item: Identifiable {
        let icon: String
        let title: String
        let detail: String
        var id: String { title }
    }

    private let items: [Item] = [
        Item(icon: "sparkles", title: "Renamed to Airnod", detail: "Updated app, CLI (`airnod`), bundle IDs, and configuration paths with automatic migration."),
        Item(icon: "arrow.up.and.down.and.arrow.left.and.right", title: "8-Way Head Gestures", detail: "Directional flick detection with clean 45-degree corner isolation and sensitivity controls."),
        Item(icon: "person.wave.2.fill", title: "Live Head Tracker & Spatial Audio", detail: "Lightweight live head orientation visualizer with quick recenter and spatial audio controls."),
        Item(icon: "menubar.rectangle", title: "Menu Bar & Dock Modes", detail: "Run in the Menu Bar, Dock, or both, plus full `airnod` CLI support.")
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 12) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(AirnodTheme.accent.opacity(0.22))
                        .frame(width: 44, height: 44)
                    Image(systemName: "sparkles")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(AirnodTheme.lavenderLight)
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("What's New in Airnod")
                        .font(.title2.bold())
                        .foregroundStyle(AirnodTheme.textPrimary)
                    Text("Version \(appVersion) (Build \(buildNumber))")
                        .font(.caption)
                        .foregroundStyle(AirnodTheme.textSecondary)
                }

                Spacer()
            }

            VStack(alignment: .leading, spacing: 12) {
                ForEach(items) { item in
                    HStack(alignment: .top, spacing: 12) {
                        Image(systemName: item.icon)
                            .font(.body.weight(.semibold))
                            .foregroundStyle(AirnodTheme.lavenderLight)
                            .frame(width: 24, height: 24)
                            .padding(.top, 2)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(AirnodTheme.textPrimary)
                            Text(item.detail)
                                .font(.caption)
                                .foregroundStyle(AirnodTheme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(12)
                    .airnodCard(cornerRadius: 12)
                }
            }

            HStack {
                Link(destination: repoURL.appendingPathComponent("releases")) {
                    Label("View Releases", systemImage: "arrow.up.right.square")
                }
                .buttonStyle(AirnodOutlinePillButtonStyle(horizontalPadding: 14, verticalPadding: 6))

                Spacer()

                Button("Done") {
                    dismiss()
                }
                .buttonStyle(AirnodPrimaryPillButtonStyle(horizontalPadding: 18, verticalPadding: 6))
                .focusEffectDisabled()
            }
        }
        .padding(22)
        .frame(width: 480)
        .background(AirnodTheme.bg)
        .preferredColorScheme(.dark)
    }
}
