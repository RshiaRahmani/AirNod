import XCTest
@testable import AirnodCore

final class GestureDetectorTests: XCTestCase {
    func testDetectsUpDownLeftRightFlicks() {
        let config = GestureDetectorConfig(
            thresholdRadPerSec: 2.5,
            cooldownSeconds: 0.5,
            axisDominanceRatio: 1.4,
            minSustainSamples: 2
        )
        let detector = GestureDetector(config: config)

        func sample(_ t: TimeInterval, rx: Double = 0, rz: Double = 0) -> HeadMotionSample {
            HeadMotionSample(timestamp: t, pitch: 0, roll: 0, yaw: 0, rotationX: rx, rotationY: 0, rotationZ: rz)
        }

        // Single spike should not trigger when minSustainSamples == 2
        XCTAssertNil(detector.process(sample(0.00, rx: 3.2)))
        // Second consecutive sample triggers .up
        XCTAssertEqual(detector.process(sample(0.02, rx: 3.4)), .up)

        // Return-to-center negative spike during cooldown & before rearm should NOT trigger .down
        XCTAssertNil(detector.process(sample(0.10, rx: -3.5)))
        XCTAssertNil(detector.process(sample(0.12, rx: -3.2)))

        // Calm sample after cooldown rearms the detector
        XCTAssertNil(detector.process(sample(0.60, rx: 0.1)))

        // Now fast .down flick triggers
        XCTAssertNil(detector.process(sample(0.70, rx: -3.0)))
        XCTAssertEqual(detector.process(sample(0.72, rx: -3.1)), .down)

        // Rearm and test .left / .right
        XCTAssertNil(detector.process(sample(1.30, rx: 0.0, rz: 0.0)))
        XCTAssertNil(detector.process(sample(1.40, rz: 3.0)))
        XCTAssertEqual(detector.process(sample(1.42, rz: 3.2)), .left)

        XCTAssertNil(detector.process(sample(2.00, rz: 0.0)))
        XCTAssertNil(detector.process(sample(2.10, rz: -3.1)))
        XCTAssertEqual(detector.process(sample(2.12, rz: -3.3)), .right)
    }

    func testDetectsEightWay45DegreeCornersInAdvancedMode() {
        let config = GestureDetectorConfig(
            thresholdRadPerSec: 2.5,
            cooldownSeconds: 0.5,
            minSustainSamples: 2,
            advancedMode: true
        )
        let detector = GestureDetector(config: config)

        func sample(_ t: TimeInterval, rx: Double = 0, rz: Double = 0) -> HeadMotionSample {
            HeadMotionSample(timestamp: t, pitch: 0, roll: 0, yaw: 0, rotationX: rx, rotationY: 0, rotationZ: rz)
        }

        // Up-Right: rx > 0, rz < 0 (45 deg)
        XCTAssertNil(detector.process(sample(0.00, rx: 2.1, rz: -2.1)))
        XCTAssertEqual(detector.process(sample(0.02, rx: 2.2, rz: -2.2)), .upRight)

        // Rearm and test Up-Left: rx > 0, rz > 0
        XCTAssertNil(detector.process(sample(0.60, rx: 0, rz: 0)))
        XCTAssertNil(detector.process(sample(0.70, rx: 2.1, rz: 2.1)))
        XCTAssertEqual(detector.process(sample(0.72, rx: 2.2, rz: 2.2)), .upLeft)

        // Rearm and test Down-Left: rx < 0, rz > 0
        XCTAssertNil(detector.process(sample(1.30, rx: 0, rz: 0)))
        XCTAssertNil(detector.process(sample(1.40, rx: -2.1, rz: 2.1)))
        XCTAssertEqual(detector.process(sample(1.42, rx: -2.2, rz: 2.2)), .downLeft)

        // Rearm and test Down-Right: rx < 0, rz < 0
        XCTAssertNil(detector.process(sample(2.00, rx: 0, rz: 0)))
        XCTAssertNil(detector.process(sample(2.10, rx: -2.1, rz: -2.1)))
        XCTAssertEqual(detector.process(sample(2.12, rx: -2.2, rz: -2.2)), .downRight)

        // Cardinal direction still works in Advanced Mode
        XCTAssertNil(detector.process(sample(2.70, rx: 0, rz: 0)))
        XCTAssertNil(detector.process(sample(2.80, rx: 3.0, rz: 0)))
        XCTAssertEqual(detector.process(sample(2.82, rx: 3.1, rz: 0)), .up)

        // Slight vertical bleed (~24 deg) on a rightward flick stays .right (not .upRight)
        XCTAssertNil(detector.process(sample(3.40, rx: 0, rz: 0)))
        XCTAssertNil(detector.process(sample(3.50, rx: 1.1, rz: -2.5)))
        XCTAssertEqual(detector.process(sample(3.52, rx: 1.1, rz: -2.5)), .right)

        // Pure horizontal right turn while AirPods sit tilted 25 deg cancels pitch bleed via gravity
        let tiltAngle = 25.0 * .pi / 180.0
        let gx = sin(tiltAngle)
        let gz = -cos(tiltAngle)
        let omegaRight = 3.0 // rotation around +gravity (right turn)
        let tiltedRightSample = { (t: TimeInterval) in
            HeadMotionSample(
                timestamp: t,
                pitch: 0,
                roll: 0,
                yaw: 0,
                rotationX: omegaRight * gx,
                rotationY: 0,
                rotationZ: omegaRight * gz,
                gravityX: gx,
                gravityY: 0,
                gravityZ: gz
            )
        }
        XCTAssertNil(detector.process(sample(4.10, rx: 0, rz: 0)))
        XCTAssertNil(detector.process(tiltedRightSample(4.20)))
        XCTAssertEqual(detector.process(tiltedRightSample(4.22)), .right)
    }

    func testActionSpecParsingAndSerialization() throws {
        XCTAssertEqual(try ActionSpec.parse("media:play-pause"), .media(.playPause))
        XCTAssertEqual(try ActionSpec.parse("system:next-space"), .system(.nextSpace))
        XCTAssertEqual(try ActionSpec.parse("key:cmd+shift+space"), .key("cmd+shift+space"))
        XCTAssertEqual(try ActionSpec.parse("shell:open -a Safari"), .shell("open -a Safari"))
        XCTAssertEqual(try ActionSpec.parse("shortcut:Toggle Focus"), .shortcut("Toggle Focus"))
        XCTAssertEqual(try ActionSpec.parse("none"), .none)

        XCTAssertThrowsError(try ActionSpec.parse("invalid"))
        XCTAssertThrowsError(try ActionSpec.parse("media:unknown-cmd"))
        XCTAssertThrowsError(try ActionSpec.parse("system:unknown-cmd"))
    }

    func testKeyComboParsing() throws {
        let parsed = try ActionExecutor.parseKeyCombo("cmd+shift+space")
        XCTAssertEqual(parsed.keyCode, 0x31)
        XCTAssertTrue(parsed.flags.contains(.maskCommand))
        XCTAssertTrue(parsed.flags.contains(.maskShift))

        XCTAssertThrowsError(try ActionExecutor.parseKeyCombo("cmd+notakey"))
    }

    func testAppConfigPreferencesRoundTripAndDefaults() throws {
        let legacyJSON = """
        {
          "actions": { "up": "media:volume-up" },
          "detector": { "thresholdRadPerSec": 2.4 }
        }
        """.data(using: .utf8)!

        let decodedLegacy = try JSONDecoder().decode(AppConfig.self, from: legacyJSON)
        XCTAssertEqual(decodedLegacy.preferences, AppPreferences())
        XCTAssertFalse(decodedLegacy.detector.advancedMode)

        var custom = AppConfig()
        custom.preferences = AppPreferences(
            showInDock: true,
            showInMenuBar: false,
            openWindowOnLaunch: false,
            keepRunningWhenClosed: false,
            soundFeedback: true,
            hasCompletedOnboarding: true
        )
        let data = try JSONEncoder().encode(custom)
        let roundTripped = try JSONDecoder().decode(AppConfig.self, from: data)
        XCTAssertEqual(roundTripped.preferences, custom.preferences)
        XCTAssertTrue(roundTripped.preferences.showInDock)
        XCTAssertFalse(roundTripped.preferences.showInMenuBar)
        XCTAssertTrue(roundTripped.preferences.hasCompletedOnboarding)

        let legacyDockJSON = """
        {
          "preferences": { "showInDock": true }
        }
        """.data(using: .utf8)!
        let decodedLegacyDock = try JSONDecoder().decode(AppConfig.self, from: legacyDockJSON)
        XCTAssertTrue(decodedLegacyDock.preferences.showInDock)
        XCTAssertTrue(decodedLegacyDock.preferences.showInMenuBar)
    }
}
