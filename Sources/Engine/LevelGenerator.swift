import Foundation

/// A generated puzzle: the full solution, the pieces locked on the board and
/// the pieces the player has to place from the tray.
public struct GeneratedLevel: Sendable, Hashable {
    public let difficulty: Difficulty
    public let seed: UInt64
    /// The complete 55-cell tiling the generator started from.
    public let solution: [PiecePlacement]
    /// Pieces pre-placed and immovable.
    public let lockedPlacements: [PiecePlacement]
    /// Pieces the player must place, in tray order.
    public let trayPieces: [PieceID]

    public init(difficulty: Difficulty, seed: UInt64, solution: [PiecePlacement], lockedPlacements: [PiecePlacement], trayPieces: [PieceID]) {
        self.difficulty = difficulty
        self.seed = seed
        self.solution = solution
        self.lockedPlacements = lockedPlacements
        self.trayPieces = trayPieces
    }

    public var lockedPieceIDs: Set<PieceID> { Set(lockedPlacements.map(\.pieceID)) }

    /// Board as the player first sees it.
    public func makeInitialBoard() -> BoardState {
        var board = BoardState(lockedPieceIDs: lockedPieceIDs)
        for placement in lockedPlacements {
            _ = board.place(placement)
        }
        return board
    }

    /// Solution placement for a tray piece (used by the hint engine fallback).
    public func solutionPlacement(for pieceID: PieceID) -> PiecePlacement? {
        solution.first { $0.pieceID == pieceID }
    }
}

/// Builds random, always-solvable levels.
public struct LevelGenerator: Sendable {
    public init() {}

    /// Generates a level deterministically from `seed`.
    public func generate(difficulty: Difficulty, seed: UInt64 = RandomSeed.make()) -> GeneratedLevel {
        var rng = SeededGenerator(seed: seed)
        let solver = ExactCoverSolver()
        // A full random tiling always exists for this 12-piece set on 5×11.
        let solution = solver.solveEmptyBoard(randomized: true, rng: &rng) ?? solver.solveEmptyBoard(randomized: false, rng: &rng)!

        let removeCount = Int.random(in: difficulty.removedPieceRange, using: &rng)
        var shuffled = solution
        for i in stride(from: shuffled.count - 1, through: 1, by: -1) {
            let j = Int.random(in: 0...i, using: &rng)
            shuffled.swapAt(i, j)
        }
        let removed = Array(shuffled.prefix(removeCount))
        let removedIDs = Set(removed.map(\.pieceID))
        let locked = solution.filter { !removedIDs.contains($0.pieceID) }

        // Tray order: biggest pieces first reads better in the dock.
        let tray = removed
            .map(\.pieceID)
            .sorted { lhs, rhs in
                let l = PieceCatalog.definition(for: lhs).cellCount
                let r = PieceCatalog.definition(for: rhs).cellCount
                if l != r { return l > r }
                return lhs.rawValue < rhs.rawValue
            }

        return GeneratedLevel(
            difficulty: difficulty,
            seed: seed,
            solution: solution,
            lockedPlacements: locked,
            trayPieces: tray
        )
    }

    /// Off-main-thread generation; the solve itself takes well under 15 ms.
    public func generateAsync(difficulty: Difficulty, seed: UInt64 = RandomSeed.make()) async -> GeneratedLevel {
        let generator = self
        return await Task.detached(priority: .userInitiated) {
            generator.generate(difficulty: difficulty, seed: seed)
        }.value
    }
}
