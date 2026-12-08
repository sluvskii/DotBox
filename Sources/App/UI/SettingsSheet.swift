import SwiftUI

/// Theme, sound and haptics.
struct SettingsSheet: View {
    @EnvironmentObject private var model: GameViewModel
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack {
                Text("Настройки")
                    .font(.system(size: 22, weight: .bold, design: .rounded))
                Spacer()
                Button {
                    dismiss()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 14, weight: .bold))
                        .frame(width: 30, height: 30)
                        .background(.ultraThinMaterial, in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("dotbox.settings.close")
            }

            VStack(alignment: .leading, spacing: 12) {
                Text("Оформление")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)

                ForEach(GameTheme.all) { theme in
                    Button {
                        model.themeKind = theme.kind
                    } label: {
                        HStack(spacing: 14) {
                            RoundedRectangle(cornerRadius: 10, style: .continuous)
                                .fill(Color(theme.caseColor))
                                .frame(width: 42, height: 32)
                                .overlay(
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .strokeBorder(Color.white.opacity(0.2), lineWidth: 1)
                                )
                                .overlay(
                                    Circle()
                                        .fill(Color.black.opacity(0.35))
                                        .frame(width: 9, height: 9)
                                        .offset(x: -8)
                                )
                            Text(theme.title)
                                .font(.system(size: 16, weight: .medium, design: .rounded))
                            Spacer()
                            if model.themeKind == theme.kind {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(Color.accentColor)
                            }
                        }
                        .padding(.vertical, 6)
                        .padding(.horizontal, 10)
                        .background(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .fill(Color.primary.opacity(model.themeKind == theme.kind ? 0.08 : 0.0))
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("dotbox.settings.theme.\(theme.kind.rawValue)")
                }
            }

            VStack(spacing: 14) {
                Toggle(isOn: $model.soundEnabled) {
                    Label("Звук", systemImage: "speaker.wave.2.fill")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                }
                .accessibilityIdentifier("dotbox.settings.sound")

                Toggle(isOn: $model.hapticsEnabled) {
                    Label("Вибрация", systemImage: "iphone.radiowaves.left.and.right")
                        .font(.system(size: 16, weight: .medium, design: .rounded))
                }
                .accessibilityIdentifier("dotbox.settings.haptics")
            }

            Button {
                model.restartLevel()
                dismiss()
            } label: {
                Label("Начать уровень заново", systemImage: "arrow.counterclockwise")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .frame(maxWidth: .infinity)
                    .frame(height: 46)
                    .background(
                        RoundedRectangle(cornerRadius: 16, style: .continuous)
                            .fill(Color.primary.opacity(0.08))
                    )
            }
            .buttonStyle(.plain)
            .accessibilityIdentifier("dotbox.settings.restart")

            Spacer(minLength: 0)
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dotbox.settings.sheet")
        .presentationDetents([.height(480)])
        .presentationDragIndicator(.visible)
        .presentationBackground(.ultraThinMaterial)
    }
}
