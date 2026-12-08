import Foundation
import simd

/// The virtual product-shot camera: a long lens (30–35° FOV) looking down at
/// the board from a shallow angle. The same maths drives both the RealityKit
/// camera transform and the touch ray used for picking, so the piece always
/// sits exactly under the finger.
struct CameraRig {
    /// Vertical field of view in degrees.
    var fieldOfView: Float = 32
    /// Tilt away from vertical, in degrees.
    var tilt: Float = 14
    /// Extra parallax offsets (degrees) coming from CoreMotion.
    var parallaxPitch: Float = 0
    var parallaxYaw: Float = 0
    /// Where the camera aims; shifted forward so the board sits above centre.
    var target: SIMD3<Float> = .zero
    var distance: Float = 0.9
    var aspect: Float = 0.46

    static let up = SIMD3<Float>(0, 1, 0)

    /// Fits the whole case into the viewport with room for HUD and dock.
    static func fitted(viewSize: SIMD2<Float>, verticalFill: Float = 0.74, verticalAnchor: Float = 0.455) -> CameraRig {
        var rig = CameraRig()
        rig.aspect = viewSize.x > 0 && viewSize.y > 0 ? viewSize.x / viewSize.y : 0.46
        let tiltRadians = rig.tilt * .pi / 180
        let halfFov = rig.fieldOfView * 0.5 * .pi / 180

        let halfDepth = BoardGeometry.caseHalfDepth * cos(tiltRadians) + BoardGeometry.caseHeight * sin(tiltRadians)
        let halfWidth = BoardGeometry.caseHalfWidth

        let verticalDistance = halfDepth / (tan(halfFov) * verticalFill)
        let halfFovHorizontal = atan(tan(halfFov) * rig.aspect)
        let horizontalDistance = halfWidth / (tan(halfFovHorizontal) * 0.86)
        rig.distance = max(verticalDistance, horizontalDistance)

        // Shift the aim point so the board is centred slightly above the middle
        // of the screen, leaving space for the dock.
        let offset = tan(halfFov) * rig.distance * (1 - 2 * verticalAnchor)
        rig.target = SIMD3<Float>(0, 0, offset / max(0.2, cos(tiltRadians)))
        return rig
    }

    /// Camera position in world space, including the motion parallax.
    var position: SIMD3<Float> {
        let tiltRadians = (tilt + parallaxPitch) * .pi / 180
        let yawRadians = parallaxYaw * .pi / 180
        let direction = SIMD3<Float>(
            sin(yawRadians) * sin(tiltRadians),
            cos(tiltRadians),
            cos(yawRadians) * sin(tiltRadians)
        )
        return target + simd_normalize(direction) * distance
    }

    var forward: SIMD3<Float> { simd_normalize(target - position) }

    var right: SIMD3<Float> {
        let candidate = simd_cross(forward, CameraRig.up)
        let length = simd_length(candidate)
        return length > 1e-5 ? candidate / length : SIMD3<Float>(1, 0, 0)
    }

    var trueUp: SIMD3<Float> { simd_cross(right, forward) }

    /// Ray direction through a point in view coordinates (points, origin top-left).
    func rayDirection(at point: SIMD2<Float>, viewSize: SIMD2<Float>) -> SIMD3<Float> {
        guard viewSize.x > 0, viewSize.y > 0 else { return forward }
        let ndcX = (point.x / viewSize.x) * 2 - 1
        let ndcY = 1 - (point.y / viewSize.y) * 2
        let tanV = tan(fieldOfView * 0.5 * .pi / 180)
        let tanH = tanV * (viewSize.x / viewSize.y)
        return simd_normalize(forward + right * (ndcX * tanH) + trueUp * (ndcY * tanV))
    }

    /// Intersection of the touch ray with a horizontal plane.
    func intersection(of point: SIMD2<Float>, viewSize: SIMD2<Float>, planeHeight: Float) -> SIMD3<Float>? {
        let origin = position
        let direction = rayDirection(at: point, viewSize: viewSize)
        guard abs(direction.y) > 1e-6 else { return nil }
        let t = (planeHeight - origin.y) / direction.y
        guard t > 0 else { return nil }
        return origin + direction * t
    }

    /// Projects a world point back to view coordinates (points, top-left origin).
    func project(_ worldPoint: SIMD3<Float>, viewSize: SIMD2<Float>) -> SIMD2<Float>? {
        let relative = worldPoint - position
        let z = simd_dot(relative, forward)
        guard z > 1e-5 else { return nil }
        let x = simd_dot(relative, right)
        let y = simd_dot(relative, trueUp)
        let tanV = tan(fieldOfView * 0.5 * .pi / 180)
        let tanH = tanV * (viewSize.x / viewSize.y)
        let ndcX = (x / z) / tanH
        let ndcY = (y / z) / tanV
        return SIMD2<Float>((ndcX + 1) * 0.5 * viewSize.x, (1 - ndcY) * 0.5 * viewSize.y)
    }
}
