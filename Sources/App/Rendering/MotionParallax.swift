import CoreMotion
import Foundation
import QuartzCore

/// Tiny camera parallax driven by the gyroscope (±3°, heavily smoothed).
/// On the simulator — or any device without device-motion — it stays silent
/// and the camera simply holds its pose.
@MainActor
final class MotionParallax {
    private let manager = CMMotionManager()
    private var smoothedPitch: Float = 0
    private var smoothedRoll: Float = 0
    private var isRunning = false

    /// Maximum deflection in degrees.
    let maximumAngle: Float = 3

    var isAvailable: Bool { manager.isDeviceMotionAvailable }

    /// Latest smoothed values: (pitch, yaw) in degrees.
    private(set) var pitch: Float = 0
    private(set) var yaw: Float = 0

    func start(onUpdate: @escaping (Float, Float) -> Void) {
        guard manager.isDeviceMotionAvailable, !isRunning else { return }
        isRunning = true
        manager.deviceMotionUpdateInterval = 1.0 / 60.0
        manager.startDeviceMotionUpdates(to: .main) { [weak self] motion, _ in
            guard let self, let motion else { return }
            // Device held at a comfortable reading angle ≈ 0.6 rad of pitch.
            let rawPitch = Float(motion.attitude.pitch) + 0.6
            let rawRoll = Float(motion.attitude.roll)
            let smoothing: Float = 0.08
            self.smoothedPitch += (rawPitch - self.smoothedPitch) * smoothing
            self.smoothedRoll += (rawRoll - self.smoothedRoll) * smoothing

            let scale: Float = 10 // radians → degrees of parallax, clamped below
            self.pitch = max(-self.maximumAngle, min(self.maximumAngle, self.smoothedPitch * scale))
            self.yaw = max(-self.maximumAngle, min(self.maximumAngle, self.smoothedRoll * scale))
            onUpdate(self.pitch, self.yaw)
        }
    }

    func stop() {
        guard isRunning else { return }
        manager.stopDeviceMotionUpdates()
        isRunning = false
        pitch = 0
        yaw = 0
    }

    deinit {
        manager.stopDeviceMotionUpdates()
    }
}
