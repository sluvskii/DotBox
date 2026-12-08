import CoreGraphics
import Foundation
import RealityKit
import UIKit

/// Renders a studio HDRI in memory (sky gradient + two soft boxes + a warm
/// bounce) and turns it into a RealityKit `EnvironmentResource`. Nothing is
/// loaded from disk, so the app ships without any image assets.
@MainActor
enum EnvironmentMapBuilder {

    private static var cache: [GameTheme.Kind: EnvironmentResource] = [:]

    /// Image-based light for a theme, or `nil` when the device refuses to
    /// build one (the scene then relies on its three-point light rig).
    static func environment(for theme: GameTheme) -> EnvironmentResource? {
        if let cached = cache[theme.kind] { return cached }
        guard let image = equirectangularImage(for: theme) else { return nil }
        guard let resource = try? EnvironmentResource(
            equirectangular: image,
            withName: "DotBoxStudio-\(theme.kind.rawValue)"
        ) else {
            return nil
        }
        cache[theme.kind] = resource
        return resource
    }

    /// 1024 × 512 equirectangular studio map.
    static func equirectangularImage(for theme: GameTheme, width: Int = 1024, height: Int = 512) -> CGImage? {
        let sky = components(of: theme.skyTop)
        let horizon = components(of: theme.skyHorizon)
        let ground = components(of: theme.skyBottom)

        // Two rectangular soft boxes: a warm key above-left, a cool fill right.
        struct SoftBox {
            let azimuth: Float      // radians, 0 = −z
            let elevation: Float    // radians, +π/2 = zenith
            let width: Float
            let height: Float
            let colour: SIMD3<Float>
            let intensity: Float
        }
        let keyColour = components(of: theme.keyLightColor)
        let fillColour = components(of: theme.fillLightColor)
        let boxes = [
            SoftBox(azimuth: -0.95, elevation: 0.95, width: 0.70, height: 0.45, colour: keyColour, intensity: 5.4),
            SoftBox(azimuth: 1.55, elevation: 0.55, width: 0.85, height: 0.38, colour: fillColour, intensity: 2.1),
            SoftBox(azimuth: 2.95, elevation: 0.25, width: 1.10, height: 0.30, colour: fillColour, intensity: 1.1),
        ]

        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        for y in 0..<height {
            // v = 0 at the zenith, 1 at the nadir.
            let v = (Float(y) + 0.5) / Float(height)
            let elevation = (0.5 - v) * .pi            // +π/2 … −π/2
            let skyBlend = MeshMath.smoothstep(0.0, 0.55, max(0, elevation) / (.pi / 2))
            let groundBlend = MeshMath.smoothstep(0.0, 0.5, max(0, -elevation) / (.pi / 2))

            for x in 0..<width {
                let u = (Float(x) + 0.5) / Float(width)
                let azimuth = (u * 2 - 1) * .pi

                var colour = mix(horizon, sky, skyBlend)
                colour = mix(colour, ground, groundBlend)

                for box in boxes {
                    var deltaAzimuth = azimuth - box.azimuth
                    while deltaAzimuth > .pi { deltaAzimuth -= 2 * .pi }
                    while deltaAzimuth < -.pi { deltaAzimuth += 2 * .pi }
                    let deltaElevation = elevation - box.elevation
                    let nx = deltaAzimuth / box.width
                    let ny = deltaElevation / box.height
                    // Rounded rectangular falloff keeps the reflection crisp
                    // in the middle and feathered at the edges.
                    let distance = pow(abs(nx), 4) + pow(abs(ny), 4)
                    let falloff = 1 - MeshMath.smoothstep(0.35, 1.0, distance)
                    if falloff > 0 {
                        colour += box.colour * (box.intensity * falloff)
                    }
                }

                let index = (y * width + x) * 4
                pixels[index + 0] = encode(colour.x)
                pixels[index + 1] = encode(colour.y)
                pixels[index + 2] = encode(colour.z)
                pixels[index + 3] = 255
            }
        }

        let colourSpace = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(pixels) as CFData) else { return nil }
        return CGImage(
            width: width,
            height: height,
            bitsPerComponent: 8,
            bitsPerPixel: 32,
            bytesPerRow: width * 4,
            space: colourSpace,
            bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
            provider: provider,
            decode: nil,
            shouldInterpolate: true,
            intent: .defaultIntent
        )
    }

    // MARK: - Helpers

    private static func components(of color: UIColor) -> SIMD3<Float> {
        var red: CGFloat = 0, green: CGFloat = 0, blue: CGFloat = 0, alpha: CGFloat = 0
        color.getRed(&red, green: &green, blue: &blue, alpha: &alpha)
        return SIMD3<Float>(Float(red), Float(green), Float(blue))
    }

    private static func mix(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ t: Float) -> SIMD3<Float> {
        a + (b - a) * t
    }

    private static func encode(_ value: Float) -> UInt8 {
        // Soft shoulder so the soft boxes stay bright without banding.
        let tone = value / (1 + value * 0.42)
        return UInt8(max(0, min(255, tone * 255 + 0.5)))
    }
}
