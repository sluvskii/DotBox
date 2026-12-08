import SwiftUI

/// Appears while a piece floats in the player's hand: rotate, 3D flip and
/// "back to the tray".
struct FloatingControlsView: View {
    @EnvironmentObject private var model: GameViewModel

    var body: some View {
        HStack(spacing: 12) {
            controlButton(
                systemName: "rotate.right",
                title: "90°",
                identifier: "dotbox.float.rotate"
            ) {
                model.rotateActive()
            }

            controlButton(
                systemName: "arrow.triangle.2.circlepath",
                title: "3D",
                identifier: "dotbox.float.flip"
            ) {
                model.flipActive()
            }

            controlButton(
                systemName: "arrow.down.to.line",
                title: "В лоток",
                identifier: "dotbox.float.tray"
            ) {
                model.returnActiveToTray()
            }
        }
        .transition(.scale(scale: 0.86).combined(with: .opacity))
    }

    private func controlButton(
        systemName: String,
        title: String,
        identifier: String,
        action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            VStack(spacing: 3) {
                Image(systemName: systemName)
                    .font(.system(size: 18, weight: .semibold))
                Text(title)
                    .font(.system(size: 11, weight: .semibold, design: .rounded))
            }
            .frame(width: 66, height: 52)
            .foregroundStyle(.primary)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.3), radius: 16, x: 0, y: 8)
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
    }
}
