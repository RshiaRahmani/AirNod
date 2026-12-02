import Foundation
import IHeadActionCore

private struct CLIOptions {
    var command: String = "run"
    var configURL: URL = ConfigStore.defaultURL
    var threshold: Double?
    var cooldown: Double?
    var dryRun: Bool = false
    var verbose: Bool = false
    var invertPitch: Bool = false
    var invertYaw: Bool = false
    var advancedMode: Bool?
    var positional: [String] = []
}

private func printUsage() {
    print("""
    ihead-action — Track AirPods head gestures (up/down/left/right + optional 45° corners) and trigger macOS actions

    USAGE:
      ihead-action [command] [options]

    COMMANDS:
      run                     Start tracking AirPods head gestures and run configured actions (default)
      monitor                 Print live head pitch/roll/yaw, angular rates, and detected gestures
      status                  Check AirPods motion availability and Accessibility permissions
      config [subcommand]     Show or edit gesture-to-action mappings:
                                config                  Print current configuration
                                config init             Write default config to ~/.config/ihead-action/config.json
                                config advanced <on|off> Enable/disable 8-way 45° corner gestures
                                config set <dir> <act>  Bind up|down|left|right|up-left|up-right|down-left|down-right
      test-gesture <dir>      Simulate a gesture and run its action
      help                    Show this help message

    OPTIONS:
      --threshold <rad/s>     Angular velocity threshold for fast flicks (default: 2.6)
      --cooldown <sec>        Minimum seconds between triggers (default: 0.75)
      --config <path>         Path to config JSON file
      --advanced              Enable 8-way 45° corner gesture detection
      --invert-pitch          Flip up/down axis
      --invert-yaw            Flip left/right axis
      --dry-run               Detect gestures without executing actions
      --verbose               Print extra motion/debug logs
      -h, --help              Show help

    ACTION FORMATS:
      system:<cmd>            next-space | prev-space | mission-control | show-desktop | app-expose | ...
      media:<cmd>             play-pause | next-track | prev-track | volume-up | volume-down | mute
      key:<combo>             e.g. cmd+shift+space, ctrl+right, f11
      shortcut:<name>         Run an Apple Shortcuts workflow by name
      shell:<command>         Run a zsh command
      none                    Disable action for this direction
    """)
}

private func parseOptions(_ args: [String]) -> CLIOptions? {
    var opts = CLIOptions()
    var index = 1

    if index < args.count && !args[index].hasPrefix("-") {
        opts.command = args[index]
        index += 1
    }

    while index < args.count {
        let arg = args[index]
        switch arg {
        case "-h", "--help":
            opts.command = "help"
        case "--dry-run":
            opts.dryRun = true
        case "--verbose":
            opts.verbose = true
        case "--invert-pitch":
            opts.invertPitch = true
        case "--invert-yaw":
            opts.invertYaw = true
        case "--advanced":
            opts.advancedMode = true
        case "--threshold":
            index += 1
            guard index < args.count, let val = Double(args[index]) else {
                fputs("Error: --threshold requires a numeric value.\n", stderr)
                return nil
            }
            opts.threshold = val
        case "--cooldown":
            index += 1
            guard index < args.count, let val = Double(args[index]) else {
                fputs("Error: --cooldown requires a numeric value.\n", stderr)
                return nil
            }
            opts.cooldown = val
        case "--config":
            index += 1
            guard index < args.count else {
                fputs("Error: --config requires a file path.\n", stderr)
                return nil
            }
            opts.configURL = URL(fileURLWithPath: args[index])
        default:
            if arg.hasPrefix("-") {
                fputs("Error: Unknown option '\(arg)'.\n", stderr)
                return nil
            }
            opts.positional.append(arg)
        }
        index += 1
    }

    return opts
}

private func loadConfiguredApp(_ opts: CLIOptions) throws -> AppConfig {
    var config = try ConfigStore.load(from: opts.configURL)
    if let t = opts.threshold { config.detector.thresholdRadPerSec = t }
    if let c = opts.cooldown { config.detector.cooldownSeconds = c }
    if opts.invertPitch { config.detector.invertPitch = true }
    if opts.invertYaw { config.detector.invertYaw = true }
    if let adv = opts.advancedMode { config.detector.advancedMode = adv }
    return config
}

private func runStatus() {
    let motion = HeadMotionTracker.currentStatus()
    let ax = ActionExecutor.isAccessibilityGranted(prompt: false)
    print("Headphone Motion Available : \(motion.isAvailable ? "yes" : "no")")
    print("Motion Authorization       : \(motion.authorizationDescription)")
    print("Accessibility Granted      : \(ax ? "yes (keyboard shortcuts enabled)" : "no (required only for key: actions)")")
    print("Config Path                : \(ConfigStore.defaultURL.path)")
}

private func runConfigCommand(_ opts: CLIOptions) throws {
    let sub = opts.positional.first ?? "show"
    switch sub {
    case "show":
        let config = try loadConfiguredApp(opts)
        print("Config file  : \(opts.configURL.path) (\(FileManager.default.fileExists(atPath: opts.configURL.path) ? "exists" : "using defaults"))")
        print("Threshold    : \(config.detector.thresholdRadPerSec) rad/s")
        print("Cooldown     : \(config.detector.cooldownSeconds) s")
        print("Advanced Mode: \(config.detector.advancedMode ? "on (8-way 45° corners)" : "off (4-way)")")
        print("Mappings:")
        let dirs = config.detector.advancedMode ? GestureDirection.allCases : GestureDirection.cardinalDirections
        for dir in dirs {
            print("  \(dir.symbol) \(dir.rawValue.padding(toLength: 10, withPad: " ", startingAt: 0)) -> \(config.action(for: dir).serialized)")
        }
    case "init":
        let config = AppConfig()
        try ConfigStore.save(config, to: opts.configURL)
        print("Wrote default configuration to \(opts.configURL.path)")
    case "advanced":
        guard opts.positional.count >= 2 else {
            fputs("Usage: ihead-action config advanced <on|off>\n", stderr)
            exit(1)
        }
        let val = opts.positional[1].lowercased()
        guard val == "on" || val == "off" || val == "true" || val == "false" else {
            fputs("Usage: ihead-action config advanced <on|off>\n", stderr)
            exit(1)
        }
        var config = try ConfigStore.load(from: opts.configURL)
        config.detector.advancedMode = (val == "on" || val == "true")
        try ConfigStore.save(config, to: opts.configURL)
        print("Advanced Mode (45° corners): \(config.detector.advancedMode ? "on" : "off")")
    case "set":
        guard opts.positional.count >= 3 else {
            fputs("Usage: ihead-action config set <dir> <action>\n", stderr)
            exit(1)
        }
        let dirRaw = opts.positional[1].lowercased()
        guard let direction = GestureDirection(rawValue: dirRaw) else {
            throw ConfigError.invalidDirection(dirRaw)
        }
        let actionRaw = opts.positional[2...].joined(separator: " ")
        let action = try ActionSpec.parse(actionRaw)
        var config = try ConfigStore.load(from: opts.configURL)
        config.setAction(action, for: direction)
        try ConfigStore.save(config, to: opts.configURL)
        print("Updated \(direction.symbol) \(direction.rawValue) -> \(action.serialized)")
    default:
        fputs("Unknown config subcommand '\(sub)'. Use: show | init | advanced | set\n", stderr)
        exit(1)
    }
}

private func runTestGesture(_ opts: CLIOptions) throws {
    guard let dirRaw = opts.positional.first?.lowercased(),
          let direction = GestureDirection(rawValue: dirRaw) else {
        let valid = GestureDirection.allCases.map(\.rawValue).joined(separator: "|")
        fputs("Usage: ihead-action test-gesture <\(valid)>\n", stderr)
        exit(1)
    }
    let config = try loadConfiguredApp(opts)
    let action = config.action(for: direction)
    print("Simulating \(direction.symbol) \(direction.displayName) -> \(action.serialized)\(opts.dryRun ? " [dry-run]" : "")")
    try ActionExecutor.execute(action, dryRun: opts.dryRun)
}

private func runTracking(monitorOnly: Bool, opts: CLIOptions) throws {
    let config = try loadConfiguredApp(opts)
    let detector = GestureDetector(config: config.detector)
    let tracker = HeadMotionTracker(detector: detector)

    let radToDeg = 180.0 / .pi

    if monitorOnly {
        print("Monitoring AirPods head motion (threshold: \(config.detector.thresholdRadPerSec) rad/s, mode: \(config.detector.advancedMode ? "8-way" : "4-way")). Press Ctrl+C to stop.")
    } else {
        print("ihead-action started (threshold: \(config.detector.thresholdRadPerSec) rad/s, cooldown: \(config.detector.cooldownSeconds)s, mode: \(config.detector.advancedMode ? "8-way" : "4-way"))\(opts.dryRun ? " [dry-run]" : "")")
        let dirs = config.detector.advancedMode ? GestureDirection.allCases : GestureDirection.cardinalDirections
        for dir in dirs {
            print("  \(dir.symbol) \(dir.rawValue.padding(toLength: 10, withPad: " ", startingAt: 0)) -> \(config.action(for: dir).serialized)")
        }
        print("Waiting for AirPods head motion... Press Ctrl+C to stop.")
    }

    tracker.onConnectionChange = { connected in
        print(connected ? "[AirPods connected]" : "[AirPods disconnected]")
    }

    tracker.onError = { error in
        fputs("[Motion error] \(error.localizedDescription)\n", stderr)
    }

    if monitorOnly || opts.verbose {
        final class SampleThrottle: @unchecked Sendable {
            private let lock = NSLock()
            private var lastPrint = Date.distantPast
            func shouldPrint(interval: TimeInterval = 0.1) -> Bool {
                lock.lock()
                defer { lock.unlock() }
                let now = Date()
                guard now.timeIntervalSince(lastPrint) >= interval else { return false }
                lastPrint = now
                return true
            }
        }
        let throttle = SampleThrottle()
        tracker.onSample = { sample in
            guard throttle.shouldPrint() else { return }
            let p = String(format: "%+6.1f", sample.pitch * radToDeg)
            let r = String(format: "%+6.1f", sample.roll * radToDeg)
            let y = String(format: "%+6.1f", sample.yaw * radToDeg)
            let rx = String(format: "%+5.2f", sample.rotationX)
            let rz = String(format: "%+5.2f", sample.rotationZ)
            print("pose(deg) P:\(p) R:\(r) Y:\(y) | rate(rad/s) pitch:\(rx) yaw:\(rz)")
        }
    }

    tracker.onGesture = { direction, sample in
        let action = config.action(for: direction)
        let rate = String(format: "rx=%+.2f rz=%+.2f", sample.rotationX, sample.rotationZ)
        if monitorOnly {
            print(">>> GESTURE DETECTED: \(direction.symbol) \(direction.displayName.uppercased()) (\(rate))")
            return
        }
        print("[\(direction.symbol) \(direction.displayName)] -> \(action.serialized)\(opts.dryRun ? " [dry-run]" : "") (\(rate))")
        do {
            try ActionExecutor.execute(action, dryRun: opts.dryRun)
        } catch {
            fputs("[Action error] \(error.localizedDescription)\n", stderr)
        }
    }

    try tracker.start()

    signal(SIGINT) { _ in
        print("\nStopping ihead-action...")
        exit(0)
    }

    RunLoop.main.run()
}

// Entry point
guard let opts = parseOptions(CommandLine.arguments) else {
    exit(1)
}

do {
    switch opts.command {
    case "help":
        printUsage()
    case "status":
        runStatus()
    case "config":
        try runConfigCommand(opts)
    case "test-gesture":
        try runTestGesture(opts)
    case "monitor":
        try runTracking(monitorOnly: true, opts: opts)
    case "run":
        try runTracking(monitorOnly: false, opts: opts)
    default:
        fputs("Unknown command '\(opts.command)'. Run 'ihead-action help' for usage.\n", stderr)
        exit(1)
    }
} catch {
    fputs("Error: \(error.localizedDescription)\n", stderr)
    exit(1)
}
