import Foundation

/// Detects fast directional head flicks (up, down, left, right) from `HeadMotionSample` streams.
public final class GestureDetector: @unchecked Sendable {
    public var config: GestureDetectorConfig {
        didSet {
            lock.lock()
            defer { lock.unlock() }
            if config.minSustainSamples < 1 {
                config.minSustainSamples = 1
            }
        }
    }

    private let lock = NSLock()
    private var lastTriggerTime: TimeInterval = -.infinity
    private var armed: Bool = true
    private var candidateDirection: GestureDirection?
    private var candidateCount: Int = 0

    public init(config: GestureDetectorConfig = GestureDetectorConfig()) {
        self.config = config
    }

    public func reset() {
        lock.lock()
        defer { lock.unlock() }
        lastTriggerTime = -.infinity
        armed = true
        candidateDirection = nil
        candidateCount = 0
    }

    /// Processes a new motion sample and returns a `GestureDirection` when a fast flick is detected.
    public func process(_ sample: HeadMotionSample) -> GestureDirection? {
        lock.lock()
        defer { lock.unlock() }

        let pitchRate = config.invertPitch ? -sample.rotationX : sample.rotationX
        let yawRate = config.invertYaw ? -sample.rotationZ : sample.rotationZ

        let absPitch = abs(pitchRate)
        let absYaw = abs(yawRate)
        let peakRate = max(absPitch, absYaw)

        // Require angular velocity to settle below re-arm threshold before allowing another trigger.
        // This prevents the return-to-center motion from firing the opposite direction.
        let rearmThreshold = config.thresholdRadPerSec * 0.45
        if !armed {
            if peakRate <= rearmThreshold && (sample.timestamp - lastTriggerTime) >= config.cooldownSeconds {
                armed = true
            } else {
                candidateDirection = nil
                candidateCount = 0
                return nil
            }
        }

        if (sample.timestamp - lastTriggerTime) < config.cooldownSeconds {
            candidateDirection = nil
            candidateCount = 0
            return nil
        }

        let detected: GestureDirection?
        if absPitch >= config.thresholdRadPerSec && absPitch >= absYaw * config.axisDominanceRatio {
            detected = pitchRate > 0 ? .up : .down
        } else if absYaw >= config.thresholdRadPerSec && absYaw >= absPitch * config.axisDominanceRatio {
            detected = yawRate > 0 ? .left : .right
        } else {
            detected = nil
        }

        guard let direction = detected else {
            candidateDirection = nil
            candidateCount = 0
            return nil
        }

        if candidateDirection == direction {
            candidateCount += 1
        } else {
            candidateDirection = direction
            candidateCount = 1
        }

        if candidateCount >= config.minSustainSamples {
            lastTriggerTime = sample.timestamp
            armed = false
            candidateDirection = nil
            candidateCount = 0
            return direction
        }

        return nil
    }
}
