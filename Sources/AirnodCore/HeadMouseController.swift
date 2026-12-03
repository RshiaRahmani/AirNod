import AppKit
import CoreGraphics
import Foundation

/// Converts AirPods head motion into macOS mouse cursor movement and head-tilt / dwell clicks.
public final class HeadMouseController: @unchecked Sendable {
    public var config: HeadMouseConfig {
        didSet {
            lock.lock()
            defer { lock.unlock() }
            if config.dwellSeconds < 0.2 { config.dwellSeconds = 0.2 }
        }
    }

    public var onClick: (@Sendable (String) -> Void)?
    public var onDwellProgress: (@Sendable (Double) -> Void)?

    private let lock = NSLock()
    private var lastSampleTime: TimeInterval?
    private var lastClickTime: TimeInterval = -.infinity
    private var tiltArmed: Bool = true

    private var dwellAnchor: CGPoint?
    private var dwellStartTime: TimeInterval?
    private var hasMovedSinceClick: Bool = false

    public init(config: HeadMouseConfig = HeadMouseConfig()) {
        self.config = config
    }

    public func reset() {
        lock.lock()
        defer { lock.unlock() }
        lastSampleTime = nil
        lastClickTime = -.infinity
        tiltArmed = true
        dwellAnchor = nil
        dwellStartTime = nil
        hasMovedSinceClick = false
        onDwellProgress?(0)
    }

    public func centerCursorOnMainScreen() {
        guard ActionExecutor.isAccessibilityGranted(prompt: false) else { return }
        let mainBounds = CGDisplayBounds(CGMainDisplayID())
        let centerPoint = CGPoint(x: mainBounds.midX, y: mainBounds.midY)
        if let moveEvent = CGEvent(
            mouseEventSource: nil,
            mouseType: .mouseMoved,
            mouseCursorPosition: centerPoint,
            mouseButton: .left
        ) {
            moveEvent.post(tap: .cghidEventTap)
        }
        reset()
    }

    public func process(_ sample: HeadMotionSample) {
        lock.lock()
        let cfg = config
        let prevTime = lastSampleTime
        lastSampleTime = sample.timestamp
        lock.unlock()

        guard cfg.enabled else { return }
        guard ActionExecutor.isAccessibilityGranted(prompt: false) else { return }

        let dt = min(max((prevTime.map { sample.timestamp - $0 } ?? 0.016), 0.002), 0.05)

        // Gravity-stabilized head turn & pitch: turning right is negative worldYawRate -> +X on screen
        // Head pitch: tilting up is positive worldPitchRate -> -Y on Quartz screen
        let rawVx = -sample.worldYawRate
        let rawVy = -sample.worldPitchRate

        let vx = applyDeadzone(rawVx, deadzone: cfg.deadzoneRadPerSec)
        let vy = applyDeadzone(rawVy, deadzone: cfg.deadzoneRadPerSec)

        var currentPos = CGEvent(source: nil)?.location ?? CGPoint(x: 500, y: 500)

        if vx != 0 || vy != 0 {
            let speedGain = cfg.sensitivity * 38.0
            let dx = signum(vx) * pow(abs(vx), 1.15) * speedGain * dt
            let dy = signum(vy) * pow(abs(vy), 1.15) * speedGain * dt

            let bounds = combinedQuartzScreenBounds()
            let nextX = min(max(currentPos.x + dx, bounds.minX + 1), bounds.maxX - 1)
            let nextY = min(max(currentPos.y + dy, bounds.minY + 1), bounds.maxY - 1)
            let nextPoint = CGPoint(x: nextX, y: nextY)

            if let moveEvent = CGEvent(
                mouseEventSource: nil,
                mouseType: .mouseMoved,
                mouseCursorPosition: nextPoint,
                mouseButton: .left
            ) {
                moveEvent.post(tap: .cghidEventTap)
            }
            currentPos = nextPoint
        }

        // 1. Head Tilt Click (Roll left = Left Click, Roll right = Right Click)
        if cfg.tiltClickEnabled {
            handleTiltClick(sample: sample, at: currentPos, threshold: cfg.tiltThresholdRadPerSec)
        }

        // 2. Dwell Click (Hold cursor steady over target)
        if cfg.dwellClickEnabled {
            handleDwellClick(timestamp: sample.timestamp, at: currentPos, dwellSeconds: cfg.dwellSeconds)
        } else {
            onDwellProgress?(0)
        }
    }

    private func handleTiltClick(sample: HeadMotionSample, at point: CGPoint, threshold: Double) {
        lock.lock()
        let absRoll = abs(sample.rotationY)
        if !tiltArmed {
            if absRoll < threshold * 0.45 && (sample.timestamp - lastClickTime) >= 0.55 {
                tiltArmed = true
            }
            lock.unlock()
            return
        }

        guard (sample.timestamp - lastClickTime) >= 0.55 else {
            lock.unlock()
            return
        }

        if absRoll >= threshold {
            let isRightClick = sample.rotationY > 0
            lastClickTime = sample.timestamp
            tiltArmed = false
            hasMovedSinceClick = false
            dwellStartTime = nil
            lock.unlock()

            performClick(at: point, rightButton: isRightClick)
            onClick?(isRightClick ? "Right Click (Head Tilt)" : "Left Click (Head Tilt)")
            onDwellProgress?(0)
            return
        }
        lock.unlock()
    }

    private func handleDwellClick(timestamp: TimeInterval, at point: CGPoint, dwellSeconds: Double) {
        lock.lock()
        defer { lock.unlock() }

        guard let anchor = dwellAnchor else {
            dwellAnchor = point
            dwellStartTime = timestamp
            return
        }

        let dist = hypot(point.x - anchor.x, point.y - anchor.y)
        if dist > 14.0 {
            dwellAnchor = point
            dwellStartTime = timestamp
            hasMovedSinceClick = true
            onDwellProgress?(0)
            return
        }

        guard hasMovedSinceClick, let start = dwellStartTime else {
            onDwellProgress?(0)
            return
        }

        let elapsed = timestamp - start
        let progress = min(max(elapsed / dwellSeconds, 0), 1)
        onDwellProgress?(progress)

        if elapsed >= dwellSeconds && (timestamp - lastClickTime) >= 0.6 {
            lastClickTime = timestamp
            hasMovedSinceClick = false
            dwellStartTime = nil
            lock.unlock()
            performClick(at: point, rightButton: false)
            onClick?("Left Click (Dwell)")
            onDwellProgress?(0)
            lock.lock()
        }
    }

    private func performClick(at point: CGPoint, rightButton: Bool) {
        let downType: CGEventType = rightButton ? .rightMouseDown : .leftMouseDown
        let upType: CGEventType = rightButton ? .rightMouseUp : .leftMouseUp
        let button: CGMouseButton = rightButton ? .right : .left

        let down = CGEvent(mouseEventSource: nil, mouseType: downType, mouseCursorPosition: point, mouseButton: button)
        let up = CGEvent(mouseEventSource: nil, mouseType: upType, mouseCursorPosition: point, mouseButton: button)
        down?.post(tap: .cghidEventTap)
        up?.post(tap: .cghidEventTap)
    }

    private func applyDeadzone(_ value: Double, deadzone: Double) -> Double {
        let mag = abs(value)
        guard mag > deadzone else { return 0 }
        return signum(value) * (mag - deadzone)
    }

    private func signum(_ value: Double) -> Double {
        value >= 0 ? 1.0 : -1.0
    }

    private func combinedQuartzScreenBounds() -> CGRect {
        var count: UInt32 = 0
        CGGetActiveDisplayList(0, nil, &count)
        guard count > 0 else {
            return CGDisplayBounds(CGMainDisplayID())
        }
        var displays = [CGDirectDisplayID](repeating: 0, count: Int(count))
        CGGetActiveDisplayList(count, &displays, &count)
        return displays.reduce(CGRect.null) { acc, id in
            acc.union(CGDisplayBounds(id))
        }
    }
}
