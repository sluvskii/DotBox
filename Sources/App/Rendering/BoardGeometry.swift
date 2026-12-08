import Foundation
import simd

/// Scene-space metrics of the physical board. One cell is 3 cm, so the whole
/// gadget is roughly 20 × 38 cm — real-world units keep PBR lighting sane.
enum BoardGeometry {
    static let cellSize: Float = 0.03

    static var columns: Int { PieceCatalog.boardWidth }
    static var rows: Int { PieceCatalog.boardHeight }

    /// Radius of a concave well on the top surface.
    static let wellRadius: Float = 0.44 * cellSize
    /// Depth of a well measured from the top surface.
    static let wellDepth: Float = 0.24 * cellSize
    /// Radius of a piece ball.
    static let ballRadius: Float = 0.45 * cellSize
    /// Radius of the bridges that fuse neighbouring balls together.
    static let bridgeRadius: Float = 0.26 * cellSize

    /// Flat frame around the play area.
    static let frameMargin: Float = 0.80 * cellSize
    /// How far the case extends below the top surface.
    static let caseHeight: Float = 0.70 * cellSize

    /// Ball centre height when the piece rests in its wells.
    static let seatHeight: Float = -0.15 * cellSize
    /// Ball centre height while a piece floats in the player's hand.
    static let floatHeight: Float = 0.92 * cellSize
    /// Extra vertical offset so the finger never covers the piece.
    static let fingerLift: Float = 0.75 * cellSize

    static var playHalfWidth: Float { Float(columns) * cellSize * 0.5 }
    static var playHalfDepth: Float { Float(rows) * cellSize * 0.5 }
    static var caseHalfWidth: Float { playHalfWidth + frameMargin }
    static var caseHalfDepth: Float { playHalfDepth + frameMargin }

    /// Centre of a board cell in scene space (board +y maps to scene −z).
    static func position(of cell: GridCell, height: Float = 0) -> SIMD3<Float> {
        SIMD3<Float>(
            (Float(cell.x) - Float(columns - 1) * 0.5) * cellSize,
            height,
            -(Float(cell.y) - Float(rows - 1) * 0.5) * cellSize
        )
    }

    /// Centre of a cell expressed in continuous (fractional) board coordinates.
    static func position(boardX: Float, boardY: Float, height: Float = 0) -> SIMD3<Float> {
        SIMD3<Float>(
            (boardX - Float(columns - 1) * 0.5) * cellSize,
            height,
            -(boardY - Float(rows - 1) * 0.5) * cellSize
        )
    }

    /// Inverse of `position(boardX:boardY:)`.
    static func boardCoordinates(of position: SIMD3<Float>) -> SIMD2<Float> {
        SIMD2<Float>(
            position.x / cellSize + Float(columns - 1) * 0.5,
            -position.z / cellSize + Float(rows - 1) * 0.5
        )
    }

    /// Nearest grid cell for a scene position (may fall outside the board).
    static func nearestCell(to position: SIMD3<Float>) -> GridCell {
        let coords = boardCoordinates(of: position)
        return GridCell(x: Int(coords.x.rounded()), y: Int(coords.y.rounded()))
    }

    /// Local offsets of a piece's balls around its bounding-box centre.
    static func ballOffsets(for cells: [GridCell]) -> [SIMD3<Float>] {
        let centre = boundingBoxCentre(of: cells)
        return cells.map {
            SIMD3<Float>(
                (Float($0.x) - centre.x) * cellSize,
                0,
                -(Float($0.y) - centre.y) * cellSize
            )
        }
    }

    /// Geometric centre of the bounding box of a set of cells, in cell units.
    static func boundingBoxCentre(of cells: [GridCell]) -> SIMD2<Float> {
        guard let minX = cells.map(\.x).min(),
              let maxX = cells.map(\.x).max(),
              let minY = cells.map(\.y).min(),
              let maxY = cells.map(\.y).max() else { return .zero }
        return SIMD2<Float>(Float(minX + maxX) * 0.5, Float(minY + maxY) * 0.5)
    }

    /// Scene position of the pivot (bbox centre) of a placement.
    static func pivotPosition(for placement: PiecePlacement, height: Float) -> SIMD3<Float> {
        let centre = boundingBoxCentre(of: placement.cells)
        return position(boardX: centre.x, boardY: centre.y, height: height)
    }

    /// Orientation of a piece: 90° steps around +Y, flip = 180° around +Z.
    static func orientation(rotation: Int, isFlipped: Bool) -> simd_quatf {
        let yaw = simd_quatf(angle: Float(rotation) * .pi / 2, axis: SIMD3<Float>(0, 1, 0))
        let flip = simd_quatf(angle: isFlipped ? .pi : 0, axis: SIMD3<Float>(0, 0, 1))
        return yaw * flip
    }

    /// Placement that puts the piece's bounding-box centre closest to `point`.
    static func placement(for pieceID: PieceID, rotation: Int, isFlipped: Bool, pivotAt point: SIMD3<Float>) -> PiecePlacement {
        let definition = PieceCatalog.definition(for: pieceID)
        let cells = PieceOrientation.orientedCells(for: definition, rotation: rotation, isFlipped: isFlipped)
        let localCentre = boundingBoxCentre(of: cells)
        let coords = boardCoordinates(of: point)
        let originX = Int((coords.x - localCentre.x).rounded())
        let originY = Int((coords.y - localCentre.y).rounded())
        return PiecePlacement(
            pieceID: pieceID,
            origin: GridCell(x: originX, y: originY),
            rotation: rotation,
            isFlipped: isFlipped
        )
    }
}
