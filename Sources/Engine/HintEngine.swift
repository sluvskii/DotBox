import Foundation

/// Result of asking for a hint.
public enum Hint: Sendable, Hashable {
    /// The board is already complete.
    case solved
    /// Place this exact piece here — the position is part of a real solution.
    case place(PiecePlacement)
    /// The current layout cannot be completed; these player pieces block it.
    case removeConflicting([PieceID])
    /// Nothing can be suggested (should not happen for generated levels).
    case none
}

/// Checks solvability of the live board and produces a next-step suggestion.
public struct HintEngine: Sendable {
    private let solver = ExactCoverSolver()

    public init() {}

    /// Can the board still be completed with the tray pieces?
    public func isSolvable(board: BoardState, trayPieces: [PieceID]) -> Bool {
        solution(board: board, trayPieces: trayPieces) != nil
    }

    /// A full solution extending the current board, if one exists.
    public func solution(board: BoardState, trayPieces: [PieceID], seed: UInt64 = 0x51ED2705) -> [PiecePlacement]? {
        var rng = SeededGenerator(seed: seed)
        return solver.solveFromState(
            fixed: board.placements,
            remainingPieces: trayPieces,
            randomized: false,
            rng: &rng
        )
    }

    /// Main entry point used by the Hint button.
    public func hint(board: BoardState, trayPieces: [PieceID], seed: UInt64 = 0x51ED2705) -> Hint {
        if board.isSolved { return .solved }

        if let full = solution(board: board, trayPieces: trayPieces, seed: seed) {
            // Suggest a tray piece whose correct spot is most constrained:
            // prefer the placement touching the fewest empty neighbours.
            let traySet = Set(trayPieces)
            let candidates = full.filter { traySet.contains($0.pieceID) }
            if let best = candidates.min(by: { lhs, rhs in
                let l = openness(of: lhs, board: board)
                let r = openness(of: rhs, board: board)
                if l != r { return l < r }
                return lhs.pieceID.rawValue < rhs.pieceID.rawValue
            }) {
                return .place(best)
            }
            return .solved
        }

        // Dead end → find the smallest set of movable player pieces to pull out.
        let movable = board.placements
            .filter { !board.isLocked($0.pieceID) }
            .map(\.pieceID)
        if movable.isEmpty { return .none }

        // Single-piece removal.
        for pieceID in movable {
            var trial = board
            guard trial.remove(pieceID) != nil else { continue }
            if isSolvable(board: trial, trayPieces: trayPieces + [pieceID]) {
                return .removeConflicting([pieceID])
            }
        }

        // Pairs (bounded: at most 12 movable pieces → 66 probes on a 55-cell board).
        if movable.count >= 2 {
            for i in 0..<(movable.count - 1) {
                for j in (i + 1)..<movable.count {
                    var trial = board
                    guard trial.remove(movable[i]) != nil, trial.remove(movable[j]) != nil else { continue }
                    if isSolvable(board: trial, trayPieces: trayPieces + [movable[i], movable[j]]) {
                        return .removeConflicting([movable[i], movable[j]])
                    }
                }
            }
        }

        // Still stuck → flag everything the player put down.
        return .removeConflicting(movable)
    }

    /// Number of empty cells orthogonally adjacent to a placement — lower means
    /// a tighter, more "obviously correct" spot to hint at.
    private func openness(of placement: PiecePlacement, board: BoardState) -> Int {
        let own = placement.occupiedCells
        var count = 0
        for cell in own {
            let neighbours = [
                GridCell(x: cell.x + 1, y: cell.y),
                GridCell(x: cell.x - 1, y: cell.y),
                GridCell(x: cell.x, y: cell.y + 1),
                GridCell(x: cell.x, y: cell.y - 1),
            ]
            for neighbour in neighbours {
                guard BoardState.isInside(neighbour) else { continue }
                if own.contains(neighbour) { continue }
                if board.pieceID(at: neighbour) == nil { count += 1 }
            }
        }
        return count
    }
}
