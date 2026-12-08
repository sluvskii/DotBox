import SwiftUI
import UIKit

/// A complete look: case material, studio background and light rig.
struct GameTheme: Identifiable, Hashable {
    enum Kind: String, CaseIterable, Identifiable, Hashable {
        case graphiteStudio
        case warmCeramic
        case midnightSlate

        var id: String { rawValue }
    }

    let kind: Kind
    /// Russian title shown in settings.
    let title: String

    // Case (board) material.
    let caseColor: UIColor
    let caseRoughness: Float
    let caseMetallic: Float
    /// Slightly darker tone used inside the wells.
    let wellTint: UIColor

    // Background behind the RealityView.
    let backgroundTop: Color
    let backgroundBottom: Color
    let backgroundGlow: Color

    // Light rig.
    let keyLightColor: UIColor
    let keyLightIntensity: Float
    let fillLightColor: UIColor
    let fillLightIntensity: Float
    let rimLightColor: UIColor
    let rimLightIntensity: Float
    /// Base-two exponent applied to the procedural image-based light.
    let iblIntensityExponent: Float
    /// Zenith / horizon colours of the procedural studio HDRI.
    let skyTop: UIColor
    let skyHorizon: UIColor
    let skyBottom: UIColor

    let prefersDarkInterface: Bool

    var id: String { kind.rawValue }

    static func == (lhs: GameTheme, rhs: GameTheme) -> Bool { lhs.kind == rhs.kind }
    func hash(into hasher: inout Hasher) { hasher.combine(kind) }

    static let graphiteStudio = GameTheme(
        kind: .graphiteStudio,
        title: "Графитовая студия",
        caseColor: UIColor(red: 0x1A / 255, green: 0x1C / 255, blue: 0x22 / 255, alpha: 1),
        caseRoughness: 0.60,
        caseMetallic: 0.15,
        wellTint: UIColor(red: 0x14 / 255, green: 0x16 / 255, blue: 0x1B / 255, alpha: 1),
        backgroundTop: Color(red: 0.086, green: 0.096, blue: 0.122),
        backgroundBottom: Color(red: 0.035, green: 0.040, blue: 0.055),
        backgroundGlow: Color(red: 0.26, green: 0.30, blue: 0.38),
        keyLightColor: UIColor(red: 1.0, green: 0.94, blue: 0.86, alpha: 1),
        keyLightIntensity: 9400,
        fillLightColor: UIColor(red: 0.74, green: 0.82, blue: 1.0, alpha: 1),
        fillLightIntensity: 2300,
        rimLightColor: UIColor(red: 0.86, green: 0.92, blue: 1.0, alpha: 1),
        rimLightIntensity: 3600,
        iblIntensityExponent: 0.85,
        skyTop: UIColor(red: 0.30, green: 0.34, blue: 0.42, alpha: 1),
        skyHorizon: UIColor(red: 0.16, green: 0.18, blue: 0.23, alpha: 1),
        skyBottom: UIColor(red: 0.07, green: 0.08, blue: 0.10, alpha: 1),
        prefersDarkInterface: true
    )

    static let warmCeramic = GameTheme(
        kind: .warmCeramic,
        title: "Тёплая керамика",
        caseColor: UIColor(red: 0xEC / 255, green: 0xE8 / 255, blue: 0xE1 / 255, alpha: 1),
        caseRoughness: 0.55,
        caseMetallic: 0.04,
        wellTint: UIColor(red: 0xDC / 255, green: 0xD6 / 255, blue: 0xCB / 255, alpha: 1),
        backgroundTop: Color(red: 0.898, green: 0.878, blue: 0.839),
        backgroundBottom: Color(red: 0.776, green: 0.749, blue: 0.702),
        backgroundGlow: Color(red: 1.0, green: 0.98, blue: 0.94),
        keyLightColor: UIColor(red: 1.0, green: 0.96, blue: 0.90, alpha: 1),
        keyLightIntensity: 7200,
        fillLightColor: UIColor(red: 0.95, green: 0.95, blue: 1.0, alpha: 1),
        fillLightIntensity: 1900,
        rimLightColor: UIColor(red: 1.0, green: 0.97, blue: 0.93, alpha: 1),
        rimLightIntensity: 2400,
        iblIntensityExponent: 0.78,
        skyTop: UIColor(red: 0.98, green: 0.96, blue: 0.92, alpha: 1),
        skyHorizon: UIColor(red: 0.88, green: 0.85, blue: 0.80, alpha: 1),
        skyBottom: UIColor(red: 0.62, green: 0.59, blue: 0.55, alpha: 1),
        prefersDarkInterface: false
    )

    static let midnightSlate = GameTheme(
        kind: .midnightSlate,
        title: "Полуночный сланец",
        caseColor: UIColor(red: 0x16 / 255, green: 0x20 / 255, blue: 0x2E / 255, alpha: 1),
        caseRoughness: 0.52,
        caseMetallic: 0.22,
        wellTint: UIColor(red: 0x10 / 255, green: 0x18 / 255, blue: 0x24 / 255, alpha: 1),
        backgroundTop: Color(red: 0.086, green: 0.125, blue: 0.180),
        backgroundBottom: Color(red: 0.035, green: 0.051, blue: 0.078),
        backgroundGlow: Color(red: 0.22, green: 0.38, blue: 0.55),
        keyLightColor: UIColor(red: 0.88, green: 0.93, blue: 1.0, alpha: 1),
        keyLightIntensity: 9000,
        fillLightColor: UIColor(red: 0.64, green: 0.78, blue: 1.0, alpha: 1),
        fillLightIntensity: 2500,
        rimLightColor: UIColor(red: 0.70, green: 0.88, blue: 1.0, alpha: 1),
        rimLightIntensity: 3900,
        iblIntensityExponent: 0.88,
        skyTop: UIColor(red: 0.18, green: 0.28, blue: 0.42, alpha: 1),
        skyHorizon: UIColor(red: 0.10, green: 0.16, blue: 0.25, alpha: 1),
        skyBottom: UIColor(red: 0.04, green: 0.06, blue: 0.10, alpha: 1),
        prefersDarkInterface: true
    )

    static let all: [GameTheme] = [.graphiteStudio, .warmCeramic, .midnightSlate]

    static func theme(for kind: Kind) -> GameTheme {
        all.first { $0.kind == kind } ?? .graphiteStudio
    }

    /// Gradient drawn behind the RealityView (its environment is `.default`,
    /// so the SwiftUI background shows through).
    var backgroundGradient: some ShapeStyle {
        LinearGradient(
            colors: [backgroundTop, backgroundBottom],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    /// Tint used by HUD glass elements.
    var hudTint: Color { prefersDarkInterface ? .white : Color(red: 0.11, green: 0.11, blue: 0.13) }
    var hudSecondary: Color { hudTint.opacity(0.62) }
    var colorScheme: ColorScheme { prefersDarkInterface ? .dark : .light }
}
