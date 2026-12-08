import XCTest

/// Board mutation rules, move counting and the undo stack.
final class PuzzleGameTests: XCTestCase {

    private func makeGame(_ difficulty: Difficulty = .medium, seed: UInt64 = 20_261_208) -> (PuzzleGame, GeneratedLevel) {
        let level = LevelGenerator().generate(difficulty: difficulty, seed: seed)
        return (PuzzleGame(level: level), level)
    }

    func testInitialState() {
        let (game, level) = makeGame()
        XCTAssertEqual(game.tray, level.trayPieces)
        XCTAssertEqual(game.moveCount, 0)
        XCTAssertFalse(game.canUndo)
        XCTAssertFalse(game.isSolved)
        XCTAssertEqual(game.board.placedPieceIDs, level.lockedPieceIDs)
    }

    func testPlacingAPieceCountsAMoveAndCanBeUndone() {
        var (game, level) = makeGame()
        let pieceID = level.trayPieces[0]
        let placement = level.solutionPlacement(for: pieceID)!

        guard case .placed = game.place(placement) else { return XCTFail("Solution placement must succeed") }
        XCTAssertEqual(game.moveCount, 1)
        XCTAssertEqual(game.comboIndex, 1)
        XCTAssertFalse(game.tray.contains(pieceID))
        XCTAssertNotNil(game.board.placement(for: pieceID))
        XCTAssertTrue(game.canUndo)

        XCTAssertTrue(game.undo())
        XCTAssertEqual(game.moveCount, 0)
        XCTAssertEqual(game.comboIndex, 0)
        XCTAssertTrue(game.tray.contains(pieceID))
        XCTAssertNil(game.board.placement(for: pieceID))
        XCTAssertFalse(game.canUndo)
        XCTAssertFalse(game.undo())
    }

    func testOverlappingPlacementIsRejectedWithoutSideEffects() {
        var (game, level) = makeGame()
        let pieceID = level.trayPieces[0]
        let occupied = Set(level.lockedPlacements.flatMap(\.cells))

        // Find a placement for the tray piece that collides with a locked piece.
        var overlapping: PiecePlacement?
        let definition = PieceCatalog.definition(for: pieceID)
        for shape in PieceOrientation.uniqueOrientations(for: definition) where overlapping == nil {
            guard shape.width <= BoardState.width, shape.height <= BoardState.height else { continue }
            for x in 0...(BoardState.width - shape.width) where overlapping == nil {
                for y in 0...(BoardState.height - shape.height) {
                    let candidate = PiecePlacement(
                        pieceID: pieceID,
                        origin: GridCell(x: x, y: y),
                        rotation: shape.rotation,
                        isFlipped: shape.isFlipped
                    )
                    if !candidate.occupiedCells.isDisjoint(with: occupied) {
                        overlapping = candidate
                        break
                    }
                }
            }
        }
        guard let overlapping else { return XCTFail("Locked pieces must block some placement") }

        let before = game.snapshot()
        guard case let .rejected(reason) = game.place(overlapping) else {
            return XCTFail("Overlapping placement must be rejected")
        }
        guard case let .overlaps(ids) = reason else {
            return XCTFail("Expected an overlap rejection, got \(reason)")
        }
        XCTAssertFalse(ids.isEmpty)
        XCTAssertTrue(ids.allSatisfy { level.lockedPieceIDs.contains($0) })
        XCTAssertEqual(game.moveCount, before.moveCount)
        XCTAssertEqual(game.tray, before.tray)
        XCTAssertFalse(game.canUndo)
    }

    func testOutOfBoundsPlacementIsRejected() {
        var (game, level) = makeGame()
        let pieceID = level.trayPieces[0]
        let outside = PiecePlacement(pieceID: pieceID, origin: GridCell(x: 4, y: 10), rotation: 0, isFlipped: false)
        guard case let .rejected(reason) = game.place(outside) else {
            return XCTFail("A placement hanging off the board must be rejected")
        }
        XCTAssertEqual(reason, .outOfBounds)
        XCTAssertEqual(game.moveCount, 0)
    }

    func testPlacingAPieceThatIsNotInTheTrayFails() {
        var (game, level) = makeGame()
        guard let lockedID = level.lockedPieceIDs.first else { return XCTFail("Need a locked piece") }
        let placement = PiecePlacement(pieceID: lockedID, origin: GridCell(x: 0, y: 0), rotation: 0, isFlipped: false)
        XCTAssertEqual(game.place(placement), .notInTray)
    }

    func testLockedPiecesCannotBeReturnedOrMoved() {
        var (game, level) = makeGame()
        guard let lockedID = level.lockedPieceIDs.first else { return XCTFail("Need a locked piece") }
        XCTAssertFalse(game.returnToTray(lockedID))
        XCTAssertNil(game.liftFromBoard(lockedID))
        let target = PiecePlacement(pieceID: lockedID, origin: GridCell(x: 0, y: 0), rotation: 0, isFlipped: false)
        XCTAssertEqual(game.move(lockedID, to: target), .rejected(.pieceIsLocked))
        XCTAssertEqual(game.moveCount, 0)
    }

    func testReturningAPlayerPieceToTheTray() {
        var (game, level) = makeGame()
        let pieceID = level.trayPieces[0]
        guard case .placed = game.place(level.solutionPlacement(for: pieceID)!) else {
            return XCTFail("Placement failed")
        }
        XCTAssertTrue(game.returnToTray(pieceID))
        XCTAssertTrue(game.tray.contains(pieceID))
        XCTAssertNil(game.board.placement(for: pieceID))
        XCTAssertEqual(game.moveCount, 2)

        XCTAssertTrue(game.undo())
        XCTAssertNotNil(game.board.placement(for: pieceID))
        XCTAssertEqual(game.moveCount, 1)
    }

    func testMovingAPlacedPieceKeepsItOnTheBoard() {
        var (game, level) = makeGame(.expert, seed: 4_815_162_342)
        let pieceID = level.trayPieces[0]
        let solved = level.solutionPlacement(for: pieceID)!
        guard case .placed = game.place(solved) else { return XCTFail("Placement failed") }

        // Find any other legal spot for the same piece.
        var moved = false
        let definition = PieceCatalog.definition(for: pieceID)
        for shape in PieceOrientation.uniqueOrientations(for: definition) {
            guard shape.width <= BoardState.width, shape.height <= BoardState.height else { continue }
            for x in 0...(BoardState.width - shape.width) {
                for y in 0...(BoardState.height - shape.height) {
                    let candidate = PiecePlacement(
                        pieceID: pieceID,
                        origin: GridCell(x: x, y: y),
                        rotation: shape.rotation,
                        isFlipped: shape.isFlipped
                    )
                    guard candidate != solved, game.validity(for: candidate) == nil else { continue }
                    if case .placed = game.move(pieceID, to: candidate) {
                        moved = true
                        XCTAssertEqual(game.board.placement(for: pieceID), candidate)
                        XCTAssertFalse(game.tray.contains(pieceID))
                        XCTAssertEqual(game.moveCount, 2)
                    }
                    if moved { break }
                }
                if moved { break }
            }
            if moved { break }
        }
        XCTAssertTrue(moved, "An expert level should leave room to reposition a piece")

        XCTAssertTrue(game.undo())
        XCTAssertEqual(game.board.placement(for: pieceID), solved)
    }

    func testValidityIgnoresThePieceBeingDragged() {
        var (game, level) = makeGame()
        let pieceID = level.trayPieces[0]
        let placement = level.solutionPlacement(for: pieceID)!
        guard case .placed = game.place(placement) else { return XCTFail("Placement failed") }
        // The same spot stays valid for the piece that already occupies it.
        XCTAssertNil(game.validity(for: placement))
        XCTAssertTrue(game.canPlace(placement))
    }

    func testCompletingTheLevelSolvesTheBoard() {
        var (game, level) = makeGame(.expert, seed: 5_150)
        for pieceID in level.trayPieces {
            guard case .placed = game.place(level.solutionPlacement(for: pieceID)!) else {
                return XCTFail("Solution placement rejected for \(pieceID.displayName)")
            }
        }
        XCTAssertTrue(game.isSolved)
        XCTAssertTrue(game.tray.isEmpty)
        XCTAssertEqual(game.board.filledCellCount, 55)
        XCTAssertEqual(game.moveCount, level.trayPieces.count)
        XCTAssertEqual(game.comboIndex, level.trayPieces.count)
    }

    func testRestartResetsEverything() {
        var (game, level) = makeGame()
        _ = game.place(level.solutionPlacement(for: level.trayPieces[0])!)
        game.restart()
        XCTAssertEqual(game.tray, level.trayPieces)
        XCTAssertEqual(game.moveCount, 0)
        XCTAssertFalse(game.canUndo)
        XCTAssertEqual(game.board.placedPieceIDs, level.lockedPieceIDs)
    }

    func testLoadingANewLevelReplacesState() {
        var (game, _) = makeGame()
        let next = LevelGenerator().generate(difficulty: .easy, seed: 24)
        game.load(level: next)
        XCTAssertEqual(game.level, next)
        XCTAssertEqual(game.tray, next.trayPieces)
        XCTAssertEqual(game.moveCount, 0)
    }

    func testLiftFromBoardMovesPieceToTrayWithoutCountingAMove() {
        var (game, level) = makeGame()
        let pieceID = level.trayPieces[0]
        guard case .placed = game.place(level.solutionPlacement(for: pieceID)!) else {
            return XCTFail("Placement failed")
        }
        let movesBefore = game.moveCount
        XCTAssertNotNil(game.liftFromBoard(pieceID))
        XCTAssertEqual(game.moveCount, movesBefore)
        XCTAssertTrue(game.tray.contains(pieceID))
        XCTAssertTrue(game.canUndo)
    }

    func testUndoStackIsBounded() {
        var (game, level) = makeGame(.expert, seed: 31_415)
        let pieceID = level.trayPieces[0]
        let placement = level.solutionPlacement(for: pieceID)!
        for _ in 0..<80 {
            _ = game.place(placement)
            _ = game.returnToTray(pieceID)
        }
        XCTAssertLessThanOrEqual(game.undoStack.count, 64)
    }
}
