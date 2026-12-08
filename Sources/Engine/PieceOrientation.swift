import Foundation

/// One deduplicated orientation of a piece (normalized cells + representative transform).
public struct OrientedShape: Hashable, Sendable {
    /// Normalized cells (min x = 0, min y = 0), sorted by (y, x).
    public let cells: [GridCell]
    public let rotation: Int
    public let isFlipped: Bool
    public let width: Int
    public let height: Int

    public init(cells: [GridCell], rotation: Int, isFlipped: Bool) {
        self.cells = cells
        self.rotation = rotation
        self.isFlipped = isFlipped
        let size = PieceOrientation.boundingBoxSize(cells: cells)
        self.width = size.width
        self.height = size.height
    }
}

/// Pure orientation math: 4 rotations × optional X-mirror, deduplicated.
public enum PieceOrientation {
    /// Oriented, normalized cells for `rotation` (0...3) and `isFlipped`.
    /// Mirror is applied first (x → −x), then `rotation` × 90° CCW steps
    /// `(x, y) → (−y, x)`, then translation so min x = 0, min y = 0.
    public static func orientedCells(for definition: PieceDefinition, rotation: Int, isFlipped: Bool) -> [GridCell] {
        let normalizedRotation = ((rotation % 4) + 4) % 4
        var transformed: [GridCell] = []
        transformed.reserveCapacity(definition.baseCells.count)
        for cell in definition.baseCells {
            var x = cell.x
            var y = cell.y
            if isFlipped { x = -x }
            for _ in 0..<normalizedRotation {
                let nx = -y
                let ny = x
                x = nx
                y = ny
            }
            transformed.append(GridCell(x: x, y: y))
        }
        return normalize(transformed)
    }

    /// All unique orientations (1 for O4/X5, up to 8 for asymmetric pieces).
    public static func uniqueOrientations(for definition: PieceDefinition) -> [OrientedShape] {
        var seen: Set<[GridCell]> = []
        var result: [OrientedShape] = []
        for flipped in [false, true] {
            for rotation in 0..<4 {
                let cells = orientedCells(for: definition, rotation: rotation, isFlipped: flipped)
                if seen.insert(cells).inserted {
                    result.append(OrientedShape(cells: cells, rotation: rotation, isFlipped: flipped))
                }
            }
        }
        return result
    }

    public static func boundingBoxSize(cells: [GridCell]) -> (width: Int, height: Int) {
        guard let minX = cells.map(\.x).min(),
              let maxX = cells.map(\.x).max(),
              let minY = cells.map(\.y).min(),
              let maxY = cells.map(\.y).max() else {
            return (0, 0)
        }
        return (maxX - minX + 1, maxY - minY + 1)
    }

    static func normalize(_ cells: [GridCell]) -> [GridCell] {
        guard let minX = cells.map(\.x).min(),
              let minY = cells.map(\.y).min() else { return [] }
        let shifted = cells.map { GridCell(x: $0.x - minX, y: $0.y - minY) }
        return shifted.sorted { ($0.y, $0.x) < ($1.y, $1.x) }
    }
}

/// A concrete placement of a piece on the board.
public struct PiecePlacement: Hashable, Sendable {
    public let pieceID: PieceID
    public let origin: GridCell
    public let rotation: Int
    public let isFlipped: Bool

    public init(pieceID: PieceID, origin: GridCell, rotation: Int, isFlipped: Bool) {
        self.pieceID = pieceID
        self.origin = origin
        self.rotation = ((rotation % 4) + 4) % 4
        self.isFlipped = isFlipped
    }

    /// Absolute board cells occupied by this placement.
    public var cells: [GridCell] {
        let definition = PieceCatalog.definition(for: pieceID)
        let oriented = PieceOrientation.orientedCells(for: definition, rotation: rotation, isFlipped: isFlipped)
        return oriented.map { $0 + origin }
    }

    public var occupiedCells: Set<GridCell> { Set(cells) }

    public var width: Int {
        PieceOrientation.boundingBoxSize(cells: PieceOrientation.orientedCells(for: PieceCatalog.definition(for: pieceID), rotation: rotation, isFlipped: isFlipped)).width
    }

    public var height: Int {
        PieceOrientation.boundingBoxSize(cells: PieceOrientation.orientedCells(for: PieceCatalog.definition(for: pieceID), rotation: rotation, isFlipped: isFlipped)).height
    }
}
