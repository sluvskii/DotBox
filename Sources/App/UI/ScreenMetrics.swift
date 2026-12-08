import SwiftUI
import UIKit

/// The board fills the whole screen, so the SwiftUI layout above it ignores
/// the safe area and the HUD has to inset itself. A `GeometryProxy` inside an
/// `ignoresSafeArea` region reports zero insets, so the values are read from
/// the active window instead.
@MainActor
enum ScreenMetrics {
    static var safeAreaInsets: EdgeInsets {
        guard let window = UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows)
            .first(where: { $0.isKeyWindow }) ?? UIApplication.shared.connectedScenes
            .compactMap({ $0 as? UIWindowScene })
            .flatMap(\.windows)
            .first
        else {
            return EdgeInsets(top: 47, leading: 0, bottom: 34, trailing: 0)
        }
        let insets = window.safeAreaInsets
        return EdgeInsets(
            top: insets.top,
            leading: insets.left,
            bottom: insets.bottom,
            trailing: insets.right
        )
    }

    /// Top inset with a floor, so the HUD never hides under the status bar.
    static var hudTopInset: CGFloat { max(safeAreaInsets.top, 24) }

    /// Bottom inset with a floor for devices without a home indicator.
    static var hudBottomInset: CGFloat { max(safeAreaInsets.bottom, 12) }
}
