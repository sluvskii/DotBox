import SwiftUI

/// Bottom glass dock: every piece still waiting to be placed. Cards support
/// both an instant drag onto the 3D board and a tap that floats the piece.
struct PieceDockView: View {
    @EnvironmentObject private var model: GameViewModel
    let coordinateSpace: String

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text(model.tray.isEmpty ? "Доска собрана" : "Детали")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
                Spacer()
                Text("\(model.tray.count)")
                    .font(.system(size: 13, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 18)
            .padding(.top, 12)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(model.tray, id: \.rawValue) { pieceID in
                        DockCard(pieceID: pieceID, coordinateSpace: coordinateSpace)
                            .environmentObject(model)
                    }
                    if model.tray.isEmpty {
                        Text("Все детали на доске")
                            .font(.system(size: 14, weight: .medium, design: .rounded))
                            .foregroundStyle(.secondary)
                            .frame(height: 76)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 14)
            }
            .frame(height: 104)
        }
        .glassPanel(cornerRadius: 28)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dotbox.dock")
    }
}

private struct DockCard: View {
    @EnvironmentObject private var model: GameViewModel
    let pieceID: PieceID
    let coordinateSpace: String

    @State private var isPressed = false

    private var isHinted: Bool { model.hintPieceID == pieceID }
    private var isActive: Bool { model.activePieceID == pieceID }
    private var isLightTheme: Bool { !model.theme.prefersDarkInterface }

    var body: some View {
        let definition = PieceCatalog.definition(for: pieceID)
        let colour = Color(.sRGB, red: definition.red, green: definition.green, blue: definition.blue, opacity: 1)

        VStack(spacing: 2) {
            PieceGlyphView(pieceID: pieceID)
                .frame(width: 58, height: 52)
            Text(definition.displayName)
                .font(.system(size: 10, weight: .bold, design: .rounded))
                .foregroundStyle(.primary.opacity(0.65))
        }
        .frame(width: 74, height: 76)
        .background(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .fill(colour.opacity(isActive ? 0.34 : (isLightTheme ? 0.24 : 0.14)))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 20, style: .continuous)
                .strokeBorder(
                    isHinted
                        ? (isLightTheme ? Color.black.opacity(0.55) : Color.white.opacity(0.9))
                        : colour.opacity(isActive ? 0.95 : 0.55),
                    lineWidth: isHinted ? 2 : 1
                )
        )
        .scaleEffect(isPressed ? 0.94 : (isHinted ? 1.06 : 1.0))
        .animation(.spring(response: 0.28, dampingFraction: 0.7), value: isPressed)
        .animation(.spring(response: 0.35, dampingFraction: 0.65), value: isHinted)
        .contentShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .onTapGesture {
            model.spawnFromDock(pieceID)
        }
        .gesture(
            DragGesture(minimumDistance: 12, coordinateSpace: .named(coordinateSpace))
                .onChanged { value in
                    isPressed = true
                    model.dragFromDock(pieceID, at: value.location)
                }
                .onEnded { value in
                    isPressed = false
                    model.boardDragEnded(at: value.location)
                }
        )
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isButton)
        .accessibilityLabel("Деталь \(definition.displayName)")
        .accessibilityIdentifier("dotbox.dock.card.\(definition.displayName)")
    }
}
