import Foundation

public enum GestureDirection: String, CaseIterable, Codable, Sendable, CustomStringConvertible {
    case up = "up"
    case upRight = "up-right"
    case right = "right"
    case downRight = "down-right"
    case down = "down"
    case downLeft = "down-left"
    case left = "left"
    case upLeft = "up-left"

    public static let cardinalDirections: [GestureDirection] = [.up, .down, .left, .right]
    public static let diagonalDirections: [GestureDirection] = [.upLeft, .upRight, .downLeft, .downRight]

    public var isDiagonal: Bool {
        switch self {
        case .upRight, .downRight, .downLeft, .upLeft:
            return true
        case .up, .down, .left, .right:
            return false
        }
    }

    public var description: String { rawValue }

    public var displayName: String {
        switch self {
        case .up: return "Up"
        case .upRight: return "Up-Right"
        case .right: return "Right"
        case .downRight: return "Down-Right"
        case .down: return "Down"
        case .downLeft: return "Down-Left"
        case .left: return "Left"
        case .upLeft: return "Up-Left"
        }
    }

    public var symbol: String {
        switch self {
        case .up: return "↑"
        case .upRight: return "↗"
        case .right: return "→"
        case .downRight: return "↘"
        case .down: return "↓"
        case .downLeft: return "↙"
        case .left: return "←"
        case .upLeft: return "↖"
        }
    }
}

public struct HeadMotionSample: Sendable {
    public let timestamp: TimeInterval
    public let pitch: Double
    public let roll: Double
    public let yaw: Double
    public let rotationX: Double
    public let rotationY: Double
    public let rotationZ: Double
    public let gravityX: Double
    public let gravityY: Double
    public let gravityZ: Double

    public init(
        timestamp: TimeInterval,
        pitch: Double,
        roll: Double,
        yaw: Double,
        rotationX: Double,
        rotationY: Double,
        rotationZ: Double,
        gravityX: Double = 0,
        gravityY: Double = 0,
        gravityZ: Double = -1
    ) {
        self.timestamp = timestamp
        self.pitch = pitch
        self.roll = roll
        self.yaw = yaw
        self.rotationX = rotationX
        self.rotationY = rotationY
        self.rotationZ = rotationZ
        self.gravityX = gravityX
        self.gravityY = gravityY
        self.gravityZ = gravityZ
    }

    /// World-vertical yaw angular velocity (positive = turning left), invariant to sensor pitch/roll tilt.
    public var worldYawRate: Double {
        let normSq = gravityX * gravityX + gravityY * gravityY + gravityZ * gravityZ
        guard normSq > 0.01 else { return rotationZ }
        let invNorm = 1.0 / sqrt(normSq)
        let gx = gravityX * invNorm
        let gy = gravityY * invNorm
        let gz = gravityZ * invNorm
        return -(rotationX * gx + rotationY * gy + rotationZ * gz)
    }

    /// Pitch angular velocity with pure horizontal gravity-axis turn removed (eliminates pitch bleed during horizontal turns).
    public var worldPitchRate: Double {
        let normSq = gravityX * gravityX + gravityY * gravityY + gravityZ * gravityZ
        guard normSq > 0.01 else { return rotationX }
        let invNorm = 1.0 / sqrt(normSq)
        let gx = gravityX * invNorm
        let gy = gravityY * invNorm
        let gz = gravityZ * invNorm
        let dot = rotationX * gx + rotationY * gy + rotationZ * gz
        return rotationX - dot * gx
    }
}

public enum MediaCommand: String, CaseIterable, Codable, Sendable {
    case playPause = "play-pause"
    case nextTrack = "next-track"
    case prevTrack = "prev-track"
    case volumeUp = "volume-up"
    case volumeDown = "volume-down"
    case mute = "mute"
}

public enum SystemCommand: String, CaseIterable, Codable, Sendable {
    case nextSpace = "next-space"
    case prevSpace = "prev-space"
    case missionControl = "mission-control"
    case showDesktop = "show-desktop"
    case appExpose = "app-expose"
    case switchApp = "switch-app"
    case nextWindow = "next-window"
    case spotlight = "spotlight"
    case scrollUp = "scroll-up"
    case scrollDown = "scroll-down"
    case browserBack = "back"
    case browserForward = "forward"
    case newTab = "new-tab"
    case closeTab = "close-tab"
    case screenshot = "screenshot"
    case lockScreen = "lock-screen"

    public var displayName: String {
        switch self {
        case .nextSpace: return "Next Desktop / Space"
        case .prevSpace: return "Previous Desktop / Space"
        case .missionControl: return "Mission Control"
        case .showDesktop: return "Show Desktop"
        case .appExpose: return "App Exposé"
        case .switchApp: return "Switch App (Cmd+Tab)"
        case .nextWindow: return "Next Window"
        case .spotlight: return "Spotlight Search"
        case .scrollUp: return "Scroll Up"
        case .scrollDown: return "Scroll Down"
        case .browserBack: return "Back (Cmd+[)"
        case .browserForward: return "Forward (Cmd+])"
        case .newTab: return "New Tab (Cmd+T)"
        case .closeTab: return "Close Tab (Cmd+W)"
        case .screenshot: return "Screenshot (Cmd+Shift+4)"
        case .lockScreen: return "Lock Screen"
        }
    }
}

public enum ActionSpec: Equatable, Sendable {
    case key(String)
    case shell(String)
    case shortcut(String)
    case media(MediaCommand)
    case system(SystemCommand)
    case none

    public static func parse(_ raw: String) throws -> ActionSpec {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty || trimmed == "none" {
            return .none
        }
        guard let colonIndex = trimmed.firstIndex(of: ":") else {
            throw ConfigError.invalidActionFormat(raw)
        }
        let kind = String(trimmed[..<colonIndex]).lowercased()
        let value = String(trimmed[trimmed.index(after: colonIndex)...]).trimmingCharacters(in: .whitespaces)
        guard !value.isEmpty else {
            throw ConfigError.invalidActionFormat(raw)
        }
        switch kind {
        case "key":
            return .key(value)
        case "shell", "cmd":
            return .shell(value)
        case "shortcut":
            return .shortcut(value)
        case "media":
            guard let cmd = MediaCommand(rawValue: value.lowercased()) else {
                throw ConfigError.unknownMediaCommand(value)
            }
            return .media(cmd)
        case "system", "desktop", "mac":
            guard let cmd = SystemCommand(rawValue: value.lowercased()) else {
                throw ConfigError.unknownSystemCommand(value)
            }
            return .system(cmd)
        default:
            throw ConfigError.invalidActionFormat(raw)
        }
    }

    public var serialized: String {
        switch self {
        case .key(let combo): return "key:\(combo)"
        case .shell(let cmd): return "shell:\(cmd)"
        case .shortcut(let name): return "shortcut:\(name)"
        case .media(let media): return "media:\(media.rawValue)"
        case .system(let sys): return "system:\(sys.rawValue)"
        case .none: return "none"
        }
    }
}

extension ActionSpec: Codable {
    public init(from decoder: Decoder) throws {
        let container = try decoder.singleValueContainer()
        let raw = try container.decode(String.self)
        self = try ActionSpec.parse(raw)
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(serialized)
    }
}

public struct GestureDetectorConfig: Codable, Sendable, Equatable {
    /// Minimum angular velocity (rad/s) required to trigger a fast head flick.
    public var thresholdRadPerSec: Double
    /// Minimum time (seconds) between consecutive gesture triggers.
    public var cooldownSeconds: Double
    /// Primary axis angular velocity must exceed secondary axis by this factor (4-way mode).
    public var axisDominanceRatio: Double
    /// Number of consecutive samples above threshold before triggering.
    public var minSustainSamples: Int
    /// Invert pitch axis (up/down).
    public var invertPitch: Bool
    /// Invert yaw axis (left/right).
    public var invertYaw: Bool
    /// Enable 8-way detection with 45-degree diagonal corner actions.
    public var advancedMode: Bool

    public init(
        thresholdRadPerSec: Double = 2.6,
        cooldownSeconds: Double = 0.75,
        axisDominanceRatio: Double = 1.4,
        minSustainSamples: Int = 2,
        invertPitch: Bool = false,
        invertYaw: Bool = false,
        advancedMode: Bool = false
    ) {
        self.thresholdRadPerSec = thresholdRadPerSec
        self.cooldownSeconds = cooldownSeconds
        self.axisDominanceRatio = axisDominanceRatio
        self.minSustainSamples = max(1, minSustainSamples)
        self.invertPitch = invertPitch
        self.invertYaw = invertYaw
        self.advancedMode = advancedMode
    }

    enum CodingKeys: String, CodingKey {
        case thresholdRadPerSec, cooldownSeconds, axisDominanceRatio, minSustainSamples, invertPitch, invertYaw, advancedMode
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.thresholdRadPerSec = try container.decodeIfPresent(Double.self, forKey: .thresholdRadPerSec) ?? 2.6
        self.cooldownSeconds = try container.decodeIfPresent(Double.self, forKey: .cooldownSeconds) ?? 0.75
        self.axisDominanceRatio = try container.decodeIfPresent(Double.self, forKey: .axisDominanceRatio) ?? 1.4
        self.minSustainSamples = max(1, try container.decodeIfPresent(Int.self, forKey: .minSustainSamples) ?? 2)
        self.invertPitch = try container.decodeIfPresent(Bool.self, forKey: .invertPitch) ?? false
        self.invertYaw = try container.decodeIfPresent(Bool.self, forKey: .invertYaw) ?? false
        self.advancedMode = try container.decodeIfPresent(Bool.self, forKey: .advancedMode) ?? false
    }
}

public struct HeadMouseConfig: Codable, Sendable, Equatable {
    public var enabled: Bool
    public var sensitivity: Double
    public var deadzoneRadPerSec: Double
    public var dwellClickEnabled: Bool
    public var dwellSeconds: Double
    public var tiltClickEnabled: Bool
    public var tiltThresholdRadPerSec: Double

    public init(
        enabled: Bool = false,
        sensitivity: Double = 18.0,
        deadzoneRadPerSec: Double = 0.14,
        dwellClickEnabled: Bool = true,
        dwellSeconds: Double = 0.85,
        tiltClickEnabled: Bool = true,
        tiltThresholdRadPerSec: Double = 2.2
    ) {
        self.enabled = enabled
        self.sensitivity = sensitivity
        self.deadzoneRadPerSec = deadzoneRadPerSec
        self.dwellClickEnabled = dwellClickEnabled
        self.dwellSeconds = dwellSeconds
        self.tiltClickEnabled = tiltClickEnabled
        self.tiltThresholdRadPerSec = tiltThresholdRadPerSec
    }
}

public struct AppPreferences: Codable, Sendable, Equatable {
    public var showInDock: Bool
    public var showInMenuBar: Bool
    public var openWindowOnLaunch: Bool
    public var keepRunningWhenClosed: Bool
    public var soundFeedback: Bool
    public var hasCompletedOnboarding: Bool

    public init(
        showInDock: Bool = false,
        showInMenuBar: Bool = true,
        openWindowOnLaunch: Bool = true,
        keepRunningWhenClosed: Bool = true,
        soundFeedback: Bool = false,
        hasCompletedOnboarding: Bool = false
    ) {
        self.showInDock = showInDock
        self.showInMenuBar = (!showInDock && !showInMenuBar) ? true : showInMenuBar
        self.openWindowOnLaunch = openWindowOnLaunch
        self.keepRunningWhenClosed = keepRunningWhenClosed
        self.soundFeedback = soundFeedback
        self.hasCompletedOnboarding = hasCompletedOnboarding
    }

    enum CodingKeys: String, CodingKey {
        case visibility, showInDock, showInMenuBar, openWindowOnLaunch, keepRunningWhenClosed, soundFeedback, hasCompletedOnboarding
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let legacyVis = try container.decodeIfPresent(String.self, forKey: .visibility) {
            switch legacyVis {
            case "dock-only":
                self.showInDock = true
                self.showInMenuBar = false
            case "dock-and-menu-bar":
                self.showInDock = true
                self.showInMenuBar = true
            default:
                self.showInDock = false
                self.showInMenuBar = true
            }
        } else {
            let dock = try container.decodeIfPresent(Bool.self, forKey: .showInDock) ?? false
            let menuBar = try container.decodeIfPresent(Bool.self, forKey: .showInMenuBar) ?? true
            self.showInDock = dock
            self.showInMenuBar = (!dock && !menuBar) ? true : menuBar
        }
        self.openWindowOnLaunch = try container.decodeIfPresent(Bool.self, forKey: .openWindowOnLaunch) ?? true
        self.keepRunningWhenClosed = try container.decodeIfPresent(Bool.self, forKey: .keepRunningWhenClosed) ?? true
        self.soundFeedback = try container.decodeIfPresent(Bool.self, forKey: .soundFeedback) ?? false
        self.hasCompletedOnboarding = try container.decodeIfPresent(Bool.self, forKey: .hasCompletedOnboarding) ?? false
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(showInDock, forKey: .showInDock)
        try container.encode(showInMenuBar, forKey: .showInMenuBar)
        try container.encode(openWindowOnLaunch, forKey: .openWindowOnLaunch)
        try container.encode(keepRunningWhenClosed, forKey: .keepRunningWhenClosed)
        try container.encode(soundFeedback, forKey: .soundFeedback)
        try container.encode(hasCompletedOnboarding, forKey: .hasCompletedOnboarding)
    }
}

public struct AppConfig: Codable, Sendable, Equatable {
    public var detector: GestureDetectorConfig
    public var actions: [String: ActionSpec]
    public var mouse: HeadMouseConfig
    public var preferences: AppPreferences

    public init(
        detector: GestureDetectorConfig = GestureDetectorConfig(),
        actions: [String: ActionSpec] = AppConfig.defaultActions,
        mouse: HeadMouseConfig = HeadMouseConfig(),
        preferences: AppPreferences = AppPreferences()
    ) {
        self.detector = detector
        self.actions = actions
        self.mouse = mouse
        self.preferences = preferences
    }

    enum CodingKeys: String, CodingKey {
        case detector, actions, mouse, preferences
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.detector = try container.decodeIfPresent(GestureDetectorConfig.self, forKey: .detector) ?? GestureDetectorConfig()
        self.actions = try container.decodeIfPresent([String: ActionSpec].self, forKey: .actions) ?? AppConfig.defaultActions
        self.mouse = try container.decodeIfPresent(HeadMouseConfig.self, forKey: .mouse) ?? HeadMouseConfig()
        self.preferences = try container.decodeIfPresent(AppPreferences.self, forKey: .preferences) ?? AppPreferences()
    }

    public static let defaultActions: [String: ActionSpec] = [
        GestureDirection.up.rawValue: .media(.volumeUp),
        GestureDirection.down.rawValue: .media(.volumeDown),
        GestureDirection.left.rawValue: .media(.prevTrack),
        GestureDirection.right.rawValue: .media(.nextTrack)
    ]

    public func action(for direction: GestureDirection) -> ActionSpec {
        actions[direction.rawValue] ?? .none
    }

    public mutating func setAction(_ action: ActionSpec, for direction: GestureDirection) {
        actions[direction.rawValue] = action
    }
}

public enum ConfigError: Error, LocalizedError {
    case invalidActionFormat(String)
    case unknownMediaCommand(String)
    case unknownSystemCommand(String)
    case invalidDirection(String)

    public var errorDescription: String? {
        switch self {
        case .invalidActionFormat(let raw):
            return "Invalid action '\(raw)'. Expected format: system:<cmd>, media:<cmd>, key:<combo>, shell:<command>, shortcut:<name>, or none."
        case .unknownMediaCommand(let cmd):
            let valid = MediaCommand.allCases.map(\.rawValue).joined(separator: ", ")
            return "Unknown media command '\(cmd)'. Valid commands: \(valid)."
        case .unknownSystemCommand(let cmd):
            let valid = SystemCommand.allCases.map(\.rawValue).joined(separator: ", ")
            return "Unknown system command '\(cmd)'. Valid commands: \(valid)."
        case .invalidDirection(let dir):
            let valid = GestureDirection.allCases.map(\.rawValue).joined(separator: ", ")
            return "Invalid direction '\(dir)'. Expected one of: \(valid)."
        }
    }
}

public enum ConfigStore {
    public static var defaultURL: URL {
        let home = FileManager.default.homeDirectoryForCurrentUser
        return home
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("airnod", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    private static var legacyURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".config", isDirectory: true)
            .appendingPathComponent("ihead-action", isDirectory: true)
            .appendingPathComponent("config.json", isDirectory: false)
    }

    public static func load(from url: URL = defaultURL) throws -> AppConfig {
        if !FileManager.default.fileExists(atPath: url.path) && url == defaultURL {
            if FileManager.default.fileExists(atPath: legacyURL.path) {
                try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                try? FileManager.default.copyItem(at: legacyURL, to: url)
            }
        }
        guard FileManager.default.fileExists(atPath: url.path) else {
            return AppConfig()
        }
        let data = try Data(contentsOf: url)
        let decoder = JSONDecoder()
        return try decoder.decode(AppConfig.self, from: data)
    }

    public static func save(_ config: AppConfig, to url: URL = defaultURL) throws {
        let dir = url.deletingLastPathComponent()
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try data.write(to: url, options: .atomic)
    }
}
