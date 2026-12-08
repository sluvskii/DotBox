import SwiftUI

/// Shared glass treatment used by every HUD element.
struct GlassCapsule: ViewModifier {
    var horizontal: CGFloat = 14
    var vertical: CGFloat = 9

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, horizontal)
            .padding(.vertical, vertical)
            .background(.ultraThinMaterial, in: Capsule(style: .continuous))
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.white.opacity(0.16), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.28), radius: 14, x: 0, y: 8)
    }
}

struct GlassPanel: ViewModifier {
    var cornerRadius: CGFloat = 28

    func body(content: Content) -> some View {
        content
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.14), lineWidth: 1)
            )
            .shadow(color: .black.opacity(0.32), radius: 22, x: 0, y: 12)
    }
}

extension View {
    func glassCapsule(horizontal: CGFloat = 14, vertical: CGFloat = 9) -> some View {
        modifier(GlassCapsule(horizontal: horizontal, vertical: vertical))
    }

    func glassPanel(cornerRadius: CGFloat = 28) -> some View {
        modifier(GlassPanel(cornerRadius: cornerRadius))
    }
}

/// Round glass button with an SF Symbol.
struct GlassIconButton: View {
    let systemName: String
    let accessibilityID: String
    var label: String? = nil
    var isProminent: Bool = false
    var isDisabled: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                Image(systemName: systemName)
                    .font(.system(size: 16, weight: .semibold))
                if let label {
                    Text(label)
                        .font(.system(size: 15, weight: .semibold, design: .rounded))
                }
            }
            .frame(minWidth: label == nil ? 22 : nil, minHeight: 22)
            .foregroundStyle(isDisabled ? AnyShapeStyle(Color.secondary.opacity(0.5)) : AnyShapeStyle(.primary))
            .glassCapsule(horizontal: label == nil ? 12 : 16, vertical: 10)
            .overlay(
                Capsule(style: .continuous)
                    .strokeBorder(Color.accentColor.opacity(isProminent ? 0.65 : 0), lineWidth: 1.5)
            )
        }
        .buttonStyle(.plain)
        .disabled(isDisabled)
        .accessibilityIdentifier(accessibilityID)
    }
}
