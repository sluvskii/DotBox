import SwiftUI

/// Difficulty menu, new level, timer and the action buttons.
struct TopHUDView: View {
    @EnvironmentObject private var model: GameViewModel

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Menu {
                    ForEach(Difficulty.allCases) { difficulty in
                        Button {
                            model.newGame(difficulty: difficulty)
                        } label: {
                            Label(difficulty.title, systemImage: difficulty.systemImageName)
                        }
                    }
                } label: {
                    HStack(spacing: 6) {
                        Image(systemName: model.difficulty.systemImageName)
                            .font(.system(size: 13, weight: .semibold))
                        Text(model.difficulty.title)
                            .font(.system(size: 15, weight: .semibold, design: .rounded))
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .opacity(0.6)
                    }
                    .foregroundStyle(.primary)
                    .glassCapsule(horizontal: 14, vertical: 10)
                }
                .accessibilityIdentifier("dotbox.hud.difficulty")

                GlassIconButton(
                    systemName: "sparkles",
                    accessibilityID: "dotbox.hud.newGame",
                    label: "Новый",
                    isProminent: true
                ) {
                    model.newGame()
                }

                Spacer(minLength: 0)

                Text(model.elapsedText)
                    .font(.system(.title3, design: .rounded).monospacedDigit())
                    .fontWeight(.semibold)
                    .foregroundStyle(.primary)
                    .glassCapsule(horizontal: 14, vertical: 8)
                    .accessibilityIdentifier("dotbox.hud.timer")
            }

            HStack(spacing: 10) {
                GlassIconButton(
                    systemName: "arrow.uturn.backward",
                    accessibilityID: "dotbox.hud.undo",
                    label: "Отмена",
                    isDisabled: !model.canUndo
                ) {
                    model.undo()
                }

                GlassIconButton(
                    systemName: "lightbulb.max",
                    accessibilityID: "dotbox.hud.hint",
                    label: "Подсказка"
                ) {
                    model.requestHint()
                }

                Spacer(minLength: 0)

                HStack(spacing: 6) {
                    Image(systemName: "square.grid.3x3.fill")
                        .font(.system(size: 12, weight: .semibold))
                        .opacity(0.65)
                    Text("\(model.game.board.filledCellCount)/55")
                        .font(.system(size: 14, weight: .semibold, design: .rounded).monospacedDigit())
                }
                .foregroundStyle(.primary)
                .glassCapsule(horizontal: 12, vertical: 8)
                .accessibilityIdentifier("dotbox.hud.progress")

                GlassIconButton(
                    systemName: "slider.horizontal.3",
                    accessibilityID: "dotbox.hud.settings"
                ) {
                    model.showSettings = true
                }
            }
        }
    }
}
