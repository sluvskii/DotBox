import SwiftUI

/// Victory card: appears 0.7 s after the ripple so the board can shine first.
struct VictoryCardView: View {
    @EnvironmentObject private var model: GameViewModel

    var body: some View {
        ZStack {
            Color.black.opacity(0.28)
                .ignoresSafeArea()
                .onTapGesture { }

            VStack(spacing: 18) {
                HStack(spacing: 10) {
                    ForEach(Array(PieceCatalog.all.prefix(5)), id: \.id) { definition in
                        PieceGlyphView(pieceID: definition.id)
                            .frame(width: 34, height: 30)
                    }
                }
                .padding(.top, 4)

                Text("Собрано!")
                    .font(.system(size: 28, weight: .bold, design: .rounded))

                HStack(spacing: 26) {
                    stat(title: "Время", value: model.elapsedText)
                    stat(title: "Ходы", value: "\(model.moveCount)")
                    stat(title: "Уровень", value: model.difficulty.title)
                }

                Button {
                    model.newGame()
                } label: {
                    Text("Следующий уровень")
                        .font(.system(size: 17, weight: .semibold, design: .rounded))
                        .frame(maxWidth: .infinity)
                        .frame(height: 52)
                        .background(
                            RoundedRectangle(cornerRadius: 18, style: .continuous)
                                .fill(Color.accentColor.opacity(0.92))
                        )
                        .foregroundStyle(Color.black.opacity(0.85))
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("dotbox.victory.next")

                Button {
                    model.showVictory = false
                } label: {
                    Text("Остаться на доске")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("dotbox.victory.stay")
            }
            .padding(24)
            .frame(maxWidth: 340)
            .glassPanel(cornerRadius: 32)
            .padding(.horizontal, 28)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dotbox.victory.card")
    }

    private func stat(title: String, value: String) -> some View {
        VStack(spacing: 4) {
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
            Text(title)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.secondary)
        }
    }
}
