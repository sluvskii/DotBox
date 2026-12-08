import SwiftUI

/// Crisp 2D rendering of a piece: balls with highlights fused by bridges,
/// in the piece's own colour. Used by the dock cards and the victory card.
struct PieceGlyphView: View {
    let pieceID: PieceID
    var ballScale: CGFloat = 0.46
    var bridgeScale: CGFloat = 0.26

    var body: some View {
        Canvas { context, size in
            let definition = PieceCatalog.definition(for: pieceID)
            let cells = definition.baseCells
            guard let maxX = cells.map(\.x).max(), let maxY = cells.map(\.y).max() else { return }
            let columns = CGFloat(maxX + 1)
            let rows = CGFloat(maxY + 1)
            let cell = min(size.width / (columns + 0.25), size.height / (rows + 0.25))
            let originX = (size.width - cell * columns) / 2 + cell / 2
            let originY = (size.height - cell * rows) / 2 + cell / 2

            let base = Color(
                .sRGB,
                red: definition.red,
                green: definition.green,
                blue: definition.blue,
                opacity: 1
            )
            let cellSet = Set(cells)

            func centre(_ cell0: GridCell) -> CGPoint {
                CGPoint(
                    x: originX + CGFloat(cell0.x) * cell,
                    // Board y grows upwards, the canvas grows downwards.
                    y: originY + (rows - 1 - CGFloat(cell0.y)) * cell
                )
            }

            // Bridges first so the balls sit on top of them.
            for cellPoint in cells {
                let right = GridCell(x: cellPoint.x + 1, y: cellPoint.y)
                if cellSet.contains(right) {
                    let a = centre(cellPoint)
                    let b = centre(right)
                    let rect = CGRect(
                        x: a.x, y: a.y - cell * bridgeScale / 2,
                        width: b.x - a.x, height: cell * bridgeScale
                    )
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: cell * bridgeScale / 2),
                        with: .linearGradient(
                            Gradient(colors: [base.opacity(0.95), base.opacity(0.75)]),
                            startPoint: CGPoint(x: rect.minX, y: rect.minY),
                            endPoint: CGPoint(x: rect.minX, y: rect.maxY)
                        )
                    )
                }
                let up = GridCell(x: cellPoint.x, y: cellPoint.y + 1)
                if cellSet.contains(up) {
                    let a = centre(cellPoint)
                    let b = centre(up)
                    let rect = CGRect(
                        x: a.x - cell * bridgeScale / 2, y: b.y,
                        width: cell * bridgeScale, height: a.y - b.y
                    )
                    context.fill(
                        Path(roundedRect: rect, cornerRadius: cell * bridgeScale / 2),
                        with: .linearGradient(
                            Gradient(colors: [base.opacity(0.95), base.opacity(0.75)]),
                            startPoint: CGPoint(x: rect.minX, y: rect.minY),
                            endPoint: CGPoint(x: rect.maxX, y: rect.minY)
                        )
                    )
                }
            }

            for cellPoint in cells {
                let position = centre(cellPoint)
                let radius = cell * ballScale
                let ballRect = CGRect(
                    x: position.x - radius,
                    y: position.y - radius,
                    width: radius * 2,
                    height: radius * 2
                )
                context.fill(
                    Path(ellipseIn: ballRect),
                    with: .radialGradient(
                        Gradient(colors: [
                            base.opacity(1.0),
                            base.opacity(0.92),
                            base.opacity(0.55),
                        ]),
                        center: CGPoint(x: position.x - radius * 0.28, y: position.y - radius * 0.32),
                        startRadius: 0,
                        endRadius: radius * 1.5
                    )
                )
                // Specular dot.
                let highlight = CGRect(
                    x: position.x - radius * 0.52,
                    y: position.y - radius * 0.60,
                    width: radius * 0.52,
                    height: radius * 0.40
                )
                context.fill(Path(ellipseIn: highlight), with: .color(.white.opacity(0.75)))
                // Contact shade at the bottom.
                let shade = CGRect(
                    x: position.x - radius * 0.72,
                    y: position.y + radius * 0.18,
                    width: radius * 1.44,
                    height: radius * 0.70
                )
                context.fill(Path(ellipseIn: shade), with: .color(.black.opacity(0.10)))
            }
        }
        .accessibilityHidden(true)
    }
}
