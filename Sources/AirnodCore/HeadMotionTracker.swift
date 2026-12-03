import CoreMotion
import Foundation

public enum MotionAuthorizationState: String, Sendable, Equatable {
    case notDetermined
    case restricted
    case denied
    case authorized
    case unknown
}

public struct MotionStatus: Sendable {
    public let isAvailable: Bool
    public let authorizationStatus: CMAuthorizationStatus
    public let isActive: Bool

    public var authorizationState: MotionAuthorizationState {
        switch authorizationStatus {
        case .notDetermined: return .notDetermined
        case .restricted: return .restricted
        case .denied: return .denied
        case .authorized: return .authorized
        @unknown default: return .unknown
        }
    }

    public var authorizationDescription: String {
        authorizationState.rawValue
    }
}

public enum HeadMotionError: Error, LocalizedError {
    case deviceMotionUnavailable
    case authorizationDenied

    public var errorDescription: String? {
        switch self {
        case .deviceMotionUnavailable:
            return "Headphone motion tracking is unavailable. Make sure compatible AirPods are connected and macOS Motion permissions are granted."
        case .authorizationDenied:
            return "Motion & Fitness permission was denied. Enable it in System Settings > Privacy & Security > Motion & Fitness."
        }
    }
}

/// Wraps `CMHeadphoneMotionManager` and streams `HeadMotionSample` and detected `GestureDirection` events.
public final class HeadMotionTracker: NSObject, CMHeadphoneMotionManagerDelegate, @unchecked Sendable {
    private let manager = CMHeadphoneMotionManager()
    private let queue: OperationQueue
    private let lock = NSLock()

    public let detector: GestureDetector

    private var _isConnected = false
    public var isConnected: Bool {
        lock.lock()
        defer { lock.unlock() }
        return _isConnected
    }

    public var isTracking: Bool {
        manager.isDeviceMotionActive
    }

    public var onSample: (@Sendable (HeadMotionSample) -> Void)?
    public var onGesture: (@Sendable (GestureDirection, HeadMotionSample) -> Void)?
    public var onConnectionChange: (@Sendable (Bool) -> Void)?
    public var onError: (@Sendable (Error) -> Void)?

    public init(detector: GestureDetector = GestureDetector()) {
        self.detector = detector
        let q = OperationQueue()
        q.name = "com.airnod.motion"
        q.maxConcurrentOperationCount = 1
        self.queue = q
        super.init()
        self.manager.delegate = self
    }

    public static func currentStatus() -> MotionStatus {
        let manager = CMHeadphoneMotionManager()
        return MotionStatus(
            isAvailable: manager.isDeviceMotionAvailable,
            authorizationStatus: CMHeadphoneMotionManager.authorizationStatus(),
            isActive: manager.isDeviceMotionActive
        )
    }

    public func start() throws {
        let auth = CMHeadphoneMotionManager.authorizationStatus()
        if auth == .denied || auth == .restricted {
            throw HeadMotionError.authorizationDenied
        }
        guard manager.isDeviceMotionAvailable else {
            throw HeadMotionError.deviceMotionUnavailable
        }
        guard !manager.isDeviceMotionActive else { return }

        detector.reset()
        manager.startDeviceMotionUpdates(to: queue) { [weak self] motion, error in
            guard let self else { return }
            if let error {
                self.onError?(error)
                return
            }
            guard let motion else { return }

            let sample = HeadMotionSample(
                timestamp: motion.timestamp,
                pitch: motion.attitude.pitch,
                roll: motion.attitude.roll,
                yaw: motion.attitude.yaw,
                rotationX: motion.rotationRate.x,
                rotationY: motion.rotationRate.y,
                rotationZ: motion.rotationRate.z,
                gravityX: motion.gravity.x,
                gravityY: motion.gravity.y,
                gravityZ: motion.gravity.z
            )
            self.onSample?(sample)

            if let gesture = self.detector.process(sample) {
                self.onGesture?(gesture, sample)
            }
        }
    }

    public func stop() {
        if manager.isDeviceMotionActive {
            manager.stopDeviceMotionUpdates()
        }
    }

    public func headphoneMotionManagerDidConnect(_ manager: CMHeadphoneMotionManager) {
        lock.lock()
        _isConnected = true
        lock.unlock()
        onConnectionChange?(true)
    }

    public func headphoneMotionManagerDidDisconnect(_ manager: CMHeadphoneMotionManager) {
        lock.lock()
        _isConnected = false
        lock.unlock()
        onConnectionChange?(false)
    }
}
