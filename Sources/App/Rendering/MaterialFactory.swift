import Foundation
import RealityKit
import UIKit

/// Central place for the look of every surface in the scene.
@MainActor
enum MaterialFactory {

    /// Glossy premium acrylic used by every piece.
    static func acrylic(color: UIColor) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = PhysicallyBasedMaterial.BaseColor(tint: color)
        material.roughness = PhysicallyBasedMaterial.Roughness(floatLiteral: 0.14)
        material.metallic = PhysicallyBasedMaterial.Metallic(floatLiteral: 0.02)
        material.clearcoat = PhysicallyBasedMaterial.Clearcoat(floatLiteral: 0.90)
        material.clearcoatRoughness = PhysicallyBasedMaterial.ClearcoatRoughness(floatLiteral: 0.08)
        material.specular = PhysicallyBasedMaterial.Specular(floatLiteral: 1.0)
        return material
    }

    /// Matte case of the board.
    static func caseMaterial(theme: GameTheme) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        material.baseColor = PhysicallyBasedMaterial.BaseColor(tint: theme.caseColor)
        material.roughness = PhysicallyBasedMaterial.Roughness(floatLiteral: theme.caseRoughness)
        material.metallic = PhysicallyBasedMaterial.Metallic(floatLiteral: theme.caseMetallic)
        material.clearcoat = PhysicallyBasedMaterial.Clearcoat(floatLiteral: 0.12)
        material.clearcoatRoughness = PhysicallyBasedMaterial.ClearcoatRoughness(floatLiteral: 0.55)
        return material
    }

    /// Brushed ring that marks a locked well.
    static func lockedMarker(theme: GameTheme) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        let tint = theme.prefersDarkInterface
            ? UIColor(red: 0.72, green: 0.75, blue: 0.80, alpha: 1)
            : UIColor(red: 0.58, green: 0.57, blue: 0.55, alpha: 1)
        material.baseColor = PhysicallyBasedMaterial.BaseColor(tint: tint)
        material.roughness = PhysicallyBasedMaterial.Roughness(floatLiteral: 0.38)
        material.metallic = PhysicallyBasedMaterial.Metallic(floatLiteral: 0.95)
        return material
    }

    /// Soft glow inside the wells under a floating piece.
    static func ghostGlow(color: UIColor, opacity: Float) -> UnlitMaterial {
        var material = UnlitMaterial(color: color)
        material.blending = .transparent(opacity: PhysicallyBasedMaterial.Opacity(floatLiteral: opacity))
        return material
    }

    /// Bright spark used by the victory burst.
    static func spark(color: UIColor) -> UnlitMaterial {
        var material = UnlitMaterial(color: color)
        material.blending = .transparent(opacity: PhysicallyBasedMaterial.Opacity(floatLiteral: 0.95))
        return material
    }

    static func pieceColor(for pieceID: PieceID) -> UIColor {
        let definition = PieceCatalog.definition(for: pieceID)
        return UIColor(
            red: CGFloat(definition.red),
            green: CGFloat(definition.green),
            blue: CGFloat(definition.blue),
            alpha: 1
        )
    }
}
