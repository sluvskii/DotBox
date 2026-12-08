import Foundation

/// Exact-cover solver (Algorithm X with the MRV heuristic) for the 5×11 board.
///
/// The board has 55 cells (one `UInt64` bitmask) and there are 12 pieces (one
/// `UInt32` bitmask), so a search node is just two integers and the recursion
/// depth never exceeds 12. Every node picks the uncovered cell with the fewest
/// legal placements (minimum remaining values), which collapses the search to a
/// few hundred nodes for a full random tiling — comfortably below the 15 ms
/// budget the level generator needs.
public struct ExactCoverSolver: Sendable {
    public init() {}

    /// One legal placement of one piece.
    public struct PlacementOption: Sendable, Hashable {
        public let pieceID: PieceID
        public let pieceIndex: Int
        public let cellsMask: UInt64
        public let cells: [GridCell]
        public let origin: GridCell
        public let rotation: Int
        public let isFlipped: Bool

        public var placement: PiecePlacement {
            PiecePlacement(pieceID: pieceID, origin: origin, rotation: rotation, isFlipped: isFlipped)
        }
    }

    /// Trivial, ARC-free view of an option used inside the hot search loop.
    struct CompactOption {
        let pieceBit: UInt32
        let mask: UInt64
        let optionIndex: Int32
    }

    public static let boardWidth = PieceCatalog.boardWidth
    public static let boardHeight = PieceCatalog.boardHeight
    public static let cellCount = PieceCatalog.totalCells
    static let allPiecesMask: UInt32 = (UInt32(1) << UInt32(PieceCatalog.all.count)) - 1

    public static func cellIndex(_ cell: GridCell) -> Int {
        cell.y * boardWidth + cell.x
    }

    public static func mask(for cells: [GridCell]) -> UInt64 {
        var mask: UInt64 = 0
        for cell in cells {
            mask |= UInt64(1) << UInt64(cellIndex(cell))
        }
        return mask
    }

    public static var fullBoardMask: UInt64 {
        (UInt64(1) << UInt64(cellCount)) - 1
    }

    /// Every legal placement of every piece (1789 for this piece set).
    public static let allOptions: [PlacementOption] = {
        var options: [PlacementOption] = []
        options.reserveCapacity(1800)
        for definition in PieceCatalog.all {
            for shape in PieceOrientation.uniqueOrientations(for: definition) {
                guard shape.width <= boardWidth, shape.height <= boardHeight else { continue }
                for ox in 0...(boardWidth - shape.width) {
                    for oy in 0...(boardHeight - shape.height) {
                        let origin = GridCell(x: ox, y: oy)
                        let cells = shape.cells.map { $0 + origin }
                        options.append(
                            PlacementOption(
                                pieceID: definition.id,
                                pieceIndex: definition.id.rawValue,
                                cellsMask: mask(for: cells),
                                cells: cells,
                                origin: origin,
                                rotation: shape.rotation,
                                isFlipped: shape.isFlipped
                            )
                        )
                    }
                }
            }
        }
        return options
    }()

    /// Options grouped by every cell they cover.
    public static let placementsByCell: [[PlacementOption]] = {
        var byCell: [[PlacementOption]] = Array(repeating: [], count: cellCount)
        for option in allOptions {
            for cell in option.cells {
                byCell[cellIndex(cell)].append(option)
            }
        }
        return byCell
    }()

    /// The same grouping, flattened into trivial structs for the search loop.
    static let compactByCell: [[CompactOption]] = {
        var byCell: [[CompactOption]] = Array(repeating: [], count: cellCount)
        for (index, option) in allOptions.enumerated() {
            let compact = CompactOption(
                pieceBit: UInt32(1) << UInt32(option.pieceIndex),
                mask: option.cellsMask,
                optionIndex: Int32(index)
            )
            for cell in option.cells {
                byCell[cellIndex(cell)].append(compact)
            }
        }
        return byCell
    }()

    // MARK: - Public entry points

    /// Finds a complete tiling of the empty board. With `randomized == true`
    /// the candidate order is shuffled with `rng`, so each call yields a
    /// different layout.
    public func solveEmptyBoard<R: RandomNumberGenerator>(
        randomized: Bool = true,
        rng: inout R
    ) -> [PiecePlacement]? {
        solve(occupiedMask: 0, usedPiecesMask: 0, randomized: randomized, rng: &rng)
    }

    /// Completes a partially filled board: `fixed` placements stay where they
    /// are and `remainingPieces` get placed. Returns the whole tiling
    /// (fixed + found) or `nil` if the position is a dead end.
    public func solveFromState<R: RandomNumberGenerator>(
        fixed: [PiecePlacement],
        remainingPieces: [PieceID],
        randomized: Bool = false,
        rng: inout R
    ) -> [PiecePlacement]? {
        var occupied: UInt64 = 0
        var used: UInt32 = 0
        for placement in fixed {
            for cell in placement.cells where !BoardState.isInside(cell) {
                return nil
            }
            let m = Self.mask(for: placement.cells)
            if occupied & m != 0 { return nil }
            occupied |= m
            used |= UInt32(1) << UInt32(placement.pieceID.rawValue)
        }
        let remainingMask = remainingPieces.reduce(UInt32(0)) { $0 | (UInt32(1) << UInt32($1.rawValue)) }
        if used & remainingMask != 0 { return nil }
        // Pieces that are neither fixed nor available can never be placed, so
        // mark them used; the search then only has to fill the open cells.
        let unavailable = Self.allPiecesMask & ~(used | remainingMask)
        guard let found = solve(
            occupiedMask: occupied,
            usedPiecesMask: used | unavailable,
            randomized: randomized,
            rng: &rng
        ) else { return nil }
        return fixed + found
    }

    /// Raw search entry point. Returns only the placements it had to add.
    public func solve<R: RandomNumberGenerator>(
        occupiedMask: UInt64,
        usedPiecesMask: UInt32,
        randomized: Bool,
        rng: inout R
    ) -> [PiecePlacement]? {
        var chosen: [Int32] = []
        chosen.reserveCapacity(12)
        let solved = Self.compactByCell.withUnsafeBufferPointer { table -> Bool in
            search(
                occupiedMask: occupiedMask,
                usedPiecesMask: usedPiecesMask,
                table: table,
                chosen: &chosen,
                randomized: randomized,
                rng: &rng
            )
        }
        guard solved else { return nil }
        return chosen.map { Self.allOptions[Int($0)].placement }
    }

    // MARK: - Search

    private func search<R: RandomNumberGenerator>(
        occupiedMask: UInt64,
        usedPiecesMask: UInt32,
        table: UnsafeBufferPointer<[CompactOption]>,
        chosen: inout [Int32],
        randomized: Bool,
        rng: inout R
    ) -> Bool {
        if occupiedMask == Self.fullBoardMask {
            return true
        }
        if usedPiecesMask == Self.allPiecesMask {
            // No pieces left but cells remain uncovered.
            return false
        }

        // MRV: count options per uncovered cell without allocating.
        var bestCell = -1
        var bestCount = Int.max
        for cell in 0..<Self.cellCount {
            if (occupiedMask >> UInt64(cell)) & 1 == 1 { continue }
            var count = 0
            for option in table[cell] where option.pieceBit & usedPiecesMask == 0 && option.mask & occupiedMask == 0 {
                count += 1
                if count >= bestCount { break }
            }
            if count == 0 { return false }
            if count < bestCount {
                bestCount = count
                bestCell = cell
                if count == 1 { break }
            }
        }
        guard bestCell >= 0 else { return false }

        // Materialise candidates only for the chosen cell.
        var candidates: [CompactOption] = []
        candidates.reserveCapacity(bestCount)
        for option in table[bestCell] where option.pieceBit & usedPiecesMask == 0 && option.mask & occupiedMask == 0 {
            candidates.append(option)
        }
        if randomized && candidates.count > 1 {
            for i in stride(from: candidates.count - 1, through: 1, by: -1) {
                let j = Int.random(in: 0...i, using: &rng)
                candidates.swapAt(i, j)
            }
        }

        for option in candidates {
            chosen.append(option.optionIndex)
            if search(
                occupiedMask: occupiedMask | option.mask,
                usedPiecesMask: usedPiecesMask | option.pieceBit,
                table: table,
                chosen: &chosen,
                randomized: randomized,
                rng: &rng
            ) {
                return true
            }
            chosen.removeLast()
        }
        return false
    }
}
