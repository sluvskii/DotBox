import RealityKit
import SwiftUI

/// The non-AR RealityKit viewport: a virtual studio camera, no ARKit, no
/// camera permission. All touch handling happens here and is translated into
/// board coordinates by the camera rig.
struct PuzzleRealityView: View {
    @EnvironmentObject private var model: GameViewModel
    let coordinateSpace: String
    let size: CGSize

    @State private var isDragging = false

    var body: some View {
        RealityView { content in
            model.scene.attach(to: &content)
        } update: { _ in
            // Entity state is driven imperatively by the scene controller.
        }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("dotbox.board")
        .accessibilityLabel("Игровое поле DotBox")
        .contentShape(Rectangle())
        .gesture(
            ExclusiveGesture(
                SpatialTapGesture(count: 2, coordinateSpace: .named(coordinateSpace))
                    .onEnded { value in
                        model.boardDoubleTapped(at: value.location)
                    },
                SpatialTapGesture(count: 1, coordinateSpace: .named(coordinateSpace))
                    .onEnded { value in
                        model.boardTapped(at: value.location)
                    }
            )
        )
        .simultaneousGesture(
            DragGesture(minimumDistance: 8, coordinateSpace: .named(coordinateSpace))
                .onChanged { value in
                    model.boardDragChanged(at: value.location, isFirstEvent: !isDragging)
                    isDragging = true
                }
                .onEnded { value in
                    isDragging = false
                    model.boardDragEnded(at: value.location)
                }
        )
        .onAppear {
            model.start(viewSize: size)
        }
        .onChange(of: size) { _, newValue in
            model.scene.updateViewport(size: newValue)
        }
        .onDisappear {
            model.stop()
        }
    }
}
