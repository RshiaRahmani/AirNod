import AppKit
import Foundation
import AirnodCore
import ServiceManagement
import SwiftUI

private final class ThreadSafeFlag: @unchecked Sendable {
    private let lock = NSLock()
    private var value = false
    func set(_ newValue: Bool) {
        lock.lock()
        value = newValue
        lock.unlock()
    }
    func get() -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return value
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var statusItem: NSStatusItem?
    private var statusMenu: NSMenu?
    private var settingsWindow: NSWindow?
    private let windowOpenFlag = ThreadSafeFlag()
    private let onboardingTestFlag = ThreadSafeFlag()
    private var axPollTimer: Timer?
    private let tracker = HeadMotionTracker()
    private let mouseController = HeadMouseController()
    private let appState = AppState()
    private var config = AppConfig()
    private var isTrackingEnabled = false
    private var lastErrorText: String?

    private let statusMenuItem = NSMenuItem(title: "Status: Initializing...", action: nil, keyEquivalent: "")
    private let lastGestureMenuItem = NSMenuItem(title: "Last Gesture: None yet", action: nil, keyEquivalent: "")
    private let toggleMenuItem = NSMenuItem(title: "Start Tracking", action: #selector(toggleTracking), keyEquivalent: "t")
    private let mappingsMenu = NSMenu(title: "Mappings")
    private let sensitivityMenu = NSMenu(title: "Sensitivity")
    private let isMonitorMode = CommandLine.arguments.contains("--monitor")

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.appearance = NSAppearance(named: .darkAqua)

        if !isMonitorMode, let bundleID = Bundle.main.bundleIdentifier {
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleID)
                .filter { $0.processIdentifier != ProcessInfo.processInfo.processIdentifier }
            if let existing = others.first {
                existing.activate()
                NSApp.terminate(nil)
                return
            }
        }

        setupMenu()
        setupAppStateCallbacks()
        reloadConfig()
        applyVisibilityPolicy(config.preferences)
        configureTrackerCallbacks()
        startTrackingIfPossible()
        refreshUI()

        if isMonitorMode {
            let perms = ActionExecutor.permissionDetails()
            let motion = HeadMotionTracker.currentStatus()
            print("Airnod monitor started (threshold: \(config.detector.thresholdRadPerSec) rad/s)")
            print("[Diag] bundle=\(Bundle.main.bundlePath) ax=\(perms.ax) postEvent=\(perms.postEvent) motionAuth=\(motion.authorizationDescription) mouseEnabled=\(config.mouse.enabled)")
            fflush(stdout)
        } else if !config.preferences.hasCompletedOnboarding {
            openOnboardingGuide()
        } else if config.preferences.openWindowOnLaunch {
            openSettingsWindow()
        }

        axPollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let granted = ActionExecutor.isAccessibilityGranted(prompt: false)
                if self.appState.accessibilityGranted != granted {
                    self.appState.accessibilityGranted = granted
                }
                self.appState.refreshMotionStatus()
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        tracker.stop()
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            openSettingsWindow()
        }
        return true
    }

    func windowWillClose(_ notification: Notification) {
        settingsWindow = nil
        windowOpenFlag.set(false)
        appState.isTestingOnboardingTracker = false
        onboardingTestFlag.set(false)
        if !config.preferences.keepRunningWhenClosed {
            NSApp.terminate(nil)
        }
    }

    private func applyVisibilityPolicy(_ prefs: AppPreferences) {
        let target: NSApplication.ActivationPolicy = prefs.showInDock ? .regular : .accessory
        if NSApp.activationPolicy() != target {
            NSApp.setActivationPolicy(target)
            if prefs.showInDock {
                NSApp.activate(ignoringOtherApps: true)
            }
        }

        if prefs.showInMenuBar {
            if statusItem == nil {
                let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
                item.menu = statusMenu
                statusItem = item
            }
        } else if let existing = statusItem {
            NSStatusBar.system.removeStatusItem(existing)
            statusItem = nil
        }
    }

    private func setupAppStateCallbacks() {
        appState.onApplyConfig = { [weak self] updated in
            guard let self else { return }
            let visibilityChanged =
                self.config.preferences.showInDock != updated.preferences.showInDock ||
                self.config.preferences.showInMenuBar != updated.preferences.showInMenuBar
            self.config = updated
            self.tracker.detector.config = updated.detector
            self.mouseController.config = updated.mouse
            if !updated.mouse.enabled {
                self.mouseController.reset()
            }
            if visibilityChanged {
                self.applyVisibilityPolicy(updated.preferences)
            }
            do {
                try ConfigStore.save(updated)
                self.appState.statusBanner = "Saved to \(ConfigStore.defaultURL.path)"
            } catch {
                self.appState.statusBanner = "Save failed: \(error.localizedDescription)"
            }
            self.rebuildMappingsMenu()
            self.refreshUI()
        }

        appState.onSetLaunchAtLogin = { [weak self] enabled in
            guard let self else { return }
            do {
                if enabled {
                    try SMAppService.mainApp.register()
                    self.appState.statusBanner = "Enabled Open at Login"
                } else {
                    try SMAppService.mainApp.unregister()
                    self.appState.statusBanner = "Disabled Open at Login"
                }
            } catch {
                self.appState.statusBanner = "Login item error: \(error.localizedDescription)"
            }
            self.appState.launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }

        appState.onInstallCLI = { [weak self] in
            self?.installCLI()
        }

        appState.onOpenConfigFile = { [weak self] in
            self?.openConfigFile()
        }

        appState.onRecenterCoordinates = { [weak self] in
            self?.recenterCoordinates()
        }

        appState.onRequestMotionAccess = { [weak self] in
            self?.requestMotionAccess()
        }

        appState.onCompleteOnboarding = { [weak self] in
            self?.completeOnboarding()
        }

        appState.onOpenOnboardingGuide = { [weak self] in
            self?.openOnboardingGuide()
        }

        appState.onTestingOnboardingChanged = { [weak self] active in
            guard let self else { return }
            self.onboardingTestFlag.set(active)
            if active {
                self.tracker.detector.config.advancedMode = false
                self.tracker.detector.reset()
                if !self.isTrackingEnabled {
                    self.startTrackingIfPossible()
                }
                self.refreshUI()
            } else {
                self.tracker.detector.config = self.config.detector
                self.tracker.detector.reset()
            }
        }

        appState.onToggleTracking = { [weak self] in
            self?.toggleTracking()
        }

        appState.onTestDirection = { [weak self] direction in
            guard let self else { return }
            let action = self.config.action(for: direction)
            self.appState.lastGestureText = "\(direction.symbol) \(direction.displayName) → \(action.serialized) (test)"
            do {
                try ActionExecutor.execute(action)
                self.appState.statusBanner = "Executed \(direction.symbol) \(direction.displayName): \(action.serialized)"
                self.lastErrorText = nil
            } catch {
                self.appState.statusBanner = error.localizedDescription
                self.lastErrorText = error.localizedDescription
            }
            self.refreshUI()
        }
    }

    private func setupMenu() {
        let menu = NSMenu()

        statusMenuItem.isEnabled = false
        lastGestureMenuItem.isEnabled = false
        menu.addItem(statusMenuItem)
        menu.addItem(lastGestureMenuItem)
        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "Controls & Head HUD...", action: #selector(openControlsSection), keyEquivalent: "")
        settingsItem.target = self
        menu.addItem(settingsItem)

        let prefsItem = NSMenuItem(title: "Preferences...", action: #selector(openPreferencesSection), keyEquivalent: ",")
        prefsItem.target = self
        menu.addItem(prefsItem)

        let infoItem = NSMenuItem(title: "About & Check for Updates...", action: #selector(openInfoSection), keyEquivalent: "")
        infoItem.target = self
        menu.addItem(infoItem)

        let guideItem = NSMenuItem(title: "Welcome Guide...", action: #selector(openOnboardingGuideAction), keyEquivalent: "")
        guideItem.target = self
        menu.addItem(guideItem)

        toggleMenuItem.target = self
        menu.addItem(toggleMenuItem)

        let centerItem = NSMenuItem(title: "Center Coordinates", action: #selector(recenterCoordinates), keyEquivalent: "0")
        centerItem.target = self
        menu.addItem(centerItem)

        let spatialItem = NSMenuItem(title: "Spatial Audio Settings...", action: #selector(openSpatialAudioSettingsAction), keyEquivalent: "")
        spatialItem.target = self
        menu.addItem(spatialItem)

        let mappingsItem = NSMenuItem(title: "Gesture Mappings", action: nil, keyEquivalent: "")
        mappingsItem.submenu = mappingsMenu
        menu.addItem(mappingsItem)

        let sensitivityItem = NSMenuItem(title: "Sensitivity Presets", action: nil, keyEquivalent: "")
        sensitivityItem.submenu = sensitivityMenu
        buildSensitivityMenu()
        menu.addItem(sensitivityItem)

        menu.addItem(.separator())

        let openConfigItem = NSMenuItem(title: "Open Config JSON...", action: #selector(openConfigFile), keyEquivalent: "")
        openConfigItem.target = self
        menu.addItem(openConfigItem)

        let reloadConfigItem = NSMenuItem(title: "Reload Config", action: #selector(reloadConfigAction), keyEquivalent: "r")
        reloadConfigItem.target = self
        menu.addItem(reloadConfigItem)

        let axItem = NSMenuItem(title: "Check Accessibility Permission...", action: #selector(requestAccessibility), keyEquivalent: "")
        axItem.target = self
        menu.addItem(axItem)

        let installCLIItem = NSMenuItem(title: "Install CLI to ~/.local/bin", action: #selector(installCLI), keyEquivalent: "")
        installCLIItem.target = self
        menu.addItem(installCLIItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit Airnod", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusMenu = menu
        statusItem?.menu = menu
    }

    private func buildSensitivityMenu() {
        sensitivityMenu.removeAllItems()
        let presets: [(String, Double)] = [
            ("High (1.8 rad/s — subtle flick)", 1.8),
            ("Medium (2.6 rad/s — default)", 2.6),
            ("Low (3.5 rad/s — strong flick)", 3.5)
        ]
        for (title, threshold) in presets {
            let item = NSMenuItem(title: title, action: #selector(selectSensitivity(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = threshold
            sensitivityMenu.addItem(item)
        }
    }

    private func configureTrackerCallbacks() {
        final class SampleThrottle: @unchecked Sendable {
            private let lock = NSLock()
            private var lastPrint = Date.distantPast
            private var lastUI = Date.distantPast
            func shouldPrint(interval: TimeInterval = 0.1) -> Bool {
                lock.lock()
                defer { lock.unlock() }
                let now = Date()
                guard now.timeIntervalSince(lastPrint) >= interval else { return false }
                lastPrint = now
                return true
            }
            func shouldUpdateUI(interval: TimeInterval = 0.05) -> Bool {
                lock.lock()
                defer { lock.unlock() }
                let now = Date()
                guard now.timeIntervalSince(lastUI) >= interval else { return false }
                lastUI = now
                return true
            }
        }
        let throttle = SampleThrottle()
        let windowFlag = windowOpenFlag
        let onboardingFlag = onboardingTestFlag
        let radToDeg = 180.0 / .pi
        let monitor = isMonitorMode

        let mouseCtrl = mouseController
        mouseCtrl.onClick = { [weak self] label in
            Task { @MainActor in
                guard let self else { return }
                self.appState.lastGestureText = label
                if self.config.preferences.soundFeedback {
                    NSSound(named: "Tink")?.play()
                }
                self.refreshUI()
            }
        }
        mouseCtrl.onDwellProgress = { [weak self] progress in
            guard windowFlag.get() else { return }
            Task { @MainActor in
                self?.appState.telemetry.dwellProgress = progress
            }
        }

        tracker.onSample = { [weak self] sample in
            if !onboardingFlag.get() {
                mouseCtrl.process(sample)
            }
            if monitor && throttle.shouldPrint() {
                let p = String(format: "%+6.1f", sample.pitch * radToDeg)
                let r = String(format: "%+6.1f", sample.roll * radToDeg)
                let y = String(format: "%+6.1f", sample.yaw * radToDeg)
                let rx = String(format: "%+5.2f", sample.worldPitchRate)
                let rz = String(format: "%+5.2f", sample.worldYawRate)
                print("pose(deg) P:\(p) R:\(r) Y:\(y) | rate(rad/s) pitch:\(rx) yaw:\(rz)")
                fflush(stdout)
            }
            guard windowFlag.get(), throttle.shouldUpdateUI() else { return }
            Task { @MainActor in
                guard let self else { return }
                let t = self.appState.telemetry
                t.pitchDeg = sample.pitch * radToDeg
                t.rollDeg = sample.roll * radToDeg
                t.yawDeg = sample.yaw * radToDeg
                t.pitchRate = sample.worldPitchRate
                t.yawRate = sample.worldYawRate
                if !t.hasAutoCentered {
                    t.recenterPose()
                }
            }
        }

        tracker.onConnectionChange = { [weak self] connected in
            if monitor {
                print(connected ? "[AirPods connected]" : "[AirPods disconnected]")
                fflush(stdout)
            }
            Task { @MainActor in
                self?.appState.isAirPodsConnected = connected
                if !connected {
                    self?.appState.telemetry.hasAutoCentered = false
                }
                self?.refreshUI()
            }
        }

        tracker.onError = { [weak self] error in
            if monitor {
                print("[Motion error] \(error.localizedDescription)")
                fflush(stdout)
            }
            Task { @MainActor in
                self?.lastErrorText = error.localizedDescription
                self?.appState.statusBanner = error.localizedDescription
                self?.refreshUI()
            }
        }

        tracker.onGesture = { [weak self] direction, sample in
            if monitor {
                let rate = String(format: "rx=%+.2f rz=%+.2f", sample.rotationX, sample.rotationZ)
                print(">>> GESTURE DETECTED: \(direction.symbol) \(direction.displayName.uppercased()) (\(rate))")
                fflush(stdout)
            }
            Task { @MainActor in
                guard let self else { return }
                if self.appState.isTestingOnboardingTracker {
                    self.appState.lastOnboardingGesture = direction
                    self.appState.onboardingDetectedDirections.insert(direction)
                    self.appState.lastTriggeredDirection = direction
                    NSSound(named: "Tink")?.play()
                    return
                }
                guard !self.config.mouse.enabled else { return }
                let action = self.config.action(for: direction)
                self.appState.lastGestureText = "\(direction.symbol) \(direction.displayName) → \(action.serialized)"
                self.appState.lastTriggeredDirection = direction
                do {
                    try ActionExecutor.execute(action)
                    if self.config.preferences.soundFeedback && action != .none {
                        NSSound(named: "Tink")?.play()
                    }
                    self.lastErrorText = nil
                } catch {
                    self.lastErrorText = error.localizedDescription
                    self.appState.statusBanner = error.localizedDescription
                }
                self.refreshUI()
            }
        }
    }

    private func reloadConfig() {
        do {
            config = try ConfigStore.load()
            tracker.detector.config = config.detector
            mouseController.config = config.mouse
            appState.load(from: config)
            appState.launchAtLogin = (SMAppService.mainApp.status == .enabled)
            lastErrorText = nil
        } catch {
            lastErrorText = error.localizedDescription
        }
        rebuildMappingsMenu()
    }

    private func rebuildMappingsMenu() {
        mappingsMenu.removeAllItems()
        let dirs = config.detector.advancedMode ? GestureDirection.allCases : GestureDirection.cardinalDirections
        for dir in dirs {
            let act = config.action(for: dir).serialized
            let item = NSMenuItem(title: "\(dir.symbol) \(dir.displayName): \(act)", action: nil, keyEquivalent: "")
            item.isEnabled = false
            mappingsMenu.addItem(item)
        }
    }

    private func startTrackingIfPossible() {
        do {
            try tracker.start()
            isTrackingEnabled = true
            lastErrorText = nil
        } catch {
            isTrackingEnabled = false
            lastErrorText = error.localizedDescription
            appState.statusBanner = error.localizedDescription
        }
    }

    private func refreshUI() {
        let motion = HeadMotionTracker.currentStatus()
        appState.isTracking = isTrackingEnabled
        appState.isAirPodsConnected = tracker.isConnected
        appState.accessibilityGranted = ActionExecutor.isAccessibilityGranted(prompt: false)

        let symbolName = isTrackingEnabled ? "headphones" : "headphones.slash"
        if let button = statusItem?.button {
            button.image = NSImage(systemSymbolName: symbolName, accessibilityDescription: "Airnod")
        }

        if let err = lastErrorText {
            statusMenuItem.title = "Status: \(err)"
        } else if !motion.isAvailable {
            statusMenuItem.title = "Status: Waiting for compatible AirPods"
        } else if isTrackingEnabled {
            statusMenuItem.title = tracker.isConnected ? "Status: Active (AirPods Connected)" : "Status: Active (Listening)"
        } else {
            statusMenuItem.title = "Status: Paused"
        }

        lastGestureMenuItem.title = "Last Gesture: \(appState.lastGestureText)"
        toggleMenuItem.title = isTrackingEnabled ? "Pause Tracking" : "Start Tracking"

        for item in sensitivityMenu.items {
            if let value = item.representedObject as? Double {
                item.state = abs(value - config.detector.thresholdRadPerSec) < 0.05 ? .on : .off
            }
        }
    }

    @objc private func openSettingsWindow() {
        if settingsWindow == nil {
            let hosting = NSHostingController(rootView: SettingsView(state: appState))
            let window = NSWindow(contentViewController: hosting)
            window.title = "Airnod"
            window.appearance = NSAppearance(named: .darkAqua)
            window.backgroundColor = NSColor(srgbRed: 49 / 255.0, green: 49 / 255.0, blue: 49 / 255.0, alpha: 1.0)
            window.titlebarAppearsTransparent = true
            window.styleMask = [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView]
            window.setContentSize(NSSize(width: 900, height: 740))
            window.center()
            window.isReleasedWhenClosed = true
            window.delegate = self
            settingsWindow = window
        }

        windowOpenFlag.set(true)
        NSApp.activate(ignoringOtherApps: true)
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func openControlsSection() {
        appState.showOnboarding = false
        appState.selectedSection = .controls
        openSettingsWindow()
    }

    @objc private func openPreferencesSection() {
        appState.showOnboarding = false
        appState.selectedSection = .preferences
        openSettingsWindow()
    }

    @objc private func openInfoSection() {
        appState.showOnboarding = false
        appState.selectedSection = .info
        openSettingsWindow()
    }

    @objc private func openOnboardingGuideAction() {
        openOnboardingGuide()
    }

    private func openOnboardingGuide() {
        appState.onboardingDetectedDirections.removeAll()
        appState.lastOnboardingGesture = nil
        appState.refreshMotionStatus()
        appState.showOnboarding = true
        openSettingsWindow()
    }

    private func completeOnboarding() {
        appState.isTestingOnboardingTracker = false
        appState.hasCompletedOnboarding = true
        appState.showOnboarding = false
        appState.applyChanges()
        if !isTrackingEnabled {
            startTrackingIfPossible()
            refreshUI()
        }
    }

    private func requestMotionAccess() {
        let status = HeadMotionTracker.currentStatus()
        if status.authorizationState == .denied || status.authorizationState == .restricted {
            if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Motion") {
                NSWorkspace.shared.open(url)
            }
        } else {
            startTrackingIfPossible()
            refreshUI()
            if HeadMotionTracker.currentStatus().authorizationState == .notDetermined,
               let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Motion") {
                NSWorkspace.shared.open(url)
            }
        }
        appState.refreshMotionStatus()
    }

    @objc private func toggleTracking() {
        if isTrackingEnabled {
            tracker.stop()
            isTrackingEnabled = false
        } else {
            startTrackingIfPossible()
        }
        refreshUI()
    }

    @objc private func recenterCoordinates() {
        appState.telemetry.recenterPose()
        tracker.detector.reset()
        if config.mouse.enabled {
            mouseController.centerCursorOnMainScreen()
            appState.statusBanner = "Centered head coordinates and mouse cursor"
        } else {
            appState.statusBanner = "Centered head coordinates (P: 0°, Y: 0°)"
        }
        refreshUI()
    }

    @objc private func openSpatialAudioSettingsAction() {
        appState.openSpatialAudioSettings()
    }

    @objc private func selectSensitivity(_ sender: NSMenuItem) {
        guard let value = sender.representedObject as? Double else { return }
        config.detector.thresholdRadPerSec = value
        tracker.detector.config = config.detector
        appState.thresholdRadPerSec = value
        try? ConfigStore.save(config)
        refreshUI()
    }

    @objc private func openConfigFile() {
        let url = ConfigStore.defaultURL
        if !FileManager.default.fileExists(atPath: url.path) {
            try? ConfigStore.save(config, to: url)
        }
        NSWorkspace.shared.open(url)
    }

    @objc private func reloadConfigAction() {
        reloadConfig()
        applyVisibilityPolicy(config.preferences)
        refreshUI()
    }

    @objc private func requestAccessibility() {
        let granted = ActionExecutor.isAccessibilityGranted(prompt: true)
        appState.accessibilityGranted = granted
        let alert = NSAlert()
        alert.messageText = granted ? "Accessibility Permission Granted" : "Accessibility Permission Required"
        alert.informativeText = granted
            ? "Keyboard shortcut actions (key:...) are ready to use."
            : "Enable Airnod in System Settings > Privacy & Security > Accessibility to use key: shortcut actions."
        alert.runModal()
    }

    @objc private func installCLI() {
        let cliSource = Bundle.main.bundleURL
            .appendingPathComponent("Contents/MacOS/airnod")
        let localBin = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".local/bin", isDirectory: true)
        let dest = localBin.appendingPathComponent("airnod")

        let alert = NSAlert()
        do {
            guard FileManager.default.fileExists(atPath: cliSource.path) else {
                throw NSError(domain: "Airnod", code: 1, userInfo: [
                    NSLocalizedDescriptionKey: "Bundled CLI binary not found at \(cliSource.path)."
                ])
            }
            try FileManager.default.createDirectory(at: localBin, withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: dest.path) {
                try FileManager.default.removeItem(at: dest)
            }
            try FileManager.default.createSymbolicLink(at: dest, withDestinationURL: cliSource)
            alert.messageText = "CLI Installed"
            alert.informativeText = "Linked airnod to \(dest.path).\nMake sure ~/.local/bin is in your PATH."
        } catch {
            alert.messageText = "CLI Install Failed"
            alert.informativeText = error.localizedDescription
        }
        alert.runModal()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}

@main
enum AirnodMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
