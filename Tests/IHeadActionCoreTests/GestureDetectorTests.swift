import XCTest
@testable import IHeadActionCore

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

    func testActionSpecParsingAndSerialization() throws {
        XCTAssertEqual(try ActionSpec.parse("media:play-pause"), .media(.playPause))
        XCTAssertEqual(try ActionSpec.parse("key:cmd+shift+space"), .key("cmd+shift+space"))
        XCTAssertEqual(try ActionSpec.parse("shell:open -a Safari"), .shell("open -a Safari"))
        XCTAssertEqual(try ActionSpec.parse("shortcut:Toggle Focus"), .shortcut("Toggle Focus"))
        XCTAssertEqual(try ActionSpec.parse("none"), .none)

        XCTAssertThrowsError(try ActionSpec.parse("invalid"))
        XCTAssertThrowsError(try ActionSpec.parse("media:unknown-cmd"))
    }

    func testKeyComboParsing() throws {
        let parsed = try ActionExecutor.parseKeyCombo("cmd+shift+space")
        XCTAssertEqual(parsed.keyCode, 0x31)
        XCTAssertTrue(parsed.flags.contains(.maskCommand))
        XCTAssertTrue(parsed.flags.contains(.maskShift))

        XCTAssertThrowsError(try ActionExecutor.parseKeyCombo("cmd+notakey"))
    }
}
