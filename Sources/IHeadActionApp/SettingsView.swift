import AppKit
import IHeadActionCore
import SwiftUI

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

extension View {
    @ViewBuilder
    func liquidGlassCard<S: Shape>(in shape: S, interactive: Bool = false) -> some View {
        if #available(macOS 26.0, *) {
            self.glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
        } else {
            self.background(.ultraThinMaterial, in: shape)
                .overlay(shape.stroke(.white.opacity(0.18), lineWidth: 1))
        }
    }
}

@MainActor
final class AppState: ObservableObject {
    @Published var isTracking: Bool = false
    @Published var isAirPodsConnected: Bool = false
    @Published var accessibilityGranted: Bool = ActionExecutor.isAccessibilityGranted(prompt: false)

    @Published var controlMode: ControlMode = .gestures
    @Published var pitchDeg: Double = 0
    @Published var rollDeg: Double = 0
    @Published var yawDeg: Double = 0
    @Published var pitchRate: Double = 0
    @Published var yawRate: Double = 0

    @Published var lastGestureText: String = "None yet"
    @Published var lastTriggeredDirection: GestureDirection?
    @Published var dwellProgress: Double = 0
    @Published var statusBanner: String?

    // Gesture Settings
    @Published var thresholdRadPerSec: Double = 2.6
    @Published var cooldownSeconds: Double = 0.75
    @Published var invertPitch: Bool = false
    @Published var invertYaw: Bool = false

    // Head Mouse Settings
    @Published var mouseSensitivity: Double = 18.0
    @Published var mouseDeadzone: Double = 0.14
    @Published var dwellClickEnabled: Bool = true
    @Published var dwellSeconds: Double = 0.85
    @Published var tiltClickEnabled: Bool = true

    @Published var bindings: [GestureDirection: DirectionBinding] = [
        .up: DirectionBinding(from: .system(.missionControl)),
        .down: DirectionBinding(from: .media(.playPause)),
        .left: DirectionBinding(from: .system(.prevSpace)),
        .right: DirectionBinding(from: .system(.nextSpace))
    ]

    var onApplyConfig: ((AppConfig) -> Void)?
    var onToggleTracking: (() -> Void)?
    var onTestDirection: ((GestureDirection) -> Void)?

    func load(from config: AppConfig) {
        thresholdRadPerSec = config.detector.thresholdRadPerSec
        cooldownSeconds = config.detector.cooldownSeconds
        invertPitch = config.detector.invertPitch
        invertYaw = config.detector.invertYaw

        controlMode = config.mouse.enabled ? .mouse : .gestures
        mouseSensitivity = config.mouse.sensitivity
        mouseDeadzone = config.mouse.deadzoneRadPerSec
        dwellClickEnabled = config.mouse.dwellClickEnabled
        dwellSeconds = config.mouse.dwellSeconds
        tiltClickEnabled = config.mouse.tiltClickEnabled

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
            invertYaw: invertYaw
        )
        let mouse = HeadMouseConfig(
            enabled: controlMode == .mouse,
            sensitivity: mouseSensitivity,
            deadzoneRadPerSec: mouseDeadzone,
            dwellClickEnabled: dwellClickEnabled,
            dwellSeconds: dwellSeconds,
            tiltClickEnabled: tiltClickEnabled
        )
        return AppConfig(detector: detector, actions: actions, mouse: mouse)
    }

    func applyChanges() {
        let updated = buildConfig()
        onApplyConfig?(updated)
        accessibilityGranted = ActionExecutor.isAccessibilityGranted(prompt: false)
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

    var body: some View {
        ZStack {
            LinearGradient(
                colors: [
                    Color.blue.opacity(0.16),
                    Color.purple.opacity(0.12),
                    Color.cyan.opacity(0.10)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .ignoresSafeArea()

            ScrollView {
                VStack(spacing: 16) {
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
                }
                .padding(20)
            }
        }
        .frame(minWidth: 740, minHeight: 720)
        .onDisappear {
            stopRecordingShortcut()
        }
    }

    private var topBar: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("iHeadAction")
                    .font(.title2.bold())
                HStack(spacing: 6) {
                    Circle()
                        .fill(state.isAirPodsConnected ? Color.green : Color.orange)
                        .frame(width: 8, height: 8)
                    Text(state.isAirPodsConnected ? "AirPods Connected" : "Waiting for AirPods")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text("•")
                        .foregroundStyle(.secondary)
                    Text("Last: \(state.lastGestureText)")
                        .font(.caption)
                        .foregroundStyle(.secondary)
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

            Button(state.isTracking ? "Pause" : "Start") {
                state.onToggleTracking?()
            }
            .buttonStyle(.borderedProminent)
            .tint(state.isTracking ? .orange : .blue)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .liquidGlassCard(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    /// Spatialize-Stereo-style dynamic head icon in the center with directional dropdowns on each side.
    private var spatialHeadHeader: some View {
        VStack(spacing: 12) {
            // Top (Up) dropdown
            directionDropdownPill(direction: .up)

            HStack(spacing: 16) {
                // Left side dropdown
                directionDropdownPill(direction: .left)
                    .frame(maxWidth: .infinity, alignment: .trailing)

                // Dynamic 3D Head Icon (Spatialize Stereo style)
                dynamicHeadOrb

                // Right side dropdown
                directionDropdownPill(direction: .right)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            // Bottom (Down) dropdown
            directionDropdownPill(direction: .down)
        }
        .padding(18)
        .liquidGlassCard(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var dynamicHeadOrb: some View {
        ZStack {
            // Outer glass ring
            Circle()
                .fill(.clear)
                .frame(width: 140, height: 140)
                .liquidGlassCard(in: Circle())

            // Dwell click progress ring (Head Mouse Mode)
            if state.controlMode == .mouse && state.dwellClickEnabled && state.dwellProgress > 0 {
                Circle()
                    .trim(from: 0, to: state.dwellProgress)
                    .stroke(Color.green, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .frame(width: 132, height: 132)
                    .rotationEffect(.degrees(-90))
            }

            // Directional pulse glow
            if let dir = state.lastTriggeredDirection {
                Circle()
                    .stroke(Color.accentColor.opacity(0.75), lineWidth: 3)
                    .frame(width: 136, height: 136)
                    .transition(.opacity)
                    .id(dir.rawValue + state.lastGestureText)
            }

            // Stationary centered head that rotates in place (Spatialize Stereo style)
            ZStack {
                Circle()
                    .fill(
                        RadialGradient(
                            colors: [Color.cyan.opacity(0.22), Color.clear],
                            center: .center,
                            startRadius: 4,
                            endRadius: 38
                        )
                    )
                    .frame(width: 76, height: 76)

                Image(systemName: "person.fill")
                    .font(.system(size: 46, weight: .medium))
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.primary)
            }
            .frame(width: 76, height: 76)
            .rotation3DEffect(
                .degrees(max(min(state.pitchDeg * 0.85, 40), -40)),
                axis: (x: 1, y: 0, z: 0),
                anchor: .center,
                perspective: 0.45
            )
            .rotation3DEffect(
                .degrees(max(min(-state.yawDeg * 0.85, 55), -55)),
                axis: (x: 0, y: 1, z: 0),
                anchor: .center,
                perspective: 0.45
            )
            .rotationEffect(
                .degrees(max(min(-state.rollDeg * 0.65, 30), -30)),
                anchor: .center
            )
            .animation(.linear(duration: 0.06), value: state.pitchDeg)
            .animation(.linear(duration: 0.06), value: state.yawDeg)
            .animation(.linear(duration: 0.06), value: state.rollDeg)
            .offset(y: -6)

            // Stationary angle readout at bottom of orb
            Text(String(format: "P:%+.0f° Y:%+.0f°", state.pitchDeg, state.yawDeg))
                .font(.system(size: 10, weight: .medium, design: .monospaced))
                .foregroundStyle(.secondary)
                .offset(y: 46)
        }
        .frame(width: 140, height: 140)
    }

    private func directionDropdownPill(direction: GestureDirection) -> some View {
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
            HStack(spacing: 6) {
                Text(direction.symbol)
                    .font(.headline)
                VStack(alignment: .leading, spacing: 1) {
                    Text(direction.displayName)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Text(binding.shortLabel)
                        .font(.caption.weight(.semibold))
                        .lineLimit(1)
                }
                Image(systemName: "chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .frame(minWidth: 165, alignment: .leading)
            .liquidGlassCard(in: Capsule(), interactive: true)
            .overlay(
                Capsule()
                    .stroke(isHighlighted ? Color.accentColor : Color.clear, lineWidth: 2)
            )
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    private func setBinding(_ direction: GestureDirection, spec: ActionSpec) {
        state.bindings[direction] = DirectionBinding(from: spec)
        state.applyChanges()
    }

    private var accessibilityBanner: some View {
        HStack {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(.yellow)
            Text("Accessibility permission is required for Desktop switching, Keyboard Shortcuts, and Head Mouse Control.")
                .font(.caption)
            Spacer()
            Button("Grant Access") {
                let granted = ActionExecutor.isAccessibilityGranted(prompt: true)
                state.accessibilityGranted = granted
                if !granted, let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
                    NSWorkspace.shared.open(url)
                }
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.small)
        }
        .padding(12)
        .liquidGlassCard(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var gestureSpeedCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Flick Speed & Sensitivity")
                .font(.headline)

            speedBar(label: "Up / Down Speed", rate: abs(state.pitchRate), threshold: state.thresholdRadPerSec)
            speedBar(label: "Left / Right Speed", rate: abs(state.yawRate), threshold: state.thresholdRadPerSec)

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Trigger Speed Threshold")
                    Spacer()
                    Text(String(format: "%.1f rad/s", state.thresholdRadPerSec))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $state.thresholdRadPerSec, in: 1.0...6.0, step: 0.1) {
                    EmptyView()
                } onEditingChanged: { editing in
                    if !editing { state.applyChanges() }
                }
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Cooldown Between Triggers")
                    Spacer()
                    Text(String(format: "%.2f s", state.cooldownSeconds))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $state.cooldownSeconds, in: 0.2...2.0, step: 0.05) {
                    EmptyView()
                } onEditingChanged: { editing in
                    if !editing { state.applyChanges() }
                }
                .labelsHidden()
            }

            HStack(spacing: 20) {
                Toggle("Invert Up / Down", isOn: $state.invertPitch)
                    .onChange(of: state.invertPitch) { _, _ in state.applyChanges() }
                Toggle("Invert Left / Right", isOn: $state.invertYaw)
                    .onChange(of: state.invertYaw) { _, _ in state.applyChanges() }
            }
        }
        .padding(16)
        .liquidGlassCard(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var customActionsCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Custom Shortcuts, Commands & Testing")
                .font(.headline)

            ForEach(GestureDirection.allCases, id: \.self) { direction in
                directionRow(direction)
            }
        }
        .padding(16)
        .liquidGlassCard(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Cursor Speed")
                    Spacer()
                    Text(String(format: "%.0f", state.mouseSensitivity))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $state.mouseSensitivity, in: 5.0...45.0, step: 1.0) {
                    EmptyView()
                } onEditingChanged: { editing in
                    if !editing { state.applyChanges() }
                }
                .labelsHidden()
            }

            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Stillness Deadzone")
                    Spacer()
                    Text(String(format: "%.2f rad/s", state.mouseDeadzone))
                        .monospacedDigit()
                        .foregroundStyle(.secondary)
                }
                Slider(value: $state.mouseDeadzone, in: 0.05...0.50, step: 0.01) {
                    EmptyView()
                } onEditingChanged: { editing in
                    if !editing { state.applyChanges() }
                }
                .labelsHidden()
            }

            Divider()

            Toggle("Head Tilt Click (Tilt Left = Left Click, Tilt Right = Right Click)", isOn: $state.tiltClickEnabled)
                .onChange(of: state.tiltClickEnabled) { _, _ in state.applyChanges() }

            Toggle("Dwell Click (Hold cursor still over target to Left Click)", isOn: $state.dwellClickEnabled)
                .onChange(of: state.dwellClickEnabled) { _, _ in state.applyChanges() }

            if state.dwellClickEnabled {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Dwell Click Delay")
                        Spacer()
                        Text(String(format: "%.2f s", state.dwellSeconds))
                            .monospacedDigit()
                            .foregroundStyle(.secondary)
                    }
                    Slider(value: $state.dwellSeconds, in: 0.35...2.0, step: 0.05) {
                        EmptyView()
                    } onEditingChanged: { editing in
                        if !editing { state.applyChanges() }
                    }
                    .labelsHidden()
                }
            }
        }
        .padding(16)
        .liquidGlassCard(in: RoundedRectangle(cornerRadius: 18, style: .continuous))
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
                .frame(width: 68, alignment: .leading)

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
            .controlSize(.small)
        }
    }

    private var footerBar: some View {
        HStack {
            if let banner = state.statusBanner {
                Text(banner)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            Spacer()
            Button("Reset Defaults") {
                state.resetDefaults()
            }
            Button("Save & Apply") {
                state.applyChanges()
            }
            .buttonStyle(.borderedProminent)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .liquidGlassCard(in: RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private func speedBar(label: String, rate: Double, threshold: Double) -> some View {
        let maxScale = 6.0
        let normalizedRate = min(rate / maxScale, 1.0)
        let normalizedThreshold = min(threshold / maxScale, 1.0)
        let isTriggered = rate >= threshold

        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text(label)
                Spacer()
                Text(String(format: "%.2f / %.1f rad/s", rate, threshold))
                    .monospacedDigit()
                    .foregroundStyle(isTriggered ? .green : .secondary)
            }
            .font(.caption)

            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    RoundedRectangle(cornerRadius: 4)
                        .fill(Color.secondary.opacity(0.2))
                    RoundedRectangle(cornerRadius: 4)
                        .fill(isTriggered ? Color.green : Color.accentColor)
                        .frame(width: geo.size.width * normalizedRate)
                    Rectangle()
                        .fill(Color.orange)
                        .frame(width: 2)
                        .offset(x: geo.size.width * normalizedThreshold)
                }
            }
            .frame(height: 8)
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
