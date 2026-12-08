import SwiftUI

@MainActor
struct ContentView: View {
    @StateObject private var model = GameViewModel()

    static let boardSpace = "dotbox.board.space"

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                background
                    .ignoresSafeArea()

                PuzzleRealityView(coordinateSpace: Self.boardSpace, size: proxy.size)
                    .ignoresSafeArea()

                VStack(spacing: 0) {
                    TopHUDView()
                        .padding(.horizontal, 16)
                        .padding(.top, proxy.safeAreaInsets.top + 6)

                    Spacer(minLength: 0)

                    if let message = model.statusMessage {
                        Text(message)
                            .font(.system(size: 14, weight: .semibold, design: .rounded))
                            .glassCapsule(horizontal: 16, vertical: 9)
                            .padding(.bottom, 10)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                            .accessibilityIdentifier("dotbox.status")
                    }

                    if model.activePieceID != nil {
                        FloatingControlsView()
                            .padding(.bottom, 12)
                    }

                    PieceDockView(coordinateSpace: Self.boardSpace)
                        .padding(.horizontal, 12)
                        .padding(.bottom, max(proxy.safeAreaInsets.bottom, 14))
                }
                .animation(.spring(response: 0.38, dampingFraction: 0.78), value: model.activePieceID)
                .animation(.easeInOut(duration: 0.25), value: model.statusMessage)

                if model.showVictory {
                    VictoryCardView()
                        .transition(.opacity.combined(with: .scale(scale: 0.92)))
                        .zIndex(10)
                }
            }
            .coordinateSpace(name: Self.boardSpace)
            .environmentObject(model)
            .sheet(isPresented: $model.showSettings) {
                SettingsSheet()
                    .environmentObject(model)
            }
            .preferredColorScheme(model.theme.colorScheme)
            .animation(.easeInOut(duration: 0.35), value: model.themeKind)
        }
        .ignoresSafeArea()
    }

    private var background: some View {
        ZStack {
            LinearGradient(
                colors: [model.theme.backgroundTop, model.theme.backgroundBottom],
                startPoint: .top,
                endPoint: .bottom
            )
            RadialGradient(
                colors: [model.theme.backgroundGlow.opacity(0.35), .clear],
                center: UnitPoint(x: 0.28, y: 0.18),
                startRadius: 0,
                endRadius: 520
            )
        }
    }
}

#Preview {
    ContentView()
}
