import Foundation

/// Immutable snapshot used by the undo stack.
public struct GameSnapshot: Sendable, Hashable {
    public let placements: [PiecePlacement]
    public let tray: [PieceID]
    public let moveCount: Int
}

/// Outcome of attempting to drop a piece.
public enum PlaceOutcome: Sendable, Hashable {
    case placed(PiecePlacement)
    case rejected(PlacementRejection)
    case notInTray
}

/// The full engine-side game: board + tray + undo stack + hints.
/// Pure Swift, no UI or RealityKit dependencies.
public struct PuzzleGame: Sendable {
    public private(set) var level: GeneratedLevel
    public private(set) var board: BoardState
    public private(set) var tray: [PieceID]
    public private(set) var moveCount: Int
    public private(set) var undoStack: [GameSnapshot]
    /// Sequential index of the next successful snap — drives the rising snap pitch.
    public private(set) var comboIndex: Int

    private let hintEngine = HintEngine()

    public init(level: GeneratedLevel) {
        self.level = level
        self.board = level.makeInitialBoard()
        self.tray = level.trayPieces
        self.moveCount = 0
        self.undoStack = []
        self.comboIndex = 0
    }

    // MARK: - Queries

    public var isSolved: Bool { board.isSolved }
    public var canUndo: Bool { !undoStack.isEmpty }
    public var remainingPieceCount: Int { tray.count }

    public func snapshot() -> GameSnapshot {
        GameSnapshot(placements: board.placements, tray: tray, moveCount: moveCount)
    }

    /// Validity probe for the ghost preview — does not mutate anything.
    public func validity(for placement: PiecePlacement) -> PlacementRejection? {
        var probe = board
        // A piece being dragged off the board is logically not on it.
        _ = probe.remove(placement.pieceID, force: true)
        return probe.rejection(for: placement)
    }

    public func canPlace(_ placement: PiecePlacement) -> Bool {
        validity(for: placement) == nil
    }

    // MARK: - Mutation

    /// Drops a tray piece onto the board.
    @discardableResult
    public mutating func place(_ placement: PiecePlacement) -> PlaceOutcome {
        guard let trayIndex = tray.firstIndex(of: placement.pieceID) else { return .notInTray }
        if let rejection = board.rejection(for: placement) { return .rejected(rejection) }
        pushUndo()
        _ = board.place(placement)
        tray.remove(at: trayIndex)
        moveCount += 1
        comboIndex += 1
        return .placed(placement)
    }

    /// Moves an already-placed, unlocked piece to a new spot in one move.
    @discardableResult
    public mutating func move(_ pieceID: PieceID, to placement: PiecePlacement) -> PlaceOutcome {
        guard placement.pieceID == pieceID else { return .notInTray }
        guard board.placement(for: pieceID) != nil else { return .notInTray }
        guard !board.isLocked(pieceID) else { return .rejected(.pieceIsLocked) }

        var probe = board
        _ = probe.remove(pieceID, force: true)
        if let rejection = probe.rejection(for: placement) { return .rejected(rejection) }

        pushUndo()
        _ = board.remove(pieceID)
        _ = board.place(placement)
        moveCount += 1
        return .placed(placement)
    }

    /// Pulls an unlocked piece off the board back into the tray.
    @discardableResult
    public mutating func returnToTray(_ pieceID: PieceID) -> Bool {
        guard board.placement(for: pieceID) != nil, !board.isLocked(pieceID) else { return false }
        pushUndo()
        _ = board.remove(pieceID)
        tray.append(pieceID)
        sortTray()
        moveCount += 1
        comboIndex = max(0, comboIndex - 1)
        return true
    }

    /// Lifts a piece without counting a move — used when a drag starts on the
    /// board; the drag ends in either `place` (re-counted) or `cancelLift`.
    @discardableResult
    public mutating func liftFromBoard(_ pieceID: PieceID) -> PiecePlacement? {
        guard let placement = board.placement(for: pieceID), !board.isLocked(pieceID) else { return nil }
        pushUndo()
        _ = board.remove(pieceID)
        tray.append(pieceID)
        sortTray()
        return placement
    }

    /// Undoes the most recent recorded change.
    @discardableResult
    public mutating func undo() -> Bool {
        guard let snapshot = undoStack.popLast() else { return false }
        board.reset(with: snapshot.placements, lockedPieceIDs: level.lockedPieceIDs)
        tray = snapshot.tray
        moveCount = snapshot.moveCount
        comboIndex = max(0, level.trayPieces.count - tray.count)
        return true
    }

    /// Back to the level's starting layout.
    public mutating func restart() {
        board = level.makeInitialBoard()
        tray = level.trayPieces
        moveCount = 0
        undoStack.removeAll()
        comboIndex = 0
    }

    public mutating func load(level newLevel: GeneratedLevel) {
        self = PuzzleGame(level: newLevel)
    }

    // MARK: - Hints

    public func hint() -> Hint {
        hintEngine.hint(board: board, trayPieces: tray)
    }

    public func isSolvable() -> Bool {
        hintEngine.isSolvable(board: board, trayPieces: tray)
    }

    // MARK: - Private

    private mutating func pushUndo() {
        undoStack.append(snapshot())
        // 64 steps is plenty and keeps memory flat.
        if undoStack.count > 64 { undoStack.removeFirst(undoStack.count - 64) }
    }

    private mutating func sortTray() {
        tray.sort { lhs, rhs in
            let l = PieceCatalog.definition(for: lhs).cellCount
            let r = PieceCatalog.definition(for: rhs).cellCount
            if l != r { return l > r }
            return lhs.rawValue < rhs.rawValue
        }
    }
}
