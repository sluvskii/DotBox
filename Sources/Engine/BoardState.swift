import Foundation

/// Why a placement was refused.
public enum PlacementRejection: Sendable, Hashable {
    case outOfBounds
    case overlaps(Set<PieceID>)
    case pieceAlreadyPlaced
    case pieceIsLocked
}

/// Mutable board: which piece occupies which cell, plus locked (start) pieces.
public struct BoardState: Sendable, Hashable {
    public static let width = PieceCatalog.boardWidth
    public static let height = PieceCatalog.boardHeight
    public static let cellCount = PieceCatalog.totalCells

    /// `cells[y * width + x]` → owning piece, or `nil` when empty.
    private var cells: [PieceID?]
    private var placementsByPiece: [PieceID: PiecePlacement]
    public private(set) var lockedPieceIDs: Set<PieceID>

    public init(lockedPieceIDs: Set<PieceID> = []) {
        self.cells = Array(repeating: nil, count: BoardState.cellCount)
        self.placementsByPiece = [:]
        self.lockedPieceIDs = lockedPieceIDs
    }

    // MARK: - Queries

    public var placements: [PiecePlacement] {
        placementsByPiece.values.sorted { $0.pieceID.rawValue < $1.pieceID.rawValue }
    }

    public var placedPieceIDs: Set<PieceID> { Set(placementsByPiece.keys) }

    public var filledCellCount: Int { cells.reduce(0) { $0 + ($1 == nil ? 0 : 1) } }

    public var isSolved: Bool { filledCellCount == BoardState.cellCount }

    public var occupancyMask: UInt64 {
        var mask: UInt64 = 0
        for index in 0..<BoardState.cellCount where cells[index] != nil {
            mask |= UInt64(1) << UInt64(index)
        }
        return mask
    }

    public func placement(for pieceID: PieceID) -> PiecePlacement? {
        placementsByPiece[pieceID]
    }

    public func pieceID(at cell: GridCell) -> PieceID? {
        guard BoardState.isInside(cell) else { return nil }
        return cells[BoardState.index(of: cell)]
    }

    public func isLocked(_ pieceID: PieceID) -> Bool { lockedPieceIDs.contains(pieceID) }

    public var emptyCells: [GridCell] {
        var result: [GridCell] = []
        for index in 0..<BoardState.cellCount where cells[index] == nil {
            result.append(GridCell(x: index % BoardState.width, y: index / BoardState.width))
        }
        return result
    }

    public static func isInside(_ cell: GridCell) -> Bool {
        cell.x >= 0 && cell.x < width && cell.y >= 0 && cell.y < height
    }

    public static func index(of cell: GridCell) -> Int { cell.y * width + cell.x }

    // MARK: - Validation

    /// `nil` when the placement is legal, otherwise the reason it is not.
    public func rejection(for placement: PiecePlacement) -> PlacementRejection? {
        if placementsByPiece[placement.pieceID] != nil { return .pieceAlreadyPlaced }
        var conflicts: Set<PieceID> = []
        for cell in placement.cells {
            guard BoardState.isInside(cell) else { return .outOfBounds }
            if let owner = cells[BoardState.index(of: cell)] {
                conflicts.insert(owner)
            }
        }
        if !conflicts.isEmpty { return .overlaps(conflicts) }
        return nil
    }

    public func canPlace(_ placement: PiecePlacement) -> Bool {
        rejection(for: placement) == nil
    }

    // MARK: - Mutation

    @discardableResult
    public mutating func place(_ placement: PiecePlacement) -> Bool {
        guard canPlace(placement) else { return false }
        for cell in placement.cells {
            cells[BoardState.index(of: cell)] = placement.pieceID
        }
        placementsByPiece[placement.pieceID] = placement
        return true
    }

    /// Removes a piece from the board. Locked pieces refuse removal unless `force`.
    @discardableResult
    public mutating func remove(_ pieceID: PieceID, force: Bool = false) -> PiecePlacement? {
        guard let placement = placementsByPiece[pieceID] else { return nil }
        if !force && lockedPieceIDs.contains(pieceID) { return nil }
        for cell in placement.cells {
            let index = BoardState.index(of: cell)
            if cells[index] == pieceID { cells[index] = nil }
        }
        placementsByPiece[pieceID] = nil
        return placement
    }

    public mutating func setLocked(_ ids: Set<PieceID>) {
        lockedPieceIDs = ids
    }

    /// Replaces the whole board content (used by undo and by level loading).
    public mutating func reset(with placements: [PiecePlacement], lockedPieceIDs: Set<PieceID>) {
        cells = Array(repeating: nil, count: BoardState.cellCount)
        placementsByPiece = [:]
        self.lockedPieceIDs = lockedPieceIDs
        for placement in placements {
            _ = place(placement)
        }
    }
}
