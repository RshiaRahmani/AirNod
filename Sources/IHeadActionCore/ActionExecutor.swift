import AppKit
import ApplicationServices
import CoreGraphics
import Foundation

public enum ActionExecutionError: Error, LocalizedError {
    case accessibilityNotGranted
    case invalidKeyCombo(String)
    case unknownKey(String)
    case processFailed(Int32, String)

    public var errorDescription: String? {
        switch self {
        case .accessibilityNotGranted:
            return "Accessibility permission is required to simulate keyboard shortcuts. Grant access in System Settings > Privacy & Security > Accessibility."
        case .invalidKeyCombo(let combo):
            return "Invalid key combination '\(combo)'."
        case .unknownKey(let key):
            return "Unknown key name '\(key)'."
        case .processFailed(let code, let stderr):
            return "Command exited with code \(code): \(stderr)"
        }
    }
}

public enum ActionExecutor {
    public static func isAccessibilityGranted(prompt: Bool = false) -> Bool {
        if prompt {
            let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
            let ax = AXIsProcessTrustedWithOptions(options)
            let post = CGPreflightPostEventAccess()
            if !post {
                _ = CGRequestPostEventAccess()
            }
            return ax || CGPreflightPostEventAccess()
        }
        return AXIsProcessTrusted() || CGPreflightPostEventAccess()
    }

    public static func permissionDetails() -> (ax: Bool, postEvent: Bool) {
        (AXIsProcessTrusted(), CGPreflightPostEventAccess())
    }

    public static func execute(_ action: ActionSpec, dryRun: Bool = false) throws {
        if dryRun { return }

        switch action {
        case .none:
            return
        case .key(let combo):
            try sendKeyCombo(combo)
        case .media(let media):
            sendMediaKey(media)
        case .system(let sys):
            try executeSystemCommand(sys)
        case .shortcut(let name):
            try runProcess("/usr/bin/shortcuts", arguments: ["run", name])
        case .shell(let command):
            try runProcess("/bin/zsh", arguments: ["-c", command])
        }
    }

    private static func runProcess(_ launchPath: String, arguments: [String]) throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: launchPath)
        process.arguments = arguments

        let stderrPipe = Pipe()
        process.standardError = stderrPipe
        process.standardOutput = FileHandle.nullDevice

        try process.run()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            let errData = stderrPipe.fileHandleForReading.readDataToEndOfFile()
            let errText = String(data: errData, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            throw ActionExecutionError.processFailed(process.terminationStatus, errText)
        }
    }

    private static func sendMediaKey(_ command: MediaCommand) {
        let keyCode: Int32
        switch command {
        case .volumeUp: keyCode = 0    // NX_KEYTYPE_SOUND_UP
        case .volumeDown: keyCode = 1  // NX_KEYTYPE_SOUND_DOWN
        case .mute: keyCode = 7        // NX_KEYTYPE_MUTE
        case .playPause: keyCode = 16  // NX_KEYTYPE_PLAY
        case .nextTrack: keyCode = 17  // NX_KEYTYPE_NEXT
        case .prevTrack: keyCode = 18  // NX_KEYTYPE_PREVIOUS
        }

        func postMediaEvent(down: Bool) {
            let flags = NSEvent.ModifierFlags(rawValue: down ? 0xa00 : 0xb00)
            let data1 = Int((keyCode << 16) | (down ? 0xa00 : 0xb00))
            let event = NSEvent.otherEvent(
                with: .systemDefined,
                location: .zero,
                modifierFlags: flags,
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                subtype: 8,
                data1: data1,
                data2: -1
            )
            event?.cgEvent?.post(tap: .cghidEventTap)
        }

        postMediaEvent(down: true)
        postMediaEvent(down: false)
    }

    private static func executeSystemCommand(_ command: SystemCommand) throws {
        switch command {
        case .nextSpace:
            try runProcess("/usr/bin/osascript", arguments: ["-e", "tell application \"System Events\" to key code 124 using control down"])
        case .prevSpace:
            try runProcess("/usr/bin/osascript", arguments: ["-e", "tell application \"System Events\" to key code 123 using control down"])
        case .missionControl:
            if FileManager.default.fileExists(atPath: "/System/Applications/Mission Control.app") {
                try runProcess("/usr/bin/open", arguments: ["-a", "Mission Control"])
            } else {
                try runProcess("/usr/bin/osascript", arguments: ["-e", "tell application \"System Events\" to key code 126 using control down"])
            }
        case .showDesktop:
            try sendKeyCombo("f11")
        case .appExpose:
            try runProcess("/usr/bin/osascript", arguments: ["-e", "tell application \"System Events\" to key code 125 using control down"])
        case .switchApp:
            try sendKeyCombo("cmd+tab")
        case .nextWindow:
            try sendKeyCombo("cmd+`")
        case .spotlight:
            try sendKeyCombo("cmd+space")
        case .scrollUp:
            sendScroll(lines: 6)
        case .scrollDown:
            sendScroll(lines: -6)
        case .browserBack:
            try sendKeyCombo("cmd+[")
        case .browserForward:
            try sendKeyCombo("cmd+]")
        case .newTab:
            try sendKeyCombo("cmd+t")
        case .closeTab:
            try sendKeyCombo("cmd+w")
        case .screenshot:
            try sendKeyCombo("cmd+shift+4")
        case .lockScreen:
            try sendKeyCombo("ctrl+cmd+q")
        }
    }

    private static func sendScroll(lines: Int32) {
        let event = CGEvent(
            scrollWheelEvent2Source: nil,
            units: .line,
            wheelCount: 1,
            wheel1: lines,
            wheel2: 0,
            wheel3: 0
        )
        event?.post(tap: .cghidEventTap)
    }

    public static func parseKeyCombo(_ combo: String) throws -> (keyCode: CGKeyCode, flags: CGEventFlags) {
        let parts = combo
            .lowercased()
            .split(separator: "+")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        guard let keyName = parts.last else {
            throw ActionExecutionError.invalidKeyCombo(combo)
        }

        var flags: CGEventFlags = []
        for modifier in parts.dropLast() {
            switch modifier {
            case "cmd", "command", "super":
                flags.insert(.maskCommand)
            case "shift":
                flags.insert(.maskShift)
            case "opt", "option", "alt":
                flags.insert(.maskAlternate)
            case "ctrl", "control":
                flags.insert(.maskControl)
            case "fn":
                flags.insert(.maskSecondaryFn)
            default:
                throw ActionExecutionError.invalidKeyCombo(combo)
            }
        }

        guard let keyCode = virtualKeyCode(for: keyName) else {
            throw ActionExecutionError.unknownKey(keyName)
        }

        return (keyCode, flags)
    }

    private static func sendKeyCombo(_ combo: String) throws {
        guard isAccessibilityGranted(prompt: false) else {
            throw ActionExecutionError.accessibilityNotGranted
        }

        let (keyCode, flags) = try parseKeyCombo(combo)
        guard let source = CGEventSource(stateID: .hidSystemState),
              let keyDown = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: true),
              let keyUp = CGEvent(keyboardEventSource: source, virtualKey: keyCode, keyDown: false) else {
            throw ActionExecutionError.invalidKeyCombo(combo)
        }

        keyDown.flags = flags
        keyUp.flags = flags

        keyDown.post(tap: .cghidEventTap)
        keyUp.post(tap: .cghidEventTap)
    }

    private static func virtualKeyCode(for key: String) -> CGKeyCode? {
        keyCodeMap[key]
    }

    private static let keyCodeMap: [String: CGKeyCode] = [
        "a": 0x00, "s": 0x01, "d": 0x02, "f": 0x03, "h": 0x04, "g": 0x05, "z": 0x06, "x": 0x07,
        "c": 0x08, "v": 0x09, "b": 0x0B, "q": 0x0C, "w": 0x0D, "e": 0x0E, "r": 0x0F, "y": 0x10,
        "t": 0x11, "1": 0x12, "2": 0x13, "3": 0x14, "4": 0x15, "6": 0x16, "5": 0x17, "=": 0x18,
        "9": 0x19, "7": 0x1A, "-": 0x1B, "8": 0x1C, "0": 0x1D, "]": 0x1E, "o": 0x1F, "u": 0x20,
        "[": 0x21, "i": 0x22, "p": 0x23, "l": 0x25, "j": 0x26, "'": 0x27, "k": 0x28, ";": 0x29,
        "\\": 0x2A, ",": 0x2B, "/": 0x2C, "n": 0x2D, "m": 0x2E, ".": 0x2F, "`": 0x32,
        "return": 0x24, "enter": 0x24, "tab": 0x30, "space": 0x31, "delete": 0x33, "backspace": 0x33,
        "escape": 0x35, "esc": 0x35,
        "f1": 0x7A, "f2": 0x78, "f3": 0x63, "f4": 0x76, "f5": 0x60, "f6": 0x61,
        "f7": 0x62, "f8": 0x64, "f9": 0x65, "f10": 0x6D, "f11": 0x67, "f12": 0x6F,
        "left": 0x7B, "right": 0x7C, "down": 0x7D, "up": 0x7E,
        "home": 0x73, "end": 0x77, "pageup": 0x74, "pagedown": 0x79
    ]
}
